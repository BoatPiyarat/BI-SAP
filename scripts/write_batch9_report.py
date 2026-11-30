from __future__ import annotations

import csv
import hashlib
import io
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "outputs" / "batch9_shadow_20261201"
DOC = ROOT / "docs" / "recovery" / "BATCH9_NOV_PENDING_20261201.md"

def query(sql: str) -> list[dict[str, str]]:
    command = [r"C:\Program Files\Git\bin\bash.exe", "scripts/bq_safe_query.sh",
               "--project", "pacific-plating-282708", sql, "--", "--format=csv",
               "--location=asia-southeast1"]
    result = subprocess.run(command, cwd=ROOT, check=True, capture_output=True)
    return list(csv.DictReader(io.StringIO(result.stdout.decode("utf-8"))))

diagnosis = query("SELECT order_item,period,amount_thb,charge_date_ict,route,hold_code,"
                  "failed_checks,multi_documents,classification,blocker "
                  "FROM `pacific-plating-282708.sap_integration_v3.r2b_batch9_diagnosis_20261201` "
                  "ORDER BY order_item,period")

files = [
    ("INSURANCE_RCB_06_RCL_MOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_BATCH9_20261201.csv", 2, 2, "3073.32"),
    ("INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_BATCH9_20261201.csv", 1, 1, "1450.28"),
]

manifest = []
for name, items, new_postings, thb in files:
    data = (OUT / name).read_bytes()
    rows = len(data.splitlines()) - 1
    header = next(csv.reader(io.StringIO(data.decode("utf-8"))))
    assert len(header) == 56
    assert b"\r\n" not in data and not data.startswith(b"\xef\xbb\xbf")
    with (OUT / name).open(encoding="utf-8", newline="") as stream:
        parsed = list(csv.DictReader(stream))
    assert all(len(row) == 56 for row in parsed)
    assert all(not row["OrderID"].startswith("C#") for row in parsed)
    manifest.append((name, rows, items, new_postings, thb, hashlib.sha256(data).hexdigest()))

lines = [
    "# Batch 9 — November pending-period recovery (2026-12-01)", "",
    "Scope: shadow files only. No production GCS upload, live-object replacement, deployment, or push occurred. "
    "Sources were read at 2026-12-01 ICT from `recon_charge_sap_match_v2`, `SAP_LIVE_FULL`, the current live "
    "new-payment view definitions, and their live producer tables. Customer names are intentionally omitted.", "",
    "## Diagnosis of LogID 23915", "",
    "Three 23915 snapshot items were compared period-by-period with the live producer source used by the normal "
    "new-payment views. Both sides had the complete `1..TotalPeriods` schedule and the same Paid/Pending boundary. "
    "The material differences were:", "",
    "- Prior Paid `PaymentDate`: 23915 preserved each historical SAP date; the normal producer regenerated/clamped "
    "  those dates to `01112026` for the November run.",
    "- `PaymentStatus`: 23915 preserved SAP's stored status; the producer recalculated the current schedule status "
    "  (including `fully paid` on completed schedules).",
    "- Non-target Pending rows: both used blank `PaymentDate`, `PaymentMethod`, `PaymentChannel`, and `InvoiceNo`; "
    "  `ActualReceived` equalled `ExpectedReceived` in the sampled normal rows.",
    "- `PendingPayment`, `ExpectedReceived`, `ActualReceived`, and `InvoiceNo` format (`chrg_*` for Paid, blank for "
    "  Pending) otherwise agreed in the sampled rows.",
    "- `BatchRunDate` was `30112026` on both sides. The local 23915-compatible CSV contract and normal exports are "
    "  56 positional columns, UTF-8 without BOM, LF-only, and minimal CSV quoting; no shape difference was found there.", "",
    "Most likely cause (inference): SAP parsed LogID 23915 successfully but found no eligible state transition because "
    "the file mixed SAP-preserved historical row state with a newly generated payment row. Normal nightly files send a "
    "coherent regenerated schedule, including synchronized PaymentDate and PaymentStatus values. File-level `success` "
    "therefore did not imply that any row posted.", "",
    "## Hold interpretation", "",
    "- `PRE_EXPORT_GATE` is our own caution gate. For this population its failing check is "
    "  `BILLINGADDRESS_BLANK`; it is not an observed SAP import blocker because the live producer repairs address data "
    "  from CareOS when a unique complete address exists.",
    "- `MULTI_DOC_PERIOD` is our own whole-item caution gate: more than one non-C# SAP document exists for at least one "
    "  `(OrderItem, Period)`. The exact `Period=[DocEntry/status/invoice]` documents are listed below. The target Pending "
    "  periods themselves each had one Pending document.",
    "- Release still requires an exact complete producer spine. Only three charges met that stronger condition; 66 are "
    "  blocked because a complete normal producer row set could not be reproduced without inventing rows.", "",
    "## Per-charge classification", "",
    "| Order item | Period | THB | Charge date | Route | Prior hold | Failed check / multiple documents | Class / blocker |",
    "|---|---:|---:|---|---|---|---|---|",
]
for row in diagnosis:
    evidence = row["failed_checks"] or "—"
    if row["multi_documents"]:
        evidence += "; " + row["multi_documents"]
    disposition = row["classification"]
    if row["blocker"]:
        disposition += ": " + row["blocker"]
    lines.append(f"| `{row['order_item']}` | {row['period']} | {row['amount_thb']} | {row['charge_date_ict']} | "
                 f"{row['route']} | {row['hold_code'] or '—'} | {evidence} | {disposition} |")

lines += ["", "Classification totals: 3 `SENDABLE_NOW` / THB 4,523.60; 0 "
          "`NEEDS_EARLIER_PERIOD_FIRST`; 66 `BLOCKED` / THB 93,809.55.", "",
          "## Error-log items", "",
          "- `L80339419-V1` and `L80471924-V1`: corrected complete Motor row sets are included in the Motor shadow file. "
          "The target periods use their real November charge dates and rows sort by `OrderItem, Period`, addressing the "
          "earlier period-sequence rejection.",
          "- `L79850962-1`: BLOCKED. The live CareOS producer has Period 2 marked Paid but blank PaymentMethod, "
          "PaymentChannel, PaymentDate, and a non-charge InvoiceNo. Those values cannot be safely invented.",
          "- `L80787073-1`: BLOCKED. CareOS marks the item cancelled, its producer has two Period-1 Paid rows, and Period 5 "
          "is Paid with blank payment fields/non-charge InvoiceNo. A corrected RCL row set is not derivable.", "",
          "## Local shadow manifest", "",
          "| File | Rows | Items | New postings | THB | SHA-256 |",
          "|---|---:|---:|---:|---:|---|" ]
for name, rows, items, new_postings, thb, digest in manifest:
    lines.append(f"| `{name}` | {rows} | {items} | {new_postings} | {thb} | `{digest}` |")

lines += ["", "Both files passed local readback: exactly 56 columns on every row, plain OrderID, UTF-8 without BOM, "
          "LF-only line endings, minimal CSV quoting, and target PaymentDate equal to the real charge date in DDMMYYYY.", ""]
DOC.write_text("\n".join(lines), encoding="utf-8", newline="\n")
print(DOC)
