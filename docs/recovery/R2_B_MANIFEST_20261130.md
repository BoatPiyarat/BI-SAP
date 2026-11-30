# R2-B manifest — 2026-11-30

State: **ELIGIBLE_V3 DOWNLOADED BY SAP; IMPORT RESULT PENDING; BATCH2 CANCEL-WAITING REJECTED_BY_REVIEW**. Snapshot `R2B-20261130-PARTIAL-V3` is immutable in `sap_integration_v3.r2b_recovery_candidate_snapshot`. Build/export: 2026-11-30 10:56 UTC. Population and two holds are unchanged from V2.

## SAP pickup acknowledgement — 2026-11-30 19:15 ICT

SAP downloaded the Batch 1 eligible production file. Evidence is the email subject
`DOWNLOAD_GCS_FILE Status: success` naming
`RCB_NONMOTOR/INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_R2B_ELIGIBLE_20261130_V3.csv`.
This proves pickup only. The SAP import LogID/result is still pending; no row is claimed imported,
posted, or accepted yet.

## Batch 2 review rejection — do not upload

Claude Code review rejected the only non-empty Batch 2 file, the cancel-waiting Motor payload for
`L78026438-V1`, `L78633176-V1`, and `L78816080-V1` (4 proposed new postings, THB 8,849.27).
`sap_integration_v2.SAP_LIVE_FULL` already contains C# cancellation documents for every period of
all three items: 6, 3, and 6 cancel documents respectively. These items are already cancelled in
SAP and are not waiting for Paid. Posting the proposed Paid rows would re-book revenue on cancelled
orders. The file disposition is **REJECTED_BY_REVIEW** and it must not be uploaded:

`INSURANCE_RCB_04_RCL_MOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_R2B_BATCH2_CANCEL_WAITING_MOTOR_20261130_000000000000.csv`

Mandatory rule for every future cancel-waiting build: exclude the complete order item when any
matching C# row already exists in `SAP_LIVE_FULL`; do not release it as cancel-waiting. A candidate
builder must prove zero such intersections before its canonical pre-export gate can pass.

## Authorized eligible-file upload — 2026-11-30 18:18:39 ICT

Under Boat's explicit authorization, “create the interface files and put them in the bucket,”
Claude Code independently verified and copied the eligible V3 file to:

`gs://interface-file/RCB_NONMOTOR/INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_R2B_ELIGIBLE_20261130_V3.csv`

The verified source SHA-256 was
`b0a19be95eb4a71e88388b3ceb03920038821ceab836a479aa417e3ad76a8b7b`.
The verification found 91 new postings: 90 with PaymentDate `01112026` and one with PaymentDate
`29112026`; 579 mirrored rows had zero InvoiceNo, PaymentDate, or ActualReceived differences;
and every new posting amount equalled a `NO_SAP_DOC` charge amount. One new row differs from SAP's
pending expected amount. The cancel-waiting V3 file was **not** uploaded and remains shadow-only.

## Valid gated V3 shadow files

| File | Rows | New postings | Items | THB (item grain) | SHA-256 |
|---|---:|---:|---:|---:|---|
| `INSURANCE_RCL_02_NEWPAYMENT_RECOVERY_R2B_ELIGIBLE_NONMOTOR_20261130_V3_000000000000.csv` | 777 | 91 | 90 | 134,918.30 | `b0a19be95eb4a71e88388b3ceb03920038821ceab836a479aa417e3ad76a8b7b` |
| `INSURANCE_RCL_02_NEWPAYMENT_RECOVERY_R2B_CANCEL_WAITING_20261130_V3_000000000000.csv` | 50 | 5 | 5 | 9,914.20 | `5525d97a24461ea0bd82f269473fb3ee54163253594d0df4029048ed0dd2bd9e` |

Prefix: `gs://rcb-bronze-zone/SAP/recovery_shadow/20261130/`.

New postings retain the CarePay date in snapshot-only `real_charge_date` and use the live `vw_sap_period_lock_rule`: a real date outside the active open month is clamped to its first day (`01112026` at build time). Mirrored Paid rows use SAP InvoiceNo, PaymentDate, and ActualReceived verbatim. The audit column is not in either CSV.

## Proof and gate

`sql/operator/20261130_verify_r2b_partial_snapshot_v3.sql` ran through the cost wrapper (dry-run 99,680,252 bytes).

| Disposition | New postings | PaymentDate month | Mirrored rows | InvoiceNo diffs | PaymentDate diffs | ActualReceived diffs |
|---|---:|---|---:|---:|---:|---:|
| ELIGIBLE | 91 | 11/2026 | 579 | 0 | 0 | 0 |
| CANCEL_WAITING_ON_PAID | 5 | 11/2026 | 30 | 0 | 0 | 0 |

Canonical gate PASS: exact explicit 56-column order; unique `(OrderItem,Period)`; complete `1..TotalPeriods` spines; Paid/Pending only; required identifiers/codes; parseable DDMMYYYY dates; PolicyNo length; no SQL/literal NULL required values; population and holds conserved. Two Motor items remain held `INCOMPLETE_SPINE` (THB 4,706.30).

## Production target disposition

- **Uploaded by Claude Code at 2026-11-30 18:18:39 ICT under Boat's explicit authorization:** `gs://interface-file/RCB_NONMOTOR/INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_R2B_ELIGIBLE_20261130_V3.csv`
- **Not uploaded:** `gs://interface-file/RCB_NONMOTOR/INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_R2B_CANCEL_WAITING_20261130_V3.csv`

Evidence: live `rcb-nonmotor-order-payment-sap-bucket-1` revision 519 is active with `extract_and_store`; the deployed inventory maps NonMotor step 04 to `RCL_NonMotor_process_2_newpayment` in `RCB_NONMOTOR`. Recorded precedents are `gs://interface-file/RCB_NONMOTOR/INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_20260725.csv` and recovery `gs://interface-file/RCB_MOTOR/INSURANCE_RCB_01_CREATE_RECOVERY_20260930_232138.csv` (`docs/knowledge/30_SAP_CHANGELOG.md`). The live source bundle returned 403, so the conclusion uses live config plus recorded produced objects.

Byte comparison with the real September recovery CSV: production and both V3 files are UTF-8 without BOM, LF-only, header plus 56 columns on every row, with standard minimal CSV quoting. Claude Code independently verified the eligible file before its authorized upload. Await item-level Paid acknowledgement before any cancel-waiting sequencing. Codex did not upload to production.


## Batch 2 — manual charge-driven SAP-row recovery

Snapshot `R2B-20261130-BATCH2-V1` was frozen at 2026-11-30 18:45:56 ICT in the existing immutable snapshot/hold tables after DDL 121 created the shadow manifest. The conserved input was 89 items: 87 uncovered (`60 ELIGIBLE + 27 CANCEL_WAITING_ON_PAID`) plus retry items `L80339419-V1` and `L80471924-V1`. Every released row starts from its non-C# `SAP_LIVE_FULL` row; static values remain SAP values. No `gs://interface-file/**` write occurred.

| Shadow file | Rows | Items | New postings | THB | SHA-256 | Recommended production target |
|---|---:|---:|---:|---:|---|---|
| `INSURANCE_RCB_04_RCL_MOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_R2B_BATCH2_ELIGIBLE_MOTOR_20261130_000000000000.csv` | 0 | 0 | 0 | 0.00 | `85dbbfb6d580d73b9a9cc611c8601a77c3692316a40521978a3de8d1085eb256` | `gs://interface-file/RCB_MOTOR/INSURANCE_RCB_04_RCL_MOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_R2B_BATCH2_ELIGIBLE_MOTOR_20261130.csv` |
| `INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_R2B_BATCH2_ELIGIBLE_NONMOTOR_20261130_000000000000.csv` | 0 | 0 | 0 | 0.00 | `85dbbfb6d580d73b9a9cc611c8601a77c3692316a40521978a3de8d1085eb256` | `gs://interface-file/RCB_NONMOTOR/INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_R2B_BATCH2_ELIGIBLE_NONMOTOR_20261130.csv` |
| `INSURANCE_RCB_04_RCL_MOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_R2B_BATCH2_CANCEL_WAITING_MOTOR_20261130_000000000000.csv` | 15 | 3 | 4 | 8,849.27 | `c69b27c56e378e4f8906bd435c3794e1daae1634f51c8efb7710ea139afbdfb6` | `gs://interface-file/RCB_MOTOR/INSURANCE_RCB_04_RCL_MOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_R2B_BATCH2_CANCEL_WAITING_MOTOR_20261130.csv` |
| `INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_R2B_BATCH2_CANCEL_WAITING_NONMOTOR_20261130_000000000000.csv` | 0 | 0 | 0 | 0.00 | `85dbbfb6d580d73b9a9cc611c8601a77c3692316a40521978a3de8d1085eb256` | `gs://interface-file/RCB_NONMOTOR/INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_R2B_BATCH2_CANCEL_WAITING_NONMOTOR_20261130.csv` |

All four shadow objects are under `gs://rcb-bronze-zone/SAP/recovery_shadow/20261130/`. The three zero-row files contain the exact 56-column header only; they are retained to make the four requested partitions explicit and must not be uploaded as production payloads.

| Disposition / route / hold code | Items | Three sample order items |
|---|---:|---|
| CANCEL_WAITING / Motor / `INVOICE_FORM_NOT_DERIVABLE` | 3 | `L79303807-V1`, `L80293854-V1`, `L80475224-V1` |
| CANCEL_WAITING / Motor / `MULTI_DOC_PERIOD` | 1 | `L80663727-V1` |
| CANCEL_WAITING / NonMotor / `MULTI_DOC_PERIOD` | 1 | `L81027263-1` |
| CANCEL_WAITING / NonMotor / `PRE_EXPORT_GATE` | 19 | `L79021699-1`, `L79157509-1`, `L79180940-1` |
| ELIGIBLE / Motor / `INVOICE_FORM_NOT_DERIVABLE` | 1 | `L81078898-V1` |
| ELIGIBLE / Motor / `MULTI_DOC_PERIOD` | 2 | `L80339419-V1`, `L80471924-V1` |
| ELIGIBLE / NonMotor / `MULTI_DOC_PERIOD` | 25 | `L79599391-1`, `L79654322-1`, `L79675335-1` |
| ELIGIBLE / NonMotor / `PRE_EXPORT_GATE` | 34 | `L79445141-1`, `L79618922-1`, `L79678885-1` |

No `INCOMPLETE_SPINE`, `SAME_PERIOD_SECOND_CHARGE`, `REFUND_EVIDENCE`, `TEST_CUSTOMER`, `OUT_OF_YEAR_SCOPE`, or `NO_CHANNEL_PRECEDENT` holds remained in the authorized 89-item boundary. `PRE_EXPORT_GATE` is whole-item quarantine for an existing SAP base row that fails the canonical required-value/status/date/PolicyNo rules; SAP static values were not invented or repaired. Both requested Motor retries are now held `MULTI_DOC_PERIOD`, not their earlier `INCOMPLETE_SPINE` classification.

Canonical gate and proof query `sql/operator/20261130_verify_r2b_batch2_snapshot.sql` dry-ran at 8,234,373,415 bytes and passed: exact 56-column exports; 15 rows / 3 items; unique `(OrderItem,Period)`; complete spines; Paid/Pending vocabulary; 4 new postings totaling THB 8,849.27, all in 11/2026 and all equal to a `NO_SAP_DOC` charge amount; 3 mirrored SAP Paid rows with zero InvoiceNo, PaymentDate, or ActualReceived differences.
