-- W7 read-only reconciliation. New v3 objects only; no interface or scheduler writes.
CREATE TABLE IF NOT EXISTS `pacific-plating-282708.sap_integration_v3.recon_cancel_sap_state` (
  order_id STRING, order_item STRING NOT NULL, cancel_date_ict DATE,
  cancel_basis STRING NOT NULL, flow STRING NOT NULL, payment_option STRING,
  total_periods INT64, paid_periods ARRAY<INT64>, paid_amount_sap NUMERIC,
  sap_cancel_docentries ARRAY<INT64>, sap_cancel_state STRING NOT NULL,
  import_error_class STRING, flags ARRAY<STRING>, superseding_order_item STRING,
  source_snapshot_ts TIMESTAMP NOT NULL
) CLUSTER BY sap_cancel_state, flow, order_item;

CREATE TABLE IF NOT EXISTS `pacific-plating-282708.sap_integration_v3.recon_cancel_sap_summary` (
  cancel_month STRING NOT NULL, flow STRING NOT NULL, sap_cancel_state STRING NOT NULL,
  item_count INT64 NOT NULL, paid_thb_not_reversed NUMERIC NOT NULL,
  source_snapshot_ts TIMESTAMP NOT NULL
) CLUSTER BY cancel_month, flow, sap_cancel_state;

CREATE OR REPLACE PROCEDURE `pacific-plating-282708.sap_integration_v3.sp_build_cancel_sap_recon`(
  p_from DATE,p_to DATE
)
BEGIN
  DECLARE v_snapshot_ts TIMESTAMP DEFAULT CURRENT_TIMESTAMP();
  ASSERT p_from IS NOT NULL AND p_to IS NOT NULL AND p_from<=p_to AS 'valid date range required';
  CREATE TEMP TABLE _cancelled AS
  SELECT d.order_id,d.order_item,DATE(d.cancel_time_effective,'Asia/Bangkok') cancel_date_ict,
    IF(d.cancel_time_effective IS NULL,'IS_CANCELLED_ONLY','CANCEL_TIME') cancel_basis,
    DATE(GREATEST(d.order_create_time,d.policy_start_date),'Asia/Bangkok') date_basis
  FROM `pacific-plating-282708.sap_integration_v3.stg_order_dim` d
  WHERE d.is_cancelled_effective
    AND (DATE(d.cancel_time_effective,'Asia/Bangkok') BETWEEN p_from AND p_to OR d.cancel_time_effective IS NULL);
  CREATE TEMP TABLE _careos_replacement AS
  SELECT c.order_item,
    ARRAY_AGG(DISTINCT noi.human_id IGNORE NULLS ORDER BY noi.human_id) replacement_order_items,
    COUNT(DISTINCT l.current_human_id) replacement_order_count,
    COUNTIF(cr.routing_decision IN ('ROUTE_RCB_CREDITSHELL','ROUTE_RCL_CREDIT_SHELL'))>0
      replacement_paid_by_credit_shell
  FROM _cancelled c
  JOIN `pacific-plating-282708.careos.cancelled_change_orders` l
    ON l.old_human_id=c.order_id
  LEFT JOIN `pacific-plating-282708.careos.careos_order_items` noi
    ON noi.human_id=CONCAT(l.current_human_id,SUBSTR(c.order_item,LENGTH(c.order_id)+1))
  LEFT JOIN `pacific-plating-282708.sap_integration_v3.vw_creditshell_flow_classification` cr
    ON cr.order_id=l.current_human_id AND cr.order_item=noi.human_id
  WHERE l.current_human_id IS NOT NULL
  GROUP BY c.order_item;
  CREATE TEMP TABLE _sap AS
  SELECT U_OrderItem order_item,DocEntry,SAFE_CAST(U_Period AS INT64) period,TransactionStatus status,
    CAST(U_ActualReceived AS NUMERIC) amount,TotalPeriods,PaymentChannel,RefOrder
  FROM `pacific-plating-282708.sap_integration_v3.sap_mirror_doc`
  WHERE U_OrderItem IS NOT NULL;
  CREATE TEMP TABLE _roll AS
  SELECT order_item,
    ARRAY_AGG(DISTINCT IF(status='Paid',period,NULL) IGNORE NULLS ORDER BY IF(status='Paid',period,NULL)) paid_periods,
    COALESCE(SUM(IF(status='Paid',amount,0)),0) paid_amount,
    ARRAY_AGG(DISTINCT IF(STARTS_WITH(status,'Cancelled'),DocEntry,NULL) IGNORE NULLS ORDER BY IF(STARTS_WITH(status,'Cancelled'),DocEntry,NULL)) cancel_docs,
    ARRAY_AGG(DISTINCT IF(STARTS_WITH(status,'Cancelled'),period,NULL) IGNORE NULLS) cancel_periods,
    COUNT(*) n_sap,COUNTIF(status IN ('Paid','Pending')) active_rows,
    ANY_VALUE(TotalPeriods HAVING MAX DocEntry) total_periods,
    ANY_VALUE(PaymentChannel HAVING MAX DocEntry) payment_option
  FROM _sap GROUP BY order_item;
  CREATE TEMP TABLE _err AS
  SELECT order_item,
    ARRAY_AGG(CASE
      WHEN LOWER(CONCAT(IFNULL(error_template,''),' ',IFNULL(error_message_raw,''))) LIKE '%already%cancel%' THEN 'ALREADY_CANCELLED'
      WHEN LOWER(CONCAT(IFNULL(error_template,''),' ',IFNULL(error_message_raw,''))) LIKE '%paid%not%post%' THEN 'PAID_NOT_POSTED'
      WHEN LOWER(CONCAT(IFNULL(error_template,''),' ',IFNULL(error_message_raw,''))) LIKE '%end%totalperiod%' THEN 'MUST_END_AT_TOTALPERIOD'
      WHEN LOWER(CONCAT(IFNULL(error_template,''),' ',IFNULL(error_message_raw,''))) LIKE '%duplicate%' THEN 'DUPLICATE'
      ELSE 'OTHER' END ORDER BY parsed_at DESC LIMIT 1)[OFFSET(0)] error_class
  FROM `pacific-plating-282708.sap_integration_v3.sap_import_error_detail_v3`
  WHERE order_item IS NOT NULL GROUP BY order_item;
  CREATE TEMP TABLE _err_order AS
  SELECT REGEXP_EXTRACT(order_item,r'^(L[0-9]+)') order_id,
    ARRAY_AGG(CASE
      WHEN LOWER(CONCAT(IFNULL(error_template,''),' ',IFNULL(error_message_raw,''))) LIKE '%already%cancel%' THEN 'ALREADY_CANCELLED'
      WHEN LOWER(CONCAT(IFNULL(error_template,''),' ',IFNULL(error_message_raw,''))) LIKE '%paid%not%post%' THEN 'PAID_NOT_POSTED'
      WHEN LOWER(CONCAT(IFNULL(error_template,''),' ',IFNULL(error_message_raw,''))) LIKE '%end%totalperiod%' THEN 'MUST_END_AT_TOTALPERIOD'
      WHEN LOWER(CONCAT(IFNULL(error_template,''),' ',IFNULL(error_message_raw,''))) LIKE '%duplicate%' THEN 'DUPLICATE' ELSE 'OTHER' END
      ORDER BY parsed_at DESC LIMIT 1)[OFFSET(0)] error_class
  FROM `pacific-plating-282708.sap_integration_v3.sap_import_error_detail_v3`
  WHERE order_item IS NOT NULL GROUP BY order_id;
  CREATE TEMP TABLE _out AS
  SELECT c.order_id,c.order_item,c.cancel_date_ict,c.cancel_basis,
    CASE WHEN cr.replacement_paid_by_credit_shell THEN 'CREDIT_SHELL_REPLACEMENT'
      WHEN cr.replacement_order_count>0 THEN 'CHANGE_ORDER_CANCEL'
      ELSE 'PLAIN_CANCEL' END flow,
    r.payment_option,r.total_periods,IFNULL(r.paid_periods,[]) paid_periods,r.paid_amount paid_amount_sap,
    IFNULL(r.cancel_docs,[]) sap_cancel_docentries,
    CASE
      WHEN EXTRACT(YEAR FROM c.date_basis)<=2024 THEN 'OUT_OF_SCOPE_YEAR'
      WHEN r.n_sap IS NULL THEN 'NOT_IN_SAP'
      WHEN ARRAY_LENGTH(IFNULL(r.paid_periods,[]))>0 AND (SELECT COUNT(*) FROM UNNEST(r.paid_periods) p WHERE p IN UNNEST(IFNULL(r.cancel_periods,[])))=ARRAY_LENGTH(r.paid_periods) THEN 'CANCELLED_IN_SAP'
      WHEN ARRAY_LENGTH(IFNULL(r.cancel_docs,[]))>0 THEN 'PARTIALLY_CANCELLED'
      WHEN COALESCE(e.error_class,eo.error_class) IS NOT NULL THEN 'CANCEL_REJECTED'
      ELSE 'ACTIVE_IN_SAP' END sap_cancel_state,
    COALESCE(e.error_class,eo.error_class) import_error_class,
    ARRAY(SELECT flag FROM UNNEST([
      IF(c.cancel_date_ict IS NULL,'CANCEL_DATE_MISSING',NULL),
      IF(EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match` m WHERE m.order_id=c.order_id AND m.match_status='NO_SAP_DOC') AND EXISTS(SELECT 1 FROM _sap s WHERE s.order_item=c.order_item AND s.status='Pending'),'PAID_NOT_POSTED_BEFORE_CANCEL',NULL),
      IF(cr.replacement_order_count>0,'CHANGE_ORDER_CHAIN',NULL),
      IF(EXISTS(SELECT 1 FROM _sap s WHERE s.order_item=c.order_item AND STARTS_WITH(s.status,'Cancelled') AND (s.amount<0 OR s.RefOrder IS NOT NULL)),'REFUND_PRESENT',NULL)
    ]) flag WHERE flag IS NOT NULL) flags,
    IF(ARRAY_LENGTH(IFNULL(cr.replacement_order_items,[]))=1,cr.replacement_order_items[OFFSET(0)],NULL)
      superseding_order_item,v_snapshot_ts source_snapshot_ts
  FROM _cancelled c LEFT JOIN _roll r USING(order_item)
  LEFT JOIN _careos_replacement cr USING(order_item)
  LEFT JOIN _err e USING(order_item) LEFT JOIN _err_order eo USING(order_id);
  ASSERT NOT EXISTS(SELECT order_item FROM _out GROUP BY order_item HAVING COUNT(*)!=1) AS 'cancel item grain violated';
  BEGIN TRANSACTION;
    DELETE FROM `pacific-plating-282708.sap_integration_v3.recon_cancel_sap_state` WHERE TRUE;
    INSERT INTO `pacific-plating-282708.sap_integration_v3.recon_cancel_sap_state` SELECT * FROM _out;
    DELETE FROM `pacific-plating-282708.sap_integration_v3.recon_cancel_sap_summary` WHERE TRUE;
    INSERT INTO `pacific-plating-282708.sap_integration_v3.recon_cancel_sap_summary`
    SELECT COALESCE(FORMAT_DATE('%Y-%m',cancel_date_ict),'DATE_MISSING'),flow,sap_cancel_state,
      COUNT(*),SUM(IF(sap_cancel_state IN ('CANCELLED_IN_SAP','NOT_IN_SAP','OUT_OF_SCOPE_YEAR'),0,paid_amount_sap)),v_snapshot_ts
    FROM _out GROUP BY 1,2,3;
  COMMIT TRANSACTION;
END;
