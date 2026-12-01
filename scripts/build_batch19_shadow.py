from __future__ import annotations

import csv
import hashlib
import io
import json
import subprocess
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "outputs" / "batch19_shadow_20261201"
BASH = r"C:\Program Files\Git\bin\bash.exe"
PROJECT = "pacific-plating-282708"
COLS = "CompanyDB,OrderID,OrderItem,InvoiceNo,OrderDate,InsuredID,Title,FirstName,LastName,InsurerCode,InsuranceGroup,InsuranceType,InsuranceProduct,ProductType,PolicyType,Endorse,PolicyDate,PolicyNo,EndorsementNo,ChassisNo,LicensePlate,GrossPremium,StampDuty,VAT,TotalPremium,WHT,TotalEIR,TotalSBT,ProcessingFee,ProcessingFeeVat,ShippingFee,ShippingFeeVat,TotalAmount,Discount,TransactionStatus,SubmissionStatus,ApprovalStatus,PaymentStatus,ExpectedReceived,ActualReceived,InterestThisPeriod,PrincipleThisPeriod,InterestEIRThisPeriod,PrincipleEIRThisPeriod,PaymentDate,Period,TotalPeriods,PendingPayment,PaymentMethod,PaymentChannel,ExpectedDate,RefOrder,RefundAmountBeforeFee,RefundAmountAfterFee,BillingAddress,BatchRunDate"
JSON_COLS = ",".join(f"JSON_VALUE(payload,'$.{c}') AS {c}" for c in COLS.split(","))
EXCLUDED_ORDERS = "'L79016330','L79346437','L80743604','L81133275','L81192215','L81256631','L81269763'"


def query(sql: str) -> bytes:
    for attempt in range(3):
        proc = subprocess.run(
            [BASH, "scripts/bq_safe_query.sh", "--project", PROJECT, sql, "--",
             "--format=csv", "--max_rows=100000", "--location=asia-southeast1"],
            cwd=ROOT, capture_output=True,
        )
        if proc.returncode == 0:
            return proc.stdout.replace(b"\r\n", b"\n")
        error = proc.stderr.decode(errors="replace")
        if attempt == 2 or "reauth" not in error.lower():
            raise RuntimeError(error)
        time.sleep(2)
    raise AssertionError("unreachable")


def run_statements(sql: str) -> None:
    for statement in sql.strip().split(";\n"):
        query(statement.strip().rstrip(";") + ";")


SQL = f"""
CREATE OR REPLACE TABLE `{PROJECT}.sap_integration_v3.r2b_batch19_charge_base`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
SELECT r.charge_id,r.order_id,r.period,r.amount_thb,r.charge_date_ict,r.payment_option,
  c.third_party_id invoice_no,c.service_provider,
  COALESCE(c.payment_method,t.payment_option,c.service_provider) payment_method,
  r.source_snapshot_ts
FROM `{PROJECT}.sap_integration_v3.recon_charge_sap_match_v2` r
JOIN `{PROJECT}.careos.carepay_charges` c ON c.id=r.charge_id
JOIN `{PROJECT}.careos.carepay_transactions` t ON t.id=c.transaction_id
WHERE r.match_status='NO_SAP_DOC'
  AND r.charge_date_ict BETWEEN DATE '2026-11-01' AND DATE '2026-11-30'
  AND UPPER(c.status)='SUCCESSFUL'
  AND r.order_id NOT IN ({EXCLUDED_ORDERS});

CREATE OR REPLACE TABLE `{PROJECT}.sap_integration_v3.r2b_batch19_sap_current`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
SELECT b.order_id matched_order_id,s.*
FROM (SELECT DISTINCT order_id FROM `{PROJECT}.sap_integration_v3.r2b_batch19_charge_base`) b
JOIN `{PROJECT}.sap_integration_v2.SAP_LIVE_FULL` s
  ON s.U_OrderID=b.order_id OR STARTS_WITH(s.U_OrderItem,CONCAT(b.order_id,'-'))
QUALIFY ROW_NUMBER() OVER(PARTITION BY b.order_id,s.DocEntry ORDER BY s.UpdateDate DESC,s.BatchRunDate DESC)=1;

CREATE OR REPLACE TABLE `{PROJECT}.sap_integration_v3.r2b_batch19_charge_disposition`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
WITH charge_order AS (
 SELECT order_id,ROUND(SUM(amount_thb),2) careos_charged,
   COUNT(DISTINCT charge_date_ict) charge_dates,MIN(charge_date_ict) charge_date,
   STRING_AGG(DISTINCT payment_method ORDER BY payment_method) payment_method,
   ANY_VALUE(payment_option) payment_option
 FROM `{PROJECT}.sap_integration_v3.r2b_batch19_charge_base` GROUP BY order_id
), sap_order AS (
 SELECT matched_order_id order_id,COUNT(*) sap_docs,
   ROUND(SUM(IF(LOWER(TransactionStatus)='paid',SAFE_CAST(U_ActualReceived AS NUMERIC),0)),2) sap_paid,
   STRING_AGG(DISTINCT U_OrderItem ORDER BY U_OrderItem) order_items
 FROM `{PROJECT}.sap_integration_v3.r2b_batch19_sap_current` GROUP BY matched_order_id
), invoice_paid AS (
 SELECT DISTINCT b.charge_id
 FROM `{PROJECT}.sap_integration_v3.r2b_batch19_charge_base` b
 JOIN `{PROJECT}.sap_integration_v3.r2b_batch19_sap_current` s
   ON NULLIF(TRIM(b.invoice_no),'')=NULLIF(TRIM(s.U_InvoiceNo),'')
  AND LOWER(s.TransactionStatus)='paid'
)
SELECT b.*,c.careos_charged,COALESCE(s.sap_paid,0) sap_paid,
  ROUND(c.careos_charged-COALESCE(s.sap_paid,0),2) missing_amount,
  s.order_items,c.charge_dates,
  CASE
    WHEN i.charge_id IS NOT NULL THEN 'DROP_INVOICE_FOUND_PAID'
    WHEN s.sap_docs IS NOT NULL AND s.sap_paid+0.01>=c.careos_charged THEN 'DROP_ORDER_PAID_COVERS_CHARGES'
    WHEN s.sap_docs IS NOT NULL THEN 'AWARE_ACCOUNTING_SHORTPAID'
    WHEN b.payment_option='RABBIT_CARE_INSTALLMENT' OR b.service_provider='RABBIT_LENDING' THEN 'OTHER_RCL_NOT_IN_SAP'
    WHEN c.charge_dates!=1 THEN 'OTHER_RCB_MULTIPLE_CHARGE_DATES'
    ELSE 'RCB_CREATE_CHECK'
  END disposition
FROM `{PROJECT}.sap_integration_v3.r2b_batch19_charge_base` b
JOIN charge_order c USING(order_id)
LEFT JOIN sap_order s USING(order_id)
LEFT JOIN invoice_paid i USING(charge_id);

CREATE OR REPLACE TABLE `{PROJECT}.sap_integration_v3.r2b_batch19_create_raw`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
WITH wanted AS (
 SELECT DISTINCT order_id FROM `{PROJECT}.sap_integration_v3.r2b_batch19_charge_disposition`
 WHERE disposition='RCB_CREATE_CHECK'
), src AS (
 SELECT 'RCB_MOTOR' route,TO_JSON_STRING(v) payload FROM `{PROJECT}.sap_view.RCB_Motor_process_create` v JOIN wanted w ON w.order_id=v.OrderID
 UNION ALL
 SELECT 'RCB_NONMOTOR',TO_JSON_STRING(v) FROM `{PROJECT}.sap_view.RCB_NonMotor_process_1_create` v JOIN wanted w ON w.order_id=v.OrderID
)
SELECT route,{JSON_COLS} FROM src;

CREATE OR REPLACE TABLE `{PROJECT}.sap_integration_v3.r2b_batch19_create_candidate`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
WITH dates AS (
 SELECT order_id,FORMAT_DATE('%d%m%Y',MIN(charge_date_ict)) payment_date
 FROM `{PROJECT}.sap_integration_v3.r2b_batch19_charge_base` GROUP BY order_id
)
SELECT r.* REPLACE(IF(LOWER(r.TransactionStatus)='paid',d.payment_date,r.PaymentDate) AS PaymentDate)
FROM `{PROJECT}.sap_integration_v3.r2b_batch19_create_raw` r JOIN dates d ON d.order_id=r.OrderID;

CREATE OR REPLACE TABLE `{PROJECT}.sap_integration_v3.r2b_batch19_create_validation`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
WITH wanted AS (
 SELECT order_id,ANY_VALUE(careos_charged) careos_charged
 FROM `{PROJECT}.sap_integration_v3.r2b_batch19_charge_disposition`
 WHERE disposition='RCB_CREATE_CHECK' GROUP BY order_id
), refunds AS (
 SELECT DISTINCT REGEXP_REPLACE(t.`order`,r'^orders/','') order_id
 FROM `{PROJECT}.careos.carepay_transactions` t JOIN `{PROJECT}.careos.carepay_refunds` r ON r.transaction_id=t.id
), cancelled AS (
 SELECT o.human_id order_id,
   COUNTIF(i.is_cancelled IS TRUE OR i.cancel_time IS NOT NULL) cancelled_items
 FROM `{PROJECT}.careos.careos_order_items` i
 JOIN `{PROJECT}.careos.careos_orders` o
   ON i.order_id=o.id OR i.order_id=CONCAT('orders/',o.id)
 GROUP BY o.human_id
), emitted AS (
 SELECT OrderID order_id,STRING_AGG(DISTINCT route ORDER BY route) routes,COUNT(*) rows_n,
   COUNT(DISTINCT OrderItem) items,
   ROUND(SUM(IF(LOWER(TransactionStatus)='paid',SAFE_CAST(ActualReceived AS NUMERIC),0)),2) file_paid,
   COUNTIF(TRIM(InsurerCode)='29') insurer29,
   COUNTIF(LOWER(TransactionStatus)='paid' AND (NULLIF(TRIM(PaymentMethod),'') IS NULL OR NULLIF(TRIM(PaymentChannel),'') IS NULL)) blank_payment,
   COUNTIF(LENGTH(PaymentDate)!=8 OR SAFE.PARSE_DATE('%d%m%Y',PaymentDate) IS NULL) bad_dates,
   COUNTIF(OrderID LIKE 'C#%') c_orderids,
   COUNTIF(LENGTH(PolicyNo)>50) long_policy
 FROM `{PROJECT}.sap_integration_v3.r2b_batch19_create_candidate` GROUP BY OrderID
)
SELECT w.order_id,e.routes,e.rows_n,e.items,e.file_paid,w.careos_charged,
 CASE
  WHEN e.order_id IS NULL AND COALESCE(c.cancelled_items,0)>0 THEN 'VIEW_NO_EMIT_CANCELLED_ORDER'
  WHEN e.order_id IS NULL AND r.order_id IS NOT NULL THEN 'VIEW_NO_EMIT_REFUND'
  WHEN e.order_id IS NULL THEN 'VIEW_NO_EMIT_OTHER'
  WHEN STRPOS(e.routes,',')>0 THEN 'MULTIPLE_CREATE_ROUTES'
  WHEN e.insurer29>0 THEN 'INSURER_29'
  WHEN COALESCE(c.cancelled_items,0)>0 THEN 'CANCELLED_ORDER'
  WHEN r.order_id IS NOT NULL THEN 'REFUND'
  WHEN ABS(e.file_paid-w.careos_charged)>0.01 THEN 'PAID_AMOUNT_MISMATCH'
  WHEN e.blank_payment>0 THEN 'BLANK_PAID_PAYMENT_METHOD_OR_CHANNEL'
  WHEN e.bad_dates>0 THEN 'BAD_PAYMENT_DATE'
  WHEN e.c_orderids>0 THEN 'C_ORDERID'
  WHEN e.long_policy>0 THEN 'POLICYNO_TOO_LONG'
  ELSE 'PASS'
 END disposition
FROM wanted w LEFT JOIN emitted e USING(order_id)
LEFT JOIN refunds r USING(order_id) LEFT JOIN cancelled c USING(order_id);

CREATE OR REPLACE TABLE `{PROJECT}.sap_integration_v3.r2b_batch19_create_export`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
SELECT c.* EXCEPT(route) FROM `{PROJECT}.sap_integration_v3.r2b_batch19_create_candidate` c
JOIN `{PROJECT}.sap_integration_v3.r2b_batch19_create_validation` v
  ON v.order_id=c.OrderID AND v.disposition='PASS';

CREATE OR REPLACE TABLE `{PROJECT}.sap_integration_v3.r2b_batch19_shortpaid`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
SELECT ANY_VALUE(order_items) order_item,ANY_VALUE(sap_paid) sap_paid,
  ANY_VALUE(careos_charged) careos_charged,ANY_VALUE(missing_amount) missing_amount,
  MAX(charge_date_ict) charge_date,STRING_AGG(DISTINCT payment_method ORDER BY payment_method) payment_method
FROM `{PROJECT}.sap_integration_v3.r2b_batch19_charge_disposition`
WHERE disposition='AWARE_ACCOUNTING_SHORTPAID'
GROUP BY order_id;

ASSERT NOT EXISTS(SELECT 1 FROM `{PROJECT}.sap_integration_v3.r2b_batch19_create_export`
 WHERE OrderID IN ({EXCLUDED_ORDERS}) OR OrderID LIKE 'C#%' OR RIGHT(PaymentDate,6)='122026') AS 'Batch19 boundary/date gate';
"""


def export_file(filename: str, route: str) -> dict[str, str]:
    where = f"EXISTS(SELECT 1 FROM `{PROJECT}.sap_integration_v3.r2b_batch19_create_raw` r WHERE r.OrderItem=e.OrderItem AND r.route='{route}')"
    data = query(f"SELECT {COLS} FROM `{PROJECT}.sap_integration_v3.r2b_batch19_create_export` e WHERE {where} ORDER BY OrderID,OrderItem,SAFE_CAST(Period AS INT64)")
    parsed = list(csv.reader(io.StringIO(data.decode())))
    if not parsed or parsed[0] != COLS.split(",") or any(len(row) != 56 for row in parsed):
        raise RuntimeError("56-column positional readback failed")
    path = (OUT / filename).resolve()
    path.write_bytes(data)
    print(str(path), flush=True)
    metrics = next(csv.DictReader(io.StringIO(query(f"SELECT COUNT(*) row_count,COUNT(DISTINCT OrderID) orders,ROUND(SUM(IF(LOWER(TransactionStatus)='paid',SAFE_CAST(ActualReceived AS NUMERIC),0)),2) thb,STRING_AGG(DISTINCT PaymentDate ORDER BY PaymentDate) payment_dates FROM `{PROJECT}.sap_integration_v3.r2b_batch19_create_export` e WHERE {where}").decode())))
    return {"file": filename, "absolute_path": str(path), "sha256": hashlib.sha256(data).hexdigest(), **metrics}


OUT.mkdir(parents=True, exist_ok=True)
run_statements(SQL)
manifest = [
    export_file("INSURANCE_RCB_01_RCB_MOTOR_PROCESS_1_CREATE_RECOVERY_BATCH19_20261201.csv", "RCB_MOTOR"),
    export_file("INSURANCE_RCB_01_RCB_NONMOTOR_PROCESS_1_CREATE_RECOVERY_BATCH19_20261201.csv", "RCB_NONMOTOR"),
]
(OUT / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
(OUT / "create_dispositions.csv").write_bytes(query(f"SELECT order_id,routes,rows_n,items,file_paid,careos_charged,disposition FROM `{PROJECT}.sap_integration_v3.r2b_batch19_create_validation` ORDER BY disposition,order_id"))
(OUT / "shortpaid_customer_free.csv").write_bytes(query(f"SELECT * FROM `{PROJECT}.sap_integration_v3.r2b_batch19_shortpaid` ORDER BY order_item"))
(OUT / "other_reasons_customer_free.csv").write_bytes(query(f"SELECT charge_id,order_id,amount_thb,charge_date_ict,payment_method,disposition FROM `{PROJECT}.sap_integration_v3.r2b_batch19_charge_disposition` WHERE disposition NOT IN ('DROP_INVOICE_FOUND_PAID','DROP_ORDER_PAID_COVERS_CHARGES','AWARE_ACCOUNTING_SHORTPAID','RCB_CREATE_CHECK') ORDER BY disposition,order_id,charge_id"))
print(json.dumps(manifest), flush=True)
