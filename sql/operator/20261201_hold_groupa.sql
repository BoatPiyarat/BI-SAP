DECLARE sid STRING DEFAULT 'R2B-20261201-GROUPA-HOLD-V1';
DECLARE class_sid STRING DEFAULT 'R2B-20261201-GROUPA-CLASS-V1';
ASSERT NOT EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_integration_v3.recovery_groupa_hold` WHERE snapshot_id=sid)
  AS 'immutable hold snapshot exists';
INSERT INTO `pacific-plating-282708.sap_integration_v3.recovery_groupa_hold`
SELECT sid,charge_id,order_id,order_item,amount_thb,
 CASE subclass
  WHEN 'REFUNDED' THEN 'HOLD_REFUNDED'
  WHEN 'CUSTOMER_DOUBLE_PAYMENT' THEN 'HOLD_CUSTOMER_DOUBLE_PAYMENT'
  WHEN 'CHANGE_ORDER_CARRYOVER' THEN 'HOLD_CHANGE_ORDER_CARRYOVER'
  WHEN 'CHARGE_BELONGS_TO_OTHER_ORDER' THEN 'EXCLUDE_ALREADY_PAID_OTHER_ORDER'
  WHEN 'UNKNOWN' THEN 'HOLD_UNKNOWN'
  ELSE 'HOLD_NO_PROVEN_PRECEDENT' END,
 CONCAT(subclass,': ',evidence_code),CURRENT_TIMESTAMP()
FROM `pacific-plating-282708.sap_integration_v3.recovery_groupa_subclass`
WHERE snapshot_id=class_sid;
ASSERT (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.recovery_groupa_hold` WHERE snapshot_id=sid)=2426
 AS 'all Group A charges must be held or excluded when candidate population is zero';
