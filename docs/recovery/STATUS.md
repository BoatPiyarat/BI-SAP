# Recovery status

| Phase | State | Evidence / next step |
|---|---|---|
| R1 | DONE_REVIEWED | DDL 118 classified 3,167 rows at 2026-11-30 02:12:43 UTC. |
| R2-B Step 1 | IMPORT_LOG_SUCCESS; MIRROR_ACK_PENDING | LogID `23915` succeeded for Batch 1 eligible Paid; LogID `23920` succeeded for cancel-waiting Paid (5 items). `SAP_LIVE_FULL` reloads only around 01:00 ICT, so same-day imports cannot appear in the 21:00 chain. See R2_B_MANIFEST_20261130.md. |
| R2-B Step 2 | DONE_DIAGNOSED | 87 uncovered items classified: 27 cancellation-filter omissions and 60 reviewed eligibility/upstream-spine-chain omissions. No adapter built. See R2_B_UNCOVERED_DIAGNOSIS_20261130.md. |

| R2-B Batch 2 | SHADOW_READY_WITH_HOLDS | Snapshot `R2B-20261130-BATCH2-V1`: 89 items conserved; 3 cancel-waiting Motor items released (15 rows, 4 postings, THB 8,849.27); 86 items held by explicit code. Four partitioned shadow CSVs written and SHA-256 verified; no production upload. See R2_B_MANIFEST_20261130.md. |
| R2-B Batch 5 | CORRECTED_V2_PICKED_UP; RESULT_PENDING | LogIDs `23918` and `23919` rejected every row because the files used `C#<order>` instead of plain OrderID; no row posted. Claude Code stripped only that prefix and re-uploaded the two corrected `INSURANCE_RCB_..._V2.csv` files at 21:51 ICT; SAP picked them up about 22:15 ICT. See R2_B_MANIFEST_20261130.md. |
| R2-B Batch 7 | CORRECTED_V2_PICKED_UP; RESULT_PENDING | LogID `23921` rejected every row for the same prefixed-OrderID error; no row posted. Corrected NonMotor file `INSURANCE_RCB_05_RCL_NONMOTOR_PROCESS_3_CANCEL_RECOVERY_R2B_BATCH7_AFTER_PAID_20261130_V2.csv` was re-uploaded at 21:51 ICT and picked up about 22:15 ICT. Source branch/commit: `v3lite/recovery-b-20261130` / `11c9bbf`. |
| R2-B Batch 6 | SHADOW_ZERO_ROWS_WITH_HOLDS | Step A: 765 November chains; 144 fully reflected, 621 incomplete, 26 IN_TRANSIT. Snapshot `R2B-20261130-BATCH6-CHANGE-V1`: zero payload rows; 77 missing-new-item holds. Two exact-56-column header-only shadow files uploaded; no production write. See `docs/evidence/change_order_recon_20261130/RESULTS.md`. |
| R2-B Batch 8 | NOT_UPLOADED_LIVE_VIEW_COVERED | Snapshot `R2B-20261130-BATCH8-CREATE-V1` proposed 4 rows / 2 orders / THB 85,786.13, but both 2026-11-30-charged orders and all rows are now in live `sap_view.RCB_Motor_process_create`; normal V2 will send them. Future create recovery must exclude orders currently produced by the live create view. |
| R2-B Group A | NOT_UPLOADED_MATCHER_FALSE_GAP | Period-level check against 2026-11-30 22:50 ICT `SAP_LIVE_FULL`: 2,238/2,426 charges / THB 32,158,898.57 already reconcile within THB 10 at `(order, period)` level. Corrected matcher work is required before recovery; branch `v3lite/recovery-b-20261130`, commits `88389c9`, `d8393c9`. |
