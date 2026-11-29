-- 110_v3lite_sap_business_calendar.sql
-- New V3-lite objects only. Safe to deploy without the existing-consumer deploy gate.
--
-- Holiday source (retrieved 2026-11-29): Bank of Thailand, Financial Institutions Holiday,
-- https://www.bot.or.th/th/financial-institutions-holiday.html
-- 2027 dates remain ASSUMED until Accounting confirms the business calendar, even where the
-- Bank of Thailand has published its financial-institution calendar.

CREATE TABLE IF NOT EXISTS `pacific-plating-282708.sap_integration_v3.sap_business_calendar`
(
  date DATE NOT NULL,
  is_working_day BOOL NOT NULL,
  note STRING
)
CLUSTER BY date;

MERGE `pacific-plating-282708.sap_integration_v3.sap_business_calendar` AS target
USING (
WITH holidays AS (
  SELECT * FROM UNNEST([
    STRUCT(DATE '2026-01-01' AS date, 'BOT: New Year\'s Day' AS note),
    (DATE '2026-01-02', 'BOT: additional special holiday'),
    (DATE '2026-03-03', 'BOT: Makha Bucha Day'),
    (DATE '2026-04-06', 'BOT: Chakri Memorial Day'),
    (DATE '2026-04-13', 'BOT: Songkran Festival'),
    (DATE '2026-04-14', 'BOT: Songkran Festival'),
    (DATE '2026-04-15', 'BOT: Songkran Festival'),
    (DATE '2026-05-01', 'BOT: National Labour Day'),
    (DATE '2026-05-04', 'BOT: Coronation Day'),
    (DATE '2026-06-01', 'BOT: substitution for Visakha Bucha Day'),
    (DATE '2026-06-03', 'BOT: H.M. Queen Suthida\'s Birthday'),
    (DATE '2026-07-28', 'BOT: H.M. King Maha Vajiralongkorn\'s Birthday'),
    (DATE '2026-07-29', 'BOT: Asarnha Bucha Day'),
    (DATE '2026-08-12', 'BOT: H.M. Queen Sirikit the Queen Mother\'s Birthday'),
    (DATE '2026-10-13', 'BOT: H.M. King Bhumibol Memorial Day'),
    (DATE '2026-10-16', 'BOT: additional special holiday in Bangkok'),
    (DATE '2026-10-23', 'BOT: H.M. King Chulalongkorn Memorial Day'),
    (DATE '2026-12-07', 'BOT: substitution for 5 December'),
    (DATE '2026-12-10', 'BOT: Constitution Day'),
    (DATE '2026-12-16', 'BOT: additional special holiday'),
    (DATE '2026-12-31', 'BOT: New Year\'s Eve'),
    (DATE '2027-01-01', 'ASSUMED 2027 BOT calendar: New Year\'s Day'),
    (DATE '2027-02-22', 'ASSUMED 2027 BOT calendar: substitution for Makha Bucha Day'),
    (DATE '2027-04-06', 'ASSUMED 2027 BOT calendar: Chakri Memorial Day'),
    (DATE '2027-04-13', 'ASSUMED 2027 BOT calendar: Songkran Festival'),
    (DATE '2027-04-14', 'ASSUMED 2027 BOT calendar: Songkran Festival'),
    (DATE '2027-04-15', 'ASSUMED 2027 BOT calendar: Songkran Festival'),
    (DATE '2027-05-03', 'ASSUMED 2027 BOT calendar: substitution for National Labour Day'),
    (DATE '2027-05-04', 'ASSUMED 2027 BOT calendar: Coronation Day'),
    (DATE '2027-05-20', 'ASSUMED 2027 BOT calendar: Visakha Bucha Day'),
    (DATE '2027-06-03', 'ASSUMED 2027 BOT calendar: H.M. Queen Suthida\'s Birthday'),
    (DATE '2027-07-20', 'ASSUMED 2027 BOT calendar: Asarnha Bucha Day'),
    (DATE '2027-07-28', 'ASSUMED 2027 BOT calendar: H.M. King Maha Vajiralongkorn\'s Birthday'),
    (DATE '2027-08-12', 'ASSUMED 2027 BOT calendar: H.M. Queen Sirikit the Queen Mother\'s Birthday'),
    (DATE '2027-10-13', 'ASSUMED 2027 BOT calendar: H.M. King Bhumibol Memorial Day'),
    (DATE '2027-10-25', 'ASSUMED 2027 BOT calendar: substitution for 23 October'),
    (DATE '2027-12-06', 'ASSUMED 2027 BOT calendar: substitution for 5 December'),
    (DATE '2027-12-10', 'ASSUMED 2027 BOT calendar: Constitution Day'),
    (DATE '2027-12-31', 'ASSUMED 2027 BOT calendar: New Year\'s Eve')
  ])
), dates AS (
  SELECT date
  FROM UNNEST(GENERATE_DATE_ARRAY(DATE '2026-01-01', DATE '2027-12-31')) AS date
)
SELECT
  d.date,
  EXTRACT(DAYOFWEEK FROM d.date) NOT IN (1, 7) AND h.date IS NULL AS is_working_day,
  CASE
    WHEN h.date IS NOT NULL THEN h.note
    WHEN EXTRACT(YEAR FROM d.date) = 2027 AND EXTRACT(DAYOFWEEK FROM d.date) IN (1, 7)
      THEN 'ASSUMED weekend pending Accounting confirmation'
    WHEN EXTRACT(YEAR FROM d.date) = 2027
      THEN 'ASSUMED working day pending Accounting confirmation'
    WHEN EXTRACT(DAYOFWEEK FROM d.date) IN (1, 7) THEN 'Weekend'
    ELSE 'Working day'
  END AS note
FROM dates d
LEFT JOIN holidays h USING (date)
) AS source
ON target.date = source.date
WHEN MATCHED THEN
  UPDATE SET is_working_day = source.is_working_day, note = source.note
WHEN NOT MATCHED THEN
  INSERT (date, is_working_day, note)
  VALUES (source.date, source.is_working_day, source.note);

ASSERT (
  SELECT COUNT(*)
  FROM `pacific-plating-282708.sap_integration_v3.sap_business_calendar`
) = 730 AS 'sap_business_calendar must cover every date in 2026 and 2027';

ASSERT (
  SELECT COUNT(*)
  FROM `pacific-plating-282708.sap_integration_v3.sap_business_calendar`
  WHERE EXTRACT(YEAR FROM date) = 2027 AND NOT STARTS_WITH(note, 'ASSUMED')
) = 0 AS 'Every 2027 calendar row must remain explicitly ASSUMED';

CREATE OR REPLACE VIEW `pacific-plating-282708.sap_integration_v3.vw_sap_period_lock_rule` AS
WITH months AS (
  SELECT open_period_start
  FROM UNNEST(GENERATE_DATE_ARRAY(DATE '2026-01-01', DATE '2027-12-01', INTERVAL 1 MONTH))
    AS open_period_start
), rule AS (
  SELECT
    FORMAT_DATE('%Y-%m', m.open_period_start) AS period,
    m.open_period_start,
    TIMESTAMP(
      DATETIME(MIN(c.date), TIME '14:00:00'),
      'Asia/Bangkok'
    ) AS lock_datetime
  FROM months m
  JOIN `pacific-plating-282708.sap_integration_v3.sap_business_calendar` c
    ON c.date >= DATE_ADD(m.open_period_start, INTERVAL 1 MONTH)
   AND c.date < DATE_ADD(m.open_period_start, INTERVAL 2 MONTH)
   AND c.is_working_day
  GROUP BY period, open_period_start
), bounded AS (
  SELECT
    period,
    open_period_start,
    COALESCE(
      LAG(lock_datetime) OVER (ORDER BY open_period_start),
      TIMESTAMP(DATETIME(DATE '2026-01-01', TIME '00:00:00'), 'Asia/Bangkok')
    ) AS active_from,
    lock_datetime
  FROM rule
)
SELECT
  period,
  open_period_start,
  active_from,
  lock_datetime,
  CURRENT_TIMESTAMP() >= active_from AND CURRENT_TIMESTAMP() < lock_datetime AS is_active
FROM bounded;
