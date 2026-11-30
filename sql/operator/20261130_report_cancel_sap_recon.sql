SELECT * FROM `pacific-plating-282708.sap_integration_v3.recon_cancel_sap_summary`
ORDER BY cancel_month,flow,sap_cancel_state;

SELECT order_item,sap_cancel_state,flags,import_error_class,sap_cancel_docentries,superseding_order_item
FROM `pacific-plating-282708.sap_integration_v3.recon_cancel_sap_state`
WHERE STARTS_WITH(order_item,'L80445817-1') OR STARTS_WITH(order_item,'L79536764') OR STARTS_WITH(order_item,'L80264515-V1') OR STARTS_WITH(order_item,'L79890647')
ORDER BY order_item;
