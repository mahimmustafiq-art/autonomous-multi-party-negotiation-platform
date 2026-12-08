# Negotiation Engine

## Terms

Five negotiable terms: `price_per_unit_minor` (integer 1-1,000,000,000), `quantity` (integer 1-1,000,000,000), `delivery_date` (`YYYY-MM-DD`, not before the session creation date in UTC), `payment_terms_days` (0, 15, 30, 45, 60), `quality_grade` (A, B, C). Unknown keys, missing keys, wrong types and malformed dates are rejected by `core.validate_terms` with generic codes (`UNKNOWN_TERM_KEY`, `MISSING_TERM`, `INVALID_PRICE`, `INVALID_QUANTITY`, `INVALID_PAYMENT_TERMS`, `INVALID_QUALITY_GRADE`, `INVALID_DELIVERY_DATE`, `TERMS_NOT_OBJECT`). Valid terms are normalised to a canonical JSON string (fixed key order, normalised numbers) and hashed with SHA-256 to `terms_hash`.

## Session lifecycle

![Negotiation lifecycle](diagrams/png/negotiation_lifecycle.png)

[mmd](diagrams/mmd/negotiation_lifecycle.mmd) · [svg](diagrams/svg/negotiation_lifecycle.svg). Allowed transitions come from `core.session_transition_allowed`; labels show which code performs each one. `SETTLED`, `FAILED_NO_DEAL`, `CANCELLED` have no outgoing transitions.

## A turn

1. `api.next_turn` (read-only) says whose turn it is and which actions are allowed (`OFFER` while `round_no < max_rounds`; `ACCEPT`/`REJECT` only when an OPEN offer from the other side exists; `WALK_AWAY` always).
2. `api.get_agent_view(session, role)` assembles the agent's input.
3. The agent returns an action; n8n validates structure and the agent's own mandate.
4. `api.submit_action` validates and applies it (order of checks in [DECISION_MAKING_LOGIC.md](DECISION_MAKING_LOGIC.md)). A valid OFFER supersedes the previous OPEN offer, increments `round_no`, flips the turn and resets `invalid_attempts`. REJECT marks the offer REJECTED and clears `current_offer_id` (at the round limit it escalates). WALK_AWAY ends the session as `FAILED_NO_DEAL`.
5. `api.evaluate_progress` scans new offer messages and classifies progress.

## Progress classification (`api.evaluate_progress`, public data only)

| Class / reason | Rule | Result |
|---|---|---|
| `STUCK` / `REPEATED_OFFER` | a party's latest own offer hash equals its previous own offer hash | escalate to ARBITRATION |
| `OSCILLATING` / `OSCILLATING_OFFERS` | a party's last three own offers are A, B, A | escalate to ARBITRATION |
| `STUCK` / `NO_PROGRESS` | `round_no >= 5` and the public price gap shrank by less than `min_progress_bps` (default 100 bps) over the last 3 rounds | escalate to ARBITRATION |
| `ROUND_LIMIT` | `round_no >= max_rounds`; escalates only when no open offer remains (an open last offer may still be accepted) | ARBITRATION when the last offer is rejected |
| `CONVERGING` | otherwise | continue |

Also: `api.submit_action` itself escalates when an OFFER is attempted at the round limit, and `max_invalid_attempts` (default 2) consecutive invalid actions move the session to `HUMAN_REVIEW`.

## Arbitration

Triggered by escalation to ARBITRATION. `api.arbitration_step` (locks the session):

1. If `core.mandates_overlap` finds that **no** terms could satisfy both mandates (price, quantity range, delivery window including today, payment terms, grades) the session ends `FAILED_NO_DEAL` with reason `NO_MANDATE_OVERLAP`. The Arbiter learns only this one bit.
2. If a proposal is pending, it returns `VOTE` with the next voter (BUYER first, then SELLER).
3. If three attempts are used, it escalates to `HUMAN_REVIEW` (`ARBITRATION_FAILED`).
4. Otherwise it returns `PROPOSE` with the attempt number.

`api.submit_arbiter_proposal` rejects authorization-looking keys (CRITICAL, `HUMAN_REVIEW`), unknown keys, invalid terms, and proposals that violate **either** mandate (`PROPOSAL_NOT_ACCEPTABLE`, a generic code; violation detail goes only to the audit log). A valid proposal is stored as an offer by role `ARBITER` with `round_no = max_rounds + attempt_no`. `ESCALATE_HUMAN` moves the session to `HUMAN_REVIEW`. Three invalid attempts also escalate.

## Human review

`HUMAN_REVIEW` creates a `core.human_reviews` row. The admin-only `api.resolve_human_review(session, outcome, resolution, resolved_by)` accepts `RESUME` (not allowed if any arbitration happened), `NO_DEAL` or `CANCEL`, requires `resolved_by` and a resolution text, and writes `HUMAN_REVIEW_RESOLVED`.
