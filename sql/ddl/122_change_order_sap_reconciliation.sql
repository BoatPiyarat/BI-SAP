-- Batch 6 Step A: CareOS-only change-order chain reconciliation.
-- New v3 objects only. No legacy view, scheduler, or interface mutation.
CREATE TABLE IF NOT EXISTS `pacific-plating-282708.sap_integration_v3.recon_change_order_sap_state` (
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

CREATE OR REPLACE PROCEDURE `pacific-plating-282708.sap_integration_v3.sp_build_change_order_sap_recon`(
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
  FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match` m,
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
    DELETE FROM `pacific-plating-282708.sap_integration_v3.recon_change_order_sap_state` WHERE TRUE;
    INSERT INTO `pacific-plating-282708.sap_integration_v3.recon_change_order_sap_state`
    SELECT * FROM _out;
  COMMIT TRANSACTION;
END;
