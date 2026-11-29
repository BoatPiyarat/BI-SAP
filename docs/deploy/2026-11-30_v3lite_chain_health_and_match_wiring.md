# Deploy packet — W6 chain-health schedule and W3 matcher wiring

Status: PENDING TWO INDEPENDENT APPROVALS — do not execute

## Item 1 — schedule `sp_check_v3_chain_health` at 21:30 ICT

Change summary: create a BigQuery scheduled-query transfer config that calls the new, manually
verified `sap_integration_v3.sp_check_v3_chain_health` every day at 14:30 UTC (21:30 ICT), after
the retained 21:00 ICT chain. The procedure raises an error if the latest chain DTS job failed,
either retained state table is older than 26 hours, or the period rule lacks coverage now or 72
hours ahead. No interface, GCS, SAP, or legacy object is written.

Exact query:

```sql
CALL `pacific-plating-282708.sap_integration_v3.sp_check_v3_chain_health`();
```

Exact creation command (approval required; not executed):

```text
bq mk --transfer_config --project_id=pacific-plating-282708 --location=asia-southeast1 --data_source=scheduled_query --display_name=v3_chain_health --schedule="every day 14:30" --params='{"query":"CALL `pacific-plating-282708.sap_integration_v3.sp_check_v3_chain_health`();"}'
```

Email delivery is not an arbitrary recipient field. BigQuery Data Transfer Service native
`emailPreferences.enableFailureEmail=true` sends failure mail to the transfer-config owner. The
existing configs are owned by `data@rabbit.co.th`, so native email alone does **not** prove
delivery to `piyaratt@rabbit.co.th`. Approval must therefore select one of these reviewed paths:

1. create the config while authenticated as `piyaratt@rabbit.co.th`, enable failure email, and
   ensure that identity has `bigquery.transfers.update` plus the BigQuery permissions needed to
   run the CALL; or
2. create it under the operational identity and add a Cloud Logging metric scoped to the new DTS
   config, a Cloud Monitoring email notification channel for `piyaratt@rabbit.co.th`, and an alert
   policy on ERROR events. This needs permission to create the DTS config and update its email
   preferences, plus `logging.metrics.create`, `monitoring.notificationChannels.create`, and
   `monitoring.alertPolicies.create` (normally covered by appropriately scoped BigQuery Data
   Transfer Admin, Logs Configuration Writer, and Monitoring Editor roles).

Whichever path Boat approves must be tested with a deliberate failing run and inbox confirmation;
API state or metric ingestion alone is not end-to-end email proof. The scheduler principal also
needs permission to execute the procedure and read regional `INFORMATION_SCHEMA.JOBS_BY_PROJECT`,
`INFORMATION_SCHEMA.TABLE_STORAGE`, and `vw_sap_period_lock_rule` dependencies.

Live-definition basis: DTS config `6a677827-0000-2bbf-b2aa-582429cf1ae0` is the retained chain;
read 2026-11-30 05:21 ICT. Its latest run was FAILED at 2026-11-29 14:00 UTC. Abort creation if
the config ID/query changes before deploy. Rollback: disable or delete only the newly created
`v3_chain_health` transfer config and its item-specific Monitoring policy/metric/channel; do not
alter the retained chain.

## Item 2 — wire `sp_build_charge_sap_match` into the nightly chain

Change summary: independently approve replacing the existing
`sp_nightly_state_and_recon_refresh` body to call
`sp_build_charge_sap_match(DATE '2026-01-01', CURRENT_DATE('Asia/Bangkok'))` after the retained
state refresh. This is intentionally separate from Item 1.

Decision gate: the current recorded ambiguous multi-charge-period rate is **6.3972%**, above the
brief's **5% stop ratio** (`docs/evidence/charge_level_recon_20261129/RESULTS.md`, recorded
2026-11-30). AT8 Finance/SAP hand review is also pending. Boat must explicitly decide whether to
keep this item blocked (recommended while the stop criterion is breached) or accept the residual
ambiguity and authorize wiring. Approval of Item 1 does not approve Item 2.

No executable replacement SQL is supplied while the stop criterion is breached. After an explicit
Boat decision, prepare the exact live-definition-hash-bound replacement, dry-run it, and obtain the
normal deploy approval. Rollback will restore the predeploy procedure definition captured at that
time. No nightly-chain object was changed by W6.
