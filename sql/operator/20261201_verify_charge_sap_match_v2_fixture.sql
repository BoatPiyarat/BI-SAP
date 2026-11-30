-- Customer-free W3d period-total fixtures.
CREATE TEMP TABLE charges(charge_id STRING,order_id STRING,period INT64,amount_thb NUMERIC,charge_date DATE);
INSERT INTO charges VALUES
('FXP1','FX-PERIOD-DOCS',1,600,DATE '2026-01-20'),
('FXP2A','FX-TWO-CHARGES',1,400,DATE '2026-02-01'),
('FXP2B','FX-TWO-CHARGES',1,600,DATE '2026-02-02'),
('FXL-A','FX-L809-SHAPE',1,22170,DATE '2026-03-01'),
('FXL-B','FX-L809-SHAPE',1,4776,DATE '2026-03-02');
CREATE TEMP TABLE paid(docentry INT64,order_id STRING,order_item STRING,period INT64,amount_thb NUMERIC,payment_date DATE);
INSERT INTO paid VALUES
(1,'FX-PERIOD-DOCS','FX-PERIOD-DOCS-M1',1,100,DATE '2026-01-01'),
(2,'FX-PERIOD-DOCS','FX-PERIOD-DOCS-V1',1,200,DATE '2026-01-15'),
(3,'FX-PERIOD-DOCS','FX-PERIOD-DOCS-X1',1,300,DATE '2026-02-01'),
(4,'FX-TWO-CHARGES','FX-TWO-CHARGES-1',1,1000,DATE '2026-02-20'),
(5,'FX-L809-SHAPE','FX-L809-SHAPE-1',1,22170,DATE '2026-03-01');
CREATE TEMP TABLE cells AS
SELECT c.order_id,c.period,SUM(c.amount_thb) careos_sum,COALESCE(ANY_VALUE(p.sap_paid_sum),0) sap_paid_sum,
CASE WHEN ANY_VALUE(p.order_id) IS NULL THEN 'NO_SAP_PAID'
 WHEN ABS(SUM(c.amount_thb)-ANY_VALUE(p.sap_paid_sum))<=10 THEN 'RECONCILED'
 WHEN SUM(c.amount_thb)>ANY_VALUE(p.sap_paid_sum) THEN 'CAREOS_GT_SAP' ELSE 'SAP_GT_CAREOS' END period_state
FROM charges c LEFT JOIN (SELECT order_id,period,SUM(amount_thb) sap_paid_sum FROM paid GROUP BY order_id,period) p USING(order_id,period)
GROUP BY c.order_id,c.period;
ASSERT (SELECT careos_sum=600 AND sap_paid_sum=600 AND period_state='RECONCILED' FROM cells WHERE order_id='FX-PERIOD-DOCS') AS 'one charge versus three cross-item/date SAP docs failed';
ASSERT (SELECT careos_sum=1000 AND sap_paid_sum=1000 AND period_state='RECONCILED' FROM cells WHERE order_id='FX-TWO-CHARGES') AS 'two charges versus one summed SAP doc failed';
ASSERT (SELECT careos_sum=26946 AND sap_paid_sum=22170 AND period_state='CAREOS_GT_SAP' FROM cells WHERE order_id='FX-L809-SHAPE') AS 'L809-shaped residual must remain CAREOS_GT_SAP';
ASSERT (SELECT period_state!='RECONCILED' FROM cells WHERE order_id='FX-L809-SHAPE') AS '4776 residual must not receive T3';
SELECT 'PASS' fixture_status,3 fixture_cases,5 paid_docs;