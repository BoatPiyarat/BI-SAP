-- R2-B Batch 7: immutable RCL NonMotor cancel-after-Paid snapshot.
-- The exact dependent Paid source is R2B-20261130-PARTIAL-V3. No production GCS write.
DECLARE sid STRING DEFAULT 'R2B-20261130-BATCH7-CANCEL-AFTER-PAID-V1';
DECLARE source_sid STRING DEFAULT 'R2B-20261130-PARTIAL-V3';
DECLARE built TIMESTAMP DEFAULT CURRENT_TIMESTAMP();
DECLARE items ARRAY<STRING> DEFAULT [
  'L78532486-1','L79536764-1','L79603084-1','L79865548-1','L79996868-1'
];

ASSERT NOT EXISTS(
  SELECT 1 FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot`
  WHERE snapshot_id=sid
) AS 'Immutable Batch 7 snapshot already exists';

CREATE TEMP TABLE _source AS
SELECT *
FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot`
WHERE snapshot_id=source_sid AND disposition='CANCEL_WAITING_ON_PAID'
  AND OrderItem IN UNNEST(items);

ASSERT (SELECT COUNT(*) FROM _source)=50
  AND (SELECT COUNT(DISTINCT OrderItem) FROM _source)=5 AS 'Exact five-item/50-row Paid source required';
ASSERT NOT EXISTS(
  SELECT item FROM UNNEST(items) item
  WHERE NOT EXISTS(SELECT 1 FROM _source s WHERE s.OrderItem=item)
) AS 'Named item missing from Paid source';
ASSERT NOT EXISTS(
  SELECT 1 FROM _source GROUP BY OrderItem
  HAVING COUNT(*)!=MAX(TotalPeriods) OR COUNT(DISTINCT Period)!=MAX(TotalPeriods)
    OR MIN(Period)!=1 OR MAX(Period)!=MAX(TotalPeriods) OR MAX(TotalPeriods)!=10
) AS 'Paid source must contain the complete 1..10 spine';
ASSERT (SELECT COUNTIF(real_charge_date IS NOT NULL) FROM _source)=5
  AND NOT EXISTS(SELECT 1 FROM _source WHERE real_charge_date IS NOT NULL
    AND (TransactionStatus!='Paid' OR PaymentDate!='01112026'))
  AS 'Exactly one 01112026 Paid posting per item required';

ASSERT NOT EXISTS(
  SELECT 1 FROM `pacific-plating-282708.careos.careos_order_items` oi
  WHERE oi.human_id IN UNNEST(items)
    AND NOT (oi.is_cancelled IS TRUE OR oi.cancel_time IS NOT NULL)
) AND (SELECT COUNT(*) FROM `pacific-plating-282708.careos.careos_order_items`
       WHERE human_id IN UNNEST(items))=5 AS 'D1 item-level CareOS cancellation proof failed';
ASSERT NOT EXISTS(
  SELECT 1 FROM `pacific-plating-282708.sap_integration_v3.recon_cancel_sap_state`
  WHERE order_item IN UNNEST(items) AND flow!='PLAIN_CANCEL'
) AND (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.recon_cancel_sap_state`
       WHERE order_item IN UNNEST(items))=5 AS 'All five must be verified plain-cancel flow';
ASSERT NOT EXISTS(SELECT 1 FROM UNNEST(items) item WHERE NOT REGEXP_CONTAINS(item,r'-1$'))
  AS 'Health item suffix must be -1 (not Motor -M/-V)';
ASSERT NOT EXISTS(
  SELECT 1 FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` s
  WHERE s.U_OrderItem IN UNNEST(items) AND STARTS_WITH(IFNULL(s.U_OrderID,''),'C#')
) AS 'Existing C# row blocks complete item';
ASSERT (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL`
        WHERE U_OrderItem='L79157509-1' AND STARTS_WITH(IFNULL(U_OrderID,''),'C#')
          AND DocEntry BETWEEN 2542710 AND 2542719)=10
  AND (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL`
       WHERE U_OrderItem='L79416865-1' AND STARTS_WITH(IFNULL(U_OrderID,''),'C#')
         AND DocEntry BETWEEN 2562493 AND 2562502)=10
  AS 'Two accepted 10-period RCL NonMotor Health precedents required';

CREATE TEMP TABLE _holds AS
SELECT OrderItem,
  CASE
    WHEN COUNTIF(RefundAmountBeforeFee IS NULL OR RefundAmountAfterFee IS NULL)>0
      THEN 'REFUND_AMOUNT_UNKNOWN'
    WHEN COUNTIF(RefundAmountBeforeFee!=0 OR RefundAmountAfterFee!=0)>0
      THEN 'REFUND_AMOUNT_NO_MATCHING_PRECEDENT'
  END hold_code
FROM _source GROUP BY OrderItem;

CREATE TEMP TABLE _ready AS
SELECT s.* FROM _source s JOIN _holds h USING(OrderItem) WHERE h.hold_code IS NULL;

CREATE TEMP TABLE _payload AS
SELECT sid snapshot_id,'CANCEL' disposition,'RCL_NONMOTOR' route,
  CONCAT('CANCEL_AFTER_PAID:',OrderItem) charge_id,
  CAST(SUM(IF(TransactionStatus='Paid',ActualReceived,0)) OVER(PARTITION BY OrderItem) AS NUMERIC) source_amount_thb,
  CompanyDB,CONCAT('C#',REGEXP_EXTRACT(OrderItem,r'^(L[0-9]+)')) OrderID,OrderItem,
  InvoiceNo,OrderDate,InsuredID,Title,FirstName,LastName,InsurerCode,InsuranceGroup,
  InsuranceType,InsuranceProduct,ProductType,PolicyType,Endorse,PolicyDate,PolicyNo,
  EndorsementNo,ChassisNo,LicensePlate,GrossPremium,StampDuty,VAT,TotalPremium,WHT,
  TotalEIR,TotalSBT,ProcessingFee,ProcessingFeeVat,ShippingFee,ShippingFeeVat,
  TotalAmount,Discount,'Cancelled' TransactionStatus,SubmissionStatus,ApprovalStatus,
  PaymentStatus,ExpectedReceived,ActualReceived,InterestThisPeriod,PrincipleThisPeriod,
  InterestEIRThisPeriod,PrincipleEIRThisPeriod,PaymentDate,Period,TotalPeriods,
  PendingPayment,PaymentMethod,PaymentChannel,ExpectedDate,RefOrder,
  RefundAmountBeforeFee,RefundAmountAfterFee,BillingAddress,'30112026' BatchRunDate,
  real_charge_date
FROM _ready;

-- Canonical pre-export gate against the exact 56-column payload.
ASSERT NOT EXISTS(SELECT 1 FROM _payload GROUP BY OrderItem,Period HAVING COUNT(*)!=1)
  AS 'Duplicate item/period';
ASSERT NOT EXISTS(
  SELECT 1 FROM _payload GROUP BY OrderItem
  HAVING COUNT(*)!=MAX(TotalPeriods) OR COUNT(DISTINCT Period)!=MAX(TotalPeriods)
    OR MIN(Period)!=1 OR MAX(Period)!=MAX(TotalPeriods)
) AS 'MUST_END_AT_TOTALPERIOD';
ASSERT NOT EXISTS(
  SELECT 1 FROM _payload
  WHERE NOT STARTS_WITH(OrderID,'C#') OR TransactionStatus!='Cancelled'
    OR LENGTH(BatchRunDate)!=8 OR SAFE.PARSE_DATE('%d%m%Y',BatchRunDate) IS NULL
    OR (PaymentDate!='' AND SAFE.PARSE_DATE('%d%m%Y',PaymentDate) IS NULL)
    OR (PolicyNo IS NOT NULL AND LENGTH(PolicyNo)>50)
) AS 'Cancel status/date/PolicyNo gate';
ASSERT NOT EXISTS(
  SELECT 1 FROM _payload p,
  UNNEST([p.CompanyDB,p.OrderID,p.OrderItem,p.InsuredID,p.FirstName,p.InsurerCode,
          p.InsuranceGroup,p.InsuranceProduct,p.ProductType,p.PolicyType,p.BillingAddress]) x
  WHERE x IS NULL OR UPPER(TRIM(x))='NULL' OR TRIM(x)=''
) AS 'Required value gate';
ASSERT NOT EXISTS(
  SELECT 1 FROM _payload WHERE InsurerCode NOT IN ('N079','N017')
    OR RefundAmountBeforeFee!=0 OR RefundAmountAfterFee!=0
) AS 'Accepted file-form insurer/refund precedent gate';
ASSERT (SELECT COUNT(DISTINCT OrderItem) FROM _payload)=5
  AND (SELECT COUNT(*) FROM _payload)=50
  AND (SELECT COUNTIF(real_charge_date IS NOT NULL) FROM _payload)=5
  AS 'Exact Batch 7 release boundary failed';

INSERT INTO `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot`
(snapshot_id,disposition,route,charge_id,source_amount_thb,CompanyDB,OrderID,OrderItem,
 InvoiceNo,OrderDate,InsuredID,Title,FirstName,LastName,InsurerCode,InsuranceGroup,
 InsuranceType,InsuranceProduct,ProductType,PolicyType,Endorse,PolicyDate,PolicyNo,
 EndorsementNo,ChassisNo,LicensePlate,GrossPremium,StampDuty,VAT,TotalPremium,WHT,
 TotalEIR,TotalSBT,ProcessingFee,ProcessingFeeVat,ShippingFee,ShippingFeeVat,TotalAmount,
 Discount,TransactionStatus,SubmissionStatus,ApprovalStatus,PaymentStatus,ExpectedReceived,
 ActualReceived,InterestThisPeriod,PrincipleThisPeriod,InterestEIRThisPeriod,
 PrincipleEIRThisPeriod,PaymentDate,Period,TotalPeriods,PendingPayment,PaymentMethod,
 PaymentChannel,ExpectedDate,RefOrder,RefundAmountBeforeFee,RefundAmountAfterFee,
 BillingAddress,BatchRunDate,payload_hash,built_at,real_charge_date)
SELECT p.* EXCEPT(real_charge_date),TO_HEX(SHA256(TO_JSON_STRING(p))) payload_hash,built,
  p.real_charge_date
FROM _payload p;

INSERT INTO `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_hold`
SELECT sid,'CANCEL','RCL_NONMOTOR',CONCAT('CANCEL_AFTER_PAID:',OrderItem),OrderItem,
  CAST(0 AS NUMERIC),hold_code,'Refund fields lack an accepted matching precedent',built
FROM _holds WHERE hold_code IS NOT NULL;
