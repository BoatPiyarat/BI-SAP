-- W5: new SAP ledger/period extract destinations and read-only evidence views.
-- The separate Cloud Run job is SELECT-only against SAP and writes only SAP/ledger/.

CREATE TABLE IF NOT EXISTS `pacific-plating-282708.sap_integration_v3.sap_ofpr` (
  CompanyDB STRING NOT NULL,
  AbsEntry INT64 NOT NULL,
  Code STRING,
  Name STRING,
  F_RefDate DATE,
  T_RefDate DATE,
  PeriodStat STRING,
  UpdateDate DATE
)
CLUSTER BY CompanyDB, AbsEntry;

CREATE TABLE IF NOT EXISTS `pacific-plating-282708.sap_integration_v3.sap_ojdt` (
  CompanyDB STRING NOT NULL,
  TransId INT64 NOT NULL,
  TransType INT64,
  BaseRef STRING,
  RefDate DATE,
  Memo STRING,
  Ref1 STRING,
  Ref2 STRING,
  Ref3 STRING,
  CreateDate DATE,
  UpdateDate DATE
)
PARTITION BY RefDate
CLUSTER BY CompanyDB, TransId;

CREATE TABLE IF NOT EXISTS `pacific-plating-282708.sap_integration_v3.sap_jdt1` (
  CompanyDB STRING NOT NULL,
  TransId INT64 NOT NULL,
  Line_ID INT64 NOT NULL,
  Account STRING,
  Debit NUMERIC,
  Credit NUMERIC,
  LineMemo STRING,
  Ref1 STRING,
  Ref2 STRING,
  Ref3Line STRING,
  U_OrderNo STRING,
  RefDate DATE
)
PARTITION BY RefDate
CLUSTER BY CompanyDB, TransId;

CREATE OR REPLACE VIEW `pacific-plating-282708.sap_integration_v3.vw_sap_open_period_from_ofpr` AS
SELECT
  CompanyDB,
  AbsEntry,
  Code,
  Name,
  F_RefDate,
  T_RefDate,
  PeriodStat,
  UpdateDate
FROM `pacific-plating-282708.sap_integration_v3.sap_ofpr`
WHERE UPPER(TRIM(PeriodStat)) = 'N'
  AND CURRENT_DATE('Asia/Bangkok') BETWEEN F_RefDate AND T_RefDate;

CREATE OR REPLACE VIEW `pacific-plating-282708.sap_integration_v3.vw_insurance_row_je_link` AS
WITH journal_keys AS (
  SELECT
    j.CompanyDB AS LedgerCompanyDB,
    j.TransId,
    j.Line_ID,
    j.RefDate,
    j.Account,
    j.Debit,
    j.Credit,
    j.U_OrderNo,
    j.LineMemo,
    j.Ref1,
    j.Ref2,
    j.Ref3Line,
    key_value,
    key_source
  FROM `pacific-plating-282708.sap_integration_v3.sap_jdt1` j,
  UNNEST([
    STRUCT(NULLIF(TRIM(j.U_OrderNo), '') AS key_value, 'U_ORDERNO_EXACT' AS key_source),
    STRUCT(NULLIF(TRIM(j.Ref1), ''), 'REF1_EXACT'),
    STRUCT(NULLIF(TRIM(j.Ref2), ''), 'REF2_EXACT'),
    STRUCT(NULLIF(TRIM(j.Ref3Line), ''), 'REF3LINE_EXACT'),
    STRUCT(NULLIF(TRIM(SPLIT(j.LineMemo, '_')[SAFE_OFFSET(0)]), ''), 'LINEMEMO_ITEM_PREFIX')
  ])
  WHERE j.RefDate >= DATE '2026-08-01' AND key_value IS NOT NULL
), document_keys AS (
  SELECT d.*, key_value, document_key_source
  FROM `pacific-plating-282708.sap_integration_v3.sap_mirror_doc` d,
  UNNEST([
    STRUCT(NULLIF(TRIM(d.U_OrderItem), '') AS key_value, 'ORDERITEM' AS document_key_source),
    STRUCT(NULLIF(TRIM(d.U_InvoiceNo), ''), 'INVOICENO'),
    STRUCT(REGEXP_EXTRACT(TRIM(d.U_OrderItem), r'^(L[0-9]+)'), 'BASE_ORDER' AS document_key_source),
    STRUCT(CONCAT('C', REGEXP_EXTRACT(TRIM(d.U_OrderItem), r'^(L[0-9]+)')), 'CREDIT_BASE_ORDER')
  ])
  WHERE key_value IS NOT NULL
), candidates AS (
  SELECT
    d.DocEntry,
    d.CompanyDB AS InsuranceCompanyDB,
    d.U_OrderItem,
    d.U_InvoiceNo,
    SAFE.PARSE_DATE('%d%m%Y', NULLIF(d.PaymentDate, '')) AS InsurancePaymentDate,
    j.LedgerCompanyDB,
    j.TransId,
    j.Line_ID,
    j.RefDate,
    j.Account,
    j.Debit,
    j.Credit,
    j.U_OrderNo,
    j.LineMemo,
    j.Ref1,
    j.Ref2,
    j.Ref3Line,
    CONCAT(d.document_key_source, '_', j.key_source) AS match_method
  FROM document_keys d
  JOIN journal_keys j USING (key_value)
), ranked AS (
  SELECT *,
    ROW_NUMBER() OVER (
      PARTITION BY DocEntry
      ORDER BY
        CASE WHEN ENDS_WITH(LedgerCompanyDB, '_LIVE_DB') THEN 1 ELSE 2 END,
        CASE
          WHEN ENDS_WITH(match_method, 'U_ORDERNO_EXACT') THEN 1
          WHEN ENDS_WITH(match_method, 'LINEMEMO_ITEM_PREFIX') THEN 2
          WHEN STARTS_WITH(match_method, 'ORDERITEM_') THEN 3
          ELSE 4
        END,
        ABS(DATE_DIFF(RefDate, InsurancePaymentDate, DAY)),
        TransId, Line_ID
    ) AS candidate_rank,
    COUNT(*) OVER (PARTITION BY DocEntry) AS candidate_count
  FROM candidates
)
SELECT *
FROM ranked
WHERE candidate_rank = 1;
