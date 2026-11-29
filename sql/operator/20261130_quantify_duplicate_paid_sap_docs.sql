-- READ ONLY. W3c duplicate Paid postings, excluding C# reversal-side rows.
WITH paid AS (
  SELECT DocEntry,U_OrderID,U_OrderItem,SAFE_CAST(U_Period AS INT64) period,
    NULLIF(TRIM(U_InvoiceNo),'') invoice_no,CAST(U_ActualReceived AS NUMERIC) actual_received
  FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL`
  WHERE TransactionStatus='Paid' AND DocEntry IS NOT NULL
    AND U_OrderItem IS NOT NULL AND U_Period IS NOT NULL
    AND U_InvoiceNo IS NOT NULL AND TRIM(U_InvoiceNo)!=''
    AND NOT STARTS_WITH(IFNULL(U_OrderID,''),'C#')
), duplicate_groups AS (
  SELECT U_OrderItem,period,invoice_no,COUNT(*) paid_doc_count,
    SUM(actual_received) gross_posted_amount,
    SUM(actual_received)-ANY_VALUE(actual_received) excess_duplicate_amount,
    ARRAY_AGG(DocEntry ORDER BY DocEntry) docentries
  FROM paid GROUP BY U_OrderItem,period,invoice_no
  HAVING COUNT(*)>1 AND COUNT(DISTINCT actual_received)=1
)
SELECT CURRENT_TIMESTAMP() query_timestamp,
  COUNT(*) duplicate_key_count,
  SUM(paid_doc_count) paid_doc_count,
  SUM(paid_doc_count-1) excess_paid_doc_count,
  SUM(gross_posted_amount) gross_posted_amount,
  SUM(excess_duplicate_amount) excess_duplicate_amount
FROM duplicate_groups;
