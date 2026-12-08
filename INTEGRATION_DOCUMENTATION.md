# Integration Documentation

## External services used by the workflows

| Service | Used by | Details (from the JSON) |
|---|---|---|
| Supabase PostgreSQL | 13 Postgres nodes in the orchestrator | Credential name `Supabase Credential`; `executeQuery` with parameterized queries (`$1..$n` via `queryReplacement`); calls only `api.*` |
| Groq chat completions | `Groq Chat` in `WF_Party_Agent` and `WF_Arbiter` | `POST https://api.groq.com/openai/v1/chat/completions`; credential `Groq API` (HTTP Header Auth, header `Authorization: Bearer <key>`); 90 s timeout; strict `json_schema` response format |
| Inbound webhook | `Webhook` | POST, path `negotiate`, header-auth credential `Header Auth account` (header `X-API-Key` per the original README) |

No other external services appear in the workflows. Google Drive/Gmail/Calendar are not used.

## API calls made by the orchestrator (15 distinct `api.*` functions)

`register_party`, `create_session`, `next_turn`, `get_agent_view`, `get_agent_config`, `submit_action`, `record_agent_call`, `evaluate_progress`, `get_session_result`, `arbitration_step`, `get_arbiter_view`, `get_arbiter_config`, `submit_arbiter_proposal`, `get_arbitration_view`, `submit_arbitration_response`. The sixteenth granted function, `cancel_session`, is not called by any supplied workflow (operator use).

## Webhook contract

Request body (validated by `Validate Input`; field names exact):

```json
{
  "create_request_id": "unique-string-1-100-chars",
  "buyer_party_id": "<uuid from api.register_party>",
  "seller_party_id": "<uuid from api.register_party>",
  "product_sku": "EXAMPLE-SKU",
  "unit": "bag",
  "currency": "USD",
  "buyer_mandate": {
    "max_unit_price_minor": 4800, "min_quantity": 400, "max_quantity": 800,
    "latest_delivery_date": "YYYY-MM-DD", "min_payment_terms_days": 30,
    "acceptable_grades": ["A", "B"]
  },
  "seller_mandate": {
    "min_unit_price_minor": 4000, "min_quantity": 300, "max_quantity": 700,
    "earliest_delivery_date": "YYYY-MM-DD", "max_payment_terms_days": 45,
    "offered_grades": ["A", "B"]
  },
  "options": { "max_rounds": 10, "test_tag": "DEMO", "is_synthetic": true }
}
```

Allowed `options` keys: `max_rounds`, `max_invalid_attempts`, `min_progress_bps`, `first_turn_role`, `test_tag`, `is_synthetic`. Any other key in options or mandates is rejected by `api.create_session` (`INVALID_OPTION_KEY`, `INVALID_MANDATE_KEY`).

Response: `{ ok: true, loop_stop, result }` where `result` is `api.get_session_result` (state, round, offers count, escalation reason, settlement with terms and total, **no mandates**); on error HTTP 500 with `{ ok: false, status: "ERROR", detail }`.

Example call (placeholders only):

```bash
curl -X POST "https://<your-n8n-host>/webhook/negotiate" \
  -H "Content-Type: application/json" -H "X-API-Key: <your-webhook-secret>" \
  --data @request.json
```

## Integrating into another system

* Treat the caller that supplies mandates as the **trust root**: whoever can call the webhook can set limits.
* Persist the returned `result.settlement`; the authoritative record is `core.settlements`.
* Generate unique `create_request_id` values; replays with identical parameters are safe, with different parameters they fail.
