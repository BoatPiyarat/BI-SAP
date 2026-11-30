from __future__ import annotations

import csv
import hashlib
import io
import json
import re
import subprocess
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "outputs" / "batch9_shadow_20261201"
DOC = ROOT / "docs" / "recovery" / "BATCH9_NOV_PENDING_20261201.md"
BASH = r"C:\Program Files\Git\bin\bash.exe"


def run(command: list[str]) -> bytes:
    return subprocess.run(command, cwd=ROOT, check=True, capture_output=True).stdout


def query(sql: str) -> list[dict[str, str]]:
    raw = run([
        BASH, "scripts/bq_safe_query.sh", "--project", "pacific-plating-282708", sql,
        "--", "--format=csv", "--max_rows=100000", "--location=asia-southeast1",
    ]).replace(b"\r\n", b"\n")
    return list(csv.DictReader(io.StringIO(raw.decode("utf-8"))))


def view_sql(table: str) -> str:
    raw = run(["bq.cmd", "show", "--format=json", f"pacific-plating-282708:{table}"])
    return json.loads(raw)["view"]["query"]


items = query("""
WITH target AS (
 SELECT t.order_item,
   STRING_AGG(CONCAT(CAST(t.period AS STRING),':',CAST(t.amount_thb AS STRING)),',' ORDER BY t.period) targets
 FROM `pacific-plating-282708.sap_integration_v3.r2b_batch9_target_20261201` t
 WHERE t.route='NONMOTOR' GROUP BY t.order_item
)
SELECT v.order_item,t.targets,v.disposition,v.payload_rows,v.target_rows_ok,
 v.other_pending_to_paid,v.earlier_pending_without_charge
FROM `pacific-plating-282708.sap_integration_v3.r2b_batch10_validation` v
JOIN target t USING(order_item)
ORDER BY v.order_item
""")

health_live = view_sql("sap_data_engineer.RCL_HEALTH")
health_source = (OUT / "batch10_rcl_health_source.sql").read_text(encoding="utf-8")
health_predicate = re.search(r"WHERE human_id IN \([^\r\n]+\)", health_source).group(0)
health_replay = health_live.replace(
    "WHERE human_id NOT IN (SELECT human_id FROM change)", health_predicate, 1
)
payment_live = view_sql("sap_view.RCL_NonMotor_process_2_newpayment")
payment_replay = payment_live.replace(
    "`pacific-plating-282708.sap_data_engineer.RCL_HEALTH`",
    "`pacific-plating-282708.sap_integration_v3.r2b_batch10_rcl_health_src`",
    1,
)
hashes = {
    "rcl_health_live": hashlib.sha256(health_live.encode()).hexdigest(),
    "rcl_health_replay": hashlib.sha256(health_replay.encode()).hexdigest(),
    "newpayment_live": hashlib.sha256(payment_live.encode()).hexdigest(),
    "newpayment_replay": hashlib.sha256(payment_replay.encode()).hexdigest(),
}
(OUT / "batch10_source_hashes.json").write_text(
    json.dumps(hashes, indent=2) + "\n", encoding="utf-8", newline="\n"
)

manifest_specs = [
    ("INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_BATCH10_20261201.csv", 301, 32, 32, "38986.37"),
    ("INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_BATCH10A_TEST_20261201.csv", 30, 3, 3, "3645.10"),
    ("INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_BATCH10B_20261201.csv", 271, 29, 29, "35341.27"),
]

lines = [
    "", "## Batch 10 — cancelled-change Health replay", "",
    "Source timestamp: 2026-12-01 ICT. Root cause: all 63 affected Health orders are `current_human_id` values in `careos.cancelled_change_orders`; the live `sap_data_engineer.RCL_HEALTH` orders CTE excludes them with FIX 3 before the downstream interface CTE can see them.", "",
    "The source replay preserved the current live SQL byte-for-byte except for replacing the one orders predicate with an allow-list of those 63 order IDs. The new-payment replay preserved every live gate and replaced only its `RCL_HEALTH` table reference with `r2b_batch10_rcl_health_src`. Both shadow tables expire after 14 days.", "",
    "| Source | Live SHA-256 | Replay SHA-256 |", "|---|---|---|",
    f"| `sap_data_engineer.RCL_HEALTH` | `{hashes['rcl_health_live']}` | `{hashes['rcl_health_replay']}` |",
    f"| `sap_view.RCL_NonMotor_process_2_newpayment` | `{hashes['newpayment_live']}` | `{hashes['newpayment_replay']}` |", "",
    "Verification: included items have a complete `1..TotalPeriods` spine; SAP-paid periods remain Paid; each Batch 9 target uses the charge `third_party_id`, amount within THB 0.01, real November `DDMMYYYY` date, nonblank method/channel, and a non-credit-shell channel. Whole items were excluded for any additional Pending-to-Paid period or an earlier unfunded Pending period.", "",
    "### Per-item result", "", "| Order item | Targets period:THB | Result | Rows | Verified targets |", "|---|---|---|---:|---:|",
]
for row in items:
    lines.append(f"| `{row['order_item']}` | {row['targets']} | {row['disposition']} | {row['payload_rows']} | {row['target_rows_ok']} |")

lines += ["", "### Exclusions", ""]
for row in items:
    if row["disposition"] != "INCLUDED":
        detail = row["disposition"]
        if row["other_pending_to_paid"] != "0":
            detail += f"; non-target Pending→Paid rows={row['other_pending_to_paid']}"
        if row["earlier_pending_without_charge"] != "0":
            detail += "; earlier Pending period has no Batch 9 charge"
        lines.append(f"- `{row['order_item']}` — {detail}.")

lines += ["", "### Batch 10 shadow manifest", "", "| File | Rows | Items | New postings | THB | SHA-256 |", "|---|---:|---:|---:|---:|---|"]
for filename, row_count, item_count, postings, amount in manifest_specs:
    data = (OUT / filename).read_bytes()
    lines.append(f"| `{filename}` | {row_count} | {item_count} | {postings} | {amount} | `{hashlib.sha256(data).hexdigest()}` |")
lines += ["", "All three files passed 56-column readback, plain OrderID, UTF-8 without BOM, LF-only line endings, minimal CSV quoting, and `OrderItem, Period` ordering. No production GCS path or live object was changed.", ""]

current = DOC.read_text(encoding="utf-8")
marker = "\n## Batch 10 — cancelled-change Health replay\n"
if marker in current:
    current = current.split(marker, 1)[0].rstrip() + "\n"
DOC.write_text(current.rstrip() + "\n" + "\n".join(lines), encoding="utf-8", newline="\n")
