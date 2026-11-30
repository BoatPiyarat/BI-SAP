SELECT 'RCB_MOTOR' route,OrderID,OrderItem,TransactionStatus,Period,TotalPeriods,CAST(ActualReceived AS STRING) ActualReceived,PaymentDate
FROM `pacific-plating-282708.sap_view.RCB_Motor_process_create` WHERE OrderID IN ('L79187725','L79311844')
UNION ALL
SELECT 'RCL_NONMOTOR',OrderID,OrderItem,TransactionStatus,Period,TotalPeriods,CAST(ActualReceived AS STRING),PaymentDate
FROM `pacific-plating-282708.sap_view.RCL_NonMotor_process_1_create` WHERE OrderID='L79850962'
ORDER BY route,OrderItem,Period;
