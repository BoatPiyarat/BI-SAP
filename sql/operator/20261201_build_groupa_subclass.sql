DECLARE sid STRING DEFAULT 'R2B-20261201-GROUPA-CLASS-V1';
DECLARE built TIMESTAMP DEFAULT CURRENT_TIMESTAMP();
ASSERT NOT EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_integration_v3.recovery_groupa_subclass` WHERE snapshot_id=sid) AS 'immutable subclass snapshot exists';
CREATE TEMP TABLE base AS
SELECT r.charge_id,r.order_id,e.order_item,r.period,r.charge_date_ict,r.amount_thb,e.third_party_id,e.transaction_id,e.payment_option,
 IF(IFNULL(s.TotalPeriods,1)>1,'RCL','RCB') flow,IF(UPPER(IFNULL(s.U_InsuranceGroup,''))='MOTOR','MOTOR','NONMOTOR') motor_group,
 IF(UPPER(IFNULL(s.PaymentChannel,'')) LIKE '%CREDIT SHELL%' OR UPPER(IFNULL(s.PaymentMethod,'')) LIKE '%CREDIT SHELL%','CREDIT_SHELL','GATEWAY') payment_route,
 c.create_time charge_ts,MAX(IFNULL(oi.adjusted_premium,oi.price)) OVER(PARTITION BY r.charge_id) current_item_amount,
 MAX(s.TotalPremium) OVER(PARTITION BY r.charge_id) sap_item_amount,COUNT(DISTINCT e.order_item) OVER(PARTITION BY r.charge_id) event_item_count
FROM `pacific-plating-282708.sap_integration_v3.recovery_missing_charge_class` r
LEFT JOIN `pacific-plating-282708.sap_integration_v3.stg_payment_events` e USING(charge_id)
LEFT JOIN `pacific-plating-282708.careos.carepay_charges` c ON c.id=r.charge_id
LEFT JOIN `pacific-plating-282708.careos.careos_order_items` oi ON oi.human_id=e.order_item
LEFT JOIN `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` s ON s.U_OrderItem=e.order_item AND SAFE_CAST(s.U_Period AS INT64)=r.period AND s.TransactionStatus='Paid' AND NOT STARTS_WITH(IFNULL(s.U_OrderID,''),'C#')
WHERE r.class='EXTRA_CHARGE_PERIOD_PAID'
QUALIFY ROW_NUMBER() OVER(PARTITION BY r.charge_id ORDER BY s.DocEntry,e.order_item)=1;
CREATE TEMP TABLE refund_tx AS SELECT DISTINCT transaction_id FROM `pacific-plating-282708.careos.carepay_refunds` WHERE UPPER(IFNULL(status,'')) NOT IN('FAILED','CANCELLED');
CREATE TEMP TABLE paid_other AS SELECT DISTINCT b.charge_id FROM base b JOIN `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` x ON NULLIF(TRIM(b.third_party_id),'') IS NOT NULL AND x.U_InvoiceNo IN(b.third_party_id,CONCAT('2_',b.third_party_id)) AND REGEXP_REPLACE(x.U_OrderID,r'^C#','')!=b.order_id AND x.TransactionStatus='Paid';
CREATE TEMP TABLE chain_order AS SELECT current_human_id order_id FROM `pacific-plating-282708.careos.cancelled_change_orders` UNION DISTINCT SELECT old_human_id FROM `pacific-plating-282708.careos.cancelled_change_orders`;
CREATE TEMP TABLE dup AS SELECT DISTINCT b.charge_id FROM base b JOIN `pacific-plating-282708.careos.carepay_charges` c2 ON c2.transaction_id=b.transaction_id AND c2.id!=b.charge_id AND c2.status='SUCCESSFUL' AND c2.amount=CAST(ROUND(b.amount_thb*100) AS INT64) AND ABS(TIMESTAMP_DIFF(c2.create_time,b.charge_ts,HOUR))<=72;
INSERT INTO `pacific-plating-282708.sap_integration_v3.recovery_groupa_subclass`
SELECT sid,b.charge_id,b.order_id,b.order_item,b.period,b.charge_date_ict,b.amount_thb,b.third_party_id,b.transaction_id,b.payment_option,b.flow,b.motor_group,b.payment_route,
 CASE WHEN rf.transaction_id IS NOT NULL THEN 'REFUNDED' WHEN po.charge_id IS NOT NULL THEN 'CHARGE_BELONGS_TO_OTHER_ORDER' WHEN co.order_id IS NOT NULL THEN 'CHANGE_ORDER_CARRYOVER' WHEN d.charge_id IS NOT NULL THEN 'CUSTOMER_DOUBLE_PAYMENT' WHEN event_item_count=1 AND current_item_amount IS NOT NULL AND sap_item_amount IS NOT NULL AND ABS((current_item_amount-sap_item_amount)-amount_thb)<=10 AND current_item_amount>sap_item_amount THEN 'ADDITIONAL_PREMIUM_OR_ENDORSEMENT' ELSE 'UNKNOWN' END,
 CASE WHEN rf.transaction_id IS NOT NULL THEN 'CAREPAY_REFUND_TRANSACTION' WHEN po.charge_id IS NOT NULL THEN 'THIRD_PARTY_ID_PAID_OTHER_ORDER' WHEN co.order_id IS NOT NULL THEN 'CHANGE_ORDER_CHAIN' WHEN d.charge_id IS NOT NULL THEN 'SAME_TRANSACTION_AMOUNT_WITHIN_72H' WHEN event_item_count=1 AND current_item_amount IS NOT NULL AND sap_item_amount IS NOT NULL AND ABS((current_item_amount-sap_item_amount)-amount_thb)<=10 AND current_item_amount>sap_item_amount THEN 'ITEM_AMOUNT_INCREASE_EQUALS_CHARGE_WITHIN_10' ELSE 'NO_DECISIVE_CAREOS_EVIDENCE' END,
 FORMAT('current_item=%.2f;sap_item=%.2f;event_items=%d',current_item_amount,sap_item_amount,event_item_count),built
FROM base b LEFT JOIN refund_tx rf USING(transaction_id) LEFT JOIN paid_other po USING(charge_id) LEFT JOIN chain_order co USING(order_id) LEFT JOIN dup d USING(charge_id);
ASSERT (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.recovery_groupa_subclass` WHERE snapshot_id=sid)=2426 AS 'Group A must conserve exactly 2,426 charges';
ASSERT NOT EXISTS(SELECT charge_id FROM `pacific-plating-282708.sap_integration_v3.recovery_groupa_subclass` WHERE snapshot_id=sid GROUP BY charge_id HAVING COUNT(*)!=1) AS 'charge grain violated';
