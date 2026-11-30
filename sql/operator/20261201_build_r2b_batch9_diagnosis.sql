CREATE TABLE `pacific-plating-282708.sap_integration_v3.r2b_batch9_diagnosis_20261201`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
WITH sap AS (
  SELECT s.*,
    COUNT(*) OVER(PARTITION BY s.U_OrderItem,s.U_Period) docs_per_period
  FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` s
  WHERE NOT STARTS_WITH(IFNULL(s.U_OrderID,''),'C#')
    AND s.U_OrderItem IN (SELECT order_item
      FROM `pacific-plating-282708.sap_integration_v3.r2b_batch9_target_20261201`)
), item_diag AS (
  SELECT U_OrderItem order_item,
    STRING_AGG(DISTINCT CASE
      WHEN TransactionStatus NOT IN('Paid','Pending') THEN 'STATUS_NOT_PAID_PENDING'
      WHEN PaymentDate!='' AND (LENGTH(PaymentDate)!=8 OR SAFE.PARSE_DATE('%d%m%Y',PaymentDate) IS NULL) THEN 'PAYMENT_DATE_INVALID'
      WHEN U_PolicyNo IS NOT NULL AND LENGTH(U_PolicyNo)>50 THEN 'POLICYNO_TOO_LONG'
      WHEN CompanyDB IS NULL OR TRIM(CompanyDB)='' OR UPPER(TRIM(CompanyDB))='NULL' THEN 'COMPANYDB_BLANK'
      WHEN U_OrderID IS NULL OR TRIM(U_OrderID)='' OR UPPER(TRIM(U_OrderID))='NULL' THEN 'ORDERID_BLANK'
      WHEN U_OrderItem IS NULL OR TRIM(U_OrderItem)='' THEN 'ORDERITEM_BLANK'
      WHEN U_InsuredID IS NULL OR TRIM(U_InsuredID)='' THEN 'INSUREDID_BLANK'
      WHEN U_FirstName IS NULL OR TRIM(U_FirstName)='' THEN 'FIRSTNAME_BLANK'
      WHEN U_InsurerCode IS NULL OR TRIM(U_InsurerCode)='' THEN 'INSURERCODE_BLANK'
      WHEN U_InsuranceGroup IS NULL OR TRIM(U_InsuranceGroup)='' THEN 'INSURANCEGROUP_BLANK'
      WHEN U_InsuranceProduct IS NULL OR TRIM(U_InsuranceProduct)='' THEN 'INSURANCEPRODUCT_BLANK'
      WHEN U_ProductType IS NULL OR TRIM(U_ProductType)='' THEN 'PRODUCTTYPE_BLANK'
      WHEN U_PolicyType IS NULL OR TRIM(U_PolicyType)='' THEN 'POLICYTYPE_BLANK'
      WHEN BillingAddress IS NULL OR TRIM(BillingAddress)='' OR UPPER(TRIM(BillingAddress))='NULL' THEN 'BILLINGADDRESS_BLANK'
      END,',') failed_checks,
    STRING_AGG(IF(docs_per_period>1,
      CONCAT(CAST(U_Period AS STRING),'=[',CAST(DocEntry AS STRING),'/',
        TransactionStatus,'/',IFNULL(U_InvoiceNo,''),']'),NULL),';'
      ORDER BY U_Period,DocEntry) multi_documents
  FROM sap GROUP BY U_OrderItem
), represented AS (
  SELECT OrderItem order_item,SAFE_CAST(Period AS INT64) period
  FROM `pacific-plating-282708.sap_integration_v3.r2b_batch9_motor_20261201`
  WHERE row_role='NEW_POSTING'
  UNION ALL
  SELECT OrderItem,SAFE_CAST(Period AS INT64)
  FROM `pacific-plating-282708.sap_integration_v3.r2b_batch9_nonmotor_source_20261201`
  WHERE row_role='NEW_POSTING'
)
SELECT t.order_item,t.period,t.amount_thb,t.charge_date_ict,t.route,
  h.hold_code,d.failed_checks,d.multi_documents,
  CASE WHEN r.order_item IS NULL THEN 'BLOCKED'
    WHEN EXISTS(SELECT 1
      FROM `pacific-plating-282708.sap_integration_v3.r2b_batch9_target_20261201` earlier
      WHERE earlier.order_item=t.order_item AND earlier.period<t.period)
      THEN 'NEEDS_EARLIER_PERIOD_FIRST'
    ELSE 'SENDABLE_NOW' END classification,
  CASE WHEN r.order_item IS NULL THEN 'LIVE_PRODUCER_COMPLETE_SPINE_NOT_REPRODUCIBLE'
    ELSE NULL END blocker
FROM `pacific-plating-282708.sap_integration_v3.r2b_batch9_target_20261201` t
LEFT JOIN represented r USING(order_item,period)
LEFT JOIN item_diag d USING(order_item)
LEFT JOIN `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_hold` h
  ON h.snapshot_id='R2B-20261130-BATCH2-V1'
  AND h.order_item=t.order_item AND h.charge_id=t.charge_id;

ASSERT (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.r2b_batch9_diagnosis_20261201`)=69
 AS 'Diagnosis must conserve 69 targets';
