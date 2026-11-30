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
