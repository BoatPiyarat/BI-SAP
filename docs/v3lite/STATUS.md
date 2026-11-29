# V3-lite program status

| WS | State (TODO/IN_PROGRESS/BLOCKED_APPROVAL/BLOCKED_INPUT/DONE) | Last update (ICT) | Commit | Evidence / next step |
|---|---|---|---|---|
| W1 | DONE | 2026-11-29 22:21 | 576512b | ADR, current-state rule, as-built banner, and tracking files committed locally |
| W2 | DONE | 2026-11-29 22:52 | this commit | Boat approved `deploy OK W2`; DDL 111/control transaction deployed; split manual refresh succeeded (451,401 expected/delta/interface rows; 107 validation errors). G1 still awaits scheduled DTS at 2026-11-30 21:00 ICT |
| W3 | BLOCKED_INPUT | 2026-11-30 05:00 | this commit | W3c T2S + TZ-boundary fix live; supplied regressions, conservation, uniqueness pass. Masked periods 18,795→2,380; ambiguity 6.3972% and AT8 hand-check still block nightly wiring. Duplicate Paid finding: 29 keys / ฿70,321.75 excess; not fixed |
| W4 | BLOCKED_INPUT | 2026-11-30 04:40 | this commit | Parser/loader + deployed 4-level evidence view built; 2 synthetic TXT/XLSX tests pass. GCS has no 23850/23851/23883/23884 fixtures, so real-log parser/idempotence/end-to-end evidence remains PENDING_INPUT. Apps Script source only, not deployed |
| W5 | DONE | 2026-11-29 23:24 | this commit | New job `sap-ledger-extract-job-qptl7` succeeded; exact run loaded OFPR 300 / OJDT 13,630 / JDT1 758,121; live OFPR agrees with November rule; exact-key JE candidate rate 89.1344%. Scheduler/recurring loader remain approval-gated |
| W6 | TODO | 2026-11-29 22:05 | — | Not started |
