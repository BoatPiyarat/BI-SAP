# W3b charge-level SAP match — execution evidence

Source snapshot: `2026-11-29 21:27:17 UTC` (`2026-11-30 04:27:17 ICT`).
Window: charge update date `2026-01-01` through `2026-11-30` in Asia/Bangkok.

| AT | Result |
|---|---|
| AT1 fixture | PASS assertions; FX1–FX10, 15 charge rows, including customer-free change-order key reuse. Dry-run estimate 0 bytes; executed job `bqjob_r2c22d16b9e147075_000001a229334a34_1` processed 11,619 bytes and reports 482,344,960 bytes billed from BigQuery script/temp-table minimums, so the literal zero-billed acceptance condition is not met. |
| AT2 static guard | PASS: `python -I scripts/check_charge_level_sap_match.py`. |
| AT3 live build | PASS cost ceiling; job `bqjob_r6bd8b2bacafc8f6e_000001a2293483d6_1`, 9,886,143,570 bytes processed and 10,009,706,496 bytes billed. |
| AT4 L80967351 | PASS: ฿22,170 charge `0248acf9-a65b-46bc-937d-29efbbed808c` → T2 DocEntry 2553224; ฿4,776 charge `74e37c2a-174d-4f25-9b16-83f81df6304f` → NO_SAP_DOC. |
| AT5 conservation | PASS: source/output 352,033 rows; both sums ฿1,855,122,021.79; 0 NULL charge ids. |
| AT6 uniqueness | PASS: 0 Paid DocEntries owned by multiple charges. |
| AT7 side by side | BLOCK stop criterion: 18,795 `masked_by_legacy` periods; still not the expected ~100–120 order of magnitude. |
| AT8 sampling | PARTIAL: deterministic samples emitted (10 each NO_SAP_DOC/MATCHED_POSITIONAL/AMBIGUOUS); Finance/SAP row-level hand-check remains incomplete. |
| AT9 L81246044 | PASS: ฿9,986.82 charge is T1 MATCHED_EXACT with SPLIT_ITEMS `[2622931,2622932]`; ฿57.39 charge is T1 MATCHED_EXACT `[2622933]`. |
| Stop ratios | BLOCK: ambiguous multi-charge-period rate 6.2214% (>5%, improved from 63.6204%); positional share 7.4422% (≤20%). |

W3b changes T1 ownership to prefer `(normalized InvoiceNo, order_item)`. Global normalized-InvoiceNo
fallback is used only when that key occurs on one SAP order item. This removes artificial competition
when a change order copies one gateway payment onto two CareOS orders while preserving split sibling
items within an order.

The successful live build writes only the two new W3 tables. It does not wire the nightly chain,
write GCS, or change a legacy/consumer object. Read-only verification job:
`bqjob_r59c86ce7a381122d_000001a22936ebbd_1` (218,648,432 bytes processed).
