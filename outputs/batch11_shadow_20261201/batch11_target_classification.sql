
CREATE TABLE `pacific-plating-282708.sap_integration_v3.r2b_batch11_target`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
WITH base AS (
 SELECT m.charge_id,m.order_id,i.human_id order_item,m.period,m.amount_thb,m.charge_date_ict,
   IF(i.motor_item_type IS NULL,'NONMOTOR','MOTOR') route
 FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match_v2` m
 JOIN `pacific-plating-282708.careos.careos_orders` o ON o.human_id=m.order_id
 JOIN `pacific-plating-282708.careos.careos_order_items` i ON i.order_id=o.id
 WHERE m.match_status='NO_SAP_DOC' AND m.payment_option='RABBIT_CARE_INSTALLMENT'
 AND m.charge_date_ict BETWEEN DATE '2026-01-01' AND DATE '2026-10-31'
 AND EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` s
   WHERE s.U_OrderItem=i.human_id AND s.U_Period=m.period AND LOWER(s.TransactionStatus)='pending'
   AND NOT STARTS_WITH(IFNULL(s.U_OrderID,''),'C#'))
 AND NOT EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` s
   WHERE s.U_OrderItem=i.human_id AND s.U_Period=m.period AND LOWER(s.TransactionStatus)='paid'
   AND NOT STARTS_WITH(IFNULL(s.U_OrderID,''),'C#'))
)
SELECT b.*,
 EXISTS(SELECT 1 FROM `pacific-plating-282708.careos.cancelled_change_orders` c WHERE c.current_human_id=b.order_id) cancelled_change,
 EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` s
   WHERE s.U_OrderItem=b.order_item AND s.U_Period>b.period AND LOWER(s.TransactionStatus)='paid'
   AND NOT STARTS_WITH(IFNULL(s.U_OrderID,''),'C#')) skipped_period
FROM base b;

CREATE TABLE `pacific-plating-282708.sap_integration_v3.r2b_batch11_classification`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
SELECT t.*,
 CASE WHEN skipped_period THEN 'D_SKIPPED_PERIOD'
      WHEN cancelled_change AND route='NONMOTOR' THEN 'A_CANCELLED_CHANGE_NONMOTOR'
      WHEN cancelled_change AND route='MOTOR' THEN 'A_CANCELLED_CHANGE_MOTOR'
      WHEN route='MOTOR' THEN 'B_MOTOR_ROUTE'
      WHEN EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_view.RCL_NonMotor_process_2_newpayment` v WHERE v.OrderItem=t.order_item) THEN 'E_OTHER'
      ELSE 'C_OTHER_LIVE_GATE' END root_class
FROM `pacific-plating-282708.sap_integration_v3.r2b_batch11_target` t;
