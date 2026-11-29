# SAP import-log Gmail to GCS forwarder (source only)

This forwarder is intentionally **not deployed**. Boat must create a standalone Apps Script
project while signed into the receiving mailbox, paste `apps_script/sap_import_log_forwarder.gs`,
and set its GCP project to `pacific-plating-282708`.

1. Add Gmail read-only, external-request, and `devstorage.read_write` scopes. Grant the executing
   mailbox identity object-create permission restricted to `SAP/import_logs/**`; no delete role.
2. Run `forwardSapImportLogs` interactively and verify one attachment under
   `SAP/import_logs/<yyyy-mm-dd>/`. HTTP 412 is an idempotent replay (`ifGenerationMatch=0`).
3. Only after Boat approves identity/cadence, create a 15-minute time-driven trigger.
4. Run `python scripts/sap_import_log_loader.py <yyyy-mm-dd> --dry-run`, inspect LogIDs, then rerun
   without `--dry-run`. The loader uses one-hour staging tables and the mandatory query wrapper.

It never writes `gs://interface-file/**`, sends mail, or logs attachment contents. Never commit
raw TXT/XLSX attachments.
