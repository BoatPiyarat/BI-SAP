-- Batch 2 manual charge-driven immutable snapshot. Run only through scripts/bq_safe_query.sh.
DECLARE sid STRING DEFAULT 'R2B-20261130-BATCH2-V1';
DECLARE built TIMESTAMP DEFAULT CURRENT_TIMESTAMP();
DECLARE open_start DATE DEFAULT (SELECT open_period_start FROM `pacific-plating-282708.sap_integration_v3.vw_sap_period_lock_rule` WHERE is_active);
ASSERT CURRENT_TIMESTAMP()<TIMESTAMP(DATETIME(DATE '2026-12-01',TIME '14:00:00'),'Asia/Bangkok') AS 'Batch 2 November lock window expired';
ASSERT open_start=DATE '2026-11-01' AND (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.vw_sap_period_lock_rule` WHERE is_active)=1 AS 'Expected one active November 2026 SAP period';
ASSERT NOT EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot` WHERE snapshot_id=sid) AS 'Immutable snapshot exists';

CREATE TEMP TABLE _charges AS
SELECT m.charge_id,m.order_id,m.period,m.amount_thb,m.charge_date_ict,c.third_party_id,c.transaction_id
FROM `pacific-plating-282708.sap_integration_v3.recovery_missing_charge_class` x
JOIN `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match` m USING(charge_id)
JOIN `pacific-plating-282708.careos.carepay_charges` c ON c.id=m.charge_id
WHERE x.class='PERIOD_PENDING' AND m.match_status='NO_SAP_DOC';

CREATE TEMP TABLE _items AS
SELECT o.human_id order_id,i.human_id order_item,i.motor_item_type,
  i.is_cancelled IS TRUE OR i.cancel_time IS NOT NULL is_cancelled,
  LOWER(TRIM(COALESCE(JSON_VALUE(o.data,'$.customer.firstName'),'')))='test' OR LOWER(TRIM(COALESCE(JSON_VALUE(o.data,'$.customer.lastName'),'')))='test' is_test,
  GREATEST(DATE(o.create_time,'Asia/Bangkok'),COALESCE(DATE(SAFE_CAST(i.policy_start_date AS TIMESTAMP),'Asia/Bangkok'),DATE(o.create_time,'Asia/Bangkok'))) date_basis
FROM `pacific-plating-282708.careos.careos_orders` o JOIN `pacific-plating-282708.careos.careos_order_items` i ON i.order_id=o.id
WHERE o.human_id IN(SELECT order_id FROM _charges);

CREATE TEMP TABLE _target AS
SELECT c.*,i.order_item,i.motor_item_type,i.is_cancelled,i.is_test,i.date_basis,
  IF(i.is_cancelled,'CANCEL_WAITING_ON_PAID','ELIGIBLE') disposition,
  IF(i.motor_item_type IS NULL,'NONMOTOR','MOTOR') route,
  EXISTS(SELECT 1 FROM `pacific-plating-282708.careos.carepay_refunds` r WHERE r.transaction_id=c.transaction_id) refund_evidence
FROM _charges c JOIN _items i USING(order_id)
WHERE i.order_item NOT IN(SELECT OrderItem FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot` WHERE snapshot_id='R2B-20261130-PARTIAL-V3')
  AND NOT i.is_test AND EXTRACT(YEAR FROM i.date_basis)>=2026
  AND NOT EXISTS(SELECT 1 FROM `pacific-plating-282708.careos.carepay_refunds` r WHERE r.transaction_id=c.transaction_id);
ASSERT (SELECT COUNT(DISTINCT order_item) FROM _target)=89 AS 'Expected 87 uncovered plus two Motor retry items';
ASSERT (SELECT COUNT(DISTINCT order_item) FROM _target WHERE disposition='ELIGIBLE')=62 AS 'Expected 60 eligible plus two Motor retry items';
ASSERT (SELECT COUNT(DISTINCT order_item) FROM _target WHERE disposition='CANCEL_WAITING_ON_PAID')=27 AS 'Expected 27 cancel-waiting items';

CREATE TEMP TABLE _sap AS
SELECT s.*,COUNT(*) OVER(PARTITION BY U_OrderItem,U_Period) docs_per_period
FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` s
WHERE NOT STARTS_WITH(IFNULL(U_OrderID,''),'C#') AND U_OrderItem IN(SELECT order_item FROM _target);

CREATE TEMP TABLE _precedent AS
SELECT U_OrderItem AS order_item,ARRAY_AGG(STRUCT(U_PaymentStatus AS payment_status,PaymentMethod AS payment_method,PaymentChannel AS payment_channel,U_InvoiceNo AS invoice_no,SAFE.PARSE_DATE('%d%m%Y',PaymentDate) AS payment_date,DocEntry AS docentry) ORDER BY SAFE.PARSE_DATE('%d%m%Y',PaymentDate) DESC,DocEntry DESC LIMIT 1)[OFFSET(0)] p,
  COUNT(*) paid_rows,COUNTIF(STARTS_WITH(U_InvoiceNo,'2_')) prefixed_rows,COUNTIF(NOT STARTS_WITH(IFNULL(U_InvoiceNo,''),'2_')) plain_rows
FROM _sap WHERE TransactionStatus='Paid' GROUP BY U_OrderItem;

CREATE TEMP TABLE _item_stats AS
SELECT t.order_item,ANY_VALUE(t.disposition) disposition,ANY_VALUE(t.route) route,
 STRING_AGG(DISTINCT t.charge_id ORDER BY t.charge_id) charge_id,SUM(DISTINCT t.amount_thb) source_amount_thb,
 COUNT(DISTINCT t.charge_id) charge_count,COUNT(DISTINCT t.period) charge_periods,
 COUNT(DISTINCT s.U_Period) sap_periods,MAX(s.TotalPeriods) total_periods,MAX(s.docs_per_period) max_docs,
 LOGICAL_OR(t.refund_evidence) refund_evidence,LOGICAL_OR(t.is_test) is_test,LOGICAL_OR(EXTRACT(YEAR FROM t.date_basis)<2026) out_of_year,
 ANY_VALUE(p.paid_rows) paid_rows,ANY_VALUE(p.prefixed_rows) prefixed_rows,ANY_VALUE(p.plain_rows) plain_rows,
 ANY_VALUE(p.p.payment_status) precedent_payment_status,ANY_VALUE(p.p.payment_method) precedent_payment_method,ANY_VALUE(p.p.payment_channel) precedent_payment_channel,
 COUNTIF(s.TransactionStatus NOT IN('Paid','Pending') OR (s.PaymentDate!='' AND (LENGTH(s.PaymentDate)!=8 OR SAFE.PARSE_DATE('%d%m%Y',s.PaymentDate) IS NULL)) OR (s.U_PolicyNo IS NOT NULL AND LENGTH(s.U_PolicyNo)>50)) invalid_base_rows,
 COUNTIF(NULLIF(TRIM(t.third_party_id),'') IS NULL) missing_invoice_source,
 COUNTIF(s.CompanyDB IS NULL OR TRIM(s.CompanyDB)='' OR s.U_OrderID IS NULL OR TRIM(s.U_OrderID)='' OR s.U_OrderItem IS NULL OR TRIM(s.U_OrderItem)='' OR s.U_InsuredID IS NULL OR TRIM(s.U_InsuredID)='' OR s.U_FirstName IS NULL OR TRIM(s.U_FirstName)='' OR s.U_InsurerCode IS NULL OR TRIM(s.U_InsurerCode)='' OR s.U_InsuranceGroup IS NULL OR TRIM(s.U_InsuranceGroup)='' OR s.U_InsuranceProduct IS NULL OR TRIM(s.U_InsuranceProduct)='' OR s.U_ProductType IS NULL OR TRIM(s.U_ProductType)='' OR s.U_PolicyType IS NULL OR TRIM(s.U_PolicyType)='' OR s.BillingAddress IS NULL OR TRIM(s.BillingAddress)='' OR UPPER(TRIM(s.CompanyDB))='NULL' OR UPPER(TRIM(s.U_OrderID))='NULL' OR UPPER(TRIM(s.BillingAddress))='NULL') invalid_required_rows
FROM _target t LEFT JOIN _sap s ON s.U_OrderItem=t.order_item LEFT JOIN _precedent p ON p.order_item=t.order_item
GROUP BY t.order_item;

CREATE TEMP TABLE _holds AS
SELECT *,CASE
 WHEN is_test THEN 'TEST_CUSTOMER' WHEN out_of_year THEN 'OUT_OF_YEAR_SCOPE' WHEN refund_evidence THEN 'REFUND_EVIDENCE'
 WHEN max_docs>1 THEN 'MULTI_DOC_PERIOD' WHEN sap_periods!=total_periods OR sap_periods=0 THEN 'INCOMPLETE_SPINE'
 WHEN charge_count!=charge_periods THEN 'SAME_PERIOD_SECOND_CHARGE'
 WHEN NULLIF(TRIM(precedent_payment_channel),'') IS NULL OR NULLIF(TRIM(precedent_payment_method),'') IS NULL THEN 'NO_CHANNEL_PRECEDENT'
 WHEN paid_rows IS NULL OR paid_rows=0 OR (prefixed_rows>0 AND plain_rows>0) OR missing_invoice_source>0 THEN 'INVOICE_FORM_NOT_DERIVABLE'
 WHEN invalid_base_rows>0 OR invalid_required_rows>0 THEN 'PRE_EXPORT_GATE'
 END hold_code
FROM _item_stats;

CREATE TEMP TABLE _ready AS SELECT * FROM _holds WHERE hold_code IS NULL;
CREATE TEMP TABLE _payload AS
SELECT sid snapshot_id,r.disposition,r.route,r.charge_id,r.source_amount_thb,
 s.CompanyDB,s.U_OrderID OrderID,s.U_OrderItem OrderItem,
 CASE WHEN s.TransactionStatus='Paid' THEN s.U_InvoiceNo WHEN t.charge_id IS NOT NULL THEN IF(r.prefixed_rows=r.paid_rows,CONCAT('2_',t.third_party_id),t.third_party_id) ELSE s.U_InvoiceNo END InvoiceNo,
 s.OrderDate,s.U_InsuredID InsuredID,s.U_Title Title,s.U_FirstName FirstName,s.U_LastName LastName,s.U_InsurerCode InsurerCode,s.U_InsuranceGroup InsuranceGroup,s.U_InsuranceType InsuranceType,s.U_InsuranceProduct InsuranceProduct,s.U_ProductType ProductType,s.U_PolicyType PolicyType,s.U_Endorse Endorse,s.PolicyDate,s.U_PolicyNo PolicyNo,s.EndorsementNo,s.U_ChassisNo ChassisNo,s.U_LicensePlate LicensePlate,
 s.GrossPremium,s.StampDuty,s.VAT,s.TotalPremium,s.WHT,s.TotalEIR,s.TotalSBT,s.U_ProcessingFee ProcessingFee,s.U_ProcessingFeeVat ProcessingFeeVat,s.U_ShippingFee ShippingFee,s.U_ShippingFeeVat ShippingFeeVat,s.U_TotalAmount TotalAmount,s.U_Discount Discount,
 IF(s.TransactionStatus='Paid','Paid',IF(t.charge_id IS NOT NULL,'Paid',s.TransactionStatus)) TransactionStatus,s.U_SubmissionStatus SubmissionStatus,s.U_ApprovalStatus ApprovalStatus,
 IF(t.charge_id IS NOT NULL,r.precedent_payment_status,s.U_PaymentStatus) PaymentStatus,s.ExpectedReceived,
 IF(t.charge_id IS NOT NULL,CAST(t.amount_thb AS FLOAT64),s.U_ActualReceived) ActualReceived,s.U_InterestThisPeriod InterestThisPeriod,s.U_PrincipleThisPeriod PrincipleThisPeriod,s.U_InterestEIRThisPeriod InterestEIRThisPeriod,s.U_PrincipleEIRThisPeriod PrincipleEIRThisPeriod,
 CASE WHEN s.TransactionStatus='Paid' THEN s.PaymentDate WHEN t.charge_id IS NOT NULL THEN FORMAT_DATE('%d%m%Y',IF(t.charge_date_ict>=open_start AND t.charge_date_ict<DATE_ADD(open_start,INTERVAL 1 MONTH),t.charge_date_ict,open_start)) ELSE s.PaymentDate END PaymentDate,
 s.U_Period Period,s.TotalPeriods,s.PendingPayment,IF(t.charge_id IS NOT NULL,r.precedent_payment_method,s.PaymentMethod) PaymentMethod,IF(t.charge_id IS NOT NULL,r.precedent_payment_channel,s.PaymentChannel) PaymentChannel,s.ExpectedDate,s.RefOrder,s.RefundAmountBeforeFee,s.RefundAmountAfterFee,s.BillingAddress,FORMAT_DATE('%d%m%Y',DATE(built,'Asia/Bangkok')) BatchRunDate,
 IF(t.charge_id IS NOT NULL,t.charge_date_ict,NULL) real_charge_date
FROM _ready r JOIN _sap s ON s.U_OrderItem=r.order_item LEFT JOIN _target t ON t.order_item=s.U_OrderItem AND t.period=s.U_Period;

ASSERT NOT EXISTS(SELECT 1 FROM _payload GROUP BY OrderItem,Period HAVING COUNT(*)!=1) AS 'Duplicate item/period';
ASSERT NOT EXISTS(SELECT 1 FROM _payload GROUP BY OrderItem HAVING COUNT(*)!=MAX(TotalPeriods) OR COUNT(DISTINCT Period)!=MAX(TotalPeriods) OR MIN(Period)!=1 OR MAX(Period)!=MAX(TotalPeriods)) AS 'Incomplete released spine';
ASSERT NOT EXISTS(SELECT 1 FROM _payload WHERE TransactionStatus NOT IN('Paid','Pending') OR (PaymentDate!='' AND (LENGTH(PaymentDate)!=8 OR SAFE.PARSE_DATE('%d%m%Y',PaymentDate) IS NULL)) OR (TransactionStatus='Paid' AND (NULLIF(TRIM(InvoiceNo),'') IS NULL OR NULLIF(TRIM(PaymentDate),'') IS NULL)) OR (PolicyNo IS NOT NULL AND LENGTH(PolicyNo)>50)) AS 'Status/date/PolicyNo gate';
ASSERT NOT EXISTS(SELECT 1 FROM _payload p,UNNEST([p.CompanyDB,p.OrderID,p.OrderItem,p.InsuredID,p.FirstName,p.InsurerCode,p.InsuranceGroup,p.InsuranceProduct,p.ProductType,p.PolicyType,p.BillingAddress]) x WHERE x IS NULL OR UPPER(TRIM(x))='NULL' OR TRIM(x)='') AS 'Required value gate';
ASSERT NOT EXISTS(SELECT 1 FROM _payload WHERE real_charge_date IS NOT NULL AND (ActualReceived IS NULL OR PaymentStatus IS NULL OR PaymentMethod IS NULL OR PaymentChannel IS NULL)) AS 'New posting payment fields incomplete';

INSERT INTO `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot`
(snapshot_id,disposition,route,charge_id,source_amount_thb,CompanyDB,OrderID,OrderItem,InvoiceNo,OrderDate,InsuredID,Title,FirstName,LastName,InsurerCode,InsuranceGroup,InsuranceType,InsuranceProduct,ProductType,PolicyType,Endorse,PolicyDate,PolicyNo,EndorsementNo,ChassisNo,LicensePlate,GrossPremium,StampDuty,VAT,TotalPremium,WHT,TotalEIR,TotalSBT,ProcessingFee,ProcessingFeeVat,ShippingFee,ShippingFeeVat,TotalAmount,Discount,TransactionStatus,SubmissionStatus,ApprovalStatus,PaymentStatus,ExpectedReceived,ActualReceived,InterestThisPeriod,PrincipleThisPeriod,InterestEIRThisPeriod,PrincipleEIRThisPeriod,PaymentDate,Period,TotalPeriods,PendingPayment,PaymentMethod,PaymentChannel,ExpectedDate,RefOrder,RefundAmountBeforeFee,RefundAmountAfterFee,BillingAddress,BatchRunDate,payload_hash,built_at,real_charge_date)
SELECT p.* EXCEPT(real_charge_date),TO_HEX(SHA256(TO_JSON_STRING(p))) payload_hash,built,p.real_charge_date FROM _payload p;
INSERT INTO `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_hold`
SELECT sid,disposition,route,charge_id,order_item,source_amount_thb,hold_code,hold_code,built FROM _holds WHERE hold_code IS NOT NULL;
ASSERT (SELECT COUNT(*) FROM _item_stats)=(SELECT COUNT(DISTINCT OrderItem) FROM _payload)+(SELECT COUNT(*) FROM _holds WHERE hold_code IS NOT NULL) AS '89-item conservation failed';
