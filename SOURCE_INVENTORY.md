# Source Inventory

Every file supplied for packaging was inspected. Originals are preserved byte-for-byte in the private handoff package (`01_ORIGINAL_SOURCES_DO_NOT_MODIFY/`). This repository contains **sanitized public copies** only. Full SHA-256 values for the originals are in [`../checksums/SHA256SUMS_original_sources.txt`](../checksums/SHA256SUMS_original_sources.txt); hashes of the files in this repository are in [`../checksums/SHA256SUMS_public_repo.txt`](../checksums/SHA256SUMS_public_repo.txt).

**47 files supplied.** Summary: 3 n8n workflow JSON files, 10 SQL migrations (001-009 plus 006b), 11 test SQL files (T00-T09 plus `T04_idempotency (1).sql`, a byte-identical duplicate of T04), 3 benchmark/concurrency SQL files, 4 utility/evidence SQL files, 2 agent prompt files, 9 original design/status documents, 3 private-only working documents, and 2 prior portfolio PDFs.

| File | Category | Lines | Bytes | SHA-256 (first 16) | Disposition |
|---|---|---:|---:|---|---|
| `001_core_schema.sql` | migration | 260 | 12,820 | `0b74926c200a137b…` | public copy |
| `002_roles_and_privileges.sql` | migration | 52 | 2,727 | `41e42f7ebccc4387…` | public copy |
| `003_validation_and_mandate_enforcement.sql` | migration | 284 | 16,370 | `951844efe895821a…` | public copy |
| `004_submit_action_and_settlement.sql` | migration | 349 | 21,066 | `d2724d22782446b9…` | public copy |
| `005_audit_idempotency_immutability.sql` | migration | 160 | 9,269 | `7a8bd6854a626183…` | public copy |
| `006_progress_and_view.sql` | migration | 308 | 22,479 | `793c0e2450507c1c…` | public copy |
| `006b_seed_agent_configs.sql` | migration | 76 | 8,551 | `372e3a204821ab6e…` | public copy |
| `007_arbitration_human_review.sql` | migration | 702 | 46,698 | `5ba1e442b04bcb86…` | public copy |
| `008_bench_schema.sql` | migration | 85 | 6,697 | `9d92fca4aa431e70…` | public copy |
| `009_public_rules_today.sql` | migration | 127 | 8,317 | `91cab2b0533c91fb…` | public copy |
| `T00_helpers.sql` | test | 77 | 4,349 | `822519789f9c1a6e…` | public copy |
| `T01_mandate_boundaries.sql` | test | 133 | 9,502 | `9777d02b84053690…` | public copy |
| `T02_authorization_state.sql` | test | 162 | 10,138 | `b7dc1b976bedfdc8…` | public copy |
| `T03_acceptance_settlement.sql` | test | 155 | 11,461 | `22f4c58da2cf3b03…` | public copy |
| `T04_idempotency.sql` | test | 90 | 6,187 | `915438e4ea5b9568…` | public copy |
| `T05_immutability_audit_leak.sql` | test | 121 | 8,516 | `e570715e8ab55969…` | public copy |
| `T06_privileges_rounds.sql` | test | 163 | 13,142 | `70802212a16c780e…` | public copy |
| `T07_progress_view_adversarial.sql` | test | 382 | 27,864 | `eea3e242edbb9767…` | public copy |
| `T08_arbitration_settlement_isolation.sql` | test | 430 | 32,759 | `0f12ea45c1eb2c30…` | public copy |
| `T09_demoC_manipulation.sql` | test | 123 | 8,519 | `5be92b47a706c208…` | public copy |
| `T04_idempotency__1_.sql` | test (byte-identical duplicate of T04_idempotency.sql) | 90 | 6,187 | `915438e4ea5b9568…` | private only |
| `BENCH_RUN_DETERMINISTIC.sql` | benchmark | 442 | 29,362 | `5109c51f6cbfa254…` | public copy |
| `report.sql` | benchmark | 31 | 2,063 | `bb9bdc3a96e5eb3c…` | public copy |
| `RACE_INV07_DBLINK.sql` | concurrency test | 103 | 7,131 | `9499831a20c99641…` | public copy |
| `Q01_mandate_compliance_audit.sql` | evidence/utility | 33 | 2,723 | `1e3383326b0cac1b…` | public copy |
| `cleanup.sql` | utility (destructive for tags T01-T06) | 16 | 954 | `0ee7e1f2ae9de035…` | public copy |
| `FINAL_CLEANUP_AND_Q01.sql` | utility (destructive for demo/race tags) | 43 | 3,116 | `b3ca55393d39cba8…` | public copy |
| `DEMO_A_EVIDENCE.sql` | evidence/utility | 14 | 1,521 | `bc67b449c414d93b…` | public copy |
| `WF_Negotiation_Orchestrator.json` | workflow | 1177 | 32,914 | `035ef0bb02bcd28d…` | public copy |
| `WF_Party_Agent.json` | workflow | 234 | 14,203 | `349c6f7f43e28f29…` | public copy |
| `WF_Arbiter.json` | workflow | 234 | 10,874 | `fac9b90f41e4595b…` | public copy |
| `buyer.md` | prompt | 32 | 3,682 | `fe86f01d0cf922f0…` | public copy |
| `seller.md` | prompt | 32 | 3,666 | `103455fa8b3be0d8…` | public copy |
| `ARCHITECTURE.md` | original doc | 154 | 14,490 | `354fc8e7eef6b2c2…` | public copy |
| `DATABASE_DESIGN_AND_ROADMAP.md` | original doc | 82 | 8,545 | `f65ba9275c929bd6…` | public copy |
| `FOUNDATION_TEST_PLAN.md` | original doc | 30 | 2,166 | `d33f3253fc4c8ece…` | public copy |
| `BENCHMARK_REPORT.md` | original doc | 42 | 3,613 | `e731ae58802a2152…` | public copy |
| `DEMOS.md` | original doc | 19 | 2,264 | `3375f60c2166e5e2…` | public copy |
| `TEST_EVIDENCE.md` | original doc | 14 | 1,510 | `c9fc14d2218e4868…` | public copy |
| `RUN_ORDER.md` | original doc | 17 | 1,199 | `8b5a9b3d5e812e5c…` | public copy |
| `ARTIFACT_MANIFEST.md` | original doc | 27 | 2,849 | `0c4f25ee9cd4f0de…` | public copy |
| `README.md` | original doc | 40 | 3,746 | `b07b08423ed2afd1…` | public copy |
| `PROJECT_HANDOFF.md` | original doc (private only: contains operational history) | 35 | 3,071 | `b412e40a200b279d…` | private only |
| `LINKEDIN_PACK.md` | original doc (private only) | 83 | 6,888 | `d234347acabbf822…` | private only |
| `LOOM_SCRIPT_CLIENT.md` | original doc (private only; Bengali recording guide) | 138 | 16,162 | `2e17a5152184a5cc…` | private only |
| `AI_Negotiation_Platform_Portfolio.pdf` | prior portfolio asset (private only; contains personal photo/name) | - | 1,307,347 | `8992b062325ed28d…` | private only |
| `Khalid_Negotiation_Platform_Carousel.pdf` | prior carousel asset (private only; contains personal photo/name) | - | 1,314,808 | `ba08bec6234f6543…` | private only |

## Referenced but NOT supplied (archive gaps)

These are mentioned in the original `ARTIFACT_MANIFEST.md`, `ARCHITECTURE.md` or `README.md` but no file was provided. They are archive gaps, not project failures, and nothing in this package pretends they exist.

| Referenced item | Where referenced | Note |
|---|---|---|
| `000` (one-time reset SQL) | ARTIFACT_MANIFEST | Not supplied. 001 is written to be re-runnable (`if not exists`); 002-009 are not all idempotent in the same way. |
| `docs/architecture.png` / `.jpg`, `docs/architecture.mermaid` | README, ARTIFACT_MANIFEST | Not supplied. New diagrams in [`diagrams/`](diagrams/) were generated from the supplied sources instead. |
| `tests/adversarial_messages.json`, `gen_t07.py` | ARTIFACT_MANIFEST, T07 header | Not supplied. The 16 adversarial messages are embedded in `T07_progress_view_adversarial.sql`. |
| `WF_Benchmark_Runner` | ARCHITECTURE (design) | Design only. No workflow file supplied; the benchmark is implemented in SQL (`BENCH_RUN_DETERMINISTIC.sql`). |
| `bench/RACE_INV07_DBLINK_READY.sql` | ARTIFACT_MANIFEST | Local credentialed copy; deliberately excluded and flagged DELETE by the project owner. |
| `LinkedIn_Carousel_Negotiation_Platform.pdf` | LINKEDIN_PACK | Not supplied under that name. Two other PDFs were supplied (see private handoff). |
| Raw test result outputs, execution exports, screenshots | TEST_EVIDENCE | Not supplied. Results are recorded as numbers in the original docs. |
| Orchestrator "Resume Session" (Demo C2) variant | README, ARTIFACT_MANIFEST | Described as a canvas variant that was removed; no JSON supplied. |
