-- Canonical proof for the immutable Batch 7 cancel-after-Paid snapshot.
DECLARE sid STRING DEFAULT 'R2B-20261130-BATCH7-CANCEL-AFTER-PAID-V1';
DECLARE source_sid STRING DEFAULT 'R2B-20261130-PARTIAL-V3';
CREATE TEMP TABLE p AS SELECT * FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot` WHERE snapshot_id=sid;
CREATE TEMP TABLE src AS SELECT * FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot` WHERE snapshot_id=source_sid AND disposition='CANCEL_WAITING_ON_PAID';

ASSERT (SELECT COUNT(*) FROM p)=50 AND (SELECT COUNT(DISTINCT OrderItem) FROM p)=5 AS '50 rows / five items';
ASSERT NOT EXISTS(SELECT 1 FROM p GROUP BY OrderItem,Period HAVING COUNT(*)!=1) AS 'unique item/period';
ASSERT NOT EXISTS(SELECT 1 FROM p GROUP BY OrderItem HAVING COUNT(*)!=MAX(TotalPeriods) OR MIN(Period)!=1 OR MAX(Period)!=MAX(TotalPeriods)) AS 'complete spine';
ASSERT NOT EXISTS(SELECT 1 FROM p JOIN `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` s ON s.U_OrderItem=p.OrderItem AND STARTS_WITH(IFNULL(s.U_OrderID,''),'C#')) AS 'zero existing C#';
ASSERT NOT EXISTS(
  SELECT 1 FROM p JOIN src s USING(OrderItem,Period)
  WHERE TO_JSON_STRING(STRUCT(
    p.CompanyDB,p.OrderItem,p.InvoiceNo,p.OrderDate,p.InsuredID,p.Title,p.FirstName,p.LastName,
    p.InsurerCode,p.InsuranceGroup,p.InsuranceType,p.InsuranceProduct,p.ProductType,p.PolicyType,
    p.Endorse,p.PolicyDate,p.PolicyNo,p.EndorsementNo,p.ChassisNo,p.LicensePlate,p.GrossPremium,
    p.StampDuty,p.VAT,p.TotalPremium,p.WHT,p.TotalEIR,p.TotalSBT,p.ProcessingFee,p.ProcessingFeeVat,
    p.ShippingFee,p.ShippingFeeVat,p.TotalAmount,p.Discount,p.SubmissionStatus,p.ApprovalStatus,
    p.PaymentStatus,p.ExpectedReceived,p.ActualReceived,p.InterestThisPeriod,p.PrincipleThisPeriod,
    p.InterestEIRThisPeriod,p.PrincipleEIRThisPeriod,p.PaymentDate,p.Period,p.TotalPeriods,
    p.PendingPayment,p.PaymentMethod,p.PaymentChannel,p.ExpectedDate,p.RefOrder,
    p.RefundAmountBeforeFee,p.RefundAmountAfterFee,p.BillingAddress,p.real_charge_date
  )) != TO_JSON_STRING(STRUCT(
    s.CompanyDB,s.OrderItem,s.InvoiceNo,s.OrderDate,s.InsuredID,s.Title,s.FirstName,s.LastName,
    s.InsurerCode,s.InsuranceGroup,s.InsuranceType,s.InsuranceProduct,s.ProductType,s.PolicyType,
    s.Endorse,s.PolicyDate,s.PolicyNo,s.EndorsementNo,s.ChassisNo,s.LicensePlate,s.GrossPremium,
    s.StampDuty,s.VAT,s.TotalPremium,s.WHT,s.TotalEIR,s.TotalSBT,s.ProcessingFee,s.ProcessingFeeVat,
    s.ShippingFee,s.ShippingFeeVat,s.TotalAmount,s.Discount,s.SubmissionStatus,s.ApprovalStatus,
    s.PaymentStatus,s.ExpectedReceived,s.ActualReceived,s.InterestThisPeriod,s.PrincipleThisPeriod,
    s.InterestEIRThisPeriod,s.PrincipleEIRThisPeriod,s.PaymentDate,s.Period,s.TotalPeriods,
    s.PendingPayment,s.PaymentMethod,s.PaymentChannel,s.ExpectedDate,s.RefOrder,
    s.RefundAmountBeforeFee,s.RefundAmountAfterFee,s.BillingAddress,s.real_charge_date
  ))
) AS 'Every non-cancel field must equal the Paid-file row';
ASSERT NOT EXISTS(
  SELECT 1 FROM p JOIN src USING(OrderItem,Period)
  JOIN `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` sap
    ON sap.U_OrderItem=p.OrderItem AND SAFE_CAST(sap.U_Period AS INT64)=p.Period
  WHERE src.TransactionStatus='Paid' AND src.real_charge_date IS NULL
    AND (p.InvoiceNo IS DISTINCT FROM sap.U_InvoiceNo OR p.PaymentDate IS DISTINCT FROM IFNULL(sap.PaymentDate,'')
      OR p.ActualReceived IS DISTINCT FROM sap.U_ActualReceived)
) AS 'All pre-existing Paid payment fields mirror SAP';
ASSERT NOT EXISTS(
  SELECT 1 FROM p JOIN src USING(OrderItem,Period)
  WHERE src.real_charge_date IS NOT NULL AND (p.InvoiceNo IS DISTINCT FROM src.InvoiceNo
    OR p.PaymentDate!='01112026' OR p.ActualReceived IS DISTINCT FROM src.ActualReceived)
) AS 'Five dependent Paid rows match the uploaded Paid file';

SELECT COUNT(*) row_count,COUNT(DISTINCT OrderItem) item_count,
  COUNTIF(p.real_charge_date IS NOT NULL) dependent_paid_rows,
  ROUND(SUM(IF(src.TransactionStatus='Paid',p.ActualReceived,0)),2) thb_reversed,
  COUNTIF(p.InvoiceNo IS DISTINCT FROM src.InvoiceNo) paid_file_invoice_diffs,
  COUNTIF(p.PaymentDate IS DISTINCT FROM src.PaymentDate) paid_file_payment_date_diffs,
  COUNTIF(p.ActualReceived IS DISTINCT FROM src.ActualReceived) paid_file_actual_received_diffs
FROM p JOIN src USING(OrderItem,Period);

SELECT OrderItem,COUNT(*) row_count,MAX(p.TotalPeriods) total_periods,
  COUNTIF(p.real_charge_date IS NOT NULL) dependent_paid_rows,
  ROUND(SUM(IF(src.TransactionStatus='Paid',p.ActualReceived,0)),2) thb_reversed
FROM p JOIN src USING(OrderItem,Period) GROUP BY OrderItem ORDER BY OrderItem;
