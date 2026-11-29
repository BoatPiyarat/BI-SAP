# W4b real SAP import-log ingestion evidence

Execution date: 2026-11-30 ICT.

- Copied, without moving, seven supplied attachments from the _fixtures_pending prefix to
  gs://rcb-bronze-zone/SAP/import_logs/2026-11-30/. parsed.json was excluded.
- Parsed LogIDs 23847, 23850, 23851, 23883, and 23884. Raw TXT/XLSX content and customer names
  were not committed.
- Fixed Windows CLI resolution, explicit staging schemas, numeric LogID casting, sparse XLSX cell
  positioning, and TXT/XLSX pairing by filename stem.
- Local parser suite: 3/3 PASS.
- Fully corrected loader executed twice. Durable population remained 5 headers and 413 details,
  proving idempotency on LogID and (LogID, detail_seq). Replay merge job:
  bqjob_r679b1fbf551472df_000001a229632ab2_1.
- LogID 23883: 213 details, zero null Periods, 212 distinct (OrderItem, Period) error keys.
- LogID 23850 has no XLSX attachment; its TXT contains 95 errors across 12 OrderItems and no Period
  value, so its 95 durable details correctly retain NULL Period.

Four-level acceptance is not claimable from these supplied files. Both 23850 and 23883 are error
logs whose row populations are rejected, neither exact sent CSV exists in V3 export_archive, the
production interface bucket, or the bronze bucket inventory, and the live view returns zero rows
with SENT+RECEIVED+ROW_PASSED+POSTED for those LogIDs. This is evidence absence, not a parser
failure; no successful level was inferred or fabricated. Verification job:
bqjob_r3a6abb80690865bc_000001a229637e98_1 (307,916,422-byte dry-run estimate).
