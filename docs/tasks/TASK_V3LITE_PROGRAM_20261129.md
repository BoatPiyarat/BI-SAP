# TASK — V3-lite program (Boat decision 2026-11-29)

Owner: Boat | Orchestrator/reviewer: Claude Code | Implementer: Codex
Branch: `v3lite/program-20261129` (worktree `agentic_bootstrap/wt_v3lite_20261129`)
Window: 2026-11-30 → 2026-12-01 (Claude Code emails Boat a status every 2 hours)

## Decision (Boat, 2026-11-29, in the Claude Code session — canonical from now on)

"เก็บฐาน staging/mirror ของ V3 ไว้ ทิ้ง control plane ทั้งหมด แล้วสร้างต่อจาก V2 views ที่รันจริงอยู่
เพิ่ม reconciliation, การดึงผล import และ JE extract แล้วค่อย ๆ แทน V2 ทีละ flow"

- **Keep:** `stg_order_dim`, `stg_payment_events`, `stg_schedule`, `sap_mirror_doc`,
  `sap_mirror_state`, `stg_sap_state`, `sap_column_contract`, the nightly DTS
  `sap_state_and_recon_refresh` chain, the 4-level evidence ladder (sent / received / row passed /
  posted).
- **Frozen (do not extend, do not delete, do not call):** Units 2–5 + magnitude thresholds, the
  nine-flow activation/cutover ledgers (DDL 098/102), the post-import dispatcher/watchdog/outbox
  stack, `v3-nightly-orchestrator` (stays PAUSED), all `diag_*` tables (expire naturally).
- **Production producer stays V2** (`sap-order-payment*` Cloud Functions over `sap_view.*`) until a
  flow is replaced one at a time under a later, separately approved task.

Read first: `docs/reviews/2026-11-29-sap-v3-review-claude.html` (why), then this file, then
`docs/AGENT_RULES.md`. Do not re-read all of `docs/design/**`.

## Rules that bind every workstream (from AGENT_RULES — not optional)

1. DDL only in `sap_integration_v3`. Never write `gs://interface-file/**`.
2. **New objects** (new tables/views/procedures/scripts/new Cloud Run job, new GCS prefix under
   `gs://rcb-bronze-zone/SAP/`) may be built, tested and executed without approval.
3. **Replacing or changing anything an existing consumer reads** (existing procedures, the nightly
   chain body, rows in existing control tables such as `sap_period_lock`), creating/enabling any
   **scheduler or DTS**, and any IAM change = DEPLOY GATE. Prepare a deploy packet
   (`docs/deploy/<date>_<name>.md`: exact SQL/commands, dry-run job IDs + bytes, one-paragraph
   change summary, rollback, live-definition hash it was built on) and add one line to
   `docs/v3lite/APPROVALS_PENDING.md`. Then **continue with the next workstream** — do not wait,
   do not execute the gated step. Claude Code asks Boat; when Boat says "deploy OK" Claude Code will
   tell you, and you re-read the live definition, abort if it changed, then execute.
4. Money/accounting impact discovered → `docs/FINDINGS_<topic>_<date>.md` + `INPUTS_NEEDED.md`
   line, do not fix it, continue with the rest.
5. Cost: every non-metadata query via `scripts/bq_safe_query.sh` (dry-run first, 20 GiB cap). Every
   new scratch table has `expiration_timestamp`.
6. Secrets: never print, echo or commit credentials. Local `data@` cannot read Secret Manager; SAP
   DB access from code must run inside GCP using the existing service account
   `sap-bucket-csv@pacific-plating-282708.iam.gserviceaccount.com`, VPC connector `sap-connector`,
   secrets `sap-db-username` / `sap-db-password` (same as `sap-extract-job`).
7. SAP SQL is **read-only**: `SELECT` only, never `UPDATE/INSERT/DELETE/EXEC` against SAP.
8. Run `date` before naming files. DDL numbers: highest across all branches is 106 → start at
   **110**; check `git ls-tree` across refs before taking a number.
9. Commit per workstream on this branch with a clear message. **Do not `git push`** until Claude
   Code relays Boat's push approval (pending: the branch carries order IDs in evidence files).
   Never commit customer names, phone numbers, ID numbers or raw XLSX/TXT logs.
10. After every workstream update `docs/v3lite/STATUS.md` (table below) — Claude Code reads it for
    Boat's 2-hourly update. Keep it truthful: built / verified-against-real-data / still-assumed.

## Workstreams (do in this order; one at a time; commit each)

### W1 — Decision record + freeze (Class B)
- `docs/design/ADR_20261129_V3_LITE.md`: decision above, keep/freeze lists, why (cite the review),
  consequences, how a flow gets replaced later.
- `docs/AGENT_RULES.md` "Current state": replace the stale 2026-07-29 block with a dated
  2026-11-29 block pointing to the ADR. Do not touch other rules.
- `docs/AS_BUILT_V3.md`: add a top "2026-11-29 status" section: chain failing since 2026-09-01
  (RULE-09), frozen object list, keep list.
- Create `docs/v3lite/STATUS.md` and `docs/v3lite/APPROVALS_PENDING.md`.
- Done when: committed + pushed.

### W2 — Period lock: get the nightly chain green, permanently (URGENT — next SAP close is Tue 2026-12-01 14:00 ICT)
Facts (verified by Claude Code 2026-11-29, BQ + Teams):
- `sp_refresh_expected_state` asserts exactly one row in `sap_period_lock` with
  `lock_datetime > CURRENT_TIMESTAMP()`. Rows exist only for 2026-07 and 2026-08 (both expired),
  so the DTS has FAILED every night since 2026-09-01 and `expected_state`/`delta_export`/
  `sap_validation_error`/`interface_daily_status` are frozen at 2026-08-31.
- Accounting closes the previous month in SAP at **14:00 ICT on the first working day of the next
  month** (Boat 2026-11-29). Teams evidence: Aug closed 2026-09-01, Sep closed 2026-10-01, Oct RCL
  closed 2026-11-02 ~14:30 ICT. One message (Gift, 2026-11-04) says Oct entries were blocked from
  2026-11-05 for another area — record as an open question (RCB vs RCL may differ).
Build:
1. New table `sap_integration_v3.sap_business_calendar` (date, is_working_day, note) seeded
   2026-01-01..2027-12-31 with weekends + Thai public holidays (cite the source you used; mark
   2027 rows ASSUMED until Accounting confirms).
2. New view `vw_sap_period_lock_rule`: for every month M, open_period_start = first day of M,
   lock_datetime = 14:00 Asia/Bangkok on the first working day of M+1. Exactly one active row at
   any instant.
3. Deploy packet (gated, rule 3): (a) immediate unblock = INSERT rows `2026-11` (lock
   2026-12-01 14:00+07) and `2026-12` (lock = rule) into `sap_period_lock`, plus aligning
   `sap_period_state` only if something reads it (prove with INFORMATION_SCHEMA routine/view
   search); (b) permanent = `CREATE OR REPLACE PROCEDURE sp_refresh_expected_state` reading the
   rule view (and later OFPR, W5) instead of the manual table. Dry-run both. Show the expected
   effect: rows whose PaymentDate gets clamped to 2026-11-01 because Sep/Oct are closed — count and
   amount — and confirm no V3 output reaches SAP (delivery is false; no interface writer reads
   `expected_state` — prove it via view/routine dependency search).
4. Note in packet: the same procedure keeps only `rn = 1` per (order_item, period) in
   `payment_events_dedup` → a second charge in the same period is dropped (same bug class as
   L80967351-1). Do NOT fix here; write `docs/FINDINGS_EXPECTED_STATE_SECOND_CHARGE_20261129.md`
   + INPUTS_NEEDED line (money).
- Done when: calendar + rule view built and verified; packet + finding committed; approval line
  added. After Boat's deploy OK (Claude Code relays): execute, CALL the chain once manually, verify
  `pipeline_run_log` + DTS next run SUCCESS.

### W3 — PR-1 charge-level SAP match (read-only, new objects only)
Spec: `docs/design/BRIEF_CHARGE_LEVEL_SAP_MATCH_20261128.md` (§3 is the contract; follow its
matching tiers, AMBIGUOUS handling, fixtures FX1–FX9, acceptance tests AT1–AT9). Implement as new
v3 objects (`sql/ddl/11x_v3_charge_sap_match.sql`: procedure `sp_build_charge_sap_match` writing
`recon_charge_sap_match` + `recon_charge_sap_period_summary`), the operator report SQL, the fixture
verification SQL and the static check script. Run it once against live data. Regression:
L80967351-1 must show one MATCHED charge (DocEntry 2553224, ฿22,170) and one NO_SAP_DOC charge
(฿4,776). Fixtures contain no customer data.
- Adding it to the nightly chain = gated packet (rule 3). Build + run manually first.
- Population numbers go to FINDINGS (money) with source table + timestamp; do not send anywhere.
- Done when: objects built, ATs pass with evidence, live run summary committed.

### W5 — SAP ledger + period extract (new Cloud Run job; read-only on SAP)
Purpose: posted-to-JE evidence and authoritative period status. `@INSURANCE.U_JETransId` is empty
in every extracted row (verified 2026-11-29), so JE must come from `OJDT`/`JDT1`.
1. Locate the `sap-extract-job` source (Cloud Build / source-deploy bucket or repo) and reuse its
   connection pattern. Build a **new** job `sap-ledger-extract-job` (do not modify
   `sap-extract-job`): for every company DB matching RCB/RCL/RAB, extract `OFPR` (full: AbsEntry,
   Code, Name, F_RefDate, T_RefDate, PeriodStat, UpdateDate) and `OJDT`/`JDT1` incremental by
   `RefDate >= 2026-08-01` on first run then watermark (only columns needed to link a row:
   TransId, TransType, BaseRef, RefDate, Memo, Ref1, Ref2, Ref3, CreateDate, UpdateDate; JDT1:
   TransId, Line_ID, Account, Debit, Credit, LineMemo, Ref1, Ref2, Ref3Line, U_OrderNo if it
   exists — check columns first). Write JSON to `gs://rcb-bronze-zone/SAP/ledger/<db>/<table>/`,
   load into new v3 tables `sap_ofpr`, `sap_ojdt`, `sap_jdt1` (partitioned by RefDate where
   applicable).
2. Deploy the job (new object) and execute it once manually. No scheduler (gated packet for a
   20:45 ICT schedule chained after `sap-extract-schedule`).
3. Build `vw_sap_open_period_from_ofpr` and compare it to `vw_sap_period_lock_rule`; report any
   disagreement.
4. Build `vw_insurance_row_je_link`: link `@INSURANCE` rows (via `sap_mirror_doc`) to JE TransIds
   using the matching keys you can prove (U_OrderNo / LineMemo / Ref fields). Report match rate
   and sample 10 rows at row level. Trace the four cases from the brief §5 (L80445817-1 DocEntry
   2372817/2625010, L81246044-V1 DocEntry 2622932/2622933/2622931, L80967351-1 DocEntry 2553224).
- Done when: job deployed + one successful execution + tables loaded + link view with measured
  match rate committed.

### W4 — SAP import-result ingestion
1. Parser `scripts/sap_import_log_parser.py` (start from
   `docs/evidence/v3lite_20261129/parse_sap_import_txt.py`): input = the TXT body/attachment and the
   error XLSX of a "Upload LogID: N" email (sender rcare_sap_b1@rabbitcare.com); output = header row
   (LogID, CompanyDB, ImportType, FileName, Status, JE refs) + error rows (OrderItem, Period,
   message). Standard library only for XLSX (zipfile + xml).
2. Loader: reads files from `gs://rcb-bronze-zone/SAP/import_logs/<yyyy-mm-dd>/` and MERGEs into
   `sap_import_result_header_v3` / `sap_import_error_detail_v3` (check their schemas; if they
   cannot hold this, create new `sap_import_log_header` / `sap_import_log_error` instead and say
   why). Idempotent on LogID.
3. Claude Code will place backfill files (2026-11-01 → now) in that prefix from Gmail. The
   recurring Gmail→GCS forwarder (Apps Script under Boat's mailbox or Gmail API) is an
   INPUTS_NEEDED item for Boat — write the exact Apps Script and setup steps, do not deploy.
4. View `vw_interface_row_evidence`: per (file, OrderItem, Period) → SENT (file in archive) /
   RECEIVED (LogID exists) / ROW_PASSED (no error row) / POSTED (mirror DocEntry + JE link from W5).
- Done when: parser tests pass on the four logs 23850/23851/23883/23884, loader idempotent,
  evidence view returns all four levels for at least one real row.

### W6 — Chain-health alert (replaces the blind dead-man's switch)
New procedure `sp_check_v3_chain_health`: fail (ERROR) when the latest DTS run of
`sap_state_and_recon_refresh` failed, when `expected_state` is older than 26 h, when
`sap_mirror_state` is older than 26 h, or when no active period exists within the next 72 h.
Alert must reach piyaratt@rabbit.co.th (AGENT_RULES). Scheduling = gated packet.
- Done when: procedure built, tested against today's failing state (must fire), packet committed.

## Program goal (done = all true, with evidence in STATUS.md)

| ID | Goal | Evidence |
|---|---|---|
| G1 | Nightly chain SUCCESS ≥ 1 night with the correct open period | DTS run state + pipeline_run_log |
| G2 | Charge-level match live; L80967351-1 shows the ฿4,776 NO_SAP_DOC charge | AT1–AT9 evidence |
| G3 | OFPR + OJDT/JDT1 loaded; open period from SAP equals rule view | tables + comparison query |
| G4 | Import logs since 2026-11-01 loaded; 4-level evidence for real rows | evidence view sample |
| G5 | Chain-health alert built and proven to fire | test output |

## STATUS.md format (keep exactly; Claude Code parses it)

```
| WS | State (TODO/IN_PROGRESS/BLOCKED_APPROVAL/BLOCKED_INPUT/DONE) | Last update (ICT) | Commit | Evidence / next step |
```

## When you are stuck

Two failures on the same hypothesis → change method or write the question into
`docs/v3lite/STATUS.md` (State BLOCKED_INPUT) and move to the next workstream. Never guess a
business rule. Never ask Boat directly — Claude Code relays.
