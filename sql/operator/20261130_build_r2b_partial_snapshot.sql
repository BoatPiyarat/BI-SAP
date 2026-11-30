DECLARE v_snapshot_id STRING DEFAULT 'R2B-20261130-PARTIAL-V2';
DECLARE v_now TIMESTAMP DEFAULT CURRENT_TIMESTAMP();
ASSERT CURRENT_TIMESTAMP()<TIMESTAMP(DATETIME(DATE '2026-12-01',TIME '14:00:00'),'Asia/Bangkok')
  AS 'This reviewed build assigns raw charge PaymentDate only before 2026-12-01 14:00 ICT';
ASSERT NOT EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot` WHERE snapshot_id=v_snapshot_id)
  AS 'Immutable snapshot id already exists';

CREATE TEMP TABLE _target AS
WITH r1 AS (SELECT charge_id,order_id,period,amount_thb,charge_date_ict FROM `pacific-plating-282708.sap_integration_v3.recovery_missing_charge_class` WHERE class='PERIOD_PENDING'),
o AS (SELECT x.human_id order_id,i.human_id order_item,i.motor_item_type,
 i.is_cancelled IS TRUE OR i.cancel_time IS NOT NULL is_cancelled,
 LOWER(TRIM(COALESCE(JSON_VALUE(x.data,'$.customer.firstName'),'')))='test' OR LOWER(TRIM(COALESCE(JSON_VALUE(x.data,'$.customer.lastName'),'')))='test' is_test,
 GREATEST(DATE(x.create_time,'Asia/Bangkok'),COALESCE(DATE(SAFE_CAST(i.policy_start_date AS TIMESTAMP),'Asia/Bangkok'),DATE(x.create_time,'Asia/Bangkok'))) date_basis
 FROM `pacific-plating-282708.careos.careos_orders` x JOIN `pacific-plating-282708.careos.careos_order_items` i ON i.order_id=x.id WHERE x.human_id IN(SELECT order_id FROM r1)),
s AS (SELECT U_OrderItem order_item,SAFE_CAST(U_Period AS INT64) period,LOGICAL_OR(TransactionStatus='Paid') now_paid,LOGICAL_OR(TransactionStatus='Pending') still_pending FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` WHERE U_OrderItem IN(SELECT order_item FROM o) GROUP BY 1,2),
rf AS (SELECT DISTINCT c.id charge_id FROM `pacific-plating-282708.careos.carepay_charges` c JOIN `pacific-plating-282708.careos.carepay_refunds` r ON r.transaction_id=c.transaction_id WHERE c.id IN(SELECT charge_id FROM r1)),
p AS (SELECT r.*,o.order_item,o.motor_item_type,CASE WHEN o.is_cancelled THEN 'CANCEL_WAITING_ON_PAID' ELSE 'ELIGIBLE' END disposition,IF(o.motor_item_type IS NULL,'NONMOTOR','MOTOR') route
 FROM r1 r JOIN o USING(order_id) LEFT JOIN s ON s.order_item=o.order_item AND s.period=r.period
 WHERE NOT IFNULL(s.now_paid,FALSE) AND IFNULL(s.still_pending,FALSE) AND r.charge_id NOT IN(SELECT charge_id FROM rf) AND NOT o.is_test AND EXTRACT(YEAR FROM o.date_basis)>=2026),
v AS (SELECT 'MOTOR' route,OrderItem order_item FROM `pacific-plating-282708.sap_view.RCL_Motor_process_2_newpayment` UNION DISTINCT SELECT 'NONMOTOR',OrderItem FROM `pacific-plating-282708.sap_view.RCL_NonMotor_process_2_newpayment`)
SELECT STRING_AGG(DISTINCT p.charge_id ORDER BY p.charge_id) charge_id,
  ANY_VALUE(p.order_id) order_id,ANY_VALUE(p.period) period,SUM(p.amount_thb) amount_thb,
  MIN(p.charge_date_ict) charge_date_ict,p.order_item,ANY_VALUE(p.motor_item_type) motor_item_type,
  p.disposition,p.route
FROM p JOIN v USING(route,order_item)
GROUP BY p.order_item,p.disposition,p.route;
ASSERT (SELECT COUNT(DISTINCT order_item) FROM _target WHERE disposition='ELIGIBLE')=92 AS 'Expected 92 covered eligible items';
ASSERT (SELECT COUNT(DISTINCT order_item) FROM _target WHERE disposition='CANCEL_WAITING_ON_PAID')=5 AS 'Expected 5 covered cancel-waiting items';

CREATE TEMP TABLE _payload AS
SELECT v_snapshot_id snapshot_id,t.disposition,t.route,t.charge_id,t.amount_thb source_amount_thb,
 v.CompanyDB,v.OrderID,v.OrderItem,v.InvoiceNo,v.OrderDate,v.InsuredID,v.Title,v.FirstName,v.LastName,v.InsurerCode,v.InsuranceGroup,v.InsuranceType,v.InsuranceProduct,v.ProductType,v.PolicyType,v.Endorse,v.PolicyDate,v.PolicyNo,v.EndorsementNo,v.ChassisNo,v.LicensePlate,
 CAST(v.GrossPremium AS FLOAT64) GrossPremium,CAST(v.StampDuty AS FLOAT64) StampDuty,CAST(v.VAT AS FLOAT64) VAT,CAST(v.TotalPremium AS FLOAT64) TotalPremium,CAST(v.WHT AS FLOAT64) WHT,CAST(v.TotalEIR AS FLOAT64) TotalEIR,CAST(v.TotalSBT AS FLOAT64) TotalSBT,CAST(v.ProcessingFee AS FLOAT64) ProcessingFee,CAST(v.ProcessingFeeVat AS FLOAT64) ProcessingFeeVat,CAST(v.ShippingFee AS FLOAT64) ShippingFee,CAST(v.ShippingFeeVat AS FLOAT64) ShippingFeeVat,CAST(v.TotalAmount AS FLOAT64) TotalAmount,CAST(v.Discount AS FLOAT64) Discount,
 CASE LOWER(v.TransactionStatus) WHEN 'paid' THEN 'Paid' WHEN 'pending' THEN 'Pending' ELSE v.TransactionStatus END TransactionStatus,v.SubmissionStatus,v.ApprovalStatus,v.PaymentStatus,CAST(v.ExpectedReceived AS FLOAT64) ExpectedReceived,CAST(v.ActualReceived AS FLOAT64) ActualReceived,CAST(v.InterestThisPeriod AS FLOAT64) InterestThisPeriod,CAST(v.PrincipleThisPeriod AS FLOAT64) PrincipleThisPeriod,CAST(v.InterestEIRThisPeriod AS FLOAT64) InterestEIRThisPeriod,CAST(v.PrincipleEIRThisPeriod AS FLOAT64) PrincipleEIRThisPeriod,
 CASE WHEN v.Period=t.period THEN FORMAT_DATE('%d%m%Y',t.charge_date_ict) ELSE v.PaymentDate END PaymentDate,CAST(v.Period AS INT64) Period,CAST(v.TotalPeriods AS INT64) TotalPeriods,CAST(v.PendingPayment AS FLOAT64) PendingPayment,v.PaymentMethod,v.PaymentChannel,v.ExpectedDate,v.RefOrder,SAFE_CAST(v.RefundAmountBeforeFee AS FLOAT64) RefundAmountBeforeFee,SAFE_CAST(v.RefundAmountAfterFee AS FLOAT64) RefundAmountAfterFee,v.BillingAddress,FORMAT_DATE('%d%m%Y',DATE(v_now,'Asia/Bangkok')) BatchRunDate
FROM _target t JOIN (
 SELECT * FROM `pacific-plating-282708.sap_view.RCL_Motor_process_2_newpayment`
 UNION ALL SELECT CompanyDB,OrderID,OrderItem,InvoiceNo,OrderDate,InsuredID,Title,FirstName,LastName,InsurerCode,InsuranceGroup,InsuranceType,InsuranceProduct,ProductType,PolicyType,Endorse,PolicyDate,PolicyNo,EndorsementNo,ChassisNo,LicensePlate,GrossPremium,StampDuty,VAT,TotalPremium,WHT,TotalEIR,TotalSBT,ProcessingFee,ProcessingFeeVat,ShippingFee,ShippingFeeVat,TotalAmount,Discount,TransactionStatus,SubmissionStatus,ApprovalStatus,PaymentStatus,ExpectedReceived,ActualReceived,InterestThisPeriod,PrincipleThisPeriod,InterestEIRThisPeriod,PrincipleEIRThisPeriod,PaymentDate,Period,TotalPeriods,PendingPayment,PaymentMethod,PaymentChannel,ExpectedDate,RefOrder,SAFE_CAST(RefundAmountBeforeFee AS FLOAT64),SAFE_CAST(RefundAmountAfterFee AS FLOAT64),BillingAddress,BatchRunDate FROM `pacific-plating-282708.sap_view.RCL_NonMotor_process_2_newpayment`
) v ON v.OrderItem=t.order_item;

CREATE TEMP TABLE _bad_item AS SELECT OrderItem,
 STRING_AGG(DISTINCT reason,';' ORDER BY reason) reasons FROM (
 SELECT p.OrderItem,CASE
  WHEN p.Period IS NULL OR p.TotalPeriods IS NULL OR p.Period<1 OR p.Period>p.TotalPeriods THEN 'INVALID_PERIOD'
  WHEN p.TransactionStatus NOT IN('Paid','Pending') THEN 'INVALID_STATUS'
  WHEN p.PolicyNo IS NOT NULL AND LENGTH(p.PolicyNo)>50 THEN 'POLICYNO_TOO_LONG'
  WHEN p.PaymentDate!='' AND (LENGTH(p.PaymentDate)!=8 OR SAFE.PARSE_DATE('%d%m%Y',p.PaymentDate) IS NULL) THEN 'INVALID_PAYMENT_DATE'
  WHEN p.TransactionStatus='Paid' AND (NULLIF(TRIM(p.InvoiceNo),'') IS NULL OR NULLIF(TRIM(p.PaymentDate),'') IS NULL) THEN 'PAID_REQUIRED_BLANK'
  WHEN EXISTS(SELECT 1 FROM UNNEST([p.CompanyDB,p.OrderID,p.OrderItem,p.InsuredID,p.FirstName,p.InsurerCode,p.InsuranceGroup,p.InsuranceProduct,p.ProductType,p.PolicyType,p.BillingAddress]) x WHERE x IS NULL OR UPPER(TRIM(x))='NULL' OR TRIM(x)='') THEN 'NULL_REQUIRED_VALUE'
 END reason FROM _payload p) WHERE reason IS NOT NULL GROUP BY OrderItem;
CREATE TEMP TABLE _spine_bad AS SELECT OrderItem,'INCOMPLETE_SPINE' reason FROM _payload GROUP BY OrderItem HAVING COUNT(*)!=MAX(TotalPeriods) OR COUNT(DISTINCT Period)!=MAX(TotalPeriods) OR MIN(Period)!=1 OR MAX(Period)!=MAX(TotalPeriods);
CREATE TEMP TABLE _duplicate_bad AS SELECT DISTINCT OrderItem,'DUPLICATE_ITEM_PERIOD' reason FROM _payload GROUP BY OrderItem,Period HAVING COUNT(*)!=1;
INSERT INTO _bad_item SELECT OrderItem,reason FROM _spine_bad WHERE OrderItem NOT IN(SELECT OrderItem FROM _bad_item);
INSERT INTO _bad_item SELECT OrderItem,reason FROM _duplicate_bad WHERE OrderItem NOT IN(SELECT OrderItem FROM _bad_item);
ASSERT NOT EXISTS(SELECT OrderItem FROM _payload GROUP BY OrderItem HAVING COUNT(DISTINCT route)!=1) AS 'RCL/route mixing blocks item';

INSERT INTO `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot`
SELECT p.*,TO_HEX(SHA256(TO_JSON_STRING(p))) payload_hash,v_now built_at FROM _payload p WHERE OrderItem NOT IN(SELECT OrderItem FROM _bad_item);
INSERT INTO `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_hold`
SELECT DISTINCT v_snapshot_id,p.disposition,p.route,p.charge_id,p.OrderItem,p.source_amount_thb,'PRE_EXPORT_GATE',b.reasons,v_now FROM _payload p JOIN _bad_item b USING(OrderItem);
ASSERT (SELECT COUNT(DISTINCT OrderItem) FROM _payload)=(SELECT COUNT(DISTINCT OrderItem) FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot` WHERE snapshot_id=v_snapshot_id)+(SELECT COUNT(DISTINCT order_item) FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_hold` WHERE snapshot_id=v_snapshot_id) AS 'Item conservation failed';
