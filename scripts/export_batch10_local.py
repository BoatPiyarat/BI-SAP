from __future__ import annotations

import csv
import hashlib
import io
import subprocess
from decimal import Decimal
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "outputs" / "batch9_shadow_20261201"
OUT.mkdir(parents=True, exist_ok=True)
BASH = r"C:\Program Files\Git\bin\bash.exe"
COLUMNS = "CompanyDB,OrderID,OrderItem,InvoiceNo,OrderDate,InsuredID,Title,FirstName,LastName,InsurerCode,InsuranceGroup,InsuranceType,InsuranceProduct,ProductType,PolicyType,Endorse,PolicyDate,PolicyNo,EndorsementNo,ChassisNo,LicensePlate,GrossPremium,StampDuty,VAT,TotalPremium,WHT,TotalEIR,TotalSBT,ProcessingFee,ProcessingFeeVat,ShippingFee,ShippingFeeVat,TotalAmount,Discount,TransactionStatus,SubmissionStatus,ApprovalStatus,PaymentStatus,ExpectedReceived,ActualReceived,InterestThisPeriod,PrincipleThisPeriod,InterestEIRThisPeriod,PrincipleEIRThisPeriod,PaymentDate,Period,TotalPeriods,PendingPayment,PaymentMethod,PaymentChannel,ExpectedDate,RefOrder,RefundAmountBeforeFee,RefundAmountAfterFee,BillingAddress,BatchRunDate"


def query(sql: str) -> bytes:
    command = [
        BASH, "scripts/bq_safe_query.sh", "--project", "pacific-plating-282708",
        sql, "--", "--format=csv", "--max_rows=100000", "--location=asia-southeast1",
    ]
    return subprocess.run(command, cwd=ROOT, check=True, capture_output=True).stdout.replace(b"\r\n", b"\n")


ranked = """
WITH ranked AS (
 SELECT e.*,DENSE_RANK() OVER(ORDER BY OrderItem) item_rank
 FROM `pacific-plating-282708.sap_integration_v3.r2b_batch10_export` e
)
"""
files = {
    "INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_BATCH10_20261201.csv": "TRUE",
    "INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_BATCH10A_TEST_20261201.csv": "item_rank<=3",
    "INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_BATCH10B_20261201.csv": "item_rank>3",
}

target_data = query("""
SELECT c.third_party_id,CAST(t.amount_thb AS STRING)
FROM `pacific-plating-282708.sap_integration_v3.r2b_batch9_target_20261201` t
JOIN `pacific-plating-282708.careos.carepay_charges` c ON c.id=t.charge_id
JOIN `pacific-plating-282708.sap_integration_v3.r2b_batch10_validation` v
  ON v.order_item=t.order_item AND v.disposition='INCLUDED'
WHERE t.route='NONMOTOR'
""")
target_rows = list(csv.reader(io.StringIO(target_data.decode("utf-8"))))[1:]
targets = {invoice: Decimal(amount) for invoice, amount in target_rows}

for filename, predicate in files.items():
    data = query(f"{ranked} SELECT {COLUMNS} FROM ranked WHERE {predicate} ORDER BY OrderItem,Period")
    path = OUT / filename
    path.write_bytes(data)
    parsed = list(csv.DictReader(io.StringIO(data.decode("utf-8"))))
    if any(len(row) != 56 for row in csv.reader(io.StringIO(data.decode("utf-8")))):
        raise RuntimeError(f"{filename}: non-56-column row")
    postings = [row for row in parsed if row["InvoiceNo"] in targets]
    total = sum((targets[row["InvoiceNo"]] for row in postings), Decimal("0"))
    print("\t".join([
        filename, str(len(parsed)), str(len({row['OrderItem'] for row in parsed})),
        str(len(postings)), str(total), hashlib.sha256(data).hexdigest(),
    ]))
