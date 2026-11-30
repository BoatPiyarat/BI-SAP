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


## W3d matcher v2 — 2026-12-01

Source/build snapshot: 2026-11-30 18:00:51 UTC; scope 2026-01-01..2026-12-01. New objects only; nightly chain unchanged. Matcher job `bqjob_r186705d19c155dfa_000001a22d9a7fdf_1`; classifier job `bqjob_r2eade003b3daa5f7_000001a22d9de259_1`; report job `bqjob_rce0baa720b1f020_000001a22da093a4_1` (dry-run 123,491,973 bytes).

| Month | v1 AMBIG n/THB | v1 NO_SAP n/THB | v2 AMBIG n/THB | v2 NO_SAP n/THB |
|---|---:|---:|---:|---:|
| 2026-01 | 51 / 595,301.24 | 234 / 3,072,315.93 | 4 / 8,652.70 | 12 / 12,881.34 |
| 2026-02 | 53 / 631,521.71 | 195 / 2,310,507.52 | 3 / 49,206.47 | 22 / 30,588.21 |
| 2026-03 | 31 / 496,718.84 | 269 / 4,123,777.59 | 4 / 173,037.01 | 17 / 28,271.64 |
| 2026-04 | 16 / 55,307.22 | 191 / 2,726,380.06 | 5 / 8,751.21 | 14 / 25,037.72 |
| 2026-05 | 16 / 60,182.87 | 206 / 2,855,087.05 | 7 / 8,977.22 | 6 / 13,937.63 |
| 2026-06 | 110 / 1,780,500.19 | 216 / 3,173,037.32 | 104 / 1,762,124.58 | 15 / 36,821.46 |
| 2026-07 | 23 / 96,706.18 | 350 / 3,174,856.66 | 11 / 52,882.97 | 172 / 480,072.79 |
| 2026-08 | 23 / 167,890.48 | 387 / 4,700,597.98 | 14 / 80,663.40 | 70 / 591,612.20 |
| 2026-09 | 49 / 689,593.89 | 192 / 2,836,951.08 | 14 / 194,434.10 | 20 / 128,455.95 |
| 2026-10 | 101 / 1,252,836.22 | 241 / 2,729,044.54 | 19 / 302,301.60 | 61 / 326,152.20 |
| 2026-11 | 27 / 239,437.96 | 3,869 / 16,138,454.92 | 9 / 54,440.37 | 3,254 / 13,072,239.58 |

November v2 gap: AMBIGUOUS exact competition 9 / THB 54,440.37; EXTRA_CHARGE_PERIOD_PAID 14 / THB 44,881.89; ORDER_NOT_IN_SAP 1,043 / THB 9,114,340.92; PERIOD_PENDING 2,197 / THB 3,913,016.77.

AT1 PASS (customer-free fixtures); AT2 PASS (static v2-only guard); AT3 PASS (live build); AT4 PASS (L80967351: 22,170 T2, 4,776 NO_SAP_DOC); AT5 PASS (355,225 rows, THB 1,868,147,806.82, zero NULL ids); AT6 PASS (zero duplicated T1/T2/T2S ownership; T3 is shared evidence); AT7 PASS; AT8 PARTIAL (Finance/SAP hand review pending); AT9 PASS (L81246044 unchanged).
