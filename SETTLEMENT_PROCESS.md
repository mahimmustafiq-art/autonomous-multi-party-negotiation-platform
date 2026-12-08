# Settlement Process

![Settlement lifecycle](diagrams/png/settlement_lifecycle.png)

[mmd](diagrams/mmd/settlement_lifecycle.mmd) · [svg](diagrams/svg/settlement_lifecycle.svg)

A settlement is created **only** by `core.settle_session` (internal, never granted to `n8n_runtime`) from the exact structured terms stored on the offer. Chat text never participates.

## Path A: direct acceptance (`api.submit_action`, action `ACCEPT`)

Checks, in order: session ACTIVE, caller's turn, schema and key allow-list, `accept_offer_id` is a valid UUID equal to `current_offer_id`, offer status OPEN, not self-accept, proposer is BUYER or SELLER, optional `accept_terms_hash` matches, stored hash re-computes from terms, acceptor's mandate (`private.check_mandate`) passes. Then, in one sub-transaction: insert the acceptor's `EXPLICIT` acceptance and the proposer's `IMPLICIT_PROPOSAL` acceptance (a valid OFFER is the proposer's implicit acceptance), then call `core.settle_session`. Any exception rolls back both acceptances and the settlement, escalates the session to `HUMAN_REVIEW` (`SETTLEMENT_FAILED`) and returns a rejection.

## Path B: arbitration vote (`api.submit_arbitration_response`)

Buyer votes first, then Seller. Each ACCEPT re-checks the voter's own mandate against the arbiter's terms. When the Seller's ACCEPT arrives after the Buyer's, two `EXPLICIT` acceptance rows and `core.settle_session` run in one sub-transaction. A REJECT marks the offer REJECTED and returns control to the Arbiter (or escalates after attempt 3). A failed settlement marks the proposal REJECTED, logs a HIGH `ARBITRATION_SETTLE_FAILED` event and escalates after attempt 3.

## `core.settle_session` re-verification

Locks the session; requires state ACTIVE or ARBITRATION; offer exists, is OPEN and is the session's current offer; the stored hash re-computes from the terms; exactly two acceptance rows exist for this offer with the same hash; **both** mandates pass `check_mandate` again. Then it inserts the settlement (`price_total_minor = price x quantity`, check outcomes only), marks the offer ACCEPTED, sets the session SETTLED, clears turn and invalid counter, and writes `SETTLED` to the audit log.

## Guarantees

* One settlement per session: `UNIQUE(session_id)` plus the session row lock. Two simultaneous ACCEPTs serialise; the second sees `INVALID_STATE`.
* Replaying the same ACCEPT (same request id) returns the stored response; no second effect.
* Settlements, acceptances, audit and security events are immutable (triggers).
* The historical compliance query `Q01_mandate_compliance_audit.sql` re-derives mandate compliance for every settlement independently of the engine.
