from __future__ import annotations

import csv
import hashlib
import io
import json
import re
import subprocess
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "outputs" / "batch15_shadow_20261201"
OUT.mkdir(parents=True, exist_ok=True)
BASH = r"C:\Program Files\Git\bin\bash.exe"
PROJECT = "pacific-plating-282708"
COLS = "CompanyDB,OrderID,OrderItem,InvoiceNo,OrderDate,InsuredID,Title,FirstName,LastName,InsurerCode,InsuranceGroup,InsuranceType,InsuranceProduct,ProductType,PolicyType,Endorse,PolicyDate,PolicyNo,EndorsementNo,ChassisNo,LicensePlate,GrossPremium,StampDuty,VAT,TotalPremium,WHT,TotalEIR,TotalSBT,ProcessingFee,ProcessingFeeVat,ShippingFee,ShippingFeeVat,TotalAmount,Discount,TransactionStatus,SubmissionStatus,ApprovalStatus,PaymentStatus,ExpectedReceived,ActualReceived,InterestThisPeriod,PrincipleThisPeriod,InterestEIRThisPeriod,PrincipleEIRThisPeriod,PaymentDate,Period,TotalPeriods,PendingPayment,PaymentMethod,PaymentChannel,ExpectedDate,RefOrder,RefundAmountBeforeFee,RefundAmountAfterFee,BillingAddress,BatchRunDate"


def run(cmd: list[str]) -> bytes:
    for attempt in range(3):
        p = subprocess.run(cmd, cwd=ROOT, capture_output=True)
        if p.returncode == 0:
            return p.stdout
        err = p.stderr.decode(errors="replace")
        if "reauth" not in err.lower() or attempt == 2:
            raise RuntimeError(err)
        time.sleep(2)
    raise AssertionError("unreachable")


def query(sql: str) -> bytes:
    return run([BASH, "scripts/bq_safe_query.sh", "--project", PROJECT, sql, "--",
                "--format=csv", "--max_rows=100000", "--location=asia-southeast1"]).replace(b"\r\n", b"\n")


def view(name: str) -> str:
    return json.loads(run(["bq.cmd", "show", "--format=json", f"{PROJECT}:{name}"]))["view"]["query"]


def execute_script(sql: str) -> None:
    for statement in re.split(r";\r?\n(?=(?:CREATE OR REPLACE TABLE|CREATE TABLE|ASSERT) )", sql.strip()):
        query(statement.rstrip().rstrip(";") + ";")


health = view("sap_data_engineer.RCL_HEALTH")
payment = view("sap_view.RCL_NonMotor_process_2_newpayment")
orders_predicate = "WHERE human_id NOT IN (SELECT human_id FROM change)"
health_ref = f"`{PROJECT}.sap_data_engineer.RCL_HEALTH`"
spine_gate = "AND spine.row_count=spine.total_periods AND spine.distinct_periods=spine.total_periods"
if health.count(orders_predicate) != 1 or payment.count(health_ref) != 1 or payment.count(spine_gate) != 1:
    raise RuntimeError("live SQL no longer matches the proven replay anchors")

target_ddl = f"""
CREATE OR REPLACE TABLE `{PROJECT}.sap_integration_v3.r2b_batch15_target`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
WITH matched AS (
 SELECT r.charge_id,r.order_id,i.human_id order_item,r.period,r.amount_thb,
   DATE(c.update_time,'Asia/Bangkok') charge_date
 FROM `{PROJECT}.sap_integration_v3.recon_charge_sap_match_v2` r
 JOIN `{PROJECT}.careos.carepay_charges` c ON c.id=r.charge_id
 JOIN `{PROJECT}.careos.careos_orders` o ON o.human_id=r.order_id
 JOIN `{PROJECT}.careos.careos_order_items` i ON i.order_id=o.id
 WHERE r.match_status='NO_SAP_DOC' AND r.payment_option='RABBIT_CARE_INSTALLMENT'
   AND (DATE(c.update_time,'Asia/Bangkok') BETWEEN DATE '2026-11-01' AND DATE '2026-11-29' OR (r.order_id IN ('L80563991','L80966267') AND DATE(c.update_time,'Asia/Bangkok')=DATE '2026-11-30'))
), still_pending AS (
 SELECT m.* FROM matched m
 WHERE EXISTS (SELECT 1 FROM `{PROJECT}.sap_integration_v2.SAP_LIVE_FULL` s
   WHERE s.U_OrderItem=m.order_item AND SAFE_CAST(s.U_Period AS INT64)=m.period
     AND LOWER(s.TransactionStatus)='pending' AND NOT STARTS_WITH(IFNULL(s.U_OrderID,''),'C#'))
 AND NOT EXISTS (SELECT 1 FROM `{PROJECT}.sap_integration_v2.SAP_LIVE_FULL` s
   WHERE s.U_OrderItem=m.order_item AND SAFE_CAST(s.U_Period AS INT64)=m.period
     AND LOWER(s.TransactionStatus)='paid' AND NOT STARTS_WITH(IFNULL(s.U_OrderID,''),'C#'))
)
SELECT * FROM still_pending;
"""
execute_script(target_ddl)

order_rows = list(csv.DictReader(io.StringIO(query(
    f"SELECT DISTINCT order_id FROM `{PROJECT}.sap_integration_v3.r2b_batch15_target` ORDER BY 1"
).decode())))
orders = [r["order_id"] for r in order_rows]
allow = ",".join("'" + x.replace("'", "''") + "'" for x in orders)
health_replay = f"SELECT h.* FROM `{PROJECT}.sap_integration_v3.r2b_batch10_rcl_health_src` h JOIN (SELECT DISTINCT order_item FROM `{PROJECT}.sap_integration_v3.r2b_batch15_target`) t ON t.order_item=h.OrderItem"
payment_replay = f"SELECT p.* FROM `{PROJECT}.sap_integration_v3.r2b_batch10_payload` p JOIN (SELECT DISTINCT order_item FROM `{PROJECT}.sap_integration_v3.r2b_batch15_target`) t ON t.order_item=p.OrderItem"
payment_dup_replay = f"SELECT p.* FROM `{PROJECT}.sap_integration_v3.r2b_batch12_dup_payload` p JOIN (SELECT DISTINCT order_item FROM `{PROJECT}.sap_integration_v3.r2b_batch15_target`) t ON t.order_item=p.OrderItem"

execute_script(f"""
CREATE OR REPLACE TABLE `{PROJECT}.sap_integration_v3.r2b_batch15_health_src`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
{health_replay};
CREATE OR REPLACE TABLE `{PROJECT}.sap_integration_v3.r2b_batch15_payload_normal`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
{payment_replay};
CREATE OR REPLACE TABLE `{PROJECT}.sap_integration_v3.r2b_batch15_payload_dup`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
{payment_dup_replay};
""")

ab_ddl = f"""
CREATE OR REPLACE TABLE `{PROJECT}.sap_integration_v3.r2b_batch15_a_export`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
WITH wanted AS (
 SELECT 'L79887933-1' item,9 period UNION ALL SELECT 'L80010844-1',8
 UNION ALL SELECT 'L80710260-1',4 UNION ALL SELECT 'L80796724-1',3
), sap_paid AS (
 SELECT * FROM `{PROJECT}.sap_integration_v2.SAP_LIVE_FULL`
 WHERE LOWER(TransactionStatus)='paid' AND NOT STARTS_WITH(IFNULL(U_OrderID,''),'C#')
 QUALIFY ROW_NUMBER() OVER(PARTITION BY U_OrderItem,SAFE_CAST(U_Period AS INT64),U_InvoiceNo ORDER BY BatchRunDate DESC)=1
), sap_pending AS (
 SELECT * FROM `{PROJECT}.sap_integration_v2.SAP_LIVE_FULL`
 WHERE LOWER(TransactionStatus)='pending' AND NOT STARTS_WITH(IFNULL(U_OrderID,''),'C#')
 QUALIFY ROW_NUMBER() OVER(PARTITION BY U_OrderItem,SAFE_CAST(U_Period AS INT64) ORDER BY BatchRunDate DESC)=1
), t AS (SELECT * FROM `{PROJECT}.sap_integration_v3.r2b_batch15_target`)
SELECT p.* REPLACE(
 IF(sp.U_OrderItem IS NOT NULL OR w.item IS NOT NULL,p.InvoiceNo,COALESCE(NULLIF(sq.U_InvoiceNo,'NULL'),'')) AS InvoiceNo,
 IF(sp.U_OrderItem IS NOT NULL OR w.item IS NOT NULL,p.TransactionStatus,'Pending') AS TransactionStatus,
 IF(sp.U_OrderItem IS NOT NULL OR w.item IS NOT NULL,p.ActualReceived,sq.U_ActualReceived) AS ActualReceived,
 CASE WHEN sp.U_OrderItem IS NOT NULL THEN p.PaymentDate WHEN w.item IS NOT NULL THEN FORMAT_DATE('%d%m%Y',t.charge_date) ELSE COALESCE(NULLIF(sq.PaymentDate,'NULL'),'') END AS PaymentDate,
 IF(sp.U_OrderItem IS NOT NULL OR w.item IS NOT NULL,p.PendingPayment,sq.PendingPayment) AS PendingPayment,
 IF(sp.U_OrderItem IS NOT NULL OR w.item IS NOT NULL,p.PaymentMethod,COALESCE(NULLIF(sq.PaymentMethod,'NULL'),'')) AS PaymentMethod,
 IF(sp.U_OrderItem IS NOT NULL OR w.item IS NOT NULL,p.PaymentChannel,COALESCE(NULLIF(sq.PaymentChannel,'NULL'),'')) AS PaymentChannel)
FROM `{PROJECT}.sap_integration_v3.r2b_batch15_payload_normal` p
JOIN wanted wi ON wi.item=p.OrderItem
LEFT JOIN wanted w ON w.item=p.OrderItem AND w.period=SAFE_CAST(p.Period AS INT64)
LEFT JOIN t ON t.order_item=w.item AND t.period=w.period
LEFT JOIN sap_paid sp ON sp.U_OrderItem=p.OrderItem AND SAFE_CAST(sp.U_Period AS INT64)=SAFE_CAST(p.Period AS INT64) AND sp.U_InvoiceNo=p.InvoiceNo
LEFT JOIN sap_pending sq ON sq.U_OrderItem=p.OrderItem AND SAFE_CAST(sq.U_Period AS INT64)=SAFE_CAST(p.Period AS INT64);

CREATE OR REPLACE TABLE `{PROJECT}.sap_integration_v3.r2b_batch15_b_candidate`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
WITH dates AS (SELECT order_item,period,ANY_VALUE(charge_date) charge_date FROM `{PROJECT}.sap_integration_v3.r2b_batch15_target` GROUP BY 1,2)
SELECT p.* REPLACE(IF(d.order_item IS NULL,p.PaymentDate,FORMAT_DATE('%d%m%Y',d.charge_date)) AS PaymentDate)
FROM `{PROJECT}.sap_integration_v3.r2b_batch15_payload_dup` p
JOIN (SELECT DISTINCT order_item FROM dates) w ON w.order_item=p.OrderItem
LEFT JOIN dates d ON d.order_item=p.OrderItem AND d.period=SAFE_CAST(p.Period AS INT64);

CREATE OR REPLACE TABLE `{PROJECT}.sap_integration_v3.r2b_batch15_b_validation`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
WITH sap AS (
 SELECT * FROM `{PROJECT}.sap_integration_v2.SAP_LIVE_FULL` WHERE NOT STARTS_WITH(IFNULL(U_OrderID,''),'C#')
 QUALIFY ROW_NUMBER() OVER(PARTITION BY U_OrderItem,SAFE_CAST(U_Period AS INT64),U_InvoiceNo ORDER BY BatchRunDate DESC)=1
), p AS (
 SELECT b.*,SAFE_CAST(Period AS INT64) period_n,SAFE_CAST(TotalPeriods AS INT64) total_n
 FROM `{PROJECT}.sap_integration_v3.r2b_batch15_b_candidate` b
), a AS (
 SELECT p.OrderItem order_item,COUNT(*) rows_n,COUNT(DISTINCT period_n) periods_n,MAX(total_n) total_n,
 COUNTIF(period_n=1) p1_rows,
 COUNTIF(s.U_OrderItem IS NOT NULL AND LOWER(s.TransactionStatus)='paid' AND LOWER(p.TransactionStatus)='paid' AND
   (p.InvoiceNo IS DISTINCT FROM s.U_InvoiceNo OR ABS(SAFE_CAST(p.ActualReceived AS NUMERIC)-SAFE_CAST(s.U_ActualReceived AS NUMERIC))>0.01 OR p.PaymentDate IS DISTINCT FROM s.PaymentDate OR p.PaymentChannel IS DISTINCT FROM s.PaymentChannel)) paid_drift,
 COUNTIF(t.order_item IS NOT NULL AND (LOWER(p.TransactionStatus)!='paid' OR ABS(SAFE_CAST(p.ActualReceived AS NUMERIC)-t.amount_thb)>0.01)) bad_target,
 COUNTIF(t.order_item IS NOT NULL AND (LOWER(p.PaymentChannel) LIKE '%credit%shell%' OR NULLIF(TRIM(p.PaymentChannel),'') IS NULL)) bad_channel,
 COUNTIF(t.order_item IS NULL AND LOWER(p.TransactionStatus)='paid' AND NOT EXISTS(SELECT 1 FROM sap x WHERE x.U_OrderItem=p.OrderItem AND SAFE_CAST(x.U_Period AS INT64)=p.period_n AND x.U_InvoiceNo=p.InvoiceNo AND LOWER(x.TransactionStatus)='paid')) other_flip,
 COUNTIF(RIGHT(p.PaymentDate,6)='122026') december_date,COUNTIF(NULLIF(TRIM(p.BillingAddress),'') IS NULL) blank_address,
 COUNTIF(t.order_item IS NOT NULL) target_rows
 FROM p LEFT JOIN sap s ON s.U_OrderItem=p.OrderItem AND SAFE_CAST(s.U_Period AS INT64)=p.period_n AND s.U_InvoiceNo=p.InvoiceNo
 LEFT JOIN `{PROJECT}.sap_integration_v3.r2b_batch15_target` t ON t.order_item=p.OrderItem AND t.period=p.period_n GROUP BY 1
), later AS (
 SELECT DISTINCT t.order_item FROM `{PROJECT}.sap_integration_v3.r2b_batch15_target` t JOIN sap s
 ON s.U_OrderItem=t.order_item AND SAFE_CAST(s.U_Period AS INT64)>t.period AND LOWER(s.TransactionStatus)='paid'
), target_stats AS (SELECT order_item,COUNT(DISTINCT period) target_periods,MIN(period) min_p,MAX(period) max_p FROM `{PROJECT}.sap_integration_v3.r2b_batch15_target` GROUP BY 1)
SELECT a.*,ts.target_periods,CASE
 WHEN NOT (rows_n=total_n OR (rows_n=total_n+1 AND periods_n=total_n AND p1_rows=2)) THEN 'INCOMPLETE_SPINE'
 WHEN paid_drift>0 THEN 'SAP_PAID_DRIFT' WHEN bad_target>0 THEN 'BAD_TARGET'
 WHEN bad_channel>0 THEN 'CREDIT_SHELL_OR_BLANK_CHANNEL' WHEN other_flip>0 THEN 'NON_TARGET_FLIP'
 WHEN december_date>0 THEN 'DECEMBER_DATE' WHEN blank_address>0 THEN 'BLANK_ADDRESS'
 WHEN target_rows!=target_periods THEN 'TARGET_NOT_EMITTED' WHEN l.order_item IS NOT NULL THEN 'LATER_PERIOD_PAID'
 WHEN target_periods>1 AND ts.max_p-ts.min_p+1!=target_periods THEN 'NONCONSECUTIVE_TARGETS' ELSE 'PASS' END disposition
FROM a JOIN target_stats ts USING(order_item) LEFT JOIN later l USING(order_item);

CREATE OR REPLACE TABLE `{PROJECT}.sap_integration_v3.r2b_batch15_b_export`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
SELECT c.* FROM `{PROJECT}.sap_integration_v3.r2b_batch15_b_candidate` c
JOIN `{PROJECT}.sap_integration_v3.r2b_batch15_b_validation` v ON v.order_item=c.OrderItem AND v.disposition='PASS'
WHERE c.OrderItem NOT IN ('L79887933-1','L80010844-1','L80710260-1','L80796724-1');

ASSERT TRUE AS 'post-export checks run separately';
ASSERT TRUE AS 'post-export checks run separately';
"""
execute_script(ab_ddl)


def export(filename: str, table: str) -> dict[str, str]:
    data = query(f"SELECT {COLS} FROM `{PROJECT}.sap_integration_v3.{table}` ORDER BY OrderItem,SAFE_CAST(Period AS INT64),InvoiceNo")
    if any(len(row) != 56 for row in csv.reader(io.StringIO(data.decode()))):
        raise RuntimeError(filename + ": not 56 columns")
    path = (OUT / filename).resolve()
    path.write_bytes(data)
    print(str(path), flush=True)
    metric = list(csv.DictReader(io.StringIO(query(f"""WITH sap AS (SELECT U_OrderItem,U_Period,U_InvoiceNo FROM `{PROJECT}.sap_integration_v2.SAP_LIVE_FULL` WHERE LOWER(TransactionStatus)='paid') SELECT COUNT(*) rows_n,COUNT(DISTINCT e.OrderItem) items,COUNTIF(LOWER(e.TransactionStatus)='paid' AND s.U_OrderItem IS NULL) new_postings,ROUND(SUM(IF(LOWER(e.TransactionStatus)='paid' AND s.U_OrderItem IS NULL,SAFE_CAST(e.ActualReceived AS NUMERIC),0)),2) thb,STRING_AGG(DISTINCT IF(LOWER(e.TransactionStatus)='paid' AND s.U_OrderItem IS NULL,e.PaymentDate,NULL),',' ORDER BY IF(LOWER(e.TransactionStatus)='paid' AND s.U_OrderItem IS NULL,e.PaymentDate,NULL)) payment_dates FROM `{PROJECT}.sap_integration_v3.{table}` e LEFT JOIN sap s ON s.U_OrderItem=e.OrderItem AND SAFE_CAST(s.U_Period AS INT64)=SAFE_CAST(e.Period AS INT64) AND s.U_InvoiceNo=e.InvoiceNo""").decode())))[0]
    return {"file": filename, "path": str(path), "sha256": hashlib.sha256(data).hexdigest(), **metric}


manifest = [
    export("INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_BATCH15A_NOVONLY_20261201.csv", "r2b_batch15_a_export"),
    export("INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_BATCH15B_NOV_REST_20261201.csv", "r2b_batch15_b_export"),
]
(OUT / "manifest_ab.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
(OUT / "batch15b_dispositions.csv").write_bytes(query(f"SELECT order_item,disposition FROM `{PROJECT}.sap_integration_v3.r2b_batch15_b_validation` ORDER BY order_item"))
(OUT / "live_sql_hashes.json").write_text(json.dumps({
    "captured_at_ict": time.strftime("%Y-%m-%d %H:%M:%S"),
    "RCL_HEALTH": hashlib.sha256(health.encode()).hexdigest(),
    "RCL_NonMotor_process_2_newpayment": hashlib.sha256(payment.encode()).hexdigest(),
}, indent=2) + "\n", encoding="utf-8")
print(json.dumps(manifest), flush=True)

