WITH p AS (
 SELECT * FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot` WHERE snapshot_id='R2B-20261130-PARTIAL-V3'
), m AS (
 SELECT U_OrderItem,U_Period,U_InvoiceNo,PaymentDate,U_ActualReceived,TransactionStatus FROM `pacific-plating-282708.sap_integration_v3.sap_mirror_state`
)
SELECT 'new_posting_month' proof,p.disposition,FORMAT_DATE('%m/%Y',SAFE.PARSE_DATE('%d%m%Y',p.PaymentDate)) bucket,COUNT(*) row_count,
 CAST(NULL AS INT64) invoice_diffs,CAST(NULL AS INT64) payment_date_diffs,CAST(NULL AS INT64) actual_received_diffs
FROM p WHERE p.real_charge_date IS NOT NULL GROUP BY p.disposition,bucket
UNION ALL
SELECT 'mirrored_diff',p.disposition,'SAP_PAID',COUNT(*),
 COUNTIF(p.InvoiceNo IS DISTINCT FROM m.U_InvoiceNo),COUNTIF(p.PaymentDate IS DISTINCT FROM m.PaymentDate),COUNTIF(p.ActualReceived IS DISTINCT FROM m.U_ActualReceived)
FROM p JOIN m ON m.U_OrderItem=p.OrderItem AND m.U_Period=p.Period AND m.TransactionStatus='Paid' GROUP BY p.disposition
ORDER BY proof,disposition,bucket;
