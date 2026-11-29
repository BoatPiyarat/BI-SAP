-- DEPLOY GATED: do not execute without explicit scoped deploy approval.
-- Run only after DDL 111 replaces sp_refresh_expected_state, because inserting both the
-- November and December compatibility rows makes the legacy lock_datetime>CURRENT_TIMESTAMP()
-- predicate return two rows before 2026-12-01 14:00 ICT.

ASSERT (
  SELECT COUNT(*)
  FROM `pacific-plating-282708.sap_integration_v3.sap_period_lock`
  WHERE period IN ('2026-11', '2026-12')
) = 0 AS 'November/December sap_period_lock rows already exist; abort for review';

ASSERT (
  SELECT COUNT(*)
  FROM `pacific-plating-282708.sap_integration_v3.sap_period_state`
  WHERE (period_id = '2026-08' AND status = 'OPEN'
      AND closing_at = TIMESTAMP '2026-09-01 09:00:00+00')
     OR (period_id = '2026-09' AND status = 'PLANNED')
) = 2 AS 'sap_period_state no longer matches the reviewed 2026-08 OPEN / 2026-09 PLANNED prestate';

BEGIN TRANSACTION;

INSERT INTO `pacific-plating-282708.sap_integration_v3.sap_period_lock`
  (period, open_period_start, lock_datetime, locked_by, locked_at)
VALUES
  ('2026-11', DATE '2026-11-01', TIMESTAMP '2026-12-01 07:00:00+00',
    'V3LITE-W2-APPROVAL', CURRENT_TIMESTAMP()),
  ('2026-12', DATE '2026-12-01', TIMESTAMP '2027-01-04 07:00:00+00',
    'V3LITE-W2-APPROVAL', CURRENT_TIMESTAMP());

UPDATE `pacific-plating-282708.sap_integration_v3.sap_period_state`
SET status = 'CLOSED',
    closed_at = closing_at,
    closed_by = 'V3LITE-W2-APPROVAL',
    state_version = state_version + 1,
    updated_at = CURRENT_TIMESTAMP()
WHERE period_id = '2026-08' AND status = 'OPEN';

UPDATE `pacific-plating-282708.sap_integration_v3.sap_period_state`
SET status = 'CLOSED',
    closing_at = TIMESTAMP '2026-10-01 07:00:00+00',
    closed_at = TIMESTAMP '2026-10-01 07:00:00+00',
    closed_by = 'V3LITE-W2-APPROVAL',
    state_version = state_version + 1,
    updated_at = CURRENT_TIMESTAMP()
WHERE period_id = '2026-09' AND status = 'PLANNED';

INSERT INTO `pacific-plating-282708.sap_integration_v3.sap_period_state`
  (period_id, period_start, period_end, status, closing_at, closed_at, closed_by,
   state_version, created_at, updated_at)
VALUES
  ('2026-10', DATE '2026-10-01', DATE '2026-11-01', 'CLOSED',
    TIMESTAMP '2026-11-02 07:00:00+00', TIMESTAMP '2026-11-02 07:00:00+00',
    'V3LITE-W2-APPROVAL', 1, CURRENT_TIMESTAMP(), CURRENT_TIMESTAMP()),
  ('2026-11', DATE '2026-11-01', DATE '2026-12-01', 'OPEN',
    TIMESTAMP '2026-12-01 07:00:00+00', NULL, NULL,
    1, CURRENT_TIMESTAMP(), CURRENT_TIMESTAMP()),
  ('2026-12', DATE '2026-12-01', DATE '2027-01-01', 'PLANNED',
    NULL, NULL, NULL, 1, CURRENT_TIMESTAMP(), CURRENT_TIMESTAMP());

ASSERT (
  SELECT COUNT(*)
  FROM `pacific-plating-282708.sap_integration_v3.sap_period_state`
  WHERE status = 'OPEN'
) = 1 AS 'Period-state alignment must leave exactly one OPEN period';

ASSERT (
  SELECT COUNT(*)
  FROM `pacific-plating-282708.sap_integration_v3.sap_period_state`
  WHERE (period_id IN ('2026-08', '2026-09', '2026-10') AND status = 'CLOSED')
     OR (period_id = '2026-11' AND status = 'OPEN'
       AND closing_at = TIMESTAMP '2026-12-01 07:00:00+00')
     OR (period_id = '2026-12' AND status = 'PLANNED')
) = 5 AS 'Period-state alignment postcondition failed';

COMMIT TRANSACTION;
