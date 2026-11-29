# Deploy packet — V3-lite period-lock recovery

Status: DEPLOYED 2026-11-29 after Boat's explicit `deploy OK W2`
Prepared: 2026-11-29 22:21 ICT
Scope: `sap_period_lock`, `sap_period_state`, and `sp_refresh_expected_state`

## Execution — 2026-11-29

- Approval: Boat explicitly said `deploy OK W2` in the Claude Code session.
- Pre-deploy identity: Claude Code re-read the live procedure and verified SHA-256
  `525e2b98a8a036ec719dc877a1fb3690bd36836088fc0b7d76d7e58dafb4ff9d`.
- DDL 111 replaced the procedure at approximately 22:40 ICT.
- `sql/operator/20261129_v3lite_period_lock_unblock.sql` then ran; all assertions passed and the
  transaction committed.
- `CALL sp_nightly_state_and_recon_refresh` refreshed `expected_state`, then stopped at
  `sp_run_validation`: the script-level 20 GiB `maximum_bytes_billed` budget is shared across its
  child jobs (`bqjob_r689da06b8d76d376_000001a227ef73f9_1`). Claude Code called
  `sp_run_validation`, `sp_refresh_delta_export`, and `sp_refresh_interface_daily_status`
  individually; all three succeeded.
- Refreshed approximately 2026-11-29 15:40–15:50 UTC: `expected_state` 451,401 rows,
  `delta_export` 451,401 rows, `interface_daily_status` 451,401 rows, and
  `sap_validation_error` 107 rows.
- Remaining proof: program goal G1 requires the scheduled DTS run at 2026-11-30 21:00 ICT.
  Until that succeeds, do not claim G1 complete.

## Change summary

Create no further objects in this packet. After explicit scoped approval, replace the existing
`sp_refresh_expected_state` period lookup with the already-built rule view, insert November and
December compatibility rows in `sap_period_lock`, and align `sap_period_state` to October CLOSED,
November OPEN, and December PLANNED. This removes the expired manual-lock failure while preserving
every other byte of the live expected-state procedure, including the known first-charge-only bug.
V2 remains the production producer; no scheduler, DTS, IAM, GCS, or SAP mutation is included.

## Live definition and prestate

- Live routine: `pacific-plating-282708.sap_integration_v3.sp_refresh_expected_state`, retrieved
  2026-11-29. SHA-256:
  `525e2b98a8a036ec719dc877a1fb3690bd36836088fc0b7d76d7e58dafb4ff9d`.
- Repository DDL 037 is not the live definition (first material divergence at live line 140), so
  DDL 111 was generated directly from the live body.
- `sap_period_lock` contains only expired 2026-07 and 2026-08 rows.
- `sap_period_state` contains 2026-07 CLOSED, 2026-08 OPEN with its reviewed 16:00 ICT cutoff,
  and 2026-09 PLANNED.
- Live metadata search confirms `sap_period_state` is still read by routines, so alignment is
  included rather than assumed unnecessary.

## Dry-run evidence

Both gated files passed `scripts/bq_safe_query.sh --dry-run-only` on 2026-11-29 at 0 bytes:

| Artifact | Result | Bytes | Dry-run job ID |
|---|---|---:|---|
| `sql/ddl/111_v3lite_refresh_expected_state_period_rule.sql` | PASS | 0 | N/A — BigQuery API dry runs do not create job resources |
| `sql/operator/20261129_v3lite_period_lock_unblock.sql` | PASS | 0 | N/A — BigQuery API dry runs do not create job resources |

The safety wrapper self-test passed 7/7 before W2 queries. No gated SQL was executed.

## Exact deployment commands after approval

Re-read and hash the live procedure first. Abort if the hash differs from the value above.

```powershell
$live = (bq show --routine --format=prettyjson pacific-plating-282708:sap_integration_v3.sp_refresh_expected_state | ConvertFrom-Json).definitionBody
$sha = [System.Security.Cryptography.SHA256]::Create()
[Convert]::ToHexString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($live))).ToLower()
```

Then run in this order; do not run the chain between the two commands:

```powershell
& 'C:\Program Files\Git\bin\bash.exe' scripts/bq_safe_query.sh -f sql/ddl/111_v3lite_refresh_expected_state_period_rule.sql -- --location=asia-southeast1
& 'C:\Program Files\Git\bin\bash.exe' scripts/bq_safe_query.sh -f sql/operator/20261129_v3lite_period_lock_unblock.sql -- --location=asia-southeast1
```

The order matters: before 2026-12-01, both requested compatibility rows have future lock times,
so the legacy `lock_datetime > CURRENT_TIMESTAMP()` predicate would count two. DDL 111 must switch
the live procedure to the single-active-row rule view first.

After both deploy steps succeed, manually call the existing chain once and verify it. This CALL is
also gated and is not authorized by this packet's preparation alone:

```powershell
& 'C:\Program Files\Git\bin\bash.exe' scripts/bq_safe_query.sh "CALL ``pacific-plating-282708.sap_integration_v3.sp_nightly_state_and_recon_refresh``();" -- --location=asia-southeast1
bq query --use_legacy_sql=false --location=asia-southeast1 "SELECT * FROM ``pacific-plating-282708.sap_integration_v3.pipeline_run_log`` ORDER BY started_at DESC LIMIT 20"
```

Then verify the next `sap_state_and_recon_refresh` DTS run is `SUCCEEDED` before declaring W2 done.

## Expected effect, verified against real data

- New-object build job `bqjob_r6841e6b5a5219fb_000001a227e04ae4_1` completed at 55,532 bytes
  processed / 20 MiB billed and built a 730-row calendar plus the rule view.
- Rule verification at 2026-11-29: 730 calendar rows, 365/365 2027 rows explicitly `ASSUMED`,
  one active period, November lock `2026-12-01 14:00 ICT`, December lock
  `2027-01-04 14:00 ICT`.
- Aggregate impact job `bqjob_r5b0d5b0e22d5da7f_000001a227e31e9e_1` ran at
  2026-11-29 15:18:46 UTC after a 420,976,138-byte dry-run. It found 62,189 included rows with
  raw PaymentDate from 2026-09-01 through 2026-10-31 that would clamp to 2026-11-01. Of these,
  7,572 carry NULL `charge_amount`; the remaining source amount sums to 27,348,133,731 satang
  (THB 273,481,337.31). This is expected-state source impact, not certified GL exposure.
- `expected_state` remains frozen at `2026-08-31T14:02:41.748951Z` until the gated deploy/CALL.

## No SAP delivery proof

- The 2026-11-29 review confirms V2 Cloud Functions remain the only production producer and
  `v3-nightly-orchestrator` is paused.
- `infra/v3_nightly_orchestrator.workflows.yaml` sets `delivery_enabled: false` unconditionally.
- Live dependency search found one `expected_state` reader capable of `EXPORT DATA`,
  `sp_export_july_payment_to_archive`; metadata proves it targets the bronze archive and not
  `gs://interface-file`. It is not scheduled.
- Four other routines contain `interface-file`, but none reads `expected_state`. No W2 artifact
  calls any exporter or writes GCS.

## Known preserved defect

DDL 111 deliberately retains `payment_events_dedup` with `rn = 1` per `(order_item, period)`.
See `docs/FINDINGS_EXPECTED_STATE_SECOND_CHARGE_20261129.md`. W2 must not fix it.

## Rollback

`sql/operator/20261129_v3lite_period_lock_rollback.sql` restores the exact captured live procedure,
deletes only W2-tagged November/December compatibility rows, and restores the reviewed period-state
prestate. It is destructive and separately approval-gated. Run it only if its precondition
assertions pass. A chain CALL may already have rebuilt downstream V3 tables; those tables are not
sent to SAP and will be rebuilt by the next successful approved run.

```powershell
& 'C:\Program Files\Git\bin\bash.exe' scripts/bq_safe_query.sh -f sql/operator/20261129_v3lite_period_lock_rollback.sql -- --location=asia-southeast1
```
