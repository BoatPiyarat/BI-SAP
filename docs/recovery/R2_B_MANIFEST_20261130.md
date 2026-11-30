# R2-B manifest — 2026-11-30

State: **STOPPED_NEW_MONEY_FACT**. No CSV was created and nothing was written to GCS or SAP.

Source: `sap_integration_v3.recovery_missing_charge_class`, `recon_charge_sap_match`, `SAP_LIVE_FULL`, `recon_cancel_sap_state`, CareOS order-item/refund evidence. Query timestamp: 2026-11-30 08:45:15 UTC.

| File | Rows | THB | SHA-256 |
|---|---:|---:|---|
| None | 0 | 0.00 | n/a |

| Disposition | Charges | THB | Reason |
|---|---:|---:|---|
| ELIGIBLE | 162 | 237,896.22 | Await continuation after money-fact review. |
| CANCEL_WAITING_ON_PAID | 37 | 60,694.84 | Cancelled item must receive and acknowledge Paid before cancel. |
| DROP_OUT_OF_YEAR_SCOPE | 36 | 60,872.42 | Date basis before 2026. |
| DROP_REFUND_EVIDENCE | 7 | 12,636.50 | CareOS refund record exists for the transaction. |

Gate: **NOT RUN** because the accounting-impact stop occurred before exact immutable candidate rows existed. PaymentDate before/after the 2026-12-01 14:00 ICT close was therefore not assigned.

Operator continuation after Boat/Finance acknowledges the refreshed money dispositions: build exact RCL Motor and NonMotor new-payment snapshots, assign real charge date before close or `01122026` after close according to `vw_sap_period_lock_rule`, run the canonical 56-column gate, then write only `RECOVERY_` files to `gs://rcb-bronze-zone/SAP/recovery_shadow/20261130/`. Do not write `gs://interface-file` and do not upload to SAP.
