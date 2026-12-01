CREATE TABLE `pacific-plating-282708.sap_integration_v3.r2b_batch11_nonmotor_payload` OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS SELECT * FROM (
WITH base AS (
WITH base AS (
WITH base AS (
WITH base AS (
WITH
  sap AS (
  SELECT
    DISTINCT CompanyDB,
    U_OrderID OrderID,
    U_OrderItem OrderItem,
    U_InvoiceNo InvoiceNo,
    OrderDate AS OrderDate,
    U_InsuredID InsuredID,
    U_Title Title,
    U_FirstName FirstName,
    U_LastName LastName,
    SPLIT(U_InsurerCode, '-')[OFFSET(1)] AS InsurerCode,
    U_InsuranceGroup InsuranceGroup,
    U_InsuranceType InsuranceType,
    U_InsuranceProduct InsuranceProduct,
    CASE
      WHEN U_ProductType = 'NULL' THEN 'Insurance'
      ELSE U_ProductType
  END
    AS ProductType,
    U_PolicyType PolicyType,
    'N' Endorse,
    PolicyDate AS PolicyDate,
    U_PolicyNo PolicyNo,
    CAST(EndorsementNo AS STRING) EndorsementNo,
    U_ChassisNo ChassisNo,
    U_LicensePlate LicensePlate,
    GrossPremium GrossPremium,
    StampDuty StampDuty,
    VAT VAT,
    TotalPremium TotalPremium,
    WHT WHT,
    TotalEIR TotalEIR,
    TotalSBT TotalSBT,
    U_ProcessingFee ProcessingFee,
    U_ProcessingFeeVat ProcessingFeeVat,
    U_ShippingFee ShippingFee,
    U_ShippingFeeVat ShippingFeeVat,
    U_TotalAmount TotalAmount,
    U_Discount Discount,
    TransactionStatus,
    U_SubmissionStatus SubmissionStatus,
    U_ApprovalStatus ApprovalStatus,
    U_PaymentStatus PaymentStatus,
    ExpectedReceived,
    U_ActualReceived ActualReceived,
    U_InterestThisPeriod InterestThisPeriod,
    U_PrincipleThisPeriod PrincipleThisPeriod,
    U_InterestEIRThisPeriod InterestEIRThisPeriod,
    U_PrincipleEIRThisPeriod PrincipleEIRThisPeriod,
    CASE
      WHEN PaymentDate = 'NULL' THEN ''
      ELSE PaymentDate
  END
    AS PaymentDate,
    U_Period Period,
    TotalPeriods TotalPeriods,
    PendingPayment PendingPayment,
    CASE
      WHEN PaymentMethod = 'NULL' THEN ''
      ELSE PaymentMethod
  END
    AS PaymentMethod,
    CASE
      WHEN PaymentChannel = 'NULL' THEN ''
      ELSE PaymentChannel
  END
    AS PaymentChannel,
    ExpectedDate AS ExpectedDate,
    RefOrder RefOrder,
    CAST(RefundAmountBeforeFee AS STRING) RefundAmountBeforeFee,
    CAST(RefundAmountAfterFee AS STRING) RefundAmountAfterFee,
    BillingAddress BillingAddress,
    CAST(FORMAT_DATE('%d%m%Y', CURRENT_DATE()) AS STRING)  AS BatchRunDate,
    CONCAT(U_OrderItem,U_Period) keys
  FROM
    `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL`
  WHERE U_InsuranceGroup NOT IN ( 'Motor', 'Corporate')
  AND PolicyDate NOT LIKE '%2023%'
  AND PolicyDate NOT LIKE '%2024%'),

  cancelled AS (  SELECT distinct U_OrderItem
  FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL`
  WHERE STARTS_WITH(COALESCE(U_OrderID, ''), 'C#')
  OR LOWER(TransactionStatus) IN ('cancelled','cancelled (change order / rejected)')
),

  newpayment AS (
  SELECT
    U_OrderItem order_item
  FROM
    `pacific-plating-282708.sap_integration_v2.RCL 05-1_paid by period_NonMotor` p INNER JOIN
    `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` s
  ON p.order_item = s.U_OrderItem
  WHERE
  (s.TransactionStatus in ('Paid', 'paid') )
  AND DATE(p.charges_update_time) BETWEEN '2025-11-01' AND '2026-12-31'
  GROUP BY U_OrderItem
  ),

interface AS (
  SELECT
    *, CONCAT(OrderItem,Period) keys,
    SAFE_CAST(Period AS INT64) AS careos_installment
  FROM `pacific-plating-282708.sap_integration_v3.r2b_batch11_nonmotor_src`
),

combine AS (SELECT
  sap.CompanyDB,
    sap.OrderID,
    sap.OrderItem,
    sap.InvoiceNo,
    sap.OrderDate,
    sap.InsuredID,
    sap.Title,
    sap.FirstName,
    sap.LastName,
    sap.InsurerCode,
    sap.InsuranceGroup,
    sap.InsuranceType,
    sap.InsuranceProduct,
    sap.ProductType,
    sap.PolicyType,
    sap.Endorse,
    sap.PolicyDate,
    sap.PolicyNo,
    sap.EndorsementNo,
    sap.ChassisNo,
    sap.LicensePlate,
    sap.GrossPremium,
    sap.StampDuty,
    sap.VAT,
    sap.TotalPremium,
    sap.WHT,
    sap.TotalEIR,
    sap.TotalSBT,
    sap.ProcessingFee,
    sap.ProcessingFeeVat,
    sap.ShippingFee,
    sap.ShippingFeeVat,
    sap.TotalAmount,
    sap.Discount,
    sap.TransactionStatus,
    sap.SubmissionStatus,
    sap.ApprovalStatus,
    sap.PaymentStatus,
    sap.ExpectedReceived,
    sap.ActualReceived,
    sap.InterestThisPeriod,
    sap.PrincipleThisPeriod,
    sap.InterestEIRThisPeriod,
    sap.PrincipleEIRThisPeriod,
    sap.PaymentDate,
    sap.Period,
    sap.TotalPeriods,
    sap.PendingPayment,
    sap.PaymentMethod,
    sap.PaymentChannel,
    sap.ExpectedDate,
    sap.RefOrder,
    sap.RefundAmountBeforeFee,
    sap.RefundAmountAfterFee,
    sap.BillingAddress,
    sap.BatchRunDate
FROM sap
JOIN newpayment
ON sap.OrderItem = newpayment.order_item
WHERE
  LOWER(sap.TransactionStatus) = 'paid'
AND OrderID NOT LIKE '%_X%'
AND OrderID NOT LIKE 'C#%'
AND PaymentDate IS NOT NULL
AND PaymentDate <> ''

UNION ALL

SELECT
  interface.CompanyDB,
    interface.OrderID,
    interface.OrderItem,
    interface.InvoiceNo,
    interface.OrderDate,
    interface.InsuredID,
    interface.Title,
    interface.FirstName,
    interface.LastName,
    interface.InsurerCode,
    interface.InsuranceGroup,
    interface.InsuranceType,
    interface.InsuranceProduct,
    interface.ProductType,
    interface.PolicyType,
    interface.Endorse,
    interface.PolicyDate,
    interface.PolicyNo,
    interface.EndorsementNo,
    interface.ChassisNo,
    interface.LicensePlate,
    interface.GrossPremium,
    interface.StampDuty,
    interface.VAT,
    interface.TotalPremium,
    interface.WHT,
    interface.TotalEIR,
    interface.TotalSBT,
    interface.ProcessingFee,
    interface.ProcessingFeeVat,
    interface.ShippingFee,
    interface.ShippingFeeVat,
    interface.TotalAmount,
    interface.Discount,
    interface.TransactionStatus,
    interface.SubmissionStatus,
    interface.ApprovalStatus,
    interface.PaymentStatus,
    interface.ExpectedReceived,
    interface.ActualReceived,
    interface.InterestThisPeriod,
    interface.PrincipleThisPeriod,
    interface.InterestEIRThisPeriod,
    interface.PrincipleEIRThisPeriod,
    interface.PaymentDate,
    interface.Period,
    interface.TotalPeriods,
    interface.PendingPayment,
    interface.PaymentMethod,
    interface.PaymentChannel,
    interface.ExpectedDate,
    interface.RefOrder,
    interface.RefundAmountBeforeFee,
    interface.RefundAmountAfterFee,
    interface.BillingAddress,
    interface.BatchRunDate
FROM interface
JOIN newpayment
  ON interface.OrderItem = newpayment.order_item
WHERE
  NOT EXISTS (
    SELECT 1 FROM sap AS paid_period
    WHERE paid_period.OrderItem = interface.OrderItem
      AND SAFE_CAST(paid_period.Period AS INT64) = interface.careos_installment
      AND LOWER(paid_period.TransactionStatus) = 'paid'
  )
AND OrderID NOT LIKE '%_X%'
AND OrderID NOT LIKE 'C#%'
)

SELECT *
FROM combine
WHERE LOWER(FirstName) <> 'test'
  AND NOT EXISTS (SELECT 1 FROM cancelled c WHERE c.U_OrderItem = combine.OrderItem)
),
item_spine AS (
 SELECT OrderItem,COUNT(*) row_count,COUNT(DISTINCT Period) distinct_periods,
 COUNTIF(Period IS NULL) null_periods,COUNTIF(TotalPeriods IS NULL) null_totals,
 COUNT(DISTINCT TotalPeriods) total_variants,MAX(TotalPeriods) total_periods,
 MIN(Period) min_period,MAX(Period) max_period,
 COUNTIF(COALESCE(LOWER(TransactionStatus),'') NOT IN ('paid','pending')) invalid_status_rows
 FROM base GROUP BY OrderItem
)
SELECT base.* REPLACE(
  CASE LOWER(TransactionStatus) WHEN 'paid' THEN 'Paid' WHEN 'pending' THEN 'Pending' ELSE TransactionStatus END AS TransactionStatus,
  CASE
    WHEN PaymentDate IS NULL OR PaymentDate = '' THEN PaymentDate
    WHEN EXTRACT(YEAR FROM GREATEST(SAFE.PARSE_DATE('%d%m%Y',base.OrderDate),SAFE.PARSE_DATE('%d%m%Y',base.PolicyDate)))=2026
      AND LOWER(base.TransactionStatus)='paid'
      AND EXISTS (SELECT 1 FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` posted
        WHERE posted.U_OrderItem=base.OrderItem AND SAFE_CAST(posted.U_Period AS INT64)=SAFE_CAST(base.Period AS INT64)
          AND posted.U_InvoiceNo=base.InvoiceNo AND LOWER(posted.TransactionStatus)='paid'
          AND posted.PaymentDate=base.PaymentDate)
      THEN PaymentDate
    WHEN PARSE_DATE('%d%m%Y', PaymentDate) < DATE_TRUNC(CURRENT_DATE(), MONTH)
      THEN FORMAT_DATE('%d%m%Y', DATE_TRUNC(CURRENT_DATE(), MONTH))
    ELSE PaymentDate
  END AS PaymentDate
)
FROM base JOIN item_spine spine USING(OrderItem)
WHERE spine.null_periods=0 AND spine.null_totals=0
 AND spine.total_variants=1 AND spine.total_periods>=1
 AND spine.row_count=spine.total_periods AND spine.distinct_periods=spine.total_periods
 AND spine.min_period=1 AND spine.max_period=spine.total_periods
 AND spine.invalid_status_rows=0
ORDER BY OrderItem, Period
), no_refund_orders AS (
SELECT o.human_id AS OrderID
FROM `pacific-plating-282708.careos.careos_orders` o
LEFT JOIN `pacific-plating-282708.careos.carepay_transactions` t ON o.payment=CONCAT('transactions/',t.id) AND NULLIF(TRIM(t.id),'') IS NOT NULL
LEFT JOIN `pacific-plating-282708.careos.carepay_refunds` rf ON rf.transaction_id=t.id
WHERE NULLIF(TRIM(o.human_id),'') IS NOT NULL
GROUP BY o.human_id
HAVING COUNT(DISTINCT o.id)=1 AND COUNT(DISTINCT t.id)=1 AND COUNTIF(t.id IS NULL)=0 AND COUNTIF(rf.transaction_id IS NOT NULL)=0
)
SELECT
base.`CompanyDB` AS `CompanyDB`,
base.`OrderID` AS `OrderID`,
base.`OrderItem` AS `OrderItem`,
base.`InvoiceNo` AS `InvoiceNo`,
base.`OrderDate` AS `OrderDate`,
base.`InsuredID` AS `InsuredID`,
base.`Title` AS `Title`,
base.`FirstName` AS `FirstName`,
base.`LastName` AS `LastName`,
base.`InsurerCode` AS `InsurerCode`,
base.`InsuranceGroup` AS `InsuranceGroup`,
base.`InsuranceType` AS `InsuranceType`,
base.`InsuranceProduct` AS `InsuranceProduct`,
base.`ProductType` AS `ProductType`,
base.`PolicyType` AS `PolicyType`,
base.`Endorse` AS `Endorse`,
base.`PolicyDate` AS `PolicyDate`,
base.`PolicyNo` AS `PolicyNo`,
base.`EndorsementNo` AS `EndorsementNo`,
base.`ChassisNo` AS `ChassisNo`,
base.`LicensePlate` AS `LicensePlate`,
base.`GrossPremium` AS `GrossPremium`,
base.`StampDuty` AS `StampDuty`,
base.`VAT` AS `VAT`,
base.`TotalPremium` AS `TotalPremium`,
base.`WHT` AS `WHT`,
base.`TotalEIR` AS `TotalEIR`,
base.`TotalSBT` AS `TotalSBT`,
base.`ProcessingFee` AS `ProcessingFee`,
base.`ProcessingFeeVat` AS `ProcessingFeeVat`,
base.`ShippingFee` AS `ShippingFee`,
base.`ShippingFeeVat` AS `ShippingFeeVat`,
base.`TotalAmount` AS `TotalAmount`,
base.`Discount` AS `Discount`,
base.`TransactionStatus` AS `TransactionStatus`,
base.`SubmissionStatus` AS `SubmissionStatus`,
base.`ApprovalStatus` AS `ApprovalStatus`,
base.`PaymentStatus` AS `PaymentStatus`,
base.`ExpectedReceived` AS `ExpectedReceived`,
base.`ActualReceived` AS `ActualReceived`,
base.`InterestThisPeriod` AS `InterestThisPeriod`,
base.`PrincipleThisPeriod` AS `PrincipleThisPeriod`,
base.`InterestEIRThisPeriod` AS `InterestEIRThisPeriod`,
base.`PrincipleEIRThisPeriod` AS `PrincipleEIRThisPeriod`,
base.`PaymentDate` AS `PaymentDate`,
base.`Period` AS `Period`,
base.`TotalPeriods` AS `TotalPeriods`,
base.`PendingPayment` AS `PendingPayment`,
base.`PaymentMethod` AS `PaymentMethod`,
base.`PaymentChannel` AS `PaymentChannel`,
base.`ExpectedDate` AS `ExpectedDate`,
base.`RefOrder` AS `RefOrder`,
CASE WHEN LOWER(base.TransactionStatus) IN ('paid','pending') AND EXTRACT(YEAR FROM GREATEST(SAFE.PARSE_DATE('%d%m%Y', base.OrderDate), SAFE.PARSE_DATE('%d%m%Y', base.PolicyDate)))=2026 AND base.OrderID IN (SELECT OrderID FROM no_refund_orders) AND (base.`RefundAmountBeforeFee` IS NULL OR TRIM(base.`RefundAmountBeforeFee`)='') THEN '0' ELSE base.`RefundAmountBeforeFee` END AS `RefundAmountBeforeFee`,
CASE WHEN LOWER(base.TransactionStatus) IN ('paid','pending') AND EXTRACT(YEAR FROM GREATEST(SAFE.PARSE_DATE('%d%m%Y', base.OrderDate), SAFE.PARSE_DATE('%d%m%Y', base.PolicyDate)))=2026 AND base.OrderID IN (SELECT OrderID FROM no_refund_orders) AND (base.`RefundAmountAfterFee` IS NULL OR TRIM(base.`RefundAmountAfterFee`)='') THEN '0' ELSE base.`RefundAmountAfterFee` END AS `RefundAmountAfterFee`,
base.`BillingAddress` AS `BillingAddress`,
base.`BatchRunDate` AS `BatchRunDate`
FROM base
), source_rows AS (
 SELECT i.human_id AS OrderItem,i.policy_number,
 CASE WHEN JSON_VALUE(o.data,'$.policyHolder.policyAddress.isBillingAddress')='true' THEN JSON_QUERY(o.data,'$.policyHolder.policyAddress') ELSE JSON_QUERY(o.data,'$.policyHolder.billingAddress') END AS billing,
 COUNT(*) OVER(PARTITION BY i.human_id) AS source_count
 FROM `pacific-plating-282708.careos.careos_order_items` i
 JOIN `pacific-plating-282708.careos.careos_orders` o ON o.id=i.order_id
 WHERE i.human_id IN (SELECT DISTINCT OrderItem FROM base)
), source_meta AS (
 SELECT OrderItem,policy_number,billing FROM source_rows WHERE source_count=1
)
SELECT base.* REPLACE (
CASE WHEN NULLIF(TRIM(base.InsuredID),'') IS NOT NULL AND UPPER(TRIM(base.InsuredID))!='NULL' THEN base.InsuredID ELSE '-' END AS InsuredID,
-- FIX 2026-10-31 (LogID 23260, L79024233): SAP rejects PolicyNo over 50 characters. An over-long value
-- falls back to the CareOS policy number, else is cut to 50 characters.
CASE WHEN NULLIF(TRIM(base.PolicyNo),'') IS NOT NULL AND UPPER(TRIM(base.PolicyNo))!='NULL' AND LENGTH(base.PolicyNo)<=50 THEN base.PolicyNo WHEN NULLIF(TRIM(source_meta.policy_number),'') IS NOT NULL AND UPPER(TRIM(source_meta.policy_number))!='NULL' AND LENGTH(source_meta.policy_number)<=50 THEN source_meta.policy_number ELSE SUBSTR(base.PolicyNo,1,50) END AS PolicyNo,
CASE WHEN NULLIF(TRIM(base.BillingAddress),'') IS NOT NULL AND UPPER(TRIM(base.BillingAddress))!='NULL' THEN base.BillingAddress WHEN (NULLIF(TRIM(JSON_VALUE(billing,'$.address')),'') IS NOT NULL AND UPPER(TRIM(JSON_VALUE(billing,'$.address')))!='NULL') AND (NULLIF(TRIM(JSON_VALUE(billing,'$.subDistrict')),'') IS NOT NULL AND UPPER(TRIM(JSON_VALUE(billing,'$.subDistrict')))!='NULL') AND (NULLIF(TRIM(JSON_VALUE(billing,'$.district')),'') IS NOT NULL AND UPPER(TRIM(JSON_VALUE(billing,'$.district')))!='NULL') AND (NULLIF(TRIM(JSON_VALUE(billing,'$.province')),'') IS NOT NULL AND UPPER(TRIM(JSON_VALUE(billing,'$.province')))!='NULL') AND (NULLIF(TRIM(JSON_VALUE(billing,'$.postCode')),'') IS NOT NULL AND UPPER(TRIM(JSON_VALUE(billing,'$.postCode')))!='NULL') THEN CONCAT(TRIM(JSON_VALUE(billing,'$.address')), ', ', TRIM(JSON_VALUE(billing,'$.subDistrict')), ', ', TRIM(JSON_VALUE(billing,'$.district')), ', ', TRIM(JSON_VALUE(billing,'$.province')), ', ', TRIM(JSON_VALUE(billing,'$.postCode'))) ELSE base.BillingAddress END AS BillingAddress
) FROM base LEFT JOIN source_meta USING(OrderItem)
),
-- FIX 2026-11-06 (Boat): InsuranceProduct must follow the master.
-- Motor rows: only 'Motor' or 'MotorBike'.
-- NonMotor rows: the value SAP already holds for the item, else the Strapi plan name with any
-- leading "(...)" prefix removed (it can hold a customer ID or policy number), cut to 30
-- characters, else the value computed above.
ip_sap AS (
  SELECT U_OrderItem AS OrderItem, ANY_VALUE(U_InsuranceProduct) AS ip
  FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL`
  WHERE U_OrderItem IN (SELECT OrderItem FROM base)
    AND NULLIF(TRIM(U_InsuranceProduct), '') IS NOT NULL
  GROUP BY U_OrderItem
  HAVING COUNT(DISTINCT U_InsuranceProduct) = 1
),
ip_strapi AS (
  SELECT i.human_id AS OrderItem, ANY_VALUE(RTRIM(SUBSTR(TRIM(REGEXP_REPLACE(TRIM(p.name), r'^\([^)]*\)\s*', '')), 1, 30))) AS ip
  FROM `pacific-plating-282708.careos.careos_order_items` i
  JOIN `pacific-plating-282708.careos.rf_strapi_prod_plans` p
    ON p.id = SAFE_CAST(REGEXP_EXTRACT(i.package, r'/packages/(\d+)_') AS INT64)
  WHERE i.human_id IN (SELECT OrderItem FROM base)
    AND NULLIF(TRIM(REGEXP_REPLACE(TRIM(p.name), r'^\([^)]*\)\s*', '')), '') IS NOT NULL
  GROUP BY i.human_id
  HAVING COUNT(DISTINCT RTRIM(SUBSTR(TRIM(REGEXP_REPLACE(TRIM(p.name), r'^\([^)]*\)\s*', '')), 1, 30))) = 1
)
SELECT base.* REPLACE (
  CASE
    WHEN base.InsuranceGroup = 'Motor'
      THEN IF(UPPER(TRIM(base.InsuranceProduct)) = 'MOTORBIKE', 'MotorBike', 'Motor')
    ELSE COALESCE(ip_sap.ip, ip_strapi.ip, base.InsuranceProduct)
  END AS InsuranceProduct
)
FROM base
LEFT JOIN ip_sap USING (OrderItem)
LEFT JOIN ip_strapi USING (OrderItem)
) WHERE OrderItem IN (SELECT order_item FROM `pacific-plating-282708.sap_integration_v3.r2b_batch11_classification` WHERE root_class='A_CANCELLED_CHANGE_NONMOTOR' AND NOT skipped_period)
