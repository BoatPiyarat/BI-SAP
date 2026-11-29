-- V3-lite W6: fail-closed health check for the retained nightly chain.
-- New procedure only. Scheduling and notification infrastructure are separately gated.

CREATE OR REPLACE PROCEDURE `pacific-plating-282708.sap_integration_v3.sp_check_v3_chain_health`()
BEGIN
  DECLARE v_as_of TIMESTAMP DEFAULT CURRENT_TIMESTAMP();
  DECLARE v_dts_run_ts TIMESTAMP;
  DECLARE v_dts_error STRING;
  DECLARE v_expected_ts TIMESTAMP;
  DECLARE v_mirror_ts TIMESTAMP;
  DECLARE v_period_now INT64;
  DECLARE v_period_horizon INT64;
  DECLARE v_failures ARRAY<STRING> DEFAULT ARRAY<STRING>[];

  SET (v_dts_run_ts, v_dts_error) = (
    SELECT AS STRUCT
      creation_time,
      error_result.message
    FROM `pacific-plating-282708.region-asia-southeast1`.INFORMATION_SCHEMA.JOBS_BY_PROJECT
    WHERE job_type = 'QUERY'
      AND EXISTS (
        SELECT 1
        FROM UNNEST(labels)
        WHERE key = 'dts_config_id'
          AND value = '6a677827-0000-2bbf-b2aa-582429cf1ae0'
      )
      AND creation_time >= TIMESTAMP_SUB(v_as_of, INTERVAL 7 DAY)
      AND creation_time <= v_as_of
    ORDER BY creation_time DESC
    LIMIT 1
  );

  SET (v_expected_ts, v_mirror_ts) = (
    SELECT AS STRUCT
      MAX(IF(table_name = 'expected_state', storage_last_modified_time, NULL)),
      MAX(IF(table_name = 'sap_mirror_state', storage_last_modified_time, NULL))
    FROM `pacific-plating-282708.region-asia-southeast1`.INFORMATION_SCHEMA.TABLE_STORAGE
    WHERE table_schema = 'sap_integration_v3'
      AND table_name IN ('expected_state', 'sap_mirror_state')
  );

  SET v_period_now = (
    SELECT COUNT(*)
    FROM `pacific-plating-282708.sap_integration_v3.vw_sap_period_lock_rule`
    WHERE active_from <= v_as_of AND lock_datetime > v_as_of
  );
  SET v_period_horizon = (
    SELECT COUNT(*)
    FROM `pacific-plating-282708.sap_integration_v3.vw_sap_period_lock_rule`
    WHERE active_from <= TIMESTAMP_ADD(v_as_of, INTERVAL 72 HOUR)
      AND lock_datetime > TIMESTAMP_ADD(v_as_of, INTERVAL 72 HOUR)
  );

  IF v_dts_run_ts IS NULL THEN
    SET v_failures = ARRAY_CONCAT(v_failures, ['DTS_RUN_MISSING']);
  ELSEIF v_dts_error IS NOT NULL THEN
    SET v_failures = ARRAY_CONCAT(v_failures, [FORMAT(
      'DTS_FAILED(last_run=%t,error=%s)', v_dts_run_ts, v_dts_error
    )]);
  END IF;

  IF v_expected_ts IS NULL OR TIMESTAMP_DIFF(v_as_of, v_expected_ts, MINUTE) > 26 * 60 THEN
    SET v_failures = ARRAY_CONCAT(v_failures, [FORMAT(
      'EXPECTED_STATE_STALE(last_modified=%t)', v_expected_ts
    )]);
  END IF;

  IF v_mirror_ts IS NULL OR TIMESTAMP_DIFF(v_as_of, v_mirror_ts, MINUTE) > 26 * 60 THEN
    SET v_failures = ARRAY_CONCAT(v_failures, [FORMAT(
      'SAP_MIRROR_STATE_STALE(last_modified=%t)', v_mirror_ts
    )]);
  END IF;

  IF v_period_now != 1 OR v_period_horizon != 1 THEN
    SET v_failures = ARRAY_CONCAT(v_failures, [FORMAT(
      'PERIOD_COVERAGE_INVALID(active_now=%d,active_at_72h=%d)',
      v_period_now, v_period_horizon
    )]);
  END IF;

  IF ARRAY_LENGTH(v_failures) > 0 THEN
    RAISE USING MESSAGE = FORMAT(
      'V3 chain health FAILED as of %t: %s', v_as_of, ARRAY_TO_STRING(v_failures, '; ')
    );
  END IF;
END;
