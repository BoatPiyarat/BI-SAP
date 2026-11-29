# W3c charge-level SAP match — execution evidence

Source snapshot: 2026-11-29 21:55:45 UTC (2026-11-30 04:55:45 ICT).
Window: charge update date 2026-01-01 through 2026-11-30 in Asia/Bangkok.

| AT | Result |
|---|---|
| AT1 fixtures | PASS: legacy FX1–FX10 and customer-free W3c split/TZ/duplicate fixtures. W3c job bqjob_r22c7e03586903525_000001a2294d9083_1; 0-byte dry-run. |
| AT2 static guard | PASS: python -I scripts/check_charge_level_sap_match.py. |
| AT3 live build | PASS: job bqjob_r19826c909ff61dc4_000001a2294e92be_1, within the 20 GiB safe-query cap. |
| AT4 L80967351 | PASS: ฿22,170 charge → T2 DocEntry 2553224; ฿4,776 charge → NO_SAP_DOC. |
| AT5 conservation | PASS: source/output 352,033 rows; both sums ฿1,855,122,021.79; 0 NULL charge ids. |
| AT6 uniqueness | PASS: 0 Paid DocEntries owned by multiple charges. |
| AT7 side by side | W3c deterministic cases PASS; masked periods fell 18,795 → 2,380. Residual remains above the brief's ~100–120 expectation and is not treated as an accounting-loss figure. |
| AT8 sampling | PARTIAL: deterministic samples emitted; Finance/SAP hand-check remains pending. |
| AT9 L81246044 | PASS: ฿9,986.82 charge is T1 split-items [2622931,2622932]; ฿57.39 charge is T1 [2622933]. |
| W3c supplied regressions | PASS: L79436913, L78164720, L80902019, and L79013707 use MATCHED_SPLIT_ITEMS_POSITIONAL; L80690101 uses T2 with DATE_TZ_BOUNDARY. |
| Stop ratios | BLOCK for nightly wiring: ambiguous multi-charge-period rate 6.3972% (>5%); ordinary T2 share 7.5094% (≤20%). |

T2S matched 14,195 active and 826 reversed charges. The live build only rewrote the two isolated
W3 reconciliation tables; it did not wire the nightly chain, write GCS, or change a legacy object.
Live verification job: bqjob_r6e079deb840c3900_000001a22950fa8d_1.

Separate money finding (not fixed): 29 duplicate Paid keys, 68 Paid documents, 39 excess documents,
฿70,321.75 excess duplicate amount from SAP_LIVE_FULL at 2026-11-30 04:58:40 ICT. See
docs/FINDINGS_SAP_DUPLICATE_PAID_DOCS_20261130.md.
