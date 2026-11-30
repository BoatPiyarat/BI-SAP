-- Phase R1 only: classify charge-level SAP gaps. No interface rows or GCS writes.

CREATE TABLE IF NOT EXISTS `pacific-plating-282708.sap_integration_v3.recovery_missing_charge_class` (
  charge_id STRING NOT NULL,
  order_id STRING NOT NULL,
  period INT64,
  amount_thb NUMERIC NOT NULL,
  charge_date_ict DATE NOT NULL,
  match_status STRING NOT NULL,
  class STRING NOT NULL,
  class_detail STRING,
  ambiguity_reason STRING,
  order_items ARRAY<STRING>,
  sap_period_statuses ARRAY<STRING>,
  sap_period_docentries ARRAY<INT64>,
  ever_sent BOOL NOT NULL,
  sent_files ARRAY<STRING>,
  has_import_error BOOL NOT NULL,
  import_error_classes ARRAY<STRING>,
  has_je_candidate BOOL NOT NULL,
  je_docentries ARRAY<INT64>,
  source_snapshot_ts TIMESTAMP NOT NULL
)
PARTITION BY charge_date_ict
CLUSTER BY class, order_id;

CREATE OR REPLACE PROCEDURE `pacific-plating-282708.sap_integration_v3.sp_build_recovery_missing_charge_class`(
  p_from DATE, p_to DATE
)
BEGIN
  DECLARE v_snapshot_ts TIMESTAMP DEFAULT CURRENT_TIMESTAMP();
  ASSERT p_from IS NOT NULL AND p_to IS NOT NULL AND p_from <= p_to
    AS 'valid inclusive charge-date window required';

  CREATE TEMP TABLE _items AS
  SELECT order_id,
    ARRAY_AGG(DISTINCT human_id IGNORE NULLS ORDER BY human_id) AS order_items,
    LOGICAL_OR(parent_id IS NOT NULL) AS has_parent,
    LOGICAL_OR(STARTS_WITH(IFNULL(human_id,''), 'L') AND REGEXP_CONTAINS(IFNULL(human_id,''), r'-(M|V)[0-9]*$')) AS has_variant
  FROM `pacific-plating-282708.careos.careos_order_items`
  GROUP BY order_id;

  CREATE TEMP TABLE _charge_counts AS
  SELECT m.order_id, m.period, COUNT(*) AS successful_charge_count
  FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match` m
  WHERE m.charge_date_ict BETWEEN p_from AND p_to
  GROUP BY m.order_id, m.period;

  CREATE TEMP TABLE _sap AS
  SELECT REGEXP_REPLACE(U_OrderID, r'^C#', '') AS order_id, U_OrderItem AS order_item,
    SAFE_CAST(U_Period AS INT64) AS period, TransactionStatus AS status, DocEntry
  FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL`
  WHERE U_OrderItem IS NOT NULL AND DocEntry IS NOT NULL;

  CREATE TEMP TABLE _sap_order AS
  SELECT order_id, COUNT(*) AS n_rows FROM _sap GROUP BY order_id;
  CREATE TEMP TABLE _sap_period AS
  SELECT order_id, period,
    ARRAY_AGG(DISTINCT status IGNORE NULLS ORDER BY status) AS statuses,
    ARRAY_AGG(DISTINCT DocEntry IGNORE NULLS ORDER BY DocEntry) AS docentries,
    COUNTIF(status='Paid') AS paid_rows,
    COUNTIF(status='Pending') AS pending_rows
  FROM _sap GROUP BY order_id, period;

  CREATE TEMP TABLE _sent AS
  SELECT order_item, period, ARRAY_AGG(DISTINCT file_name IGNORE NULLS ORDER BY file_name) AS files
  FROM `pacific-plating-282708.sap_integration_v3.export_archive`
  GROUP BY order_item, period;
  CREATE TEMP TABLE _errors AS
  SELECT order_item, period,
    ARRAY_AGG(DISTINCT COALESCE(error_template,error_class) IGNORE NULLS ORDER BY COALESCE(error_template,error_class)) AS error_classes
  FROM `pacific-plating-282708.sap_integration_v3.sap_import_error_detail_v3`
  GROUP BY order_item, period;
  CREATE TEMP TABLE _je AS
  SELECT U_OrderItem AS order_item, ARRAY_AGG(DISTINCT DocEntry ORDER BY DocEntry) AS docentries
  FROM `pacific-plating-282708.sap_integration_v3.vw_insurance_row_je_link`
  WHERE candidate_rank=1 GROUP BY U_OrderItem;

  CREATE TEMP TABLE _sent_order AS
  SELECT i.order_id,s.period,ARRAY_AGG(DISTINCT f ORDER BY f) files
  FROM _items i, UNNEST(i.order_items) oi JOIN _sent s ON s.order_item=oi, UNNEST(s.files) f
  GROUP BY i.order_id,s.period;
  CREATE TEMP TABLE _error_order AS
  SELECT i.order_id,e.period,ARRAY_AGG(DISTINCT x ORDER BY x) error_classes
  FROM _items i, UNNEST(i.order_items) oi JOIN _errors e ON e.order_item=oi, UNNEST(e.error_classes) x
  GROUP BY i.order_id,e.period;
  CREATE TEMP TABLE _je_order AS
  SELECT i.order_id,ARRAY_AGG(DISTINCT d ORDER BY d) docentries
  FROM _items i, UNNEST(i.order_items) oi JOIN _je j ON j.order_item=oi, UNNEST(j.docentries) d
  GROUP BY i.order_id;

  CREATE TEMP TABLE _classified AS
  SELECT m.charge_id,m.order_id,m.period,m.amount_thb,m.charge_date_ict,m.match_status,
    CASE
      WHEN m.match_status='AMBIGUOUS' THEN CONCAT('AMBIGUOUS_', COALESCE(m.ambiguity_reason,'UNSPECIFIED'))
      WHEN sp.paid_rows>0 THEN 'EXTRA_CHARGE_PERIOD_PAID'
      WHEN so.n_rows IS NULL THEN 'ORDER_NOT_IN_SAP'
      WHEN sp.pending_rows>0 THEN 'PERIOD_PENDING'
      WHEN sp.order_id IS NULL THEN 'PERIOD_ROW_MISSING'
      ELSE 'MATCHER_GAP'
    END AS class,
    CASE
      WHEN m.match_status='AMBIGUOUS' THEN m.ambiguity_reason
      WHEN sp.paid_rows>0 AND (i.has_parent OR i.has_variant) THEN 'ADDITIONAL_PREMIUM_OR_CHANGE_ORDER'
      WHEN sp.paid_rows>0 AND cc.successful_charge_count>1 AND UPPER(IFNULL(m.payment_option,'')) LIKE '%QR%' THEN 'DUPLICATE_QR_CANDIDATE'
      WHEN sp.paid_rows>0 AND cc.successful_charge_count>1 THEN 'CUSTOMER_DOUBLE_PAYMENT_CANDIDATE'
      WHEN sp.paid_rows>0 THEN 'UNKNOWN_EXTRA_CHARGE'
      WHEN so.n_rows IS NULL THEN 'NO_SAP_ORDER; inspect exclusion/validation/year/test/cancel path'
      WHEN sp.pending_rows>0 THEN 'SAP_PERIOD_PENDING'
      WHEN sp.order_id IS NULL THEN 'SAP_ORDER_PRESENT_PERIOD_ABSENT'
      ELSE 'PLAUSIBLE_SAP_ROW_REQUIRES_W3_FOLLOW_UP'
    END AS class_detail,
    m.ambiguity_reason, IFNULL(i.order_items,[]) AS order_items,
    IFNULL(sp.statuses,[]) AS sap_period_statuses, IFNULL(sp.docentries,[]) AS sap_period_docentries,
    se.order_id IS NOT NULL AS ever_sent,
    IFNULL(se.files,[]) AS sent_files,
    eo.order_id IS NOT NULL AS has_import_error,
    IFNULL(eo.error_classes,[]) AS import_error_classes,
    jo.order_id IS NOT NULL AS has_je_candidate,
    IFNULL(jo.docentries,[]) AS je_docentries,
    v_snapshot_ts AS source_snapshot_ts
  FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match` m
  LEFT JOIN `pacific-plating-282708.careos.careos_orders` o ON o.human_id=m.order_id
  LEFT JOIN _items i ON i.order_id=o.id
  LEFT JOIN _charge_counts cc ON cc.order_id=m.order_id AND cc.period=m.period
  LEFT JOIN _sap_order so ON so.order_id=m.order_id
  LEFT JOIN _sap_period sp ON sp.order_id=m.order_id AND sp.period=m.period
  LEFT JOIN _sent_order se ON se.order_id=o.id AND se.period=m.period
  LEFT JOIN _error_order eo ON eo.order_id=o.id AND eo.period=m.period
  LEFT JOIN _je_order jo ON jo.order_id=o.id
  WHERE m.match_status IN ('NO_SAP_DOC','AMBIGUOUS')
    AND m.charge_date_ict BETWEEN p_from AND p_to;

  ASSERT (SELECT COUNT(*) FROM _classified)=(SELECT COUNT(*) FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match` WHERE match_status IN ('NO_SAP_DOC','AMBIGUOUS') AND charge_date_ict BETWEEN p_from AND p_to)
    AS 'R1 population conservation failed';
  ASSERT NOT EXISTS (SELECT charge_id FROM _classified GROUP BY charge_id HAVING COUNT(*)!=1)
    AS 'R1 charge grain violated';

  BEGIN TRANSACTION;
    DELETE FROM `pacific-plating-282708.sap_integration_v3.recovery_missing_charge_class`
      WHERE charge_date_ict BETWEEN p_from AND p_to;
    INSERT INTO `pacific-plating-282708.sap_integration_v3.recovery_missing_charge_class`
    SELECT * FROM _classified;
  COMMIT TRANSACTION;
END;
