# W4 SAP import-result ingestion evidence — 2026-11-30

## Built and verified

- Standard-library parser handles labelled TXT headers, `Row#...OrderId:` detail lines, and XLSX
  (ZIP/XML, shared and inline strings). Two customer-free synthetic tests pass.
- Loader reads one dated `gs://rcb-bronze-zone/SAP/import_logs/<yyyy-mm-dd>/` prefix, pairs
  attachments by LogID, creates one-hour staging tables, and MERGEs the existing DDL 064 header
  table by LogID and detail table by `(LogID, detail_seq)` through `bq_safe_query.sh`.
- Existing tables are reused because they already hold CompanyDB, import type, filename, status,
  JE/reconciliation references, GCS attachment URIs, OrderItem, Period, and restricted raw message.
- New `vw_interface_row_evidence` deployed with job
  `bqjob_r45380a06aad53846_000001a2294081be_1` after a 0-byte dry-run. `bq show` at
  2026-11-30 04:40 ICT confirmed all four boolean columns and the W5 JE-link fields.
- Apps Script and mailbox-owner setup instructions are source only. No Apps Script deployment,
  trigger, Gmail authorization, scheduler, or IAM change was made.

## Pending real input

Read-only `gsutil ls` at approximately 2026-11-30 04:34 ICT found no objects at either
`SAP/import_logs/_fixtures_pending/` or `SAP/import_logs/2026-11-30/`. Therefore LogIDs
23850/23851/23883/23884 were not parsed, the loader was not run against real attachments, and no
real row can yet demonstrate SENT / RECEIVED / ROW_PASSED / POSTED end to end. This is
`PENDING_INPUT`, not a PASS. Raw attachments must remain in GCS and must never be committed.
