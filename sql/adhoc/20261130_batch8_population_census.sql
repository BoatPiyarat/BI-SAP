-- Batch 8 population and producer-membership census. Read-only.
WITH base_orders AS (
  SELECT o.human_id order_id, o.id order_pk, DATE(o.create_time,'Asia/Bangkok') created_date,
    t.id transaction_id,
    COUNT(DISTINCT c.id) successful_november_charges,
    SUM(IF(c.status='SUCCESSFUL' AND DATE(COALESCE(c.payment_date,c.create_time),'Asia/Bangkok') BETWEEN '2026-11-01' AND '2026-11-30',c.amount,0))/100 amount_thb
  FROM `pacific-plating-282708.careos.careos_orders` o
  JOIN `pacific-plating-282708.careos.carepay_transactions` t ON o.payment=CONCAT('transactions/',t.id)
  JOIN `pacific-plating-282708.careos.carepay_charges` c ON c.transaction_id=t.id
    AND c.status='SUCCESSFUL'
    AND DATE(COALESCE(c.payment_date,c.create_time),'Asia/Bangkok') BETWEEN '2026-11-01' AND '2026-11-30'
  WHERE o.delete_time IS NULL AND DATE(o.create_time,'Asia/Bangkok') BETWEEN '2026-09-01' AND '2026-11-30'
    AND o.human_id LIKE 'L%'
    AND EXISTS (SELECT 1 FROM `pacific-plating-282708.careos.careos_order_items` i
      WHERE i.order_id=o.id AND i.delete_time IS NULL
        AND NOT (i.is_cancelled IS TRUE OR i.cancel_time IS NOT NULL))
    AND NOT EXISTS (SELECT 1 FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` s
      WHERE REGEXP_REPLACE(s.U_OrderID,r'^C#','')=o.human_id)
  GROUP BY 1,2,3,4
),
batch6 AS (
  SELECT DISTINCT new_order_id order_id, CAST(NULL AS STRING) order_pk,
    change_date_ict created_date, CAST(NULL AS STRING) transaction_id,
    0 successful_november_charges, CAST(0 AS FLOAT64) amount_thb
  FROM `pacific-plating-282708.sap_integration_v3.recon_change_order_sap_state`
  WHERE change_month='2026-11' AND old_sap_state='CANCELLED_WITH_C_ROWS' AND new_sap_state='NOT_IN_SAP' AND NOT in_transit AND new_order_item IS NOT NULL
),
pop AS (
  SELECT * FROM base_orders
  UNION DISTINCT SELECT * FROM batch6 WHERE order_id NOT IN (SELECT order_id FROM base_orders)
),
item_flags AS (
  SELECT p.*, COUNT(DISTINCT i.human_id) active_items,
    COUNTIF(i.product='products/car-insurance') motor_items,
    COUNTIF(i.product!='products/car-insurance') nonmotor_items,
    MAX(LENGTH(i.policy_number)) max_policy_len,
    COUNTIF(i.policy_number IS NULL OR TRIM(i.policy_number)='') missing_policy_items,
    COUNTIF(i.qc_status IS NULL OR UPPER(i.qc_status) NOT IN ('PASSED','PASS','APPROVED','COMPLETED')) qc_not_pass_items
  FROM pop p LEFT JOIN `pacific-plating-282708.careos.careos_order_items` i
    ON i.order_id=p.order_pk AND i.delete_time IS NULL
    AND NOT (i.is_cancelled IS TRUE OR i.cancel_time IS NOT NULL)
  GROUP BY ALL
),
membership AS (
 SELECT f.*,
  EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_view.RCB_Motor_process_create` v WHERE v.OrderID=f.order_id) live_rcb_motor,
  EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_view.RCL_Motor_process_1_create` v WHERE v.OrderID=f.order_id) live_rcl_motor,
  EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_view.RCB_NonMotor_process_1_create` v WHERE v.OrderID=f.order_id) live_rcb_nonmotor,
  EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_view.RCL_NonMotor_process_1_create` v WHERE v.OrderID=f.order_id) live_rcl_nonmotor,
  EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_data_engineer.RCB_MOTOR` v WHERE v.OrderID=f.order_id) upstream_rcb_motor,
  EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_data_engineer.sap_dashboard_carepay_installment` v WHERE v.OrderID=f.order_id) upstream_rcl_motor,
  EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_data_engineer.RCB_HEALTH` v WHERE v.OrderID=f.order_id) upstream_rcb_health,
  EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_data_engineer.RCB_TRAVEL` v WHERE v.OrderID=f.order_id) upstream_rcb_travel,
  EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_data_engineer.RCL_HEALTH` v WHERE v.OrderID=f.order_id) upstream_rcl_health
 FROM item_flags f
), classified AS (
 SELECT *, CASE
   WHEN created_date>=DATE '2026-11-29' THEN 'IN_TRANSIT'
   WHEN live_rcb_motor THEN 'LIVE_RCB_MOTOR_CREATE'
   WHEN live_rcl_motor THEN 'LIVE_RCL_MOTOR_CREATE'
   WHEN live_rcb_nonmotor THEN 'LIVE_RCB_NONMOTOR_CREATE'
   WHEN live_rcl_nonmotor THEN 'LIVE_RCL_NONMOTOR_CREATE'
   WHEN upstream_rcb_motor THEN 'BLOCKED_BETWEEN_RCB_MOTOR_UPSTREAM_AND_LIVE'
   WHEN upstream_rcl_motor THEN 'BLOCKED_BETWEEN_RCL_MOTOR_UPSTREAM_AND_LIVE'
   WHEN upstream_rcb_health THEN 'BLOCKED_BETWEEN_RCB_HEALTH_UPSTREAM_AND_LIVE'
   WHEN upstream_rcb_travel THEN 'BLOCKED_BETWEEN_RCB_TRAVEL_UPSTREAM_AND_LIVE'
   WHEN upstream_rcl_health THEN 'BLOCKED_BETWEEN_RCL_HEALTH_UPSTREAM_AND_LIVE'
   WHEN max_policy_len>50 THEN 'POLICYNO_TOO_LONG'
   WHEN missing_policy_items>0 THEN 'MISSING_POLICY'
   WHEN qc_not_pass_items>0 THEN 'POLICY_OR_QC_STATUS'
   WHEN order_pk IS NULL THEN 'BATCH6_REPLACEMENT_NOT_JOINED_TO_ORDER'
   ELSE 'NO_UPSTREAM_CREATE_ROW' END cause
 FROM membership
)
SELECT cause,COUNT(*) orders,ROUND(SUM(amount_thb),2) amount_thb,
  ARRAY_AGG(order_id ORDER BY order_id LIMIT 3) samples,
  COUNTIF(successful_november_charges=0) batch6_only_orders
FROM classified GROUP BY cause ORDER BY orders DESC,cause;
