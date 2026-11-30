# Recovery status

| Phase | State | Evidence / next step |
|---|---|---|
| R1 | DONE_REVIEWED | DDL 118 classified 3,167 rows at 2026-11-30 02:12:43 UTC. |
| R2-B Step 1 | PARTIAL_SHADOW_WRITTEN | Immutable V2 gate released 90 eligible NonMotor items / 777 rows / THB 134,918.30 and 5 cancel-waiting NonMotor items / 50 rows / THB 9,914.20 to two shadow CSVs. Two Motor items / THB 4,706.30 held for incomplete spine. No SAP upload. See R2_B_MANIFEST_20261130.md. |
| R2-B Step 2 | DONE_DIAGNOSED | 87 uncovered items classified: 27 cancellation-filter omissions and 60 reviewed eligibility/upstream-spine-chain omissions. No adapter built. See R2_B_UNCOVERED_DIAGNOSIS_20261130.md. |
