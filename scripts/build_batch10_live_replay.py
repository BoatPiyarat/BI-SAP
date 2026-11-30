from __future__ import annotations

import csv
import hashlib
import io
import json
import subprocess
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
BASH = r"C:\Program Files\Git\bin\bash.exe"
PROJECT = "pacific-plating-282708"
LOCATION = "asia-southeast1"
OUT = ROOT / "outputs" / "batch9_shadow_20261201"
OUT.mkdir(parents=True, exist_ok=True)


def run(command: list[str], *, input_bytes: bytes | None = None) -> bytes:
    return subprocess.run(
        command, cwd=ROOT, input=input_bytes, check=True, capture_output=True
    ).stdout


def safe_query(sql: str, *, csv_output: bool = False) -> bytes:
    command = [
        BASH,
        "scripts/bq_safe_query.sh",
        "--project",
        PROJECT,
        sql,
    ]
    if csv_output:
        command += ["--", "--format=csv", f"--location={LOCATION}"]
    return run(command)


def safe_query_file(path: Path) -> bytes:
    return run([
        BASH, "scripts/bq_safe_query.sh", "--project", PROJECT,
        "-f", str(path), "--", f"--location={LOCATION}",
    ])


def view_sql(table: str) -> str:
    raw = run(["bq.cmd", "show", "--format=json", f"{PROJECT}:{table}"])
    return json.loads(raw)["view"]["query"]


target_csv = safe_query(
    """
SELECT DISTINCT t.order_id
FROM `pacific-plating-282708.sap_integration_v3.r2b_batch9_target_20261201` t
JOIN `pacific-plating-282708.sap_integration_v3.r2b_batch9_diagnosis_20261201` d
  USING(order_item, period)
WHERE t.route='NONMOTOR'
  AND d.classification='BLOCKED'
  AND d.blocker='LIVE_PRODUCER_COMPLETE_SPINE_NOT_REPRODUCIBLE'
ORDER BY t.order_id
""".strip(),
    csv_output=True,
)
order_ids = [r[0] for r in list(csv.reader(io.StringIO(target_csv.decode())))[1:]]
if len(order_ids) != 63 or len(set(order_ids)) != 63:
    raise RuntimeError(f"Expected exactly 63 distinct Health orders, got {len(order_ids)}")
ids = ",".join("'" + value.replace("'", "''") + "'" for value in order_ids)

health_live = view_sql("sap_data_engineer.RCL_HEALTH")
health_old = "WHERE human_id NOT IN (SELECT human_id FROM change)"
health_new = f"WHERE human_id IN ({ids})"
if health_live.count(health_old) != 1:
    raise RuntimeError("RCL_HEALTH exclusion predicate was not found exactly once")
health_replay = health_live.replace(health_old, health_new, 1)

payment_live = view_sql("sap_view.RCL_NonMotor_process_2_newpayment")
payment_old = "`pacific-plating-282708.sap_data_engineer.RCL_HEALTH`"
payment_new = "`pacific-plating-282708.sap_integration_v3.r2b_batch10_rcl_health_src`"
if payment_live.count(payment_old) != 1:
    raise RuntimeError("New-payment RCL_HEALTH reference was not found exactly once")
payment_replay = payment_live.replace(payment_old, payment_new, 1)

source_sql = f"""CREATE TABLE `{PROJECT}.sap_integration_v3.r2b_batch10_rcl_health_src`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(), INTERVAL 14 DAY)) AS
{health_replay}
"""
payload_sql = f"""CREATE TABLE `{PROJECT}.sap_integration_v3.r2b_batch10_payload`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(), INTERVAL 14 DAY)) AS
SELECT replay.*
FROM (
{payment_replay}
) replay
WHERE replay.OrderItem IN (
  SELECT DISTINCT order_item
  FROM `{PROJECT}.sap_integration_v3.r2b_batch9_target_20261201`
  WHERE route='NONMOTOR'
)
"""

source_path = OUT / "batch10_rcl_health_source.sql"
payload_path = OUT / "batch10_newpayment_source.sql"
source_path.write_text(source_sql, encoding="utf-8", newline="\n")
payload_path.write_text(payload_sql, encoding="utf-8", newline="\n")
safe_query_file(source_path)
safe_query_file(payload_path)

manifest = {
    "rcl_health_live_sha256": hashlib.sha256(health_live.encode()).hexdigest(),
    "rcl_health_replay_sha256": hashlib.sha256(health_replay.encode()).hexdigest(),
    "newpayment_live_sha256": hashlib.sha256(payment_live.encode()).hexdigest(),
    "newpayment_replay_sha256": hashlib.sha256(payment_replay.encode()).hexdigest(),
    "order_count": len(order_ids),
}
(OUT / "batch10_source_hashes.json").write_text(
    json.dumps(manifest, indent=2) + "\n", encoding="utf-8", newline="\n"
)
print(json.dumps(manifest, sort_keys=True))
