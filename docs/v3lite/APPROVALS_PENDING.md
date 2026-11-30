# V3-lite approvals pending

- No W2 deployment approval remains pending. Boat explicitly approved `deploy OK W2`; DDL 111 and
  the compatibility/control transaction were deployed on 2026-11-29. G1 operational proof is
  still pending the scheduled DTS run at 2026-11-30 21:00 ICT.
- W5 recurring automation: approve the Scheduler identity/timing and a least-privilege recurring
  BigQuery load path described in `docs/deploy/2026-11-29_v3lite_sap_ledger_schedule.md`. No
  scheduler or IAM change has been made.
- W6 chain-health schedule: approve the 21:30 ICT BQDTS config plus a failure-delivery path proven to reach piyaratt@rabbit.co.th, with the IAM/config choice in `docs/deploy/2026-11-30_v3lite_chain_health_and_match_wiring.md`; no scheduler, Monitoring resource, or IAM change has been made.
- W3 nightly-chain wiring (independent): decide whether to keep blocked or explicitly accept 6.3972% ambiguity versus the 5% stop ratio and pending AT8 review before any `sp_build_charge_sap_match` chain replacement is prepared; no nightly object has been changed.

- W3d matcher v2 cutover: approve the exact nightly-chain replacement in `docs/deploy/2026-12-01_v3lite_matcher_v2.md`; prepared only, not executed.
