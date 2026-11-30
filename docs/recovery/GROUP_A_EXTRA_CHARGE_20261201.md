# Group A extra-charge recovery — 2026-12-01

State: **HELD — zero candidate rows, zero shadow CSVs, no production write**.

Sources: `sap_integration_v2.SAP_LIVE_FULL` refreshed 2026-11-30 22:51 ICT; immutable precedent snapshot `R2B-20261201-GROUPA-PRECEDENT-V1` at 2026-11-30 16:49:24 UTC; immutable classification snapshot `R2B-20261201-GROUPA-CLASS-V1` at 2026-11-30 16:55:12 UTC. Amounts remain PROVISIONAL. The classification conserves exactly 2,426 `EXTRA_CHARGE_PERIOD_PAID` charges and THB 33,458,477.59.

## Accepted precedent

The query requires the same non-`C#` `OrderItem` and `Period` to contain at least two Paid documents with different nonblank `InvoiceNo`, then describes documents after the first. `OrderID` is always the plain order id in candidate/interface logic.

| Flow | Motor | Route | Second docs | Items | THB | Precedent |
|---|---|---|---:|---:|---:|---|
| RCB | Motor | Credit shell | 1,680 | 1,620 | 12,800,498.77 | Yes |
| RCB | Motor | Gateway | 1,593 | 1,559 | 10,183,179.81 | Yes |
| RCB | NonMotor | Credit shell | 0 | 0 | 0.00 | No |
| RCB | NonMotor | Gateway | 545 | 65 | 88,066,307.64 | Yes; includes legacy bulk-order shapes and is not by itself a release rule |
| RCL | Motor | Credit shell | 1,217 | 1,136 | 1,124,217.68 | Yes |
| RCL | Motor | Gateway | 1,396 | 1,363 | 2,099,485.18 | Yes |
| RCL | NonMotor | Credit shell | 47 | 46 | 23,272.62 | Yes |
| RCL | NonMotor | Gateway | 44 | 44 | 23,316.96 | Yes |

Five order-id examples per month/flow are retained in `recovery_groupa_precedent`; no customer data is committed. The second-document shape preserves the SAP row's `OrderItem`, `Period`, `TotalPeriods`, premium columns, statuses, method/channel and `RefOrder`; the distinguishing fields are its different `InvoiceNo`, own `ActualReceived`, and payment/batch dates. The broad precedent proves SAP accepted such rows, but does not prove that every Group A charge belongs to that accounting treatment.

## CareOS sub-classification

Evidence precedence is refund → third-party id already Paid under another order → change-order chain → same transaction and amount within 72 hours → item amount increase equal to charge within THB 10 → unknown.

| Sub-class | Charges | THB | Five order-id samples |
|---|---:|---:|---|
| REFUNDED | 29 | 453,867.96 | L77853171, L78213312, L78630928, L78918044, L79132674 |
| CUSTOMER_DOUBLE_PAYMENT | 17 | 158,363.44 | L77932341, L78276298, L78466814, L78887692, L78949140 |
| ADDITIONAL_PREMIUM_OR_ENDORSEMENT | 0 | 0.00 | none |
| CHANGE_ORDER_CARRYOVER | 503 | 6,024,822.23 | L77962947, L78084966, L78090176, L78408339, L78425531 |
| CHARGE_BELONGS_TO_OTHER_ORDER | 4 | 5,117.32 | L80010607, L80347249, L81050284, L81080746 |
| UNKNOWN | 1,873 | 26,816,306.64 | L73315236, L73341607, L73631346, L75203020, L76540416 |

Monthly detail is reproducible with `sql/operator/20261201_report_groupa.sql`. The largest class, UNKNOWN, is: Jan 141/THB 1,861,060.18; Feb 119/1,617,534.83; Mar 215/3,679,993.72; Apr 132/1,973,483.63; May 147/2,240,841.71; Jun 157/2,289,874.10; Jul 146/2,118,510.92; Aug 351/4,339,241.88; Sep 163/2,469,648.95; Oct 163/2,139,375.86; Nov 139/2,086,740.86.

## Pilot, full files, and holds

The authorized candidate rule was only `ADDITIONAL_PREMIUM_OR_ENDORSEMENT` in a precedent-backed flow. The strict CareOS test produced zero charges, including zero November charges. Therefore no defensible 56-column candidate exists, the canonical gate has no payload to evaluate, and writing an empty or guessed PILOT/FULL file would misrepresent authorization.

Immutable hold snapshot `R2B-20261201-GROUPA-HOLD-V1` contains all 2,426 charges:

| Hold code | Rows |
|---|---:|
| HOLD_REFUNDED | 29 |
| HOLD_CUSTOMER_DOUBLE_PAYMENT | 17 |
| HOLD_CHANGE_ORDER_CARRYOVER | 503 |
| EXCLUDE_ALREADY_PAID_OTHER_ORDER | 4 |
| HOLD_UNKNOWN | 1,873 |

No object under `gs://rcb-bronze-zone/SAP/recovery_shadow/20261201/` was written, so there is no SHA-256 or recommended production target. No `gs://interface-file/**` write occurred. The November-first deadline does not override the fail-closed evidence result. File-level `Status: success` remains non-posting evidence; LogIDs 23915 and 23920 are not used as acceptance proof.

Implementation commit: `88389c9` (DDL 150 and operators). BigQuery jobs include precedent profile `bqjob_r244f8d877eeb3c2e_000001a22d57eb7f_1`, classification build `bqjob_r6bf555d2ce4cbc50_000001a22d61c648_1`, and hold build `bqjob_r5a387ddb91a30d74_000001a22d63ab86_1`.
