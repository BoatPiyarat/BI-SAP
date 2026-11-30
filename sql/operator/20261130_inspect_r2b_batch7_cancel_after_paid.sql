-- Read-only source/precedent inspection for R2B Batch 7.
DECLARE items ARRAY<STRING> DEFAULT [
  'L78532486-1','L79536764-1','L79603084-1','L79865548-1','L79996868-1'
];

SELECT 'CAREOS_RECON' section, r.order_id, r.order_item, CAST(r.cancel_date_ict AS STRING) detail_1,
  r.cancel_basis detail_2, r.flow detail_3, CAST(r.total_periods AS STRING) detail_4,
  ARRAY_TO_STRING(r.flags, ',') detail_5
FROM `pacific-plating-282708.sap_integration_v3.recon_cancel_sap_state` r
WHERE r.order_item IN UNNEST(items)
ORDER BY r.order_item;

SELECT 'PAID_SOURCE' section, p.OrderItem, CAST(p.Period AS STRING) period,
  p.TransactionStatus, p.InvoiceNo, p.PaymentDate, CAST(p.ActualReceived AS STRING) actual_received,
  CAST(p.TotalPeriods AS STRING) total_periods, p.InsuranceType, p.InsuranceProduct,
  p.PaymentChannel, p.RefOrder
FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot` p
WHERE p.snapshot_id='R2B-20261130-PARTIAL-V3'
  AND p.disposition='CANCEL_WAITING_ON_PAID' AND p.OrderItem IN UNNEST(items)
ORDER BY p.OrderItem,p.Period;

SELECT 'SAP_CURRENT' section, s.U_OrderItem, CAST(s.U_Period AS STRING) period,
  s.TransactionStatus, s.U_InvoiceNo, s.PaymentDate, CAST(s.U_ActualReceived AS STRING) actual_received,
  CAST(s.TotalPeriods AS STRING) total_periods, CAST(s.DocEntry AS STRING) docentry,
  s.U_OrderID, s.U_InsuranceType, s.U_InsuranceProduct, s.PaymentChannel, s.RefOrder
FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` s
WHERE s.U_OrderItem IN UNNEST(items)
ORDER BY s.U_OrderItem,SAFE_CAST(s.U_Period AS INT64),s.DocEntry;

SELECT 'PRECEDENT_SUMMARY' section, s.U_OrderItem,
  CAST(MIN(s.DocEntry) AS STRING) first_docentry, CAST(MAX(s.DocEntry) AS STRING) last_docentry,
  CAST(COUNT(*) AS STRING) row_count, CAST(MAX(SAFE_CAST(s.TotalPeriods AS INT64)) AS STRING) total_periods,
  ANY_VALUE(s.TransactionStatus HAVING MAX s.DocEntry) status_text,
  ANY_VALUE(s.U_InsuranceType HAVING MAX s.DocEntry) insurance_type,
  ANY_VALUE(s.U_InsuranceProduct HAVING MAX s.DocEntry) insurance_product,
  ANY_VALUE(s.PaymentChannel HAVING MAX s.DocEntry) payment_channel,
  ANY_VALUE(s.U_InsurerCode HAVING MAX s.DocEntry) insurer_code,
  ANY_VALUE(CAST(s.RefundAmountBeforeFee AS STRING) HAVING MAX s.DocEntry) refund_before,
  ANY_VALUE(CAST(s.RefundAmountAfterFee AS STRING) HAVING MAX s.DocEntry) refund_after,
  ANY_VALUE(s.BatchRunDate HAVING MAX s.DocEntry) batch_run_date
FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` s
WHERE STARTS_WITH(IFNULL(s.U_OrderID,''),'C#')
  AND STARTS_WITH(IFNULL(s.TransactionStatus,''),'Cancelled')
  AND (s.U_OrderItem='L79157509-1' OR
       (s.U_OrderItem LIKE 'L%-1' AND UPPER(IFNULL(s.U_InsuranceGroup,''))!='MOTOR'
        AND STARTS_WITH(IFNULL(s.PaymentChannel,''),'RCL')))
GROUP BY s.U_OrderItem
HAVING COUNT(*)=MAX(SAFE_CAST(s.TotalPeriods AS INT64))
ORDER BY IF(s.U_OrderItem='L79157509-1',0,1),last_docentry DESC
LIMIT 20;
