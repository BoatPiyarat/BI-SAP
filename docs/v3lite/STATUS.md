# V3-lite program status

| WS | State (TODO/IN_PROGRESS/BLOCKED_APPROVAL/BLOCKED_INPUT/DONE) | Last update (ICT) | Commit | Evidence / next step |
|---|---|---|---|---|
| W1 | DONE | 2026-11-29 22:21 | 576512b | ADR, current-state rule, as-built banner, and tracking files committed locally |
| W2 | DONE | 2026-11-29 22:52 | this commit | Boat approved `deploy OK W2`; DDL 111/control transaction deployed; split manual refresh succeeded (451,401 expected/delta/interface rows; 107 validation errors). G1 still awaits scheduled DTS at 2026-11-30 21:00 ICT |
| W3 | BLOCKED_APPROVAL | 2026-12-01 01:01 | this commit | W3d v2 new objects built; AT1-AT7/AT9 pass, AT8 partial. Nightly still calls v1; deploy packet prepared, not executed. |
| W4 | BLOCKED_INPUT | 2026-11-30 05:18 | this commit | W4b real logs copied+loaded; corrected loader replay is idempotent (5 headers/413 details). 23883 periods parse 213/213. Four-level proof remains impossible: 23850/23883 are all-error logs and exact sent CSVs are absent from all checked archives; live full-ladder rows=0 |
| W5 | DONE | 2026-11-29 23:24 | this commit | New job `sap-ledger-extract-job-qptl7` succeeded; exact run loaded OFPR 300 / OJDT 13,630 / JDT1 758,121; live OFPR agrees with November rule; exact-key JE candidate rate 89.1344%. Scheduler/recurring loader remain approval-gated |
| W7 | DONE | 2026-11-30 13:03 | this commit | W7b CareOS-only flow classification deployed and rebuilt: 16,436 rows conserved; PLAIN_CANCEL × CANCELLED_IN_SAP corrected 0→6,957; flow fixture, 15 row samples, and four named regressions pass. No interface/scheduler wiring. |
| W6 | BLOCKED_INPUT | 2026-11-30 05:27 | this commit | New health procedure deployed; recorded 2026-11-29 DTS failure fires. Current tables and 72h period coverage pass, but full current PASS awaits the next successful DTS run. Two scheduling/wiring approvals are separate. |
| R2-B | IN_PROGRESS | 2026-11-30 19:38 | this commit | Batch 1 import LogID/result pending; Batch 2 rejected. Batch 5 refreshed 79 active/partial items, froze 2 gated Motor cancel rows / THB 1,290.42, held 77 (48 in transit), and wrote four hash-verified shadow-only partitions. Await Class-A review; no production upload. |
| W7c | DONE | 2026-12-01 18:38 | this commit | Isolated cancel/change v2 objects built and all three v2 procedures run once. Cancel v2 corrects 71 existing C# items to done; v1 objects and schedules remain unchanged. |
