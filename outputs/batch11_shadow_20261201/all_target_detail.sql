SELECT root_class,route,order_item,period,amount_thb,charge_date_ict,charge_id,order_id,cancelled_change,skipped_period
FROM `pacific-plating-282708.sap_integration_v3.r2b_batch11_classification`
ORDER BY root_class,order_item,period
