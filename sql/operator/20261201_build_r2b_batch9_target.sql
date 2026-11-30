CREATE TABLE `pacific-plating-282708.sap_integration_v3.r2b_batch9_target_20261201`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
SELECT m.charge_id,m.order_id,i.human_id order_item,m.period,m.amount_thb,
  m.charge_date_ict,IF(i.motor_item_type IS NULL,'NONMOTOR','MOTOR') route
FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match_v2` m
JOIN `pacific-plating-282708.careos.careos_orders` o ON o.human_id=m.order_id
JOIN `pacific-plating-282708.careos.careos_order_items` i ON i.order_id=o.id
WHERE m.match_status='NO_SAP_DOC'
  AND m.charge_date_ict BETWEEN DATE '2026-11-01' AND DATE '2026-11-30'
  AND EXISTS(SELECT 1
    FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` s
    WHERE s.U_OrderItem=i.human_id AND s.U_Period=m.period
      AND s.TransactionStatus='Pending'
      AND NOT STARTS_WITH(IFNULL(s.U_OrderID,''),'C#'));

ASSERT (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.r2b_batch9_target_20261201`)=69
  AS 'Expected 69 pending-period charges';
