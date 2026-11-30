-- R2-B partial recovery: immutable exact reviewed-view rows plus item-level gate holds.
CREATE TABLE IF NOT EXISTS `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot` (
  snapshot_id STRING NOT NULL, disposition STRING NOT NULL, route STRING NOT NULL,
  charge_id STRING NOT NULL, source_amount_thb NUMERIC NOT NULL,
  CompanyDB STRING,OrderID STRING,OrderItem STRING,InvoiceNo STRING,OrderDate STRING,InsuredID STRING,
  Title STRING,FirstName STRING,LastName STRING,InsurerCode STRING,InsuranceGroup STRING,
  InsuranceType STRING,InsuranceProduct STRING,ProductType STRING,PolicyType STRING,Endorse STRING,
  PolicyDate STRING,PolicyNo STRING,EndorsementNo STRING,ChassisNo STRING,LicensePlate STRING,
  GrossPremium FLOAT64,StampDuty FLOAT64,VAT FLOAT64,TotalPremium FLOAT64,WHT FLOAT64,TotalEIR FLOAT64,
  TotalSBT FLOAT64,ProcessingFee FLOAT64,ProcessingFeeVat FLOAT64,ShippingFee FLOAT64,
  ShippingFeeVat FLOAT64,TotalAmount FLOAT64,Discount FLOAT64,TransactionStatus STRING,
  SubmissionStatus STRING,ApprovalStatus STRING,PaymentStatus STRING,ExpectedReceived FLOAT64,
  ActualReceived FLOAT64,InterestThisPeriod FLOAT64,PrincipleThisPeriod FLOAT64,
  InterestEIRThisPeriod FLOAT64,PrincipleEIRThisPeriod FLOAT64,PaymentDate STRING,Period INT64,
  TotalPeriods INT64,PendingPayment FLOAT64,PaymentMethod STRING,PaymentChannel STRING,
  ExpectedDate STRING,RefOrder STRING,RefundAmountBeforeFee FLOAT64,RefundAmountAfterFee FLOAT64,
  BillingAddress STRING,BatchRunDate STRING,payload_hash STRING NOT NULL,built_at TIMESTAMP NOT NULL
) CLUSTER BY snapshot_id,disposition,route,OrderItem;

ALTER TABLE `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot`
ADD COLUMN IF NOT EXISTS real_charge_date DATE OPTIONS(description='Audit only: real CarePay charge date for a newly posted period; excluded from the 56-column CSV');

CREATE TABLE IF NOT EXISTS `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_hold` (
  snapshot_id STRING NOT NULL,disposition STRING NOT NULL,route STRING NOT NULL,
  charge_id STRING NOT NULL,order_item STRING NOT NULL,source_amount_thb NUMERIC NOT NULL,
  hold_code STRING NOT NULL,hold_reason STRING NOT NULL,detected_at TIMESTAMP NOT NULL
) CLUSTER BY snapshot_id,disposition,route,order_item;
