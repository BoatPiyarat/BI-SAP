# R2-B uncovered diagnosis — 2026-11-30

Status: **DIAGNOSED; NO ADAPTER BUILT**. Population is the 87 authorized `PERIOD_PENDING` order items absent from the two reviewed live new-payment views. Query timestamp: 2026-11-30 09:07:34 UTC; job `bqjob_r31308ccffe52f18f_000001a22bb5a192_1`; dry-run estimate 10,381,589,130 bytes. Live view definitions were captured with `bq show --format=prettyjson` on 2026-11-30 before the query. Counts are item grain. No customer names are stored here.

## Cause classification

| Cause | Motor | NonMotor | Total | Three sample order items | Exact live predicate / seam |
|---|---:|---:|---:|---|---|
| `CANCEL_FILTER` | 7 | 20 | 27 | `L78026438-V1`, `L79021699-1`, `L79157509-1` | Motor `eligible_newpayment_items`: `order_item.is_cancelled IS NOT TRUE AND order_item.cancel_time IS NULL`. NonMotor final base: `NOT EXISTS (SELECT 1 FROM cancelled c WHERE c.U_OrderItem = combine.OrderItem)`, where `cancelled` includes `STARTS_WITH(COALESCE(U_OrderID,''),'C#') OR LOWER(TransactionStatus) IN ('cancelled','cancelled (change order / rejected)')`. These items are intentionally absent even though R2-B authorizes Paid-before-Cancelled recovery. |
| `REVIEWED_ELIGIBILITY_OR_SPINE_CHAIN` | 1 | 59 | 60 | `L81078898-V1`, `L79445141-1`, `L79599391-1` | Motor must survive `paid_by_period.product='products/car-insurance'`, `InsuranceType!='MOTOR_TYPE_COMPULSORY'`, active-item predicates, `interface.InsuranceGroup='Motor'`, and the source deduplication. NonMotor must enter `newpayment` through the inner join of `RCL 05-1_paid by period_NonMotor` to `SAP_LIVE_FULL` with SAP status Paid and charge date `BETWEEN '2025-11-01' AND '2026-12-31'`, then enter `RCL_HEALTH`, and finally pass the item-spine predicates `null_periods=0`, `null_totals=0`, one TotalPeriods, `row_count=distinct_periods=total_periods`, `min_period=1`, `max_period=total_periods`, and zero invalid statuses. The live views do not persist which conjunct rejected an absent item; the item-level anti-join proves this predicate family is the omission seam, not an export or GCS loss. |

Total: 60 eligible + 27 cancel-waiting = 87 uncovered items. This exactly reconciles the authorized population: eligible 152 items = 92 covered + 60 uncovered; cancel-waiting 32 items = 5 covered + 27 uncovered. The earlier 162/37 numbers are charge grain and must not be compared directly to item-grain counts.

## Why this likely explains SAP Pending

The reviewed views are item/spine-driven, while R2-B starts from successful charge grain. A successful charge can therefore leave SAP Pending when its item is rejected by the active/cancel filter or never enters/survives the upstream eligibility and complete-spine chain. The legacy view returns no durable rejection row, so the charge is silently absent from the nightly new-payment file. The R2-B anti-join demonstrates that exact behavior for all 87 items; it does not claim the 60-item second family has one homogeneous data defect, because the live view does not expose per-conjunct provenance.

## Fallback-adapter proposal for later review

If Boat later approves an adapter, build a new v3 charge-driven diagnostic adapter—not a replacement legacy view—that starts from immutable successful-charge identities, joins the current SAP Pending document and canonical schedule, emits one explicit rejection code per live predicate (`CANCEL_REQUIRES_PAID_FIRST`, `NO_PRIOR_PAID_JOIN`, `MISSING_RCL_HEALTH`, `EMPTY_INSTALLMENT_DETAIL`, `INCOMPLETE_SPINE`, `SAME_PERIOD_SECOND_CHARGE`, `CHANGE_CHAIN_UNRESOLVED`), and constructs a candidate only when the full `1..TotalPeriods` spine and immutable SAP InvoiceNo can be proved. Review its zero-silent-drop conservation and per-cause samples before any export. This proposal was not implemented in R2-B.
