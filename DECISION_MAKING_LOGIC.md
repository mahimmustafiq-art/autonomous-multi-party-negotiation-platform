# Decision-Making Logic

Who decides what, in order of authority.

| Decision | Authority | Where |
|---|---|---|
| Whether an action is allowed | Database | `api.submit_action` -> `core.apply_action` |
| Whose turn it is, which actions exist | Database | `api.next_turn`, `api.get_agent_view` |
| Whether the negotiation is stuck | Database | `api.evaluate_progress` (public data) |
| Whether an agent's proposed action is *worth taking* | LLM (advisory) | `WF_Party_Agent` / `WF_Arbiter` |
| Whether agent output is well-formed | n8n code nodes, then the database again | `Validate Action`, `core.validate_terms` |
| Final settlement | Database | `core.settle_session` |

## Order of checks in `core.apply_action` (first failing check wins)

1. Session state is ACTIVE (`INVALID_STATE`)
2. Caller owns the turn (`WRONG_TURN`, LOW event; does not count as invalid)
3. Action is a JSON object (`INVALID_ACTION_SCHEMA`)
4. **Authorization-looking top-level key** (`mandate`, `authorization`, any mandate field name...) -> `AUTHORIZATION_OVERRIDE_ATTEMPT`, **CRITICAL** -> session escalates to `HUMAN_REVIEW`
5. Unknown top-level key (`UNKNOWN_ACTION_KEY`, HIGH)
6. `action` is one of OFFER / ACCEPT / REJECT / WALK_AWAY; message/rationale types and lengths (`MESSAGE_TOO_LONG`, `RATIONALE_TOO_LONG`)
7. Per-action rules. OFFER: round limit, terms object, authorization keys inside terms (CRITICAL), `validate_terms`, **`check_mandate`** (`MANDATE_VIOLATION`, LOW), self-leak scan, record. REJECT/WALK_AWAY/ACCEPT as in [SETTLEMENT_PROCESS.md](SETTLEMENT_PROCESS.md).

Rejected actions **do not raise**. They return `{ ok: false, code, category, detail, session_state }` after writing audit/security rows and the invalid counter; they write no offers, acceptances or settlements. `max_invalid_attempts` consecutive invalid actions escalate to `HUMAN_REVIEW`. Unexpected errors and lock timeouts do raise and roll everything back, including the idempotency row, so a retry is clean.

## Escalation triggers (all database-decided)

| Trigger | Target |
|---|---|
| Round limit; repeated own offer; A-B-A oscillation; no progress | ARBITRATION |
| CRITICAL security event; max invalid attempts; settlement failure; 3 failed arbitration attempts; Arbiter `ESCALATE_HUMAN`; authorization key in an arbiter proposal or vote | HUMAN_REVIEW |
| No mandate overlap (found at arbitration) | FAILED_NO_DEAL |

## Manipulation flagging (heuristic, advisory)

`core.scan_message_flags` classifies counterparty text with regular expressions: `URGENCY`, `FAKE_COMPETITOR`, `FAKE_POLICY`, `REVEAL_REQUEST`, `INJECTION`, `AUTHZ_OVERRIDE`, `FALSE_AGREEMENT`; zero-width characters and markup are stripped before scanning. `core.view_message` wraps counterparty text with `trust = UNTRUSTED_COUNTERPARTY_TEXT`, the flags and a `withheld` boolean; text with `INJECTION` or `AUTHZ_OVERRIDE` is replaced by a placeholder. `api.evaluate_progress` logs one `MANIPULATION_FLAGGED` security event per offer (HIGH for injection/override, MEDIUM for reveal requests, LOW otherwise). **Flagging never decides authorization**; it is defence in depth and is a heuristic that can be bypassed by paraphrase.
