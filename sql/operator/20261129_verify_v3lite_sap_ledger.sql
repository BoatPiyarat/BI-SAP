-- W5 read-only verification. Run through scripts/bq_safe_query.sh.
SELECT 'OFPR_ROWS_BY_DB' AS section, TO_JSON_STRING(ARRAY_AGG(STRUCT(CompanyDB, row_count) ORDER BY CompanyDB)) AS result
FROM (SELECT CompanyDB, COUNT(*) row_count FROM `pacific-plating-282708.sap_integration_v3.sap_ofpr` GROUP BY CompanyDB)
UNION ALL
SELECT 'OJDT_JDT1_ROWS_BY_DB', TO_JSON_STRING(ARRAY_AGG(STRUCT(CompanyDB, ojdt_rows, jdt1_rows) ORDER BY CompanyDB))
FROM (
  SELECT CompanyDB, COUNT(DISTINCT IF(source = 'OJDT', TransId, NULL)) ojdt_rows,
    COUNTIF(source = 'JDT1') jdt1_rows
  FROM (
    SELECT CompanyDB, TransId, 'OJDT' source FROM `pacific-plating-282708.sap_integration_v3.sap_ojdt` WHERE RefDate >= DATE '2026-08-01'
    UNION ALL
    SELECT CompanyDB, TransId, 'JDT1' source FROM `pacific-plating-282708.sap_integration_v3.sap_jdt1` WHERE RefDate >= DATE '2026-08-01'
  ) GROUP BY CompanyDB
)
UNION ALL
SELECT 'JE_LINK_RATE', TO_JSON_STRING(STRUCT(
  COUNT(*) AS mirror_docs_since_august,
  COUNTIF(l.DocEntry IS NOT NULL) AS matched_docs,
  SAFE_DIVIDE(COUNTIF(l.DocEntry IS NOT NULL), COUNT(*)) AS match_rate))
FROM `pacific-plating-282708.sap_integration_v3.sap_mirror_doc` d
LEFT JOIN `pacific-plating-282708.sap_integration_v3.vw_insurance_row_je_link` l USING (DocEntry)
WHERE d.UpdateDate >= DATE '2026-08-01'
UNION ALL
SELECT 'OFPR_RULE_COMPARISON', TO_JSON_STRING(ARRAY_AGG(STRUCT(
  o.CompanyDB, o.Code, o.F_RefDate, o.T_RefDate, o.PeriodStat,
  r.period AS rule_period, r.open_period_start, r.is_active,
  o.F_RefDate = r.open_period_start AS start_date_agrees)
  ORDER BY o.CompanyDB, o.F_RefDate))
FROM `pacific-plating-282708.sap_integration_v3.vw_sap_open_period_from_ofpr` o
LEFT JOIN `pacific-plating-282708.sap_integration_v3.vw_sap_period_lock_rule` r
  ON r.open_period_start = o.F_RefDate
UNION ALL
SELECT 'TRACED_CASES', TO_JSON_STRING(ARRAY_AGG(STRUCT(
  d.U_OrderItem, d.DocEntry, l.TransId, l.Line_ID, l.match_method, l.candidate_count)
  ORDER BY d.U_OrderItem, d.DocEntry))
FROM `pacific-plating-282708.sap_integration_v3.sap_mirror_doc` d
LEFT JOIN `pacific-plating-282708.sap_integration_v3.vw_insurance_row_je_link` l USING (DocEntry)
WHERE (d.U_OrderItem = 'L80445817-1' AND d.DocEntry IN (2372817, 2625010))
   OR d.DocEntry IN (2622931, 2622932, 2622933)
   OR (d.U_OrderItem = 'L80967351-1' AND d.DocEntry = 2553224);

SELECT *
FROM `pacific-plating-282708.sap_integration_v3.vw_insurance_row_je_link`
ORDER BY DocEntry DESC
LIMIT 10;
