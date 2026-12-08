# SQL Migration Guide

All SQL is run as the admin (`postgres`) role, one Run per file, in the Supabase SQL Editor. Order and dependencies below were derived from the headers and bodies of the supplied files. See [`diagrams/png/sql_migration_order.png`](diagrams/png/sql_migration_order.png).

## Order

| # | File | Purpose | Needs |
|---|---|---|---|
| 1 | `001_core_schema.sql` | Schemas `core`, `private`, `api`, `bench`; 13 core/private tables; session state-machine trigger; RLS enabled (no policies) | - |
| 2 | `002_roles_and_privileges.sql` | Creates role `n8n_runtime` (no password in file); revokes access from PUBLIC/anon/authenticated; role timeouts | 001 |
| 3 | `003_validation_and_mandate_enforcement.sql` | `validate_terms`, canonical JSON + SHA-256 hash, `private.check_mandate`, `register_party`, `create_session`, first `get_agent_view` | 001, 002 (role must exist for grants) |
| 4 | `004_submit_action_and_settlement.sql` | `submit_action`, `apply_action`, `reject_action`, `settle_session`, `cancel_session` | 001-003; calls 005 helpers (late-bound) |
| 5 | `005_audit_idempotency_immutability.sql` | `write_audit`, `log_security_event`, `escalate_session`, `scan_self_leak`, immutability triggers, `cleanup_synthetic_data` v1, privilege sweep | 001-004. **Run 005 before using anything from 003/004** (004 header says so) |
| 6 | `006_progress_and_view.sql` | `next_turn`, `evaluate_progress`, message flag scanner, `get_agent_view` v2, `get_agent_config`, `get_session_result`, `record_agent_call`, privilege sweep | 001-005 |
| 7 | `006b_seed_agent_configs.sql` | Upserts version 1 BUYER and SELLER prompts (identical to `prompts/buyer.md`, `prompts/seller.md`) | 006 |
| 8 | `007_arbitration_human_review.sql` | Arbitration tables/columns, votes, `mandates_overlap`, 6 arbitration functions, admin-only `resolve_human_review`, `cleanup_synthetic_data` v2; single transaction with built-in probe | 001-006, 006b |
| 9 | `008_bench_schema.sql` | `bench.*` tables, 15 scenarios, 3 LLM observations | role `n8n_runtime`; header says 001-007 |
| 10 | `009_public_rules_today.sql` | `get_agent_view` v3: adds `public_rules.earliest_valid_delivery_date`; own probe | 006 (precondition), and 007 (probe calls `get_arbitration_view`) |

Before first use set the runtime password separately (never in a file): `alter role n8n_runtime with password '<your-own-strong-password>';`

## Replaced function versions (last applied wins)

| Function | Versions |
|---|---|
| `api.get_agent_view` | 003 (minimal) -> 006 (flags, `last_rejection`, `public_rules`) -> 009 (+`earliest_valid_delivery_date`) |
| `api.cleanup_synthetic_data` | 005 -> 007 (adds `arbitration_votes`) |

## Privilege sweeps: a re-run hazard

`005` and `006` each end with `revoke all on all functions in schema core, private, api from n8n_runtime` followed by a **fixed grant list**. The 006 list contains 10 functions. Consequently, re-running 005 or 006 *after* 007 removes the 6 arbitration grants. Re-apply section 6 of 007 (the `grant execute` lines) afterwards. `009` re-grants only `get_agent_view`. The expected end state is **16** `api` functions executable by `n8n_runtime`; both 007 and 009 print this count as a check.

## Function inventory (42 functions in core/api/private; counted from `create or replace function` in the supplied files)

| Function | Access | Defined in |
|---|---|---|
| `api.arbitration_step` | granted to `n8n_runtime` | 007 |
| `api.cancel_session` | granted to `n8n_runtime` | 004 |
| `api.cleanup_synthetic_data` | admin only | 005, 007 |
| `api.create_session` | granted to `n8n_runtime` | 003 |
| `api.evaluate_progress` | granted to `n8n_runtime` | 006 |
| `api.get_agent_config` | granted to `n8n_runtime` | 006 |
| `api.get_agent_view` | granted to `n8n_runtime` | 003, 006, 009 |
| `api.get_arbiter_config` | granted to `n8n_runtime` | 007 |
| `api.get_arbiter_view` | granted to `n8n_runtime` | 007 |
| `api.get_arbitration_view` | granted to `n8n_runtime` | 007 |
| `api.get_session_result` | granted to `n8n_runtime` | 006 |
| `api.next_turn` | granted to `n8n_runtime` | 006 |
| `api.record_agent_call` | granted to `n8n_runtime` | 006 |
| `api.register_party` | granted to `n8n_runtime` | 003 |
| `api.resolve_human_review` | admin only | 007 |
| `api.submit_action` | granted to `n8n_runtime` | 004 |
| `api.submit_arbiter_proposal` | granted to `n8n_runtime` | 007 |
| `api.submit_arbitration_response` | granted to `n8n_runtime` | 007 |
| `core.apply_action` | internal (never granted) | 004 |
| `core.authz_key_names` | internal (never granted) | 003 |
| `core.canonical_terms` | internal (never granted) | 003 |
| `core.canonical_terms_hash` | internal (never granted) | 003 |
| `core.cleanup_mode_active` | internal (never granted) | 005 |
| `core.escalate_session` | internal (never granted) | 005 |
| `core.has_authz_key` | internal (never granted) | 007 |
| `core.log_security_event` | internal (never granted) | 005 |
| `core.mandates_overlap` | internal (never granted) | 007 |
| `core.normalize_terms` | internal (never granted) | 003 |
| `core.reject_action` | internal (never granted) | 004 |
| `core.sanitize_counterparty_text` | internal (never granted) | 006 |
| `core.scan_message_flags` | internal (never granted) | 006 |
| `core.scan_self_leak` | internal (never granted) | 005 |
| `core.session_transition_allowed` | internal (never granted) | 001 |
| `core.settle_session` | internal (never granted) | 004 |
| `core.trg_block_mutation` | internal (never granted) | 005 |
| `core.trg_offers_guard` | internal (never granted) | 005 |
| `core.trg_session_state_guard` | internal (never granted) | 001 |
| `core.validate_terms` | internal (never granted) | 003 |
| `core.view_message` | internal (never granted) | 006 |
| `core.votes_immutable` | internal (never granted) | 007 |
| `core.write_audit` | internal (never granted) | 005 |
| `private.check_mandate` | internal (never granted) | 003 |

## Safety properties of the migration scripts

* 007 and 009 each run in one transaction with a rolled-back dry-run probe; any probe failure applies nothing.
* `FINAL_CLEANUP_AND_Q01.sql` and `cleanup.sql` are **destructive** (delete synthetic data by tag). Run only after evidence is recorded.
