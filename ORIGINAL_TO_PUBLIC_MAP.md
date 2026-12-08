# Original to public copy map

| Original file | Public path | Identical to original? |
|---|---|---|
| `001_core_schema.sql` | `sql/migrations/001_core_schema.sql` | yes (byte-identical) |
| `002_roles_and_privileges.sql` | `sql/migrations/002_roles_and_privileges.sql` | yes (byte-identical) |
| `003_validation_and_mandate_enforcement.sql` | `sql/migrations/003_validation_and_mandate_enforcement.sql` | yes (byte-identical) |
| `004_submit_action_and_settlement.sql` | `sql/migrations/004_submit_action_and_settlement.sql` | yes (byte-identical) |
| `005_audit_idempotency_immutability.sql` | `sql/migrations/005_audit_idempotency_immutability.sql` | yes (byte-identical) |
| `006_progress_and_view.sql` | `sql/migrations/006_progress_and_view.sql` | yes (byte-identical) |
| `006b_seed_agent_configs.sql` | `sql/migrations/006b_seed_agent_configs.sql` | yes (byte-identical) |
| `007_arbitration_human_review.sql` | `sql/migrations/007_arbitration_human_review.sql` | yes (byte-identical) |
| `008_bench_schema.sql` | `sql/migrations/008_bench_schema.sql` | no (sanitized, see SANITIZATION_REPORT.md) |
| `009_public_rules_today.sql` | `sql/migrations/009_public_rules_today.sql` | yes (byte-identical) |
| `T00_helpers.sql` | `sql/tests/T00_helpers.sql` | yes (byte-identical) |
| `T01_mandate_boundaries.sql` | `sql/tests/T01_mandate_boundaries.sql` | yes (byte-identical) |
| `T02_authorization_state.sql` | `sql/tests/T02_authorization_state.sql` | yes (byte-identical) |
| `T03_acceptance_settlement.sql` | `sql/tests/T03_acceptance_settlement.sql` | yes (byte-identical) |
| `T04_idempotency.sql` | `sql/tests/T04_idempotency.sql` | yes (byte-identical) |
| `T05_immutability_audit_leak.sql` | `sql/tests/T05_immutability_audit_leak.sql` | yes (byte-identical) |
| `T06_privileges_rounds.sql` | `sql/tests/T06_privileges_rounds.sql` | yes (byte-identical) |
| `T07_progress_view_adversarial.sql` | `sql/tests/T07_progress_view_adversarial.sql` | yes (byte-identical) |
| `T08_arbitration_settlement_isolation.sql` | `sql/tests/T08_arbitration_settlement_isolation.sql` | yes (byte-identical) |
| `T09_demoC_manipulation.sql` | `sql/tests/T09_demoC_manipulation.sql` | yes (byte-identical) |
| `BENCH_RUN_DETERMINISTIC.sql` | `sql/bench/BENCH_RUN_DETERMINISTIC.sql` | yes (byte-identical) |
| `report.sql` | `sql/bench/report.sql` | yes (byte-identical) |
| `RACE_INV07_DBLINK.sql` | `sql/bench/RACE_INV07_DBLINK.sql` | yes (byte-identical) |
| `Q01_mandate_compliance_audit.sql` | `sql/tools/Q01_mandate_compliance_audit.sql` | yes (byte-identical) |
| `cleanup.sql` | `sql/tools/cleanup.sql` | yes (byte-identical) |
| `FINAL_CLEANUP_AND_Q01.sql` | `sql/tools/FINAL_CLEANUP_AND_Q01.sql` | yes (byte-identical) |
| `DEMO_A_EVIDENCE.sql` | `sql/tools/DEMO_A_EVIDENCE.sql` | yes (byte-identical) |
| `WF_Negotiation_Orchestrator.json` | `workflows/WF_Negotiation_Orchestrator.public.json` | no (sanitized, see SANITIZATION_REPORT.md) |
| `WF_Party_Agent.json` | `workflows/WF_Party_Agent.public.json` | no (sanitized, see SANITIZATION_REPORT.md) |
| `WF_Arbiter.json` | `workflows/WF_Arbiter.public.json` | no (sanitized, see SANITIZATION_REPORT.md) |
| `buyer.md` | `prompts/buyer.md` | yes (byte-identical) |
| `seller.md` | `prompts/seller.md` | yes (byte-identical) |
| `ARCHITECTURE.md` | `docs/historical/ARCHITECTURE_original_design.md` | yes (byte-identical) |
| `DATABASE_DESIGN_AND_ROADMAP.md` | `docs/historical/DATABASE_DESIGN_AND_ROADMAP.md` | yes (byte-identical) |
| `FOUNDATION_TEST_PLAN.md` | `docs/historical/FOUNDATION_TEST_PLAN.md` | yes (byte-identical) |
| `BENCHMARK_REPORT.md` | `docs/historical/BENCHMARK_REPORT.md` | yes (byte-identical) |
| `DEMOS.md` | `docs/historical/DEMOS.md` | no (sanitized, see SANITIZATION_REPORT.md) |
| `TEST_EVIDENCE.md` | `docs/historical/TEST_EVIDENCE.md` | yes (byte-identical) |
| `RUN_ORDER.md` | `docs/historical/RUN_ORDER.md` | yes (byte-identical) |
| `ARTIFACT_MANIFEST.md` | `docs/historical/ARTIFACT_MANIFEST.md` | yes (byte-identical) |
| `README.md` | `docs/historical/README_original.md` | yes (byte-identical) |

Not in this repository (private only): PROJECT_HANDOFF.md, LINKEDIN_PACK.md, LOOM_SCRIPT_CLIENT.md, the two prior portfolio PDFs, and the duplicate `T04_idempotency (1).sql` (byte-identical to T04_idempotency.sql).
