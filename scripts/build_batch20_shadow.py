from __future__ import annotations

import csv
import hashlib
import io
import json
import subprocess
import time
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "outputs" / "batch20_shadow_20261201"
BASH = r"C:\Program Files\Git\bin\bash.exe"
P = "pacific-plating-282708"
COLS = "CompanyDB,OrderID,OrderItem,InvoiceNo,OrderDate,InsuredID,Title,FirstName,LastName,InsurerCode,InsuranceGroup,InsuranceType,InsuranceProduct,ProductType,PolicyType,Endorse,PolicyDate,PolicyNo,EndorsementNo,ChassisNo,LicensePlate,GrossPremium,StampDuty,VAT,TotalPremium,WHT,TotalEIR,TotalSBT,ProcessingFee,ProcessingFeeVat,ShippingFee,ShippingFeeVat,TotalAmount,Discount,TransactionStatus,SubmissionStatus,ApprovalStatus,PaymentStatus,ExpectedReceived,ActualReceived,InterestThisPeriod,PrincipleThisPeriod,InterestEIRThisPeriod,PrincipleEIRThisPeriod,PaymentDate,Period,TotalPeriods,PendingPayment,PaymentMethod,PaymentChannel,ExpectedDate,RefOrder,RefundAmountBeforeFee,RefundAmountAfterFee,BillingAddress,BatchRunDate"
JSON_COLS = ",".join(f"JSON_VALUE(payload,'$.{c}') AS {c}" for c in COLS.split(","))


def q(sql: str) -> bytes:
    for attempt in range(3):
        p = subprocess.run(
            [BASH, "scripts/bq_safe_query.sh", "--project", P, sql, "--",
             "--format=csv", "--max_rows=100000", "--location=asia-southeast1"],
            cwd=ROOT, capture_output=True,
        )
        if p.returncode == 0:
            return p.stdout.replace(b"\r\n", b"\n")
        err = p.stderr.decode(errors="replace")
        if attempt == 2 or "reauth" not in err.lower():
            raise RuntimeError(err)
        time.sleep(2)
    raise AssertionError("unreachable")


def run(sql: str) -> None:
    for stmt in sql.strip().split(";\n"):
        q(stmt.strip().rstrip(";") + ";")


SQL = f"""
CREATE OR REPLACE TABLE `{P}.sap_integration_v3.r2b_batch20_charge_base`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
SELECT r.charge_id,r.order_id,r.period,r.amount_thb,r.charge_date_ict,r.payment_option,
 c.third_party_id invoice_no,c.service_provider,
 COALESCE(c.payment_method,t.payment_option,c.service_provider) payment_method,
 r.source_snapshot_ts
FROM `{P}.sap_integration_v3.recon_charge_sap_match_v2` r
JOIN `{P}.careos.carepay_charges` c ON c.id=r.charge_id
JOIN `{P}.careos.carepay_transactions` t ON t.id=c.transaction_id
WHERE r.match_status='NO_SAP_DOC'
 AND r.charge_date_ict BETWEEN DATE '2026-11-01' AND DATE '2026-11-30'
 AND UPPER(c.status)='SUCCESSFUL'
 AND r.order_id NOT IN ('L79016330','L79346437','L80743604','L81133275','L81192215','L81256631','L81269763','L79131970','L79241357','L79305060','L79321299','L79356632','L79438250','L79508915','L79608834','L79740664','L80805655','L81236658','L81237578');

CREATE OR REPLACE TABLE `{P}.sap_integration_v3.r2b_batch20_sap_current`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
SELECT b.order_id matched_order_id,s.*
FROM (SELECT DISTINCT order_id FROM `{P}.sap_integration_v3.r2b_batch20_charge_base`) b
JOIN `{P}.sap_integration_v2.SAP_LIVE_FULL` s
 ON s.U_OrderID=b.order_id OR STARTS_WITH(s.U_OrderItem,CONCAT(b.order_id,'-'))
QUALIFY ROW_NUMBER() OVER(PARTITION BY b.order_id,s.DocEntry ORDER BY s.UpdateDate DESC,s.BatchRunDate DESC)=1;

CREATE OR REPLACE TABLE `{P}.sap_integration_v3.r2b_batch20_target`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
WITH exact_paid AS (
 SELECT DISTINCT b.charge_id FROM `{P}.sap_integration_v3.r2b_batch20_charge_base` b
 JOIN `{P}.sap_integration_v3.r2b_batch20_sap_current` s
  ON LOWER(s.TransactionStatus)='paid'
 AND NULLIF(TRIM(s.U_InvoiceNo),'')=NULLIF(TRIM(b.invoice_no),'')
), paid_period AS (
 SELECT DISTINCT b.charge_id FROM `{P}.sap_integration_v3.r2b_batch20_charge_base` b
 JOIN `{P}.sap_integration_v3.r2b_batch20_sap_current` s
  ON LOWER(s.TransactionStatus)='paid' AND SAFE_CAST(s.U_Period AS INT64)=b.period
 AND STARTS_WITH(s.U_OrderItem,CONCAT(b.order_id,'-'))
 AND ABS(SAFE_CAST(s.U_ActualReceived AS NUMERIC)-b.amount_thb)<=0.01
)
SELECT b.* FROM `{P}.sap_integration_v3.r2b_batch20_charge_base` b
LEFT JOIN exact_paid e USING(charge_id) LEFT JOIN paid_period p USING(charge_id)
WHERE e.charge_id IS NULL AND p.charge_id IS NULL;

CREATE OR REPLACE TABLE `{P}.sap_integration_v3.r2b_batch20_newpay_raw`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
WITH wanted AS (
 SELECT DISTINCT order_id FROM `{P}.sap_integration_v3.r2b_batch20_target` t
 WHERE EXISTS(SELECT 1 FROM `{P}.sap_integration_v3.r2b_batch20_sap_current` s WHERE s.matched_order_id=t.order_id)
), src AS (
 SELECT 'RCL_NONMOTOR' route,TO_JSON_STRING(v) payload FROM `{P}.sap_view.RCL_NonMotor_process_2_newpayment` v JOIN wanted w ON w.order_id=v.OrderID
 UNION ALL
 SELECT 'RCL_MOTOR',TO_JSON_STRING(v) FROM `{P}.sap_view.RCL_Motor_process_2_newpayment` v JOIN wanted w ON w.order_id=v.OrderID
)
SELECT route,{JSON_COLS} FROM src;

CREATE OR REPLACE TABLE `{P}.sap_integration_v3.r2b_batch20_newpay_candidate`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
WITH sap_paid AS (
 SELECT * FROM `{P}.sap_integration_v3.r2b_batch20_sap_current`
 WHERE LOWER(TransactionStatus)='paid'
 QUALIFY ROW_NUMBER() OVER(PARTITION BY U_OrderItem,SAFE_CAST(U_Period AS INT64)
  ORDER BY UpdateDate DESC,BatchRunDate DESC,DocEntry DESC)=1
), picked AS (
 SELECT r.* FROM `{P}.sap_integration_v3.r2b_batch20_newpay_raw` r
 QUALIFY ROW_NUMBER() OVER(PARTITION BY OrderItem,SAFE_CAST(Period AS INT64)
  ORDER BY LOWER(TransactionStatus)='paid' DESC,InvoiceNo DESC)=1
)
SELECT r.* REPLACE(
 IF(sp.U_OrderItem IS NOT NULL,sp.U_InvoiceNo,r.InvoiceNo) AS InvoiceNo,
 IF(sp.U_OrderItem IS NOT NULL,CAST(sp.U_ActualReceived AS STRING),r.ActualReceived) AS ActualReceived,
 IF(sp.U_OrderItem IS NOT NULL,sp.PaymentDate,
    IF(t.charge_id IS NOT NULL,FORMAT_DATE('%d%m%Y',t.charge_date_ict),r.PaymentDate)) AS PaymentDate,
 IF(sp.U_OrderItem IS NOT NULL,sp.PaymentChannel,r.PaymentChannel) AS PaymentChannel)
FROM picked r
LEFT JOIN sap_paid sp ON sp.U_OrderItem=r.OrderItem AND SAFE_CAST(sp.U_Period AS INT64)=SAFE_CAST(r.Period AS INT64)
LEFT JOIN `{P}.sap_integration_v3.r2b_batch20_target` t
 ON t.order_id=r.OrderID AND t.period=SAFE_CAST(r.Period AS INT64)
QUALIFY ROW_NUMBER() OVER(PARTITION BY r.OrderItem,SAFE_CAST(r.Period AS INT64) ORDER BY t.charge_id)=1;

CREATE OR REPLACE TABLE `{P}.sap_integration_v3.r2b_batch20_newpay_validation`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
WITH sap AS (
 SELECT * FROM `{P}.sap_integration_v3.r2b_batch20_sap_current`
 QUALIFY ROW_NUMBER() OVER(PARTITION BY U_OrderItem,SAFE_CAST(U_Period AS INT64)
  ORDER BY LOWER(TransactionStatus)='paid' DESC,UpdateDate DESC,BatchRunDate DESC,DocEntry DESC)=1
), a AS (
 SELECT c.OrderItem order_item,ANY_VALUE(c.OrderID) order_id,ANY_VALUE(c.route) route,
  COUNT(*) rows_n,COUNT(DISTINCT SAFE_CAST(c.Period AS INT64)) periods_n,MAX(SAFE_CAST(c.TotalPeriods AS INT64)) total_n,
  COUNTIF(t.charge_id IS NOT NULL) target_rows,
  COUNTIF(t.charge_id IS NOT NULL AND (LOWER(c.TransactionStatus)!='paid' OR ABS(SAFE_CAST(c.ActualReceived AS NUMERIC)-t.amount_thb)>0.01 OR c.PaymentDate!=FORMAT_DATE('%d%m%Y',t.charge_date_ict))) target_bad,
  COUNTIF(s.U_OrderItem IS NOT NULL AND LOWER(s.TransactionStatus)='paid' AND
    (c.InvoiceNo IS DISTINCT FROM s.U_InvoiceNo OR ABS(SAFE_CAST(c.ActualReceived AS NUMERIC)-SAFE_CAST(s.U_ActualReceived AS NUMERIC))>0.01 OR c.PaymentDate IS DISTINCT FROM s.PaymentDate OR c.PaymentChannel IS DISTINCT FROM s.PaymentChannel)) paid_drift,
  COUNTIF(RIGHT(c.PaymentDate,6)='122026') december_date,
  COUNTIF(TRIM(c.InsurerCode)='29') insurer29,
  COUNTIF(LENGTH(c.PolicyNo)>50) long_policy,
  COUNTIF(c.OrderID LIKE 'C#%') c_order,
  COUNTIF(LOWER(c.TransactionStatus) NOT IN ('paid','pending')) bad_status,
  COUNTIF(LOWER(c.TransactionStatus)='paid' AND (NULLIF(TRIM(c.InvoiceNo),'') IS NULL OR LENGTH(c.PaymentDate)!=8 OR SAFE.PARSE_DATE('%d%m%Y',c.PaymentDate) IS NULL OR NULLIF(TRIM(c.PaymentMethod),'') IS NULL OR NULLIF(TRIM(c.PaymentChannel),'') IS NULL)) paid_required,
  COUNTIF(LOWER(c.TransactionStatus)='pending' AND c.PaymentDate!='') pending_date,
  COUNTIF(t.charge_id IS NULL AND (s.U_OrderItem IS NULL OR LOWER(s.TransactionStatus)!='paid') AND LOWER(c.TransactionStatus)='paid') unrelated_flip,
  COUNTIF(LOWER(c.InsuranceGroup)='health' AND SAFE_CAST(c.Period AS INT64)=SAFE_CAST(c.TotalPeriods AS INT64) AND t.charge_id IS NOT NULL) silent_skip_shape
 FROM `{P}.sap_integration_v3.r2b_batch20_newpay_candidate` c
 LEFT JOIN `{P}.sap_integration_v3.r2b_batch20_target` t ON t.order_id=c.OrderID AND t.period=SAFE_CAST(c.Period AS INT64)
 LEFT JOIN sap s ON s.U_OrderItem=c.OrderItem AND SAFE_CAST(s.U_Period AS INT64)=SAFE_CAST(c.Period AS INT64)
 GROUP BY c.OrderItem
), later AS (
 SELECT DISTINCT c.OrderItem order_item FROM `{P}.sap_integration_v3.r2b_batch20_newpay_candidate` c
 JOIN `{P}.sap_integration_v3.r2b_batch20_target` t ON t.order_id=c.OrderID AND t.period=SAFE_CAST(c.Period AS INT64)
 JOIN `{P}.sap_integration_v3.r2b_batch20_sap_current` s ON s.U_OrderItem=c.OrderItem AND SAFE_CAST(s.U_Period AS INT64)>t.period AND LOWER(s.TransactionStatus)='paid'
), cancelled AS (
 SELECT DISTINCT o.human_id order_id FROM `{P}.careos.careos_order_items` i
 JOIN `{P}.careos.careos_orders` o ON i.order_id=o.id OR i.order_id=CONCAT('orders/',o.id)
 WHERE i.is_cancelled IS TRUE OR i.cancel_time IS NOT NULL
), refunded AS (
 SELECT DISTINCT REGEXP_REPLACE(t.`order`,r'^orders/','') order_id FROM `{P}.careos.carepay_transactions` t JOIN `{P}.careos.carepay_refunds` r ON r.transaction_id=t.id
)
SELECT a.*,CASE
 WHEN l.order_item IS NOT NULL THEN 'LATER_PAID_PERIOD'
 WHEN c.order_id IS NOT NULL THEN 'CANCELLED'
 WHEN f.order_id IS NOT NULL THEN 'REFUNDED'
 WHEN rows_n!=total_n OR periods_n!=total_n OR total_n IS NULL THEN 'INCOMPLETE_SPINE'
 WHEN target_rows=0 THEN 'TARGET_NOT_EMITTED'
 WHEN silent_skip_shape>0 THEN 'SILENT_SKIP_RISK'
 WHEN target_bad>0 THEN 'TARGET_MISMATCH'
 WHEN paid_drift>0 THEN 'SAP_PAID_DRIFT_UNFIXED'
 WHEN december_date>0 THEN 'DECEMBER_PAYMENT_DATE'
 WHEN insurer29>0 THEN 'INSURER_29'
 WHEN long_policy>0 THEN 'POLICYNO_TOO_LONG'
 WHEN c_order>0 OR bad_status>0 OR paid_required>0 OR pending_date>0 OR unrelated_flip>0 THEN 'PRE_EXPORT_GATE'
 ELSE 'PASS' END disposition
FROM a LEFT JOIN later l USING(order_item) LEFT JOIN cancelled c USING(order_id) LEFT JOIN refunded f USING(order_id);

CREATE OR REPLACE TABLE `{P}.sap_integration_v3.r2b_batch20_newpay_export`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
SELECT c.* EXCEPT(route) FROM `{P}.sap_integration_v3.r2b_batch20_newpay_candidate` c
JOIN `{P}.sap_integration_v3.r2b_batch20_newpay_validation` v ON v.order_item=c.OrderItem AND v.disposition='PASS';

CREATE OR REPLACE TABLE `{P}.sap_integration_v3.r2b_batch20_create_raw`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
WITH wanted AS (
 SELECT DISTINCT order_id FROM `{P}.sap_integration_v3.r2b_batch20_target` t
 WHERE NOT EXISTS(SELECT 1 FROM `{P}.sap_integration_v3.r2b_batch20_sap_current` s WHERE s.matched_order_id=t.order_id)
), src AS (
 SELECT 'RCB_MOTOR' route,TO_JSON_STRING(v) payload FROM `{P}.sap_view.RCB_Motor_process_create` v JOIN wanted w ON w.order_id=v.OrderID
 UNION ALL SELECT 'RCB_NONMOTOR',TO_JSON_STRING(v) FROM `{P}.sap_view.RCB_NonMotor_process_1_create` v JOIN wanted w ON w.order_id=v.OrderID
 UNION ALL SELECT 'RCL_MOTOR',TO_JSON_STRING(v) FROM `{P}.sap_view.RCL_Motor_process_1_create` v JOIN wanted w ON w.order_id=v.OrderID
 UNION ALL SELECT 'RCL_NONMOTOR',TO_JSON_STRING(v) FROM `{P}.sap_view.RCL_NonMotor_process_1_create` v JOIN wanted w ON w.order_id=v.OrderID
)
SELECT route,{JSON_COLS} FROM src;

CREATE OR REPLACE TABLE `{P}.sap_integration_v3.r2b_batch20_create_candidate`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
SELECT r.* REPLACE(IF(t.charge_id IS NOT NULL AND LOWER(r.TransactionStatus)='paid',FORMAT_DATE('%d%m%Y',t.charge_date_ict),r.PaymentDate) AS PaymentDate)
FROM `{P}.sap_integration_v3.r2b_batch20_create_raw` r
LEFT JOIN `{P}.sap_integration_v3.r2b_batch20_target` t ON t.order_id=r.OrderID AND t.period=SAFE_CAST(r.Period AS INT64)
QUALIFY ROW_NUMBER() OVER(PARTITION BY r.OrderItem,SAFE_CAST(r.Period AS INT64) ORDER BY t.charge_id)=1;

CREATE OR REPLACE TABLE `{P}.sap_integration_v3.r2b_batch20_create_validation`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
WITH wanted AS (SELECT order_id,ROUND(SUM(amount_thb),2) charged FROM `{P}.sap_integration_v3.r2b_batch20_target` t WHERE NOT EXISTS(SELECT 1 FROM `{P}.sap_integration_v3.r2b_batch20_sap_current` s WHERE s.matched_order_id=t.order_id) GROUP BY 1),
refund AS (SELECT DISTINCT REGEXP_REPLACE(t.`order`,r'^orders/','') order_id FROM `{P}.careos.carepay_transactions` t JOIN `{P}.careos.carepay_refunds` r ON r.transaction_id=t.id),
cancelled AS (SELECT o.human_id order_id,COUNTIF(i.is_cancelled IS TRUE OR i.cancel_time IS NOT NULL) n FROM `{P}.careos.careos_order_items` i JOIN `{P}.careos.careos_orders` o ON i.order_id=o.id OR i.order_id=CONCAT('orders/',o.id) GROUP BY 1),
e AS (SELECT OrderID order_id,STRING_AGG(DISTINCT route ORDER BY route) routes,COUNT(*) rows_n,COUNT(DISTINCT OrderItem) items,ROUND(SUM(IF(LOWER(TransactionStatus)='paid',SAFE_CAST(ActualReceived AS NUMERIC),0)),2) file_paid,COUNTIF(TRIM(InsurerCode)='29') ins29,COUNTIF(RIGHT(PaymentDate,6)='122026') dec,COUNTIF(OrderID LIKE 'C#%') c_order,COUNTIF(LENGTH(PolicyNo)>50) long_policy,COUNTIF(LOWER(TransactionStatus)='paid' AND(NULLIF(TRIM(PaymentMethod),'')IS NULL OR NULLIF(TRIM(PaymentChannel),'')IS NULL)) blank_payment FROM `{P}.sap_integration_v3.r2b_batch20_create_candidate` GROUP BY 1)
SELECT w.order_id,e.routes,e.rows_n,e.items,e.file_paid,w.charged,CASE
 WHEN e.order_id IS NULL AND w.order_id IN ('L79494051','L81269671') THEN 'VIEW_NO_EMIT_UPSTREAM_DASHBOARD'
 WHEN e.order_id IS NULL THEN 'VIEW_NO_EMIT_OTHER'
 WHEN STRPOS(e.routes,',')>0 THEN 'MULTIPLE_CREATE_ROUTES'
 WHEN COALESCE(c.n,0)>0 THEN 'CANCELLED'
 WHEN r.order_id IS NOT NULL THEN 'REFUNDED'
 WHEN e.ins29>0 THEN 'INSURER_29'
 WHEN ABS(e.file_paid-w.charged)>0.01 THEN 'PAID_AMOUNT_MISMATCH'
 WHEN e.dec>0 OR e.c_order>0 OR e.long_policy>0 OR e.blank_payment>0 THEN 'PRE_EXPORT_GATE'
 ELSE 'PASS' END disposition
FROM wanted w LEFT JOIN e USING(order_id) LEFT JOIN refund r USING(order_id) LEFT JOIN cancelled c USING(order_id);

CREATE OR REPLACE TABLE `{P}.sap_integration_v3.r2b_batch20_create_export`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
SELECT c.* EXCEPT(route) FROM `{P}.sap_integration_v3.r2b_batch20_create_candidate` c JOIN `{P}.sap_integration_v3.r2b_batch20_create_validation` v ON v.order_id=c.OrderID AND v.disposition='PASS';

ASSERT NOT EXISTS(SELECT 1 FROM `{P}.sap_integration_v3.r2b_batch20_newpay_export` WHERE OrderID LIKE 'C#%' OR RIGHT(PaymentDate,6)='122026') AS 'Batch20 new-payment gate';
ASSERT NOT EXISTS(SELECT 1 FROM `{P}.sap_integration_v3.r2b_batch20_create_export` WHERE OrderID LIKE 'C#%' OR RIGHT(PaymentDate,6)='122026') AS 'Batch20 create gate';
"""


def export(table: str, route: str, filename: str, operation: str) -> dict[str, str]:
    if operation == "newpay":
        route_join = f"JOIN `{P}.sap_integration_v3.r2b_batch20_newpay_validation` v ON v.order_item=e.OrderItem AND v.route='{route}'"
        new_expr = f"LOWER(e.TransactionStatus)='paid' AND NOT EXISTS(SELECT 1 FROM `{P}.sap_integration_v3.r2b_batch20_sap_current` s WHERE s.U_OrderItem=e.OrderItem AND SAFE_CAST(s.U_Period AS INT64)=SAFE_CAST(e.Period AS INT64) AND LOWER(s.TransactionStatus)='paid')"
    else:
        route_join = f"WHERE EXISTS(SELECT 1 FROM `{P}.sap_integration_v3.r2b_batch20_create_raw` r WHERE r.OrderItem=e.OrderItem AND r.route='{route}')"
        new_expr = "LOWER(e.TransactionStatus)='paid'"
    count = int(q(f"SELECT COUNT(*) n FROM `{P}.sap_integration_v3.{table}` e {route_join}").decode().strip().splitlines()[-1])
    if count == 0:
        return {}
    data = q(f"SELECT {COLS} FROM `{P}.sap_integration_v3.{table}` e {route_join} ORDER BY OrderID,OrderItem,SAFE_CAST(Period AS INT64)")
    rows = list(csv.reader(io.StringIO(data.decode())))
    if not rows or rows[0] != COLS.split(",") or any(len(row) != 56 for row in rows):
        raise RuntimeError(f"{filename}: 56-column positional readback failed")
    if len(rows) == 1:
        return {}
    path = (OUT / filename).resolve()
    path.write_bytes(data)
    print(str(path), flush=True)
    metric = next(csv.DictReader(io.StringIO(q(f"SELECT COUNT(*) row_count,COUNT(DISTINCT e.OrderItem) items,COUNTIF({new_expr}) new_postings,ROUND(SUM(IF({new_expr},SAFE_CAST(e.ActualReceived AS NUMERIC),0)),2) thb,STRING_AGG(DISTINCT IF({new_expr},e.PaymentDate,NULL)) payment_dates FROM `{P}.sap_integration_v3.{table}` e {route_join}").decode())))
    return {"file": filename, "absolute_path": str(path), "sha256": hashlib.sha256(data).hexdigest(), **metric}


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    statements = SQL.strip().split(";\n")
    if "--export-only" not in sys.argv:
        run(";\n".join(statements[5:]) if "--resume" in sys.argv else SQL)
    specs = [
        ("r2b_batch20_newpay_export", "RCL_MOTOR", "INSURANCE_RCB_06_RCL_MOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_BATCH20A_20261201.csv", "newpay"),
        ("r2b_batch20_newpay_export", "RCL_NONMOTOR", "INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_BATCH20B_20261201.csv", "newpay"),
        ("r2b_batch20_create_export", "RCB_MOTOR", "INSURANCE_RCB_01_RCB_MOTOR_PROCESS_1_CREATE_RECOVERY_BATCH20C_20261201.csv", "create"),
        ("r2b_batch20_create_export", "RCB_NONMOTOR", "INSURANCE_RCB_01_RCB_NONMOTOR_PROCESS_1_CREATE_RECOVERY_BATCH20D_20261201.csv", "create"),
        ("r2b_batch20_create_export", "RCL_MOTOR", "INSURANCE_RCB_05_RCL_MOTOR_PROCESS_1_CREATE_RECOVERY_BATCH20E_20261201.csv", "create"),
        ("r2b_batch20_create_export", "RCL_NONMOTOR", "INSURANCE_RCB_03_RCL_NONMOTOR_PROCESS_1_CREATE_RECOVERY_BATCH20F_20261201.csv", "create"),
    ]
    manifest = [m for m in (export(*s) for s in specs) if m]
    (OUT / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    (OUT / "newpay_dispositions.csv").write_bytes(q(f"SELECT * FROM `{P}.sap_integration_v3.r2b_batch20_newpay_validation` ORDER BY disposition,order_item"))
    (OUT / "create_dispositions.csv").write_bytes(q(f"SELECT * FROM `{P}.sap_integration_v3.r2b_batch20_create_validation` ORDER BY disposition,order_id"))
    (OUT / "remaining_customer_free.csv").write_bytes(q(f"SELECT COALESCE(n.order_item,t.order_id) order_item,t.period,t.amount_thb,t.charge_date_ict,COALESCE(n.disposition,c.disposition,'NO_VIEW_ROW_OR_ITEM_MAPPING') reason,CASE WHEN COALESCE(n.disposition,c.disposition) IN ('PAID_AMOUNT_MISMATCH','SAP_PAID_DRIFT_UNFIXED') THEN 'Accounting' ELSE 'Aware' END owner FROM `{P}.sap_integration_v3.r2b_batch20_target` t LEFT JOIN `{P}.sap_integration_v3.r2b_batch20_newpay_validation` n ON STARTS_WITH(n.order_item,CONCAT(t.order_id,'-')) LEFT JOIN `{P}.sap_integration_v3.r2b_batch20_create_validation` c ON c.order_id=t.order_id WHERE COALESCE(n.disposition,c.disposition,'NO_VIEW_ROW_OR_ITEM_MAPPING')!='PASS' ORDER BY t.order_id,t.period"))
    print(json.dumps(manifest), flush=True)
