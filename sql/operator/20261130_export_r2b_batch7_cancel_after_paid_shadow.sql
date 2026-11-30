DECLARE sid STRING DEFAULT 'R2B-20261130-BATCH7-CANCEL-AFTER-PAID-V1';
EXPORT DATA OPTIONS(
  uri='gs://rcb-bronze-zone/SAP/recovery_shadow/20261130/INSURANCE_RCL_03_RCL_NONMOTOR_CANCEL_RECOVERY_R2B_BATCH7_CANCEL_AFTER_PAID_20261130_*.csv',
  format='CSV',header=true,overwrite=true
) AS
SELECT CompanyDB,OrderID,OrderItem,InvoiceNo,OrderDate,InsuredID,Title,FirstName,LastName,
  InsurerCode,InsuranceGroup,InsuranceType,InsuranceProduct,ProductType,PolicyType,Endorse,
  PolicyDate,PolicyNo,EndorsementNo,ChassisNo,LicensePlate,GrossPremium,StampDuty,VAT,
  TotalPremium,WHT,TotalEIR,TotalSBT,ProcessingFee,ProcessingFeeVat,ShippingFee,
  ShippingFeeVat,TotalAmount,Discount,TransactionStatus,SubmissionStatus,ApprovalStatus,
  PaymentStatus,ExpectedReceived,ActualReceived,InterestThisPeriod,PrincipleThisPeriod,
  InterestEIRThisPeriod,PrincipleEIRThisPeriod,PaymentDate,Period,TotalPeriods,PendingPayment,
  PaymentMethod,PaymentChannel,ExpectedDate,RefOrder,RefundAmountBeforeFee,
  RefundAmountAfterFee,BillingAddress,BatchRunDate
FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot`
WHERE snapshot_id=sid
ORDER BY OrderItem,Period;
