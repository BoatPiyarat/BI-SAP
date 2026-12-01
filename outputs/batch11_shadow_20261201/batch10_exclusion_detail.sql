WITH p AS (
 SELECT OrderItem,COUNT(*) payload_rows,COUNT(DISTINCT Period) payload_periods,
  STRING_AGG(DISTINCT CAST(TotalPeriods AS STRING),',' ORDER BY CAST(TotalPeriods AS STRING)) total_period_variants,
  MIN(Period) min_period,MAX(Period) max_period,
  COUNTIF(LOWER(TransactionStatus)='paid' AND (NULLIF(TRIM(IFNULL(InvoiceNo,'')),'') IS NULL OR NULLIF(TRIM(IFNULL(PaymentDate,'')),'') IS NULL OR NULLIF(TRIM(IFNULL(PaymentChannel,'')),'') IS NULL)) malformed_paid,
  COUNTIF(LOWER(TransactionStatus)='paid' AND LOWER(IFNULL(PaymentChannel,'')) LIKE '%credit shell%') credit_shell_paid,
  STRING_AGG(CONCAT(CAST(Period AS STRING),':',TransactionStatus,':',IFNULL(InvoiceNo,''),':',IFNULL(PaymentDate,'')),',' ORDER BY Period) rows_summary
 FROM `pacific-plating-282708.sap_integration_v3.r2b_batch10_payload` GROUP BY OrderItem
)
SELECT v.*,IFNULL(p.total_period_variants,'') total_period_variants,IFNULL(p.malformed_paid,0) malformed_paid,IFNULL(p.credit_shell_paid,0) credit_shell_paid,IFNULL(p.rows_summary,'') rows_summary
FROM `pacific-plating-282708.sap_integration_v3.r2b_batch10_validation` v LEFT JOIN p ON p.OrderItem=v.order_item
WHERE v.disposition!='INCLUDED' ORDER BY v.order_item
