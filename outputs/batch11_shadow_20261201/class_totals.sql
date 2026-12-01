SELECT root_class,route,COUNT(*) charges,COUNT(DISTINCT order_item) items,ROUND(SUM(amount_thb),2) thb
FROM `pacific-plating-282708.sap_integration_v3.r2b_batch11_classification`
GROUP BY 1,2 ORDER BY 1,2
