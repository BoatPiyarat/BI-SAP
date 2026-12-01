from __future__ import annotations

import csv
import hashlib
import io
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "outputs" / "batch17_shadow_20261201"
OUT.mkdir(parents=True, exist_ok=True)
BASH = r"C:\Program Files\Git\bin\bash.exe"
PROJECT = "pacific-plating-282708"
COLUMNS = "CompanyDB,OrderID,OrderItem,InvoiceNo,OrderDate,InsuredID,Title,FirstName,LastName,InsurerCode,InsuranceGroup,InsuranceType,InsuranceProduct,ProductType,PolicyType,Endorse,PolicyDate,PolicyNo,EndorsementNo,ChassisNo,LicensePlate,GrossPremium,StampDuty,VAT,TotalPremium,WHT,TotalEIR,TotalSBT,ProcessingFee,ProcessingFeeVat,ShippingFee,ShippingFeeVat,TotalAmount,Discount,TransactionStatus,SubmissionStatus,ApprovalStatus,PaymentStatus,ExpectedReceived,ActualReceived,InterestThisPeriod,PrincipleThisPeriod,InterestEIRThisPeriod,PrincipleEIRThisPeriod,PaymentDate,Period,TotalPeriods,PendingPayment,PaymentMethod,PaymentChannel,ExpectedDate,RefOrder,RefundAmountBeforeFee,RefundAmountAfterFee,BillingAddress,BatchRunDate"

EXPORTS = {
    "INSURANCE_RCB_03_RCL_NONMOTOR_PROCESS_1_CREATE_RECOVERY_BATCH17_20261201.csv": "r2b_batch17_a_rcl_nonmotor_create",
    "INSURANCE_RCB_03_RCL_NONMOTOR_PROCESS_1_CREATE_RECOVERY_BATCH17B_20261201.csv": "r2b_batch17_b_rcl_nonmotor_create",
    "INSURANCE_RCB_06_RCL_MOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_BATCH17C_20261201.csv": "r2b_batch17_c_motor_newpayment_release",
}

for filename, table in EXPORTS.items():
    sql = f"SELECT {COLUMNS} FROM `{PROJECT}.sap_integration_v3.{table}` ORDER BY OrderItem,SAFE_CAST(Period AS INT64)"
    command = [BASH, "scripts/bq_safe_query.sh", "--project", PROJECT, sql, "--", "--format=csv", "--max_rows=100000", "--location=asia-southeast1"]
    data = subprocess.run(command, cwd=ROOT, check=True, capture_output=True).stdout.replace(b"\r\n", b"\n")
    rows = list(csv.reader(io.StringIO(data.decode("utf-8"))))
    if not rows or rows[0] != COLUMNS.split(",") or any(len(row) != 56 for row in rows):
        raise RuntimeError(f"{filename}: positional 56-column contract failed")
    path = (OUT / filename).resolve()
    path.write_bytes(data)
    print(f"{path}\trows={len(rows)-1}\tsha256={hashlib.sha256(data).hexdigest()}", flush=True)
