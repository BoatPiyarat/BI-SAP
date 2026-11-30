-- R2-B read-only refresh. One row per R1 PERIOD_PENDING charge, current disposition.
WITH r1 AS (
  SELECT *
  FROM `pacific-plating-282708.sap_integration_v3.recovery_missing_charge_class`
  WHERE class = 'PERIOD_PENDING'
),
current_match AS (
  SELECT charge_id, order_id, period, amount_thb, charge_date_ict, payment_option,
    match_status, sap_invoice_no, source_snapshot_ts
  FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match`
  WHERE charge_id IN (SELECT charge_id FROM r1)
),
items AS (
  SELECT o.human_id AS order_id, oi.human_id AS order_item, oi.motor_item_type,
    oi.is_cancelled IS TRUE OR oi.cancel_time IS NOT NULL AS is_cancelled,
    LOWER(TRIM(COALESCE(JSON_VALUE(o.data,'$.customer.firstName'),''))) = 'test'
      OR LOWER(TRIM(COALESCE(JSON_VALUE(o.data,'$.customer.lastName'),''))) = 'test' AS is_test,
    GREATEST(DATE(o.create_time,'Asia/Bangkok'),
      COALESCE(DATE(SAFE_CAST(oi.policy_start_date AS TIMESTAMP),'Asia/Bangkok'), DATE(o.create_time,'Asia/Bangkok'))) AS date_basis
  FROM `pacific-plating-282708.careos.careos_orders` o
  JOIN `pacific-plating-282708.careos.careos_order_items` oi ON oi.order_id=o.id
  WHERE o.human_id IN (SELECT order_id FROM r1)
),
sap AS (
  SELECT REGEXP_REPLACE(U_OrderID,r'^C#','') AS order_id, U_OrderItem AS order_item,
    SAFE_CAST(U_Period AS INT64) period, TransactionStatus status, U_InvoiceNo invoice_no, DocEntry
  FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL`
  WHERE REGEXP_REPLACE(U_OrderID,r'^C#','') IN (SELECT order_id FROM r1)
),
refunds AS (
  SELECT DISTINCT c.id AS charge_id
  FROM `pacific-plating-282708.careos.carepay_charges` c
  JOIN `pacific-plating-282708.careos.carepay_refunds` rf ON rf.transaction_id=c.transaction_id
  WHERE c.id IN (SELECT charge_id FROM r1)
),
detail AS (
  SELECT r.charge_id, r.order_id, r.period, r.amount_thb, r.charge_date_ict,
    m.payment_option, i.order_item, i.motor_item_type, i.is_cancelled, i.is_test, i.date_basis,
    ARRAY_AGG(DISTINCT s.status IGNORE NULLS ORDER BY s.status) AS current_sap_statuses,
    ARRAY_AGG(DISTINCT s.invoice_no IGNORE NULLS ORDER BY s.invoice_no) AS current_sap_invoices,
    LOGICAL_OR(s.status='Paid') AS now_paid,
    LOGICAL_OR(s.status='Pending') AS still_pending,
    r.charge_id IN (SELECT charge_id FROM refunds) AS has_refund,
    ANY_VALUE(c.sap_cancel_state) AS cancel_state,
    MAX(m.source_snapshot_ts) AS matcher_snapshot_ts
  FROM r1 r
  LEFT JOIN current_match m ON m.charge_id=r.charge_id
  LEFT JOIN items i ON i.order_id=r.order_id
  LEFT JOIN sap s ON s.order_item=i.order_item AND s.period=r.period
  LEFT JOIN `pacific-plating-282708.sap_integration_v3.recon_cancel_sap_state` c
    ON c.order_item=i.order_item
  GROUP BY r.charge_id,r.order_id,r.period,r.amount_thb,r.charge_date_ict,m.payment_option,
    i.order_item,i.motor_item_type,i.is_cancelled,i.is_test,i.date_basis,has_refund
),
classified AS (
  SELECT *, CASE
    WHEN now_paid THEN 'DROP_NOW_PAID'
    WHEN has_refund THEN 'DROP_REFUND_EVIDENCE'
    WHEN is_test THEN 'DROP_TEST_CUSTOMER'
    WHEN EXTRACT(YEAR FROM date_basis) < 2026 THEN 'DROP_OUT_OF_YEAR_SCOPE'
    WHEN NOT still_pending THEN 'DROP_NOT_CURRENTLY_PENDING'
    WHEN is_cancelled THEN 'CANCEL_WAITING_ON_PAID'
    ELSE 'ELIGIBLE'
  END disposition,
  CASE
    WHEN payment_option='RABBIT_CARE_INSTALLMENT' AND motor_item_type='MOTOR_TYPE_COMPULSORY' THEN 'RCL_CMI_MOTOR'
    WHEN payment_option='RABBIT_CARE_INSTALLMENT' AND motor_item_type IS NOT NULL THEN 'RCL_MOTOR'
    WHEN payment_option='RABBIT_CARE_INSTALLMENT' THEN 'RCL_NONMOTOR'
    WHEN motor_item_type IS NOT NULL THEN 'RCB_MOTOR'
    ELSE 'RCB_NONMOTOR'
  END route
  FROM detail
)
SELECT CURRENT_TIMESTAMP() query_ts, disposition, COUNT(*) charges, ROUND(SUM(amount_thb),2) amount_thb,
  ARRAY_AGG(order_id ORDER BY order_id LIMIT 5) sample_orders, MAX(matcher_snapshot_ts) matcher_snapshot_ts
FROM (
  SELECT charge_id, ANY_VALUE(order_id) order_id, ANY_VALUE(amount_thb) amount_thb,
    CASE
      WHEN LOGICAL_OR(disposition='DROP_NOW_PAID') THEN 'DROP_NOW_PAID'
      WHEN LOGICAL_OR(disposition='DROP_REFUND_EVIDENCE') THEN 'DROP_REFUND_EVIDENCE'
      WHEN LOGICAL_OR(disposition='DROP_TEST_CUSTOMER') THEN 'DROP_TEST_CUSTOMER'
      WHEN LOGICAL_AND(disposition='DROP_OUT_OF_YEAR_SCOPE') THEN 'DROP_OUT_OF_YEAR_SCOPE'
      WHEN LOGICAL_OR(disposition='ELIGIBLE') THEN 'ELIGIBLE'
      WHEN LOGICAL_OR(disposition='CANCEL_WAITING_ON_PAID') THEN 'CANCEL_WAITING_ON_PAID'
      ELSE 'DROP_NOT_CURRENTLY_PENDING'
    END disposition, MAX(matcher_snapshot_ts) matcher_snapshot_ts
  FROM classified GROUP BY charge_id
)
GROUP BY disposition ORDER BY disposition;
