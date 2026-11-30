SELECT status_to,COUNT(*) transitions,COUNT(DISTINCT lead_id) leads
FROM `pacific-plating-282708.careos.careos_lead_status_logs`
WHERE DATE(create_time) BETWEEN '2026-11-29' AND '2026-11-30'
GROUP BY status_to ORDER BY leads DESC;
