-- V3-lite W3: charge-grain SAP reconciliation.
-- New objects only. No interface, GCS, scheduler, or legacy-object writes.

CREATE TABLE IF NOT EXISTS `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match` (
  charge_id STRING NOT NULL,
  order_id STRING NOT NULL,
  period INT64,
  amount_thb NUMERIC NOT NULL,
  charge_date_ict DATE NOT NULL,
  payment_option STRING,
  match_status STRING NOT NULL,
  match_tier STRING,
  flags ARRAY<STRING>,
  sap_docentries ARRAY<INT64>,
  sap_order_items ARRAY<STRING>,
  sap_invoice_no STRING,
  sap_actual_sum NUMERIC,
  sap_batch_run_date STRING,
  reversal_docentries ARRAY<INT64>,
  ambiguity_reason STRING,
  evidence_level STRING,
  source_snapshot_ts TIMESTAMP NOT NULL
)
PARTITION BY charge_date_ict
CLUSTER BY order_id, match_status;

CREATE TABLE IF NOT EXISTS `pacific-plating-282708.sap_integration_v3.recon_charge_sap_period_summary` (
  order_id STRING NOT NULL,
  period INT64,
  n_charges INT64 NOT NULL,
  n_matched INT64 NOT NULL,
  n_no_sap_doc INT64 NOT NULL,
  n_ambiguous INT64 NOT NULL,
  charge_sum NUMERIC NOT NULL,
  matched_sum NUMERIC NOT NULL,
  legacy_recon_status STRING,
  masked_by_legacy BOOL NOT NULL,
  source_snapshot_ts TIMESTAMP NOT NULL
)
CLUSTER BY order_id, masked_by_legacy;

CREATE OR REPLACE PROCEDURE `pacific-plating-282708.sap_integration_v3.sp_build_charge_sap_match`(
  p_from DATE,
  p_to DATE
)
BEGIN
  DECLARE v_snapshot_ts TIMESTAMP DEFAULT CURRENT_TIMESTAMP();
  DECLARE v_charge_count INT64;
  DECLARE v_charge_sum NUMERIC;

  ASSERT p_from IS NOT NULL AND p_to IS NOT NULL AND p_from <= p_to
    AS 'valid inclusive ICT charge-date window is required';

  CREATE TEMP TABLE _order_items AS
  SELECT order_id, ARRAY_AGG(DISTINCT human_id IGNORE NULLS ORDER BY human_id) AS order_items
  FROM `pacific-plating-282708.careos.careos_order_items`
  GROUP BY order_id;

  CREATE TEMP TABLE _charges AS
  SELECT
    c.id AS charge_id,
    o.human_id AS order_id,
    c.installment_number AS period,
    CAST(c.amount AS NUMERIC) / 100 AS amount_thb,
    DATE(c.update_time, 'Asia/Bangkok') AS charge_date_ict,
    t.payment_option,
    NULLIF(TRIM(c.third_party_id), '') AS third_party_id,
    IFNULL(oi.order_items, ARRAY<STRING>[]) AS order_items
  FROM `pacific-plating-282708.careos.carepay_charges` c
  JOIN `pacific-plating-282708.careos.carepay_transactions` t
    ON t.id = c.transaction_id
  JOIN `pacific-plating-282708.careos.careos_orders` o
    ON o.payment = CONCAT('transactions/', t.id)
  LEFT JOIN _order_items oi ON oi.order_id = o.id
  WHERE c.status = 'SUCCESSFUL'
    AND DATE(c.update_time, 'Asia/Bangkok') BETWEEN p_from AND p_to;

  ASSERT (SELECT COUNT(*) FROM _charges) = (SELECT COUNT(DISTINCT charge_id) FROM _charges)
    AS 'charge source is not one row per charge_id';
  SET v_charge_count = (SELECT COUNT(*) FROM _charges);
  SET v_charge_sum = (SELECT COALESCE(SUM(amount_thb), 0) FROM _charges);

  CREATE TEMP TABLE _sap AS
  SELECT
    DocEntry AS docentry,
    REGEXP_REPLACE(U_OrderID, r'^C#', '') AS base_order,
    U_OrderItem AS order_item,
    U_Period AS period,
    TransactionStatus AS transaction_status,
    CASE
      WHEN U_InvoiceNo IS NULL OR TRIM(U_InvoiceNo) = '' OR UPPER(TRIM(U_InvoiceNo)) = 'NULL'
        THEN NULL
      ELSE TRIM(U_InvoiceNo)
    END AS invoice_no,
    CAST(U_ActualReceived AS NUMERIC) AS actual_received,
    SAFE.PARSE_DATE('%d%m%Y', PaymentDate) AS payment_date,
    BatchRunDate AS batch_run_date,
    RefOrder AS ref_order
  FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL`
  WHERE DocEntry IS NOT NULL
    AND U_OrderItem IS NOT NULL
    AND U_Period IS NOT NULL
    AND (TransactionStatus = 'Paid' OR TransactionStatus LIKE 'Cancelled%');

  CREATE TEMP TABLE _paid AS
  SELECT * FROM _sap
  WHERE transaction_status = 'Paid' AND base_order IS NOT NULL;

  CREATE TEMP TABLE _reversals AS
  SELECT * FROM _sap WHERE transaction_status LIKE 'Cancelled%';

  -- BEGIN SHARED MATCH RULES
  -- T1 prefers normalized invoice key + charge order_item; a charge may own split sibling docs.
  -- Global invoice fallback is allowed only when that normalized key occurs on one SAP order_item.
  -- T2S owns a complete same-order/period split-item set whose sum equals the charge.
  -- T2/T2S accept same-day, ICT-boundary -1 day, or the open-period clamp date.
  -- T2 excludes every charge/doc with a T1/T2S candidate and requires uniqueness both ways.
  -- Any competed doc or multi-candidate positional charge is AMBIGUOUS with no assignment.
  -- END SHARED MATCH RULES

  CREATE TEMP TABLE _charge_keys AS
  SELECT DISTINCT c.charge_id, c.order_items,
    REGEXP_REPLACE(invoice_key, r'^2_', '') AS normalized_invoice_key
  FROM _charges c,
  UNNEST([
    c.third_party_id,
    IF(c.third_party_id IS NULL, NULL, CONCAT('2_', c.third_party_id)),
    c.charge_id,
    CONCAT('2_', c.charge_id)
  ]) invoice_key
  WHERE invoice_key IS NOT NULL AND invoice_key != '';

  CREATE TEMP TABLE _paid_invoice_item_count AS
  SELECT REGEXP_REPLACE(invoice_no, r'^2_', '') AS normalized_invoice_key,
    COUNT(DISTINCT order_item) AS n_order_items
  FROM _paid
  WHERE invoice_no IS NOT NULL
  GROUP BY normalized_invoice_key;

  CREATE TEMP TABLE _t1_local_candidate AS
  SELECT k.charge_id, p.docentry
  FROM _charge_keys k
  JOIN _paid p
    ON REGEXP_REPLACE(p.invoice_no, r'^2_', '') = k.normalized_invoice_key
   AND p.order_item IN UNNEST(k.order_items);

  CREATE TEMP TABLE _t1_candidate AS
  SELECT charge_id, docentry FROM _t1_local_candidate
  UNION ALL
  SELECT k.charge_id, p.docentry
  FROM _charge_keys k
  JOIN _paid p ON REGEXP_REPLACE(p.invoice_no, r'^2_', '') = k.normalized_invoice_key
  JOIN _paid_invoice_item_count u
    ON u.normalized_invoice_key = k.normalized_invoice_key AND u.n_order_items = 1
  WHERE NOT EXISTS (
    SELECT 1 FROM _t1_local_candidate l WHERE l.charge_id = k.charge_id
  );

  CREATE TEMP TABLE _t1_competed_doc AS
  SELECT docentry
  FROM _t1_candidate
  GROUP BY docentry
  HAVING COUNT(DISTINCT charge_id) > 1;

  CREATE TEMP TABLE _t1_ambiguous_charge AS
  SELECT DISTINCT x.charge_id
  FROM _t1_candidate x
  JOIN _t1_competed_doc d USING (docentry);

  CREATE TEMP TABLE _t1_match AS
  SELECT x.charge_id, x.docentry
  FROM _t1_candidate x
  LEFT JOIN _t1_competed_doc d USING (docentry)
  LEFT JOIN _t1_ambiguous_charge a USING (charge_id)
  WHERE d.docentry IS NULL AND a.charge_id IS NULL;

  CREATE TEMP TABLE _t2s_eligible AS
  SELECT c.charge_id, c.amount_thb, p.docentry, p.order_item, p.actual_received,
    p.payment_date > c.charge_date_ict AS cutoff_clamp,
    p.payment_date = DATE_SUB(c.charge_date_ict, INTERVAL 1 DAY) AS date_tz_boundary
  FROM _charges c
  JOIN _paid p
    ON p.base_order = c.order_id
   AND p.order_item IN UNNEST(c.order_items)
   AND p.period = c.period
   AND (
     p.payment_date BETWEEN DATE_SUB(c.charge_date_ict, INTERVAL 1 DAY) AND c.charge_date_ict
     OR (
       EXTRACT(DAY FROM p.payment_date) = 1
       AND p.payment_date > c.charge_date_ict
       AND p.payment_date <= DATE_ADD(c.charge_date_ict, INTERVAL 2 MONTH)
     )
   )
  WHERE NOT EXISTS (SELECT 1 FROM _t1_candidate x WHERE x.charge_id = c.charge_id)
    AND NOT EXISTS (SELECT 1 FROM _t1_candidate x WHERE x.docentry = p.docentry);

  CREATE TEMP TABLE _t2s_qualifying_charge AS
  SELECT charge_id
  FROM _t2s_eligible
  GROUP BY charge_id, amount_thb
  HAVING ABS(SUM(actual_received) - amount_thb) <= 0.01
    AND COUNT(DISTINCT order_item) > 1;

  CREATE TEMP TABLE _t2s_candidate AS
  SELECT e.charge_id, e.docentry, e.cutoff_clamp, e.date_tz_boundary
  FROM _t2s_eligible e
  JOIN _t2s_qualifying_charge q USING (charge_id);

  CREATE TEMP TABLE _t2s_doc_count AS
  SELECT docentry, COUNT(DISTINCT charge_id) AS n_charges
  FROM _t2s_candidate GROUP BY docentry;

  CREATE TEMP TABLE _t2s_ambiguous_charge AS
  SELECT DISTINCT x.charge_id
  FROM _t2s_candidate x
  JOIN _t2s_doc_count d USING (docentry)
  WHERE d.n_charges > 1;

  CREATE TEMP TABLE _t2s_match AS
  SELECT x.*
  FROM _t2s_candidate x
  JOIN _t2s_doc_count d USING (docentry)
  WHERE d.n_charges = 1
    AND NOT EXISTS (SELECT 1 FROM _t2s_ambiguous_charge a WHERE a.charge_id = x.charge_id);

  CREATE TEMP TABLE _t2_candidate AS
  SELECT c.charge_id, p.docentry,
    p.payment_date > c.charge_date_ict AS cutoff_clamp,
    p.payment_date = DATE_SUB(c.charge_date_ict, INTERVAL 1 DAY) AS date_tz_boundary
  FROM _charges c
  JOIN _paid p
    ON p.base_order = c.order_id
   AND p.order_item IN UNNEST(c.order_items)
   AND p.period = c.period
   AND ABS(p.actual_received - c.amount_thb) <= 0.01
   AND (
     p.payment_date BETWEEN DATE_SUB(c.charge_date_ict, INTERVAL 1 DAY) AND c.charge_date_ict
     OR (
       EXTRACT(DAY FROM p.payment_date) = 1
       AND p.payment_date > c.charge_date_ict
       AND p.payment_date <= DATE_ADD(c.charge_date_ict, INTERVAL 2 MONTH)
     )
   )
  WHERE NOT EXISTS (SELECT 1 FROM _t1_candidate x WHERE x.charge_id = c.charge_id)
    AND NOT EXISTS (SELECT 1 FROM _t1_candidate x WHERE x.docentry = p.docentry)
    AND NOT EXISTS (SELECT 1 FROM _t2s_candidate x WHERE x.charge_id = c.charge_id)
    AND NOT EXISTS (SELECT 1 FROM _t2s_candidate x WHERE x.docentry = p.docentry);

  CREATE TEMP TABLE _t2_charge_count AS
  SELECT charge_id, COUNT(DISTINCT docentry) AS n_docs
  FROM _t2_candidate GROUP BY charge_id;

  CREATE TEMP TABLE _t2_doc_count AS
  SELECT docentry, COUNT(DISTINCT charge_id) AS n_charges
  FROM _t2_candidate GROUP BY docentry;

  CREATE TEMP TABLE _t2_ambiguous_charge AS
  SELECT DISTINCT x.charge_id
  FROM _t2_candidate x
  JOIN _t2_charge_count cc USING (charge_id)
  JOIN _t2_doc_count dc USING (docentry)
  WHERE cc.n_docs > 1 OR dc.n_charges > 1;

  CREATE TEMP TABLE _t2_match AS
  SELECT x.charge_id, x.docentry, x.cutoff_clamp, x.date_tz_boundary
  FROM _t2_candidate x
  JOIN _t2_charge_count cc USING (charge_id)
  JOIN _t2_doc_count dc USING (docentry)
  WHERE cc.n_docs = 1 AND dc.n_charges = 1;

  CREATE TEMP TABLE _matched AS
  SELECT charge_id, docentry, 'T1' AS match_tier, FALSE AS cutoff_clamp,
    FALSE AS date_tz_boundary FROM _t1_match
  UNION ALL
  SELECT charge_id, docentry, 'T2S', cutoff_clamp, date_tz_boundary FROM _t2s_match
  UNION ALL
  SELECT charge_id, docentry, 'T2', cutoff_clamp, date_tz_boundary FROM _t2_match;

  ASSERT NOT EXISTS (
    SELECT docentry FROM _matched GROUP BY docentry HAVING COUNT(DISTINCT charge_id) > 1
  ) AS 'a Paid DocEntry was assigned to more than one charge';

  CREATE TEMP TABLE _matched_rollup AS
  SELECT
    m.charge_id,
    ANY_VALUE(m.match_tier) AS match_tier,
    ARRAY_AGG(m.docentry ORDER BY m.docentry) AS sap_docentries,
    ARRAY_AGG(DISTINCT p.order_item ORDER BY p.order_item) AS sap_order_items,
    IF(COUNT(DISTINCT p.invoice_no) = 1, ANY_VALUE(p.invoice_no), NULL) AS sap_invoice_no,
    SUM(p.actual_received) AS sap_actual_sum,
    MAX(p.batch_run_date) AS sap_batch_run_date,
    LOGICAL_OR(m.cutoff_clamp) AS cutoff_clamp,
    LOGICAL_OR(m.date_tz_boundary) AS date_tz_boundary,
    COUNT(DISTINCT p.order_item) > 1 AS split_items,
    LOGICAL_OR(p.base_order != c.order_id) AS cross_order
  FROM _matched m
  JOIN _paid p USING (docentry)
  JOIN _charges c USING (charge_id)
  GROUP BY m.charge_id;

  CREATE TEMP TABLE _reversal_rollup AS
  SELECT m.charge_id, ARRAY_AGG(DISTINCT r.docentry ORDER BY r.docentry) AS reversal_docentries
  FROM _matched m
  JOIN _paid p USING (docentry)
  JOIN _reversals r
    ON r.order_item = p.order_item
   AND r.period = p.period
   AND r.invoice_no = p.invoice_no
  GROUP BY m.charge_id;

  CREATE TEMP TABLE _charge_match AS
  SELECT
    c.charge_id, c.order_id, c.period, c.amount_thb, c.charge_date_ict, c.payment_option,
    CASE
      WHEN t1a.charge_id IS NOT NULL OR t2sa.charge_id IS NOT NULL OR t2a.charge_id IS NOT NULL THEN 'AMBIGUOUS'
      WHEN mr.charge_id IS NULL THEN 'NO_SAP_DOC'
      WHEN rr.charge_id IS NOT NULL THEN CONCAT(CASE mr.match_tier WHEN 'T1' THEN 'MATCHED_EXACT' WHEN 'T2S' THEN 'MATCHED_SPLIT_ITEMS_POSITIONAL' ELSE 'MATCHED_POSITIONAL' END, '_REVERSED')
      WHEN mr.match_tier = 'T1' THEN 'MATCHED_EXACT'
      WHEN mr.match_tier = 'T2S' THEN 'MATCHED_SPLIT_ITEMS_POSITIONAL'
      ELSE 'MATCHED_POSITIONAL'
    END AS match_status,
    IF(t1a.charge_id IS NOT NULL OR t2sa.charge_id IS NOT NULL OR t2a.charge_id IS NOT NULL, NULL, mr.match_tier) AS match_tier,
    CASE WHEN t1a.charge_id IS NOT NULL OR t2sa.charge_id IS NOT NULL OR t2a.charge_id IS NOT NULL THEN ARRAY<STRING>[] ELSE
      ARRAY(
        SELECT flag FROM UNNEST([
          IF(mr.split_items, 'SPLIT_ITEMS', NULL),
          IF(mr.cross_order, 'CROSS_ORDER', NULL),
          IF(mr.cutoff_clamp, 'CUTOFF_CLAMP', NULL),
          IF(mr.date_tz_boundary, 'DATE_TZ_BOUNDARY', NULL),
          IF(mr.match_tier = 'T1' AND ABS(mr.sap_actual_sum - c.amount_thb) > 0.01, 'AMOUNT_MISMATCH', NULL)
        ]) flag WHERE flag IS NOT NULL ORDER BY flag
      ) END AS flags,
    IF(t1a.charge_id IS NOT NULL OR t2sa.charge_id IS NOT NULL OR t2a.charge_id IS NOT NULL OR mr.charge_id IS NULL,
      ARRAY<INT64>[], mr.sap_docentries) AS sap_docentries,
    IF(t1a.charge_id IS NOT NULL OR t2sa.charge_id IS NOT NULL OR t2a.charge_id IS NOT NULL OR mr.charge_id IS NULL,
      ARRAY<STRING>[], mr.sap_order_items) AS sap_order_items,
    IF(t1a.charge_id IS NOT NULL OR t2sa.charge_id IS NOT NULL OR t2a.charge_id IS NOT NULL, NULL, mr.sap_invoice_no) AS sap_invoice_no,
    IF(t1a.charge_id IS NOT NULL OR t2sa.charge_id IS NOT NULL OR t2a.charge_id IS NOT NULL, NULL, mr.sap_actual_sum) AS sap_actual_sum,
    IF(t1a.charge_id IS NOT NULL OR t2sa.charge_id IS NOT NULL OR t2a.charge_id IS NOT NULL, NULL, mr.sap_batch_run_date) AS sap_batch_run_date,
    IF(t1a.charge_id IS NOT NULL OR t2sa.charge_id IS NOT NULL OR t2a.charge_id IS NOT NULL OR rr.charge_id IS NULL,
      ARRAY<INT64>[], rr.reversal_docentries) AS reversal_docentries,
    CASE
      WHEN t1a.charge_id IS NOT NULL THEN 'MULTIPLE_CHARGES_COMPETE_FOR_EXACT_DOC'
      WHEN t2sa.charge_id IS NOT NULL THEN 'MULTIPLE_CHARGES_COMPETE_FOR_SPLIT_SET'
      WHEN t2a.charge_id IS NOT NULL THEN 'POSITIONAL_PAIR_NOT_UNIQUE_BOTH_DIRECTIONS'
      ELSE NULL
    END AS ambiguity_reason,
    IF(mr.charge_id IS NOT NULL AND t1a.charge_id IS NULL AND t2sa.charge_id IS NULL AND t2a.charge_id IS NULL,
      'POSTED_MIRROR', NULL) AS evidence_level,
    v_snapshot_ts AS source_snapshot_ts
  FROM _charges c
  LEFT JOIN _t1_ambiguous_charge t1a USING (charge_id)
  LEFT JOIN _t2s_ambiguous_charge t2sa USING (charge_id)
  LEFT JOIN _t2_ambiguous_charge t2a USING (charge_id)
  LEFT JOIN _matched_rollup mr USING (charge_id)
  LEFT JOIN _reversal_rollup rr USING (charge_id);

  ASSERT (SELECT COUNT(*) FROM _charge_match) = v_charge_count
    AS 'charge-match row conservation failed';
  ASSERT (SELECT COUNT(*) FROM _charge_match WHERE charge_id IS NULL) = 0
    AS 'charge-match contains NULL charge_id';
  ASSERT (SELECT COALESCE(SUM(amount_thb), 0) FROM _charge_match) = v_charge_sum
    AS 'charge-match amount conservation failed';

  CREATE TEMP TABLE _legacy AS
  SELECT order_id, period,
    IF(COUNTIF(recon_status = 'IN_SAP') > 0, 'IN_SAP', ANY_VALUE(recon_status)) AS legacy_recon_status
  FROM `pacific-plating-282708.sap_integration_v3.recon_careos_charges`
  GROUP BY order_id, period;

  CREATE TEMP TABLE _period_summary AS
  SELECT
    c.order_id, c.period,
    COUNT(*) AS n_charges,
    COUNTIF(STARTS_WITH(c.match_status, 'MATCHED_')) AS n_matched,
    COUNTIF(c.match_status = 'NO_SAP_DOC') AS n_no_sap_doc,
    COUNTIF(c.match_status = 'AMBIGUOUS') AS n_ambiguous,
    SUM(c.amount_thb) AS charge_sum,
    COALESCE(SUM(IF(STARTS_WITH(c.match_status, 'MATCHED_'), c.amount_thb, 0)), 0) AS matched_sum,
    ANY_VALUE(l.legacy_recon_status) AS legacy_recon_status,
    ANY_VALUE(l.legacy_recon_status) = 'IN_SAP' AND COUNTIF(c.match_status = 'NO_SAP_DOC') > 0
      AS masked_by_legacy,
    v_snapshot_ts AS source_snapshot_ts
  FROM _charge_match c
  LEFT JOIN _legacy l USING (order_id, period)
  GROUP BY c.order_id, c.period;

  BEGIN TRANSACTION;
    DELETE FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match` WHERE TRUE;
    INSERT INTO `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match`
    SELECT * FROM _charge_match;
    DELETE FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_period_summary` WHERE TRUE;
    INSERT INTO `pacific-plating-282708.sap_integration_v3.recon_charge_sap_period_summary`
    SELECT * FROM _period_summary;
  COMMIT TRANSACTION;
END;
