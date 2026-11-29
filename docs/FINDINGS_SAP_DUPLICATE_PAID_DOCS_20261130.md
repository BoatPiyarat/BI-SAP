# Finding: duplicate Paid SAP documents (2026-11-30)

Status: OPEN — money/accounting finding; measured only, not fixed.

At 2026-11-30 04:58:40 ICT (2026-11-29 21:58:40 UTC), the read-only query
sql/operator/20261130_quantify_duplicate_paid_sap_docs.sql against
sap_integration_v2.SAP_LIVE_FULL found:

| Metric | Value |
|---|---:|
| Duplicate (U_OrderItem, U_Period, U_InvoiceNo) keys | 29 |
| Paid documents in those keys | 68 |
| Excess Paid documents beyond one per key | 39 |
| Gross amount across all duplicate-key documents | ฿140,643.50 |
| Excess duplicate amount beyond one document per key | ฿70,321.75 |

The query excludes rows whose U_OrderID starts with C#, requires Paid status, and requires all
documents within a duplicate key to carry the same U_ActualReceived. This avoids classifying
reversal-side rows or unequal-amount corrections as this finding. Example reported by review:
L79090857 period 1 has two V1 and two M1 Paid documents.

No SAP document, reconciliation rule, or accounting row was changed. Finance/SAP must determine
the disposition and whether the excess represents duplicate posting requiring correction.
Execution job: bqjob_rf2a662a64e7fec5_000001a229513c4a_1; dry-run estimate 8,206,468,860 bytes.
