-- Batch 6 Step A report; read-only.
SELECT change_month,old_sap_state,new_sap_state,COUNT(*) chain_count,
  ROUND(SUM(funded_total_thb),2) funded_thb,
  ROUND(SUM(old_sap_paid_thb),2) old_sap_paid_thb,
  ROUND(SUM(new_sap_paid_thb),2) new_sap_paid_thb
FROM `pacific-plating-282708.sap_integration_v3.recon_change_order_sap_state`
GROUP BY 1,2,3 ORDER BY 1,2,3;

SELECT IF(change_month='2026-11','2026-11','TOTAL') scope,
  old_sap_state,new_sap_state,COUNT(*) chain_count,
  ROUND(SUM(funded_total_thb),2) funded_thb
FROM `pacific-plating-282708.sap_integration_v3.recon_change_order_sap_state`
WHERE change_month='2026-11' OR TRUE
GROUP BY GROUPING SETS ((scope,old_sap_state,new_sap_state),())
ORDER BY scope,old_sap_state,new_sap_state;

SELECT CASE
    WHEN in_transit THEN 'IN_TRANSIT'
    WHEN new_order_item IS NULL THEN 'REPLACEMENT_ITEM_NOT_MAPPED'
    WHEN old_sap_state='STILL_ACTIVE' AND new_sap_state='NOT_IN_SAP' THEN 'OLD_ACTIVE_NEW_MISSING'
    WHEN old_sap_state='CANCELLED_WITH_C_ROWS' AND new_sap_state='NOT_IN_SAP' THEN 'OLD_CANCELLED_NEW_MISSING'
    WHEN old_sap_state='NOT_IN_SAP' THEN 'OLD_NOT_IN_SAP'
    WHEN new_sap_state='CREATED_PENDING' THEN 'NEW_PENDING'
    WHEN new_sap_state='PAID_WRONG_AMOUNT_OR_CHANNEL' THEN 'NEW_PAID_WRONG_AMOUNT_OR_CHANNEL'
    ELSE 'OTHER_NOT_FULLY_REFLECTED' END reason,
  COUNT(*) chain_count,ROUND(SUM(funded_total_thb),2) funded_thb,
  ARRAY_AGG(old_order_item ORDER BY old_order_item LIMIT 3) sample_old_items
FROM `pacific-plating-282708.sap_integration_v3.recon_change_order_sap_state`
WHERE change_month='2026-11'
  AND NOT(old_sap_state='CANCELLED_WITH_C_ROWS' AND new_sap_state='PAID_CORRECTLY')
GROUP BY 1 ORDER BY 1;

SELECT old_order_id,old_order_item,new_order_id,new_order_item,change_date_ict,payment_option,
  funding_class,credit_shell_carried_thb,additional_charge_thb,refund_thb,funded_total_thb,
  old_sap_state,new_sap_state,latest_import_error_class,in_transit
FROM `pacific-plating-282708.sap_integration_v3.recon_change_order_sap_state`
WHERE change_month='2026-11'
  AND NOT(old_sap_state='CANCELLED_WITH_C_ROWS' AND new_sap_state='PAID_CORRECTLY')
ORDER BY change_date_ict,old_order_item;
