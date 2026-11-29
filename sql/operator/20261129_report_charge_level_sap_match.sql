-- READ ONLY. W3 charge-level SAP-match report over the latest manually built snapshot.
DECLARE p_from DATE DEFAULT DATE '2026-01-01';
DECLARE p_to DATE DEFAULT CURRENT_DATE('Asia/Bangkok');

SELECT
  charge_id, order_id, period, amount_thb, charge_date_ict, payment_option,
  match_status, match_tier, flags, sap_docentries, sap_order_items,
  sap_invoice_no, sap_actual_sum, sap_batch_run_date, reversal_docentries,
  ambiguity_reason, evidence_level, source_snapshot_ts
FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match`
WHERE charge_date_ict BETWEEN p_from AND p_to
ORDER BY order_id, period, charge_date_ict, charge_id;

SELECT
  order_id, period, n_charges, n_matched, n_no_sap_doc, n_ambiguous,
  charge_sum, matched_sum, legacy_recon_status, masked_by_legacy,
  source_snapshot_ts
FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_period_summary`
ORDER BY masked_by_legacy DESC, order_id, period;

