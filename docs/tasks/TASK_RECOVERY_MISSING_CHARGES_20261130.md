# TASK — Recover 2026 charges with no SAP document (Boat, 2026-11-30)

Owner: Boat | Orchestrator/reviewer: Claude Code | Implementer: Codex
Branch: `v3lite/program-20261129`. **Separate track from the V3-lite build** — report in
`docs/recovery/STATUS.md`, not in `docs/v3lite/STATUS.md`.

## Why

The V3-lite charge matcher only *detects* charges without an SAP document. Nothing sends them:
the live V2 exporters treat a period as done once any invoice is posted, so an extra charge in an
already-Paid period is never exported. Boat asked for a separate recovery task covering Sep, Oct
and all other missing months.

## Population (PROVISIONAL — `sap_integration_v3.recon_charge_sap_match`, snapshot 2026-11-29 21:55 UTC, charges dated 2026-01-01..2026-11-27)

| Month | NO_SAP_DOC charges | THB | AMBIGUOUS charges | THB |
|---|---:|---:|---:|---:|
| 2026-01 | 234 | 3,072,315.93 | 51 | 595,301.24 |
| 2026-02 | 195 | 2,310,507.52 | 53 | 631,521.71 |
| 2026-03 | 269 | 4,123,777.59 | 31 | 496,718.84 |
| 2026-04 | 191 | 2,726,380.06 | 14 | 52,152.86 |
| 2026-05 | 205 | 2,854,441.84 | 14 | 57,028.51 |
| 2026-06 | 215 | 3,170,935.30 | 108 | 1,777,345.83 |
| 2026-07 | 350 | 3,174,856.66 | 21 | 93,551.82 |
| 2026-08 | 387 | 4,700,597.98 | 21 | 164,736.12 |
| 2026-09 | 191 | 2,836,036.08 | 47 | 686,439.53 |
| 2026-10 | 238 | 2,699,239.61 | 99 | 1,249,681.86 |
| 2026-11 (to 27th) | 216 | 2,262,778.56 | 17 | 163,868.00 |
| **Total** | **2,691** | **33,931,867.13** | **476** | **5,968,346.32** |

November sample classification by Claude Code (216 charges): 212 = extra charge in a period SAP
already shows Paid from another charge (the L80967351-1 class); 3 = order absent from SAP; 1 =
period exists but Pending. Do not assume the other months have the same mix — measure it.

## Binding rules (AGENT_RULES — not optional)

- Never write `gs://interface-file/**`. Candidate files go only to
  `gs://rcb-bronze-zone/SAP/recovery_shadow/20261130/` and are **not** sent to SAP by this task.
- Money: every number carries source table + query timestamp and stays PROVISIONAL until SAP-side
  proof. Record findings in `docs/FINDINGS_RECOVERY_MISSING_CHARGES_20261130.md` and one line in
  `INPUTS_NEEDED.md`.
- InvoiceNo is immutable in SAP; generate only via `fn_invoice_no`; mirror stored values verbatim.
- Every candidate file must pass `docs/design/SAP_INTERFACE_PRE_EXPORT_GATE.md` (56-column
  positional contract, `sap_column_contract`) — gate failure = no file.
- Closed periods: PaymentDate clamps to the first day of the open period
  (`vw_sap_period_lock_rule`), per the rule agreed with Accounting.
- No customer names/IDs in git. New objects only (`sap_integration_v3`, DDL numbers ≥ 117, scratch
  tables with expiration). No git push. `bq_safe_query.sh` for non-metadata queries.
- Do not re-derive open human questions: read `INPUTS_NEEDED.md` (items of 2026-09-30 residual
  charge-recovery, 2026-09-25 RCL same-period recovery, 2026-08-11 duplicate QR installments) and
  reference them.

## Phase R1 — Investigate and classify (do this first; no files yet)

1. Build `sap_integration_v3.recovery_missing_charge_class` (new table) with one row per
   NO_SAP_DOC and AMBIGUOUS charge dated 2026-01-01..(today − 3 days), and a `class`:
   - `EXTRA_CHARGE_PERIOD_PAID` — period already Paid in SAP from another charge. Sub-classify
     using CareOS evidence: refunded later (carepay refund/reversal present), customer double
     payment, additional premium/endorsement (change order, policy change), duplicate QR
     (reference the 08-11 item), unknown.
   - `ORDER_NOT_IN_SAP` — no SAP row for the order at all (why: year scope, test customer,
     excluded rule in `sap_excluded_records`, validation error, cancelled, never exported).
   - `PERIOD_PENDING` — SAP has the period but unpaid (payment never posted).
   - `PERIOD_ROW_MISSING` — order in SAP, period row absent.
   - `MATCHER_GAP` — an SAP document plausibly covers it but the matcher missed it (state the
     pattern; these are not recoveries, they are W3 follow-ups).
   - `AMBIGUOUS_*` — keep the matcher's ambiguity reason.
   Include for each row: was it ever in a sent file (`export_archive` / V2 archives), any SAP
   import error for it (`sap_import_log_error`), JE candidate (`vw_insurance_row_je_link`).
2. Report per month × class: count + THB, with 5 row-level samples per class (order ids only).
3. Reuse check: list existing objects that already produce interface rows for each class and say
   whether they can be reused as-is, with a filter, or not at all. Candidates to inspect first:
   the 2026-09-30 charge-recovery work (worktree `C:/dev/sap-recovery-handoff-20260930`, branch
   `codex/sap-2026-charge-recovery-20260930`, `docs/evidence/charge_recovery_20260930/`), the two
   undeployed V2 proposals from that work, `sql/operator/20260827_monthend_missing_sap_installment.sql`,
   `fix/rcl-additional-payments-20260926`, `sp_backfill_rcl_newpayment_chunked`, and the live
   `sap_view.*` RCB/RCL new-payment process views.
4. Output `docs/recovery/R1_CLASSIFICATION_20261130.md` + `docs/recovery/STATUS.md`. Commit. STOP
   and wait — Claude Code reviews and reports to Boat before R2.

## Phase R2 — Prepare candidate interface files (only after Claude Code relays Boat's go)

Per class that Boat/Finance release: build the candidate rows from the reused view or a new v3
view, run the pre-export gate, write shadow CSVs (one per SAP process/file type, same naming
pattern as production with a `RECOVERY_` prefix) to the shadow prefix, and produce a manifest:
file, rows, THB, period of PaymentDate, classes included, rows held and why. No upload.

## Questions for Finance/Aware (collect, do not answer yourself)

- Which InvoiceNo should an extra charge in an already-Paid period carry, and does SAP accept a
  second payment row for the same OrderItem/Period? (same question as L80967351-1 ฿4,776)
- For closed months (Jan–Oct), confirm posting into the open period with clamped PaymentDate.
- Refunded/double-paid charges: post and reverse, or never post?
