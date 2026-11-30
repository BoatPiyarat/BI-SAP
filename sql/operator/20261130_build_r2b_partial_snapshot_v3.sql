DECLARE sid STRING DEFAULT 'R2B-20261130-PARTIAL-V3';
DECLARE source_sid STRING DEFAULT 'R2B-20261130-PARTIAL-V2';
DECLARE built TIMESTAMP DEFAULT CURRENT_TIMESTAMP();
DECLARE open_start DATE DEFAULT (SELECT open_period_start FROM `pacific-plating-282708.sap_integration_v3.vw_sap_period_lock_rule` WHERE is_active);
ASSERT open_start IS NOT NULL AND (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.vw_sap_period_lock_rule` WHERE is_active)=1 AS 'Open SAP period missing or non-unique';
ASSERT NOT EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot` WHERE snapshot_id=sid) AS 'Snapshot exists';

CREATE TEMP TABLE corrected AS
SELECT sid snapshot_id,p.disposition,p.route,p.charge_id,p.source_amount_thb,p.CompanyDB,p.OrderID,p.OrderItem,
 IF(m.TransactionStatus='Paid',m.U_InvoiceNo,p.InvoiceNo) InvoiceNo,p.OrderDate,p.InsuredID,p.Title,p.FirstName,p.LastName,p.InsurerCode,p.InsuranceGroup,p.InsuranceType,p.InsuranceProduct,p.ProductType,p.PolicyType,p.Endorse,p.PolicyDate,p.PolicyNo,p.EndorsementNo,p.ChassisNo,p.LicensePlate,p.GrossPremium,p.StampDuty,p.VAT,p.TotalPremium,p.WHT,p.TotalEIR,p.TotalSBT,p.ProcessingFee,p.ProcessingFeeVat,p.ShippingFee,p.ShippingFeeVat,p.TotalAmount,p.Discount,p.TransactionStatus,p.SubmissionStatus,p.ApprovalStatus,p.PaymentStatus,p.ExpectedReceived,
 IF(m.TransactionStatus='Paid',m.U_ActualReceived,p.ActualReceived) ActualReceived,p.InterestThisPeriod,p.PrincipleThisPeriod,p.InterestEIRThisPeriod,p.PrincipleEIRThisPeriod,
 CASE WHEN m.TransactionStatus='Paid' THEN m.PaymentDate WHEN p.TransactionStatus='Paid' THEN FORMAT_DATE('%d%m%Y',IF(SAFE.PARSE_DATE('%d%m%Y',p.PaymentDate)>=open_start AND SAFE.PARSE_DATE('%d%m%Y',p.PaymentDate)<DATE_ADD(open_start,INTERVAL 1 MONTH),SAFE.PARSE_DATE('%d%m%Y',p.PaymentDate),open_start)) ELSE p.PaymentDate END PaymentDate,
 p.Period,p.TotalPeriods,p.PendingPayment,p.PaymentMethod,p.PaymentChannel,p.ExpectedDate,p.RefOrder,p.RefundAmountBeforeFee,p.RefundAmountAfterFee,p.BillingAddress,p.BatchRunDate,
 IF(p.TransactionStatus='Paid' AND IFNULL(m.TransactionStatus,'')!='Paid',SAFE.PARSE_DATE('%d%m%Y',p.PaymentDate),NULL) real_charge_date
FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot` p
LEFT JOIN `pacific-plating-282708.sap_integration_v3.sap_mirror_state` m ON m.U_OrderItem=p.OrderItem AND m.U_Period=p.Period
WHERE p.snapshot_id=source_sid;

ASSERT (SELECT COUNT(*) FROM corrected)=(SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot` WHERE snapshot_id=source_sid) AS 'Population changed';
ASSERT NOT EXISTS(SELECT 1 FROM corrected GROUP BY OrderItem,Period HAVING COUNT(*)!=1) AS 'Duplicate identity';
ASSERT NOT EXISTS(SELECT 1 FROM corrected GROUP BY OrderItem HAVING COUNT(*)!=MAX(TotalPeriods) OR COUNT(DISTINCT Period)!=MAX(TotalPeriods) OR MIN(Period)!=1 OR MAX(Period)!=MAX(TotalPeriods)) AS 'Incomplete spine';
ASSERT NOT EXISTS(SELECT 1 FROM corrected WHERE TransactionStatus NOT IN('Paid','Pending') OR (PaymentDate!='' AND (LENGTH(PaymentDate)!=8 OR SAFE.PARSE_DATE('%d%m%Y',PaymentDate) IS NULL)) OR (TransactionStatus='Paid' AND (NULLIF(TRIM(InvoiceNo),'') IS NULL OR NULLIF(TRIM(PaymentDate),'') IS NULL)) OR (PolicyNo IS NOT NULL AND LENGTH(PolicyNo)>50)) AS 'Status/date/PolicyNo gate failed';
ASSERT NOT EXISTS(SELECT 1 FROM corrected p,UNNEST([p.CompanyDB,p.OrderID,p.OrderItem,p.InsuredID,p.FirstName,p.InsurerCode,p.InsuranceGroup,p.InsuranceProduct,p.ProductType,p.PolicyType,p.BillingAddress]) x WHERE x IS NULL OR UPPER(TRIM(x))='NULL' OR TRIM(x)='') AS 'Required value gate failed';

INSERT INTO `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot`
(snapshot_id,disposition,route,charge_id,source_amount_thb,CompanyDB,OrderID,OrderItem,InvoiceNo,OrderDate,InsuredID,Title,FirstName,LastName,InsurerCode,InsuranceGroup,InsuranceType,InsuranceProduct,ProductType,PolicyType,Endorse,PolicyDate,PolicyNo,EndorsementNo,ChassisNo,LicensePlate,GrossPremium,StampDuty,VAT,TotalPremium,WHT,TotalEIR,TotalSBT,ProcessingFee,ProcessingFeeVat,ShippingFee,ShippingFeeVat,TotalAmount,Discount,TransactionStatus,SubmissionStatus,ApprovalStatus,PaymentStatus,ExpectedReceived,ActualReceived,InterestThisPeriod,PrincipleThisPeriod,InterestEIRThisPeriod,PrincipleEIRThisPeriod,PaymentDate,Period,TotalPeriods,PendingPayment,PaymentMethod,PaymentChannel,ExpectedDate,RefOrder,RefundAmountBeforeFee,RefundAmountAfterFee,BillingAddress,BatchRunDate,payload_hash,built_at,real_charge_date)
SELECT c.* EXCEPT(real_charge_date),TO_HEX(SHA256(TO_JSON_STRING(c))) payload_hash,built,c.real_charge_date FROM corrected c;
INSERT INTO `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_hold`
SELECT sid,disposition,route,charge_id,order_item,source_amount_thb,hold_code,hold_reason,built FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_hold` WHERE snapshot_id=source_sid;
ASSERT (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_hold` WHERE snapshot_id=sid)=(SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_hold` WHERE snapshot_id=source_sid) AS 'Hold population changed';
