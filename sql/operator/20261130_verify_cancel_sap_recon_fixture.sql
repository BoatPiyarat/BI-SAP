-- Customer-free state-machine fixture.
CREATE TEMP TABLE got AS WITH fx AS (
  SELECT 'fully_reversed' id,[1,2] paid,[1,2] cancelled,FALSE has_error,'CANCELLED_IN_SAP' want UNION ALL
  SELECT 'partial',[1,2],[1],FALSE,'PARTIALLY_CANCELLED' UNION ALL
  SELECT 'rejected',[1],CAST([] AS ARRAY<INT64>),TRUE,'CANCEL_REJECTED' UNION ALL
  SELECT 'active',[1],CAST([] AS ARRAY<INT64>),FALSE,'ACTIVE_IN_SAP'
)
 SELECT *,CASE WHEN (SELECT COUNT(*) FROM UNNEST(paid) p WHERE p IN UNNEST(cancelled))=ARRAY_LENGTH(paid) THEN 'CANCELLED_IN_SAP'
  WHEN ARRAY_LENGTH(cancelled)>0 THEN 'PARTIALLY_CANCELLED' WHEN has_error THEN 'CANCEL_REJECTED' ELSE 'ACTIVE_IN_SAP' END actual FROM fx;
SELECT * FROM got;
ASSERT (SELECT COUNTIF(actual!=want) FROM got)=0 AS 'cancel fixture failed';


-- Flow must be a function of CareOS replacement evidence only. In particular, a voluntary-item
-- suffix and SAP C# evidence do not turn a plain cancellation into a change-order cancellation.
CREATE TEMP TABLE flow_got AS WITH fx AS (
  SELECT 'plain_v1_with_sap_cancel' id,FALSE has_replacement,FALSE replacement_paid_by_credit_shell,TRUE has_sap_cancel,'PLAIN_CANCEL' want UNION ALL
  SELECT 'change_without_sap_cancel',TRUE,FALSE,FALSE,'CHANGE_ORDER_CANCEL' UNION ALL
  SELECT 'credit_shell_without_sap_cancel',TRUE,TRUE,FALSE,'CREDIT_SHELL_REPLACEMENT'
)
SELECT *,CASE WHEN replacement_paid_by_credit_shell THEN 'CREDIT_SHELL_REPLACEMENT'
  WHEN has_replacement THEN 'CHANGE_ORDER_CANCEL' ELSE 'PLAIN_CANCEL' END actual FROM fx;
SELECT * FROM flow_got;
ASSERT (SELECT COUNTIF(actual!=want) FROM flow_got)=0 AS 'CareOS-only cancel flow fixture failed';
