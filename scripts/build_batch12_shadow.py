from __future__ import annotations

import csv, hashlib, io, json, subprocess, sys
from decimal import Decimal
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "outputs" / "batch12_shadow_20261201"
OUT.mkdir(parents=True, exist_ok=True)
BASH = r"C:\Program Files\Git\bin\bash.exe"
PROJECT = "pacific-plating-282708"
COLS = "CompanyDB,OrderID,OrderItem,InvoiceNo,OrderDate,InsuredID,Title,FirstName,LastName,InsurerCode,InsuranceGroup,InsuranceType,InsuranceProduct,ProductType,PolicyType,Endorse,PolicyDate,PolicyNo,EndorsementNo,ChassisNo,LicensePlate,GrossPremium,StampDuty,VAT,TotalPremium,WHT,TotalEIR,TotalSBT,ProcessingFee,ProcessingFeeVat,ShippingFee,ShippingFeeVat,TotalAmount,Discount,TransactionStatus,SubmissionStatus,ApprovalStatus,PaymentStatus,ExpectedReceived,ActualReceived,InterestThisPeriod,PrincipleThisPeriod,InterestEIRThisPeriod,PrincipleEIRThisPeriod,PaymentDate,Period,TotalPeriods,PendingPayment,PaymentMethod,PaymentChannel,ExpectedDate,RefOrder,RefundAmountBeforeFee,RefundAmountAfterFee,BillingAddress,BatchRunDate"

def run(cmd):
    return subprocess.run(cmd, cwd=ROOT, check=True, capture_output=True).stdout

def qfile(path):
    return run([BASH, "scripts/bq_safe_query.sh", "--project", PROJECT, "-f", str(path), "--", "--location=asia-southeast1"])

def query(sql):
    return run([BASH, "scripts/bq_safe_query.sh", "--project", PROJECT, sql, "--", "--format=csv", "--max_rows=100000", "--location=asia-southeast1"]).replace(b"\r\n", b"\n")

def view(name):
    return json.loads(run(["bq.cmd", "show", "--format=json", f"{PROJECT}:{name}"]))["view"]["query"]

payment = view("sap_view.RCL_NonMotor_process_2_newpayment")
old_ref = "`pacific-plating-282708.sap_data_engineer.RCL_HEALTH`"
new_ref = "`pacific-plating-282708.sap_integration_v3.r2b_batch10_rcl_health_src`"
gate = "AND spine.row_count=spine.total_periods AND spine.distinct_periods=spine.total_periods"
if payment.count(old_ref) != 1 or payment.count(gate) != 1:
    raise RuntimeError("Current live view no longer has the expected source reference/gate exactly once")
replay = payment.replace(old_ref, new_ref, 1).replace(gate, "", 1)

sql = f"""
CREATE TABLE `{PROJECT}.sap_integration_v3.r2b_batch12_a_export`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
WITH candidate AS (
 SELECT p.* FROM `{PROJECT}.sap_integration_v3.r2b_batch10_payload` p
 JOIN `{PROJECT}.sap_integration_v3.r2b_batch10_validation` v ON v.order_item=p.OrderItem
 WHERE v.disposition='EXCLUDED_OTHER_PERIOD_TO_PAID'
), bad AS (
 SELECT DISTINCT a.OrderItem FROM candidate a JOIN candidate b
 ON a.OrderItem=b.OrderItem AND SAFE_CAST(a.Period AS INT64)<SAFE_CAST(b.Period AS INT64)
 WHERE LOWER(a.TransactionStatus)='pending' AND LOWER(b.TransactionStatus)='paid'
)
SELECT * FROM candidate WHERE OrderItem NOT IN (SELECT OrderItem FROM bad);

CREATE TABLE `{PROJECT}.sap_integration_v3.r2b_batch12_dup_payload`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
SELECT replay.* FROM (
{replay}
) replay
WHERE replay.OrderItem IN (
 SELECT order_item FROM `{PROJECT}.sap_integration_v3.r2b_batch10_validation`
 WHERE disposition='BLOCKED_SPINE_GATE'
);

CREATE TABLE `{PROJECT}.sap_integration_v3.r2b_batch12_dup_validation`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
WITH target AS (
 SELECT t.order_item,t.period,t.amount_thb,c.third_party_id
 FROM `{PROJECT}.sap_integration_v3.r2b_batch9_target_20261201` t
 JOIN `{PROJECT}.careos.carepay_charges` c ON c.id=t.charge_id
 WHERE t.route='NONMOTOR'
), p AS (
 SELECT x.*,SAFE_CAST(Period AS INT64) period_n,SAFE_CAST(TotalPeriods AS INT64) total_n
 FROM `{PROJECT}.sap_integration_v3.r2b_batch12_dup_payload` x
), agg AS (
 SELECT p.OrderItem order_item,COUNT(*) rows_n,COUNT(DISTINCT period_n) periods_n,MAX(total_n) total_n,
 COUNTIF(period_n=1 AND LOWER(TransactionStatus)='paid') p1_paid,
 COUNTIF(t.order_item IS NOT NULL) target_rows,
 COUNTIF(t.order_item IS NOT NULL AND LOWER(TransactionStatus)='paid' AND InvoiceNo=t.third_party_id
   AND ABS(SAFE_CAST(ActualReceived AS NUMERIC)-t.amount_thb)<=0.01) target_ok,
 COUNTIF(NULLIF(TRIM(PolicyNo),'') IS NULL OR NULLIF(TRIM(BillingAddress),'') IS NULL) required_missing,
 COUNTIF(LOWER(TransactionStatus)='paid' AND (NULLIF(TRIM(InvoiceNo),'') IS NULL OR NULLIF(TRIM(PaymentDate),'') IS NULL OR NULLIF(TRIM(PaymentChannel),'') IS NULL)) malformed_paid
 FROM p LEFT JOIN target t ON t.order_item=p.OrderItem AND t.period=p.period_n GROUP BY 1
), skipped AS (
 SELECT DISTINCT a.OrderItem order_item FROM p a JOIN p b ON a.OrderItem=b.OrderItem AND a.period_n<b.period_n
 WHERE LOWER(a.TransactionStatus)='pending' AND LOWER(b.TransactionStatus)='paid'
)
SELECT a.*,CASE
 WHEN rows_n!=total_n+1 OR periods_n!=total_n THEN 'BAD_DUPLICATE_SPINE'
 WHEN p1_paid!=2 THEN 'BAD_PERIOD1_EMISSION'
 WHEN target_rows!=1 OR target_ok!=1 THEN 'BAD_TARGET'
 WHEN required_missing!=0 THEN 'MISSING_POLICY_OR_ADDRESS'
 WHEN malformed_paid!=0 THEN 'MALFORMED_PAID'
 WHEN s.order_item IS NOT NULL THEN 'SKIPPED_PERIOD'
 ELSE 'PASS' END disposition
FROM agg a LEFT JOIN skipped s USING(order_item);

CREATE TABLE `{PROJECT}.sap_integration_v3.r2b_batch12_b_export`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
WITH chosen AS (SELECT order_item FROM `{PROJECT}.sap_integration_v3.r2b_batch12_dup_validation` WHERE disposition='PASS' ORDER BY total_n,order_item LIMIT 2)
SELECT p.* FROM `{PROJECT}.sap_integration_v3.r2b_batch12_dup_payload` p JOIN chosen c ON c.order_item=p.OrderItem;

CREATE TABLE `{PROJECT}.sap_integration_v3.r2b_batch12_c_export`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
WITH chosen AS (SELECT order_item FROM `{PROJECT}.sap_integration_v3.r2b_batch12_dup_validation` WHERE disposition='PASS' ORDER BY total_n,order_item LIMIT 2)
SELECT p.* FROM `{PROJECT}.sap_integration_v3.r2b_batch12_dup_payload` p
JOIN `{PROJECT}.sap_integration_v3.r2b_batch12_dup_validation` v ON v.order_item=p.OrderItem AND v.disposition='PASS'
LEFT JOIN chosen c ON c.order_item=p.OrderItem WHERE c.order_item IS NULL;

ASSERT NOT EXISTS (SELECT 1 FROM `{PROJECT}.sap_integration_v3.r2b_batch12_a_export` a JOIN `{PROJECT}.sap_integration_v3.r2b_batch12_a_export` b ON a.OrderItem=b.OrderItem AND SAFE_CAST(a.Period AS INT64)<SAFE_CAST(b.Period AS INT64) WHERE LOWER(a.TransactionStatus)='pending' AND LOWER(b.TransactionStatus)='paid') AS 'A must be contiguous through last Paid';
ASSERT NOT EXISTS (SELECT 1 FROM `{PROJECT}.sap_integration_v3.r2b_batch12_dup_validation` WHERE disposition='PASS' AND (p1_paid!=2 OR target_ok!=1)) AS 'Duplicate test preservation/flip gate';
"""
sp = OUT / "build_batch12.sql"
sp.write_text(sql, encoding="utf-8", newline="\n")
if "--export-only" not in sys.argv:
    qfile(sp)

files = [
 ("INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_BATCH12A_MULTIPERIOD_20261201.csv", "r2b_batch12_a_export"),
 ("INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_BATCH12B_DUPP1_TEST_20261201.csv", "r2b_batch12_b_export"),
 ("INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_BATCH12C_DUPP1_REST_20261201.csv", "r2b_batch12_c_export"),
]
manifest=[]
for filename, table in files:
    data=query(f"SELECT {COLS} FROM `{PROJECT}.sap_integration_v3.{table}` ORDER BY OrderItem,SAFE_CAST(Period AS INT64),InvoiceNo")
    parsed=list(csv.DictReader(io.StringIO(data.decode())))
    if any(len(r)!=56 for r in csv.reader(io.StringIO(data.decode()))): raise RuntimeError(f"{filename}: not 56 columns")
    path=(OUT/filename).resolve(); path.write_bytes(data)
    metric_sql=f"WITH sap AS (SELECT U_OrderItem,U_Period,U_InvoiceNo FROM `{PROJECT}.sap_integration_v2.SAP_LIVE_FULL` WHERE LOWER(TransactionStatus)='paid') SELECT COUNT(*) rows_n,COUNT(DISTINCT e.OrderItem) items,COUNTIF(LOWER(e.TransactionStatus)='paid' AND s.U_OrderItem IS NULL) new_postings,ROUND(SUM(IF(LOWER(e.TransactionStatus)='paid' AND s.U_OrderItem IS NULL,SAFE_CAST(e.ActualReceived AS NUMERIC),0)),2) thb FROM `{PROJECT}.sap_integration_v3.{table}` e LEFT JOIN sap s ON s.U_OrderItem=e.OrderItem AND s.U_Period=SAFE_CAST(e.Period AS INT64) AND s.U_InvoiceNo=e.InvoiceNo"
    metrics=list(csv.DictReader(io.StringIO(query(metric_sql).decode())))[0]
    manifest.append(dict(file=filename,path=str(path),sha256=hashlib.sha256(data).hexdigest(),**metrics))

detail=query(f"SELECT order_item,disposition FROM `{PROJECT}.sap_integration_v3.r2b_batch12_dup_validation` ORDER BY order_item")
(OUT/"dup_validation.csv").write_bytes(detail)
dates=query(f"WITH sap AS (SELECT U_OrderItem,U_Period,U_InvoiceNo FROM `{PROJECT}.sap_integration_v2.SAP_LIVE_FULL` WHERE LOWER(TransactionStatus)='paid') SELECT e.OrderItem,e.Period,e.PaymentDate FROM `{PROJECT}.sap_integration_v3.r2b_batch12_a_export` e LEFT JOIN sap s ON s.U_OrderItem=e.OrderItem AND s.U_Period=SAFE_CAST(e.Period AS INT64) AND s.U_InvoiceNo=e.InvoiceNo WHERE LOWER(e.TransactionStatus)='paid' AND s.U_OrderItem IS NULL ORDER BY e.OrderItem,SAFE_CAST(e.Period AS INT64)")
(OUT/"batch12a_new_payment_dates.csv").write_bytes(dates)
(OUT/"manifest.json").write_text(json.dumps(manifest,indent=2)+"\n",encoding="utf-8")
for m in manifest: print("\t".join([m['file'],m['rows_n'],m['items'],m['new_postings'],m['thb'],m['sha256'],m['path']]))
print("DETAIL_FILES", OUT/"batch12a_new_payment_dates.csv", OUT/"dup_validation.csv")
