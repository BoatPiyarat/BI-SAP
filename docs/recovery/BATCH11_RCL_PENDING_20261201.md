# Batch 11 — Jan–Oct RCL Pending recovery (2026-12-01)

Source timestamp: 2026-12-01 08:13–08:31 ICT. SAP truth: `sap_integration_v2.SAP_LIVE_FULL`; charge source: `sap_integration_v3.recon_charge_sap_match_v2`. The immutable target contains **181 charges / 176 items / THB 282,864.24**. All BigQuery objects created are new expiring `sap_integration_v3.r2b_batch11_*` tables.

## Part A classification

| Class | Route | Charges | Items | THB | Meaning |
|---|---|---:|---:|---:|---|
| `A_CANCELLED_CHANGE_MOTOR` | MOTOR | 13 | 8 | 23217.92 | (a) cancelled-change Motor; classified only because live Motor source does not contain the Health exclusion predicate |
| `A_CANCELLED_CHANGE_NONMOTOR` | NONMOTOR | 5 | 4 | 4875.91 | (a) cancelled-change NonMotor; replayed exact Health exclusion only |
| `B_MOTOR_ROUTE` | MOTOR | 14 | 10 | 27552.96 | (b) Motor route, not cancelled-change |
| `C_OTHER_LIVE_GATE` | NONMOTOR | 13 | 13 | 19054.18 | (c) absent from the live Health/new-payment route; another live source gate drops it |
| `D_SKIPPED_PERIOD` | MOTOR | 2 | 2 | 5063.42 | (d) a later period is already Paid in SAP; mandatory hold |
| `D_SKIPPED_PERIOD` | NONMOTOR | 120 | 117 | 187515.01 | (d) a later period is already Paid in SAP; mandatory hold |
| `E_OTHER` | NONMOTOR | 14 | 14 | 15584.84 | (e) live new-payment already emits the item but SAP target remains Pending/no Paid row |

Skipped-period holds are isolated in the customer-free `...BATCH11_SKIPPED_HOLD...csv`: 122 charges / 119 items / THB 192,578.43. They are never mixed with the clean file.

## Replay and verification

- NonMotor: exact-current-live `sap_data_engineer.RCL_HEALTH` SQL with only `WHERE human_id NOT IN (SELECT human_id FROM change)` changed to the four eligible order IDs; exact-current-live `sap_view.RCL_NonMotor_process_2_newpayment` with only its source table swapped. Result: 34 rows / 4 items, but **zero releasable items**. Reasons: one target row is Credit Shell; three items introduce additional Paid rows; one of those also has a malformed existing Paid row (blank date/channel and item ID as invoice).
- Motor: the current live `sap_data_engineer.RCL_MOTOR` definition contains the Health exclusion predicate **zero times**. Per instruction, the eight cancelled-change Motor items are classified only; no Motor replay/file was built.
- PaymentDate values emitted by the NonMotor replay: blank, `01082026`, `01092026`, and `01122026`. No date was overridden. The December value is the live closed-month clamp.
- Clean export is header-only: 0 rows / 0 items / 0 postings / THB 0.00. This is fail-closed because no replay item passed the unchanged spine/amount/channel/PolicyNo/BillingAddress requirements.

## Part A per-item table

| OrderItem | Period | Class | Route | Amount THB | Charge date |
|---|---:|---|---|---:|---|
| `L78246299-V1` | 10 | `A_CANCELLED_CHANGE_MOTOR` | MOTOR | 2906.66 | 2026-01-15 |
| `L78435024-V1` | 10 | `A_CANCELLED_CHANGE_MOTOR` | MOTOR | 2557.73 | 2026-02-28 |
| `L78460073-V1` | 10 | `A_CANCELLED_CHANGE_MOTOR` | MOTOR | 2700.00 | 2026-02-25 |
| `L78645759-V1` | 7 | `A_CANCELLED_CHANGE_MOTOR` | MOTOR | 2550.00 | 2026-01-19 |
| `L78645759-V1` | 8 | `A_CANCELLED_CHANGE_MOTOR` | MOTOR | 2550.00 | 2026-02-21 |
| `L78645759-V1` | 9 | `A_CANCELLED_CHANGE_MOTOR` | MOTOR | 2550.00 | 2026-03-23 |
| `L78645759-V1` | 10 | `A_CANCELLED_CHANGE_MOTOR` | MOTOR | 2550.00 | 2026-04-22 |
| `L78815252-V1` | 5 | `A_CANCELLED_CHANGE_MOTOR` | MOTOR | 1672.05 | 2026-01-06 |
| `L80293854-V1` | 3 | `A_CANCELLED_CHANGE_MOTOR` | MOTOR | 98.50 | 2026-06-01 |
| `L80339419-V1` | 5 | `A_CANCELLED_CHANGE_MOTOR` | MOTOR | 423.54 | 2026-10-01 |
| `L80339419-V1` | 5 | `A_CANCELLED_CHANGE_MOTOR` | MOTOR | 1159.70 | 2026-10-25 |
| `L80339419-V1` | 5 | `A_CANCELLED_CHANGE_MOTOR` | MOTOR | 49.74 | 2026-10-01 |
| `L80663727-V1` | 2 | `A_CANCELLED_CHANGE_MOTOR` | MOTOR | 1450.00 | 2026-09-21 |
| `L79326826-1` | 8 | `A_CANCELLED_CHANGE_NONMOTOR` | NONMOTOR | 1090.00 | 2026-07-06 |
| `L80570468-1` | 3 | `A_CANCELLED_CHANGE_NONMOTOR` | NONMOTOR | 1157.10 | 2026-10-14 |
| `L80710260-1` | 2 | `A_CANCELLED_CHANGE_NONMOTOR` | NONMOTOR | 318.86 | 2026-10-02 |
| `L80710260-1` | 3 | `A_CANCELLED_CHANGE_NONMOTOR` | NONMOTOR | 993.85 | 2026-10-29 |
| `L80796724-1` | 2 | `A_CANCELLED_CHANGE_NONMOTOR` | NONMOTOR | 1316.10 | 2026-10-05 |
| `L78026438-V1` | 2 | `B_MOTOR_ROUTE` | MOTOR | 1133.49 | 2026-03-05 |
| `L78026438-V1` | 3 | `B_MOTOR_ROUTE` | MOTOR | 1133.49 | 2026-04-21 |
| `L78268213-V1` | 5 | `B_MOTOR_ROUTE` | MOTOR | 3853.25 | 2026-08-23 |
| `L78633176-V1` | 2 | `B_MOTOR_ROUTE` | MOTOR | 4658.79 | 2026-08-21 |
| `L78816080-V1` | 2 | `B_MOTOR_ROUTE` | MOTOR | 1923.50 | 2026-10-15 |
| `L79130890-V1` | 2 | `B_MOTOR_ROUTE` | MOTOR | 1250.00 | 2026-01-06 |
| `L79303807-V1` | 3 | `B_MOTOR_ROUTE` | MOTOR | 3500.08 | 2026-03-17 |
| `L79391191-V1` | 4 | `B_MOTOR_ROUTE` | MOTOR | 1183.42 | 2026-03-31 |
| `L79391191-V1` | 5 | `B_MOTOR_ROUTE` | MOTOR | 1183.42 | 2026-04-30 |
| `L79391191-V1` | 6 | `B_MOTOR_ROUTE` | MOTOR | 1183.42 | 2026-05-31 |
| `L79511280-V1` | 2 | `B_MOTOR_ROUTE` | MOTOR | 2100.09 | 2026-03-16 |
| `L80237197-V1` | 2 | `B_MOTOR_ROUTE` | MOTOR | 1570.01 | 2026-07-01 |
| `L80475224-V1` | 3 | `B_MOTOR_ROUTE` | MOTOR | 1440.00 | 2026-10-02 |
| `L80475224-V1` | 4 | `B_MOTOR_ROUTE` | MOTOR | 1440.00 | 2026-10-27 |
| `L78947566-1` | 3 | `C_OTHER_LIVE_GATE` | NONMOTOR | 915.00 | 2026-03-06 |
| `L79021699-1` | 2 | `C_OTHER_LIVE_GATE` | NONMOTOR | 915.00 | 2026-07-06 |
| `L79072670-1` | 2 | `C_OTHER_LIVE_GATE` | NONMOTOR | 915.00 | 2026-01-16 |
| `L79123010-1` | 2 | `C_OTHER_LIVE_GATE` | NONMOTOR | 915.00 | 2026-01-05 |
| `L79308561-1` | 7 | `C_OTHER_LIVE_GATE` | NONMOTOR | 1854.20 | 2026-07-05 |
| `L79361881-1` | 3 | `C_OTHER_LIVE_GATE` | NONMOTOR | 1074.28 | 2026-08-05 |
| `L79398385-1` | 2 | `C_OTHER_LIVE_GATE` | NONMOTOR | 915.00 | 2026-02-07 |
| `L79416220-1` | 2 | `C_OTHER_LIVE_GATE` | NONMOTOR | 2389.20 | 2026-02-06 |
| `L79451123-1` | 2 | `C_OTHER_LIVE_GATE` | NONMOTOR | 1896.00 | 2026-02-15 |
| `L79859064-1` | 5 | `C_OTHER_LIVE_GATE` | NONMOTOR | 1845.00 | 2026-07-06 |
| `L79883189-1` | 7 | `C_OTHER_LIVE_GATE` | NONMOTOR | 1611.10 | 2026-10-05 |
| `L79949677-1` | 4 | `C_OTHER_LIVE_GATE` | NONMOTOR | 2480.40 | 2026-07-03 |
| `L80087425-1` | 3 | `C_OTHER_LIVE_GATE` | NONMOTOR | 1329.00 | 2026-07-06 |
| `L78105678-1` | 7 | `D_SKIPPED_PERIOD` | NONMOTOR | 1162.00 | 2026-07-05 |
| `L78532486-1` | 2 | `D_SKIPPED_PERIOD` | NONMOTOR | 1329.00 | 2026-07-05 |
| `L78681222-1` | 9 | `D_SKIPPED_PERIOD` | NONMOTOR | 3581.90 | 2026-07-06 |
| `L78839451-1` | 4 | `D_SKIPPED_PERIOD` | NONMOTOR | 1329.00 | 2026-07-04 |
| `L78887068-1` | 8 | `D_SKIPPED_PERIOD` | NONMOTOR | 1329.00 | 2026-07-04 |
| `L78944102-1` | 6 | `D_SKIPPED_PERIOD` | NONMOTOR | 1344.00 | 2026-07-04 |
| `L78986744-1` | 8 | `D_SKIPPED_PERIOD` | NONMOTOR | 1329.00 | 2026-07-03 |
| `L78996772-1` | 2 | `D_SKIPPED_PERIOD` | NONMOTOR | 1896.00 | 2026-07-05 |
| `L79023040-1` | 2 | `D_SKIPPED_PERIOD` | NONMOTOR | 900.00 | 2026-07-06 |
| `L79050517-1` | 3 | `D_SKIPPED_PERIOD` | NONMOTOR | 993.85 | 2026-07-04 |
| `L79091953-1` | 7 | `D_SKIPPED_PERIOD` | NONMOTOR | 1476.00 | 2026-07-06 |
| `L79093445-1` | 3 | `D_SKIPPED_PERIOD` | NONMOTOR | 1790.10 | 2026-07-06 |
| `L79094557-1` | 7 | `D_SKIPPED_PERIOD` | NONMOTOR | 915.00 | 2026-07-06 |
| `L79129537-1` | 8 | `D_SKIPPED_PERIOD` | NONMOTOR | 2950.00 | 2026-07-05 |
| `L79157509-1` | 7 | `D_SKIPPED_PERIOD` | NONMOTOR | 1221.50 | 2026-07-05 |
| `L79174190-1` | 8 | `D_SKIPPED_PERIOD` | NONMOTOR | 1896.00 | 2026-07-05 |
| `L79175867-1` | 8 | `D_SKIPPED_PERIOD` | NONMOTOR | 1162.00 | 2026-07-05 |
| `L79180940-1` | 5 | `D_SKIPPED_PERIOD` | NONMOTOR | 915.00 | 2026-07-06 |
| `L79185913-1` | 4 | `D_SKIPPED_PERIOD` | NONMOTOR | 915.00 | 2026-07-04 |
| `L79194930-1` | 5 | `D_SKIPPED_PERIOD` | NONMOTOR | 915.00 | 2026-07-05 |
| `L79194969-1` | 5 | `D_SKIPPED_PERIOD` | NONMOTOR | 900.00 | 2026-07-06 |
| `L79195562-1` | 5 | `D_SKIPPED_PERIOD` | NONMOTOR | 1176.00 | 2026-07-06 |
| `L79274022-1` | 8 | `D_SKIPPED_PERIOD` | NONMOTOR | 1329.00 | 2026-07-06 |
| `L79293764-1` | 8 | `D_SKIPPED_PERIOD` | NONMOTOR | 2145.60 | 2026-07-06 |
| `L79294123-1` | 8 | `D_SKIPPED_PERIOD` | NONMOTOR | 4608.00 | 2026-07-04 |
| `L79295659-1` | 7 | `D_SKIPPED_PERIOD` | NONMOTOR | 1090.00 | 2026-07-06 |
| `L79298409-1` | 8 | `D_SKIPPED_PERIOD` | NONMOTOR | 1162.00 | 2026-07-06 |
| `L79302833-1` | 7 | `D_SKIPPED_PERIOD` | NONMOTOR | 1329.00 | 2026-07-06 |
| `L79309578-1` | 3 | `D_SKIPPED_PERIOD` | NONMOTOR | 1896.00 | 2026-07-06 |
| `L79319203-1` | 8 | `D_SKIPPED_PERIOD` | NONMOTOR | 1381.00 | 2026-07-04 |
| `L79326077-1` | 8 | `D_SKIPPED_PERIOD` | NONMOTOR | 1065.60 | 2026-07-06 |
| `L79352538-1` | 2 | `D_SKIPPED_PERIOD` | NONMOTOR | 121.89 | 2026-07-04 |
| `L79391191-V1` | 2 | `D_SKIPPED_PERIOD` | MOTOR | 1183.42 | 2026-03-04 |
| `L79405612-1` | 7 | `D_SKIPPED_PERIOD` | NONMOTOR | 1329.00 | 2026-07-06 |
| `L79407900-1` | 7 | `D_SKIPPED_PERIOD` | NONMOTOR | 1162.00 | 2026-07-05 |
| `L79408982-1` | 7 | `D_SKIPPED_PERIOD` | NONMOTOR | 1923.60 | 2026-07-04 |
| `L79408988-1` | 7 | `D_SKIPPED_PERIOD` | NONMOTOR | 2201.50 | 2026-07-05 |
| `L79411560-1` | 7 | `D_SKIPPED_PERIOD` | NONMOTOR | 1329.00 | 2026-07-05 |
| `L79420423-1` | 7 | `D_SKIPPED_PERIOD` | NONMOTOR | 1329.00 | 2026-07-04 |
| `L79420857-1` | 7 | `D_SKIPPED_PERIOD` | NONMOTOR | 1381.00 | 2026-07-05 |
| `L79424628-1` | 4 | `D_SKIPPED_PERIOD` | NONMOTOR | 1329.00 | 2026-07-06 |
| `L79424766-1` | 7 | `D_SKIPPED_PERIOD` | NONMOTOR | 2201.50 | 2026-07-04 |
| `L79445141-1` | 7 | `D_SKIPPED_PERIOD` | NONMOTOR | 915.00 | 2026-07-05 |
| `L79471842-1` | 5 | `D_SKIPPED_PERIOD` | NONMOTOR | 915.00 | 2026-07-05 |
| `L79486034-1` | 2 | `D_SKIPPED_PERIOD` | NONMOTOR | 915.00 | 2026-02-24 |
| `L79486034-1` | 3 | `D_SKIPPED_PERIOD` | NONMOTOR | 915.00 | 2026-03-27 |
| `L79486034-1` | 4 | `D_SKIPPED_PERIOD` | NONMOTOR | 915.00 | 2026-04-27 |
| `L79486034-1` | 5 | `D_SKIPPED_PERIOD` | NONMOTOR | 915.00 | 2026-05-26 |
| `L79500693-1` | 6 | `D_SKIPPED_PERIOD` | NONMOTOR | 1896.00 | 2026-07-05 |
| `L79507693-1` | 6 | `D_SKIPPED_PERIOD` | NONMOTOR | 1162.00 | 2026-07-06 |
| `L79510340-1` | 6 | `D_SKIPPED_PERIOD` | NONMOTOR | 2201.50 | 2026-07-05 |
| `L79514682-1` | 6 | `D_SKIPPED_PERIOD` | NONMOTOR | 1845.00 | 2026-07-06 |
| `L79530002-1` | 3 | `D_SKIPPED_PERIOD` | NONMOTOR | 1153.10 | 2026-07-04 |
| `L79534220-1` | 6 | `D_SKIPPED_PERIOD` | NONMOTOR | 2476.80 | 2026-07-06 |
| `L79536764-1` | 5 | `D_SKIPPED_PERIOD` | NONMOTOR | 1843.20 | 2026-07-04 |
| `L79537219-1` | 6 | `D_SKIPPED_PERIOD` | NONMOTOR | 1854.20 | 2026-07-04 |
| `L79538331-1` | 5 | `D_SKIPPED_PERIOD` | NONMOTOR | 1476.00 | 2026-07-05 |
| `L79558299-1` | 5 | `D_SKIPPED_PERIOD` | NONMOTOR | 1074.28 | 2026-07-05 |
| `L79587523-1` | 6 | `D_SKIPPED_PERIOD` | NONMOTOR | 2201.50 | 2026-07-04 |
| `L79589193-1` | 5 | `D_SKIPPED_PERIOD` | NONMOTOR | 1153.10 | 2026-07-05 |
| `L79599929-1` | 6 | `D_SKIPPED_PERIOD` | NONMOTOR | 3097.20 | 2026-07-06 |
| `L79603084-1` | 6 | `D_SKIPPED_PERIOD` | NONMOTOR | 1896.00 | 2026-07-06 |
| `L79606082-1` | 6 | `D_SKIPPED_PERIOD` | NONMOTOR | 2482.80 | 2026-07-06 |
| `L79607298-1` | 6 | `D_SKIPPED_PERIOD` | NONMOTOR | 3862.80 | 2026-07-06 |
| `L79624254-1` | 5 | `D_SKIPPED_PERIOD` | NONMOTOR | 1845.00 | 2026-07-04 |
| `L79641095-1` | 2 | `D_SKIPPED_PERIOD` | NONMOTOR | 1896.00 | 2026-07-05 |
| `L79642132-1` | 2 | `D_SKIPPED_PERIOD` | NONMOTOR | 1200.00 | 2026-07-06 |
| `L79642501-1` | 6 | `D_SKIPPED_PERIOD` | NONMOTOR | 900.00 | 2026-07-06 |
| `L79647759-1` | 5 | `D_SKIPPED_PERIOD` | NONMOTOR | 1329.00 | 2026-07-05 |
| `L79647805-1` | 6 | `D_SKIPPED_PERIOD` | NONMOTOR | 1221.50 | 2026-07-04 |
| `L79652633-1` | 6 | `D_SKIPPED_PERIOD` | NONMOTOR | 2201.50 | 2026-07-05 |
| `L79731725-1` | 3 | `D_SKIPPED_PERIOD` | NONMOTOR | 1000.00 | 2026-07-06 |
| `L79770471-1` | 2 | `D_SKIPPED_PERIOD` | NONMOTOR | 1476.00 | 2026-07-06 |
| `L79800843-1` | 5 | `D_SKIPPED_PERIOD` | NONMOTOR | 1162.00 | 2026-07-04 |
| `L79812377-1` | 3 | `D_SKIPPED_PERIOD` | NONMOTOR | 1432.00 | 2026-07-05 |
| `L79813309-1` | 5 | `D_SKIPPED_PERIOD` | NONMOTOR | 2201.50 | 2026-07-05 |
| `L79823398-1` | 2 | `D_SKIPPED_PERIOD` | NONMOTOR | 1400.00 | 2026-07-06 |
| `L79827960-1` | 2 | `D_SKIPPED_PERIOD` | NONMOTOR | 922.70 | 2026-07-06 |
| `L79831552-1` | 2 | `D_SKIPPED_PERIOD` | NONMOTOR | 915.00 | 2026-07-06 |
| `L79835651-1` | 4 | `D_SKIPPED_PERIOD` | NONMOTOR | 956.18 | 2026-07-05 |
| `L79839523-1` | 4 | `D_SKIPPED_PERIOD` | NONMOTOR | 1176.00 | 2026-07-06 |
| `L79847038-1` | 3 | `D_SKIPPED_PERIOD` | NONMOTOR | 1335.00 | 2026-07-04 |
| `L79862316-1` | 5 | `D_SKIPPED_PERIOD` | NONMOTOR | 915.00 | 2026-07-06 |
| `L79865548-1` | 5 | `D_SKIPPED_PERIOD` | NONMOTOR | 1896.00 | 2026-07-06 |
| `L79883812-1` | 5 | `D_SKIPPED_PERIOD` | NONMOTOR | 1329.00 | 2026-07-05 |
| `L79883916-1` | 3 | `D_SKIPPED_PERIOD` | NONMOTOR | 2215.00 | 2026-07-06 |
| `L79887933-1` | 5 | `D_SKIPPED_PERIOD` | NONMOTOR | 1344.00 | 2026-07-04 |
| `L79888971-1` | 3 | `D_SKIPPED_PERIOD` | NONMOTOR | 1329.00 | 2026-07-06 |
| `L79897980-1` | 4 | `D_SKIPPED_PERIOD` | NONMOTOR | 1220.44 | 2026-07-05 |
| `L79934494-1` | 4 | `D_SKIPPED_PERIOD` | NONMOTOR | 1090.00 | 2026-07-06 |
| `L79939184-1` | 2 | `D_SKIPPED_PERIOD` | NONMOTOR | 2461.20 | 2026-07-06 |
| `L79954816-1` | 4 | `D_SKIPPED_PERIOD` | NONMOTOR | 2562.90 | 2026-07-05 |
| `L79957867-1` | 4 | `D_SKIPPED_PERIOD` | NONMOTOR | 1645.10 | 2026-07-04 |
| `L79957955-1` | 4 | `D_SKIPPED_PERIOD` | NONMOTOR | 1700.60 | 2026-07-04 |
| `L79958489-1` | 4 | `D_SKIPPED_PERIOD` | NONMOTOR | 1090.00 | 2026-07-03 |
| `L79963198-1` | 4 | `D_SKIPPED_PERIOD` | NONMOTOR | 915.00 | 2026-07-06 |
| `L79968106-1` | 4 | `D_SKIPPED_PERIOD` | NONMOTOR | 2201.50 | 2026-07-06 |
| `L79987928-1` | 4 | `D_SKIPPED_PERIOD` | NONMOTOR | 1329.00 | 2026-07-06 |
| `L79988124-1` | 4 | `D_SKIPPED_PERIOD` | NONMOTOR | 1896.00 | 2026-07-04 |
| `L79988724-1` | 4 | `D_SKIPPED_PERIOD` | NONMOTOR | 1845.00 | 2026-07-04 |
| `L79996868-1` | 2 | `D_SKIPPED_PERIOD` | NONMOTOR | 2950.00 | 2026-07-05 |
| `L80010844-1` | 4 | `D_SKIPPED_PERIOD` | NONMOTOR | 1329.00 | 2026-07-04 |
| `L80015190-1` | 3 | `D_SKIPPED_PERIOD` | NONMOTOR | 1896.00 | 2026-07-06 |
| `L80027769-1` | 3 | `D_SKIPPED_PERIOD` | NONMOTOR | 1329.00 | 2026-07-06 |
| `L80034389-1` | 3 | `D_SKIPPED_PERIOD` | NONMOTOR | 1845.00 | 2026-07-06 |
| `L80048451-1` | 2 | `D_SKIPPED_PERIOD` | NONMOTOR | 1342.85 | 2026-07-05 |
| `L80058772-1` | 3 | `D_SKIPPED_PERIOD` | NONMOTOR | 915.00 | 2026-07-04 |
| `L80063389-1` | 3 | `D_SKIPPED_PERIOD` | NONMOTOR | 1342.85 | 2026-07-03 |
| `L80092720-1` | 3 | `D_SKIPPED_PERIOD` | NONMOTOR | 1896.00 | 2026-07-04 |
| `L80095995-1` | 3 | `D_SKIPPED_PERIOD` | NONMOTOR | 1329.00 | 2026-07-04 |
| `L80109360-1` | 2 | `D_SKIPPED_PERIOD` | NONMOTOR | 1666.67 | 2026-07-06 |
| `L80111325-1` | 2 | `D_SKIPPED_PERIOD` | NONMOTOR | 1329.00 | 2026-07-06 |
| `L80125931-1` | 3 | `D_SKIPPED_PERIOD` | NONMOTOR | 1896.00 | 2026-07-04 |
| `L80136046-1` | 3 | `D_SKIPPED_PERIOD` | NONMOTOR | 1896.00 | 2026-07-06 |
| `L80172666-1` | 2 | `D_SKIPPED_PERIOD` | NONMOTOR | 2460.00 | 2026-07-06 |
| `L80214018-1` | 2 | `D_SKIPPED_PERIOD` | NONMOTOR | 915.00 | 2026-07-04 |
| `L80240847-1` | 2 | `D_SKIPPED_PERIOD` | NONMOTOR | 1381.00 | 2026-07-05 |
| `L80251016-1` | 2 | `D_SKIPPED_PERIOD` | NONMOTOR | 1845.00 | 2026-07-06 |
| `L80266193-1` | 2 | `D_SKIPPED_PERIOD` | NONMOTOR | 1162.00 | 2026-07-05 |
| `L80272518-1` | 2 | `D_SKIPPED_PERIOD` | NONMOTOR | 2950.00 | 2026-07-05 |
| `L80289968-1` | 2 | `D_SKIPPED_PERIOD` | NONMOTOR | 1381.00 | 2026-07-06 |
| `L81078898-V1` | 1 | `D_SKIPPED_PERIOD` | MOTOR | 3880.00 | 2026-10-24 |
| `L78932000-1` | 8 | `E_OTHER` | NONMOTOR | 915.00 | 2026-07-04 |
| `L79044494-1` | 8 | `E_OTHER` | NONMOTOR | 915.00 | 2026-07-06 |
| `L79076319-1` | 8 | `E_OTHER` | NONMOTOR | 915.00 | 2026-07-04 |
| `L79200219-1` | 8 | `E_OTHER` | NONMOTOR | 1005.00 | 2026-07-05 |
| `L79254451-1` | 8 | `E_OTHER` | NONMOTOR | 915.00 | 2026-07-05 |
| `L79287128-1` | 8 | `E_OTHER` | NONMOTOR | 1005.00 | 2026-07-06 |
| `L79290349-1` | 8 | `E_OTHER` | NONMOTOR | 915.00 | 2026-07-06 |
| `L79318492-1` | 8 | `E_OTHER` | NONMOTOR | 1661.25 | 2026-07-06 |
| `L79322457-1` | 8 | `E_OTHER` | NONMOTOR | 1005.00 | 2026-07-06 |
| `L79730640-1` | 3 | `E_OTHER` | NONMOTOR | 1668.84 | 2026-07-04 |
| `L80055116-1` | 3 | `E_OTHER` | NONMOTOR | 900.00 | 2026-07-06 |
| `L80056746-1` | 3 | `E_OTHER` | NONMOTOR | 900.00 | 2026-07-06 |
| `L80066163-1` | 3 | `E_OTHER` | NONMOTOR | 1074.28 | 2026-07-06 |
| `L80066166-1` | 3 | `E_OTHER` | NONMOTOR | 1790.47 | 2026-07-05 |

## Part B — Batch 10 exclusions

All 27 `BLOCKED_SPINE_GATE` items fail the same exact condition: SAP has **two non-cancelled documents for Period 1**, while every expected period is otherwise present and `TotalPeriods` has one value. The replay’s one-row-per-period complete-spine gate therefore emits zero rows. The live view will not ever emit these items while that duplicate Period-1 state persists. Recommendation: do not generate a recovery file; reconcile the credit-shell split into a canonical one-row-per-period SAP state or add an explicitly reviewed multi-document normalization rule.

| OrderItem | Exact failed condition | Live ever emits unchanged? |
|---|---|---|
| `L79599391-1` | Period 1 has 2 SAP documents; periods 10/10; TotalPeriods=10 | No |
| `L79654322-1` | Period 1 has 2 SAP documents; periods 10/10; TotalPeriods=10 | No |
| `L79675335-1` | Period 1 has 2 SAP documents; periods 10/10; TotalPeriods=10 | No |
| `L79803872-1` | Period 1 has 2 SAP documents; periods 10/10; TotalPeriods=10 | No |
| `L79994876-1` | Period 1 has 2 SAP documents; periods 10/10; TotalPeriods=10 | No |
| `L80095354-1` | Period 1 has 2 SAP documents; periods 10/10; TotalPeriods=10 | No |
| `L80173294-1` | Period 1 has 2 SAP documents; periods 10/10; TotalPeriods=10 | No |
| `L80458608-1` | Period 1 has 2 SAP documents; periods 10/10; TotalPeriods=10 | No |
| `L80482534-1` | Period 1 has 2 SAP documents; periods 10/10; TotalPeriods=10 | No |
| `L80482546-1` | Period 1 has 2 SAP documents; periods 10/10; TotalPeriods=10 | No |
| `L80552297-1` | Period 1 has 2 SAP documents; periods 10/10; TotalPeriods=10 | No |
| `L80563990-1` | Period 1 has 2 SAP documents; periods 10/10; TotalPeriods=10 | No |
| `L80563991-1` | Period 1 has 2 SAP documents; periods 10/10; TotalPeriods=10 | No |
| `L80637895-1` | Period 1 has 2 SAP documents; periods 10/10; TotalPeriods=10 | No |
| `L80682561-1` | Period 1 has 2 SAP documents; periods 10/10; TotalPeriods=10 | No |
| `L80779150-1` | Period 1 has 2 SAP documents; periods 3/3; TotalPeriods=3 | No |
| `L80911334-1` | Period 1 has 2 SAP documents; periods 10/10; TotalPeriods=10 | No |
| `L80966267-1` | Period 1 has 2 SAP documents; periods 8/8; TotalPeriods=8 | No |
| `L80989751-1` | Period 1 has 2 SAP documents; periods 8/8; TotalPeriods=8 | No |
| `L80999413-1` | Period 1 has 2 SAP documents; periods 10/10; TotalPeriods=10 | No |
| `L81004838-1` | Period 1 has 2 SAP documents; periods 10/10; TotalPeriods=10 | No |
| `L81004847-1` | Period 1 has 2 SAP documents; periods 10/10; TotalPeriods=10 | No |
| `L81027263-1` | Period 1 has 2 SAP documents; periods 8/8; TotalPeriods=8 | No |
| `L81050039-1` | Period 1 has 2 SAP documents; periods 10/10; TotalPeriods=10 | No |
| `L81070490-1` | Period 1 has 2 SAP documents; periods 3/3; TotalPeriods=3 | No |
| `L81075174-1` | Period 1 has 2 SAP documents; periods 8/8; TotalPeriods=8 | No |
| `L81093763-1` | Period 1 has 2 SAP documents; periods 10/10; TotalPeriods=10 | No |

The four `EXCLUDED_OTHER_PERIOD_TO_PAID` items contain five additional genuine Jan–Oct `RABBIT_LENDING` successful charges that are still Pending/no Paid in SAP (they are members of the immutable Batch 11 target).

| OrderItem | Additional period | Charge date | THB |
|---|---:|---|---:|
| `L79887933-1` | 5 | 2026-07-04 | 1344.00 |
| `L80010844-1` | 4 | 2026-07-04 | 1329.00 |
| `L80710260-1` | 2 | 2026-10-02 | 318.86 |
| `L80710260-1` | 3 | 2026-10-29 | 993.85 |
| `L80796724-1` | 2 | 2026-10-05 | 1316.10 |

Their full candidate is 4 complete spines / 36 rows / 9 new postings / THB 10,449.26. However, the explicit “no customer names in git or output” rule conflicts with the positional 56-column exporter, which necessarily contains customer identity fields. The requested Batch11B filename therefore contains only customer-free verified-posting evidence and is **not uploadable**. No PII-bearing interface payload was written. The fifth non-spine exclusion (`L80570468-1`) remains blocked: target Period 4 date mismatch, two additional Pending→Paid rows, and malformed Paid Period 2.

## Local manifest

| File | Rows | Items | New postings | THB | SHA-256 | Uploadable |
|---|---:|---:|---:|---:|---|---|
| `INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_BATCH11_20261201.csv` | 0 | 0 | 0 | 0.00 | `85dbbfb6d580d73b9a9cc611c8601a77c3692316a40521978a3de8d1085eb256` | No; header-only |
| `INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_BATCH11_SKIPPED_HOLD_20261201.csv` | 122 | 119 | 0 | 192578.43 | `fa706e1734b5bfe82e7803aaa1c82565cf4f185d63e95fd735c7aa57b9886d5c` | No; hold evidence |
| `INSURANCE_RCB_04_RCL_NONMOTOR_PROCESS_2_NEWPAYMENT_RECOVERY_BATCH11B_MULTIPERIOD_20261201.csv` | 5 evidence rows | 4 | 9 candidate | 10449.26 candidate | `e6c1fd0d6d9a3bb2f662ffcedcdfaf98af2cd69ac8af8d676b72931a1105b3ed` | No; customer-free evidence only |

No `gs://interface-file/**` write, live-object replacement/deploy, push, or authentication flow occurred.

## Batch 12 — shadow payloads (2026-12-01)

Built only new 14-day expiring `sap_integration_v3.r2b_batch12_*` tables and local untracked payloads. No production upload, live-object change, push, or auth flow occurred. The duplicate replay removed only `spine.row_count=spine.total_periods AND spine.distinct_periods=spine.total_periods`; its 52 emitted Period-1 Paid rows across 26 items matched `SAP_LIVE_FULL` InvoiceNo, amount, PaymentDate, and channel with zero mismatches.

| File | Rows | Items | New postings | THB | SHA-256 |
|---|---:|---:|---:|---:|---|
| `...BATCH12A_MULTIPERIOD_20261201.csv` | 36 | 4 | 9 | 10,449.26 | `d7dda771eb7adcaa0de6b09af33b1b0f42e368e29c5f7f09cc6aa31bac19fdcf` |
| `...BATCH12B_DUPP1_TEST_20261201.csv` | 8 | 2 | 2 | 3,143.33 | `655d46a529c0f723fd646d2b9ffb537ed40e7d819430994f3aaec2f8623991d1` |
| `...BATCH12C_DUPP1_REST_20261201.csv` | 214 | 20 | 20 | 35,120.58 | `7c9497852c9e646f1abb4e8e174148323d26e211edac5c03a971c8e095cf3f4f` |

Batch12A passed the contiguous-status gate; no item was dropped. Its nine new rows emit PaymentDate: `L79887933-1` P5 `01112026`, P9 `04112026`; `L80010844-1` P4 `01112026`, P8 `05112026`; `L80710260-1` P2 `01112026`, P3 `01112026`, P4 `23112026`; `L80796724-1` P2 `01112026`, P3 `04112026`. The `01 November` values are the unchanged live closed-month clamp; the other November dates remain charge dates.

Batch12B contains the two simplest three-period items: `L80779150-1`, `L81070490-1`. Excluded from Batch12C: `L79803872-1`, `L80563991-1`, and `L80966267-1` each had two target November rows rather than the required single target; `L81050039-1` had missing PolicyNo/BillingAddress fields; `L80458608-1` emitted no rows after the sole authorized spine-equality removal, so an unchanged gate still blocks it.

Absolute payload directory: `C:\Users\Developer\OneDrive - Rabbit Internet\Documents\03 Project - Partner\02 SAP\Phase1.1\agentic_bootstrap\wt_v3lite_20261129\outputs\batch12_shadow_20261201`.
