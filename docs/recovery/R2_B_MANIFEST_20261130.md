# R2-B manifest — 2026-11-30

State: **PARTIAL_V3_SHADOW_WRITTEN; NO SAP UPLOAD**. Snapshot `R2B-20261130-PARTIAL-V3` is immutable in `sap_integration_v3.r2b_recovery_candidate_snapshot`. Build/export: 2026-11-30 10:56 UTC. Population and two holds are unchanged from V2. No `gs://interface-file/**` write.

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

## Recommended production targets — not written

- `gs://interface-file/RCB_NONMOTOR/INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_R2B_ELIGIBLE_20261130_V3.csv`
- `gs://interface-file/RCB_NONMOTOR/INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_R2B_CANCEL_WAITING_20261130_V3.csv`

Evidence: live `rcb-nonmotor-order-payment-sap-bucket-1` revision 519 is active with `extract_and_store`; the deployed inventory maps NonMotor step 04 to `RCL_NonMotor_process_2_newpayment` in `RCB_NONMOTOR`. Recorded precedents are `gs://interface-file/RCB_NONMOTOR/INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_20260725.csv` and recovery `gs://interface-file/RCB_MOTOR/INSURANCE_RCB_01_CREATE_RECOVERY_20260930_232138.csv` (`docs/knowledge/30_SAP_CHANGELOG.md`). The live source bundle returned 403, so the conclusion uses live config plus recorded produced objects.

Byte comparison with the real September recovery CSV: production and both V3 files are UTF-8 without BOM, LF-only, header plus 56 columns on every row, with standard minimal CSV quoting. Claude Code must verify this commit/snapshot/hashes before upload, send eligible first, and await item-level Paid acknowledgement before cancel-waiting sequencing. Codex did not upload to production.
