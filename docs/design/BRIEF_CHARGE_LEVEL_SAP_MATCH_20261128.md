# Design brief — CareOS → SAP B1: charge-level reconciliation (PR-1) + RCL Motor 07/08 analysis

Prepared: 2026-11-28 11:40 ICT by Claude Code (read-only session). For: Codex (implementer), Boat (approver).
Mode of the investigation: read-only. No view, table, file, GCS object or SAP record was changed.
Repo state read: `codex_bootstrap` branch `p0/stg-sap-state`, HEAD `8f670ba` (working tree has other agents'
uncommitted changes — do not mix them into this PR).

Every live number below names its source and time. "PROVISIONAL" = computed once, not row-sampled exhaustively.
Read `docs/AGENT_RULES.md` first; nothing here overrides it.

---

## 0. TL;DR

1. **Masking bug is live.** `sap_integration_v3.sp_recon_all_charges` (live, last altered 2026-07-25 01:20 UTC,
   md5 `b9e178a1…`) collapses every SUCCESSFUL charge into one row per `(order_item, period)` and marks the
   period `IN_SAP` if *any* SAP invoice exists. A second charge in the same period is hidden.
   Regression case **L80967351-1**: two charges (฿22,170 on 2026-10-01, ฿4,776 on 2026-10-20), SAP has one
   document (DocEntry 2553224, `dpm_…`, ฿22,170); recon reports `IN_SAP ฿26,946`.
2. **PR-1** = one SELECT-only SQL report at **charge grain** + synthetic fixture + static check. No BigQuery
   object, no deploy, no GCS. Lists every charge that has no SAP document reference.
3. **RCL Motor 07 CANCEL and 08 CREDITSHELL fail for different reasons** (LogIDs 23850/23851 on batch
   20261126, 23883/23884 on batch 20261127). Zero order overlap between 07 and 08; 08 has zero overlap across
   the two nights; 07 has four distinct sub-causes. Do **not** fix them under PR-1. See §5.

---

## 1. End-to-end path (as verified today)

```
CareOS (careos.* in BigQuery)                      owner: CareOS product eng; BI reads only
  careos_orders / careos_order_items / carepay_transactions / carepay_charges
        │
        ▼
BigQuery transform — LEGACY (this is what SAP receives today)       owner: BI (Boat)
  sap_integration_v2."RCL 04_…", sap_data_engineer.sap_dashboard_carepay_*  (frozen except recorded exceptions)
  sap_view.RCB_Motor_process_{create,2_cancel_new,3_change,4_creditshell}
  sap_view.RCL_Motor_process_{1_create,2_newpayment,3_cancel,4_creditshell}
  sap_view.RCB_NonMotor_*, sap_view.RCL_NonMotor_*                 (Claude Code + Codex may deploy fixes; DEPLOY GATE)
        │  Cloud Scheduler sap-order-payment / sap-order-payment-non-motor (01:30 ICT per July inventory — re-verify)
        ▼
File generator: Cloud Functions rcb-motor-order-payment-sap-bucket-1 / rcb-nonmotor-order-payment-sap-bucket-1
  → gs://interface-file/RCB_MOTOR/INSURANCE_RCB_0N_*.csv, gs://interface-file/RCB_NONMOTOR/…   (PRODUCTION — never write)
        │  SAP pulls every 15 min, processes at :30            owner: Aware (vendor) — do not touch
        ▼
SAP B1 RCB_LIVE_DB: staging @TMPINSURANCE/@TMPUPLOADLOG → @INSURANCE (+@AINSURANCE history) → JEs (OJDT/JDT1)
  SAP job replicates RCL-channel rows to RCL_LIVE_DB         owner: Aware; BI monitors only
        │  result e-mails from rcare_sap_b1@rabbitcare.com → Gmail label "notification SAP upload"
        │  (v3 ingestion tables sap_import_result_header_v3 / _error_detail_v3 / sap_file_pickup_v3 exist but have 0 rows —
        │   Apps Script runtime not deployed; LogID evidence lives only in Gmail today)
        ▼
SAP → BigQuery return: sap-extract-job (Cloud Run job, 20:30 ICT; manual EXECUTE when scheduler fails)
  → gs://rcb-bronze-zone/SAP/production_database/ → Eventarc → sap-order-payment-initial-phase
  → sap_integration_v2.SAP_LIVE → SAP_LIVE_FULL (= @INSURANCE mirror)     owner: BI
        ▼
Reconciliation: sap_integration_v3 nightly chain (BQDTS sap_state_and_recon_refresh, 21:00 ICT)
  sap_mirror_state / stg_sap_state → recon_careos_charges (PERIOD GRAIN — the masking bug) → Finance reports
V3 export path (export_archive, sap_delivery_manifest_v3, v3_post_import_row_reconciliation) exists, but
delivery_enabled=false; it writes no production file.
```

Observed night sequence (Gmail, batches 20261126 and 20261127): `DOWNLOAD_GCS_FILE` e-mail at 02:15 ICT, then
one import e-mail per file, sequentially: RCB_MOTOR 01→08 (02:34–03:20 ICT), then RCB_NONMOTOR 01→04.
**07 runs ~40 min after RCB 02/03; 08 runs ~30 min after RCB 04.** Views for all files were evaluated before
any of that night's imports, so a later lane cannot see what an earlier lane posted the same night.

### 1.1 Evidence ladder — keep these four states separate

| State | What proves it | Where it lives today | Does NOT prove |
|---|---|---|---|
| **SENT** (ส่งไฟล์แล้ว) | Per-file GCS write marker `Data extracted and stored in GCS` in the function log; object generation in `gs://interface-file/…` | Cloud Logging; GCS object (deleted after SAP pull) | Function terminal status (SMTP failure can mark a successful export as crash — runbook §1) |
| **SAP RECEIVED** (SAP รับไฟล์แล้ว) | `ImportType: DOWNLOAD_GCS_FILE … Status: success` e-mail listing the filename (no LogID); `@TMPUPLOADLOG.U_InterfaceProcess` stage | Gmail; SAP DB | Any row imported |
| **ROW PASSED** (รายการผ่าน) | Per-file e-mail `Upload LogID: N`, `Status: success / success with error / error`, TXT attachment `Row#k,OrderId:…,<msg>`; a row passed only if the file status is success/success-with-error **and** the row is not in the error list | Gmail (TXT + error XLSX). XLSX = rejected rows only | Posting. Also note: some bodies omit `Upload LogID` (RCB_NONMOTOR_02 on 24 and 25 Nov) — a parser must not assume it |
| **POSTED** (ลงบัญชีแล้ว) | (a) `SAP_LIVE_FULL` row with DocEntry, `TransactionStatus`, `U_InvoiceNo`; (b) JE refs in the success TXT (`RefNo: RCB-JE-…: <TransId>`, `…-RecconNo: <n>`) — **batch-level, not per row**; (c) per-row JE only via OJDT/JDT1 (LineMemo `<item>_<insurer>_#<period>`) with direct SAP access | BigQuery; Gmail TXT; SAP DB via WireGuard (`scripts/adhoc_rcl_creditshell_je_check_20261019.py`) | RCL_LIVE_DB replication (separate check) |

PR-1 computes only **POSTED (a)** = "has an SAP document reference in the mirror". It must label that level
explicitly and never claim JE confirmation.

---

## 2. Facts confirmed for this brief (repo + live, read-only)

| # | Fact | Source / time |
|---|---|---|
| F1 | `sp_recon_all_charges` groups charges `GROUP BY COALESCE(order_item,…), installment_number` and joins `stg_sap_state` on `(U_OrderItem, U_Period)` with any non-blank invoice → `IN_SAP` | repo `sql/ddl/005_recon_all_charges.sql`; live `INFORMATION_SCHEMA.ROUTINES` last_altered 2026-07-25 01:20 UTC, regex confirms same grain (queried 2026-11-28 ~03:09 UTC) |
| F2 | L80967351 transaction has 2 SUCCESSFUL charges, both `installment_number=1`, `FULL_PAYMENT`, both `third_party_id` NULL: ฿22,170.00 (2026-10-01 07:03 UTC) and ฿4,776.00 (2026-10-20 09:08 UTC) | `careos.carepay_charges` ⋈ `carepay_transactions`, queried 2026-11-28 ~03:10 UTC |
| F3 | SAP has exactly one row for L80967351-1: DocEntry 2553224, P1/1, Paid, `U_InvoiceNo='dpm_L80967351-1'`, Actual ฿22,170, PaymentDate 01102026, BatchRunDate 20102026, channel `RCB-DIRECT PAYMENT` | `sap_integration_v2.SAP_LIVE_FULL`, queried 2026-11-28 ~03:05 UTC; SAP_LIVE last modified 2026-11-28 ~02:50 UTC |
| F4 | `recon_careos_charges` row: L80967351-1 P1 `IN_SAP`, ฿26,946.00 | table last modified 2026-11-27 ~13:21 UTC |
| F5 | Neither charge's identity (charge id / third_party_id, with/without `2_`) appears as an InvoiceNo anywhere in SAP_LIVE_FULL | queried 2026-11-28 ~03:12 UTC |
| F6 | `stg_payment_events` has 0 rows for L80967351 (so v3 event staging also misses DPM-type charges) | queried 2026-11-28 ~03:10 UTC |
| F7 | `fn_invoice_no(third_party_id) = third_party_id`; accepted legacy InvoiceNo forms include `2_<charge>` (immutable, Boat 2026-10-06) and `dpm_<order_item>` | repo `sql/ddl/015`, `10_SAP_CONTEXT.md` addendum 2026-10-06; live F3 |
| F8 | One charge can be split over sibling items: L81246044 `chrg_69p4q32…` is on M1 (DocEntry 2622931, ฿645.21) **and** V1 (2622932, ฿9,341.61); the second charge `chrg_69soyrf…` is a separate V1 row (2622933, Expected 0, Actual ฿57.39). Credit Shell rows carry the **old** order's charge as InvoiceNo (`RefOrder` = old order) | `SAP_LIVE_FULL`, queried 2026-11-28 ~03:22 UTC |
| F9 | v3 already has an exact-identity table `v3_post_import_row_reconciliation` keyed `(log_id, export_run_id, order_item, period, charge_id)` with `mirror_docentry` — 0 rows (runtime not activated) | `INFORMATION_SCHEMA.COLUMNS`, `__TABLES__` |
| F10 | **PROVISIONAL magnitude** (order-level comparison, 2026 charges): 2,842 (order, period) with >1 SUCCESSFUL charge; 2,833 of them have ≥1 SAP Paid invoice (would read `IN_SAP`); 119 have fewer distinct SAP Paid invoices than charges; 111 have charge sum − SAP Paid Actual > ฿10, totalling ฿732,448.81; L80967351 is among them | `careos.carepay_charges` + `SAP_LIVE_FULL`, `checked_at` 2026-11-28 03:15:50 UTC. Candidates only — may include refunds, fee rounding, a stale mirror, Credit Shell carries |

Per AGENT_RULES ("money or accounting impact → FINDINGS + INPUTS_NEEDED and stop"), F10 is reported here and
must be entered in `docs/FINDINGS_*` / `INPUTS_NEEDED.md` by the PR author; **no correction or re-send** is in scope.

---

## 3. PR-1 — charge-level payment reconciliation, read-only

### 3.1 Scope

In: one query that answers, per SUCCESSFUL CareOS charge, "which SAP document(s) carry it, or none?", plus a
period-level summary that shows where the old recon said `IN_SAP` but a charge is unmatched.

Out (do not touch): `sp_recon_all_charges` / `recon_careos_charges` (stay as they are, used for side-by-side),
any `sap_view.*`, `sap_integration_v2.*`, interface files, re-sends, Finance corrections, RCL 07/08.

### 3.2 Files expected to change (all new; nothing existing is edited except the docs listed)

| File | Purpose |
|---|---|
| `sql/operator/2026MMDD_report_charge_level_sap_match.sql` | The report. `DECLARE` window (`p_from`, `p_to` on charge time, Asia/Bangkok). Source CTEs between markers `-- BEGIN SOURCES` / `-- END SOURCES`; matching logic below the markers. SELECT-only. |
| `sql/operator/2026MMDD_verify_charge_level_sap_match_fixture.sql` | Same matching body, sources replaced by inline synthetic `UNNEST([STRUCT…])` rows; ends with `ASSERT` that actual = expected both ways (`EXCEPT DISTINCT` = 0). Pattern: `sql/operator/20260827_verify_v3_unit5_required_hold_fixture.sql`. Scans 0 bytes. |
| `scripts/check_charge_level_sap_match.py` | Static guard (pattern: `scripts/check_v3_lifecycle_case_order.py`): asserts the body text between the markers is byte-identical in both SQL files; no `CREATE`/`INSERT`/`MERGE`/`UPDATE`/`DELETE`/`EXPORT DATA`/`gs://`; reads `SAP_LIVE_FULL` and never `SAP_LIVE_20xx`; no `GROUP BY` on order_item/period before the `matched` CTE. |
| `docs/FINDINGS_CHARGE_LEVEL_MASKING_20261128.md` | F1–F10 + regression case, money-impact note. |
| `docs/INPUTS_NEEDED.md`, `docs/knowledge/20_SAP_PROGRESS.md`, `30_SAP_CHANGELOG.md` | Append per reporting rule. |
| `docs/REVIEW_QUEUE.md` | Class A review request (SQL that produces Finance numbers). |

Codex does not query BigQuery in the normal lane: Claude Code (or Boat) runs the fixture and the live
read-only run and records evidence (§3.7).

### 3.3 Sources (inside the markers)

- **Charges**: `careos.carepay_charges c ⋈ carepay_transactions t ⋈ careos_orders o` (`CONCAT('transactions/', t.id) = o.payment`),
  `c.status='SUCCESSFUL'`, window on `c.update_time`. Keep **one row per `c.id`**. Carry `third_party_id`,
  `installment_number`, `amount/100`, `payment_option`, `charge_date_ict = DATE(c.update_time,'Asia/Bangkok')`,
  and the order's item list (array) — do **not** pick one item here (the M1/V1 `item_rank` choice in DDL 005
  is part of the masking problem).
- **SAP documents**: `sap_integration_v2.SAP_LIVE_FULL`, columns only as needed (DocEntry, U_OrderID, U_OrderItem,
  U_Period, TransactionStatus, U_InvoiceNo, U_ActualReceived, ExpectedReceived, PaymentDate, BatchRunDate,
  PaymentChannel, RefOrder). `base_order = REGEXP_REPLACE(U_OrderID, r'^C#', '')`. Paid docs:
  `TransactionStatus='Paid' AND U_OrderID NOT LIKE 'C#%'`. Reversals: `TransactionStatus LIKE 'Cancelled%'`.
  Treat `U_InvoiceNo` NULL, `''` and literal `'NULL'` as **no key** (NULL-safe rule).
  Join and group SAP history by `U_OrderItem`, never by `U_OrderID` (cancel rows use `C#`).

### 3.4 Matching keys and tie-break (deterministic; each SAP Paid DocEntry used by at most one charge)

| Tier | Rule | Status |
|---|---|---|
| T1 exact | `U_InvoiceNo` ∈ {`third_party_id`, `'2_'||third_party_id`, `c.id`, `'2_'||c.id`} (non-empty keys only). Match is **global**, not limited to the charge's own order (Credit Shell carries the old charge onto the new order). One charge may hit several SAP docs (sibling items). | `MATCHED_EXACT`; add flag `SPLIT_ITEMS` if >1 item, `CROSS_ORDER` if SAP base_order ≠ charge order |
| T2 positional | Only for charges with no T1 hit and SAP Paid docs with no T1 owner. Same base order **and** a SAP item that belongs to that order, `U_Period = installment_number`, `ABS(U_ActualReceived − amount) ≤ 0.01`, and `PaymentDate` = charge date (ICT) **or** PaymentDate is the 1st of a later month within 2 months (cutoff clamp, `10_SAP_CONTEXT` PaymentDate rule). Accept only when the pair is unique in **both** directions. | `MATCHED_POSITIONAL` (+ `CUTOFF_CLAMP` flag) |
| — | ≥2 charges compete for one SAP doc, or one charge has ≥2 equally-good T2 docs | `AMBIGUOUS` for every charge involved; **no** DocEntry assigned; `ambiguity_reason` filled |
| — | No candidate | `NO_SAP_DOC` ← the list Finance needs |
| — | SAP Paid doc in window with no charge | separate output `SAP_ONLY` (informational) |
| post | Matched doc has a reversal row with same `U_OrderItem`, `U_Period`, `U_InvoiceNo` | add `reversal_docentry`; status suffix `_REVERSED` |

T1 split rule: sum of `U_ActualReceived` over the hit docs must equal the charge amount ±0.01; if not, keep
`MATCHED_EXACT` but set `AMOUNT_MISMATCH` (do not hide it).

Never aggregate charges before matching. Aggregation happens only in the summary output.

### 3.5 Output (two result sets)

**A. `charge_match` — one row per SUCCESSFUL charge in window** (row count must equal charge count):
`charge_id, order_id, period, amount_thb, charge_date_ict, payment_option, match_status, match_tier,
flags ARRAY<STRING>, sap_docentries ARRAY<INT64>, sap_order_items ARRAY<STRING>, sap_invoice_no,
sap_actual_sum, sap_batch_run_date, reversal_docentries ARRAY<INT64>, ambiguity_reason,
evidence_level ('POSTED_MIRROR' | NULL), source_snapshot_ts`.

**B. `period_summary` — one row per (order_id, period)** with `n_charges, n_matched, n_no_sap_doc,
n_ambiguous, charge_sum, matched_sum, legacy_recon_status` (from `recon_careos_charges`, LEFT JOIN, for
side-by-side only) and `masked_by_legacy = legacy_recon_status='IN_SAP' AND n_no_sap_doc>0`.

### 3.6 Example — regression case (live values, 2026-11-28)

Input (charges): `0248acf9…` ฿22,170.00 2026-10-01 tp NULL · `74e37c2a…` ฿4,776.00 2026-10-20 tp NULL.
Input (SAP): DocEntry 2553224 L80967351-1 P1 Paid `dpm_L80967351-1` ฿22,170 PD 01102026.

| charge_id | amount | match_status | tier | sap_docentries |
|---|---:|---|---|---|
| 0248acf9… | 22,170.00 | MATCHED_POSITIONAL | T2 | [2553224] |
| 74e37c2a… | 4,776.00 | **NO_SAP_DOC** | — | [] |

period_summary: `n_charges=2, n_matched=1, n_no_sap_doc=1, legacy_recon_status='IN_SAP', masked_by_legacy=TRUE`.

### 3.7 Synthetic fixture (no customer data — ids and amounts invented)

| Case | Charges | SAP rows | Expected |
|---|---|---|---|
| FX1 regression shape | C1 FXORD1 P1 1000.00 2026-10-01 tp NULL; C2 FXORD1 P1 200.00 2026-10-20 tp NULL | D1 FXORD1-1 P1 Paid `dpm_FXORD1-1` 1000.00 PD 01102026 | C1 MATCHED_POSITIONAL [D1]; C2 NO_SAP_DOC; summary masked_by_legacy=TRUE (legacy fixture row IN_SAP) |
| FX2 split + additional | C3 FXORD2 P1 1100.00 tp `chrg_fx3`; C4 FXORD2 P1 50.00 tp `chrg_fx4` | D2 FXORD2-M1 `chrg_fx3` 100.00; D3 FXORD2-V1 `chrg_fx3` 1000.00; D4 FXORD2-V1 `chrg_fx4` Exp 0 / Act 50.00 | C3 MATCHED_EXACT [D2,D3] SPLIT_ITEMS; C4 MATCHED_EXACT [D4] |
| FX3 ambiguity | C5, C6 FXORD3 P2 300.00 same ICT day, tp NULL | D5 FXORD3-1 P2 Paid InvoiceNo '' 300.00 same day | C5, C6 AMBIGUOUS; D5 assigned to nobody |
| FX4 reversal | C7 FXORD4 P1 400.00 tp `chrg_fx7` | D6 Paid `chrg_fx7`; D7 `C#FXORD4` FXORD4-1 P1 Cancelled `chrg_fx7` | C7 MATCHED_EXACT_REVERSED, reversal [D7] |
| FX5 cutoff clamp | C8 FXORD5 P3 500.00 2026-10-28 tp NULL | D8 FXORD5-1 P3 Paid `dpm_FXORD5-1` 500.00 PD 01112026 | C8 MATCHED_POSITIONAL, CUTOFF_CLAMP |
| FX6 legacy prefix | C9 FXORD6 P2 600.00 tp `chrg_fx9` | D9 FXORD6-V1 P2 Paid `2_chrg_fx9` | C9 MATCHED_EXACT |
| FX7 credit-shell carry | C10 FXORD7OLD P1 700.00 tp `chrg_fx10` | D10 FXORD7NEW-V1 P1 Paid `chrg_fx10` RefOrder FXORD7OLD | C10 MATCHED_EXACT CROSS_ORDER |
| FX8 NULL-safety | C11 FXORD8 P1 800.00 2026-09-01 tp NULL | D11 FXORD8-1 P1 Paid InvoiceNo `'NULL'` 800.00 PD 15092026 | C11 NO_SAP_DOC; D11 SAP_ONLY (no exact match on literal 'NULL', date mismatch blocks T2) |
| FX9 two charges, two docs, both keyed | C12/C13 FXORD9 P1 100.00 each, tp `chrg_a`/`chrg_b` | D12 `chrg_a`, D13 `chrg_b` | both MATCHED_EXACT, each to its own doc (positive control for "first posting must not cover the second") |

### 3.8 Acceptance tests

| ID | Test | Pass condition | Who runs |
|---|---|---|---|
| AT1 | Fixture SQL | All `ASSERT`s pass; 0 bytes billed | Claude Code / Boat |
| AT2 | `python -I scripts/check_charge_level_sap_match.py` | PASS; bodies identical between live and fixture files; no write/GCS tokens | Codex (offline) |
| AT3 | Live dry run, window 2026-01-01..today | ≤ 20 GiB (expect ~8.5 GB: SAP_LIVE_FULL ≈ 8.2 GB + charges ≈ 0.2 GB) via `scripts/bq_safe_query.sh` | Claude Code |
| AT4 | Regression | L80967351: exactly 2 charge rows; charge `74e37c2a…` (฿4,776) is **not** matched to DocEntry 2553224; charge `0248acf9…` is matched to 2553224 | Claude Code |
| AT5 | Conservation | rows in A = SUCCESSFUL charges in window; Σ amount equal; no NULL charge_id | Claude Code |
| AT6 | Uniqueness | no Paid DocEntry assigned to >1 charge (except T1 split, where the doc belongs to the same charge) | Claude Code |
| AT7 | Side-by-side | every period with `masked_by_legacy=TRUE` is listed; report count vs F10 (expect same order of magnitude, ~100–120 periods; it will not be identical because PR-1 works at item level with the T1/T2 rules) | Claude Code + reviewer |
| AT8 | Sampling | 10 random `NO_SAP_DOC` + 10 random `MATCHED_POSITIONAL` + all `AMBIGUOUS` (or 10) checked by hand against SAP_LIVE_FULL; record in evidence | Claude Code; Finance for disputed ones |
| AT9 | L81246044 (positive control) | both charges MATCHED_EXACT; first charge has SPLIT_ITEMS [M1, V1] | Claude Code |

### 3.9 Staging plan

| Stage | What | Writes | Gate |
|---|---|---|---|
| S0 | Codex: branch from `origin` default (not from the dirty `p0/stg-sap-state` tree), add files in §3.2, AT2 green, PR | repo only | Class A review request |
| S1 | Claude Code: AT1 fixture run; evidence → `docs/evidence/charge_level_recon_<date>/fixture.json` | none in BQ | — |
| S2 | Claude Code: AT3–AT6, AT9 live read-only; summary counts in repo evidence; row-level output in OneDrive only (order ids + amounts) | none | stop criteria §3.10 |
| S3 | 5 working days side-by-side with `recon_careos_charges` (same night, after the 21:00 chain); daily delta table | none | Boat review |
| S4 | **Separate later PR**, not PR-1: persist as v3 view/table + morning-report line | new v3 object | DEPLOY GATE (dry run + summary + "deploy OK") |

### 3.10 Stop criteria

Stop and report (do not tune silently) if any of:
- dry run > 20 GiB, or the wrapper cannot parse bytes;
- any fixture case fails, or AT5 conservation fails;
- AT6: a DocEntry is assigned to two charges;
- `AMBIGUOUS` > 5 % of multi-charge periods, or `MATCHED_POSITIONAL` > 20 % of all matches (key design is wrong — bring samples to Finance);
- the regression case does not come out as §3.6;
- the work starts to need a write to `sap_view`, `sap_integration_v2`, `SAP`, `careos`, or `gs://interface-file` — out of scope;
- a new money impact appears → FINDINGS + INPUTS_NEEDED, stop.

### 3.11 Rollback

PR-1 deploys nothing. Rollback = close the PR or revert the commit. S4 (later) rollback = drop the new
v3 object, which is a destructive operation and needs Boat's approval at that time.

---

## 4. Confirmed vs to-ask (PR-1)

**Confirmed from repo/live**: F1–F9 above; L80967351 trace; SAP mirror grain; InvoiceNo conventions; DPM rows have
no charge-id key; one charge can split across M1/V1; Credit Shell carries old-order charges.

**Ask Finance (K.Bell team / Mo)** — record in `INPUTS_NEEDED.md`:
1. L80967351-1: is the ฿4,776 charge (2026-10-20) a real receipt that must reach SAP as a separate Paid row
   (Expected 0, like same-period additional payments), an adjustment to the DPM row, or a refund-related charge?
   Which InvoiceNo should it carry, given `third_party_id` is NULL?
2. Positional match tolerance: exact amount? PaymentDate equal to charge date, or allow the cutoff clamp to the
   1st of the next month (and how far)?
3. Is the ±฿10 per-order tolerance (D12/D13) meant for charge-level matching too, or only for order totals?
4. Sample review of the ~111 candidate periods (F10, ฿732,448.81): real unposted receipts vs refunds/fees?

**Ask SAP/Aware** (drafts for Boat to send — Claude Code does not send):
5. Can `@INSURANCE` DocEntry be linked to its JE TransId (a field, or a fixed LineMemo/Ref convention), so
   POSTED can be proven per row rather than per batch?
6. Semantics: on `success with error`, are non-error rows committed? On `error`, is the whole file rejected?

---

## 5. RCL Motor 07 CANCEL vs 08 CREDITSHELL — separate analysis (not part of PR-1)

Logs (Gmail label "notification SAP upload", RCB_LIVE_DB, all `Status: error`):

| LogID | File | Batch | Error rows | Orders |
|---|---|---|---:|---:|
| 23850 | RCB_MOTOR_INSURANCE_RCB_07_RCL_MOTOR_PROCESS_3_CANCEL_20261126.csv | 20261126 | 95 | 12 |
| 23851 | RCB_MOTOR_INSURANCE_RCB_08_RCL_MOTOR_PROCESS_4_CREDITSHELL_20261126.csv | 20261126 | 17 | 11 |
| 23883 | RCB_MOTOR_INSURANCE_RCB_07_RCL_MOTOR_PROCESS_3_CANCEL_20261127.csv | 20261127 | 213 | 26 |
| 23884 | RCB_MOTOR_INSURANCE_RCB_08_RCL_MOTOR_PROCESS_4_CREDITSHELL_20261127.csv | 20261127 | 20 | 13 |

Cross-batch: 07 → 7 orders in both nights, 5 only 26 Nov, 19 only 27 Nov. 08 → 0 in both nights.
07 ∩ 08 = 0 orders on either night. Parsed signatures: `evidence/rcl_motor_07_08_log_signatures_*.json`
(order ids + messages only; parser `evidence/parse_sap_import_txt.py`). Note: the SAP message
"Cancelled order other period in DB must be Status Paid, Pending before Cancelled" contains commas — split on
`Row#`/`OrderId:` boundaries, not on every comma.

### 5.1 07 CANCEL — four different sub-causes

| Sub | Signature | Orders 26 Nov / 27 Nov | SAP state (SAP_LIVE_FULL, 2026-11-28) | Status of cause |
|---|---|---|---|---|
| C-A1 | `In DB Status Cancelled not allow to interface` | 5 / 19 | A complete cancel set already exists, **posted the same night by an earlier file**: cancel rows have BatchRunDate = the file's batch date and DocEntries below the same night's RCB 04 rows (26 Nov: 2622760–2622854; 27 Nov: 2624891–2625167). Across both nights 19 are `Cancelled` (C# rows) and 5 are `Cancelled (Change order / Rejected)`. Orders cancelled on 26 Nov do not reappear on 27 Nov. | **Inference**: same-night double route — RCB 02 CANCEL_NEW / RCB 03 CHANGE cancelled these RCL items before 07 ran (23845's success TXT contains `RCL-JE-InstallmentRCLCancelled : 261110483` and `RCL_BPInstallment-RecconNo` 100366–100370). Which file created which C# row is **not proven** (SAP rows carry no file ref). |
| C-A2 | same | L78189504, L78359599 in both nights | V1 has a 2025 one-period `Cancelled` C# row (TotalPeriods=1, `RCB-Transfer-อื่นๆ`, BRD 25082025 / 02082025) next to an uncancelled 6-period RCL spine | Known: `@TMPINSURANCE` staging / 2025 scope (changelog 2026-10-28, memory). Recurs nightly. Needs a Finance/Aware decision, not a view fix. |
| C-B | `Cannot change InvoiceNo when status Paid/Cancelled` + `other period … must be Status Paid, Pending before Cancelled` | same 4 both nights: L79536764, L79603084, L79865548, L79996868 (all Health `-1` items) | Trace L79536764-1: anchor = **P5**. CareOS P5 charge SUCCESSFUL 2026-07-04 (`chrg_688fnj6dq…`); SAP P5 Pending, no InvoiceNo, channel literal `NULL`; 07 sends P5 with blank InvoiceNo and Actual ฿1,843.20 | Same pattern as LogID 22049 group A: a Paid event never posted, so the cancel cannot apply. Confirmed for L79536764 only; other 3 UNVERIFIED. These charges would also show as `NO_SAP_DOC` in PR-1. |
| C-C | `Period: Status Cancelled must be end to TotalPeriod(10)` | L79890647 both nights | V1 has 9 `Cancelled (Change order / Rejected)` rows (BRD 19062026) + Paid/Pending; 07 sends P1 with `2_chrg_…` | UNVERIFIED — needs payload vs SAP row-by-row compare |

**Trace row — CANCEL (one row per process):** L80445817-1 P1 (batch 20261127, LogID 23883 Row#…):
07 payload `chrg_68c5vkb…`, ฿1,369.90, PD 14072026 → rejected "In DB Status Cancelled".
SAP: Paid DocEntry **2372817** (BRD 14072026) and its reversal **C# DocEntry 2625010**, Cancelled,
same InvoiceNo, BRD 27112026; P2–P10 likewise reversed by 2625011–2625019. Reversal reference = C# DocEntry
+ same InvoiceNo. The JE for that reversal is not yet traced (needs SAP JDT1, §5.4 Q3).

### 5.2 08 CREDITSHELL — one cause family, different from 07

| Signature | Orders 26 Nov / 27 Nov | Finding |
|---|---|---|
| `PolicyStatus: is duplicated` (+ `ActualReceived: is required`) | 11 / 13 | Every one of these items already has Paid `Credit Shell` rows posted **the same night** (26 Nov DocEntry 2622930–2622949; 27 Nov 2625259–2625289), before 08 ran. The only Credit Shell file that succeeded that night is RCB 04 (LogID 23847, `success with error`, `RefNo: RCB-JE-InstallmentRCL1stPeriod : 261110953`, `RCL-JE-InstallmentRCL : 261110485`; its 7 error orders do not overlap 08). 08 rows carry channel `RCB-Credit Shell` and blank ActualReceived. |
| `PaymentChannel: is not found in DB` + `Account Code on PaymentChannel is required` | 2 / 2 (L81246044, L81251179 / L81252792, L81253721) | The order's **second** charge is emitted with method `OME Omise QR Prompt Pay`, channel `RCB`, and fanned out to M1 with ฿645.21, while SAP already holds it on V1 with its real amount (e.g. L81246044-V1 DocEntry 2622933, ฿57.39). |

The 2026-10-29 de-duplication (RCL 08 skips items emitted by RCB 04; changelog) is **still in the live view**
(`sap_view.RCL_Motor_process_4_creditshell` sha256 `7af047d4…`, last modified 2026-11-27 03:35 UTC, references
`RCB_Motor_process_4_creditshell`) but did not stop these rows. Hypothesis to test: the skip key does not cover
rows RCB 04 emits under a different label/charge, or RCB 04's own evaluation differs. Needs a view diff on
fresh definitions — not concluded.

**Trace row — CREDITSHELL:** L81246044-V1 P1/1 (batch 20261126, LogID 23851 Row#6):
08 payload `chrg_69p4q32…`, TotalAmount ฿9,399.00, ActualReceived blank, channel `RCB-Credit Shell`, RefOrder
L79047761 → rejected "duplicated". SAP: Paid DocEntry **2622932** (same InvoiceNo, Actual ฿9,341.61, PD 16112026,
BRD 26112026), sibling M1 DocEntry 2622931 (฿645.21), second charge DocEntry 2622933 (฿57.39). Batch-level JE
ref from RCB 04: `RCL-JE-InstallmentRCL 261110485` / `RCB-JE-InstallmentRCL1stPeriod 261110953`; per-row JE
not verified. No reversal exists or is expected.

### 5.3 Why one file-level status must not be read as one cause

Both files show `Status: error`, and C-A1 and 08 look alike ("a later lane re-sends what an earlier lane
posted the same night"), but the mechanisms differ: 07 has no same-night awareness at all; 08 has an explicit
skip that fails to match. C-A2, C-B and C-C are unrelated to routing. Fixes, owners and urgency differ:
C-A1 and 08 are probably harmless rejections (posting exists); C-B hides real unposted receipts.

### 5.4 Suggested follow-ups (separate tickets, read-only first)

- 08-DIAG: diff fresh definitions of RCB 04 vs RCL 08 for the 4 additional-charge orders and 2 plain duplicates;
  explain why the skip misses. Fix only under DEPLOY GATE (nightly-run fix; Claude Code or Codex).
- 07-CLASSIFY: SELECT-only nightly report that tags each 07 row C-A1/A2/B/C before upload, using the same
  evidence as §5.1. Do not suppress rows until Finance answers Q1 below.

Questions:
- Finance Q1: for C-A1 and 08, the posting already exists via the RCB-lane file — is that the intended
  accounting (RCB-JE-… + RCL-JE-… refs), so the 07/08 rejections can be treated as expected?
- Finance Q2: C-A2 (L78189504, L78359599) — intended final state of the 2025 cancel vs the 6-period spine?
- Finance Q3: C-B — post the missing Paid periods first, then cancel (the LogID 22049 sequence)?
- Aware Q3: which import created C# DocEntry 2625010–2625019 (via `@TMPUPLOADLOG`/`@AINSURANCE`), and the JE
  TransId for those reversal rows?
- Aware Q4: confirm C-A2 comes from `@TMPINSURANCE` staging rows.

---

## 6. Reference index

Repo: `docs/AGENT_RULES.md`; `docs/AS_BUILT_V3.md`; `docs/design/SAP_RUNBOOK_v3.md` §1, §5b; `docs/design/SAP_PIPELINE_E2E_DESIGN_v3.md`;
`docs/SAP_SCHEDULER_INVENTORY.md`; `sql/ddl/005_recon_all_charges.sql`, `015_fn_invoice_no.sql`, `073_v3_post_import_row_reconciliation.sql`;
`docs/FINDINGS_IMPORT_22049_20260914.md`; `docs/FINDINGS_RCL_CREDITSHELL_ROUTED_TO_RCB_20261019.md`;
`docs/knowledge/30_SAP_CHANGELOG.md` entries 2026-10-28/29 and 2026-10-31; `docs/knowledge/10_SAP_CONTEXT.md` addenda 2026-10-06.
Live objects read: `sap_integration_v2.SAP_LIVE_FULL`, `sap_integration_v3.{recon_careos_charges, stg_payment_events, stg_schedule,
export_archive, v3_post_import_row_reconciliation, INFORMATION_SCHEMA.ROUTINES}`, `sap_view.INFORMATION_SCHEMA.VIEWS`,
`careos.{carepay_charges, carepay_transactions, careos_orders}`.
Gmail: LogIDs 23845, 23847, 23850, 23851, 23883, 23884 (TXT), error XLSX for 23851 and 23883 (key columns only).
Raw TXT/XLSX are not copied here (may contain customer data); they stay in Gmail.
