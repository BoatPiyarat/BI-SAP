"""SELECT-only SAP OFPR/OJDT/JDT1 extractor for V3-lite W5."""

from __future__ import annotations

import datetime as dt
import json
import os
import tempfile
import uuid
from decimal import Decimal

import pyodbc
from google.cloud import storage


PROJECT = os.environ.get("GCP_PROJECT", "pacific-plating-282708")
BUCKET = os.environ.get("GCS_BUCKET", "rcb-bronze-zone")
PREFIX = os.environ.get("GCS_PREFIX", "SAP/ledger").strip("/")
CONTROL_OBJECT = f"{PREFIX}/_control/watermark_v3.json"
FIRST_REF_DATE = dt.date.fromisoformat(os.environ.get("FIRST_REF_DATE", "2026-08-01"))


def json_value(value):
    if isinstance(value, dt.datetime):
        return value.date().isoformat()
    if isinstance(value, dt.date):
        return value.isoformat()
    if isinstance(value, Decimal):
        return str(value)
    return value


def connect(database: str) -> pyodbc.Connection:
    connection_string = (
        "DRIVER={ODBC Driver 18 for SQL Server};"
        f"SERVER={os.environ['SAP_DB_HOST']};DATABASE={database};"
        f"UID={os.environ['SAP_DB_USER']};PWD={os.environ['SAP_DB_PASSWORD']};"
        "Encrypt=yes;TrustServerCertificate=yes;Connection Timeout=30;"
    )
    return pyodbc.connect(connection_string, timeout=60)


def fetch_rows(connection: pyodbc.Connection, sql: str, params=()) -> list[dict]:
    cursor = connection.cursor()
    cursor.execute(sql, params)
    columns = [item[0] for item in cursor.description]
    return [dict(zip(columns, row)) for row in cursor.fetchall()]


def company_databases() -> list[str]:
    sql = """
SELECT [name]
FROM sys.databases
WHERE [state_desc] = 'ONLINE'
  AND ([name] LIKE 'RCB%' OR [name] LIKE 'RCL%' OR [name] LIKE 'RAB%')
ORDER BY [name]
"""
    with connect("master") as connection:
        return [row["name"] for row in fetch_rows(connection, sql)]


def has_column(connection: pyodbc.Connection, table: str, column: str) -> bool:
    sql = """
SELECT COUNT(*) AS column_count
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_SCHEMA = 'dbo' AND TABLE_NAME = ? AND COLUMN_NAME = ?
"""
    return fetch_rows(connection, sql, (table, column))[0]["column_count"] == 1


def read_watermarks(blob) -> dict[str, dt.date]:
    if not blob.exists():
        return {}
    payload = json.loads(blob.download_as_text())
    return {
        database: max(FIRST_REF_DATE, dt.date.fromisoformat(value) - dt.timedelta(days=1))
        for database, value in payload.get("max_ref_date_by_database", {}).items()
    }


def upload_ndjson(storage_client, company: str, table: str, rows: list[dict], run_id: str) -> str:
    object_name = f"{PREFIX}/{company}/{table}/{run_id}.ndjson"
    blob = storage_client.bucket(BUCKET).blob(object_name)
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", suffix=".ndjson") as handle:
        for row in rows:
            handle.write(json.dumps(row, default=json_value, ensure_ascii=True) + "\n")
        handle.flush()
        blob.upload_from_filename(handle.name, content_type="application/x-ndjson")
    return f"gs://{BUCKET}/{object_name}"


def extract_company(database: str, start_date: dt.date) -> dict[str, list[dict]]:
    with connect(database) as connection:
        order_no = (
            "CAST(J.[U_OrderNo] AS nvarchar(255)) AS U_OrderNo"
            if has_column(connection, "JDT1", "U_OrderNo")
            else "CAST(NULL AS nvarchar(255)) AS U_OrderNo"
        )
        ofpr = fetch_rows(connection, """
SELECT ? AS CompanyDB, AbsEntry, Code, Name, F_RefDate, T_RefDate,
       PeriodStat, UpdateDate
FROM dbo.OFPR
ORDER BY AbsEntry
""", (database,))
        ojdt = fetch_rows(connection, """
SELECT ? AS CompanyDB, TransId, TransType,
       CAST(BaseRef AS nvarchar(255)) AS BaseRef, RefDate,
       CAST(Memo AS nvarchar(1000)) AS Memo,
       CAST(Ref1 AS nvarchar(255)) AS Ref1,
       CAST(Ref2 AS nvarchar(255)) AS Ref2,
       CAST(Ref3 AS nvarchar(255)) AS Ref3,
       CreateDate, UpdateDate
FROM dbo.OJDT
WHERE RefDate >= ?
ORDER BY RefDate, TransId
""", (database, start_date))
        jdt1_sql = f"""
SELECT ? AS CompanyDB, J.TransId, J.Line_ID,
       CAST(J.Account AS nvarchar(255)) AS Account,
       J.Debit, J.Credit,
       CAST(J.LineMemo AS nvarchar(1000)) AS LineMemo,
       CAST(J.Ref1 AS nvarchar(255)) AS Ref1,
       CAST(J.Ref2 AS nvarchar(255)) AS Ref2,
       CAST(J.Ref3Line AS nvarchar(255)) AS Ref3Line,
       {order_no}, H.RefDate
FROM dbo.JDT1 J
JOIN dbo.OJDT H ON H.TransId = J.TransId
WHERE H.RefDate >= ?
ORDER BY H.RefDate, J.TransId, J.Line_ID
"""
        jdt1 = fetch_rows(connection, jdt1_sql, (database, start_date))
    return {"OFPR": ofpr, "OJDT": ojdt, "JDT1": jdt1}


def main() -> None:
    run_id = dt.datetime.now(dt.timezone.utc).strftime("%Y%m%dT%H%M%SZ") + "_" + uuid.uuid4().hex[:8]
    storage_client = storage.Client(project=PROJECT)
    watermark_blob = storage_client.bucket(BUCKET).blob(CONTROL_OBJECT)
    watermarks = read_watermarks(watermark_blob)
    databases = company_databases()
    if not databases:
        raise RuntimeError("No online RCB/RCL/RAB company databases found")

    totals = {"OFPR": 0, "OJDT": 0, "JDT1": 0}
    max_ref_dates: dict[str, dt.date] = {}
    for database in databases:
        start_date = watermarks.get(database, FIRST_REF_DATE)
        max_ref_dates[database] = start_date
        extracted = extract_company(database, start_date)
        for table, rows in extracted.items():
            upload_ndjson(storage_client, database, table, rows, run_id)
            totals[table] += len(rows)
        for row in extracted["OJDT"]:
            ref_date = row["RefDate"]
            if isinstance(ref_date, dt.datetime):
                ref_date = ref_date.date()
            max_ref_dates[database] = max(max_ref_dates.get(database, start_date), ref_date)

    watermark_blob.upload_from_string(
        json.dumps({
            "max_ref_date_by_database": {
                database: value.isoformat() for database, value in sorted(max_ref_dates.items())
            },
            "completed_at": dt.datetime.now(dt.timezone.utc).isoformat(),
            "run_id": run_id,
            "databases": databases,
            "rows": totals,
        }, sort_keys=True),
        content_type="application/json",
    )
    print(json.dumps({"status": "SUCCESS", "run_id": run_id,
                      "max_ref_date_by_database": {k: v.isoformat() for k, v in max_ref_dates.items()},
                      "databases": databases, "rows": totals}))


if __name__ == "__main__":
    main()
