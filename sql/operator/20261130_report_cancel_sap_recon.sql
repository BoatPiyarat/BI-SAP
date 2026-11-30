SELECT * FROM `pacific-plating-282708.sap_integration_v3.recon_cancel_sap_summary`
ORDER BY cancel_month,flow,sap_cancel_state;

SELECT order_item,sap_cancel_state,flags,import_error_class,sap_cancel_docentries,superseding_order_item
FROM `pacific-plating-282708.sap_integration_v3.recon_cancel_sap_state`
WHERE STARTS_WITH(order_item,'L80445817-1') OR STARTS_WITH(order_item,'L79536764') OR STARTS_WITH(order_item,'L80264515-V1') OR STARTS_WITH(order_item,'L79890647')
ORDER BY order_item;


SELECT flow,sap_cancel_state,COUNT(*) item_count
FROM `pacific-plating-282708.sap_integration_v3.recon_cancel_sap_state`
GROUP BY flow,sap_cancel_state ORDER BY flow,sap_cancel_state;

SELECT * EXCEPT(sample_rank) FROM (
  SELECT order_id,order_item,flow,sap_cancel_state,superseding_order_item,flags,
    ROW_NUMBER() OVER(PARTITION BY flow ORDER BY order_item) sample_rank
  FROM `pacific-plating-282708.sap_integration_v3.recon_cancel_sap_state`
) WHERE sample_rank<=5 ORDER BY flow,order_item;
