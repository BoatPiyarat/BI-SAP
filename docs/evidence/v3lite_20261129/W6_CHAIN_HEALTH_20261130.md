# W6 chain-health evidence — 2026-11-30

Source timestamp: 2026-11-30 05:27 ICT (2026-11-29 22:27 UTC).

## Built

- New procedure: `pacific-plating-282708.sap_integration_v3.sp_check_v3_chain_health`.
- Deploy job: `bqjob_r45526ffa17be0bba_000001a2296a75e5_1`; DDL dry-run: 0 bytes.
- No scheduler, IAM, Monitoring resource, or nightly-chain replacement was created.

## Verified against real data

- Verification dry-run: 8,365,999,090 bytes; query job `bqjob_r1b222197ddddcbfc_000001a2296b310f_1`.
- Historical DTS: job `scheduled_query_6b0c4172-0000-28ad-87bc-30fd38176750`, created 2026-11-29 14:01:36 UTC, error `RULE-09 requires exactly one active period in sap_period_lock`; `must_fire=true`.
- Real procedure CALL job `bqjob_r429a08620db4b6dd_000001a2296aae18_1` failed as designed with `DTS_FAILED` naming that run and error.
- Current component state: `expected_state` modified 2026-11-29 15:34:13 UTC and fresh; `sap_mirror_state` modified 2026-11-29 15:33:06 UTC and fresh; exactly one period covers current time and exactly one covers current time +72 hours.

## Still pending

The latest DTS run remains the failed 2026-11-29 run. A complete current-state PASS cannot be claimed until a later scheduled DTS run succeeds; the next configured run is 2026-11-30 21:00 ICT. Re-run the final CALL after that run. Scheduling the checker and wiring the W3 matcher are separate approval items in the deploy packet.
