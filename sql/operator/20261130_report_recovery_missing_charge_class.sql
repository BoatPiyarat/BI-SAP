-- Phase R1 read-only report. Five order-id samples per month/class are customer-free.
SELECT FORMAT_DATE('%Y-%m',charge_date_ict) AS month,class,
  COUNT(*) AS charge_count,ROUND(SUM(amount_thb),2) AS amount_thb,
  ARRAY_AGG(DISTINCT order_id ORDER BY order_id LIMIT 5) AS sample_order_ids,
  MAX(source_snapshot_ts) AS source_snapshot_ts
FROM `pacific-plating-282708.sap_integration_v3.recovery_missing_charge_class`
GROUP BY month,class ORDER BY month,class;
