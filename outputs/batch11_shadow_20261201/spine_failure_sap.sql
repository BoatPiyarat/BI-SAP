WITH items AS (SELECT order_item FROM `pacific-plating-282708.sap_integration_v3.r2b_batch10_validation` WHERE disposition='BLOCKED_SPINE_GATE'),
s AS (SELECT U_OrderItem order_item,U_Period period,TotalPeriods total_periods,TransactionStatus,DocEntry
 FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` WHERE U_OrderItem IN (SELECT order_item FROM items) AND NOT STARTS_WITH(IFNULL(U_OrderID,''),'C#')),
a AS (SELECT order_item,MAX(total_periods) max_total,STRING_AGG(DISTINCT CAST(total_periods AS STRING),',' ORDER BY CAST(total_periods AS STRING)) variants,COUNT(DISTINCT period) periods,
 STRING_AGG(IF(doc_count>1,CONCAT(CAST(period AS STRING),'=',CAST(doc_count AS STRING)),NULL),',' ORDER BY period) duplicate_periods
 FROM (SELECT order_item,period,ANY_VALUE(total_periods) total_periods,COUNT(*) doc_count FROM s GROUP BY 1,2) GROUP BY order_item)
SELECT i.order_item,IFNULL(a.variants,'') totalperiod_variants,IFNULL(a.periods,0) periods_present,IFNULL(a.max_total,0) max_totalperiods,IFNULL(a.duplicate_periods,'') duplicate_periods,
 CASE WHEN a.order_item IS NULL THEN 'NO_NONCANCELLED_SAP_ROWS'
      WHEN ARRAY_LENGTH(SPLIT(a.variants,','))>1 THEN 'TOTALPERIODS_VARIANTS'
      WHEN a.periods<a.max_total THEN 'MISSING_PERIOD'
      WHEN NULLIF(a.duplicate_periods,'') IS NOT NULL THEN 'MULTIPLE_SAP_DOCS_PER_PERIOD'
      ELSE 'SOURCE_INTERNAL_GATE_NO_OUTPUT' END failed_condition
FROM items i LEFT JOIN a USING(order_item) ORDER BY i.order_item


