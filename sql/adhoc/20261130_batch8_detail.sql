-- Batch 8 detailed non-transit and converted-lead evidence. Read-only.
WITH base_orders AS (
  SELECT DISTINCT o.human_id order_id,o.id order_pk,DATE(o.create_time,'Asia/Bangkok') created_date,
    o.lead,o.lead_id,o.qc_status,t.id transaction_id
  FROM `pacific-plating-282708.careos.careos_orders` o
  JOIN `pacific-plating-282708.careos.carepay_transactions` t ON o.payment=CONCAT('transactions/',t.id)
  JOIN `pacific-plating-282708.careos.carepay_charges` c ON c.transaction_id=t.id AND c.status='SUCCESSFUL'
    AND DATE(COALESCE(c.payment_date,c.create_time),'Asia/Bangkok') BETWEEN '2026-11-01' AND '2026-11-30'
  WHERE o.delete_time IS NULL AND DATE(o.create_time,'Asia/Bangkok') BETWEEN '2026-09-01' AND '2026-11-30'
    AND o.human_id LIKE 'L%'
    AND EXISTS (SELECT 1 FROM `pacific-plating-282708.careos.careos_order_items` i WHERE i.order_id=o.id AND i.delete_time IS NULL AND NOT(i.is_cancelled IS TRUE OR i.cancel_time IS NOT NULL))
    AND NOT EXISTS (SELECT 1 FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` s WHERE REGEXP_REPLACE(s.U_OrderID,r'^C#','')=o.human_id)
), b6 AS (
 SELECT new_order_id order_id,new_order_item,old_order_item,change_date_ict,
   old_sap_state,new_sap_state,in_transit
 FROM `pacific-plating-282708.sap_integration_v3.recon_change_order_sap_state`
 WHERE change_month='2026-11' AND old_sap_state='CANCELLED_WITH_C_ROWS' AND new_sap_state='NOT_IN_SAP' AND NOT in_transit AND new_order_item IS NOT NULL
), older AS (
 SELECT order_id FROM base_orders WHERE created_date<DATE '2026-11-29'
 UNION DISTINCT SELECT order_id FROM b6
), item_agg AS (
 SELECT co.human_id order_id,ARRAY_AGG(STRUCT(i.human_id AS item_id,i.product AS product_name,
   i.qc_status AS item_qc_status,i.policy_number AS policy_no,LENGTH(i.policy_number) AS policy_len)
   ORDER BY i.human_id) item_detail
 FROM `pacific-plating-282708.careos.careos_order_items` i
 JOIN `pacific-plating-282708.careos.careos_orders` co ON co.id=i.order_id
 JOIN older o ON o.order_id=co.human_id
 WHERE i.delete_time IS NULL GROUP BY co.human_id
), detail AS (
 SELECT o.order_id,ANY_VALUE(ia.item_detail) item_detail,
   ARRAY_AGG(DISTINCT b6.old_order_item IGNORE NULLS ORDER BY b6.old_order_item) old_items,
   ARRAY_AGG(DISTINCT b6.new_order_item IGNORE NULLS ORDER BY b6.new_order_item) new_items,
   EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_data_engineer.sap_dashboard_carepay_fully_paid` v WHERE v.OrderID=o.order_id) upstream_rcb_motor,
   EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_data_engineer.sap_dashboard_carepay_installment` v WHERE v.OrderID=o.order_id) upstream_rcl_motor,
   EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_data_engineer.RCB_HEALTH` v WHERE v.OrderID=o.order_id) upstream_rcb_health,
   EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_data_engineer.RCB_TRAVEL` v WHERE v.OrderID=o.order_id) upstream_rcb_travel,
   EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_data_engineer.RCL_HEALTH` v WHERE v.OrderID=o.order_id) upstream_rcl_health,
   EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_view.RCB_Motor_process_create` v WHERE v.OrderID=o.order_id) live_rcb_motor,
   EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_view.RCL_Motor_process_1_create` v WHERE v.OrderID=o.order_id) live_rcl_motor,
   EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_view.RCB_NonMotor_process_1_create` v WHERE v.OrderID=o.order_id) live_rcb_nonmotor,
   EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_view.RCL_NonMotor_process_1_create` v WHERE v.OrderID=o.order_id) live_rcl_nonmotor
 FROM older o LEFT JOIN b6 USING(order_id) LEFT JOIN item_agg ia USING(order_id)
 GROUP BY o.order_id
)
SELECT 'DETAIL' result_type,TO_JSON_STRING(d) result FROM detail d
UNION ALL
SELECT 'METRIC',TO_JSON_STRING(STRUCT(
 (SELECT COUNT(*) FROM base_orders) AS base_orders,
 (SELECT COUNT(*) FROM base_orders WHERE created_date>=DATE '2026-11-29') AS in_transit_orders,
 (SELECT COUNT(*) FROM base_orders WHERE created_date>=DATE '2026-11-29' AND (lead IS NOT NULL OR lead_id IS NOT NULL)) AS converted_lead_orders,
 (SELECT COUNT(*) FROM b6) AS batch6_chains,
 (SELECT COUNT(DISTINCT order_id) FROM b6) AS batch6_orders));
