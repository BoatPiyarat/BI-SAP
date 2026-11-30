-- Batch 2 uses the existing immutable R2-B snapshot/hold ledger with a new snapshot_id.
-- This manifest records the exact shadow artifacts after the canonical gate passes.
CREATE TABLE IF NOT EXISTS `pacific-plating-282708.sap_integration_v3.r2b_recovery_shadow_manifest` (
  snapshot_id STRING NOT NULL, disposition STRING NOT NULL, route STRING NOT NULL,
  file_uri STRING NOT NULL, recommended_production_uri STRING NOT NULL,
  row_count INT64 NOT NULL, item_count INT64 NOT NULL, new_posting_count INT64 NOT NULL,
  amount_thb NUMERIC NOT NULL, sha256 STRING, built_at TIMESTAMP NOT NULL
) CLUSTER BY snapshot_id,disposition,route;
