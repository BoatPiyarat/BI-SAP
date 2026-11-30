-- W5b post-deploy verification. Metadata counts are also captured with bq show.
SELECT
  run_id,
  status,
  rows_in,
  rows_out,
  started_at,
  ended_at,
  error_message
FROM `pacific-plating-282708.sap_integration_v3.pipeline_run_log`
WHERE step = 'SAP_LEDGER_LOAD'
ORDER BY started_at;

SELECT 'sap_ofpr' AS table_name, CompanyDB, COUNT(*) AS row_count
FROM `pacific-plating-282708.sap_integration_v3.sap_ofpr`
GROUP BY CompanyDB
UNION ALL
SELECT 'sap_ojdt', CompanyDB, COUNT(*)
FROM `pacific-plating-282708.sap_integration_v3.sap_ojdt`
GROUP BY CompanyDB
UNION ALL
SELECT 'sap_jdt1', CompanyDB, COUNT(*)
FROM `pacific-plating-282708.sap_integration_v3.sap_jdt1`
GROUP BY CompanyDB
ORDER BY table_name, CompanyDB;

SELECT table_name, total_rows AS row_count, storage_last_modified_time
FROM `pacific-plating-282708.region-asia-southeast1`.INFORMATION_SCHEMA.TABLE_STORAGE
WHERE table_schema = 'sap_integration_v3'
  AND table_name IN ('sap_ofpr', 'sap_ojdt', 'sap_jdt1')
ORDER BY table_name;
