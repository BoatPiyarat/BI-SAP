# W3 charge-level SAP match — execution evidence

Source snapshot: `2026-11-29 15:44:30 UTC` (`2026-11-29 22:44:30 ICT`).
Window: charge update date `2026-01-01` through `2026-11-29` in Asia/Bangkok.

| Evidence | Result |
|---|---|
| AT1 fixture | PASS; FX1–FX9, 13 charge rows, 0 bytes billed; job `bqjob_r6f84689f592ebcac_000001a227f5ee9f_1` |
| AT2 static guard | PASS |
| AT3 live build | PASS cost ceiling; job `bqjob_r32f2d1ebb71eca82_000001a227faae7f_1`, 9,670,673,091 bytes processed, 9,790,554,112 billed |
| AT4 L80967351 | PASS: ฿22,170 charge `0248acf9-a65b-46bc-937d-29efbbed808c` → T2 DocEntry 2553224; ฿4,776 charge `74e37c2a-174d-4f25-9b16-83f81df6304f` → NO_SAP_DOC |
| AT5 conservation | PASS: source/output 352,033 rows; both sums ฿1,855,122,021.79; 0 NULL charge ids |
| AT6 uniqueness | PASS: 0 Paid DocEntries owned by multiple charges |
| AT7 side by side | BLOCK stop criterion: 18,762 `masked_by_legacy` periods; not the expected ~100–120 order of magnitude |
| AT8 sampling | PARTIAL: deterministic samples emitted (10 each NO_SAP_DOC/MATCHED_POSITIONAL/AMBIGUOUS); Finance/SAP row-level hand-check not completed because stop criteria fired |
| AT9 L81246044 | FAIL: ฿9,986.82 charge is AMBIGUOUS, not split-item MATCHED_EXACT; ฿57.39 charge is MATCHED_EXACT to DocEntry 2622933 |
| Stop ratios | FAIL: ambiguous multi-charge-period rate 63.6204% (>5%); positional share 7.6965% (≤20%) |

The successful live build writes only the two new W3 tables. It does not wire the nightly chain,
write GCS, or change a legacy/consumer object.

