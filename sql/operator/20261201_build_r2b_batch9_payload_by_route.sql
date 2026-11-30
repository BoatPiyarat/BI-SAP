CREATE TABLE `pacific-plating-282708.sap_integration_v3.r2b_batch9_motor_20261201`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
SELECT v.* REPLACE(
    COALESCE(FORMAT_DATE('%d%m%Y',t.charge_date_ict),v.PaymentDate) AS PaymentDate,
    '01122026' AS BatchRunDate,
    REGEXP_REPLACE(v.OrderID,r'^C#','') AS OrderID),
  t.charge_id,t.amount_thb source_amount_thb,t.charge_date_ict real_charge_date,
  IF(t.charge_id IS NULL,'MIRRORED_CONTEXT','NEW_POSTING') row_role
FROM `pacific-plating-282708.sap_view.RCL_Motor_process_2_newpayment` v
LEFT JOIN `pacific-plating-282708.sap_integration_v3.r2b_batch9_target_20261201` t
  ON t.route='MOTOR' AND t.order_item=v.OrderItem AND t.period=v.Period
WHERE v.OrderItem IN (SELECT order_item
  FROM `pacific-plating-282708.sap_integration_v3.r2b_batch9_target_20261201`
  WHERE route='MOTOR');

CREATE TABLE `pacific-plating-282708.sap_integration_v3.r2b_batch9_nonmotor_20261201`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
SELECT v.* REPLACE(
    COALESCE(FORMAT_DATE('%d%m%Y',t.charge_date_ict),v.PaymentDate) AS PaymentDate,
    '01122026' AS BatchRunDate,
    REGEXP_REPLACE(v.OrderID,r'^C#','') AS OrderID),
  t.charge_id,t.amount_thb source_amount_thb,t.charge_date_ict real_charge_date,
  IF(t.charge_id IS NULL,'MIRRORED_CONTEXT','NEW_POSTING') row_role
FROM `pacific-plating-282708.sap_view.RCL_NonMotor_process_2_newpayment` v
LEFT JOIN `pacific-plating-282708.sap_integration_v3.r2b_batch9_target_20261201` t
  ON t.route='NONMOTOR' AND t.order_item=v.OrderItem AND t.period=v.Period
WHERE v.OrderItem IN (SELECT order_item
  FROM `pacific-plating-282708.sap_integration_v3.r2b_batch9_target_20261201`
  WHERE route='NONMOTOR');

ASSERT (SELECT COUNTIF(row_role='NEW_POSTING')
  FROM `pacific-plating-282708.sap_integration_v3.r2b_batch9_motor_20261201`)+
 (SELECT COUNTIF(row_role='NEW_POSTING')
  FROM `pacific-plating-282708.sap_integration_v3.r2b_batch9_nonmotor_20261201`)=2
 AS 'Only two Motor targets are represented directly; NonMotor wrapper excludes all 67';
