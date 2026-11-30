-- Canonical Batch 2 gate and proof. Run only through scripts/bq_safe_query.sh.
WITH p AS (SELECT * FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot` WHERE snapshot_id='R2B-20261130-BATCH2-V1'),
m AS (SELECT U_OrderItem,U_Period,ANY_VALUE(U_InvoiceNo) U_InvoiceNo,ANY_VALUE(PaymentDate) PaymentDate,ANY_VALUE(U_ActualReceived) U_ActualReceived FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` WHERE NOT STARTS_WITH(IFNULL(U_OrderID,''),'C#') AND TransactionStatus='Paid' GROUP BY U_OrderItem,U_Period HAVING COUNT(*)=1),
c AS (SELECT charge_id,period,amount_thb FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match` WHERE match_status='NO_SAP_DOC')
SELECT 'GATE' proof,'ALL' disposition,'ALL' route,COUNT(*) row_count,COUNT(DISTINCT OrderItem) items,COUNTIF(real_charge_date IS NOT NULL) new_postings,
 CAST(ROUND(SUM(IF(real_charge_date IS NOT NULL,ActualReceived,0)),2) AS STRING) value_1,
 CAST(COUNTIF(TransactionStatus NOT IN('Paid','Pending')) AS STRING) value_2,
 CAST(COUNT(*)-COUNT(DISTINCT CONCAT(OrderItem,'|',Period)) AS STRING) value_3
FROM p
UNION ALL
SELECT 'MIRRORED_DIFF',p.disposition,p.route,COUNT(*),COUNT(DISTINCT p.OrderItem),0,
 CAST(COUNTIF(p.InvoiceNo IS DISTINCT FROM m.U_InvoiceNo) AS STRING),CAST(COUNTIF(p.PaymentDate IS DISTINCT FROM m.PaymentDate) AS STRING),CAST(COUNTIF(p.ActualReceived IS DISTINCT FROM m.U_ActualReceived) AS STRING)
FROM p JOIN m ON m.U_OrderItem=p.OrderItem AND m.U_Period=p.Period  GROUP BY p.disposition,p.route
UNION ALL
SELECT 'NEW_POSTING_AMOUNT',p.disposition,p.route,COUNT(*),COUNT(DISTINCT p.OrderItem),COUNT(*),
 CAST(COUNTIF(NOT EXISTS(SELECT 1 FROM c WHERE c.charge_id IN UNNEST(SPLIT(p.charge_id,',')) AND c.period=p.Period AND ABS(p.ActualReceived-CAST(c.amount_thb AS FLOAT64))<=0.001)) AS STRING),FORMAT_DATE('%m/%Y',MIN(SAFE.PARSE_DATE('%d%m%Y',p.PaymentDate))),FORMAT_DATE('%m/%Y',MAX(SAFE.PARSE_DATE('%d%m%Y',p.PaymentDate)))
FROM p WHERE p.real_charge_date IS NOT NULL GROUP BY p.disposition,p.route
ORDER BY proof,disposition,route;
