from __future__ import annotations

import csv, hashlib, io, json, subprocess, sys, time
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'outputs'/'batch15_shadow_20261201'; OUT.mkdir(parents=True,exist_ok=True)
BASH=r'C:\Program Files\Git\bin\bash.exe'; PROJECT='pacific-plating-282708'
COLS="CompanyDB,OrderID,OrderItem,InvoiceNo,OrderDate,InsuredID,Title,FirstName,LastName,InsurerCode,InsuranceGroup,InsuranceType,InsuranceProduct,ProductType,PolicyType,Endorse,PolicyDate,PolicyNo,EndorsementNo,ChassisNo,LicensePlate,GrossPremium,StampDuty,VAT,TotalPremium,WHT,TotalEIR,TotalSBT,ProcessingFee,ProcessingFeeVat,ShippingFee,ShippingFeeVat,TotalAmount,Discount,TransactionStatus,SubmissionStatus,ApprovalStatus,PaymentStatus,ExpectedReceived,ActualReceived,InterestThisPeriod,PrincipleThisPeriod,InterestEIRThisPeriod,PrincipleEIRThisPeriod,PaymentDate,Period,TotalPeriods,PendingPayment,PaymentMethod,PaymentChannel,ExpectedDate,RefOrder,RefundAmountBeforeFee,RefundAmountAfterFee,BillingAddress,BatchRunDate"

def run(cmd):
 for n in range(3):
  p=subprocess.run(cmd,cwd=ROOT,capture_output=True)
  if p.returncode==0:return p.stdout
  e=p.stderr.decode(errors='replace')
  if 'reauth' not in e.lower() or n==2:raise RuntimeError(e)
  time.sleep(2)

def q(sql):
 return run([BASH,'scripts/bq_safe_query.sh','--project',PROJECT,sql,'--','--format=csv','--max_rows=100000','--location=asia-southeast1']).replace(b'\r\n',b'\n')

ddl=f"""
CREATE OR REPLACE TABLE `{PROJECT}.sap_integration_v3.r2b_batch15_c_export`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
WITH wanted AS (
 SELECT DISTINCT order_item,root_class FROM `{PROJECT}.sap_integration_v3.r2b_batch11_classification`
 WHERE NOT skipped_period AND root_class IN ('A_CANCELLED_CHANGE_NONMOTOR','E_OTHER')
), source AS (
 SELECT p.* FROM `{PROJECT}.sap_integration_v3.r2b_batch11_nonmotor_payload` p
 JOIN wanted w ON w.order_item=p.OrderItem AND w.root_class='A_CANCELLED_CHANGE_NONMOTOR'
 UNION ALL
 SELECT p.* FROM `{PROJECT}.sap_view.RCL_NonMotor_process_2_newpayment` p
 JOIN wanted w ON w.order_item=p.OrderItem AND w.root_class='E_OTHER'
), valid AS (
 SELECT OrderItem FROM source GROUP BY 1
 HAVING COUNT(*)=MAX(SAFE_CAST(TotalPeriods AS INT64))
 AND COUNT(DISTINCT SAFE_CAST(Period AS INT64))=MAX(SAFE_CAST(TotalPeriods AS INT64))
)
SELECT s.* FROM source s JOIN valid v USING(OrderItem)
"""
if '--export-only' not in sys.argv: q(ddl)
data=q(f"SELECT {COLS} FROM `{PROJECT}.sap_integration_v3.r2b_batch15_c_export` ORDER BY OrderItem,SAFE_CAST(Period AS INT64),InvoiceNo")
if any(len(r)!=56 for r in csv.reader(io.StringIO(data.decode()))):raise RuntimeError('C not 56 columns')
path=(OUT/'INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_BATCH15C_JANOCT_CLAMPED_HOLD_20261201.csv').resolve()
path.write_bytes(data); print(path,flush=True)
metric=list(csv.DictReader(io.StringIO(q(f"""WITH sap AS (SELECT U_OrderItem,U_Period,U_InvoiceNo FROM `{PROJECT}.sap_integration_v2.SAP_LIVE_FULL` WHERE LOWER(TransactionStatus)='paid') SELECT COUNT(*) rows_n,COUNT(DISTINCT e.OrderItem) items,COUNTIF(LOWER(e.TransactionStatus)='paid' AND s.U_OrderItem IS NULL) new_postings,ROUND(SUM(IF(LOWER(e.TransactionStatus)='paid' AND s.U_OrderItem IS NULL,SAFE_CAST(e.ActualReceived AS NUMERIC),0)),2) thb,STRING_AGG(DISTINCT IF(LOWER(e.TransactionStatus)='paid' AND s.U_OrderItem IS NULL,e.PaymentDate,NULL),',' ORDER BY IF(LOWER(e.TransactionStatus)='paid' AND s.U_OrderItem IS NULL,e.PaymentDate,NULL)) payment_dates FROM `{PROJECT}.sap_integration_v3.r2b_batch15_c_export` e LEFT JOIN sap s ON s.U_OrderItem=e.OrderItem AND SAFE_CAST(s.U_Period AS INT64)=SAFE_CAST(e.Period AS INT64) AND s.U_InvoiceNo=e.InvoiceNo""").decode())))[0]
m={'file':path.name,'path':str(path),'sha256':hashlib.sha256(data).hexdigest(),'hold':True,**metric}
(OUT/'manifest_c.json').write_text(json.dumps(m,indent=2)+'\n',encoding='utf-8'); print(json.dumps(m),flush=True)

