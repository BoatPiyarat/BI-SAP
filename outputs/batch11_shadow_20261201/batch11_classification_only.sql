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
