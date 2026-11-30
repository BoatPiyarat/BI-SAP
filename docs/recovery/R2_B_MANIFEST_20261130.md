# R2-B manifest — 2026-11-30

State: **CANCEL FILES POSTED; ONE CANCEL REQUIRES MANUAL JV; BOTH SKIPPED-PERIOD PAID FILES POSTED NOTHING; FURTHER SKIPPED-PERIOD FILES STOPPED PENDING AWARE**. Snapshot `R2B-20261130-PARTIAL-V3` is immutable in `sap_integration_v3.r2b_recovery_candidate_snapshot`. Build/export: 2026-11-30 10:56 UTC. Population and two holds are unchanged from V2.


## Refreshed SAP row-level result — 2026-11-30 22:51 ICT

- Claude Code ran `sap-extract-job-9qfqr` plus the loader at 22:51 ICT. `SAP_LIVE_FULL` therefore
  reflects SAP through approximately 22:50 ICT.
- Corrected cancellation files posted: LogID `23924` created 50 `C#` rows for the five items
  (JEs `261111077` and `261110556`); LogID `23922` created the `C#` row for `L79919650-M1`.
- LogID `23923` for `L78637687-M1` failed ODBC `-2035`. The charge and CMI policy number are
  already reused by active replacement `L80756545-M1` (DocEntry `2513098`). This cannot be fixed
  in an interface file. Aware was asked for a manual JV, matching the 2026-10-27 case.
- Paid LogIDs `23915` and `23920` returned file-level `Status: success` but posted no rows: neither
  result log contains JE RefNo lines, and all 90 plus 5 target periods remain Pending in SAP. The
  single `29112026` row is Paid, most likely through the normal V2 file.
- These are skipped-period attempts: a Pending period precedes already-Paid later periods, mostly
  carrying July 2026 money. The historical check found only approximately 22 successes ever,
  including `L78934268-1` Period 3 / DocEntry `1955144` on 2026-02-27 and `L80100211-V1` Period 2 /
  DocEntry `2274830` on 2026-07-31; none occurred after 2026-07-31. Root cause is unknown and Boat
  sent the question to Aware.
- **Evidence rule:** file-level `Status: success` is not posting proof. Require both JE RefNo lines
  in the result log and the posted SAP row state. Do not build more skipped-period Paid files until
  Aware answers.

## SAP result and corrected cancellation files — 2026-11-30 22:15 ICT

- Upload LogID `23915` succeeded for the Batch 1 eligible Paid file.
- Upload LogID `23920` succeeded for the cancel-waiting Paid file: 5 items.
- Upload LogIDs `23918`, `23919`, and `23921` failed every row in the three cancellation files
  with `Cancelled order first period in DB must be Status Paid before`. No row from those failed
  files posted.
- Root cause: the files carried `OrderID` as `C#<order>`. Live V2 cancellation views emit the
  plain order ID; SAP adds `C#` only to the stored cancellation row. The prefixed file value made
  SAP unable to locate the Paid predecessor.
- Claude Code changed only the affected OrderID field, byte-exact otherwise, and re-uploaded at
  21:51 ICT using the required `INSURANCE_RCB_` production prefix:
  - `gs://interface-file/RCB_MOTOR/INSURANCE_RCB_02_RCB_MOTOR_PROCESS_2_CANCEL_NEW_RECOVERY_R2B_BATCH5_20261130_V2.csv`
  - `gs://interface-file/RCB_MOTOR/INSURANCE_RCB_07_RCL_MOTOR_PROCESS_3_CANCEL_RECOVERY_R2B_BATCH5_20261130_V2.csv`
  - `gs://interface-file/RCB_NONMOTOR/INSURANCE_RCB_05_RCL_NONMOTOR_PROCESS_3_CANCEL_RECOVERY_R2B_BATCH7_AFTER_PAID_20261130_V2.csv`
- SAP picked up all three corrected files at approximately 22:15 ICT; import results remain
  pending. Batch 7 source work is on branch `v3lite/recovery-b-20261130`, commit `11c9bbf`.
- Boat confirmed SAP processes files in filename order within one hourly pull. Paid then Cancel,
  and cancel-change then Paid-credit-shell, may share a pull only when their names sort in that
  order.
- Known visibility limitation: `SAP_LIVE_FULL` reloads once daily around 01:00 ICT, so imports
  made today are not visible to the 21:00 chain.

## SAP operational update — 2026-11-30 20:17 ICT

- SAP imported the Batch 1 eligible file under Upload LogID `23915`, status `success`, at
  **19:31 ICT**. Row-level confirmation remains pending tonight's extract; this is not yet a
  row-level SAP posting acknowledgement.
- Claude Code verified and uploaded the two Batch 5 cancel files at **19:41 ICT**, under Boat's
  authorization:
  - `gs://interface-file/RCB_MOTOR/INSURANCE_RCB_02_RCB_MOTOR_PROCESS_2_CANCEL_NEW_RECOVERY_R2B_BATCH5_20261130.csv`
  - `gs://interface-file/RCB_MOTOR/INSURANCE_RCB_07_RCL_MOTOR_PROCESS_3_CANCEL_RECOVERY_R2B_BATCH5_20261130.csv`
- SAP downloaded both Batch 5 cancel files at **20:15 ICT**. Download is pickup evidence, not
  row-level import acknowledgement.
- Claude Code verified and uploaded the V3 cancel-waiting Paid file (5 items, THB 9,914.20) at
  **20:17 ICT**, under Boat's authorization:
  `gs://interface-file/RCB_NONMOTOR/INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_R2B_CANCEL_WAITING_20261130_V3.csv`.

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


## Batch 5 — manual cancellation recovery

Snapshot `R2B-20261130-BATCH5-CANCEL-V1` was frozen after refreshing
`recon_cancel_sap_state` for 2026-01-01..2026-11-30. Refresh job
`bqjob_r1c77750ea493c5c0_000001a22c69804b_1` completed successfully. The refreshed scope conserved
79 items: 73 `ACTIVE_IN_SAP` and 6 `PARTIALLY_CANCELLED`; the 4 `CANCEL_REJECTED` items were
excluded because Paid must post first.

Live legacy definitions were read from `sap_view.INFORMATION_SCHEMA.VIEWS` at
**2026-11-30 19:22:28 ICT**, job `bqjob_r13d045333b2eca94_000001a22c6813a4_1`:

- `sap_view.RCB_Motor_process_2_cancel_new` requires item `cancel_time` in 2026, zero prior C# or
  Cancelled evidence, no Test name, a complete `1..TotalPeriods` spine, Paid period 1, only
  Paid/Pending predecessors, consistent EIR, and no CareOS-successful/SAP-Pending period.
- `sap_view.RCL_Motor_process_3_cancel` requires non-null item `cancel_time`, `TotalPeriods > 1`,
  non-RCB channel, no prior RCL C#/Cancelled item, and excludes `_2`, `_X`, 2023, and 2024 rows.
- `sap_view.RCB_NonMotor_process_2_cancel` is currently a change-order **new active order** create
  path (`is_cancelled IS NOT TRUE` and `cancel_time IS NULL`), not a cancellation producer; it
  therefore cannot emit these cancelled items.

The manual builder records the failed predicate as a hold code. Items cancelled on 2026-11-28 or
later are `IN_TRANSIT` and left to the nightly V2 run. Older items fail closed for an existing C#
row, unresolved change chain, or Paid-before-cancel dependency. Only two older items have zero C#
rows, a complete one-document spine, valid Paid predecessor, known refund values, and accepted C#
precedent for the same RCB/RCL × Motor × M1 class.

### Shadow files

| Shadow file | Rows | Items | THB reversed | SHA-256 | Recommended production target |
|---|---:|---:|---:|---|---|
| `INSURANCE_RCB_02_RCB_MOTOR_PROCESS_2_CANCEL_NEW_RECOVERY_R2B_BATCH5_20261130_000000000000.csv` | 1 | 1 | 645.21 | `a9a56fccaf3d4b18b107db3335ac413e22332f01d16fe7731583fd7415d38f4e` | `gs://interface-file/RCB_MOTOR/INSURANCE_RCB_02_RCB_MOTOR_PROCESS_2_CANCEL_NEW_RECOVERY_R2B_BATCH5_20261130.csv` |
| `INSURANCE_RCB_07_RCL_MOTOR_PROCESS_3_CANCEL_RECOVERY_R2B_BATCH5_20261130_000000000000.csv` | 1 | 1 | 645.21 | `83d9886a51c22d1c8b025ac91cabad554bdcbc92d8d67a4b5836dd2c4406a6c0` | `gs://interface-file/RCB_MOTOR/INSURANCE_RCB_07_RCL_MOTOR_PROCESS_3_CANCEL_RECOVERY_R2B_BATCH5_20261130.csv` |
| `INSURANCE_RCB_02_RCB_NONMOTOR_PROCESS_2_CANCEL_RECOVERY_R2B_BATCH5_20261130_000000000000.csv` | 0 | 0 | 0.00 | `85dbbfb6d580d73b9a9cc611c8601a77c3692316a40521978a3de8d1085eb256` | `gs://interface-file/RCB_NONMOTOR/INSURANCE_RCB_02_RCB_NONMOTOR_PROCESS_2_CANCEL_RECOVERY_R2B_BATCH5_20261130.csv` |
| `INSURANCE_RCL_03_RCL_NONMOTOR_CANCEL_RECOVERY_R2B_BATCH5_20261130_000000000000.csv` | 0 | 0 | 0.00 | `85dbbfb6d580d73b9a9cc611c8601a77c3692316a40521978a3de8d1085eb256` | `gs://interface-file/RCB_NONMOTOR/INSURANCE_RCL_03_RCL_NONMOTOR_CANCEL_RECOVERY_R2B_BATCH5_20261130.csv` |

All objects are under `gs://rcb-bronze-zone/SAP/recovery_shadow/20261130/`. The two zero-row files
contain the exact 56-column header. No `gs://interface-file/**` object was written.

Released rows are `L79919650-M1` (RCB Motor plain cancel) and `L78637687-M1` (RCL Motor change-order
cancel), each Period 1/1 and THB 645.21. The original shadow files incorrectly carried OrderID
values `C#L79919650` and `C#L78637687`; SAP rejected them under LogIDs `23918` and `23919`, with no
row posted. The corrected V2 files carry plain OrderID values `L79919650` and `L78637687`, as the
live V2 views do; SAP adds `C#` only to accepted stored cancellation rows. InsurerCode is file form
`7` / `31`; refund columns are proven zero. Canonical gate
job `bqjob_r5476a4bf061433f1_000001a22c72ff6f_1` passed exact grain, full spine, status/date/
PolicyNo/required-value rules, and zero existing-C# intersection.

### Holds

| Hold code | Items | Three sample order items |
|---|---:|---|
| `CHANGE_ORDER_CHAIN_UNRESOLVED` | 9 | `L77754975-1`, `L79449910-M1`, `L79449910-V1` |
| `EXISTING_C_ROWS` | 18 | `L73808892-V1`, `L78008785-V1`, `L78864006-V1` |
| `IN_TRANSIT` | 48 | `L77741605-V1`, `L78077884-1`, `L78576486-1` |
| `PAID_NOT_POSTED_BEFORE_CANCEL` | 2 | `L78532486-1`, `L81027263-1` |

No item reached `REFUND_AMOUNT_UNKNOWN`, `MUST_END_AT_TOTALPERIOD`, `MULTI_DOC_PERIOD`,
`PREDECESSOR_STATUS_INVALID`, or `NO_PROVEN_PRECEDENT`; those gates remain enforced by the builder.

### Accepted precedent evidence

Direct `SAP_LIVE_FULL` query job `bqjob_r749fe5d09c730f0e_000001a22c762b24_1` found accepted C#
rows in all six RCB/RCL × suffix classes within the same 79-item cohort. Relevant M1 precedents:
RCB 3 rows/items through DocEntry 2627434 (`L79603486-M1`, `L81255724-M1`, `L81257867-M1`);
RCL 1 row/item through DocEntry 2627422 (`L81254614-M1`). The released rows copy the real SAP
predecessor shape, change only the reviewed cancel fields, preserve the complete period spine, and
use the same 56-column positional contract as the latest production cancel exports.

### In-transit list (48)

`L77741605-V1`, `L78077884-1`, `L78576486-1`, `L78847217-V1`, `L78874074-V1`,
`L78918044-V1`, `L78942284-1`, `L79155212-V1`, `L79171335-1`, `L79190445-1`,
`L79202900-1`, `L79203188-1`, `L79228911-V1`, `L79263915-V1`, `L79354214-1`,
`L79663281-1`, `L79895495-V1`, `L80059201-1`, `L80309804-1`, `L80332115-1`,
`L80358657-1`, `L80358659-1`, `L80373876-V1`, `L80418668-1`, `L80452573-1`,
`L80572382-V1`, `L80640822-V1`, `L80663602-V1`, `L80768797-1`, `L80776327-1`,
`L80776329-1`, `L80821425-1`, `L80826118-1`, `L80827056-1`, `L80867725-1`,
`L80884707-V1`, `L80902268-1`, `L81014600-V1`, `L81025989-1`, `L81035692-V1`,
`L81109735-V1`, `L81188264-V1`, `L81233557-V1`, `L81235267-1`, `L81254614-M1`,
`L81254614-V1`, `L81257867-M1`, `L81259711-V1`.

## Batch 6 — changed orders

Step A deployed and built `sap_integration_v3.recon_change_order_sap_state` for 2026-09-01
through 2026-11-30. November contains 765 CareOS item chains; 144 are strictly fully reflected,
621 are not fully reflected, and 26 of those are `IN_TRANSIT`. Snapshot
`R2B-20261130-BATCH6-CHANGE-V1` holds all 77 November missing-new-item chains: 57
`REPLACEMENT_ITEM_NOT_MAPPED`, 7 `LIVE_V2_NO_ROW_FUNDING_NOT_PROVEN`, 1
`RCL_ROUTE_EXCLUDED_FROM_RCB04`, and 12 missing-and-`IN_TRANSIT`.

No payload row passed. Two zero-row exact-56-column files were written only under
`gs://rcb-bronze-zone/SAP/recovery_shadow/20261130/`, each with SHA-256
`85dbbfb6d580d73b9a9cc611c8601a77c3692316a40521978a3de8d1085eb256`. Their names use steps
02 and 08 so cancel-change sorts before RCL credit-shell Paid. No production object was written.
Full evidence: `docs/evidence/change_order_recon_20261130/RESULTS.md`.

## Batch 8 — orders in CareOS but absent from SAP

Snapshot `R2B-20261130-BATCH8-CREATE-V1` released 4 RCB Motor rows / 2 orders / THB 85,786.13 and held all other older orders. Population: 769 charge-driven base orders plus 8 Batch 6 chains across 7 orders = 776 unique orders; 766 are IN_TRANSIT. The stated 94 converted-lead subset did not reproduce: live joins returned 766. Four shadow CSVs passed 56-column readback; three are header-only. Holds: 1 RCL NonMotor `PAID_PAYMENT_DATE_BLANK`; 5 Motor chains `CHANGE_ORDER_CREATE_ROUTE_EXCLUDED`; 3 NonMotor chains `MISSING_POLICY_OR_QC_UPSTREAM`; 766 IN_TRANSIT. Files, hashes, targets, predicates, samples, and full list: `docs/evidence/batch8_create_20261130/RESULTS.md`. Batch 6 random-20: 1 genuine SAP channel error, 19 over-strict/unproven; no files or live classifier change.

Claude Code review disposition on 2026-12-01: **NOT UPLOADED**. Orders `L79187725` and
`L79311844` were charged on 2026-11-30 and all four proposed rows are currently produced by live
`sap_view.RCB_Motor_process_create`; the normal V2 run will send them. Uploading the recovery file
would duplicate the create. Mandatory rule for future create recovery batches: exclude every order
currently produced by the applicable live create view before release. No Batch 8 production object
was written.

## Group A — `EXTRA_CHARGE_PERIOD_PAID`

**NOT UPLOADED.** Claude Code's period-level comparison against `SAP_LIVE_FULL` data as of
2026-11-30 22:50 ICT found that the charge-level matcher materially over-reported Group A as
`NO_SAP_DOC`: 2,238 of 2,426 charges / THB 32,158,898.57 of THB 33.46M are in `(order, period)`
cells where the sum of all CareOS successful charges equals SAP non-C# Paid ActualReceived within
THB 10. Approximately 82 charges / THB 303,085 are cells where SAP Paid equals only the already
matched charges; 61 / THB 566,643 have other differences; 39 / THB 383,017 have SAP Paid greater
than CareOS; and 6 / THB 46,834 are cells where SAP holds this charge while its sibling is the
missing charge. These figures are classification evidence, not authorization to upload or an
accounting-loss statement. Classification work is on branch `v3lite/recovery-b-20261130`, commits
`88389c9` and `d8393c9`.
