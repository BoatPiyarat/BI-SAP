-- Read-only Batch 2 profile. Run only through scripts/bq_safe_query.sh.
WITH r AS (
  SELECT m.charge_id,m.order_id,m.period,m.amount_thb,m.charge_date_ict,c.third_party_id
  FROM `pacific-plating-282708.sap_integration_v3.recovery_missing_charge_class` x
  JOIN `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match` m USING(charge_id)
  JOIN `pacific-plating-282708.careos.carepay_charges` c ON c.id=m.charge_id
  WHERE x.class='PERIOD_PENDING' AND m.match_status='NO_SAP_DOC'
), oi AS (
  SELECT o.human_id order_id,i.human_id order_item,i.motor_item_type,
    i.is_cancelled IS TRUE OR i.cancel_time IS NOT NULL is_cancelled,
    LOWER(TRIM(COALESCE(JSON_VALUE(o.data,'$.customer.firstName'),'')))='test'
      OR LOWER(TRIM(COALESCE(JSON_VALUE(o.data,'$.customer.lastName'),'')))='test' is_test,
    GREATEST(DATE(o.create_time,'Asia/Bangkok'),COALESCE(DATE(SAFE_CAST(i.policy_start_date AS TIMESTAMP),'Asia/Bangkok'),DATE(o.create_time,'Asia/Bangkok'))) date_basis
  FROM `pacific-plating-282708.careos.careos_orders` o
  JOIN `pacific-plating-282708.careos.careos_order_items` i ON i.order_id=o.id
  WHERE o.human_id IN(SELECT order_id FROM r)
), target AS (
  SELECT r.*,oi.* EXCEPT(order_id),IF(oi.motor_item_type IS NULL,'NONMOTOR','MOTOR') route,
    IF(oi.is_cancelled,'CANCEL_WAITING_ON_PAID','ELIGIBLE') disposition
  FROM r JOIN oi USING(order_id)
  WHERE oi.order_item NOT IN (
    SELECT OrderItem FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot`
    WHERE snapshot_id='R2B-20261130-PARTIAL-V3'
  )
), sap AS (
  SELECT s.*,COUNT(*) OVER(PARTITION BY U_OrderItem,U_Period) docs_per_period
  FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` s
  WHERE NOT STARTS_WITH(IFNULL(U_OrderID,''),'C#') AND U_OrderItem IN(SELECT order_item FROM target)
), item AS (
  SELECT t.order_item,ANY_VALUE(t.route) route,ANY_VALUE(t.disposition) disposition,
    COUNT(DISTINCT t.charge_id) charges,COUNT(DISTINCT t.period) charge_periods,
    COUNT(DISTINCT s.U_Period) sap_periods,MAX(s.TotalPeriods) total_periods,
    MAX(s.docs_per_period) max_docs_per_period,
    COUNTIF(s.TransactionStatus='Paid') paid_rows,
    COUNTIF(s.TransactionStatus='Paid' AND STARTS_WITH(s.U_InvoiceNo,'2_')) paid_2_prefix,
    COUNTIF(s.TransactionStatus='Paid' AND NOT STARTS_WITH(IFNULL(s.U_InvoiceNo,''),'2_')) paid_plain,
    COUNTIF(s.TransactionStatus='Paid' AND NULLIF(TRIM(s.PaymentChannel),'') IS NOT NULL) channel_precedent,
    COUNTIF(t.is_test) test_flags,COUNTIF(EXTRACT(YEAR FROM t.date_basis)<2026) old_year_flags
  FROM target t LEFT JOIN sap s ON s.U_OrderItem=t.order_item
  GROUP BY t.order_item
)
SELECT route,disposition,
  CASE
    WHEN test_flags>0 THEN 'TEST_CUSTOMER'
    WHEN old_year_flags>0 THEN 'OUT_OF_YEAR_SCOPE'
    WHEN max_docs_per_period>1 THEN 'MULTI_DOC_PERIOD'
    WHEN sap_periods!=total_periods THEN 'INCOMPLETE_SPINE'
    WHEN charges!=charge_periods THEN 'SAME_PERIOD_SECOND_CHARGE'
    WHEN channel_precedent=0 THEN 'NO_CHANNEL_PRECEDENT'
    WHEN paid_rows=0 OR (paid_2_prefix>0 AND paid_plain>0) THEN 'INVOICE_FORM_NOT_DERIVABLE'
    ELSE CONCAT('READY:',IF(paid_2_prefix=paid_rows,'PREFIX_2','PLAIN'))
  END result,COUNT(*) items,ARRAY_AGG(order_item ORDER BY order_item LIMIT 3) samples
FROM item GROUP BY route,disposition,result ORDER BY route,disposition,result;
