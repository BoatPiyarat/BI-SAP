# Recovery status

| Phase | State | Evidence / next step |
|---|---|---|
| R1 | DONE_REVIEWED | DDL 118 classified 3,167 rows at 2026-11-30 02:12:43 UTC. |
| R2-B Step 1 | PARTIAL_V3_SHADOW_WRITTEN | V3 preserves V2 population/holds, clamps all 96 new postings to 11/2026, mirrors 609 SAP-Paid rows verbatim, and writes two gated shadow CSVs. No SAP upload. See R2_B_MANIFEST_20261130.md. |
| R2-B Step 2 | DONE_DIAGNOSED | 87 uncovered items classified: 27 cancellation-filter omissions and 60 reviewed eligibility/upstream-spine-chain omissions. No adapter built. See R2_B_UNCOVERED_DIAGNOSIS_20261130.md. |
