-- Batch 6 immutable hold/manifest snapshot; zero payload rows passed release gates.
DECLARE sid STRING DEFAULT 'R2B-20261130-BATCH6-CHANGE-V1';
ASSERT (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot` WHERE snapshot_id=sid)=0 AS 'snapshot already has payload rows';
ASSERT (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_hold` WHERE snapshot_id=sid)=0 AS 'snapshot holds already exist';
ASSERT (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_shadow_manifest` WHERE snapshot_id=sid)=0 AS 'snapshot manifest already exists';

INSERT INTO `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_hold`
(snapshot_id,disposition,route,charge_id,order_item,source_amount_thb,hold_code,hold_reason,detected_at)
SELECT sid,'CHANGE_ORDER',
  IF(REGEXP_CONTAINS(old_order_item,r'-[MV][0-9]*$'),'MOTOR','NONMOTOR'),
  new_order_id,old_order_item,funded_total_thb,
  CASE
    WHEN in_transit THEN 'IN_TRANSIT'
    WHEN new_order_item IS NULL THEN 'REPLACEMENT_ITEM_NOT_MAPPED'
    WHEN new_order_item='L81175178-1' THEN 'RCL_ROUTE_EXCLUDED_FROM_RCB04'
    ELSE 'LIVE_V2_NO_ROW_FUNDING_NOT_PROVEN' END,
  CASE
    WHEN in_transit THEN 'change_date_ict >= 2026-11-28; leave to the live V2 chain'
    WHEN new_order_item IS NULL THEN 'W7b suffix-preserving CareOS replacement-item join returned NULL'
    WHEN new_order_item='L81175178-1' THEN 'RCB_Motor_process_4_creditshell emitted the row, but vw_creditshell_flow_classification requires ROUTE_RCL_CREDIT_SHELL; never duplicate or misroute it through RCB 04'
    ELSE 'OrderItem was absent from every authorized live V2 change/credit-shell producer and funding_class=FUNDING_NOT_PROVEN; do not invent a row' END,
  CURRENT_TIMESTAMP()
FROM `pacific-plating-282708.sap_integration_v3.recon_change_order_sap_state`
WHERE change_month='2026-11' AND new_sap_state='NOT_IN_SAP';

INSERT INTO `pacific-plating-282708.sap_integration_v3.r2b_recovery_shadow_manifest`
(snapshot_id,disposition,route,file_uri,recommended_production_uri,row_count,item_count,new_posting_count,amount_thb,sha256,built_at)
VALUES
(sid,'CHANGE_ORDER_CANCEL','MOTOR',
 'gs://rcb-bronze-zone/SAP/recovery_shadow/20261130/INSURANCE_RCB_02_CANCEL_CHANGE_RECOVERY_R2B_BATCH6_CHANGE_20261130_V1.csv',
 'gs://interface-file/RCB_MOTOR/INSURANCE_RCB_02_CANCEL_CHANGE_RECOVERY_R2B_BATCH6_CHANGE_20261130_V1.csv',
 0,0,0,0,'85dbbfb6d580d73b9a9cc611c8601a77c3692316a40521978a3de8d1085eb256',CURRENT_TIMESTAMP()),
(sid,'CREDIT_SHELL_PAID','MOTOR',
 'gs://rcb-bronze-zone/SAP/recovery_shadow/20261130/INSURANCE_RCB_08_RCL_CREDITSHELL_RECOVERY_R2B_BATCH6_CHANGE_20261130_V1.csv',
 'gs://interface-file/RCB_MOTOR/INSURANCE_RCB_08_RCL_CREDITSHELL_RECOVERY_R2B_BATCH6_CHANGE_20261130_V1.csv',
 0,0,0,0,'85dbbfb6d580d73b9a9cc611c8601a77c3692316a40521978a3de8d1085eb256',CURRENT_TIMESTAMP());

ASSERT (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_hold` WHERE snapshot_id=sid)=77 AS 'expected 65 non-transit plus 12 missing-and-in-transit';
ASSERT (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_shadow_manifest` WHERE snapshot_id=sid)=2 AS 'expected two zero-row shadow files';
