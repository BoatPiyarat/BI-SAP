-- READ ONLY. AT3-AT9 verification for the latest 2026-to-today W3 snapshot.
DECLARE p_from DATE DEFAULT DATE '2026-01-01';
DECLARE p_to DATE DEFAULT CURRENT_DATE('Asia/Bangkok');

WITH source AS (
  SELECT c.id charge_id, CAST(c.amount AS NUMERIC)/100 amount_thb
  FROM `pacific-plating-282708.careos.carepay_charges` c
  JOIN `pacific-plating-282708.careos.carepay_transactions` t ON t.id=c.transaction_id
  JOIN `pacific-plating-282708.careos.careos_orders` o ON o.payment=CONCAT('transactions/',t.id)
  WHERE c.status='SUCCESSFUL' AND DATE(c.update_time,'Asia/Bangkok') BETWEEN p_from AND p_to
), actual AS (
  SELECT * FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match`
  WHERE charge_date_ict BETWEEN p_from AND p_to
), multi AS (
  SELECT order_id,period FROM actual GROUP BY order_id,period HAVING COUNT(*)>1
)
SELECT 'AT3_AT5_AT6_AT7_STOP_RATIOS' test,
 (SELECT COUNT(*) FROM source) source_rows,
 (SELECT COUNT(*) FROM actual) actual_rows,
 (SELECT SUM(amount_thb) FROM source) source_amount,
 (SELECT SUM(amount_thb) FROM actual) actual_amount,
 (SELECT COUNTIF(charge_id IS NULL) FROM actual) null_charge_ids,
 (SELECT COUNT(*) FROM (SELECT docentry FROM actual,UNNEST(sap_docentries) docentry GROUP BY docentry HAVING COUNT(DISTINCT charge_id)>1)) multiply_owned_docs,
 (SELECT COUNTIF(masked_by_legacy) FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_period_summary`) masked_periods,
 (SELECT SAFE_DIVIDE(COUNTIF(n_ambiguous>0),COUNT(*)) FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_period_summary` JOIN multi USING(order_id,period)) ambiguous_multi_period_rate,
 (SELECT SAFE_DIVIDE(COUNTIF(match_tier='T2'),COUNTIF(STARTS_WITH(match_status,'MATCHED_'))) FROM actual) positional_match_rate,
 (SELECT ANY_VALUE(source_snapshot_ts) FROM actual) source_snapshot_ts;

SELECT 'AT4_L80967351' test,charge_id,order_id,period,amount_thb,match_status,match_tier,
 sap_docentries,sap_order_items,flags,source_snapshot_ts
FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match`
WHERE order_id='L80967351' ORDER BY amount_thb DESC;

SELECT 'AT9_L81246044' test,charge_id,order_id,period,amount_thb,match_status,match_tier,
 sap_docentries,sap_order_items,flags,source_snapshot_ts
FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match`
WHERE order_id='L81246044' ORDER BY amount_thb DESC;

SELECT 'AT8_SAMPLE' test,charge_id,order_id,period,amount_thb,charge_date_ict,match_status,
 sap_docentries,sap_order_items,sap_invoice_no,sap_actual_sum,ambiguity_reason,source_snapshot_ts
FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match`
WHERE match_status IN ('NO_SAP_DOC','MATCHED_POSITIONAL','AMBIGUOUS')
QUALIFY ROW_NUMBER() OVER(PARTITION BY match_status ORDER BY FARM_FINGERPRINT(charge_id))<=10
ORDER BY match_status,charge_id;
