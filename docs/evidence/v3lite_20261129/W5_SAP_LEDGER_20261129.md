# W5 SAP ledger + period extract evidence — 2026-11-29

Source timestamp: final Cloud Run execution completed 2026-11-29 16:24:25 UTC.

## Built and executed

- New Cloud Run job `sap-ledger-extract-job`; final image digest
  `sha256:167c1f1224eed51662db9df0a4ad4709b8d1bd1c5c1fc914c5728a4b598dbb64`.
- Final execution `sap-ledger-extract-job-qptl7` succeeded. Exact immutable GCS run:
  `20261129T162359Z_176f951c` under `gs://rcb-bronze-zone/SAP/ledger/<db>/<table>/`.
- SAP access is SELECT-only. The existing `sap-extract-job` was not modified. No scheduler or IAM
  change was made.
- The mandated service account can write GCS but cannot read the new BigQuery tables. To preserve
  the no-IAM-change boundary, the job extracts SAP→GCS and the authenticated operator loaded the
  exact run into the new V3 tables. Load jobs: OFPR
  `bqjob_r392ab221d2820ce0_000001a2281fa9a2_1`, OJDT
  `bqjob_r866130afecaeff7_000001a2281fbd5a_1`, JDT1
  `bqjob_r1fb66b10ce252eaa_000001a2281fd992_1`.

## Real-data row counts

| Company database | OFPR | OJDT (RefDate ≥ 2026-08-01) | JDT1 (RefDate ≥ 2026-08-01) |
|---|---:|---:|---:|
| RCB_DB_UAT | 36 | 0 | 0 |
| RCB_ISSUE_DB | 48 | 21 | 126 |
| RCB_LIVE_DB | 48 | 9,359 | 226,433 |
| RCL_DB_UAT | 48 | 0 | 0 |
| RCL_ISSUE_DB | 60 | 1,717 | 218,793 |
| RCL_LIVE_DB | 60 | 2,533 | 312,769 |
| **Total** | **300** | **13,630** | **758,121** |

The run manifest records the same totals. Empty UAT journal files are valid zero-row extracts.

## OFPR comparison

At verification time, `RCB_LIVE_DB` and `RCL_LIVE_DB` each had the current OFPR row
`F_RefDate=2026-11-01`, `T_RefDate=2026-11-30`, `PeriodStat=N`. The active
`vw_sap_period_lock_rule` row was period `2026-11`, `open_period_start=2026-11-01`; both live
databases agree. ISSUE databases also agree but are not production evidence. The SAP `Code`/`Name`
value is `2026-08` despite the November date range, so the view deliberately uses the authoritative
date window rather than the label.

## JE link measurement and traced cases

Against `sap_mirror_doc.UpdateDate >= 2026-08-01`, 263,895 of 296,064 documents have at least one
exact-key candidate in `vw_insurance_row_je_link`: **89.1344439040%**. Exact keys are `U_OrderNo`,
`Ref1`, `Ref2`, `Ref3Line`, and the exact pre-underscore `LineMemo` item prefix. LIVE databases
rank ahead of ISSUE/UAT; PaymentDate ranks candidates by closest RefDate. `candidate_count` is
retained because this is candidate evidence, not unique JE certification.

| Insurance row | Result |
|---|---|
| L80445817-1 / DocEntry 2372817 | Candidate RCL_LIVE_DB TransId 24935 line 46, RefDate 2026-08-22; 32 candidates. PaymentDate is 2026-07-14, outside the first-run JE cutoff, so not uniquely certified. |
| L80445817-1 / DocEntry 2625010 | Same ranked candidate and 32-candidate ambiguity; not uniquely certified. |
| L81246044-M1 / DocEntry 2622931 | RCB_LIVE_DB TransId 87416 line 0, RefDate/PaymentDate 2026-11-16; 9 candidates. |
| L81246044-V1 / DocEntry 2622932 | RCB_LIVE_DB TransId 87416 line 2, RefDate/PaymentDate 2026-11-16; 12 candidates. |
| L81246044-V1 / DocEntry 2622933 | RCB_LIVE_DB TransId 87420 line 5, RefDate/PaymentDate 2026-11-25; 12 candidates. |
| L80967351-1 / DocEntry 2553224 | No exact-key JE candidate in the extracted OJDT/JDT1 population. |

The required ten-row sample was returned by the committed verifier. No customer names, phones,
IDs, or raw logs are committed here.

## Operational limits

- No scheduler exists. A recurring 20:45 ICT run remains approval-gated.
- Recurring BigQuery load/merge also needs an approved execution identity or a separately operated
  loader; granting the mandated Cloud Run service account BigQuery access would be an IAM change.
- `OJDT`/`JDT1` incremental extraction follows per-database RefDate watermarks with a one-day
  overlap. OFPR is full each run.
