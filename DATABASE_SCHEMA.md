# Database Schema

Source: `001_core_schema.sql`, `007_arbitration_human_review.sql`, `008_bench_schema.sql`. Four schemas: `core` (negotiation data), `private` (mandates, rationales), `api` (function entry points only, no tables), `bench` (benchmark data). Row-level security is enabled on every `core`, `private` and `bench` table with **no policies** (deny by default). 17 tables in total.

## core

| Table | Key columns and constraints |
|---|---|
| `core.parties` | `id uuid`, `name` (1-200 chars), `kind` default `COMPANY`, `is_synthetic` default true |
| `core.agent_configs` | `role` BUYER/SELLER/ARBITER, `version`, `system_prompt`, `provider` (must be `groq`), `model`, `temperature` 0-2, `active`; unique `(role, version)` |
| `core.negotiation_sessions` | buyer/seller party FKs (must differ), `product_sku`, `unit`, `currency` in USD/EUR/BDT, `state`, `current_turn`, `first_turn_role`, `round_no` (0..max_rounds), `max_rounds` 1-50 (default 10), `max_invalid_attempts` 1-10 (default 2), `min_progress_bps` (default 100), `invalid_attempts`, `current_offer_id` (composite FK to offers), `escalation_reason`, `correlation_id`, `create_request_id` unique, `create_request_hash`, `test_tag`, `is_synthetic`; a check requires `current_turn` when ACTIVE |
| `core.offers` | `session_id`, `round_no`, `proposer_role` BUYER/SELLER/ARBITER, `terms jsonb`, `terms_hash` (64 hex), `message` (<=280), `status` OPEN/SUPERSEDED/REJECTED/ACCEPTED/EXPIRED, `request_id`; unique `(session_id, round_no)`, `(id, session_id)`, `(session_id, proposer_role, request_id)` |
| `core.acceptances` | `session_id`, `offer_id`, `role`, `terms_hash`, `kind` EXPLICIT/IMPLICIT_PROPOSAL; unique `(session_id, role)`; composite FK to offers |
| `core.settlements` | `session_id` **unique**, `offer_id`, copies of sku/unit/currency, `terms`, `terms_hash`, `price_total_minor` (>0), `buyer_check`/`seller_check` (outcomes only) |
| `core.arbitrations` | `session_id`, `reason`, `attempt_no` 1-3, `proposal_offer_id`, `outcome`; 007 adds `request_id`, `request_hash`, `result_code`, `response`; unique `(session_id, attempt_no)`; outcome values after 007: PROPOSED, ACCEPTED, REJECTED, INVALID, ESCALATED_HUMAN |
| `core.arbitration_votes` (007) | `session_id`, `attempt_no`, `role`, `decision` ACCEPT/REJECT, `offer_id`; unique `(session_id, attempt_no, role)`; append-only trigger |
| `core.human_reviews` | `session_id`, `reason`, `status` OPEN/RESOLVED, `resolution`, `resolved_by`, timestamps |
| `core.audit_events` | `bigserial id`, `session_id`, `correlation_id`, `event_type`, `actor_role`, `round_no`, `payload jsonb` |
| `core.security_events` | `session_id`, `severity` LOW/MEDIUM/HIGH/CRITICAL, `event_type`, `actor_role`, `detail jsonb` |
| `core.idempotency_keys` | `session_id`, `role`, `request_id` (1-100), `request_hash`, `response jsonb`; unique `(session_id, role, request_id)` |

## private

| Table | Key columns and constraints |
|---|---|
| `private.mandates` | one row per `(session_id, role)`. BUYER: `max_unit_price_minor`, `latest_delivery_date`, `min_payment_terms_days`. SELLER: `min_unit_price_minor`, `earliest_delivery_date`, `max_payment_terms_days`. Both: `min_quantity`, `max_quantity`, `allowed_grades` (subset of A/B/C). A CHECK enforces that role-specific columns are set and the opposite role's columns are null; payment days must be in 0,15,30,45,60 |
| `private.offer_rationales` | `offer_id`, `session_id`, `rationale` (<=500); never shown to the counterparty |

## bench (008)

| Table | Purpose |
|---|---|
| `bench.scenarios` | S01-S15: title, category, mode (DETERMINISTIC / LLM_OBSERVED / HYBRID), expected outcome, invariants, limitation |
| `bench.runs` | run label (unique), mode, start/finish, pass/fail counts, notes |
| `bench.results` | per-check rows with status PASS / FAIL / OBSERVED |

## Triggers and constraints worth knowing

* `trg_session_state_guard_ins/upd`: enforces the state machine (see [NEGOTIATION_ENGINE.md](NEGOTIATION_ENGINE.md)).
* `trg_immutable` + `trg_no_truncate_*` on settlements, audit_events, security_events, acceptances, idempotency_keys.
* `trg_offers_guard`: only `offers.status` may change; terms, hash, message, role, round and request id are immutable.
* `trg_votes_immutable`: votes are append-only.
* Cleanup bypass only when `app.allow_cleanup = 'on'` **and** `current_user` is `postgres` or `supabase_admin`.

## Observation

`core.arbitrations.outcome` defaults to `'PENDING'` in 001, but the CHECK installed by 007 no longer lists `PENDING`. The 007 code always sets `outcome` explicitly, so the default is never used; it would fail if ever relied on.
