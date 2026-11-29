# Deploy packet — W5 SAP ledger recurring automation

Status: PENDING APPROVAL — do not execute

The new `sap-ledger-extract-job` is deployed and manually proven. Creating a 20:45 ICT Scheduler
job is gated, and end-to-end recurring table loading is not yet authorized because
`sap-bucket-csv@pacific-plating-282708.iam.gserviceaccount.com` lacks access to the new BigQuery
tables. W5 deliberately made no IAM change.

Approval must choose and authorize both:

1. the Scheduler execution identity and exact 20:45 ICT schedule, chained operationally after the
   existing 20:30 `sap-extract-schedule`; and
2. either least-privilege BigQuery permissions for the W5 job or a separate approved loader
   identity/workflow that merges the immutable GCS run into `sap_ofpr`, `sap_ojdt`, and `sap_jdt1`.

Until both are reviewed, do not create a scheduler and do not grant IAM. Manual execution and the
one-time authenticated operator load are recorded in
`docs/evidence/v3lite_20261129/W5_SAP_LEDGER_20261129.md`.
