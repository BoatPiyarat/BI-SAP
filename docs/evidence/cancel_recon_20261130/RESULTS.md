# W7b cancel reconciliation flow-classification results — 2026-11-30

Source objects: `sap_integration_v3.recon_cancel_sap_state` and `recon_cancel_sap_summary`; after snapshot **2026-11-30 06:03:07 UTC / 13:03:07 ICT**. Population: 16,436 cancelled order items for 2026-01-01..2026-11-30, including one `CANCEL_DATE_MISSING` item. Flow now comes only from CareOS: an old→current link in `careos.cancelled_change_orders`, an item-suffix-preserving replacement item in `careos_order_items`, and the CareOS-based `vw_creditshell_flow_classification`. SAP C# rows, SAP `RefOrder`, SAP payment channel, and `-V…` suffixes do not classify flow. Money remains PROVISIONAL. No interface files or scheduler changes.

## Before / after flow × SAP state

Before snapshot: **2026-11-30 02:23:21 UTC**. After snapshot: **2026-11-30 06:03:07 UTC**. Total population is conserved at 16,436.

| Flow | SAP state | Before | After |
|---|---|---:|---:|
| CHANGE_ORDER_CANCEL | ACTIVE_IN_SAP | 31 | 13 |
| CHANGE_ORDER_CANCEL | CANCELLED_IN_SAP | 16,171 | 1,537 |
| CHANGE_ORDER_CANCEL | CANCEL_REJECTED | 0 | 0 |
| CHANGE_ORDER_CANCEL | NOT_IN_SAP | 103 | 59 |
| CHANGE_ORDER_CANCEL | OUT_OF_SCOPE_YEAR | 17 | 2 |
| CHANGE_ORDER_CANCEL | PARTIALLY_CANCELLED | 6 | 1 |
| CREDIT_SHELL_REPLACEMENT | ACTIVE_IN_SAP | 2 | 15 |
| CREDIT_SHELL_REPLACEMENT | CANCELLED_IN_SAP | 0 | 7,677 |
| CREDIT_SHELL_REPLACEMENT | CANCEL_REJECTED | 0 | 0 |
| CREDIT_SHELL_REPLACEMENT | NOT_IN_SAP | 0 | 16 |
| CREDIT_SHELL_REPLACEMENT | OUT_OF_SCOPE_YEAR | 0 | 0 |
| CREDIT_SHELL_REPLACEMENT | PARTIALLY_CANCELLED | 0 | 2 |
| PLAIN_CANCEL | ACTIVE_IN_SAP | 40 | 45 |
| PLAIN_CANCEL | CANCELLED_IN_SAP | 0 | 6,957 |
| PLAIN_CANCEL | CANCEL_REJECTED | 4 | 4 |
| PLAIN_CANCEL | NOT_IN_SAP | 56 | 84 |
| PLAIN_CANCEL | OUT_OF_SCOPE_YEAR | 6 | 21 |
| PLAIN_CANCEL | PARTIALLY_CANCELLED | 0 | 3 |

The decisive correction is that 6,957 plain cancellations are now visible as `CANCELLED_IN_SAP`; the former impossible zero was caused by SAP/suffix-driven flow labeling.

## Row-level samples — five per flow

`superseding_order_item` is CareOS replacement evidence. Its absence plus no `CHANGE_ORDER_CHAIN` flag proves the sampled plain rows did not acquire their label from SAP cancellation rows.

| Flow | Cancelled order item | SAP state | CareOS replacement item | Verdict |
|---|---|---|---|---|
| CHANGE_ORDER_CANCEL | L78390904-V1 | CANCELLED_IN_SAP | L79976460-V1 | linked replacement; PASS |
| CHANGE_ORDER_CANCEL | L77934051-V1 | CANCELLED_IN_SAP | L79444982-V1 | linked replacement; PASS |
| CHANGE_ORDER_CANCEL | L80650611-V1 | ACTIVE_IN_SAP | mapping absent, chain flag present | linked replacement order; PASS |
| CHANGE_ORDER_CANCEL | L79521037-M1 | CANCELLED_IN_SAP | L79545960-M1 | linked replacement; PASS |
| CHANGE_ORDER_CANCEL | L78259054-M1 | CANCELLED_IN_SAP | L79938266-M1 | linked replacement; PASS |
| CREDIT_SHELL_REPLACEMENT | L79864257-1 | CANCELLED_IN_SAP | L80390573-1 | CareOS credit-shell replacement; PASS |
| CREDIT_SHELL_REPLACEMENT | L79428191-M1 | CANCELLED_IN_SAP | L81100411-M1 | CareOS credit-shell replacement; PASS |
| CREDIT_SHELL_REPLACEMENT | L80009936-V1 | CANCELLED_IN_SAP | L80010987-V1 | CareOS credit-shell replacement; PASS |
| CREDIT_SHELL_REPLACEMENT | L80335262-M1 | CANCELLED_IN_SAP | L80339843-M1 | CareOS credit-shell replacement; PASS |
| CREDIT_SHELL_REPLACEMENT | L78601550-M1 | CANCELLED_IN_SAP | L80538646-M1 | CareOS credit-shell replacement; PASS |
| PLAIN_CANCEL | L78124125-V1 | CANCELLED_IN_SAP | — | no CareOS replacement despite `-V1` and C# rows; PASS |
| PLAIN_CANCEL | L80369906-1 | CANCELLED_IN_SAP | — | no CareOS replacement despite C# rows; PASS |
| PLAIN_CANCEL | L79017121-V1 | CANCELLED_IN_SAP | — | no CareOS replacement despite `-V1` and C# rows; PASS |
| PLAIN_CANCEL | L81131068-V1 | CANCELLED_IN_SAP | — | no CareOS replacement despite `-V1` and C# rows; PASS |
| PLAIN_CANCEL | L78492599-V1 | CANCELLED_IN_SAP | — | no CareOS replacement despite `-V1` and C# rows; PASS |

Samples verdict: **PASS** — all 15 labels agree with CareOS chain evidence, and the five plain samples specifically prove that SAP C# rows and a `-V1` suffix no longer force `CHANGE_ORDER_CANCEL`.

## Regression and fixture results

| Item | After result | Required evidence |
|---|---|---|
| L80445817-1 | PLAIN_CANCEL / CANCELLED_IN_SAP | cancel DocEntry 2625010 present; PASS |
| L79536764-1 | PLAIN_CANCEL / CANCEL_REJECTED + PAID_NOT_POSTED_BEFORE_CANCEL | PASS |
| L80264515-V1 | CREDIT_SHELL_REPLACEMENT / CANCELLED_IN_SAP + CHANGE_ORDER_CHAIN | CareOS replacement L80769668-V1; cancel 2489844; PASS |
| L79890647-V1 | CREDIT_SHELL_REPLACEMENT / PARTIALLY_CANCELLED + MUST_END_AT_TOTALPERIOD | CareOS replacement L80312890-V1; PASS |

Customer-free fixtures pass the four SAP states and three flow cases. The new regression case is a `-V1` item with SAP cancel evidence but no CareOS replacement, which must remain `PLAIN_CANCEL`; this would have caught the original defect. Static guard passes. No raw import error text or customer fields are committed.
