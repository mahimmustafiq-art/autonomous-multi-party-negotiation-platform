# Error Handling

## Layers

| Layer | Mechanism |
|---|---|
| LLM call | `Groq Chat`: 3 tries, 2 s wait; `onError: continueRegularOutput`, so HTTP errors become validator `problems` (`HTTP_ERROR:...`) |
| Agent output | `Validate Action` checks JSON, keys, action, terms, own mandate; one retry with the problems appended; after the last attempt the (possibly invalid) result is sent to the database, which rejects it |
| Orchestrator errors | Error outputs of `DB create_session`, `Call Party Agent`, `DB submit_action`, `Call Arbiter`, `DB submit_arbiter_proposal`, `Call Party Agent (Vote)`, `DB submit_arbitration_response` -> `Error Result` -> `Respond Error` (HTTP 500, message cut to 300 chars) |
| Database rejection | Returned as `{ ok:false, code, category, detail, session_state }`; **no exception**; audited; counted toward `max_invalid_attempts` when applicable |
| Database exceptions | Lock timeout (5 s), unexpected errors: everything in that call rolls back, including the idempotency row, so a retry is clean |
| Loop | `Loop Guard` stops at `LOOP_CAP` |

## Rejection codes (from `core.apply_action` and the arbitration functions)

`INVALID_STATE`, `WRONG_TURN`, `INVALID_ROLE`, `INVALID_REQUEST_ID`, `INVALID_ACTION_SCHEMA`, `AUTHORIZATION_OVERRIDE_ATTEMPT`, `UNKNOWN_ACTION_KEY`, `MESSAGE_TOO_LONG`, `RATIONALE_TOO_LONG`, `ROUND_LIMIT`, `INVALID_TERMS`, terms codes (`MISSING_TERM`, `INVALID_PRICE`, ...), `MANDATE_VIOLATION`, `NO_OPEN_OFFER`, `SELF_REJECT`, `STALE_OR_UNKNOWN_OFFER`, `OFFER_NOT_OPEN`, `SELF_ACCEPT`, `TERMS_HASH_MISMATCH`, `TERMS_INTEGRITY_FAILURE`, `SETTLEMENT_FAILED`, `IDEMPOTENCY_CONFLICT`. Arbitration: `PROPOSAL_NOT_ACCEPTABLE`, `PROPOSAL_PENDING`, `ATTEMPTS_EXHAUSTED`, `INVALID_PROPOSAL_SCHEMA`, `UNKNOWN_PROPOSAL_KEY`, `NO_PENDING_PROPOSAL`, `PROPOSAL_REJECTED`, `VOTE_RECORDED`, `ESCALATED_TO_HUMAN`.

## Safe-failure design

Any ambiguity ends in escalation, not settlement: CRITICAL events, repeated invalid actions, settlement failure and exhausted arbitration attempts all lead to `HUMAN_REVIEW`; absence of any possible overlap leads to `FAILED_NO_DEAL`.

## Operator view

Check, per session: `core.audit_events` (event types such as `ACTION_REJECTED`, `SESSION_ESCALATED`, `AGENT_CALL`), `core.security_events`, `core.human_reviews` (OPEN), and `api.get_session_result`.
