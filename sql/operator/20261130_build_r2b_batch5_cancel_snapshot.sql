-- Batch 5 manual cancel immutable snapshot. Shadow-only; never writes gs://interface-file.
DECLARE sid STRING DEFAULT 'R2B-20261130-BATCH5-CANCEL-V1';
DECLARE built TIMESTAMP DEFAULT CURRENT_TIMESTAMP();
ASSERT NOT EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot` WHERE snapshot_id=sid) AS 'Immutable snapshot exists';
ASSERT (SELECT MAX(source_snapshot_ts) FROM `pacific-plating-282708.sap_integration_v3.recon_cancel_sap_state`)>=TIMESTAMP('2026-11-30 11:00:00+00') AS 'Cancel recon older than 18:00 ICT';

CREATE TEMP TABLE _target AS
SELECT * FROM `pacific-plating-282708.sap_integration_v3.recon_cancel_sap_state`
WHERE sap_cancel_state IN ('ACTIVE_IN_SAP','PARTIALLY_CANCELLED');

CREATE TEMP TABLE _sap_all AS
SELECT s.* FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` s
WHERE s.U_OrderItem IN(SELECT order_item FROM _target);

CREATE TEMP TABLE _sap_ranked AS
SELECT s.*,ROW_NUMBER() OVER(PARTITION BY s.U_OrderItem,SAFE_CAST(s.U_Period AS INT64) ORDER BY CASE LOWER(s.TransactionStatus) WHEN 'paid' THEN 0 WHEN 'pending' THEN 1 ELSE 2 END,s.DocEntry DESC) rn,
 COUNT(*) OVER(PARTITION BY s.U_OrderItem,SAFE_CAST(s.U_Period AS INT64)) docs_per_period
FROM _sap_all s
WHERE NOT STARTS_WITH(IFNULL(s.U_OrderID,''),'C#');
CREATE TEMP TABLE _base AS SELECT * FROM _sap_ranked WHERE rn=1;

CREATE TEMP TABLE _stats AS
SELECT t.order_id,t.order_item,t.cancel_date_ict,t.flow,t.sap_cancel_state,t.flags,t.superseding_order_item,
 COUNTIF(STARTS_WITH(IFNULL(c.U_OrderID,''),'C#')) c_rows,
 COUNT(DISTINCT b.U_Period) spine_periods,MAX(SAFE_CAST(b.TotalPeriods AS INT64)) total_periods,MAX(b.docs_per_period) max_docs,
 LOGICAL_OR(LOWER(b.TransactionStatus) NOT IN('paid','pending')) invalid_status,
 LOGICAL_OR(LOWER(b.TransactionStatus)='paid' AND SAFE_CAST(b.U_Period AS INT64)=1) paid_period1,
 LOGICAL_OR((b.RefundAmountBeforeFee IS NULL OR b.RefundAmountAfterFee IS NULL) AND 'REFUND_PRESENT' IN UNNEST(t.flags)) refund_unknown,
 ANY_VALUE(b.U_InsuranceGroup HAVING MAX b.DocEntry) insurance_group,
 ANY_VALUE(b.PaymentChannel HAVING MAX b.DocEntry) payment_channel
FROM _target t LEFT JOIN _base b ON b.U_OrderItem=t.order_item
LEFT JOIN _sap_all c ON c.U_OrderItem=t.order_item AND STARTS_WITH(IFNULL(c.U_OrderID,''),'C#')
GROUP BY t.order_id,t.order_item,t.cancel_date_ict,t.flow,t.sap_cancel_state,t.flags,t.superseding_order_item;

CREATE TEMP TABLE _classified AS
SELECT s.*,
 IF(UPPER(IFNULL(insurance_group,''))='MOTOR','MOTOR','NONMOTOR') route,
 IF(total_periods>1 OR STARTS_WITH(IFNULL(payment_channel,''),'RCL'),'RCL','RCB') interface_flow,
 CASE WHEN REGEXP_CONTAINS(order_item,r'-M1$') THEN 'M1' WHEN REGEXP_CONTAINS(order_item,r'-V[0-9]+$') THEN 'V' ELSE '1' END suffix_class
FROM _stats s;

CREATE TEMP TABLE _precedent AS
SELECT IF(UPPER(IFNULL(U_InsuranceGroup,''))='MOTOR','MOTOR','NONMOTOR') route,
 IF(SAFE_CAST(TotalPeriods AS INT64)>1 OR STARTS_WITH(IFNULL(PaymentChannel,''),'RCL'),'RCL','RCB') interface_flow,
 CASE WHEN REGEXP_CONTAINS(U_OrderItem,r'-M1$') THEN 'M1' WHEN REGEXP_CONTAINS(U_OrderItem,r'-V[0-9]+$') THEN 'V' ELSE '1' END suffix_class,
 COUNT(*) precedent_rows,COUNT(DISTINCT U_OrderItem) precedent_items,MAX(DocEntry) latest_docentry
FROM _sap_all
WHERE STARTS_WITH(IFNULL(U_OrderID,''),'C#') AND STARTS_WITH(TransactionStatus,'Cancelled')
GROUP BY 1,2,3;

CREATE TEMP TABLE _holds AS
SELECT c.*,p.precedent_rows,p.precedent_items,p.latest_docentry,
 CASE
  WHEN cancel_date_ict>=DATE_SUB(CURRENT_DATE('Asia/Bangkok'),INTERVAL 2 DAY) THEN 'IN_TRANSIT'
  WHEN c_rows>0 THEN 'EXISTING_C_ROWS'
  WHEN 'PAID_NOT_POSTED_BEFORE_CANCEL' IN UNNEST(flags) THEN 'PAID_NOT_POSTED_BEFORE_CANCEL'
  WHEN 'CHANGE_ORDER_CHAIN' IN UNNEST(flags) AND superseding_order_item IS NULL THEN 'CHANGE_ORDER_CHAIN_UNRESOLVED'
  WHEN refund_unknown THEN 'REFUND_AMOUNT_UNKNOWN'
  WHEN spine_periods!=total_periods OR spine_periods=0 THEN 'MUST_END_AT_TOTALPERIOD'
  WHEN max_docs>1 THEN 'MULTI_DOC_PERIOD'
  WHEN invalid_status OR NOT paid_period1 THEN 'PREDECESSOR_STATUS_INVALID'
  WHEN p.precedent_rows IS NULL THEN 'NO_PROVEN_PRECEDENT'
 END hold_code
FROM _classified c LEFT JOIN _precedent p USING(route,interface_flow,suffix_class);
CREATE TEMP TABLE _ready AS SELECT * FROM _holds WHERE hold_code IS NULL;

CREATE TEMP TABLE _payload AS
SELECT sid snapshot_id,'CANCEL' disposition,CONCAT(r.interface_flow,'_',r.route) route,CONCAT('CANCEL:',b.U_OrderItem) charge_id,
 CAST(SUM(IF(LOWER(b.TransactionStatus)='paid',COALESCE(SAFE_CAST(b.U_ActualReceived AS NUMERIC),0),0)) OVER(PARTITION BY b.U_OrderItem) AS NUMERIC) source_amount_thb,
 b.CompanyDB,CONCAT('C#',r.order_id) OrderID,b.U_OrderItem OrderItem,
 IF(UPPER(TRIM(IFNULL(b.U_InvoiceNo,'')))='NULL','',IFNULL(b.U_InvoiceNo,'')) InvoiceNo,b.OrderDate,b.U_InsuredID InsuredID,b.U_Title Title,b.U_FirstName FirstName,b.U_LastName LastName,
 COALESCE(SPLIT(b.U_InsurerCode,'-')[SAFE_OFFSET(1)],b.U_InsurerCode) InsurerCode,b.U_InsuranceGroup InsuranceGroup,b.U_InsuranceType InsuranceType,b.U_InsuranceProduct InsuranceProduct,
 IF(UPPER(TRIM(IFNULL(b.U_ProductType,'')))='NULL' OR TRIM(IFNULL(b.U_ProductType,''))='','Insurance',b.U_ProductType) ProductType,b.U_PolicyType PolicyType,'N' Endorse,b.PolicyDate,b.U_PolicyNo PolicyNo,b.EndorsementNo,b.U_ChassisNo ChassisNo,b.U_LicensePlate LicensePlate,
 b.GrossPremium,b.StampDuty,b.VAT,b.TotalPremium,b.WHT,b.TotalEIR,b.TotalSBT,b.U_ProcessingFee ProcessingFee,b.U_ProcessingFeeVat ProcessingFeeVat,b.U_ShippingFee ShippingFee,b.U_ShippingFeeVat ShippingFeeVat,b.U_TotalAmount TotalAmount,b.U_Discount Discount,
 IF(r.flow='PLAIN_CANCEL','Cancelled','Cancelled (Change order / Rejected)') TransactionStatus,b.U_SubmissionStatus SubmissionStatus,b.U_ApprovalStatus ApprovalStatus,b.U_PaymentStatus PaymentStatus,
 IF(COALESCE(b.ExpectedReceived,0)=0,b.U_ActualReceived,b.ExpectedReceived) ExpectedReceived,b.U_ActualReceived ActualReceived,b.U_InterestThisPeriod InterestThisPeriod,b.U_PrincipleThisPeriod PrincipleThisPeriod,b.U_InterestEIRThisPeriod InterestEIRThisPeriod,b.U_PrincipleEIRThisPeriod PrincipleEIRThisPeriod,
 IF(UPPER(TRIM(IFNULL(b.PaymentDate,'')))='NULL','',IFNULL(b.PaymentDate,'')) PaymentDate,SAFE_CAST(b.U_Period AS INT64) Period,SAFE_CAST(b.TotalPeriods AS INT64) TotalPeriods,b.PendingPayment,
 IF(UPPER(TRIM(IFNULL(b.PaymentMethod,'')))='NULL','',IFNULL(b.PaymentMethod,'')) PaymentMethod,
 CASE WHEN UPPER(TRIM(IFNULL(b.PaymentChannel,'')))='NULL' THEN '' WHEN b.PaymentChannel='Credit Shell' THEN 'RCB-Credit Shell' ELSE IFNULL(b.PaymentChannel,'') END PaymentChannel,
 COALESCE(NULLIF(NULLIF(TRIM(b.ExpectedDate),''),'NULL'),NULLIF(NULLIF(TRIM(b.PaymentDate),''),'NULL'),FORMAT_DATE('%d%m%Y',CURRENT_DATE('Asia/Bangkok'))) ExpectedDate,
 b.RefOrder,b.RefundAmountBeforeFee,b.RefundAmountAfterFee,b.BillingAddress,FORMAT_DATE('%d%m%Y',CURRENT_DATE('Asia/Bangkok')) BatchRunDate,CAST(NULL AS DATE) real_charge_date
FROM _ready r JOIN _base b ON b.U_OrderItem=r.order_item;

ASSERT NOT EXISTS(SELECT 1 FROM _payload GROUP BY OrderItem,Period HAVING COUNT(*)!=1) AS 'Duplicate cancel item/period';
ASSERT NOT EXISTS(SELECT 1 FROM _payload GROUP BY OrderItem HAVING COUNT(*)!=MAX(TotalPeriods) OR COUNT(DISTINCT Period)!=MAX(TotalPeriods) OR MIN(Period)!=1 OR MAX(Period)!=MAX(TotalPeriods)) AS 'MUST_END_AT_TOTALPERIOD';
ASSERT NOT EXISTS(SELECT 1 FROM _payload WHERE TransactionStatus NOT IN('Cancelled','Cancelled (Change order / Rejected)') OR LENGTH(BatchRunDate)!=8 OR SAFE.PARSE_DATE('%d%m%Y',BatchRunDate) IS NULL OR (PaymentDate!='' AND SAFE.PARSE_DATE('%d%m%Y',PaymentDate) IS NULL) OR (PolicyNo IS NOT NULL AND LENGTH(PolicyNo)>50)) AS 'Cancel status/date/PolicyNo gate';
ASSERT NOT EXISTS(SELECT 1 FROM _payload p,UNNEST([p.CompanyDB,p.OrderID,p.OrderItem,p.InsuredID,p.FirstName,p.InsurerCode,p.InsuranceGroup,p.InsuranceProduct,p.ProductType,p.PolicyType,p.BillingAddress]) x WHERE x IS NULL OR UPPER(TRIM(x))='NULL' OR TRIM(x)='') AS 'Required value gate';
ASSERT NOT EXISTS(SELECT 1 FROM _payload p JOIN _sap_all s ON s.U_OrderItem=p.OrderItem AND STARTS_WITH(IFNULL(s.U_OrderID,''),'C#')) AS 'Existing C# intersection';

INSERT INTO `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot`
(snapshot_id,disposition,route,charge_id,source_amount_thb,CompanyDB,OrderID,OrderItem,InvoiceNo,OrderDate,InsuredID,Title,FirstName,LastName,InsurerCode,InsuranceGroup,InsuranceType,InsuranceProduct,ProductType,PolicyType,Endorse,PolicyDate,PolicyNo,EndorsementNo,ChassisNo,LicensePlate,GrossPremium,StampDuty,VAT,TotalPremium,WHT,TotalEIR,TotalSBT,ProcessingFee,ProcessingFeeVat,ShippingFee,ShippingFeeVat,TotalAmount,Discount,TransactionStatus,SubmissionStatus,ApprovalStatus,PaymentStatus,ExpectedReceived,ActualReceived,InterestThisPeriod,PrincipleThisPeriod,InterestEIRThisPeriod,PrincipleEIRThisPeriod,PaymentDate,Period,TotalPeriods,PendingPayment,PaymentMethod,PaymentChannel,ExpectedDate,RefOrder,RefundAmountBeforeFee,RefundAmountAfterFee,BillingAddress,BatchRunDate,payload_hash,built_at,real_charge_date)
SELECT p.* EXCEPT(real_charge_date),TO_HEX(SHA256(TO_JSON_STRING(p))) payload_hash,built,p.real_charge_date FROM _payload p;
INSERT INTO `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_hold`
SELECT sid,'CANCEL',CONCAT(interface_flow,'_',route),CONCAT('CANCEL:',order_item),order_item,CAST(0 AS NUMERIC),hold_code,CONCAT('flow=',flow,'; state=',sap_cancel_state),built FROM _holds WHERE hold_code IS NOT NULL;
ASSERT (SELECT COUNT(*) FROM _target)=(SELECT COUNT(DISTINCT OrderItem) FROM _payload)+(SELECT COUNT(*) FROM _holds WHERE hold_code IS NOT NULL) AS 'Batch 5 item conservation';

SELECT hold_code,COUNT(*) items,ARRAY_AGG(order_item ORDER BY order_item LIMIT 3) samples FROM _holds GROUP BY hold_code ORDER BY hold_code;
