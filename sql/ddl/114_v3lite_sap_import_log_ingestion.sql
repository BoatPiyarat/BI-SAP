-- W4: four-level interface evidence over the existing DDL 064 import-result tables.
CREATE OR REPLACE VIEW `pacific-plating-282708.sap_integration_v3.vw_interface_row_evidence` AS
WITH sent AS (
  SELECT file_name,order_item,period,MAX(exported_at) AS sent_at,
    ARRAY_AGG(export_run_id ORDER BY exported_at DESC LIMIT 1)[SAFE_OFFSET(0)] AS export_run_id
  FROM `pacific-plating-282708.sap_integration_v3.export_archive`
  WHERE delivery_status IN ('DELIVERED','PICKED_UP','ACKNOWLEDGED','PARTIAL_REJECT','REJECTED')
  GROUP BY file_name,order_item,period
), received AS (
  SELECT file_name,log_id,status,email_date
  FROM `pacific-plating-282708.sap_integration_v3.sap_import_result_header_v3`
  QUALIFY ROW_NUMBER() OVER (PARTITION BY file_name ORDER BY email_date DESC,log_id DESC)=1
), errors AS (
  SELECT log_id,order_item,period,COUNT(*) AS error_count
  FROM `pacific-plating-282708.sap_integration_v3.sap_import_error_detail_v3`
  WHERE error_class='ROW_LEVEL' GROUP BY log_id,order_item,period
), mirror AS (
  SELECT U_OrderItem AS order_item,SAFE_CAST(U_Period AS INT64) AS period,DocEntry,
    ROW_NUMBER() OVER (PARTITION BY U_OrderItem,SAFE_CAST(U_Period AS INT64)
      ORDER BY UpdateDate DESC,UpdateTime DESC,DocEntry DESC) AS row_rank
  FROM `pacific-plating-282708.sap_integration_v3.sap_mirror_doc`
), evidence AS (
  SELECT s.file_name,s.order_item,s.period,s.export_run_id,s.sent_at,
    r.log_id,r.status AS import_status,r.email_date AS received_at,
    IFNULL(e.error_count,0) AS error_count,m.DocEntry,j.LedgerCompanyDB,j.TransId,j.Line_ID,
    j.candidate_count
  FROM sent s LEFT JOIN received r USING(file_name)
  LEFT JOIN errors e ON e.log_id=r.log_id AND e.order_item=s.order_item AND e.period=s.period
  LEFT JOIN mirror m ON m.order_item=s.order_item AND m.period=s.period AND m.row_rank=1
  LEFT JOIN `pacific-plating-282708.sap_integration_v3.vw_insurance_row_je_link` j ON j.DocEntry=m.DocEntry
)
SELECT *,TRUE AS sent,log_id IS NOT NULL AS received,
  log_id IS NOT NULL AND error_count=0 AS row_passed,
  log_id IS NOT NULL AND error_count=0 AND DocEntry IS NOT NULL AND TransId IS NOT NULL AS posted,
  CASE WHEN log_id IS NULL THEN 'SENT' WHEN error_count>0 THEN 'RECEIVED_ROW_REJECTED'
    WHEN DocEntry IS NULL OR TransId IS NULL THEN 'ROW_PASSED_PENDING_POSTED' ELSE 'POSTED' END AS evidence_level
FROM evidence;
