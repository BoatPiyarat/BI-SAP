# FINDINGS — charge-level SAP masking (W3 live run)

Status: **BLOCKED_INPUT / MONEY-ADJACENT — do not use the population as an accounting-loss claim.**

## Prior evidence F1–F10

The binding source is `docs/design/BRIEF_CHARGE_LEVEL_SAP_MATCH_20261128.md` §2–§3. In summary:
the legacy reconciliation is period-grain; L80967351 has two successful charges but one SAP Paid
document; charge identity is absent for its DPM row; exact invoice keys work for keyed rows and can
span sibling items/credit-shell orders; InvoiceNo NULL/blank/literal `NULL` is not a key; and F10's
2026 candidate population (111 periods, ฿732,448.81) was explicitly provisional.

## W3 result (source snapshot 2026-11-29 15:44:30 UTC)

Sources: `careos.carepay_charges` joined to `carepay_transactions`/`careos_orders`,
`sap_integration_v2.SAP_LIVE_FULL`, and the two new `sap_integration_v3.recon_charge_sap_*`
tables. Live build job: `bqjob_r32f2d1ebb71eca82_000001a227faae7f_1` (9,670,673,091 bytes
processed, under the 20 GiB cap). Verification job: `bqjob_r2a517d53eda9180_000001a227fd8b66_1`.

| Status | Charges | Charge amount (THB) |
|---|---:|---:|
| AMBIGUOUS | 11,458 | 88,201,808.10 |
| MATCHED_EXACT | 284,955 | 1,099,398,861.60 |
| MATCHED_EXACT_REVERSED | 10,396 | 28,276,109.18 |
| MATCHED_POSITIONAL | 23,126 | 307,833,556.97 |
| MATCHED_POSITIONAL_REVERSED | 1,501 | 21,066,085.77 |
| NO_SAP_DOC | 20,597 | 310,345,600.17 |

These amounts classify charge rows only. They are **not** verified missing receipts, accounting
loss, or correction amounts. Refunds, reused gateway keys, existing SAP conventions, and matcher
design defects may be present.

`masked_by_legacy=TRUE` appears on 18,762 periods, with charge sum ฿306,510,577.33 and unmatched
charge sum ฿304,794,549.12. This is far outside F10's expected order of magnitude and therefore a
stop signal, not a reportable Finance population.

## Acceptance outcome

- L80967351 regression is correct: ฿22,170 → DocEntry 2553224; ฿4,776 → `NO_SAP_DOC`.
- Conservation is exact: 352,033 source/output charges and ฿1,855,122,021.79 on both sides.
- No Paid DocEntry is assigned to multiple charges.
- Positional share is 7.6965%, below the 20% stop threshold.
- Ambiguous multi-charge-period rate is 63.6204%, above the 5% stop threshold.
- L81246044 positive control fails: the larger ฿9,986.82 charge is `AMBIGUOUS`; the ฿57.39
  charge matches DocEntry 2622933. The expected split M1/V1 exact ownership is not produced.

## Disposition

Stop. Do not wire the procedure into the nightly chain and do not send these populations outside
the team. Finance/owner input is required on gateway-key reuse and the L81246044 expected charge
identity before changing T1 ambiguity semantics. Evidence: `docs/evidence/charge_level_recon_20261129/RESULTS.md`.
