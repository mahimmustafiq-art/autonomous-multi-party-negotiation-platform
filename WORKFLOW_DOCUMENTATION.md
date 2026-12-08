# Workflow Documentation

Diagrams are generated from the workflow JSON; node names below are the real node names. Public copies: `workflows/*.public.json` (see [WORKFLOW_VERSION_CLASSIFICATION.md](WORKFLOW_VERSION_CLASSIFICATION.md)).

![Call graph](diagrams/png/workflow_call_graph.png)

## 1. WF_Negotiation_Orchestrator (32 nodes, 41 connections)

![Orchestrator](diagrams/png/wf_negotiation_orchestrator.png)

[mmd](diagrams/mmd/wf_negotiation_orchestrator.mmd) · [svg](diagrams/svg/wf_negotiation_orchestrator.svg) (grouping boxes are a readability aid; all edges come from the JSON)

| Phase | Nodes | Behaviour |
|---|---|---|
| Entry | `Webhook`, `Manual Trigger (Demo A)`, `DB register demo parties`, `Build Demo A Body`, `Validate Input` | Two entry points converge on `Validate Input` |
| Setup | `DB create_session`, `Init Loop` | Error output of `DB create_session` goes to `Error Result` |
| Loop control | `Loop Guard`, `Stop?`, `DB next_turn`, `Continue?` | `Loop Guard` increments the iteration; `Stop?` is true only for `LOOP_CAP`. `Continue?` is true when `api.next_turn` returns `CONTINUE` |
| ACTIVE turn | `DB get_agent_view` -> `Call Party Agent` -> `Prepare Submit` -> `DB submit_action` -> `DB record_agent_call` -> `DB evaluate_progress` -> `Loop Guard` | `DB get_agent_view` fetches the view and the active prompt config for the role chosen by the database |
| Arbitration | `DB arbitration_step` -> `Is PROPOSE?` / `Is VOTE?` | PROPOSE: `DB get_arbiter_view` -> `Call Arbiter` -> `Prepare Arbiter Submit` -> `DB submit_arbiter_proposal` -> `Loop Guard`. VOTE: `DB get_arbitration_view` -> `Call Party Agent (Vote)` -> `Prepare Vote Submit` -> `DB submit_arbitration_response` -> `DB record_agent_call` -> `DB evaluate_progress` -> `Loop Guard` |
| Finish | `DB get_session_result` -> `Respond` | Reached from `Stop?` (true), or from `Is VOTE?` (false) when `arbitration_step` returned STOP |
| Errors | `Error Result` -> `Respond Error` (HTTP 500) | Fed by the error outputs of `DB create_session`, `Call Party Agent`, `DB submit_action`, `Call Arbiter`, `DB submit_arbiter_proposal`, `Call Party Agent (Vote)`, `DB submit_arbitration_response` |

Notes grounded in the JSON:

* `Continue?` false is also the path for terminal sessions (SETTLED, FAILED_NO_DEAL, CANCELLED) and HUMAN_REVIEW. `api.arbitration_step` returns `STOP` for any state other than ARBITRATION, so those sessions fall through `Is PROPOSE?` (false) and `Is VOTE?` (false) to `DB get_session_result`.
* The orchestrator does not inspect whether `submit_action` accepted the action; a rejection is recorded by the database and shown to the agent next turn as `last_rejection`.
* `DB record_agent_call` writes allow-listed metadata (provider, model, latency, tokens, attempts, outcome, valid_output) as an `AGENT_CALL` audit event. Arbiter calls write their own `AGENT_CALL` inside `api.submit_arbiter_proposal`.
* `DB evaluate_progress` after a vote returns `NOT_ACTIVE` harmlessly because the session is in ARBITRATION or already settled.
* Retry settings: `DB submit_action`, `DB submit_arbiter_proposal`, `DB submit_arbitration_response`: 3 tries, 1000 ms.

## 2. WF_Party_Agent (7 nodes, 7 connections)

![Party agent](diagrams/png/wf_party_agent.png)

[mmd](diagrams/mmd/wf_party_agent.mmd) · [svg](diagrams/svg/wf_party_agent.svg)

| Node | Behaviour |
|---|---|
| `Execute Workflow Trigger` | One input field, `payload` (string) |
| `Prepare Prompt` | Parses payload; verifies `view`, `cfg`, `role`, and `view.your_role == role` (otherwise a fatal `BAD_INPUT`). Computes **hints**: `current_offer_available_to_accept`, `current_offer_within_my_mandate`, violation codes, `rounds_remaining`. Builds the Groq body: model and temperature from `cfg`, `max_completion_tokens` 2000, `reasoning_effort` low, system prompt = `cfg.system_prompt`, user message = JSON of role, session, own mandate, public rules, current offer, history, allowed actions, last rejection, hints; `response_format` strict JSON schema `negotiation_action` |
| `Groq Chat` | HTTP POST, header auth, 90 s timeout, 3 tries with 2 s wait, `onError: continueRegularOutput` |
| `Validate Action` | Parses JSON; rejects unknown keys, actions not in `allowed_actions`, malformed terms; for OFFER checks the agent's own mandate; for ACCEPT copies `accept_offer_id` and `accept_terms_hash` from the current offer (the model does not supply them) and checks the own mandate; truncates message to 280 and rationale to 500 characters |
| `Valid or Last Attempt?` | true when valid, or attempt >= 2, or fatal |
| `Add Feedback` | On invalid output appends the validator `problems` as a user message and loops back to `Groq Chat` (one retry) |
| `Final Output` | Returns `{ action, meta{provider, model, latency_ms, tokens, attempts, valid_output}, problems }`; if no valid candidate exists the action is `INVALID_AGENT_OUTPUT`, which the database rejects |

The same workflow serves ordinary turns and arbitration votes; in vote mode the view's `allowed_actions` are only `ACCEPT` / `REJECT`.

## 3. WF_Arbiter (7 nodes, 7 connections)

![Arbiter](diagrams/png/wf_arbiter.png)

[mmd](diagrams/mmd/wf_arbiter.mmd) · [svg](diagrams/svg/wf_arbiter.svg)

Same node pattern as the Party Agent with these differences: input is the arbiter view and `cfg` from `api.get_arbiter_config()`; the user message contains session, public rules, history, last feedback, allowed actions and an untrusted-text notice, **no mandate**; schema `arbiter_proposal` with `action` in `PROPOSE` / `ESCALATE_HUMAN`; message is truncated to 200 and rationale to 300 characters; no local mandate check is possible (it has no mandate), so validation is structural only. The database performs the mandate validation.
