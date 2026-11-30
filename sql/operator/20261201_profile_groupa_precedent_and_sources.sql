-- Read-only profile used to design Group A recovery. Run only through bq_safe_query.sh.
WITH sap AS (
  SELECT DocEntry,U_OrderID AS order_id,U_OrderItem AS order_item,SAFE_CAST(U_Period AS INT64) period,
    U_InvoiceNo AS invoice_no,U_ActualReceived AS actual_received,ExpectedReceived,TotalPeriods,
    TransactionStatus,U_PaymentStatus AS PaymentStatus,PaymentMethod,PaymentChannel,RefOrder,BatchRunDate,PaymentDate,
    U_InsuranceGroup AS InsuranceGroup,U_InsuranceType AS InsuranceType,U_ProductType AS ProductType,GrossPremium AS gross_premium,
    VAT,StampDuty,TotalPremium,ROW_NUMBER() OVER(
      PARTITION BY U_OrderItem,SAFE_CAST(U_Period AS INT64)
      ORDER BY SAFE.PARSE_DATE('%d%m%Y',BatchRunDate),DocEntry) AS doc_seq,
    COUNT(*) OVER(PARTITION BY U_OrderItem,SAFE_CAST(U_Period AS INT64)) AS doc_count
  FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL`
  WHERE TransactionStatus='Paid' AND NOT STARTS_WITH(IFNULL(U_OrderID,''),'C#')
    AND NULLIF(TRIM(U_InvoiceNo),'') IS NOT NULL
), multi AS (
  SELECT * FROM sap WHERE doc_count>=2
), second_docs AS (
  SELECT *,CASE WHEN TotalPeriods>1 THEN 'RCL' ELSE 'RCB' END flow,
    CASE WHEN UPPER(IFNULL(InsuranceGroup,''))='MOTOR' THEN 'MOTOR' ELSE 'NONMOTOR' END motor_group,
    CASE WHEN UPPER(IFNULL(PaymentChannel,'')) LIKE '%CREDIT SHELL%' OR UPPER(IFNULL(PaymentMethod,'')) LIKE '%CREDIT SHELL%' THEN 'CREDIT_SHELL' ELSE 'GATEWAY' END payment_route
  FROM multi WHERE doc_seq>=2
)
SELECT 'PRECEDENT' section,flow,motor_group,payment_route,
  FORMAT_DATE('%Y-%m',SAFE.PARSE_DATE('%d%m%Y',BatchRunDate)) month,
  COUNT(*) row_count,COUNT(DISTINCT order_item) item_count,
  SUM(actual_received) amount_thb,
  ARRAY_AGG(STRUCT(order_id,order_item,period,DocEntry,invoice_no,actual_received,ExpectedReceived,
    TotalPeriods,TransactionStatus,PaymentStatus,PaymentMethod,PaymentChannel,RefOrder,BatchRunDate,
    PaymentDate,gross_premium,VAT,StampDuty,TotalPremium) ORDER BY DocEntry LIMIT 5) examples
FROM second_docs GROUP BY flow,motor_group,payment_route,month
ORDER BY flow,motor_group,payment_route,month;
