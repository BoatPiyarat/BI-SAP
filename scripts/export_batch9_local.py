from __future__ import annotations

import hashlib
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "outputs" / "batch9_shadow_20261201"
OUT.mkdir(parents=True, exist_ok=True)

COLUMNS = "CompanyDB,OrderID,OrderItem,InvoiceNo,OrderDate,InsuredID,Title,FirstName,LastName,InsurerCode,InsuranceGroup,InsuranceType,InsuranceProduct,ProductType,PolicyType,Endorse,PolicyDate,PolicyNo,EndorsementNo,ChassisNo,LicensePlate,GrossPremium,StampDuty,VAT,TotalPremium,WHT,TotalEIR,TotalSBT,ProcessingFee,ProcessingFeeVat,ShippingFee,ShippingFeeVat,TotalAmount,Discount,TransactionStatus,SubmissionStatus,ApprovalStatus,PaymentStatus,ExpectedReceived,ActualReceived,InterestThisPeriod,PrincipleThisPeriod,InterestEIRThisPeriod,PrincipleEIRThisPeriod,PaymentDate,Period,TotalPeriods,PendingPayment,PaymentMethod,PaymentChannel,ExpectedDate,RefOrder,RefundAmountBeforeFee,RefundAmountAfterFee,BillingAddress,BatchRunDate"

EXPORTS = {
    "INSURANCE_RCB_06_RCL_MOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_BATCH9_20261201.csv":
        "sap_integration_v3.r2b_batch9_motor_20261201",
    "INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_BATCH9_20261201.csv":
        "sap_integration_v3.r2b_batch9_nonmotor_source_20261201",
}

for filename, table in EXPORTS.items():
    sql = f"SELECT {COLUMNS} FROM `pacific-plating-282708.{table}` ORDER BY OrderItem,Period"
    command = [
        r"C:\Program Files\Git\bin\bash.exe",
        "scripts/bq_safe_query.sh", "--project", "pacific-plating-282708", sql,
        "--", "--format=csv", "--location=asia-southeast1",
    ]
    completed = subprocess.run(command, cwd=ROOT, check=True, capture_output=True)
    data = completed.stdout.replace(b"\r\n", b"\n")
    path = OUT / filename
    path.write_bytes(data)
    print(f"{filename}\t{len(data.splitlines()) - 1}\t{hashlib.sha256(data).hexdigest()}")
