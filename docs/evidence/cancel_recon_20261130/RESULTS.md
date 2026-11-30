# W7 cancel reconciliation results — 2026-11-30

Source objects: `sap_integration_v3.recon_cancel_sap_state` and `recon_cancel_sap_summary`; snapshot **2026-11-30 02:23:21 UTC / 09:23:21 ICT**. Population: 16,436 cancelled order items for 2026-01-01..2026-11-30 plus one `CANCEL_DATE_MISSING` item. Money is PROVISIONAL. No interface files or scheduler changes.

## Month × flow × state

The exact result is the durable `recon_cancel_sap_summary` table and reproducible `sql/operator/20261130_report_cancel_sap_recon.sql`. Populated combinations:

| Month | Flow | States present |
|---|---|---|
| 2026-01 | CHANGE_ORDER_CANCEL | ACTIVE_IN_SAP, CANCELLED_IN_SAP, NOT_IN_SAP, OUT_OF_SCOPE_YEAR, PARTIALLY_CANCELLED |
| 2026-01 | PLAIN_CANCEL | ACTIVE_IN_SAP |
| 2026-02 | CHANGE_ORDER_CANCEL | CANCELLED_IN_SAP, NOT_IN_SAP, PARTIALLY_CANCELLED |
| 2026-02 | PLAIN_CANCEL | NOT_IN_SAP |
| 2026-03 | CHANGE_ORDER_CANCEL | CANCELLED_IN_SAP, NOT_IN_SAP, OUT_OF_SCOPE_YEAR, PARTIALLY_CANCELLED |
| 2026-03 | PLAIN_CANCEL | NOT_IN_SAP |
| 2026-04 | CHANGE_ORDER_CANCEL | CANCELLED_IN_SAP, NOT_IN_SAP |
| 2026-04 | PLAIN_CANCEL | ACTIVE_IN_SAP, NOT_IN_SAP |
| 2026-05 | CHANGE_ORDER_CANCEL | CANCELLED_IN_SAP, NOT_IN_SAP |
| 2026-05 | PLAIN_CANCEL | NOT_IN_SAP, OUT_OF_SCOPE_YEAR |
| 2026-06 | CHANGE_ORDER_CANCEL | ACTIVE_IN_SAP, CANCELLED_IN_SAP, NOT_IN_SAP, OUT_OF_SCOPE_YEAR, PARTIALLY_CANCELLED |
| 2026-06 | PLAIN_CANCEL | ACTIVE_IN_SAP, NOT_IN_SAP |
| 2026-07 | CHANGE_ORDER_CANCEL | CANCELLED_IN_SAP, NOT_IN_SAP, OUT_OF_SCOPE_YEAR |
| 2026-07 | PLAIN_CANCEL | NOT_IN_SAP |
| 2026-08 | CHANGE_ORDER_CANCEL | ACTIVE_IN_SAP, CANCELLED_IN_SAP, NOT_IN_SAP, OUT_OF_SCOPE_YEAR |
| 2026-08 | PLAIN_CANCEL | ACTIVE_IN_SAP, NOT_IN_SAP, OUT_OF_SCOPE_YEAR |
| 2026-09 | CHANGE_ORDER_CANCEL | CANCELLED_IN_SAP, NOT_IN_SAP |
| 2026-09 | PLAIN_CANCEL | NOT_IN_SAP |
| 2026-10 | CHANGE_ORDER_CANCEL | CANCELLED_IN_SAP, NOT_IN_SAP |
| 2026-10 | PLAIN_CANCEL | NOT_IN_SAP |
| 2026-11 | CHANGE_ORDER_CANCEL | ACTIVE_IN_SAP, CANCELLED_IN_SAP, CANCEL_REJECTED, NOT_IN_SAP |
| 2026-11 | CREDIT_SHELL_REPLACEMENT | ACTIVE_IN_SAP |
| 2026-11 | PLAIN_CANCEL | ACTIVE_IN_SAP, CANCEL_REJECTED, NOT_IN_SAP |
| DATE_MISSING | PLAIN_CANCEL | ACTIVE_IN_SAP |

The summary table carries exact `item_count` and `paid_thb_not_reversed` for every row above. PII-safe samples by state are obtainable from the state table; no customer fields are selected.

## Regression results

| Item | Result | Required evidence |
|---|---|---|
| L80445817-1 | CANCELLED_IN_SAP | Cancel docs include 2625010; PASS |
| L79536764-1 | CANCEL_REJECTED + PAID_NOT_POSTED_BEFORE_CANCEL | PASS |
| L80264515-V1 | CANCELLED_IN_SAP + CHANGE_ORDER_CHAIN | Cancel 2489844; PASS |
| L79890647-V1 | PARTIALLY_CANCELLED + MUST_END_AT_TOTALPERIOD | Required error class carried; PASS |

Customer-free fixture: four states passed (`CANCELLED_IN_SAP`, `PARTIALLY_CANCELLED`, `CANCEL_REJECTED`, `ACTIVE_IN_SAP`). Static guard passed. Error classes: `OTHER` 28 items; `MUST_END_AT_TOTALPERIOD` 1 item. These are normalized classes only; restricted raw error text is not emitted.
