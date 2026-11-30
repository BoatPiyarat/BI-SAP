INSERT INTO `pacific-plating-282708.sap_integration_v3.r2b_recovery_shadow_manifest`
(snapshot_id,disposition,route,file_uri,recommended_production_uri,row_count,item_count,
 new_posting_count,amount_thb,sha256,built_at)
VALUES (
 'R2B-20261130-BATCH7-CANCEL-AFTER-PAID-V1','CANCEL','RCL_NONMOTOR',
 'gs://rcb-bronze-zone/SAP/recovery_shadow/20261130/INSURANCE_RCL_03_RCL_NONMOTOR_CANCEL_RECOVERY_R2B_BATCH7_CANCEL_AFTER_PAID_20261130_000000000000.csv',
 'gs://interface-file/RCB_NONMOTOR/INSURANCE_RCL_03_RCL_NONMOTOR_CANCEL_RECOVERY_R2B_BATCH7_CANCEL_AFTER_PAID_20261130.csv',
 50,5,0,68372.60,'14a20fbbb44ad257a9e49fad5131d242299c2eaf4cf3ed96c855b7fdb0933e1e',CURRENT_TIMESTAMP()
);
