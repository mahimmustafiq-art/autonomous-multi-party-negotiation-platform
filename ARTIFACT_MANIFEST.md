# ARTIFACT MANIFEST (final, end of Chat 6, 2026-11-01)
Scale: DESIGNED < GENERATED < IMPORTED < CONFIGURED < EXECUTED < TESTED < VERIFIED. Claude never executed SQL or n8n; all evidence is user-run.

| File | Purpose | Status | Evidence |
|---|---|---|---|
| ARCHITECTURE.md, DATABASE_DESIGN_AND_ROADMAP.md, FOUNDATION_TEST_PLAN.md | design | GENERATED | n/a |
| docs/architecture.png, docs/architecture.jpg | architecture diagram (replaces unchecked .mermaid) | GENERATED (visually inspected by Claude; user asked for images) | n/a |
| 000 (one-time reset), 001-005 *.sql | core schema, roles, enforcement, settlement, audit | TESTED | 372/0 |
| 006_progress_and_view.sql, 006b_seed_agent_configs.sql | progress, view, flags, configs | TESTED | T07 215/0 |
| 007_arbitration_human_review.sql | arbitration, votes, human review | TESTED | T08 222/0; 16 api functions |
| 008_bench_schema.sql | bench tables + seeds | EXECUTED | 15 scenarios, 3 observations |
| 009_public_rules_today.sql | agent view + earliest_valid_delivery_date | EXECUTED | probe OK P1-P7, 16 n8n functions |
| bench/BENCH_RUN_DETERMINISTIC.sql, bench/report.sql | deterministic benchmark S01-S15 | TESTED | 121/0, 15/15 |
| bench/RACE_INV07_DBLINK.sql | INV-07 true concurrent race (dblink) | VERIFIED | 10/0, 2 tx blocked on lock, 1 SETTLED + 1 INVALID_STATE |
| bench/RACE_INV07_DBLINK_READY.sql | local copy with credentials | DELETE (contains a password; not for the repo) | n/a |
| T00_helpers, T01-T06, cleanup.sql | Chat 2 tests | TESTED | 372/0; T06 53/0 |
| T07, T08 | Chat 3/4 tests | TESTED | 215/0, 222/0 |
| tests/sql/T09_demoC_manipulation.sql | Demo C(a), re-saved | TESTED | 31/0 (Chat 6) |
| tests/RUN_ORDER.md | run order (replaces RUN_ALL_TESTS) | GENERATED | n/a |
| Q01_mandate_compliance_audit.sql | compliance query | EXECUTED | final before cleanup: settlements=16, violations=0 |
| FINAL_CLEANUP_AND_Q01.sql | final cleanup of demo/race tags | EXECUTED | demo/race sessions deleted; T06 cleaned separately |
| workflows/WF_Party_Agent.json, WF_Arbiter.json | Buyer/Seller and Arbiter sub-workflows (current exports) | EXECUTED live earlier (Demos A, B3, C2) | file copies; not re-imported in Chat 6 |
| workflows/WF_Negotiation_Orchestrator.json | orchestrator, Demo A manual path restored (Resume Session node removed) | GENERATED (structure checked by Claude: 32 nodes, no broken connections); NOT re-imported or re-run | previous version EXECUTED live |
| prompts/buyer.md, prompts/seller.md | agent prompts (extracted from 006b, source of truth is the DB row) | GENERATED | n/a |
| README.md, docs/DEMOS.md, docs/BENCHMARK_REPORT.md | final docs | GENERATED | numbers from user evidence |
| PROJECT_HANDOFF.md | handoff | GENERATED | n/a |
| tests/adversarial_messages.json, docs/architecture.mermaid | | NOT in Project (superseded / optional) | |
