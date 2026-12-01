SELECT OrderItem,Period,TotalPeriods,TransactionStatus,InvoiceNo,ActualReceived,PaymentDate,PaymentChannel,PolicyNo,LENGTH(TRIM(IFNULL(BillingAddress,''))) billing_len
FROM `pacific-plating-282708.sap_integration_v3.r2b_batch11_nonmotor_payload`
ORDER BY OrderItem,Period
