-- W7c isolated v2 reconciliation variants.
-- New v3 objects only; no scheduler, interface, or existing-object replacement.
-- The already-deployed sp_build_recovery_missing_charge_class_v2 remains sourced from
-- recon_charge_sap_match_v2 and writes recovery_missing_charge_class_v2 (DDL 123).

-- W7 read-only reconciliation. New v3 objects only; no interface or scheduler writes.
CREATE TABLE IF NOT EXISTS `pacific-plating-282708.sap_integration_v3.recon_cancel_sap_state_v2` (
  order_id STRING, order_item STRING NOT NULL, cancel_date_ict DATE,
  cancel_basis STRING NOT NULL, flow STRING NOT NULL, payment_option STRING,
  total_periods INT64, paid_periods ARRAY<INT64>, paid_amount_sap NUMERIC,
  sap_cancel_docentries ARRAY<INT64>, sap_cancel_state STRING NOT NULL,
  import_error_class STRING, flags ARRAY<STRING>, superseding_order_item STRING,
  source_snapshot_ts TIMESTAMP NOT NULL
) CLUSTER BY sap_cancel_state, flow, order_item;

CREATE TABLE IF NOT EXISTS `pacific-plating-282708.sap_integration_v3.recon_cancel_sap_summary_v2` (
  cancel_month STRING NOT NULL, flow STRING NOT NULL, sap_cancel_state STRING NOT NULL,
  item_count INT64 NOT NULL, paid_thb_not_reversed NUMERIC NOT NULL,
  source_snapshot_ts TIMESTAMP NOT NULL
) CLUSTER BY cancel_month, flow, sap_cancel_state;

CREATE OR REPLACE PROCEDURE `pacific-plating-282708.sap_integration_v3.sp_build_cancel_sap_recon_v2`(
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
  SELECT U_OrderItem order_item,U_OrderID order_id,DocEntry,SAFE_CAST(U_Period AS INT64) period,TransactionStatus status,
    CAST(U_ActualReceived AS NUMERIC) amount,TotalPeriods,PaymentChannel,RefOrder
  FROM `pacific-plating-282708.sap_integration_v3.sap_mirror_doc`
  WHERE U_OrderItem IS NOT NULL;
  CREATE TEMP TABLE _roll AS
  SELECT order_item,
    ARRAY_AGG(DISTINCT IF(status='Paid',period,NULL) IGNORE NULLS ORDER BY IF(status='Paid',period,NULL)) paid_periods,
    COALESCE(SUM(IF(status='Paid',amount,0)),0) paid_amount,
    ARRAY_AGG(DISTINCT IF(STARTS_WITH(status,'Cancelled'),DocEntry,NULL) IGNORE NULLS ORDER BY IF(STARTS_WITH(status,'Cancelled'),DocEntry,NULL)) cancel_docs,
    ARRAY_AGG(DISTINCT IF(STARTS_WITH(status,'Cancelled'),period,NULL) IGNORE NULLS) cancel_periods,
    COUNT(*) n_sap,COUNTIF(STARTS_WITH(order_id,'C#')) c_rows,COUNTIF(status IN ('Paid','Pending')) active_rows,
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
      WHEN ARRAY_LENGTH(IFNULL(r.cancel_docs,[]))>0
        AND NOT (ARRAY_LENGTH(IFNULL(r.paid_periods,[]))>0 AND (SELECT COUNT(*) FROM UNNEST(r.paid_periods) p WHERE p IN UNNEST(IFNULL(r.cancel_periods,[])))=ARRAY_LENGTH(r.paid_periods)) THEN 'PARTIALLY_CANCELLED'
      WHEN COALESCE(r.c_rows,0)>0 THEN 'CANCELLED_IN_SAP'
      WHEN ARRAY_LENGTH(IFNULL(r.paid_periods,[]))>0 AND (SELECT COUNT(*) FROM UNNEST(r.paid_periods) p WHERE p IN UNNEST(IFNULL(r.cancel_periods,[])))=ARRAY_LENGTH(r.paid_periods) THEN 'CANCELLED_IN_SAP'
      WHEN COALESCE(e.error_class,eo.error_class) IS NOT NULL THEN 'CANCEL_REJECTED'
      ELSE 'ACTIVE_IN_SAP' END sap_cancel_state,
    COALESCE(e.error_class,eo.error_class) import_error_class,
    ARRAY(SELECT flag FROM UNNEST([
      IF(c.cancel_date_ict IS NULL,'CANCEL_DATE_MISSING',NULL),
      IF(EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match_v2` m WHERE m.order_id=c.order_id AND m.match_status='NO_SAP_DOC') AND EXISTS(SELECT 1 FROM _sap s WHERE s.order_item=c.order_item AND s.status='Pending'),'PAID_NOT_POSTED_BEFORE_CANCEL',NULL),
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
    DELETE FROM `pacific-plating-282708.sap_integration_v3.recon_cancel_sap_state_v2` WHERE TRUE;
    INSERT INTO `pacific-plating-282708.sap_integration_v3.recon_cancel_sap_state_v2` SELECT * FROM _out;
    DELETE FROM `pacific-plating-282708.sap_integration_v3.recon_cancel_sap_summary_v2` WHERE TRUE;
    INSERT INTO `pacific-plating-282708.sap_integration_v3.recon_cancel_sap_summary_v2`
    SELECT COALESCE(FORMAT_DATE('%Y-%m',cancel_date_ict),'DATE_MISSING'),flow,sap_cancel_state,
      COUNT(*),SUM(IF(sap_cancel_state IN ('CANCELLED_IN_SAP','NOT_IN_SAP','OUT_OF_SCOPE_YEAR'),0,paid_amount_sap)),v_snapshot_ts
    FROM _out GROUP BY 1,2,3;
  COMMIT TRANSACTION;
END;


-- Batch 6 Step A: CareOS-only change-order chain reconciliation.
-- New v3 objects only. No legacy view, scheduler, or interface mutation.
CREATE TABLE IF NOT EXISTS `pacific-plating-282708.sap_integration_v3.recon_change_order_sap_state_v2` (
  old_order_id STRING NOT NULL,
  old_order_item STRING NOT NULL,
  new_order_id STRING NOT NULL,
  new_order_item STRING,
  change_date_ict DATE NOT NULL,
  change_month STRING NOT NULL,
  payment_option STRING,
  funding_class STRING NOT NULL,
  credit_shell_carried_thb NUMERIC NOT NULL,
  additional_charge_thb NUMERIC NOT NULL,
  refund_thb NUMERIC NOT NULL,
  funded_total_thb NUMERIC NOT NULL,
  old_sap_state STRING NOT NULL,
  old_sap_paid_thb NUMERIC NOT NULL,
  new_sap_state STRING NOT NULL,
  new_sap_paid_thb NUMERIC NOT NULL,
  expected_new_channel STRING,
  latest_import_error_class STRING,
  in_transit BOOL NOT NULL,
  source_snapshot_ts TIMESTAMP NOT NULL
) CLUSTER BY change_month, old_sap_state, new_sap_state, old_order_item;

CREATE OR REPLACE PROCEDURE `pacific-plating-282708.sap_integration_v3.sp_build_change_order_sap_recon_v2`(
  p_from DATE, p_to DATE
)
BEGIN
  DECLARE v_snapshot_ts TIMESTAMP DEFAULT CURRENT_TIMESTAMP();
  ASSERT p_from IS NOT NULL AND p_to IS NOT NULL AND p_from <= p_to
    AS 'valid date range required';

  CREATE TEMP TABLE _links AS
  SELECT DISTINCT l.old_human_id old_order_id, l.current_human_id new_order_id
  FROM `pacific-plating-282708.careos.cancelled_change_orders` l
  WHERE l.old_human_id IS NOT NULL AND l.current_human_id IS NOT NULL;

  -- Same CareOS item evidence as W7b: preserve the old suffix and require an actual replacement item.
  CREATE TEMP TABLE _chains AS
  SELECT l.old_order_id, oi.human_id old_order_item, l.new_order_id,
    ni.human_id new_order_item,
    DATE(oi.cancel_time,'Asia/Bangkok') old_cancel_date,
    DATE(ni.create_time,'Asia/Bangkok') new_item_create_date,
    DATE(new_order.create_time,'Asia/Bangkok') new_order_create_date,
    t.payment_option,
    CAST(COALESCE(ni.credit_used,0) AS NUMERIC)/100 credit_shell_carried_thb
  FROM _links l
  JOIN `pacific-plating-282708.careos.careos_order_items` oi
    ON oi.human_id LIKE CONCAT(l.old_order_id,'-%')
  LEFT JOIN `pacific-plating-282708.careos.careos_order_items` ni
    ON ni.human_id=CONCAT(l.new_order_id,SUBSTR(oi.human_id,LENGTH(l.old_order_id)+1))
  LEFT JOIN `pacific-plating-282708.careos.careos_orders` new_order
    ON new_order.human_id=l.new_order_id
  LEFT JOIN `pacific-plating-282708.careos.carepay_transactions` t
    ON new_order.payment=CONCAT('transactions/',t.id)
  WHERE GREATEST(
      COALESCE(DATE(oi.cancel_time,'Asia/Bangkok'),DATE '0001-01-01'),
      COALESCE(DATE(ni.create_time,'Asia/Bangkok'),DATE '0001-01-01'),
      COALESCE(DATE(new_order.create_time,'Asia/Bangkok'),DATE '0001-01-01')) BETWEEN p_from AND p_to;

  CREATE TEMP TABLE _sap AS
  SELECT U_OrderItem order_item,
    COUNT(*) n_rows,
    COUNTIF(STARTS_WITH(TransactionStatus,'Cancelled') OR STARTS_WITH(U_OrderID,'C#')) cancel_rows,
    COUNTIF(TransactionStatus IN ('Paid','Pending')) active_rows,
    COUNTIF(TransactionStatus='Pending') pending_rows,
    COUNTIF(TransactionStatus='Paid') paid_rows,
    CAST(COALESCE(SUM(IF(TransactionStatus='Paid',U_ActualReceived,0)),0) AS NUMERIC) paid_thb,
    ARRAY_AGG(DISTINCT IF(TransactionStatus='Paid',PaymentChannel,NULL) IGNORE NULLS) paid_channels
  FROM `pacific-plating-282708.sap_integration_v3.sap_mirror_doc`
  WHERE U_OrderItem IS NOT NULL
  GROUP BY U_OrderItem;

  -- Charge money is item-owned only when W3 explicitly mapped that charge to this exact item.
  CREATE TEMP TABLE _item_charge AS
  SELECT item order_item, SUM(m.amount_thb) additional_charge_thb
  FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match_v2` m,
    UNNEST(m.sap_order_items) item
  WHERE m.charge_date_ict BETWEEN p_from AND p_to
    AND ARRAY_LENGTH(m.sap_order_items)=1
  GROUP BY item;

  CREATE TEMP TABLE _refund AS
  SELECT o.human_id order_id,
    CAST(COALESCE(SUM(IF(r.status='SUCCESSFUL',r.amount,0)),0) AS NUMERIC)/100 refund_thb
  FROM `pacific-plating-282708.careos.careos_orders` o
  LEFT JOIN `pacific-plating-282708.careos.carepay_transactions` t
    ON o.payment=CONCAT('transactions/',t.id)
  LEFT JOIN `pacific-plating-282708.careos.carepay_refunds` r
    ON r.transaction_id=t.id AND r.delete_time IS NULL
  WHERE DATE(o.create_time,'Asia/Bangkok')>=DATE_SUB(p_from,INTERVAL 1 YEAR)
  GROUP BY o.human_id;

  CREATE TEMP TABLE _err AS
  SELECT order_item,
    ARRAY_AGG(error_class ORDER BY parsed_at DESC LIMIT 1)[OFFSET(0)] error_class
  FROM `pacific-plating-282708.sap_integration_v3.sap_import_error_detail_v3`
  WHERE order_item IS NOT NULL
  GROUP BY order_item;

  CREATE TEMP TABLE _out AS
  SELECT c.old_order_id,c.old_order_item,c.new_order_id,c.new_order_item,
    GREATEST(COALESCE(c.old_cancel_date,DATE '0001-01-01'),
      COALESCE(c.new_item_create_date,DATE '0001-01-01'),
      COALESCE(c.new_order_create_date,DATE '0001-01-01')) change_date_ict,
    FORMAT_DATE('%Y-%m',GREATEST(COALESCE(c.old_cancel_date,DATE '0001-01-01'),
      COALESCE(c.new_item_create_date,DATE '0001-01-01'),
      COALESCE(c.new_order_create_date,DATE '0001-01-01'))) change_month,
    c.payment_option,
    CASE
      WHEN c.credit_shell_carried_thb>0 AND COALESCE(ic.additional_charge_thb,0)>0 THEN 'CREDIT_SHELL_PLUS_ADDITIONAL_CHARGE'
      WHEN c.credit_shell_carried_thb>0 THEN 'CREDIT_SHELL_CARRIED_OVER'
      WHEN COALESCE(ic.additional_charge_thb,0)>0 THEN 'ADDITIONAL_CHARGE'
      WHEN COALESCE(r.refund_thb,0)>0 THEN 'REFUND'
      ELSE 'FUNDING_NOT_PROVEN' END funding_class,
    c.credit_shell_carried_thb,
    COALESCE(ic.additional_charge_thb,0) additional_charge_thb,
    COALESCE(r.refund_thb,0) refund_thb,
    c.credit_shell_carried_thb+COALESCE(ic.additional_charge_thb,0)-COALESCE(r.refund_thb,0) funded_total_thb,
    CASE WHEN os.n_rows IS NULL THEN 'NOT_IN_SAP'
      WHEN os.cancel_rows>0 THEN 'CANCELLED_WITH_C_ROWS'
      ELSE 'STILL_ACTIVE' END old_sap_state,
    COALESCE(os.paid_thb,0) old_sap_paid_thb,
    CASE WHEN ns.n_rows IS NULL THEN 'NOT_IN_SAP'
      WHEN ns.paid_rows=0 AND ns.pending_rows>0 THEN 'CREATED_PENDING'
      WHEN ns.paid_rows>0 AND ABS(ns.paid_thb-(c.credit_shell_carried_thb+COALESCE(ic.additional_charge_thb,0)-COALESCE(r.refund_thb,0)))<=0.01
        AND EXISTS(SELECT 1 FROM UNNEST(ns.paid_channels) ch WHERE ch=vr.target_payment_channel)
        THEN 'PAID_CORRECTLY'
      WHEN ns.paid_rows>0 THEN 'PAID_WRONG_AMOUNT_OR_CHANNEL'
      ELSE 'CREATED_PENDING' END new_sap_state,
    COALESCE(ns.paid_thb,0) new_sap_paid_thb,
    vr.target_payment_channel expected_new_channel,
    COALESCE(ne.error_class,oe.error_class) latest_import_error_class,
    GREATEST(COALESCE(c.old_cancel_date,DATE '0001-01-01'),
      COALESCE(c.new_item_create_date,DATE '0001-01-01'),
      COALESCE(c.new_order_create_date,DATE '0001-01-01')) >= DATE_SUB(CURRENT_DATE('Asia/Bangkok'),INTERVAL 2 DAY) in_transit,
    v_snapshot_ts source_snapshot_ts
  FROM _chains c
  LEFT JOIN _sap os ON os.order_item=c.old_order_item
  LEFT JOIN _sap ns ON ns.order_item=c.new_order_item
  LEFT JOIN _item_charge ic ON ic.order_item=c.new_order_item
  LEFT JOIN _refund r ON r.order_id=c.new_order_id
  LEFT JOIN `pacific-plating-282708.sap_integration_v3.vw_creditshell_routing_ready` vr
    ON vr.order_id=c.new_order_id AND vr.order_item=c.new_order_item
  LEFT JOIN _err oe ON oe.order_item=c.old_order_item
  LEFT JOIN _err ne ON ne.order_item=c.new_order_item;

  ASSERT NOT EXISTS(
    SELECT old_order_item,new_order_id FROM _out
    GROUP BY old_order_item,new_order_id HAVING COUNT(*)!=1)
    AS 'change chain grain violated';
  BEGIN TRANSACTION;
    DELETE FROM `pacific-plating-282708.sap_integration_v3.recon_change_order_sap_state_v2` WHERE TRUE;
    INSERT INTO `pacific-plating-282708.sap_integration_v3.recon_change_order_sap_state_v2`
    SELECT * FROM _out;
  COMMIT TRANSACTION;
END;
