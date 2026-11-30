# Deploy packet — V3-lite matcher v2 — 2026-12-01

PREPARED, NOT EXECUTED. Requires Class-A PASS and explicit deploy approval.

Live hash: `sp_nightly_state_and_recon_refresh` SHA-256 `5660df3554ec030d8aa11280f9b32cbc719738abb3759543d837bb40fa2eb41e`. V2 matcher hash: `50ad8259f47beb48f49fdffe6b028b6fc5ff315d81ccbcc5a241f09a1ea5bfb7`. Exact SQL dry-run: 0 bytes.

## Exact SQL

```sql
CREATE OR REPLACE PROCEDURE `pacific-plating-282708.sap_integration_v3.sp_nightly_state_and_recon_refresh`()
BEGIN
  CALL `pacific-plating-282708.sap_integration_v3.sp_refresh_stg_order_dim`();
  CALL `pacific-plating-282708.sap_integration_v3.sp_refresh_stg_payment_events`();
  CALL `pacific-plating-282708.sap_integration_v3.sp_refresh_stg_schedule`();
  CALL `pacific-plating-282708.sap_integration_v3.sp_refresh_sap_mirror_doc_incremental`('NIGHTLY:scheduled');
  CALL `pacific-plating-282708.sap_integration_v3.sp_refresh_sap_mirror_state`('NIGHTLY:scheduled');
  CALL `pacific-plating-282708.sap_integration_v3.sp_recon_all_charges`();
  CALL `pacific-plating-282708.sap_integration_v3.sp_refresh_expected_state`();
  CALL `pacific-plating-282708.sap_integration_v3.sp_run_validation`();
  CALL `pacific-plating-282708.sap_integration_v3.sp_refresh_delta_export`();
  CALL `pacific-plating-282708.sap_integration_v3.sp_refresh_interface_daily_status`();
  CALL `pacific-plating-282708.sap_integration_v3.sp_build_charge_sap_match_v2`(DATE '2026-01-01', CURRENT_DATE('Asia/Bangkok'));
END;
```

## Rollback

Recapture live body and abort on hash drift. Reapply the exact block above with only the final procedure name changed from `sp_build_charge_sap_match_v2` to `sp_build_charge_sap_match`. This restores the captured live behavior.
