# System Architecture

![Master architecture](diagrams/png/master_architecture.png)

Diagram sources: [mmd](diagrams/mmd/master_architecture.mmd) · [svg](diagrams/svg/master_architecture.svg). See also [MASTER_ARCHITECTURE_DIAGRAM.md](MASTER_ARCHITECTURE_DIAGRAM.md) and [DIAGRAM_INDEX.md](DIAGRAM_INDEX.md).

## Principle

**The language models talk; PostgreSQL decides what is binding.** Every offer, acceptance, rejection, escalation and settlement is validated and recorded by `api.*` SQL functions. n8n orchestrates and calls the LLM; it never decides whether an action is valid.

## Components (verified against the supplied sources)

| Component | Implementation | Responsibility |
|---|---|---|
| Caller | Any HTTP client (or n8n Manual Trigger for Demo A) | Supplies session parameters and **both mandates** (trusted input; mandates never come from an LLM) |
| `WF_Negotiation_Orchestrator` | n8n, 32 nodes | Webhook entry, input validation, bounded loop, routing to the right DB function or sub-workflow, request-id generation, response |
| `WF_Party_Agent` | n8n, 7 nodes | Builds the prompt for a BUYER or SELLER turn (or an arbitration vote), calls Groq, validates the JSON, one retry with feedback |
| `WF_Arbiter` | n8n, 7 nodes | Same pattern for the neutral Arbiter; sees public data only |
| Groq | `POST https://api.groq.com/openai/v1/chat/completions`, model from DB config (`openai/gpt-oss-120b`) | Produces a proposed action as strict JSON. Treated as **untrusted** |
| PostgreSQL (Supabase) | schemas `core`, `private`, `api`, `bench` | Authoritative state, mandate enforcement, settlement, audit, idempotency |

## Trust boundaries

| Zone | Trust | Can reach |
|---|---|---|
| Business caller | Authenticated by webhook header secret | Orchestrator webhook only |
| n8n workflows | Semi-trusted code | `api.*` through role `n8n_runtime` (16 functions, no table privileges) |
| Groq output | **Untrusted** | Nothing directly; only through n8n validation and then `api.submit_action` / `submit_arbiter_proposal` / `submit_arbitration_response` |
| Counterparty `message` text | **Untrusted** | Shown to the other agent only inside a field marked `trust = UNTRUSTED_COUNTERPARTY_TEXT`, sanitized, flagged, and withheld when it looks like injection or authorization override |
| `api` / `private` / `core` | Trusted enforcement | not callable directly by agents |

## Key architectural decisions (from the project design, confirmed against code)

1. All binding logic is in `SECURITY DEFINER` functions with `search_path = ''`.
2. LLM calls have **no tools and no database access**; the orchestrator feeds each agent its own view from `api.get_agent_view`.
3. `n8n_runtime` has `EXECUTE` on 16 `api` functions only; `api.resolve_human_review` and `api.cleanup_synthetic_data` are admin-only.
4. Mandates are per session and per party, created only by `api.create_session`.
5. Money is integer minor units; five negotiable terms only.
6. Every mutating function takes the session row lock first (`select ... for update`, "rule L1").
7. The database, not n8n, is the loop authority (`api.next_turn`, `api.evaluate_progress`, `api.arbitration_step`). The n8n loop has only a safety cap.

## Differences between the original design document and the implementation

The original `ARCHITECTURE.md` (kept in [historical/](historical/ARCHITECTURE_original_design.md)) was written before implementation. The supplied code differs in these places; this documentation follows the code.

| Design document | Implementation |
|---|---|
| n8n loop capped at `max_rounds + 2` | `Validate Input` sets `max_iter = 4 * max_rounds + 16` (arbitration needs extra iterations) |
| Settlement as `api.settle_session` | `core.settle_session` (internal, never granted) |
| Arbiter proposal becomes binding "through the normal submit_action path" | Parties vote through the separate `api.submit_arbitration_response`; acceptances are written only when both vote ACCEPT |
| Arbiter model/prompt in `core.agent_configs` (D11) | BUYER/SELLER configs are in `core.agent_configs`; the Arbiter prompt, model and temperature are **constants inside `api.get_arbiter_config()`** (007) |
| `WF_Benchmark_Runner` workflow | Not implemented as a workflow; benchmark is SQL |
