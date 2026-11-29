# Finding — expected_state drops a second charge in the same period

Date: 2026-11-29
Status: OPEN — money/accounting impact; do not fix in W2

## Symptom

The live `sap_integration_v3.sp_refresh_expected_state` definition captured on 2026-11-29 keeps
only `rn = 1` after applying `ROW_NUMBER()` partitioned by `(order_item, period)` and ordered by
`charge_time`. A second successful charge in the same item/period therefore cannot enter
`expected_state`.

This is the same bug class demonstrated by the reviewed case `L80967351-1`: one charge of
THB 22,170 is represented by SAP DocEntry 2553224 while the later THB 4,776 charge has no SAP
document. These case amounts are inherited from the 2026-11-29 V3 review and are not a new
population estimate.

## Evidence and impact boundary

- Live routine source: `pacific-plating-282708.sap_integration_v3.sp_refresh_expected_state`,
  retrieved 2026-11-29; SHA-256
  `525e2b98a8a036ec719dc877a1fb3690bd36836088fc0b7d76d7e58dafb4ff9d`.
- The lossy `payment_events_dedup` logic is preserved byte-for-byte in gated DDL 111 except for
  the unrelated period-source change. W2 does not repair or reclassify charges.
- Full affected population, SAP posting state, and GL/JE impact remain UNVERIFIED. No amount from
  this finding is authorized for stakeholder reporting or recovery.

## Required decision

Define the charge-grain expected-state contract before changing this procedure: how multiple
successful charges in one `(order_item, period)` map to expected rows, immutable InvoiceNo values,
and additional-payment versus correction intent. W3 charge-level reconciliation should measure
the population first. Any correction or recovery requires separate review and approval.
