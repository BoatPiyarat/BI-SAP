WITH s AS (
 SELECT * FROM `pacific-plating-282708.sap_integration_v3.recovery_groupa_subclass`
 WHERE snapshot_id='R2B-20261201-GROUPA-CLASS-V1'
), totals AS (
 SELECT subclass,COUNT(*) charges,SUM(amount_thb) amount_thb,
  ARRAY_AGG(DISTINCT order_id ORDER BY order_id LIMIT 5) examples
 FROM s GROUP BY subclass
), months AS (
 SELECT subclass,FORMAT_DATE('%Y-%m',charge_date_ict) month,COUNT(*) charges,SUM(amount_thb) amount_thb
 FROM s GROUP BY subclass,month
), p AS (
 SELECT flow,motor_group,payment_route,SUM(second_doc_count) second_docs,
  SUM(second_item_count) second_items,SUM(second_amount_thb) amount_thb,
  ARRAY_CONCAT_AGG(example_order_ids LIMIT 1) examples
 FROM `pacific-plating-282708.sap_integration_v3.recovery_groupa_precedent`
 WHERE snapshot_id='R2B-20261201-GROUPA-PRECEDENT-V1'
 GROUP BY flow,motor_group,payment_route
)
SELECT TO_JSON_STRING(STRUCT(
 (SELECT ARRAY_AGG(t ORDER BY subclass) FROM totals t) AS subclass_totals,
 (SELECT ARRAY_AGG(m ORDER BY subclass,month) FROM months m) AS subclass_months,
 (SELECT ARRAY_AGG(p ORDER BY flow,motor_group,payment_route) FROM p) AS precedent_flows
)) report;
