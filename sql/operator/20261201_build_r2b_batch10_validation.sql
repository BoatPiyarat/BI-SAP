CREATE TABLE `pacific-plating-282708.sap_integration_v3.r2b_batch10_validation`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(), INTERVAL 14 DAY)) AS
WITH target AS (
  SELECT t.order_item,t.period,t.amount_thb,t.charge_date_ict,c.third_party_id
  FROM `pacific-plating-282708.sap_integration_v3.r2b_batch9_target_20261201` t
  JOIN `pacific-plating-282708.careos.carepay_charges` c ON c.id=t.charge_id
  WHERE t.route='NONMOTOR'
), payload AS (
  SELECT p.*,SAFE_CAST(p.Period AS INT64) period_n,
    SAFE_CAST(p.TotalPeriods AS INT64) total_n
  FROM `pacific-plating-282708.sap_integration_v3.r2b_batch10_payload` p
), sap AS (
  SELECT s.U_OrderItem order_item,s.U_Period period,
    COUNTIF(LOWER(s.TransactionStatus)='paid' AND s.PaymentDate IS NOT NULL
      AND s.PaymentDate!='' AND NOT STARTS_WITH(IFNULL(s.U_OrderID,''),'C#')) paid_docs,
    COUNTIF(LOWER(s.TransactionStatus)='pending'
      AND NOT STARTS_WITH(IFNULL(s.U_OrderID,''),'C#')) pending_docs
  FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` s
  WHERE s.U_OrderItem IN (SELECT DISTINCT order_item FROM target)
  GROUP BY 1,2
), cancelled AS (
  SELECT DISTINCT U_OrderItem order_item
  FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL`
  WHERE U_OrderItem IN (SELECT DISTINCT order_item FROM target)
    AND (STARTS_WITH(COALESCE(U_OrderID,''),'C#')
      OR LOWER(TransactionStatus) IN ('cancelled','cancelled (change order / rejected)'))
), earlier_bad AS (
  SELECT DISTINCT t.order_item
  FROM target t
  JOIN sap s ON s.order_item=t.order_item AND s.period<t.period
  LEFT JOIN target earlier
    ON earlier.order_item=s.order_item AND earlier.period=s.period
  WHERE s.pending_docs>0 AND s.paid_docs=0 AND earlier.order_item IS NULL
), item AS (
  SELECT x.order_item,
    COUNT(p.OrderItem) payload_rows,COUNT(DISTINCT p.period_n) payload_periods,
    MAX(p.total_n) total_periods,MIN(p.period_n) min_period,MAX(p.period_n) max_period,
    COUNTIF(t.order_item IS NOT NULL) target_rows,
    COUNTIF(t.order_item IS NOT NULL AND LOWER(p.TransactionStatus)='paid'
      AND p.InvoiceNo=t.third_party_id
      AND ABS(SAFE_CAST(p.ActualReceived AS NUMERIC)-t.amount_thb)<=0.01
      AND p.PaymentDate=FORMAT_DATE('%d%m%Y',t.charge_date_ict)
      AND NULLIF(TRIM(p.PaymentMethod),'') IS NOT NULL
      AND NULLIF(TRIM(p.PaymentChannel),'') IS NOT NULL
      AND p.PaymentChannel!='RCL-Credit Shell') target_rows_ok,
    COUNTIF(t.order_item IS NULL AND s.pending_docs>0
      AND LOWER(p.TransactionStatus)='paid') other_pending_to_paid,
    COUNTIF(s.paid_docs>0 AND LOWER(p.TransactionStatus)!='paid') sap_paid_not_paid,
    COUNTIF(s.paid_docs>0 AND LOWER(p.TransactionStatus)='paid') sap_paid_rows_emitted,
    MAX(IF(c.order_item IS NULL,0,1)) cancelled_gate,
    MAX(IF(e.order_item IS NULL,0,1)) earlier_pending_without_charge
  FROM (SELECT DISTINCT order_item FROM target) x
  LEFT JOIN payload p ON p.OrderItem=x.order_item
  LEFT JOIN target t ON t.order_item=x.order_item AND t.period=p.period_n
  LEFT JOIN sap s ON s.order_item=x.order_item AND s.period=p.period_n
  LEFT JOIN cancelled c ON c.order_item=x.order_item
  LEFT JOIN earlier_bad e ON e.order_item=x.order_item
  GROUP BY x.order_item
)
SELECT *,CASE
  WHEN payload_rows=0 AND cancelled_gate=1 THEN 'BLOCKED_CANCELLED_GATE'
  WHEN payload_rows=0 THEN 'BLOCKED_SPINE_GATE'
  WHEN NOT(payload_rows=total_periods AND payload_periods=total_periods
    AND min_period=1 AND max_period=total_periods) THEN 'BLOCKED_SPINE_GATE'
  WHEN target_rows!=target_rows_ok THEN 'BLOCKED_TARGET_ROW_MISMATCH'
  WHEN sap_paid_not_paid!=0 THEN 'BLOCKED_SAP_PAID_NOT_PRESERVED'
  WHEN other_pending_to_paid!=0 THEN 'EXCLUDED_OTHER_PERIOD_TO_PAID'
  WHEN earlier_pending_without_charge!=0 THEN 'EXCLUDED_EARLIER_PENDING_WITHOUT_CHARGE'
  ELSE 'INCLUDED'
END disposition
FROM item;

CREATE TABLE `pacific-plating-282708.sap_integration_v3.r2b_batch10_export`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(), INTERVAL 14 DAY)) AS
SELECT p.*
FROM `pacific-plating-282708.sap_integration_v3.r2b_batch10_payload` p
JOIN `pacific-plating-282708.sap_integration_v3.r2b_batch10_validation` v
  ON v.order_item=p.OrderItem
WHERE v.disposition='INCLUDED';

ASSERT NOT EXISTS (
  SELECT 1 FROM `pacific-plating-282708.sap_integration_v3.r2b_batch10_export`
  GROUP BY OrderItem,Period HAVING COUNT(*)!=1
) AS 'Batch 10 export must have exactly one row per item-period';

ASSERT NOT EXISTS (
  SELECT 1 FROM `pacific-plating-282708.sap_integration_v3.r2b_batch10_validation`
  WHERE disposition='INCLUDED' AND (target_rows!=target_rows_ok
    OR other_pending_to_paid!=0 OR sap_paid_not_paid!=0
    OR earlier_pending_without_charge!=0)
) AS 'Every included item must pass all Batch 10 posting checks';
