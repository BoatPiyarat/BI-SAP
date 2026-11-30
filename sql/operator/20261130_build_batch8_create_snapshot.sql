DECLARE sid STRING DEFAULT 'R2B-20261130-BATCH8-CREATE-V1';
ASSERT (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot` WHERE snapshot_id=sid)=0 AS 'snapshot exists';
ASSERT (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_hold` WHERE snapshot_id=sid)=0 AS 'holds exist';

INSERT INTO `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot`
(snapshot_id,disposition,route,charge_id,source_amount_thb,CompanyDB,OrderID,OrderItem,InvoiceNo,OrderDate,InsuredID,Title,FirstName,LastName,InsurerCode,InsuranceGroup,InsuranceType,InsuranceProduct,ProductType,PolicyType,Endorse,PolicyDate,PolicyNo,EndorsementNo,ChassisNo,LicensePlate,GrossPremium,StampDuty,VAT,TotalPremium,WHT,TotalEIR,TotalSBT,ProcessingFee,ProcessingFeeVat,ShippingFee,ShippingFeeVat,TotalAmount,Discount,TransactionStatus,SubmissionStatus,ApprovalStatus,PaymentStatus,ExpectedReceived,ActualReceived,InterestThisPeriod,PrincipleThisPeriod,InterestEIRThisPeriod,PrincipleEIRThisPeriod,PaymentDate,Period,TotalPeriods,PendingPayment,PaymentMethod,PaymentChannel,ExpectedDate,RefOrder,RefundAmountBeforeFee,RefundAmountAfterFee,BillingAddress,BatchRunDate,payload_hash,built_at,real_charge_date)
SELECT sid,'CREATE','RCB_MOTOR',CONCAT('BATCH8:',OrderItem),SAFE_CAST(ActualReceived AS NUMERIC),CompanyDB,OrderID,OrderItem,InvoiceNo,OrderDate,InsuredID,Title,FirstName,LastName,InsurerCode,InsuranceGroup,InsuranceType,InsuranceProduct,ProductType,PolicyType,Endorse,PolicyDate,PolicyNo,EndorsementNo,ChassisNo,LicensePlate,SAFE_CAST(GrossPremium AS FLOAT64),SAFE_CAST(StampDuty AS FLOAT64),SAFE_CAST(VAT AS FLOAT64),SAFE_CAST(TotalPremium AS FLOAT64),SAFE_CAST(WHT AS FLOAT64),SAFE_CAST(TotalEIR AS FLOAT64),SAFE_CAST(TotalSBT AS FLOAT64),SAFE_CAST(ProcessingFee AS FLOAT64),SAFE_CAST(ProcessingFeeVat AS FLOAT64),SAFE_CAST(ShippingFee AS FLOAT64),SAFE_CAST(ShippingFeeVat AS FLOAT64),SAFE_CAST(TotalAmount AS FLOAT64),SAFE_CAST(Discount AS FLOAT64),'Paid',SubmissionStatus,ApprovalStatus,PaymentStatus,SAFE_CAST(ExpectedReceived AS FLOAT64),SAFE_CAST(ActualReceived AS FLOAT64),SAFE_CAST(InterestThisPeriod AS FLOAT64),SAFE_CAST(PrincipleThisPeriod AS FLOAT64),SAFE_CAST(InterestEIRThisPeriod AS FLOAT64),SAFE_CAST(PrincipleEIRThisPeriod AS FLOAT64),PaymentDate,Period,TotalPeriods,SAFE_CAST(PendingPayment AS FLOAT64),PaymentMethod,PaymentChannel,ExpectedDate,RefOrder,SAFE_CAST(RefundAmountBeforeFee AS FLOAT64),SAFE_CAST(RefundAmountAfterFee AS FLOAT64),BillingAddress,BatchRunDate,
 TO_HEX(SHA256(TO_JSON_STRING(v))),CURRENT_TIMESTAMP(),SAFE.PARSE_DATE('%d%m%Y',PaymentDate)
FROM `pacific-plating-282708.sap_view.RCB_Motor_process_create` v
WHERE OrderID IN ('L79187725','L79311844');

-- RCL NonMotor candidate is held whole-item: Period 2 is Paid with blank PaymentDate.
INSERT INTO `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_hold`
(snapshot_id,disposition,route,charge_id,order_item,source_amount_thb,hold_code,hold_reason,detected_at)
VALUES(sid,'CREATE','RCL_NONMOTOR','BATCH8:L79850962','L79850962-1',7320,'PAID_PAYMENT_DATE_BLANK','Live RCL create spine has Period 2 status paid with blank PaymentDate; whole item fails canonical gate',CURRENT_TIMESTAMP());

-- Eight Batch 6 item chains: five Motor chains are change-order replacements excluded by the live
-- RCL create predicate OrderID NOT IN cancelled_change_orders.current_human_id; three NonMotor
-- chains have no upstream create row and real PolicyNo is missing (two also have pending item QC).
INSERT INTO `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_hold`
(snapshot_id,disposition,route,charge_id,order_item,source_amount_thb,hold_code,hold_reason,detected_at)
SELECT sid,'CREATE',IF(REGEXP_CONTAINS(new_order_item,r'-[MV][0-9]*$'),'MOTOR','NONMOTOR'),new_order_id,new_order_item,0,
 CASE WHEN EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_data_engineer.sap_dashboard_carepay_installment` d WHERE d.OrderItem=r.new_order_item)
   THEN 'CHANGE_ORDER_CREATE_ROUTE_EXCLUDED' ELSE 'MISSING_POLICY_OR_QC_UPSTREAM' END,
 CASE WHEN EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_data_engineer.sap_dashboard_carepay_installment` d WHERE d.OrderItem=r.new_order_item)
   THEN 'Upstream installment row exists, but live RCL create excludes current_human_id change-order replacements; do not override routing'
   ELSE 'No live create upstream row; CareOS replacement item has missing PolicyNo and may also have pending item QC' END,CURRENT_TIMESTAMP()
FROM `pacific-plating-282708.sap_integration_v3.recon_change_order_sap_state` r
WHERE change_month='2026-11' AND old_sap_state='CANCELLED_WITH_C_ROWS' AND new_sap_state='NOT_IN_SAP' AND NOT in_transit AND new_order_item IS NOT NULL;

ASSERT (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot` WHERE snapshot_id=sid)=4 AS 'expected four RCB Motor rows';
ASSERT (SELECT COUNT(DISTINCT OrderID) FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot` WHERE snapshot_id=sid)=2 AS 'expected two orders';
ASSERT (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_hold` WHERE snapshot_id=sid)=9 AS 'expected one gate hold plus eight Batch 6 chain holds';
