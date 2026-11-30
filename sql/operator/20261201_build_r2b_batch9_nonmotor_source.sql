CREATE TABLE `pacific-plating-282708.sap_integration_v3.r2b_batch9_nonmotor_source_20261201`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
WITH ranked AS (
  SELECT h.*,
    ROW_NUMBER() OVER(PARTITION BY h.OrderItem,SAFE_CAST(h.Period AS INT64)
      ORDER BY IF(NULLIF(h.InvoiceNo,'') IS NULL,2,1),
        SAFE.PARSE_DATE('%d%m%Y',h.PaymentDate) DESC,TO_JSON_STRING(h) DESC) rn
  FROM `pacific-plating-282708.sap_data_engineer.RCL_HEALTH` h
  WHERE h.OrderItem IN (SELECT order_item
    FROM `pacific-plating-282708.sap_integration_v3.r2b_batch9_target_20261201`
    WHERE route='NONMOTOR')
), source AS (
  SELECT * EXCEPT(rn) FROM ranked WHERE rn=1
), valid_items AS (
  SELECT OrderItem FROM source GROUP BY OrderItem
  HAVING COUNT(*)=MAX(SAFE_CAST(TotalPeriods AS INT64))
    AND COUNT(DISTINCT SAFE_CAST(Period AS INT64))=MAX(SAFE_CAST(TotalPeriods AS INT64))
    AND MIN(SAFE_CAST(Period AS INT64))=1
    AND MAX(SAFE_CAST(Period AS INT64))=MAX(SAFE_CAST(TotalPeriods AS INT64))
)
SELECT s.* REPLACE(
    CASE WHEN t.charge_id IS NOT NULL THEN FORMAT_DATE('%d%m%Y',t.charge_date_ict)
      ELSE s.PaymentDate END AS PaymentDate,
    '01122026' AS BatchRunDate,
    REGEXP_REPLACE(s.OrderID,r'^C#','') AS OrderID,
    CASE LOWER(s.TransactionStatus) WHEN 'paid' THEN 'Paid'
      WHEN 'pending' THEN 'Pending' ELSE s.TransactionStatus END AS TransactionStatus),
  t.charge_id,t.amount_thb source_amount_thb,t.charge_date_ict real_charge_date,
  IF(t.charge_id IS NULL,'MIRRORED_CONTEXT','NEW_POSTING') row_role
FROM source s JOIN valid_items USING(OrderItem)
LEFT JOIN `pacific-plating-282708.sap_integration_v3.r2b_batch9_target_20261201` t
  ON t.route='NONMOTOR' AND t.order_item=s.OrderItem
  AND t.period=SAFE_CAST(s.Period AS INT64);

ASSERT NOT EXISTS(SELECT 1
  FROM `pacific-plating-282708.sap_integration_v3.r2b_batch9_nonmotor_source_20261201`
  GROUP BY OrderItem,Period HAVING COUNT(*)!=1) AS 'Duplicate source period';
