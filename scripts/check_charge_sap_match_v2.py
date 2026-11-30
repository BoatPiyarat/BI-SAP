from pathlib import Path
import re
s=(Path(__file__).parents[1]/"sql/ddl/123_v3lite_charge_sap_match_v2.sql").read_text()
for x in ("sp_build_charge_sap_match_v2","MATCHED_PERIOD_TOTAL","PERIOD_SUM","CAREOS_GT_SAP","SAP_GT_CAREOS","NO_SAP_PAID"): assert x in s,x
for m in re.finditer(r"(?:INSERT\s+INTO|DELETE\s+FROM)\s+`([^`]+)`",s,re.I): assert m.group(1).endswith("_v2"),m.group(1)
print("PASS: W3d v2-only writes and period-tier tokens")
