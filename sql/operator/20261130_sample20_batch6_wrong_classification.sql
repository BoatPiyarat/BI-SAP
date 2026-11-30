WITH sample AS (
 SELECT * FROM `pacific-plating-282708.sap_integration_v3.recon_change_order_sap_state`
 WHERE change_month='2026-11' AND new_sap_state='PAID_WRONG_AMOUNT_OR_CHANNEL' AND NOT in_transit
 QUALIFY ROW_NUMBER() OVER(ORDER BY FARM_FINGERPRINT(CONCAT(old_order_item,'|BATCH8-SAMPLE-20261130')))<=20
), sap AS (
 SELECT s.new_order_item,ARRAY_AGG(STRUCT(m.U_Period AS Period,m.TransactionStatus,m.U_ActualReceived,m.PaymentChannel,m.DocEntry) ORDER BY m.U_Period,m.DocEntry) sap_rows,
  SUM(IF(m.TransactionStatus='Paid',m.U_ActualReceived,0)) row_paid_thb,
  ARRAY_AGG(DISTINCT IF(m.TransactionStatus='Paid',m.PaymentChannel,NULL) IGNORE NULLS) paid_channels
 FROM sample s JOIN `pacific-plating-282708.sap_integration_v3.sap_mirror_doc` m ON m.U_OrderItem=s.new_order_item GROUP BY s.new_order_item
), verdict AS (
 SELECT s.*,p.sap_rows,p.paid_channels,p.row_paid_thb,
  CASE
   WHEN s.funding_class='FUNDING_NOT_PROVEN' OR s.expected_new_channel IS NULL THEN 'OVER_STRICT_OR_UNPROVEN'
   WHEN ABS(p.row_paid_thb-s.funded_total_thb)<=0.01 AND EXISTS(SELECT 1 FROM UNNEST(p.paid_channels) ch WHERE REGEXP_REPLACE(REGEXP_REPLACE(UPPER(ch),r'[^A-Z0-9]',''),r'^RCB','')=REGEXP_REPLACE(REGEXP_REPLACE(UPPER(s.expected_new_channel),r'[^A-Z0-9]',''),r'^RCB','')) THEN 'OVER_STRICT_CHANNEL_SPELLING'
   WHEN NOT EXISTS(SELECT 1 FROM UNNEST(p.paid_channels) ch WHERE REGEXP_REPLACE(REGEXP_REPLACE(UPPER(ch),r'[^A-Z0-9]',''),r'^RCB','')=REGEXP_REPLACE(REGEXP_REPLACE(UPPER(s.expected_new_channel),r'[^A-Z0-9]',''),r'^RCB','')) THEN 'GENUINE_CHANNEL_ERROR'
   WHEN ABS(p.row_paid_thb-s.funded_total_thb)>0.01 THEN 'GENUINE_AMOUNT_ERROR'
   ELSE 'OVER_STRICT_OR_UNPROVEN' END sample_verdict
 FROM sample s JOIN sap p USING(new_order_item)
)
SELECT 'SUMMARY' result_type,TO_JSON_STRING(STRUCT(sample_verdict,COUNT(*) AS chains)) result FROM verdict GROUP BY sample_verdict
UNION ALL
SELECT 'ROW',TO_JSON_STRING(STRUCT(old_order_item,new_order_item,funding_class,credit_shell_carried_thb,additional_charge_thb,refund_thb,funded_total_thb,new_sap_paid_thb,row_paid_thb,expected_new_channel,paid_channels,sample_verdict,sap_rows)) FROM verdict;
