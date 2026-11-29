-- READ ONLY, customer-free W3c fixtures: positional split, ICT boundary, duplicate Paid docs.
CREATE TEMP TABLE charges (
  charge_id STRING, order_id STRING, period INT64, amount_thb NUMERIC,
  charge_date_ict DATE, order_items ARRAY<STRING>
);
INSERT INTO charges VALUES
  ('FXS','FXSPLIT',1,1100.00,DATE '2026-10-02',['FXSPLIT-M1','FXSPLIT-V1']),
  ('FXTZ','FXTZ',1,800.00,DATE '2026-09-01',['FXTZ-V1']),
  ('FXD','FXDUP',1,1744.21,DATE '2026-10-03',['FXDUP-M1','FXDUP-V1']);

CREATE TEMP TABLE paid (
  docentry INT64, base_order STRING, order_item STRING, period INT64,
  invoice_no STRING, actual_received NUMERIC, payment_date DATE
);
INSERT INTO paid VALUES
  (101,'FXSPLIT','FXSPLIT-M1',1,'1_FXSPLIT-M1',100.00,DATE '2026-10-02'),
  (102,'FXSPLIT','FXSPLIT-V1',1,'1_FXSPLIT-V1',1000.00,DATE '2026-10-02'),
  (103,'FXTZ','FXTZ-V1',1,'1_FXTZ-V1',800.00,DATE '2026-08-31'),
  (104,'FXDUP','FXDUP-M1',1,'1_FXDUP-M1',44.21,DATE '2026-10-03'),
  (105,'FXDUP','FXDUP-M1',1,'1_FXDUP-M1',44.21,DATE '2026-10-03'),
  (106,'FXDUP','FXDUP-V1',1,'1_FXDUP-V1',1700.00,DATE '2026-10-03'),
  (107,'FXDUP','FXDUP-V1',1,'1_FXDUP-V1',1700.00,DATE '2026-10-03');

CREATE TEMP TABLE eligible AS
SELECT c.charge_id,c.amount_thb,p.docentry,p.order_item,p.invoice_no,p.actual_received,
  p.payment_date=DATE_SUB(c.charge_date_ict,INTERVAL 1 DAY) AS date_tz_boundary
FROM charges c JOIN paid p
 ON p.base_order=c.order_id AND p.order_item IN UNNEST(c.order_items) AND p.period=c.period
 AND p.payment_date BETWEEN DATE_SUB(c.charge_date_ict,INTERVAL 1 DAY) AND c.charge_date_ict;

CREATE TEMP TABLE split_matches AS
SELECT charge_id,ARRAY_AGG(docentry ORDER BY docentry) docs,SUM(actual_received) actual_sum
FROM eligible GROUP BY charge_id,amount_thb
HAVING ABS(SUM(actual_received)-amount_thb)<=0.01 AND COUNT(DISTINCT order_item)>1;

ASSERT (SELECT TO_JSON_STRING(docs)='[101,102]' AND actual_sum=1100 FROM split_matches WHERE charge_id='FXS')
  AS 'W3c split-item positional fixture failed';
ASSERT (SELECT LOGICAL_OR(date_tz_boundary) FROM eligible WHERE charge_id='FXTZ')
  AS 'W3c DATE_TZ_BOUNDARY fixture failed';
ASSERT NOT EXISTS(SELECT 1 FROM split_matches WHERE charge_id='FXD')
  AS 'W3c duplicate Paid docs must not qualify as one split set';
ASSERT (SELECT COUNT(*) FROM eligible WHERE charge_id='FXD')=4
  AS 'W3c duplicate Paid fixture population changed';
SELECT 'PASS' fixture_status,3 fixture_cases,7 paid_docs;
