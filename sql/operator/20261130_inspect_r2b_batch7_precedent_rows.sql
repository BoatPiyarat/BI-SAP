-- Exact accepted C# row-shape comparison; read-only.
SELECT U_OrderItem,DocEntry,U_OrderID,U_InvoiceNo,TransactionStatus,U_SubmissionStatus,
  U_ApprovalStatus,U_PaymentStatus,ExpectedReceived,U_ActualReceived,PaymentDate,U_Period,
  TotalPeriods,PendingPayment,PaymentMethod,PaymentChannel,ExpectedDate,RefOrder,
  RefundAmountBeforeFee,RefundAmountAfterFee,U_InsurerCode,BatchRunDate
FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL`
WHERE U_OrderItem IN ('L79157509-1','L79416865-1')
  AND STARTS_WITH(IFNULL(U_OrderID,''),'C#')
ORDER BY U_OrderItem,SAFE_CAST(U_Period AS INT64),DocEntry;

SELECT OrderItem,Period,TransactionStatus,SubmissionStatus,ApprovalStatus,PaymentStatus,
  InvoiceNo,ExpectedReceived,ActualReceived,PaymentDate,PendingPayment,PaymentMethod,
  PaymentChannel,ExpectedDate,RefOrder,RefundAmountBeforeFee,RefundAmountAfterFee,
  InsurerCode,BatchRunDate
FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot`
WHERE snapshot_id='R2B-20261130-PARTIAL-V3'
  AND disposition='CANCEL_WAITING_ON_PAID'
  AND OrderItem IN ('L78532486-1','L79536764-1','L79603084-1','L79865548-1','L79996868-1')
ORDER BY OrderItem,Period;
