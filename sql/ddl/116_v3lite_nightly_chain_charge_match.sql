-- 116_v3lite_nightly_chain_charge_match.sql
-- DEPLOY GATED. Approved by Boat 2026-11-30 ("deploy OK W3"), accepting the 6.3972% ambiguous
-- multi-charge-period rate versus the brief's 5% stop ratio.
-- Built 2026-11-30 from live sp_nightly_state_and_recon_refresh SHA-256:
-- 11f40bbef39a882002b3da9768b9dd9b6131a7d8defb67c4fae29e22c4afa692
-- Only change: one final CALL to the charge-level SAP matcher (runs last so every retained step
-- completes first). Rollback: re-apply the same body without the last CALL.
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
  CALL `pacific-plating-282708.sap_integration_v3.sp_build_charge_sap_match`(DATE '2026-01-01', CURRENT_DATE('Asia/Bangkok'));
END;
