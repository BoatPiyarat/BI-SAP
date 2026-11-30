# Finding — 2026 missing-charge recovery

PROVISIONAL: `sap_integration_v3.recovery_missing_charge_class`, snapshot 2026-11-30 02:12:43 UTC, contains 3,167 NO_SAP_DOC/AMBIGUOUS charges for 2026-01-01..2026-11-27. See `docs/recovery/R1_CLASSIFICATION_20261130.md` for month/class money impact. No accounting correction or interface file was made.

## R2-B refresh stop — 2026-11-30 15:45 ICT

Source query: `sql/operator/20261130_r2b_refresh_period_pending.sql`; query timestamp **2026-11-30 08:45:15 UTC / 15:45:15 ICT**; matcher snapshot **2026-11-29 21:55:45 UTC**. The R1 `PERIOD_PENDING` population conserved exactly at **242 charges / THB 372,099.98**. Money remains **PROVISIONAL** pending SAP-side posting/JE proof.

| Current disposition | Charges | THB |
|---|---:|---:|
| ELIGIBLE | 162 | 237,896.22 |
| CANCEL_WAITING_ON_PAID | 37 | 60,694.84 |
| DROP_OUT_OF_YEAR_SCOPE | 36 | 60,872.42 |
| DROP_REFUND_EVIDENCE | 7 | 12,636.50 |
| **Total** | **242** | **372,099.98** |

No row was newly Paid, no test-customer row was found, and no row lost current Pending status in this refresh. Item-grain routing found only RCL survivors; cancelled items remain held until Paid is acknowledged, then their cancel can proceed. The first routing diagnostic was item-grain and therefore nonadditive for charge money; the table above is the corrected charge-grain conservation result.

This is a new money fact under `AGENT_RULES.md`, so R2-B stopped before candidate construction, pre-export gating, CSV creation, or GCS write.
