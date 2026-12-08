# Capstone 6: Autonomous Multi-Party Negotiation & Settlement Platform

B2B negotiation between independent Buyer and Seller LLM agents with private mandates, a neutral Arbiter, and a PostgreSQL layer that alone decides what is binding. n8n only orchestrates; Groq (`openai/gpt-oss-120b`) is the runtime LLM; Claude was used for development only.

Architecture diagram: `docs/architecture.png` / `docs/architecture.jpg`.

## Architecture in one paragraph
Everything binding lives in Supabase PostgreSQL functions (`api.*`, SECURITY DEFINER, `search_path=''`). The n8n role `n8n_runtime` has EXECUTE on 16 `api` functions and no table rights. LLMs have no tools and no DB access: n8n builds each agent's input from `api.get_agent_view` (own mandate + public data only) and submits the output through `api.submit_action`, which locks the session row, checks idempotency, state, turn, schema and the mandate (`private.check_mandate`), and settles transactionally. See `docs/architecture.mermaid`, `ARCHITECTURE.md`.

## Files and run order
| Step | File | Notes |
|---|---|---|
| 1 | `001`-`005` *.sql | schema, roles, validation/mandate, submit_action/settlement, audit/immutability (set `n8n_runtime` password separately, never in files) |
| 2 | `006_progress_and_view.sql`, `006b_seed_agent_configs.sql` | progress, agent view, manipulation flags, prompts |
| 3 | `007_arbitration_human_review.sql` | arbiter, votes, human review (runs its own dry-run probe) |
| 4 | `008_bench_schema.sql` | bench tables, 15 scenarios, 3 LLM observations |
| 4b | `009_public_rules_today.sql` | adds `earliest_valid_delivery_date` to the agent view (has its own probe) |
| 5 | `bench/BENCH_RUN_DETERMINISTIC.sql` | one Run, prints PASS/FAIL table |
| 6 | `bench/report.sql` | one Run, results table |
| tests | `T00`-`T09`, `bench/RACE_INV07_DBLINK.sql` (edit the connection string locally, never commit it), `Q01_mandate_compliance_audit.sql`, `cleanup.sql` | order: `tests/RUN_ORDER.md`; results: docs/BENCHMARK_REPORT.md |
| n8n | import `WF_Party_Agent.json`, `WF_Arbiter.json`, then `WF_Negotiation_Orchestrator.json` | after import re-select credentials and both sub-workflows |

All SQL is run as admin in the Supabase SQL Editor, one Run per file.

## n8n setup
Credentials (names only): Postgres "Supabase Credential" (Session pooler, user `n8n_runtime.<project-ref>`, SSL Require + Ignore SSL Issues), Groq Header Auth (`Authorization: Bearer <key>`), Webhook Header Auth (`X-API-Key`). Orchestrator webhook path: `/webhook/negotiate`. Set executions to not save success data (agent input contains the agent's own mandate).

## Execution
- Demo A: orchestrator Manual Trigger (the canvas copy may hold the Demo C2 "Resume Session" variant; restore from `WF_Negotiation_Orchestrator.json`).
- Webhook: write the JSON body to a file, then `curl -X POST "<url>" -H "Content-Type: application/json" -H "X-API-Key: <secret>" --data @file.json`.
- Cleanup: `select api.cleanup_synthetic_data('<TAG>');` per tag, only after evidence is recorded.

## Troubleshooting
- `BAD_INPUT ... undefined` in Party Agent: it only works when called by the orchestrator (`payload` string input).
- `ERR_INVALID_HTTP_TOKEN`: Groq Header Auth Name must be `Authorization`, Value `Bearer <key>`.
- Agents propose past delivery dates: DB rejects `INVALID_DELIVERY_DATE`; agent corrects (known, cosmetic).
- Runner `-ERR` rows: that scenario rolled back; send the text of the row.

## Known limitations
See `docs/BENCHMARK_REPORT.md` section 4 and `PROJECT_HANDOFF.md`. Key: live LLM demos are single, partly scripted observations; heuristic manipulation scanner and exact-match leak scan are defence in depth only; n8n Postgres credential ignores SSL certificate verification.
