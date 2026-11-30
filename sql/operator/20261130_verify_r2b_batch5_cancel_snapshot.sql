
CREATE TEMP TABLE p AS SELECT * FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot` WHERE snapshot_id='R2B-20261130-BATCH5-CANCEL-V1';
CREATE TEMP TABLE h AS SELECT * FROM `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_hold` WHERE snapshot_id='R2B-20261130-BATCH5-CANCEL-V1';
SELECT route,COUNT(*) row_count,COUNT(DISTINCT OrderItem) items,ROUND(SUM(IF(LOWER(TransactionStatus) LIKE 'cancelled%',ActualReceived,0)),2) thb_reversed FROM p GROUP BY route ORDER BY route;
SELECT hold_code,COUNT(*) items,ARRAY_AGG(order_item ORDER BY order_item LIMIT 3) samples FROM h GROUP BY hold_code ORDER BY hold_code;
ASSERT (SELECT COUNT(DISTINCT OrderItem) FROM p)+(SELECT COUNT(*) FROM h)=79 AS '79-item conservation';
ASSERT NOT EXISTS(SELECT 1 FROM p GROUP BY OrderItem,Period HAVING COUNT(*)!=1) AS 'Duplicate item/period';
ASSERT NOT EXISTS(SELECT 1 FROM p GROUP BY OrderItem HAVING COUNT(*)!=MAX(TotalPeriods) OR COUNT(DISTINCT Period)!=MAX(TotalPeriods) OR MIN(Period)!=1 OR MAX(Period)!=MAX(TotalPeriods)) AS 'MUST_END_AT_TOTALPERIOD';
ASSERT NOT EXISTS(SELECT 1 FROM p WHERE NOT STARTS_WITH(OrderID,'C#') OR TransactionStatus NOT IN('Cancelled','Cancelled (Change order / Rejected)') OR LENGTH(BatchRunDate)!=8 OR SAFE.PARSE_DATE('%d%m%Y',BatchRunDate) IS NULL OR (PaymentDate!='' AND SAFE.PARSE_DATE('%d%m%Y',PaymentDate) IS NULL) OR (PolicyNo IS NOT NULL AND LENGTH(PolicyNo)>50)) AS 'Cancel value gate';
ASSERT NOT EXISTS(SELECT 1 FROM p JOIN `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` s ON s.U_OrderItem=p.OrderItem AND STARTS_WITH(IFNULL(s.U_OrderID,''),'C#')) AS 'Existing C# intersection';
SELECT OrderItem,route,OrderID,TransactionStatus,Period,TotalPeriods,InsurerCode,ActualReceived,RefundAmountBeforeFee,RefundAmountAfterFee FROM p ORDER BY OrderItem,Period;
