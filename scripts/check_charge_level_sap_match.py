"""Static W3 safety and drift checks; performs no network calls."""

from pathlib import Path
import re

ROOT = Path(__file__).parents[1]
DDL = ROOT / "sql" / "ddl" / "112_v3lite_charge_sap_match.sql"
REPORT = ROOT / "sql" / "operator" / "20261129_report_charge_level_sap_match.sql"
FIXTURE = ROOT / "sql" / "operator" / "20261129_verify_charge_level_sap_match_fixture.sql"
W3C_FIXTURE = ROOT / "sql" / "operator" / "20261130_verify_charge_level_sap_match_w3c_fixture.sql"
ddl = DDL.read_text(encoding="utf-8")
report = REPORT.read_text(encoding="utf-8")
fixture = FIXTURE.read_text(encoding="utf-8")
w3c_fixture = W3C_FIXTURE.read_text(encoding="utf-8")

def shared_rules(text: str) -> str:
    begin = text.index("-- BEGIN SHARED MATCH RULES")
    end = text.index("-- END SHARED MATCH RULES") + len("-- END SHARED MATCH RULES")
    return text[begin:end]

if shared_rules(ddl) != shared_rules(fixture):
    raise SystemExit("RED: DDL and fixture shared matching contract drifted")

for token in ("CREATE ", "INSERT ", "MERGE ", "UPDATE ", "DELETE ", "EXPORT DATA", "gs://"):
    if token.lower() in report.lower():
        raise SystemExit(f"RED: report contains forbidden token {token.strip()}")
if "sap_integration_v2.SAP_LIVE_FULL" not in ddl:
    raise SystemExit("RED: DDL does not read canonical SAP_LIVE_FULL")
if re.search(r"SAP_LIVE_20\d\d", ddl, re.IGNORECASE):
    raise SystemExit("RED: DDL reads a forbidden yearly SAP shard")
for match in re.finditer(r"(?:INSERT\s+INTO|DELETE\s+FROM)\s+`([^`]+)`", ddl, re.IGNORECASE):
    if not match.group(1).startswith("pacific-plating-282708.sap_integration_v3."):
        raise SystemExit(f"RED: write outside sap_integration_v3: {match.group(1)}")
for required in ("FX1", "FX2", "FX3", "FX4", "FX5", "FX6", "FX7", "FX8", "FX9", "FX10"):
    if required not in fixture:
        raise SystemExit(f"RED: fixture marker missing: {required}")
if any(real_id in fixture for real_id in ("L80967351", "L81246044", "2553224", "2622931")):
    raise SystemExit("RED: fixture contains a real regression identifier")
t2s_at = ddl.index("CREATE TEMP TABLE _t2s_eligible AS")
if re.search(r"GROUP\s+BY\s+[^;]*\b(?:order_item|period)\b", ddl[:t2s_at], re.IGNORECASE):
    raise SystemExit("RED: order_item/period aggregation occurs before T2S set construction")
for required in ("MATCHED_SPLIT_ITEMS_POSITIONAL", "DATE_TZ_BOUNDARY", "_t2s_candidate"):
    if required not in ddl:
        raise SystemExit(f"RED: W3c matcher token missing: {required}")
for required in ("FXSPLIT", "FXTZ", "FXDUP"):
    if required not in w3c_fixture:
        raise SystemExit(f"RED: W3c fixture missing: {required}")
print("PASS: W3 read-only report, canonical SAP source, write scope, FX1-FX10 and W3c guards")
