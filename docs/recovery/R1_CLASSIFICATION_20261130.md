# R1 missing-charge classification — 2026-11-30

Source: `sap_integration_v3.recovery_missing_charge_class`, snapshot **2026-11-30 02:12:43 UTC / 09:12:43 ICT**. Scope: charge dates 2026-01-01..2026-11-27. All money is **PROVISIONAL** pending SAP-side proof. No interface files were created.

| Month | Class | Charges | THB |
|---|---|---:|---:|
| 2026-01 | AMBIGUOUS_EXACT | 10 | 20,500.40 |
| 2026-01 | AMBIGUOUS_POSITIONAL | 41 | 574,800.84 |
| 2026-01 | EXTRA_CHARGE_PERIOD_PAID | 228 | 3,062,107.22 |
| 2026-01 | PERIOD_PENDING | 6 | 10,208.71 |
| 2026-02 | AMBIGUOUS_POSITIONAL | 53 | 631,521.71 |
| 2026-02 | EXTRA_CHARGE_PERIOD_PAID | 188 | 2,296,584.59 |
| 2026-02 | PERIOD_PENDING | 7 | 13,922.93 |
| 2026-03 | AMBIGUOUS_EXACT | 4 | 7,290.02 |
| 2026-03 | AMBIGUOUS_POSITIONAL | 27 | 489,428.82 |
| 2026-03 | EXTRA_CHARGE_PERIOD_PAID | 261 | 4,110,297.09 |
| 2026-03 | PERIOD_PENDING | 8 | 13,480.50 |
| 2026-04 | AMBIGUOUS_EXACT | 8 | 14,348.06 |
| 2026-04 | AMBIGUOUS_POSITIONAL | 6 | 37,804.80 |
| 2026-04 | EXTRA_CHARGE_PERIOD_PAID | 185 | 2,718,045.13 |
| 2026-04 | ORDER_NOT_IN_SAP | 2 | 2,553.02 |
| 2026-04 | PERIOD_PENDING | 4 | 5,781.91 |
| 2026-05 | AMBIGUOUS_EXACT | 10 | 14,766.52 |
| 2026-05 | AMBIGUOUS_POSITIONAL | 4 | 42,261.99 |
| 2026-05 | EXTRA_CHARGE_PERIOD_PAID | 203 | 2,852,343.42 |
| 2026-05 | PERIOD_PENDING | 2 | 2,098.42 |
| 2026-06 | AMBIGUOUS_EXACT | 6 | 9,991.34 |
| 2026-06 | AMBIGUOUS_POSITIONAL | 102 | 1,767,354.49 |
| 2026-06 | EXTRA_CHARGE_PERIOD_PAID | 214 | 3,170,836.80 |
| 2026-06 | PERIOD_PENDING | 1 | 98.50 |
| 2026-07 | AMBIGUOUS_EXACT | 10 | 14,317.26 |
| 2026-07 | AMBIGUOUS_POSITIONAL | 11 | 79,234.56 |
| 2026-07 | EXTRA_CHARGE_PERIOD_PAID | 212 | 2,962,893.20 |
| 2026-07 | ORDER_NOT_IN_SAP | 1 | 1,440.00 |
| 2026-07 | PERIOD_PENDING | 137 | 210,523.46 |
| 2026-08 | AMBIGUOUS_EXACT | 10 | 12,414.12 |
| 2026-08 | AMBIGUOUS_POSITIONAL | 11 | 152,322.00 |
| 2026-08 | EXTRA_CHARGE_PERIOD_PAID | 383 | 4,657,783.66 |
| 2026-08 | ORDER_NOT_IN_SAP | 1 | 33,228.00 |
| 2026-08 | PERIOD_PENDING | 3 | 9,586.32 |
| 2026-09 | AMBIGUOUS_EXACT | 13 | 49,564.58 |
| 2026-09 | AMBIGUOUS_POSITIONAL | 34 | 636,874.95 |
| 2026-09 | EXTRA_CHARGE_PERIOD_PAID | 183 | 2,788,206.99 |
| 2026-09 | ORDER_NOT_IN_SAP | 7 | 46,379.09 |
| 2026-09 | PERIOD_PENDING | 1 | 1,450.00 |
| 2026-10 | AMBIGUOUS_EXACT | 17 | 103,520.06 |
| 2026-10 | AMBIGUOUS_POSITIONAL | 82 | 1,146,161.80 |
| 2026-10 | EXTRA_CHARGE_PERIOD_PAID | 217 | 2,669,531.66 |
| 2026-10 | ORDER_NOT_IN_SAP | 9 | 13,994.46 |
| 2026-10 | PERIOD_PENDING | 12 | 15,713.49 |
| 2026-11 | AMBIGUOUS_EXACT | 4 | 5,830.00 |
| 2026-11 | AMBIGUOUS_POSITIONAL | 13 | 158,038.00 |
| 2026-11 | EXTRA_CHARGE_PERIOD_PAID | 152 | 2,169,847.83 |
| 2026-11 | ORDER_NOT_IN_SAP | 3 | 3,694.99 |
| 2026-11 | PERIOD_PENDING | 61 | 89,235.74 |

Five order-id samples per populated month/class are returned by `sql/operator/20261130_report_recovery_missing_charge_class.sql` and retained in the live classification table; no customer data is stored in Git.

## Reuse verdict

| Existing object/work | Verdict |
|---|---|
| 2026-09-30 recovery branch and `RCL_Motor_newpayment_contract_proposal_20260930.sql` | Reuse with class/order filter after Finance release; source-only proposal, not live producer. |
| `RCL 05_paid by period` backlog proposal | Reuse with filter for eligible RCL later-payment rows; requires current contract/gate revalidation. |
| `sp_backfill_rcl_newpayment_chunked` | Not as-is: full-spine backfill is broader than charge-grain recovery. |
| `20260827_monthend_missing_sap_installment.sql` | Reuse pattern only; immutable-snapshot/operator design, not a direct R1 producer. |
| `fix/rcl-additional-payments-20260926` assets | Reuse with filter for confirmed RCL additional-payment class; not for RCB/ambiguous/pending. |
| live `sap_view.*` RCB/RCL process views | Not as-is: their done-period behavior is the gap being investigated. |
| V3 month-end/newpayment payload sources | Reuse validation/contract patterns only; no R2 authorization yet. |

## Finance/Aware questions

1. Which InvoiceNo should an extra charge in an already-Paid period carry, and will SAP accept a second payment row for the same OrderItem/Period?
2. For closed Jan–Oct periods, confirm posting into the open period with clamped PaymentDate.
3. For refunded/double-paid charges, post and reverse, or never post?
4. Confirm whether `DUPLICATE_QR_CANDIDATE` rows follow the unresolved 2026-08-11 duplicate-QR disposition.

R1 stops here. No shadow or production file was generated.
