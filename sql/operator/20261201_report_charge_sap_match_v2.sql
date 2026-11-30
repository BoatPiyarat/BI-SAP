-- W3d consolidated read-only verification and report.
SELECT FORMAT_DATE('%Y-%m',charge_date_ict) month,'v1' version,match_status,COUNT(*) charges,ROUND(SUM(amount_thb),2) thb
FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match`
WHERE match_status IN ('NO_SAP_DOC','AMBIGUOUS') GROUP BY month,version,match_status
UNION ALL
SELECT FORMAT_DATE('%Y-%m',charge_date_ict),'v2',match_status,COUNT(*),ROUND(SUM(amount_thb),2)
FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match_v2`
WHERE match_status IN ('NO_SAP_DOC','AMBIGUOUS') GROUP BY 1,3 ORDER BY 1,2,3;

SELECT class,COUNT(*) charges,ROUND(SUM(amount_thb),2) thb,MAX(source_snapshot_ts) snapshot_ts
FROM `pacific-plating-282708.sap_integration_v3.recovery_missing_charge_class_v2`
WHERE charge_date_ict BETWEEN DATE '2026-11-01' AND DATE '2026-11-30'
GROUP BY class ORDER BY class;

SELECT 'AT5' test,
 (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match_v2`) row_count,
 (SELECT ROUND(SUM(amount_thb),2) FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match_v2`) thb,
 (SELECT COUNTIF(charge_id IS NULL) FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match_v2`) null_ids;

SELECT 'AT6' test,COUNT(*) duplicated_owned_docs FROM (
 SELECT d FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match_v2` m,UNNEST(m.sap_docentries) d
 WHERE match_tier IN ('T1','T2','T2S') GROUP BY d HAVING COUNT(DISTINCT charge_id)>1);

SELECT order_id,charge_id,period,amount_thb,match_status,match_tier,evidence_level,sap_docentries
FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match_v2`
WHERE order_id IN ('L80967351','L81246044') ORDER BY order_id,amount_thb DESC;

SELECT period_state,COUNT(*) cells,ROUND(SUM(careos_sum),2) careos_thb,ROUND(SUM(sap_paid_sum),2) sap_thb
FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_period_summary_v2`
GROUP BY period_state ORDER BY period_state;
