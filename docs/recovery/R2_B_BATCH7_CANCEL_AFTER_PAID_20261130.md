# R2-B Batch 7 — cancel after Paid (2026-11-30)

Status: **SHADOW BUILT; PRODUCTION UPLOAD NOT PERFORMED**.

Boat instructed “create the Cancel file for the 5 items now” after the dependent Paid file was
uploaded at 20:17 ICT. Snapshot `R2B-20261130-BATCH7-CANCEL-AFTER-PAID-V1` is immutable in
`sap_integration_v3.r2b_recovery_candidate_snapshot`.

## New operating fact and rule proposal

Boat confirmed on 2026-11-30 that SAP imports bucket objects in **filename order within the same
hourly pull**. Dependent files may therefore be uploaded together when their filenames enforce the
dependency: Paid before Cancel, and cancel-change before Paid-using-credit-shell.

**Proposed paragraph for `docs/AGENT_RULES.md` (Claude Code to merge):** Boat 2026-11-30 — SAP
imports files from the production bucket in filename order within the same hourly pull. Dependent
files may be delivered in one pull only when their production basenames sort in the required
execution order: Paid before Cancel; cancel-change before Paid-using-credit-shell. The pre-export
gate must prove the dependency and the operator must verify the final basenames lexicographically
before upload. This sequencing rule does not waive validation, approval, or pickup/import-result
evidence requirements.

## Exact boundary and CareOS proof

The exact five order items are `L78532486-1`, `L79536764-1`, `L79603084-1`, `L79865548-1`, and
`L79996868-1`. Live read-only job
`bqjob_r3cc723028ed62b54_000001a22cb0e591_1` verified all five from
`sap_integration_v3.recon_cancel_sap_state` (whose source is item-level CareOS D1): each has
`cancel_basis=CANCEL_TIME`, `flow=PLAIN_CANCEL`, `TotalPeriods=10`, and
`PAID_NOT_POSTED_BEFORE_CANCEL`. DDL 140 additionally asserted directly that each matching
`careos.careos_order_items` row satisfies `is_cancelled IS TRUE OR cancel_time IS NOT NULL`.
All five are RCL NonMotor Health items with the canonical Health `-1` suffix; Motor mandatory /
voluntary `-M` / `-V` suffixes do not apply.

## Accepted SAP C# precedents

Read-only jobs `bqjob_r3cc723028ed62b54_000001a22cb0e591_1` and
`bqjob_r5bcf00f843f9ea8_000001a22cb1d718_1` verified two accepted RCL NonMotor Health
10-period cancel spines in `sap_integration_v2.SAP_LIVE_FULL`:

- `L79157509-1`: C# DocEntries **2542710–2542719**, insurer file code `N079` (SAP
  `NonMSIG-N079`), status `Cancelled`, zero refund columns, BatchRunDate `14102026`.
- `L79416865-1`: C# DocEntries **2562493–2562502**, insurer file code `N017` (SAP
  `NonVRY-N017`), status `Cancelled`, zero refund columns, BatchRunDate `27102026`.

These precedents retain the complete `1..TotalPeriods` spine. Paid periods retain their original
InvoiceNo, PaymentDate, ActualReceived, PaymentMethod, and PaymentChannel. Pending periods retain
the installment ActualReceived/ExpectedReceived amounts but have empty InvoiceNo, PaymentDate,
PaymentMethod, and PaymentChannel in file form. The Batch 7 output follows that accepted shape:
`OrderID=C#<order>`, status `Cancelled`, refunds `0`, file-form insurer code `N079` or `N017`, and
file-run BatchRunDate `30112026`.

## Immutable build and canonical proof

DDL `140_r2b_batch7_cancel_after_paid_snapshot.sql` inserted 50 rows and zero holds in job
`bqjob_r6915d4bb59143028_000001a22cb787a6_1`. The source is exactly the five complete spines in
immutable Paid snapshot `R2B-20261130-PARTIAL-V3`; each item has exactly one dependent Paid row
with PaymentDate `01112026`. The newly Paid periods use that Paid-file row's InvoiceNo,
PaymentDate, and ActualReceived. Other Paid-period payment fields equal SAP verbatim. Every
non-cancel-specific output field equals the corresponding immutable Paid-file field.

Canonical proof job `bqjob_r3ef4614b3d62fca9_000001a22cba0434_1` passed:

- exact explicit 56-column contract; 50 rows, five items;
- one unique row per `(OrderItem, Period)` and complete `1..10` spine for every item;
- zero existing C# rows for the five items in `SAP_LIVE_FULL` at proof time;
- five dependent Paid rows, each with PaymentDate `01112026`;
- zero InvoiceNo, PaymentDate, or ActualReceived differences from the Paid file;
- zero differences in pre-existing Paid payment fields versus SAP;
- zero holds; no required field lacked precedent;
- total Paid amount reversed: **THB 68,372.60**.

Per-item reversed amount: `L78532486-1` THB 6,645.00; `L79536764-1` THB 14,745.60;
`L79603084-1` THB 17,064.00; `L79865548-1` THB 15,168.00; `L79996868-1` THB 14,750.00.

## Shadow file and production recommendation

Shadow export job `bqjob_r14be37859a7858fc_000001a22cbabd69_1` wrote only:

`gs://rcb-bronze-zone/SAP/recovery_shadow/20261130/INSURANCE_RCL_03_RCL_NONMOTOR_CANCEL_RECOVERY_R2B_BATCH7_CANCEL_AFTER_PAID_20261130_000000000000.csv`

Local byte/CSV verification found 56 columns, 50 rows, five complete spines, status `Cancelled`
on every row, BatchRunDate `30112026`, and SHA-256
`14a20fbbb44ad257a9e49fad5131d242299c2eaf4cf3ed96c855b7fdb0933e1e`.

Recommended production target (recommendation only; not written):

`gs://interface-file/RCB_NONMOTOR/INSURANCE_RCL_03_RCL_NONMOTOR_CANCEL_RECOVERY_R2B_BATCH7_CANCEL_AFTER_PAID_20261130.csv`

The basename matches the established RCL NonMotor cancel type used by Batch 5 and sorts after the
uploaded Paid basename
`INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_R2B_CANCEL_WAITING_20261130_V3.csv`
because `INSURANCE_RCL...` sorts after `INSURANCE_RCB...`. Live exporter
`rcb-nonmotor-order-payment-sap-bucket-1` revision 519 was ACTIVE when checked, with entry point
`extract_and_store`; its deployed source bundle remained inaccessible (HTTP 403), so the precise
cancel basename is supported by the already reviewed Batch 5 production mapping rather than an
unavailable source-code download. No `gs://interface-file/**` write occurred.

The verified URI/count/hash manifest was recorded by job
`bqjob_r5ea7ff605101b673_000001a22cbb9a87_1`.
