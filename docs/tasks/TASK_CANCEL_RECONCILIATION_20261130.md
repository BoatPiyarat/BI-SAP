# TASK — W7 cancel reconciliation, read-only (Boat, 2026-11-30)

Owner: Boat | Orchestrator/reviewer: Claude Code | Implementer: Codex
Branch: `v3lite/program-20261129`. Run after recovery Phase R1. Status row `W7` in
`docs/v3lite/STATUS.md`.

## Why

V3-lite does not send cancels; V2 does (cancel, change-order cancel, credit-shell files). The
charge matcher starts from payments, so a cancellation that never reached SAP is listed nowhere.
Boat approved a read-only cancel reconciliation: every cancelled order item in CareOS with its SAP
state.

## Definition of "cancelled" (Boat 2026-11-30, same as confirmed decision Revised D1)

An order item is cancelled when
`careos.careos_order_items.is_cancelled IS TRUE OR careos.careos_order_items.cancel_time IS NOT NULL`.

- Item level only. Never use `careos_orders.is_cancelled`. Never fan a cancellation out to active
  sibling items.
- Cancellation date = `cancel_time` (ICT). When `is_cancelled` is true but `cancel_time` is NULL,
  keep the row and flag `CANCEL_DATE_MISSING` (known case: L77754975-1, INPUTS_NEEDED 2026-09-08);
  do not invent a date.
- Year scope (confirmed decisions): ≤2024 untouched; 2025 = cancel only for orders already in SAP;
  2026+ normal. Date basis `GREATEST(OrderDate, PolicyDate)`.

## SAP side

- Truth = `sap_integration_v2.SAP_LIVE_FULL` (or `sap_mirror_doc` / `sap_mirror_state`).
- Cancel rows carry `U_OrderId` = `C#<order>`; **key on `U_OrderItem`**, never on `U_OrderId`.
- Insurer code appears as `MTI-17` in SAP and `17` in files — normalize before comparing.
- Staged-but-rejected rows live in SAP `@TMPINSURANCE`, not `@INSURANCE`; an "In DB Status
  Cancelled" import error refers to staging. Do not read it as "already cancelled in SAP".
- Use W4 `sap_import_log_header` / `sap_import_log_error` for the latest import error per
  OrderItem, and W5 `vw_insurance_row_je_link` for a reversal JE candidate.

## Build (new objects only, DDL ≥ 117 — check numbers across refs first)

1. `sp_build_cancel_sap_recon(p_from DATE, p_to DATE)` → table `recon_cancel_sap_state`, one row
   per cancelled order item (cancel date in range), with:
   order_id, order_item, cancel_date_ict, cancel_basis (`CANCEL_TIME` / `IS_CANCELLED_ONLY`),
   flow (plain cancel / change-order cancel / credit-shell replacement — reuse the existing V3
   classification views such as `vw_creditshell_flow_classification`, `v3_cancel_ownership_hold`
   logic, read-only), payment_option, total_periods, paid periods + amount in SAP before cancel,
   SAP cancel docentries, and `sap_cancel_state`:
   - `CANCELLED_IN_SAP` — C# rows cover every Paid period of the item.
   - `PARTIALLY_CANCELLED` — some Paid periods have no C# row.
   - `ACTIVE_IN_SAP` — item has Paid/Pending rows and no C# row.
   - `NOT_IN_SAP` — item never reached SAP (nothing to cancel; separate from a gap).
   - `CANCEL_REJECTED` — no C# row and a cancel-file import error exists; carry the error text
     class (already cancelled / paid not posted / must end at TotalPeriod / duplicate / other).
   - `OUT_OF_SCOPE_YEAR` — excluded by year scope.
   Plus flags: `CANCEL_DATE_MISSING`, `PAID_NOT_POSTED_BEFORE_CANCEL` (CareOS charge SUCCESSFUL
   but SAP period Pending — link to `recon_charge_sap_match`), `REFUND_PRESENT`,
   `CHANGE_ORDER_CHAIN` (with the superseding order item).
2. `recon_cancel_sap_summary`: month of cancel date × flow × sap_cancel_state → count, THB paid in
   SAP not reversed.
3. Operator report SQL + customer-free fixtures + a static guard like the W3 one.
4. Run for 2026-01-01..today. Regression rows that must classify correctly:
   - L80445817-1 → `CANCELLED_IN_SAP` (Paid DocEntry 2372817 reversed by C# 2625010).
   - L79536764 → `CANCEL_REJECTED` or `ACTIVE_IN_SAP` with `PAID_NOT_POSTED_BEFORE_CANCEL`
     (period 5 charged 2026-07-04 in CareOS, Pending in SAP).
   - L80264515-V1 → `CANCELLED_IN_SAP` with `CHANGE_ORDER_CHAIN` (2462372 reversed by 2489844,
     new order L80769668).
   - L79890647 → carries the "must be end to TotalPeriod" error class.

## Rules

Read-only on CareOS/SAP data; no interface files; no writes to `gs://interface-file`; money
findings → `docs/FINDINGS_CANCEL_RECON_20261130.md` + one INPUTS_NEEDED line, PROVISIONAL with
source + timestamp; no customer names in git; `bq_safe_query.sh`; no git push. Nightly-chain
wiring is a separate gated packet — build and run manually first.

## Done when

Objects built, fixtures + regression rows pass, 2026 run summarized in
`docs/evidence/cancel_recon_20261130/RESULTS.md` (month × flow × state, top error classes, 5
samples per state by order id), STATUS row updated, committed. Then STOP.
