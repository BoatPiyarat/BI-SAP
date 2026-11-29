-- READ ONLY with session-local TEMP tables. All identifiers and amounts are invented.
-- FX1..FX10 exercise regression shape, split, ambiguity, reversal, cutoff clamp,
-- legacy prefix, cross-order carry, NULL-safety, keyed positive control, and change-order key reuse.
-- Cases: FX1 FX2 FX3 FX4 FX5 FX6 FX7 FX8 FX9 FX10.

CREATE TEMP TABLE _charges (
  charge_id STRING, order_id STRING, period INT64, amount_thb NUMERIC,
  charge_date_ict DATE, payment_option STRING, third_party_id STRING,
  order_items ARRAY<STRING>
);
INSERT INTO _charges VALUES
  ('C1','FXORD1',1,1000,DATE '2026-10-01','FULL_PAYMENT',NULL,['FXORD1-1']),
  ('C2','FXORD1',1,200,DATE '2026-10-20','FULL_PAYMENT',NULL,['FXORD1-1']),
  ('C3','FXORD2',1,1100,DATE '2026-10-02','INSTALLMENT','chrg_fx3',['FXORD2-M1','FXORD2-V1']),
  ('C4','FXORD2',1,50,DATE '2026-10-03','INSTALLMENT','chrg_fx4',['FXORD2-M1','FXORD2-V1']),
  ('C5','FXORD3',2,300,DATE '2026-10-04','INSTALLMENT',NULL,['FXORD3-1']),
  ('C6','FXORD3',2,300,DATE '2026-10-04','INSTALLMENT',NULL,['FXORD3-1']),
  ('C7','FXORD4',1,400,DATE '2026-10-05','FULL_PAYMENT','chrg_fx7',['FXORD4-1']),
  ('C8','FXORD5',3,500,DATE '2026-10-28','INSTALLMENT',NULL,['FXORD5-1']),
  ('C9','FXORD6',2,600,DATE '2026-10-06','INSTALLMENT','chrg_fx9',['FXORD6-V1']),
  ('C10','FXORD7OLD',1,700,DATE '2026-10-07','FULL_PAYMENT','chrg_fx10',['FXORD7OLD-V1']),
  ('C11','FXORD8',1,800,DATE '2026-09-01','FULL_PAYMENT',NULL,['FXORD8-1']),
  ('C12','FXORD9',1,100,DATE '2026-10-09','FULL_PAYMENT','chrg_a',['FXORD9-1']),
  ('C13','FXORD9',1,100,DATE '2026-10-09','FULL_PAYMENT','chrg_b',['FXORD9-1']),
  ('C14','FXORD10OLD',1,900,DATE '2026-10-10','FULL_PAYMENT','chrg_shared',['FXORD10OLD-1']),
  ('C15','FXORD10NEW',1,900,DATE '2026-10-11','FULL_PAYMENT','chrg_shared',['FXORD10NEW-1']);

CREATE TEMP TABLE _sap (
  docentry INT64, base_order STRING, order_item STRING, period INT64,
  transaction_status STRING, invoice_no STRING, actual_received NUMERIC,
  payment_date DATE, batch_run_date STRING, ref_order STRING
);
INSERT INTO _sap VALUES
  (1,'FXORD1','FXORD1-1',1,'Paid','dpm_FXORD1-1',1000,DATE '2026-10-01','01102026',NULL),
  (2,'FXORD2','FXORD2-M1',1,'Paid','chrg_fx3',100,DATE '2026-10-02','02102026',NULL),
  (3,'FXORD2','FXORD2-V1',1,'Paid','chrg_fx3',1000,DATE '2026-10-02','02102026',NULL),
  (4,'FXORD2','FXORD2-V1',1,'Paid','chrg_fx4',50,DATE '2026-10-03','03102026',NULL),
  (5,'FXORD3','FXORD3-1',2,'Paid',NULL,300,DATE '2026-10-04','04102026',NULL),
  (6,'FXORD4','FXORD4-1',1,'Paid','chrg_fx7',400,DATE '2026-10-05','05102026',NULL),
  (7,'FXORD4','FXORD4-1',1,'Cancelled','chrg_fx7',-400,DATE '2026-10-05','06102026',NULL),
  (8,'FXORD5','FXORD5-1',3,'Paid','dpm_FXORD5-1',500,DATE '2026-11-01','01112026',NULL),
  (9,'FXORD6','FXORD6-V1',2,'Paid','2_chrg_fx9',600,DATE '2026-10-06','06102026',NULL),
  (10,'FXORD7NEW','FXORD7NEW-V1',1,'Paid','chrg_fx10',700,DATE '2026-10-07','07102026','FXORD7OLD'),
  (11,'FXORD8','FXORD8-1',1,'Paid',NULL,800,DATE '2026-09-15','15092026',NULL),
  (12,'FXORD9','FXORD9-1',1,'Paid','chrg_a',100,DATE '2026-10-09','09102026',NULL),
  (13,'FXORD9','FXORD9-1',1,'Paid','chrg_b',100,DATE '2026-10-09','09102026',NULL),
  (14,'FXORD10OLD','FXORD10OLD-1',1,'Paid','chrg_shared',900,DATE '2026-10-10','10102026',NULL),
  (15,'FXORD10NEW','FXORD10NEW-1',1,'Paid','chrg_shared',900,DATE '2026-10-11','11102026','FXORD10OLD');

CREATE TEMP TABLE _paid AS SELECT * FROM _sap WHERE transaction_status='Paid';
CREATE TEMP TABLE _reversals AS SELECT * FROM _sap WHERE STARTS_WITH(transaction_status,'Cancelled');

  -- BEGIN SHARED MATCH RULES
  -- T1 prefers normalized invoice key + charge order_item; a charge may own split sibling docs.
  -- Global invoice fallback is allowed only when that normalized key occurs on one SAP order_item.
  -- T2S owns a complete same-order/period split-item set whose sum equals the charge.
  -- T2/T2S accept same-day, ICT-boundary -1 day, or the open-period clamp date.
  -- T2 excludes every charge/doc with a T1/T2S candidate and requires uniqueness both ways.
  -- Any competed doc or multi-candidate positional charge is AMBIGUOUS with no assignment.
  -- END SHARED MATCH RULES

CREATE TEMP TABLE _charge_keys AS
SELECT DISTINCT c.charge_id,c.order_items,REGEXP_REPLACE(invoice_key,r'^2_','')normalized_invoice_key
FROM _charges c,UNNEST([c.third_party_id,IF(c.third_party_id IS NULL,NULL,CONCAT('2_',c.third_party_id)),
 c.charge_id,CONCAT('2_',c.charge_id)])invoice_key
WHERE invoice_key IS NOT NULL AND invoice_key!='';
CREATE TEMP TABLE _paid_invoice_item_count AS
SELECT REGEXP_REPLACE(invoice_no,r'^2_','')normalized_invoice_key,
 COUNT(DISTINCT order_item)n_order_items FROM _paid
WHERE invoice_no IS NOT NULL GROUP BY normalized_invoice_key;
CREATE TEMP TABLE _t1_local_candidate AS
SELECT k.charge_id,p.docentry FROM _charge_keys k JOIN _paid p
ON REGEXP_REPLACE(p.invoice_no,r'^2_','')=k.normalized_invoice_key
AND p.order_item IN UNNEST(k.order_items);
CREATE TEMP TABLE _t1_candidate AS
SELECT charge_id,docentry FROM _t1_local_candidate
UNION ALL
SELECT k.charge_id,p.docentry FROM _charge_keys k JOIN _paid p
ON REGEXP_REPLACE(p.invoice_no,r'^2_','')=k.normalized_invoice_key
JOIN _paid_invoice_item_count u USING(normalized_invoice_key)
WHERE u.n_order_items=1
AND NOT EXISTS(SELECT 1 FROM _t1_local_candidate l WHERE l.charge_id=k.charge_id);
CREATE TEMP TABLE _t1_competed_doc AS
SELECT docentry FROM _t1_candidate GROUP BY docentry HAVING COUNT(DISTINCT charge_id)>1;
CREATE TEMP TABLE _t1_ambiguous_charge AS
SELECT DISTINCT x.charge_id FROM _t1_candidate x JOIN _t1_competed_doc USING(docentry);
CREATE TEMP TABLE _t1_match AS
SELECT x.* FROM _t1_candidate x
WHERE NOT EXISTS(SELECT 1 FROM _t1_competed_doc d WHERE d.docentry=x.docentry)
AND NOT EXISTS(SELECT 1 FROM _t1_ambiguous_charge a WHERE a.charge_id=x.charge_id);

CREATE TEMP TABLE _t2_candidate AS
SELECT c.charge_id,p.docentry,p.payment_date!=c.charge_date_ict cutoff_clamp
FROM _charges c JOIN _paid p
ON p.base_order=c.order_id AND p.order_item IN UNNEST(c.order_items)
AND p.period=c.period AND ABS(p.actual_received-c.amount_thb)<=0.01
AND (p.payment_date=c.charge_date_ict OR
 (EXTRACT(DAY FROM p.payment_date)=1 AND p.payment_date>c.charge_date_ict
  AND p.payment_date<=DATE_ADD(c.charge_date_ict,INTERVAL 2 MONTH)))
WHERE NOT EXISTS(SELECT 1 FROM _t1_candidate x WHERE x.charge_id=c.charge_id)
AND NOT EXISTS(SELECT 1 FROM _t1_candidate x WHERE x.docentry=p.docentry);
CREATE TEMP TABLE _t2_charge_count AS
SELECT charge_id,COUNT(DISTINCT docentry)n_docs FROM _t2_candidate GROUP BY charge_id;
CREATE TEMP TABLE _t2_doc_count AS
SELECT docentry,COUNT(DISTINCT charge_id)n_charges FROM _t2_candidate GROUP BY docentry;
CREATE TEMP TABLE _t2_ambiguous_charge AS
SELECT DISTINCT x.charge_id FROM _t2_candidate x
JOIN _t2_charge_count USING(charge_id) JOIN _t2_doc_count USING(docentry)
WHERE n_docs>1 OR n_charges>1;
CREATE TEMP TABLE _t2_match AS
SELECT x.* FROM _t2_candidate x JOIN _t2_charge_count USING(charge_id)
JOIN _t2_doc_count USING(docentry) WHERE n_docs=1 AND n_charges=1;
CREATE TEMP TABLE _matched AS
SELECT charge_id,docentry,'T1' tier,FALSE cutoff_clamp FROM _t1_match
UNION ALL SELECT charge_id,docentry,'T2',cutoff_clamp FROM _t2_match;

ASSERT NOT EXISTS(SELECT docentry FROM _matched GROUP BY docentry HAVING COUNT(DISTINCT charge_id)>1)
AS 'AT6: a Paid DocEntry has multiple charge owners';

CREATE TEMP TABLE _rollup AS
SELECT m.charge_id,ANY_VALUE(tier) tier,ARRAY_AGG(docentry ORDER BY docentry) docs,
 ARRAY_AGG(DISTINCT p.order_item ORDER BY p.order_item) items,SUM(p.actual_received) actual_sum,
 LOGICAL_OR(cutoff_clamp) cutoff_clamp,COUNT(DISTINCT p.order_item)>1 split_items,
 LOGICAL_OR(p.base_order!=c.order_id) cross_order
FROM _matched m JOIN _paid p USING(docentry) JOIN _charges c USING(charge_id)
GROUP BY charge_id;
CREATE TEMP TABLE _rev AS
SELECT m.charge_id,ARRAY_AGG(r.docentry ORDER BY r.docentry) revs
FROM _matched m JOIN _paid p USING(docentry) JOIN _reversals r
ON r.order_item=p.order_item AND r.period=p.period AND r.invoice_no=p.invoice_no GROUP BY charge_id;
CREATE TEMP TABLE _actual AS
SELECT c.charge_id,
 CASE WHEN a1.charge_id IS NOT NULL OR a2.charge_id IS NOT NULL THEN 'AMBIGUOUS'
      WHEN x.charge_id IS NULL THEN 'NO_SAP_DOC'
      WHEN v.charge_id IS NOT NULL THEN CONCAT(IF(tier='T1','MATCHED_EXACT','MATCHED_POSITIONAL'),'_REVERSED')
      WHEN tier='T1' THEN 'MATCHED_EXACT' ELSE 'MATCHED_POSITIONAL' END match_status,
 IF(a1.charge_id IS NOT NULL OR a2.charge_id IS NOT NULL,NULL,tier) match_tier,
 IF(a1.charge_id IS NOT NULL OR a2.charge_id IS NOT NULL OR x.charge_id IS NULL,[],docs) docs,
 ARRAY(SELECT f FROM UNNEST([IF(split_items,'SPLIT_ITEMS',NULL),IF(cross_order,'CROSS_ORDER',NULL),
   IF(cutoff_clamp,'CUTOFF_CLAMP',NULL),IF(tier='T1' AND ABS(actual_sum-c.amount_thb)>.01,'AMOUNT_MISMATCH',NULL)])f
   WHERE f IS NOT NULL ORDER BY f) flags,
 IFNULL(v.revs,[]) revs
FROM _charges c LEFT JOIN _t1_ambiguous_charge a1 USING(charge_id)
LEFT JOIN _t2_ambiguous_charge a2 USING(charge_id) LEFT JOIN _rollup x USING(charge_id)
LEFT JOIN _rev v USING(charge_id);

CREATE TEMP TABLE _expected AS
SELECT * FROM UNNEST([
 STRUCT('C1' AS charge_id,'MATCHED_POSITIONAL' AS match_status,'T2' AS match_tier,[1] AS docs,ARRAY<STRING>[] AS flags,ARRAY<INT64>[] AS revs),
 ('C2','NO_SAP_DOC',NULL,ARRAY<INT64>[],ARRAY<STRING>[],ARRAY<INT64>[]),
 ('C3','MATCHED_EXACT','T1',[2,3],['SPLIT_ITEMS'],ARRAY<INT64>[]),
 ('C4','MATCHED_EXACT','T1',[4],ARRAY<STRING>[],ARRAY<INT64>[]),
 ('C5','AMBIGUOUS',NULL,ARRAY<INT64>[],ARRAY<STRING>[],ARRAY<INT64>[]),
 ('C6','AMBIGUOUS',NULL,ARRAY<INT64>[],ARRAY<STRING>[],ARRAY<INT64>[]),
 ('C7','MATCHED_EXACT_REVERSED','T1',[6],ARRAY<STRING>[],[7]),
 ('C8','MATCHED_POSITIONAL','T2',[8],['CUTOFF_CLAMP'],ARRAY<INT64>[]),
 ('C9','MATCHED_EXACT','T1',[9],ARRAY<STRING>[],ARRAY<INT64>[]),
 ('C10','MATCHED_EXACT','T1',[10],['CROSS_ORDER'],ARRAY<INT64>[]),
 ('C11','NO_SAP_DOC',NULL,ARRAY<INT64>[],ARRAY<STRING>[],ARRAY<INT64>[]),
 ('C12','MATCHED_EXACT','T1',[12],ARRAY<STRING>[],ARRAY<INT64>[]),
 ('C13','MATCHED_EXACT','T1',[13],ARRAY<STRING>[],ARRAY<INT64>[]),
 ('C14','MATCHED_EXACT','T1',[14],ARRAY<STRING>[],ARRAY<INT64>[]),
 ('C15','MATCHED_EXACT','T1',[15],ARRAY<STRING>[],ARRAY<INT64>[])
]);
ASSERT NOT EXISTS(SELECT TO_JSON_STRING(a) row_json FROM _actual a EXCEPT DISTINCT SELECT TO_JSON_STRING(e) FROM _expected e)
 AND NOT EXISTS(SELECT TO_JSON_STRING(e) row_json FROM _expected e EXCEPT DISTINCT SELECT TO_JSON_STRING(a) FROM _actual a)
 AS 'AT1: FX1-FX10 charge results differ from expected';
ASSERT (SELECT COUNT(*) FROM _actual)=15 AS 'AT5: charge conservation failed';
ASSERT (SELECT COUNT(*) FROM _actual WHERE charge_id IS NULL)=0 AS 'AT5: NULL charge_id';
ASSERT (SELECT COUNT(*) FROM _paid p WHERE NOT EXISTS(SELECT 1 FROM _matched m WHERE m.docentry=p.docentry))=2
 AS 'FX8: expected D5 ambiguity doc and D11 NULL-safety doc to be SAP_ONLY';

SELECT 'PASS' fixture_status,15 charge_rows,10 fixture_cases,0 bytes_billed;
