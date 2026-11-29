-- W6 read-only verification. Run through scripts/bq_safe_query.sh.
-- The first result records the exact 2026-11-29 failed DTS job and evaluates all four predicates
-- at that run's end. The second records current component state. The final CALL must fail until a
-- later successful DTS run exists; after the 2026-11-30 21:00 ICT run succeeds it must pass.

DECLARE historical_as_of TIMESTAMP DEFAULT TIMESTAMP '2026-11-29 14:02:36+00';
DECLARE current_as_of TIMESTAMP DEFAULT CURRENT_TIMESTAMP();

WITH dts AS (
  SELECT creation_time, error_result.message AS error_message
  FROM `pacific-plating-282708.region-asia-southeast1`.INFORMATION_SCHEMA.JOBS_BY_PROJECT
  WHERE job_type = 'QUERY'
    AND EXISTS (
      SELECT 1 FROM UNNEST(labels)
      WHERE key = 'dts_config_id' AND value = '6a677827-0000-2bbf-b2aa-582429cf1ae0'
    )
    AND creation_time >= TIMESTAMP_SUB(historical_as_of, INTERVAL 7 DAY)
    AND creation_time <= historical_as_of
  QUALIFY ROW_NUMBER() OVER (ORDER BY creation_time DESC) = 1
)
SELECT 'HISTORICAL_FAILED_DTS' AS test_case, historical_as_of AS as_of,
  creation_time AS latest_dts_run, error_message,
  error_message IS NOT NULL AS must_fire
FROM dts;

WITH storage AS (
  SELECT table_name, storage_last_modified_time
  FROM `pacific-plating-282708.region-asia-southeast1`.INFORMATION_SCHEMA.TABLE_STORAGE
  WHERE table_schema = 'sap_integration_v3'
    AND table_name IN ('expected_state', 'sap_mirror_state')
), dts AS (
  SELECT creation_time, error_result.message AS error_message
  FROM `pacific-plating-282708.region-asia-southeast1`.INFORMATION_SCHEMA.JOBS_BY_PROJECT
  WHERE job_type = 'QUERY'
    AND EXISTS (
      SELECT 1 FROM UNNEST(labels)
      WHERE key = 'dts_config_id' AND value = '6a677827-0000-2bbf-b2aa-582429cf1ae0'
    )
    AND creation_time >= TIMESTAMP_SUB(current_as_of, INTERVAL 7 DAY)
    AND creation_time <= current_as_of
  QUALIFY ROW_NUMBER() OVER (ORDER BY creation_time DESC) = 1
)
SELECT
  'CURRENT_STATE' AS test_case,
  current_as_of AS as_of,
  (SELECT creation_time FROM dts) AS latest_dts_run,
  (SELECT error_message FROM dts) AS dts_error,
  MAX(IF(table_name = 'expected_state', storage_last_modified_time, NULL)) AS expected_state_ts,
  MAX(IF(table_name = 'sap_mirror_state', storage_last_modified_time, NULL)) AS sap_mirror_state_ts,
  COUNTIF(table_name = 'expected_state'
    AND TIMESTAMP_DIFF(current_as_of, storage_last_modified_time, MINUTE) <= 26 * 60) = 1
    AS expected_state_fresh,
  COUNTIF(table_name = 'sap_mirror_state'
    AND TIMESTAMP_DIFF(current_as_of, storage_last_modified_time, MINUTE) <= 26 * 60) = 1
    AS sap_mirror_state_fresh,
  (SELECT COUNT(*) = 1 FROM `pacific-plating-282708.sap_integration_v3.vw_sap_period_lock_rule`
    WHERE active_from <= current_as_of AND lock_datetime > current_as_of) AS period_active_now,
  (SELECT COUNT(*) = 1 FROM `pacific-plating-282708.sap_integration_v3.vw_sap_period_lock_rule`
    WHERE active_from <= TIMESTAMP_ADD(current_as_of, INTERVAL 72 HOUR)
      AND lock_datetime > TIMESTAMP_ADD(current_as_of, INTERVAL 72 HOUR)) AS period_active_at_72h
FROM storage;

CALL `pacific-plating-282708.sap_integration_v3.sp_check_v3_chain_health`();
