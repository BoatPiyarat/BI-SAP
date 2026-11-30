-- Read-only R2-B scope proof and uncovered classification.
-- The export build reuses this item-grain population; no adapter is synthesized here.
WITH r1 AS (
  SELECT charge_id,order_id,period,amount_thb,charge_date_ict
  FROM `pacific-plating-282708.sap_integration_v3.recovery_missing_charge_class`
  WHERE class='PERIOD_PENDING'
),
orders AS (
  SELECT o.id,o.human_id order_id,
    LOWER(TRIM(COALESCE(JSON_VALUE(o.data,'$.customer.firstName'),'')))='test'
      OR LOWER(TRIM(COALESCE(JSON_VALUE(o.data,'$.customer.lastName'),'')))='test' is_test,
    GREATEST(DATE(o.create_time,'Asia/Bangkok'),COALESCE(DATE(SAFE_CAST(oi.policy_start_date AS TIMESTAMP),'Asia/Bangkok'),DATE(o.create_time,'Asia/Bangkok'))) date_basis,
    oi.human_id order_item,oi.motor_item_type,
    oi.is_cancelled IS TRUE OR oi.cancel_time IS NOT NULL is_cancelled
  FROM `pacific-plating-282708.careos.careos_orders` o
  JOIN `pacific-plating-282708.careos.careos_order_items` oi ON oi.order_id=o.id
  WHERE o.human_id IN (SELECT order_id FROM r1)
),
sap AS (
  SELECT U_OrderItem order_item,SAFE_CAST(U_Period AS INT64) period,
    LOGICAL_OR(TransactionStatus='Paid') now_paid,
    LOGICAL_OR(TransactionStatus='Pending') still_pending
  FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL`
  WHERE U_OrderItem IN (SELECT order_item FROM orders)
  GROUP BY order_item,period
),
refunds AS (
  SELECT DISTINCT c.id charge_id
  FROM `pacific-plating-282708.careos.carepay_charges` c
  JOIN `pacific-plating-282708.careos.carepay_refunds` rf ON rf.transaction_id=c.transaction_id
  WHERE c.id IN (SELECT charge_id FROM r1)
),
population AS (
  SELECT r.charge_id,r.order_id,o.order_item,r.period,r.amount_thb,r.charge_date_ict,
    o.motor_item_type,o.is_cancelled,
    CASE
      WHEN IFNULL(s.now_paid,FALSE) THEN 'DROP_NOW_PAID'
      WHEN r.charge_id IN (SELECT charge_id FROM refunds) THEN 'DROP_REFUND_EVIDENCE'
      WHEN o.is_test THEN 'DROP_TEST_CUSTOMER'
      WHEN EXTRACT(YEAR FROM o.date_basis)<2026 THEN 'DROP_OUT_OF_YEAR_SCOPE'
      WHEN NOT IFNULL(s.still_pending,FALSE) THEN 'DROP_NOT_CURRENTLY_PENDING'
      WHEN o.is_cancelled THEN 'CANCEL_WAITING_ON_PAID'
      ELSE 'ELIGIBLE' END disposition,
    IF(o.motor_item_type IS NULL,'NONMOTOR','MOTOR') route
  FROM r1 r JOIN orders o USING(order_id)
  LEFT JOIN sap s ON s.order_item=o.order_item AND s.period=r.period
),
view_items AS (
  SELECT 'MOTOR' route,OrderItem order_item FROM `pacific-plating-282708.sap_view.RCL_Motor_process_2_newpayment`
  UNION DISTINCT
  SELECT 'NONMOTOR',OrderItem FROM `pacific-plating-282708.sap_view.RCL_NonMotor_process_2_newpayment`
),
installment_detail AS (
  SELECT p.order_item,COUNT(d.period) detail_rows
  FROM population p
  JOIN `pacific-plating-282708.careos.careos_orders` o ON o.human_id=p.order_id
  JOIN `pacific-plating-282708.careos.carepay_transactions` t
    ON o.payment=CONCAT('transactions/',t.id)
  JOIN `pacific-plating-282708.careos.carepay_transaction_snapshots` s
    ON s.transaction_id=t.id AND s.is_current IS TRUE
  LEFT JOIN `pacific-plating-282708.careos.carepay_transaction_snapshot_installment_details` d
    ON d.snapshot_id=s.id
  GROUP BY p.order_item
),
classified AS (
  SELECT p.*,v.order_item IS NOT NULL covered,
    CASE
      WHEN v.order_item IS NOT NULL THEN 'COVERED_BY_REVIEWED_VIEW'
      WHEN p.is_cancelled THEN 'CANCEL_FILTER'
      WHEN IFNULL(d.detail_rows,0)=0 THEN 'MISSING_INSTALLMENT_DETAIL'
      WHEN p.route='NONMOTOR' AND p.charge_date_ict NOT BETWEEN DATE '2025-11-01' AND DATE '2026-12-31' THEN 'NONMOTOR_CHARGE_DATE_SCOPE'
      ELSE 'STATUS_PERIOD_OR_CHANGE_CHAIN_FILTER' END cause
  FROM population p
  LEFT JOIN view_items v USING(route,order_item)
  LEFT JOIN installment_detail d USING(order_item)
  WHERE p.disposition IN ('ELIGIBLE','CANCEL_WAITING_ON_PAID')
)
SELECT CURRENT_TIMESTAMP() checked_at_utc,disposition,route,covered,cause,
  COUNT(DISTINCT order_item) items,ROUND(SUM(amount_thb),2) amount_thb,
  ARRAY_AGG(DISTINCT order_item ORDER BY order_item LIMIT 3) sample_order_items
FROM classified
GROUP BY disposition,route,covered,cause
ORDER BY disposition,route,covered DESC,cause;
