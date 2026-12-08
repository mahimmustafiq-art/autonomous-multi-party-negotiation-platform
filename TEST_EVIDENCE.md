# TEST EVIDENCE (all user-run in Supabase SQL Editor / n8n; Claude never executed SQL or n8n)
| Test | File | Result |
|---|---|---|
| Core schema, mandates, settlement, idempotency, immutability (Chat 2) | tests/sql/T01-T05 | 372 PASS / 0 FAIL (with T06 at that time) |
| Privileges, rounds, view confidentiality | tests/sql/T06_privileges_rounds.sql | 53 / 0 |
| Progress, adversarial messages, agent view | tests/sql/T07_progress_view_adversarial.sql | 215 / 0 |
| Arbitration, human review, isolation | tests/sql/T08_arbitration_settlement_isolation.sql | 222 / 0 |
| Demo C(a) manipulation blocked (re-saved) | tests/sql/T09_demoC_manipulation.sql | 31 / 0 (27 C-checks + 4 extra) |
| Deterministic benchmark S01-S15 | bench/BENCH_RUN_DETERMINISTIC.sql (run DET_20261031_080018) | 121 PASS / 0 FAIL, 15/15 scenarios |
| INV-07 true concurrent race (3 dblink connections) | bench/RACE_INV07_DBLINK.sql | 10 / 0: 2 transactions observed blocked on the session row lock; 1 SETTLED + 1 INVALID_STATE; settlements=1, acceptances=2 |
| Migration 009 built-in probe | sql/009_public_rules_today.sql | PROBE OK (P1-P7); n8n_runtime has 16 api functions |
| Mandate compliance audit | tests/sql/Q01_mandate_compliance_audit.sql | final: settlements=16, violations=0 (before cleanup) |
| Live LLM demos A, B3, C2 (single observations, partly scripted) | docs/DEMOS.md, bench.results (3 OBSERVED rows) | recorded, not pass/fail |
Limitations: see docs/BENCHMARK_REPORT.md section 4 and PROJECT_HANDOFF.md section 6.
