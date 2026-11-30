SELECT 'RCB_MOTOR' route,COUNT(*) row_count,COUNT(DISTINCT OrderID) orders,COUNT(DISTINCT OrderItem) items,
 ROUND(SUM(SAFE_CAST(ActualReceived AS FLOAT64)),2) actual_thb,COUNTIF(NOT REGEXP_CONTAINS(OrderID,r'^L')) bad_order_id,
 COUNTIF(LENGTH(PolicyNo)>50) long_policy,COUNTIF(TransactionStatus NOT IN ('Paid','Pending')) bad_status,
 COUNTIF(TransactionStatus='Paid') paid_row_count,COUNTIF(TransactionStatus='Pending') pending_row_count
FROM `pacific-plating-282708.sap_view.RCB_Motor_process_create` WHERE OrderID IN ('L79187725','L79311844')
UNION ALL
SELECT 'RCL_NONMOTOR',COUNT(*),COUNT(DISTINCT OrderID),COUNT(DISTINCT OrderItem),ROUND(SUM(SAFE_CAST(ActualReceived AS FLOAT64)),2),
 COUNTIF(NOT REGEXP_CONTAINS(OrderID,r'^L')),COUNTIF(LENGTH(PolicyNo)>50),COUNTIF(TransactionStatus NOT IN ('Paid','Pending')),
 COUNTIF(TransactionStatus='Paid'),COUNTIF(TransactionStatus='Pending')
FROM `pacific-plating-282708.sap_view.RCL_NonMotor_process_1_create` WHERE OrderID='L79850962';
