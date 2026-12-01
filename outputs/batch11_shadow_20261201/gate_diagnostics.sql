SELECT c.root_class,c.order_item,c.period,c.amount_thb,c.charge_date_ict,
  EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_data_engineer.RCL_HEALTH` h WHERE h.OrderItem=c.order_item) in_health,
  EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_view.RCL_NonMotor_process_2_newpayment` v WHERE v.OrderItem=c.order_item) in_newpayment,
  (SELECT STRING_AGG(DISTINCT CONCAT(CAST(v.Period AS STRING),':',v.TransactionStatus,':',IFNULL(v.InvoiceNo,'')),',' ORDER BY CONCAT(CAST(v.Period AS STRING),':',v.TransactionStatus,':',IFNULL(v.InvoiceNo,''))) FROM `pacific-plating-282708.sap_view.RCL_NonMotor_process_2_newpayment` v WHERE v.OrderItem=c.order_item) live_rows
FROM `pacific-plating-282708.sap_integration_v3.r2b_batch11_classification` c
WHERE c.root_class IN ('C_OTHER_LIVE_GATE','E_OTHER')
ORDER BY c.order_item,c.period
