-- Manual RCB Motor interface for Ning's request (Teams 1:1, 2026-12-04 11:14 ICT):
--   L81275136-V1, L81273737-V1, L80973252-V1, L80973207-V1, L81104803-V1, L80937632-V1
-- Source = the live legacy views that the nightly exporter would use for these items:
--   * 01 RCB_Motor_process_create   -> L80973252, L80973207, L81104803, L80937632 (onetime, KBANK transfer)
--   * 03 RCB_Motor_process_3_change -> L81273737 (ref L80712521), L81275136 (ref L79102220) (Credit Shell)
-- CareOS state checked 2026-12-04 ~13:28 ICT: all 6 items active (not cancelled), SUBMITTED,
-- POLICY_UPLOADED, QC approved, order is_fully_paid = true. None in SAP_LIVE_FULL (mirror to 2026-12-03 07:00 ICT).
-- release_status: READY = may be exported after approval; HOLD_* = excluded pending FA/Boat decision.
-- Contract: 56 columns, identical name/type/order in both views (INFORMATION_SCHEMA.COLUMNS, 2026-12-04).
-- NULL -> '' only for the optional text columns the legacy exporter writes as empty (LastName,
-- EndorsementNo, RefOrder); no other value is changed.
CREATE TABLE `pacific-plating-282708.sap_integration_v3.diag_manual_ning_6orders_20261204`
OPTIONS (expiration_timestamp = TIMESTAMP_ADD(CURRENT_TIMESTAMP(), INTERVAL 14 DAY),
         description = 'Immutable snapshot: manual RCB Motor create/change for 6 items requested by Ning 2026-12-04') AS
WITH src AS (
  SELECT '01_RCB_Motor_process_create' AS src_view, v.*
  FROM `pacific-plating-282708.sap_view.RCB_Motor_process_create` v
  WHERE OrderID IN ('L80973252','L80973207','L81104803','L80937632')
  UNION ALL
  SELECT '03_RCB_Motor_process_3_change', v.*
  FROM `pacific-plating-282708.sap_view.RCB_Motor_process_3_change` v
  WHERE OrderID IN ('L81275136','L81273737')
)
SELECT
  src_view,
  CASE
    WHEN OrderItem = 'L81273737-V1' THEN 'HOLD_ACTUAL_INCLUDES_OLD_M1_645.21'
    WHEN OrderItem = 'L81275136-V1' THEN 'HOLD_DUPLICATE_DIRECT_PAYMENT_CHARGE'
    ELSE 'READY'
  END AS release_status,
  CURRENT_TIMESTAMP() AS snapshot_at,
  src.* EXCEPT (src_view) REPLACE (
    COALESCE(LastName, '') AS LastName,
    COALESCE(EndorsementNo, '') AS EndorsementNo,
    COALESCE(RefOrder, '') AS RefOrder
  )
FROM src;

-- ---------------------------------------------------------------------------
-- EXPORT (NOT RUN). Requires Boat's explicit approval in session + the deployer per AGENT_RULES.
-- Place before HH:10 for the HH:15 pull; archive first, then production; overwrite=false.
-- EXPORT DATA OPTIONS(
--   uri='gs://rcb-bronze-zone/sap-interface-archive/manual/ning/2026/12/04/INSURANCE_RCB_01_MANUAL_NING_CREATE_20261204_*.csv',
--   format='CSV', overwrite=false, header=true) AS
-- SELECT * EXCEPT (src_view, release_status, snapshot_at)
-- FROM `pacific-plating-282708.sap_integration_v3.diag_manual_ning_6orders_20261204`
-- WHERE release_status = 'READY' ORDER BY OrderItem, InvoiceNo;
-- then the same SELECT to uri='gs://interface-file/RCB_MOTOR/INSURANCE_RCB_01_MANUAL_NING_CREATE_20261204_*.csv'
-- (SELECT * EXCEPT on the three leading metadata columns keeps the 56 contract columns in view order.)

-- ===========================================================================
-- EXECUTION RECORD 2026-12-04 (Boat "Deploy ok" in session; scope = 4 READY items only)
-- snapshot CREATE  job_MxspsNKWvyL3Ao3o7JFa0szxl3cd  (7 rows: 4 READY, 3 HOLD)
-- gate (14:11 ICT): ready_rows 4, distinct keys 4, NULL 0, literal "NULL" 0, bad dates 0,
--   status/period 0, PolicyNo 0, flow/channel 0, test 0, Expected=Total-Discount mismatch 0,
--   Actual=Expected-WHT mismatch 0, already in SAP_LIVE_FULL 0.
-- archive  job_tnGwv5rNtCGmaEOYXXbs5WZJybXn
--   gs://rcb-bronze-zone/sap-interface-archive/manual/ning/2026/12/04/MANUALNING-CREATE-20261204/INSURANCE_RCB_01_MANUAL_NING_CREATE_20261204_000000000000.csv
-- production job_bTuir0I8dIPPUKLRwfZ9SXJa6wkv (folder empty before write; written ~14:19 ICT for the 15:15 pull)
--   gs://interface-file/RCB_MOTOR/INSURANCE_RCB_01_MANUAL_NING_CREATE_20261204_000000000000.csv
-- read-back: 5 lines = 1 header + L80937632-V1, L80973207-V1, L80973252-V1, L81104803-V1.
-- HOLD: L81273737-V1 (Actual 32,513.82 includes old L80712521-M1 645.21 still Paid in SAP; net
--   overpay 900.00 vs Expected 30,968.61) and L81275136-V1 (two 15,200 DIRECT_PAYMENT charges,
--   Actual 30,400 vs Expected 15,200). Both need an FA decision.
