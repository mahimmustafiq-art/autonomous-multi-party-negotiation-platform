# Configuration Guide

## Session options (`options` in the request)

| Key | Default | Range | Meaning |
|---|---|---|---|
| `max_rounds` | 10 | 1-50 | Maximum offers before escalation |
| `max_invalid_attempts` | 2 | 1-10 | Consecutive invalid actions before `HUMAN_REVIEW` |
| `min_progress_bps` | 100 | 0-10000 | Minimum price-gap shrink over 3 rounds (checked from round 5) |
| `first_turn_role` | BUYER | BUYER / SELLER | Who opens |
| `test_tag` | null | text | Tag for cleanup |
| `is_synthetic` | true | boolean | Cleanup only deletes synthetic sessions |

## Agent configuration (database)

* BUYER and SELLER: rows in `core.agent_configs` (`role`, `version`, `system_prompt`, `provider` = groq, `model`, `temperature`, `active`). `api.get_agent_config` returns the active row with the highest version. Seeded by `006b` (model `openai/gpt-oss-120b`, temperature 0.3).
* To change a prompt or model: **insert a new version** and set the old row `active = false`. Keep `prompts/*.md` in sync (the `.md` files are the readable source; the database row is what runs).
* ARBITER: configuration is **hard-coded in `api.get_arbiter_config()`** (model `openai/gpt-oss-120b`, temperature 0.2, prompt text). To change it, replace that function.

## n8n workflow constants (edit in the nodes)

| Where | Setting |
|---|---|
| `Validate Input` | `max_iter = 4 * max_rounds + 16` loop safety cap; allowed `max_rounds` 1-50 |
| `Build Demo A Body` | Demo mandates and `DEMO_A` tag |
| `Prepare Prompt` (agents) | `max_completion_tokens` 2000, `reasoning_effort` low, JSON schema |
| `Groq Chat` | 90 s timeout, 3 tries, 2 s wait |
| `Valid or Last Attempt?` | `attempt >= 2` (one corrective retry) |
| Postgres submit nodes | 3 tries, 1 s wait |

## Role and database settings

`n8n_runtime`: `statement_timeout` 30 s, `idle_in_transaction_session_timeout` 30 s; submit/cancel/progress functions use `lock_timeout` 5 s.

## Model availability

The model name is configuration, not code. The project verified `openai/gpt-oss-120b` against Groq documentation on 2026-10-20 (per `006b` header). Model availability changes; re-verify before deploying.
