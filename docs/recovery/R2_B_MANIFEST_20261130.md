# R2-B manifest — 2026-11-30

State: **PARTIAL_SHADOW_WRITTEN; NO SAP UPLOAD**. Snapshot `R2B-20261130-PARTIAL-V2` is immutable in `sap_integration_v3.r2b_recovery_candidate_snapshot`; holds are in `r2b_recovery_candidate_hold`. Source/gate timestamp: 2026-11-30 09:57 UTC. No object was written to `gs://interface-file/**` and no SAP upload was performed.

## Valid gated shadow files

| File | Rows | Items | THB (item grain) | SHA-256 |
|---|---:|---:|---:|---|
| `INSURANCE_RCL_02_NEWPAYMENT_RECOVERY_R2B_ELIGIBLE_NONMOTOR_20261130_V2_000000000000.csv` | 777 | 90 | 134,918.30 | `f28aab10d09ac7f67792622c2ed19fff7930477e84916b25d3e6bc3fc5d2facb` |
| `INSURANCE_RCL_02_NEWPAYMENT_RECOVERY_R2B_CANCEL_WAITING_20261130_V2_000000000000.csv` | 50 | 5 | 9,914.20 | `db59b318f56a65a03a5834ac544e3330f5e18f3f6bf7366c87bb2355e28b9f66` |

Prefix: `gs://rcb-bronze-zone/SAP/recovery_shadow/20261130/`.

PaymentDate: built before the 2026-12-01 14:00 ICT lock, so the newly paid target period uses the real CarePay charge date. If rebuilt/sent after that lock, this snapshot must not be reused; a separately reviewed snapshot must use `01122026` under `vw_sap_period_lock_rule`.

Samples (order item only; no customer names): eligible `L78105678-1`, `L78839451-1`, `L78944102-1`, `L78996772-1`, `L79023040-1`; cancel-waiting `L78532486-1`, `L79536764-1`, `L79603084-1`, `L79865548-1`, `L79996868-1`.

## Gate result and holds

Canonical 56-column gate PASS for the two files above: unique `(OrderItem,Period)`, complete `1..TotalPeriods` spine, normalized Paid/Pending vocabulary, required identifiers/codes, date parsing, PolicyNo length, route isolation, exact positional projection, and item conservation. Two covered Motor eligible items (THB 4,706.30) were held in full with `INCOMPLETE_SPINE`: `L80339419-V1`, `L80471924-V1`. They are not in any valid CSV.

Three header-only objects from the fail-closed V1 attempt remain under the same shadow prefix (719 bytes each; zero data rows; SHA-256 `85dbbfb6d580d73b9a9496d9e478e38f8125a7bd7036250117aa5630f7d3102f`). They are failed artifacts, not deliverables, and were not deleted because deletion was not authorized.

## Operator send steps — not executed

1. Obtain Class-A review PASS for this exact commit, snapshot ID, hashes, and objects.
2. Confirm the period-lock decision is still the pre-lock rule; after 2026-12-01 14:00 ICT, stop and rebuild/review with `01122026`.
3. Read back each object and match row count, SHA-256, 56-column header, and five sampled order items to this manifest.
4. Send the eligible file first. Wait for item-level SAP Paid acknowledgement; do not infer acknowledgement from file pickup or file-level success.
5. Send the cancel-waiting Paid file only under the approved Paid-before-Cancelled sequence. Wait for direct Paid acknowledgement before deriving any Cancelled payload.
6. Never copy these files to `gs://interface-file/**`; use the separately approved SAP operator path only. No step above was executed in this session.
