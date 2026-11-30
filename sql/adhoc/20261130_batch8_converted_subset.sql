WITH base_orders AS (
 SELECT DISTINCT o.human_id order_id,o.lead,o.lead_id
 FROM `pacific-plating-282708.careos.careos_orders` o
 JOIN `pacific-plating-282708.careos.carepay_transactions` t ON o.payment=CONCAT('transactions/',t.id)
 JOIN `pacific-plating-282708.careos.carepay_charges` c ON c.transaction_id=t.id AND c.status='SUCCESSFUL'
  AND DATE(COALESCE(c.payment_date,c.create_time),'Asia/Bangkok') BETWEEN '2026-11-01' AND '2026-11-30'
 WHERE o.delete_time IS NULL AND DATE(o.create_time,'Asia/Bangkok') BETWEEN '2026-09-01' AND '2026-11-30' AND o.human_id LIKE 'L%'
  AND EXISTS (SELECT 1 FROM `pacific-plating-282708.careos.careos_order_items` i WHERE i.order_id=o.id AND i.delete_time IS NULL AND NOT(i.is_cancelled IS TRUE OR i.cancel_time IS NOT NULL))
  AND NOT EXISTS (SELECT 1 FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` s WHERE REGEXP_REPLACE(s.U_OrderID,r'^C#','')=o.human_id)
), purchased AS (
 SELECT DISTINCT lead_id FROM `pacific-plating-282708.careos.careos_lead_status_logs`
 WHERE DATE(create_time) BETWEEN '2026-11-29' AND '2026-11-30' AND status_to='LEAD_STATUS_PURCHASED'
)
SELECT COUNT(*) orders,ARRAY_AGG(order_id ORDER BY order_id LIMIT 3) samples
FROM base_orders b JOIN purchased p ON p.lead_id IN (b.lead,b.lead_id,REGEXP_EXTRACT(b.lead,r'([^/]+)$'));
