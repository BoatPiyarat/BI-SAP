# Batch 6 change-order SAP reconciliation — 2026-11-30

Source snapshot: `sap_integration_v3.recon_change_order_sap_state`, built by job
`bqjob_r70f1112aad550f3_000001a22d107a39_1` at approximately 22:27 ICT; 499,110,638 bytes
processed. Scope is CareOS change chains dated 2026-09-01 through 2026-11-30. Chain identity uses
only `careos.cancelled_change_orders` plus the W7b suffix-preserving CareOS item join. SAP state
comes from `sap_mirror_doc`. Money is conservative and PROVISIONAL: an additional charge is
item-owned only when W3 maps it uniquely to the exact replacement item.

## November state matrix

| Old SAP state | New SAP state | Chains | Funded THB |
|---|---|---:|---:|
| CANCELLED_WITH_C_ROWS | NOT_IN_SAP | 62 | 0.00 |
| CANCELLED_WITH_C_ROWS | PAID_CORRECTLY | 144 | 322,350.59 |
| CANCELLED_WITH_C_ROWS | PAID_WRONG_AMOUNT_OR_CHANNEL | 537 | 3,390,723.67 |
| NOT_IN_SAP | NOT_IN_SAP | 5 | 0.00 |
| NOT_IN_SAP | PAID_CORRECTLY | 1 | 1,481.38 |
| NOT_IN_SAP | PAID_WRONG_AMOUNT_OR_CHANNEL | 5 | 2,759.48 |
| STILL_ACTIVE | NOT_IN_SAP | 10 | 0.00 |
| STILL_ACTIVE | PAID_WRONG_AMOUNT_OR_CHANNEL | 1 | 0.00 |
| **Total** |  | **765** | **3,717,315.12** |

Fully reflected under the strict rule (old has C# cancellation and new is correctly Paid): 144.
Not fully reflected: 621. Of those, 26 are `IN_TRANSIT`.

## November not fully reflected by reason

| Reason | Chains | Funded THB | Samples |
|---|---:|---:|---|
| IN_TRANSIT | 26 | 90,105.29 | L78309830-V1; L78872745-V1; L79155212-V1 |
| NEW_PAID_WRONG_AMOUNT_OR_CHANNEL | 524 | 3,300,618.38 | L77668394-V1; L78282090-M1; L78282090-V1 |
| OLD_CANCELLED_NEW_MISSING | 8 | 0.00 | L79319068-M1; L79319068-V1; L80325636-1 |
| OLD_NOT_IN_SAP | 6 | 4,240.86 | L81093312-1; L81133743-V1; L81209745-V1 |
| REPLACEMENT_ITEM_NOT_MAPPED | 57 | 0.00 | L77706179-V1; L78618510-V1; L78664607-M1 |

The item-level list is queryable from the committed read-only report
`sql/operator/20261130_report_change_order_sap_recon.sql`; no customer names are stored in git.

## Step B snapshot and live-view predicates

Snapshot `R2B-20261130-BATCH6-CHANGE-V1` contains zero payload rows and 77 durable holds for
November chains whose new item is absent from SAP: 65 non-transit and 12 missing-and-in-transit.
Live V2 definitions were read from BigQuery metadata at approximately 22:24 ICT. Separately
guarded intersections returned zero rows for RCB Motor cancel, RCL Motor cancel, RCB Motor change,
RCL Motor credit shell, RCB NonMotor change, and RCL NonMotor newpayment. RCB Motor 04 credit shell
returned 11 rows for one item, but `vw_creditshell_flow_classification` requires
`ROUTE_RCL_CREDIT_SHELL`; it is held and not duplicated into RCB 04.

| Hold code | Items | Three samples |
|---|---:|---|
| REPLACEMENT_ITEM_NOT_MAPPED | 57 | L77706179-V1; L78618510-V1; L78664607-M1 |
| LIVE_V2_NO_ROW_FUNDING_NOT_PROVEN | 7 | L79319068-M1; L79319068-V1; L80325636-1 |
| RCL_ROUTE_EXCLUDED_FROM_RCB04 | 1 | L81072800-1 |
| IN_TRANSIT (missing-new subset) | 12 | L78309830-V1; L78872745-V1; L79190445-1 |

All eight mapped non-transit missing items have `FUNDING_NOT_PROVEN`; no row was invented.
Relevant profile jobs: `bqjob_r71d5998ef333bdc8_000001a22d14664d_1`,
`bqjob_r60e50b2db2245008_000001a22d14e837_1`,
`bqjob_r2d1f034c0ad597cc_000001a22d15588e_1`,
`bqjob_r2a6fcb3b2379069f_000001a22d1663e5_1`,
`bqjob_r4a710c750472b404_000001a22d1b36e9_1`,
`bqjob_r65b1152207cf048_000001a22d1d4c20_1`, and
`bqjob_r77825d4a0d2108c3_000001a22d1e658d_1`.

## Shadow files

Both files are exact 56-column header-only CSVs (719 bytes), so the canonical positional/header
gate passes and row/item/THB totals are zero. Their SHA-256 is
`85dbbfb6d580d73b9a9cc611c8601a77c3692316a40521978a3de8d1085eb256`.

| Shadow URI | Rows | Items | THB | Recommended production target |
|---|---:|---:|---:|---|
| `gs://rcb-bronze-zone/SAP/recovery_shadow/20261130/INSURANCE_RCB_02_CANCEL_CHANGE_RECOVERY_R2B_BATCH6_CHANGE_20261130_V1.csv` | 0 | 0 | 0.00 | `gs://interface-file/RCB_MOTOR/INSURANCE_RCB_02_CANCEL_CHANGE_RECOVERY_R2B_BATCH6_CHANGE_20261130_V1.csv` |
| `gs://rcb-bronze-zone/SAP/recovery_shadow/20261130/INSURANCE_RCB_08_RCL_CREDITSHELL_RECOVERY_R2B_BATCH6_CHANGE_20261130_V1.csv` | 0 | 0 | 0.00 | `gs://interface-file/RCB_MOTOR/INSURANCE_RCB_08_RCL_CREDITSHELL_RECOVERY_R2B_BATCH6_CHANGE_20261130_V1.csv` |

The 02 filename sorts before 08. No `gs://interface-file/**` object was written.

## Full IN_TRANSIT list (26)

`L78309830-V1`, `L78872745-V1`, `L79155212-V1`, `L79190445-1`,
`L79241436-M1`, `L79241436-V1`, `L79263915-V1`, `L79291249-V1`,
`L79393083-V1`, `L79402747-M1`, `L79402747-V1`, `L81087028-M1`,
`L81087028-V1`, `L81109735-V1`, `L81188264-V1`, `L81232897-M1`,
`L81232897-V1`, `L81233557-V1`, `L81235267-1`, `L81253717-V1`,
`L81253954-M1`, `L81253954-V1`, `L81254614-M1`, `L81254614-V1`,
`L81261153-M1`, `L81261153-V1`.
