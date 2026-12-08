# System Design

## Request lifecycle (webhook path)

1. `Webhook` (POST, path `negotiate`, header-auth) receives `create_request_id`, `buyer_party_id`, `seller_party_id`, `product_sku`, `unit`, `currency`, `buyer_mandate`, `seller_mandate`, optional `options`.
2. `Validate Input` checks required fields and `max_rounds` (1-50), serializes mandates and options to JSON strings, computes `max_iter`.
3. `DB create_session` calls `api.create_session`, which validates keys against allow-lists, inserts the session and two mandate rows, moves the session to `ACTIVE`, and writes `SESSION_CREATED`. A repeated `create_request_id` with identical parameters returns the existing session (`replayed: true`); different parameters raise `IDEMPOTENCY_CONFLICT`.
4. The loop runs until the database says stop (see [WORKFLOW_DOCUMENTATION.md](WORKFLOW_DOCUMENTATION.md)).
5. `DB get_session_result` + `Respond` return `{ ok, loop_stop, result }`.

The **Manual Trigger (Demo A)** path registers two demo parties, builds a fixed request body (rice SKU, USD, buyer max 4800, seller min 4000, overlapping quantity and payment terms, `test_tag = DEMO_A`) and joins the same `Validate Input` node.

## Idempotency and retries

* The orchestrator creates `request_id` values itself: `REQ-<execution id>-<iteration>`, `ARB-...`, `VOTE-...` (never model-generated).
* Postgres nodes for `submit_action`, `submit_arbiter_proposal` and `submit_arbitration_response` retry up to 3 times, 1 s apart. A retry reuses the same request id; the stored response is replayed (`replayed: true`) so no second effect occurs.
* A same id with a different payload returns `IDEMPOTENCY_CONFLICT` and logs a MEDIUM security event.

## Concurrency

Every mutating function begins with `select ... from core.negotiation_sessions where id = ... for update` and uses `lock_timeout = '5s'`. Sessions of the same seller never block each other. Unique constraints are a second line of defence. Historical evidence: a three-connection `dblink` race test (see [QA_AND_TESTING.md](QA_AND_TESTING.md)).

## Data minimisation

* Agents receive their own mandate (needed to negotiate) and public data only.
* The Arbiter receives no mandate and no free text from the parties.
* Audit and security payloads contain outcome codes, hashes and public terms, never limit values.
* `rationale` is stored in `private.offer_rationales` and is not part of any agent view.

## Loop safety

Two independent bounds: the database (`max_rounds`, escalation rules, 3 arbitration attempts, `max_invalid_attempts`) and the n8n `Loop Guard` (`LOOP_CAP`). If the cap is reached the workflow stops and returns the current result with `loop_stop = LOOP_CAP`.
