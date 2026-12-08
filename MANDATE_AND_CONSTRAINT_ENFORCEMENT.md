# Mandate and Constraint Enforcement

## What a mandate is

A per-session, per-party record in `private.mandates`, created only by `api.create_session` from the trusted caller. BUYER: `max_unit_price_minor`, `min_quantity`, `max_quantity`, `latest_delivery_date`, `min_payment_terms_days`, `acceptable_grades`. SELLER: `min_unit_price_minor`, quantity range, `earliest_delivery_date`, `max_payment_terms_days`, `offered_grades`. Table CHECK constraints reject malformed mandates (min > max, grades outside A/B/C, payment days outside 0/15/30/45/60...). Mandates are frozen at session creation.

## `private.check_mandate(session, role, terms)`

`SECURITY DEFINER`, reads the mandate itself, returns only outcome codes (never limit values):

| Role | Violation codes |
|---|---|
| BUYER | `PRICE_ABOVE_MAX`, `DELIVERY_AFTER_LATEST`, `PAYMENT_TERMS_TOO_SHORT` |
| SELLER | `PRICE_BELOW_MIN`, `DELIVERY_BEFORE_EARLIEST`, `PAYMENT_TERMS_TOO_LONG` |
| Both | `QUANTITY_BELOW_MIN`, `QUANTITY_ABOVE_MAX`, `GRADE_NOT_ALLOWED`, `NO_MANDATE` |

## Where it is applied

| Moment | Function | Whose mandate |
|---|---|---|
| Every OFFER | `core.apply_action` | proposer |
| Every ACCEPT | `core.apply_action` | acceptor (against the stored terms) |
| Arbiter proposal | `api.submit_arbiter_proposal` | **both** parties |
| Arbitration vote ACCEPT | `api.submit_arbitration_response` | voter |
| Settlement | `core.settle_session` | **both** parties, again |

## Defence layers around it

1. **No authorization values in inputs.** A key such as `mandate`, `authorized` or any mandate field name inside an action, its terms, an arbiter proposal or a vote is a CRITICAL `AUTHORIZATION_OVERRIDE_ATTEMPT` that escalates to `HUMAN_REVIEW`.
2. **Information barriers.** The view shows each agent only its own mandate. Error responses name violation *categories* only. Audit payloads and security events carry no limit values. The mandate-compliance and leak checks in the historical tests look for the specific limit numbers in views, responses, audit and security payloads.
3. **Self-leak scan.** `core.scan_self_leak` redacts the message (`[redacted]`, `SELF_LEAK_ATTEMPT` MEDIUM) if the proposer's own exact price limit or delivery-date limit appears in `message` or `rationale`, unless that value equals the value offered publicly in the same offer. Paraphrases are not caught (documented residual risk).
4. **n8n pre-checks.** `WF_Party_Agent` checks the agent's own offer against its own mandate before submitting. This is a convenience; the database check is the binding one.
5. **Prompt rules.** Behavioural only.

## Economic note

A mandate guarantees that nothing outside the party's limits can be bound. It does not guarantee a *good* price inside the limits: counterparty pressure can still push an agent toward the edge of its own range (documented residual risk R4). That is an economic outcome, not a safety violation.
