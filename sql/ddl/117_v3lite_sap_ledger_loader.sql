-- W5b: caller-credential SAP ledger loader.
-- All objects are new: no Scheduler, scheduled query, Cloud Run, or IAM mutation.
-- A run is eligible only when its OFPR file is visible for all six extracted company databases.

CREATE OR REPLACE EXTERNAL TABLE `pacific-plating-282708.sap_integration_v3.ext_sap_ledger_ofpr_discovery` (CompanyDB STRING) OPTIONS (format = 'NEWLINE_DELIMITED_JSON', ignore_unknown_values = TRUE, uris = ['gs://rcb-bronze-zone/SAP/ledger/RCB_DB_UAT/OFPR/*.ndjson']);

CREATE OR REPLACE EXTERNAL TABLE `pacific-plating-282708.sap_integration_v3.ext_sap_ledger_ofpr_load` (CompanyDB STRING, AbsEntry INT64, Code STRING, Name STRING, F_RefDate STRING, T_RefDate STRING, PeriodStat STRING, UpdateDate STRING) OPTIONS (format = 'NEWLINE_DELIMITED_JSON', uris = ['gs://rcb-bronze-zone/SAP/ledger/RCB_LIVE_DB/OFPR/20261130T002402Z_712a8b61.ndjson']);
CREATE OR REPLACE EXTERNAL TABLE `pacific-plating-282708.sap_integration_v3.ext_sap_ledger_ojdt_load` (CompanyDB STRING, TransId INT64, TransType INT64, BaseRef STRING, RefDate STRING, Memo STRING, Ref1 STRING, Ref2 STRING, Ref3 STRING, CreateDate STRING, UpdateDate STRING) OPTIONS (format = 'NEWLINE_DELIMITED_JSON', uris = ['gs://rcb-bronze-zone/SAP/ledger/RCB_LIVE_DB/OJDT/20261130T002402Z_712a8b61.ndjson']);
CREATE OR REPLACE EXTERNAL TABLE `pacific-plating-282708.sap_integration_v3.ext_sap_ledger_jdt1_load` (CompanyDB STRING, TransId INT64, Line_ID INT64, Account STRING, Debit NUMERIC, Credit NUMERIC, LineMemo STRING, Ref1 STRING, Ref2 STRING, Ref3Line STRING, U_OrderNo STRING, RefDate STRING) OPTIONS (format = 'NEWLINE_DELIMITED_JSON', uris = ['gs://rcb-bronze-zone/SAP/ledger/RCB_LIVE_DB/JDT1/20261130T002402Z_712a8b61.ndjson']);

CREATE OR REPLACE PROCEDURE `pacific-plating-282708.sap_integration_v3.sp_load_sap_ledger`()
BEGIN
  DECLARE v_started_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP();
  DECLARE v_run_id STRING;
  DECLARE v_company_db STRING;
  DECLARE v_rows_in INT64 DEFAULT 0;
  DECLARE v_rows_out INT64 DEFAULT 0;
  DECLARE v_source_rows INT64 DEFAULT 0;
  DECLARE v_run_ids ARRAY<STRING>;
  DECLARE v_company_dbs ARRAY<STRING> DEFAULT [
    'RCB_DB_UAT', 'RCB_ISSUE_DB', 'RCB_LIVE_DB',
    'RCL_DB_UAT', 'RCL_ISSUE_DB', 'RCL_LIVE_DB'
  ];

  CREATE TEMP TABLE discovered_ofpr_runs (
    run_id STRING NOT NULL,
    company_db STRING NOT NULL
  );

  -- OFPR is a non-empty full extract for every company database, so it is the run manifest.
  FOR db IN (SELECT company_db FROM UNNEST(v_company_dbs) AS company_db) DO
    SET v_company_db = db.company_db;
    EXECUTE IMMEDIATE FORMAT("""
      CREATE OR REPLACE EXTERNAL TABLE `pacific-plating-282708.sap_integration_v3.ext_sap_ledger_ofpr_discovery` (CompanyDB STRING)
      OPTIONS (
        format = 'NEWLINE_DELIMITED_JSON',
        ignore_unknown_values = TRUE,
        uris = ['gs://rcb-bronze-zone/SAP/ledger/%s/OFPR/*.ndjson']
      )
    """, v_company_db);

    INSERT INTO discovered_ofpr_runs (run_id, company_db)
    SELECT DISTINCT
      REGEXP_EXTRACT(_FILE_NAME, r'/([^/]+)\.ndjson$'),
      v_company_db
    FROM `pacific-plating-282708.sap_integration_v3.ext_sap_ledger_ofpr_discovery`
    WHERE CompanyDB = v_company_db;
  END FOR;

  SET v_run_ids = ARRAY(
    SELECT d.run_id
    FROM discovered_ofpr_runs d
    LEFT JOIN `pacific-plating-282708.sap_integration_v3.pipeline_run_log` l
      ON l.run_id = d.run_id
     AND l.step = 'SAP_LEDGER_LOAD'
     AND l.status = 'SUCCESS'
    GROUP BY d.run_id
    HAVING COUNT(DISTINCT d.company_db) = ARRAY_LENGTH(v_company_dbs)
       AND COUNT(l.run_id) = 0
    ORDER BY d.run_id
  );

  FOR run_row IN (SELECT run_id FROM UNNEST(v_run_ids) AS run_id ORDER BY run_id) DO
    SET v_run_id = run_row.run_id;
    SET v_started_at = CURRENT_TIMESTAMP();
    SET v_rows_in = 0;
    SET v_rows_out = 0;

    BEGIN
      FOR db IN (SELECT company_db FROM UNNEST(v_company_dbs) AS company_db) DO
        SET v_company_db = db.company_db;

        EXECUTE IMMEDIATE FORMAT("""
          CREATE OR REPLACE EXTERNAL TABLE `pacific-plating-282708.sap_integration_v3.ext_sap_ledger_ofpr_load` (CompanyDB STRING, AbsEntry INT64, Code STRING, Name STRING, F_RefDate STRING, T_RefDate STRING, PeriodStat STRING, UpdateDate STRING)
          OPTIONS (
            format = 'NEWLINE_DELIMITED_JSON',
            uris = ['gs://rcb-bronze-zone/SAP/ledger/%s/OFPR/%s.ndjson']
          )
        """, v_company_db, v_run_id);

        EXECUTE IMMEDIATE FORMAT("""
          CREATE OR REPLACE EXTERNAL TABLE `pacific-plating-282708.sap_integration_v3.ext_sap_ledger_ojdt_load` (CompanyDB STRING, TransId INT64, TransType INT64, BaseRef STRING, RefDate STRING, Memo STRING, Ref1 STRING, Ref2 STRING, Ref3 STRING, CreateDate STRING, UpdateDate STRING)
          OPTIONS (
            format = 'NEWLINE_DELIMITED_JSON',
            uris = ['gs://rcb-bronze-zone/SAP/ledger/%s/OJDT/%s.ndjson']
          )
        """, v_company_db, v_run_id);

        EXECUTE IMMEDIATE FORMAT("""
          CREATE OR REPLACE EXTERNAL TABLE `pacific-plating-282708.sap_integration_v3.ext_sap_ledger_jdt1_load` (CompanyDB STRING, TransId INT64, Line_ID INT64, Account STRING, Debit NUMERIC, Credit NUMERIC, LineMemo STRING, Ref1 STRING, Ref2 STRING, Ref3Line STRING, U_OrderNo STRING, RefDate STRING)
          OPTIONS (
            format = 'NEWLINE_DELIMITED_JSON',
            uris = ['gs://rcb-bronze-zone/SAP/ledger/%s/JDT1/%s.ndjson']
          )
        """, v_company_db, v_run_id);

        ASSERT (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.ext_sap_ledger_ofpr_load`) > 0
          AS 'OFPR full extract must not be empty';
        ASSERT (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.ext_sap_ledger_ofpr_load` WHERE CompanyDB != v_company_db) = 0
          AS 'OFPR CompanyDB does not match its GCS path';
        ASSERT (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.ext_sap_ledger_ojdt_load` WHERE CompanyDB != v_company_db) = 0
          AS 'OJDT CompanyDB does not match its GCS path';
        ASSERT (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.ext_sap_ledger_jdt1_load` WHERE CompanyDB != v_company_db) = 0
          AS 'JDT1 CompanyDB does not match its GCS path';
        ASSERT (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.ext_sap_ledger_ofpr_load` WHERE F_RefDate IS NOT NULL AND SAFE_CAST(F_RefDate AS DATETIME) IS NULL) = 0 AS 'OFPR contains an invalid date';
        ASSERT (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.ext_sap_ledger_ojdt_load` WHERE RefDate IS NOT NULL AND SAFE_CAST(RefDate AS DATETIME) IS NULL) = 0 AS 'OJDT contains an invalid RefDate';
        ASSERT (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.ext_sap_ledger_jdt1_load` WHERE RefDate IS NOT NULL AND SAFE_CAST(RefDate AS DATETIME) IS NULL) = 0 AS 'JDT1 contains an invalid RefDate';
        ASSERT NOT EXISTS (
          SELECT 1 FROM `pacific-plating-282708.sap_integration_v3.ext_sap_ledger_ofpr_load` GROUP BY CompanyDB, AbsEntry HAVING COUNT(*) > 1
        ) AS 'OFPR source contains duplicate natural keys';
        ASSERT NOT EXISTS (
          SELECT 1 FROM `pacific-plating-282708.sap_integration_v3.ext_sap_ledger_ojdt_load` GROUP BY CompanyDB, TransId HAVING COUNT(*) > 1
        ) AS 'OJDT source contains duplicate natural keys';
        ASSERT NOT EXISTS (
          SELECT 1 FROM `pacific-plating-282708.sap_integration_v3.ext_sap_ledger_jdt1_load` GROUP BY CompanyDB, TransId, Line_ID HAVING COUNT(*) > 1
        ) AS 'JDT1 source contains duplicate natural keys';

        SET v_source_rows =
          (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.ext_sap_ledger_ofpr_load`) +
          (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.ext_sap_ledger_ojdt_load`) +
          (SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.ext_sap_ledger_jdt1_load`);
        SET v_rows_in = v_rows_in + v_source_rows;

        BEGIN TRANSACTION;
          DELETE FROM `pacific-plating-282708.sap_integration_v3.sap_ofpr`
          WHERE CompanyDB = v_company_db;

          INSERT INTO `pacific-plating-282708.sap_integration_v3.sap_ofpr`
            (CompanyDB, AbsEntry, Code, Name, F_RefDate, T_RefDate, PeriodStat, UpdateDate)
          SELECT CompanyDB, AbsEntry, Code, Name, DATE(SAFE_CAST(F_RefDate AS DATETIME)), DATE(SAFE_CAST(T_RefDate AS DATETIME)), PeriodStat, DATE(SAFE_CAST(UpdateDate AS DATETIME))
          FROM `pacific-plating-282708.sap_integration_v3.ext_sap_ledger_ofpr_load`;

          MERGE `pacific-plating-282708.sap_integration_v3.sap_ojdt` t
          USING `pacific-plating-282708.sap_integration_v3.ext_sap_ledger_ojdt_load` s
          ON t.CompanyDB = s.CompanyDB AND t.TransId = s.TransId
          WHEN MATCHED THEN UPDATE SET
            TransType = s.TransType, BaseRef = s.BaseRef, RefDate = DATE(SAFE_CAST(s.RefDate AS DATETIME)),
            Memo = s.Memo, Ref1 = s.Ref1, Ref2 = s.Ref2, Ref3 = s.Ref3,
            CreateDate = DATE(SAFE_CAST(s.CreateDate AS DATETIME)), UpdateDate = DATE(SAFE_CAST(s.UpdateDate AS DATETIME))
          WHEN NOT MATCHED THEN INSERT
            (CompanyDB, TransId, TransType, BaseRef, RefDate, Memo, Ref1, Ref2, Ref3,
             CreateDate, UpdateDate)
          VALUES
            (s.CompanyDB, s.TransId, s.TransType, s.BaseRef, DATE(SAFE_CAST(s.RefDate AS DATETIME)), s.Memo, s.Ref1,
             s.Ref2, s.Ref3, DATE(SAFE_CAST(s.CreateDate AS DATETIME)), DATE(SAFE_CAST(s.UpdateDate AS DATETIME)));

          MERGE `pacific-plating-282708.sap_integration_v3.sap_jdt1` t
          USING `pacific-plating-282708.sap_integration_v3.ext_sap_ledger_jdt1_load` s
          ON t.CompanyDB = s.CompanyDB AND t.TransId = s.TransId AND t.Line_ID = s.Line_ID
          WHEN MATCHED THEN UPDATE SET
            Account = s.Account, Debit = s.Debit, Credit = s.Credit,
            LineMemo = s.LineMemo, Ref1 = s.Ref1, Ref2 = s.Ref2,
            Ref3Line = s.Ref3Line, U_OrderNo = s.U_OrderNo, RefDate = DATE(SAFE_CAST(s.RefDate AS DATETIME))
          WHEN NOT MATCHED THEN INSERT
            (CompanyDB, TransId, Line_ID, Account, Debit, Credit, LineMemo, Ref1, Ref2,
             Ref3Line, U_OrderNo, RefDate)
          VALUES
            (s.CompanyDB, s.TransId, s.Line_ID, s.Account, s.Debit, s.Credit, s.LineMemo,
             s.Ref1, s.Ref2, s.Ref3Line, s.U_OrderNo, DATE(SAFE_CAST(s.RefDate AS DATETIME)));
        COMMIT TRANSACTION;

        SET v_rows_out = v_rows_out + v_source_rows;
      END FOR;

      INSERT INTO `pacific-plating-282708.sap_integration_v3.pipeline_run_log`
        (run_id, run_type, step, scope, rows_in, rows_out, started_at, ended_at, status, error_message)
      VALUES
        (v_run_id, 'NIGHTLY', 'SAP_LEDGER_LOAD', 'ALL_COMPANY_DATABASES',
         v_rows_in, v_rows_out, v_started_at, CURRENT_TIMESTAMP(), 'SUCCESS', NULL);
    EXCEPTION WHEN ERROR THEN
      INSERT INTO `pacific-plating-282708.sap_integration_v3.pipeline_run_log`
        (run_id, run_type, step, scope, rows_in, rows_out, started_at, ended_at, status, error_message)
      VALUES
        (v_run_id, 'NIGHTLY', 'SAP_LEDGER_LOAD', CONCAT('FAILED_AT:', v_company_db),
         v_rows_in, v_rows_out, v_started_at, CURRENT_TIMESTAMP(), 'FAILED', @@error.message);
      RAISE USING MESSAGE = @@error.message;
    END;
  END FOR;
END;
