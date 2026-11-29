#!/usr/bin/env python3
"""Load parsed SAP import logs from one dated GCS prefix, idempotently by LogID.

Requires authenticated gsutil and bq CLIs. Raw attachments stay in GCS; only temporary
NDJSON is written locally and is removed when the process exits.
"""

import argparse
import json
import subprocess
import tempfile
import shutil
from datetime import datetime, timezone
from pathlib import Path

from sap_import_log_parser import parse

PROJECT = "pacific-plating-282708"
DATASET = "sap_integration_v3"


def run(*args: str, capture: bool = False) -> str:
    executable = shutil.which(args[0])
    if executable is None:
        raise FileNotFoundError(f"required CLI not found on PATH: {args[0]}")
    result = subprocess.run((executable, *args[1:]), check=True, text=True, capture_output=capture)
    return result.stdout if capture else ""


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("date", help="yyyy-mm-dd below gs://rcb-bronze-zone/SAP/import_logs/")
    ap.add_argument("--dry-run", action="store_true", help="parse only; do not load BigQuery")
    args = ap.parse_args()
    prefix = f"gs://rcb-bronze-zone/SAP/import_logs/{args.date}/"
    with tempfile.TemporaryDirectory(prefix="sap-import-log-") as tmp:
        root = Path(tmp)
        listing = run("gsutil", "ls", prefix + "**", capture=True).splitlines()
        for uri in listing:
            if uri.lower().endswith((".txt", ".xlsx")):
                run("gsutil", "cp", uri, str(root / uri.rsplit("/", 1)[-1]))
        documents = []
        for txt in sorted(root.glob("*.txt")):
            log_prefix = txt.stem.split("_", 1)[0]
            xlsx_candidates = sorted(root.glob(log_prefix + "_*.xlsx"))
            xlsx = xlsx_candidates[0] if len(xlsx_candidates) == 1 else txt.with_suffix(".xlsx")
            document = parse(txt, xlsx if xlsx.exists() else None)
            if document["missing_required_header"]:
                raise SystemExit(f"{txt.name}: missing {document['missing_required_header']}")
            documents.append((txt, xlsx if xlsx.exists() else None, document))
        print(json.dumps({"prefix": prefix, "parsed_log_ids": [d[2]["header"]["log_id"] for d in documents]}))
        if args.dry_run or not documents:
            return
        now = datetime.now(timezone.utc).isoformat()
        headers, details = [], []
        for txt, xlsx, document in documents:
            h = document["header"]
            headers.append({"log_id": h["log_id"], "file_name": h["file_name"],
                "status": h["status"], "import_type": h["import_type"], "company_db": h["company_db"],
                "email_date": h.get("email_date", args.date + "T00:00:00Z"),
                "gmail_message_id": h.get("gmail_message_id", "GCS_BACKFILL_" + h["log_id"]),
                "txt_gcs_uri": prefix + txt.name, "xlsx_gcs_uri": prefix + xlsx.name if xlsx else None,
                "je_reference": h.get("je_reference"), "reconciliation_reference": h.get("reconciliation_reference"),
                "attachment_parse_status": "PARSED", "ingested_at": now})
            for seq, error in enumerate(document["errors"], 1):
                details.append({"log_id": h["log_id"], "detail_seq": seq, "error_class": "ROW_LEVEL",
                    "error_template": "SAP_IMPORT_ROW_ERROR", "error_message_raw": error["message"],
                    "row_ref": str(error.get("row_ref") or error.get("row_number") or ""),
                    "order_item": error.get("order_item"), "period": error.get("period"), "parsed_at": now})
        for name, rows in (("headers", headers), ("details", details)):
            (root / f"{name}.ndjson").write_text("".join(json.dumps(row) + "\n" for row in rows), encoding="utf-8")
        token = datetime.now(timezone.utc).strftime("%Y%m%d%H%M%S")
        header_stage = f"{PROJECT}:{DATASET}._w4_header_{token}"
        detail_stage = f"{PROJECT}:{DATASET}._w4_detail_{token}"
        header_schema = ("log_id:STRING,file_name:STRING,status:STRING,import_type:STRING,"
            "company_db:STRING,email_date:STRING,gmail_message_id:STRING,txt_gcs_uri:STRING,"
            "xlsx_gcs_uri:STRING,je_reference:STRING,reconciliation_reference:STRING,"
            "attachment_parse_status:STRING,ingested_at:STRING")
        detail_schema = ("log_id:STRING,detail_seq:INTEGER,error_class:STRING,error_template:STRING,"
            "error_message_raw:STRING,row_ref:STRING,order_item:STRING,period:INTEGER,parsed_at:STRING")
        run("bq", "load", "--source_format=NEWLINE_DELIMITED_JSON", header_stage,
            str(root / "headers.ndjson"), header_schema)
        run("bq", "update", "--expiration", "3600", header_stage)
        if details:
            run("bq", "load", "--source_format=NEWLINE_DELIMITED_JSON", detail_stage,
                str(root / "details.ndjson"), detail_schema)
            run("bq", "update", "--expiration", "3600", detail_stage)
        header_table = header_stage.replace(":", ".")
        detail_table = detail_stage.replace(":", ".")
        detail_merge = ""
        if details:
            detail_merge = f"""
MERGE `{PROJECT}.{DATASET}.sap_import_error_detail_v3` T
USING `{detail_table}` S ON T.log_id=CAST(S.log_id AS STRING) AND T.detail_seq=S.detail_seq
WHEN MATCHED THEN UPDATE SET error_class=S.error_class,error_template=S.error_template,
  error_message_raw=S.error_message_raw,row_ref=S.row_ref,order_item=S.order_item,
  period=S.period,parsed_at=TIMESTAMP(S.parsed_at)
WHEN NOT MATCHED THEN INSERT
  (log_id,detail_seq,error_class,error_template,error_message_raw,row_ref,order_item,period,parsed_at)
VALUES (CAST(S.log_id AS STRING),S.detail_seq,S.error_class,S.error_template,S.error_message_raw,S.row_ref,
  S.order_item,S.period,TIMESTAMP(S.parsed_at));
"""
        merge_sql = root / "merge.sql"
        merge_sql.write_text(f"""
MERGE `{PROJECT}.{DATASET}.sap_import_result_header_v3` T
USING `{header_table}` S ON T.log_id=CAST(S.log_id AS STRING)
WHEN MATCHED THEN UPDATE SET file_name=S.file_name,status=S.status,import_type=S.import_type,
  company_db=S.company_db,email_date=TIMESTAMP(S.email_date),gmail_message_id=S.gmail_message_id,
  txt_gcs_uri=S.txt_gcs_uri,xlsx_gcs_uri=S.xlsx_gcs_uri,je_reference=S.je_reference,
  reconciliation_reference=S.reconciliation_reference,attachment_parse_status=S.attachment_parse_status,
  ingested_at=TIMESTAMP(S.ingested_at)
WHEN NOT MATCHED THEN INSERT
  (log_id,file_name,status,import_type,company_db,email_date,gmail_message_id,txt_gcs_uri,
   xlsx_gcs_uri,je_reference,reconciliation_reference,attachment_parse_status,ingested_at)
VALUES (CAST(S.log_id AS STRING),S.file_name,S.status,S.import_type,S.company_db,TIMESTAMP(S.email_date),
  S.gmail_message_id,S.txt_gcs_uri,S.xlsx_gcs_uri,S.je_reference,S.reconciliation_reference,
  S.attachment_parse_status,TIMESTAMP(S.ingested_at));
{detail_merge}
""", encoding="utf-8")
        wrapper = Path(__file__).resolve().parent / "bq_safe_query.sh"
        run("C:\\Program Files\\Git\\bin\\bash.exe", str(wrapper), "--project", PROJECT,
            "-f", str(merge_sql))


if __name__ == "__main__":
    main()
