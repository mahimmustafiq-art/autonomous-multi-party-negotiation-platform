# Troubleshooting

Items marked (original) come from the project's own README/handoff; others are derived from reading the sources.

| Symptom | Likely cause | Action |
|---|---|---|
| `BAD_INPUT ... undefined` in Party Agent (original) | The sub-workflow was run on its own | It only works when called by the orchestrator (input is a `payload` string) |
| `ERR_INVALID_HTTP_TOKEN` (original) | Groq credential header malformed | Header name must be `Authorization`, value `Bearer <key>` |
| Agents propose past delivery dates (original) | Model ignorance of today's date | DB rejects `INVALID_DELIVERY_DATE`; agent corrects. Migration 009 supplies `public_rules.earliest_valid_delivery_date` |
| Orchestrator error "workflow not found" after import | Placeholder workflow ids in Execute Workflow nodes | Re-select `WF_Party_Agent` / `WF_Arbiter` in the three Execute Workflow nodes |
| `credential not found` on import | Placeholder credential ids | Select your credentials on each Postgres/HTTP/Webhook node |
| 500 with `detail` from `Respond Error` | An error output fired | Check `core.audit_events` and n8n execution log for the failing node |
| `permission denied for function ...` | `n8n_runtime` lacks `EXECUTE` | Re-apply the grant block of 007 section 6; re-run 009 check (expect 16 functions). Often caused by re-running 005/006 after 007 |
| Lock timeout error | Another call holds the session row lock | Retry; the same `request_id` is replay-safe |
| Session in `ARBITRATION` and the loop returns | Round limit reached or stuck | Normal: the orchestrator's arbitration branch continues the loop |
| `HUMAN_REVIEW` | CRITICAL event, repeated invalid actions, failed arbitration or settlement | Inspect `core.security_events` and `core.human_reviews`; resolve with `api.resolve_human_review` |
| `FAILED_NO_DEAL` with `NO_MANDATE_OVERLAP` | No terms can satisfy both mandates | Expected outcome |
| Runner `-ERR` row in a SQL test (original) | That scenario rolled back | Read the row text; typical cause is a missing prerequisite migration |
| Run ended `LOOP_CAP` | Safety cap reached | Inspect the session state; increase `max_iter` only if justified |
| 007 or 009 aborts with `PROBE_FAILED_NOTHING_APPLIED` | Built-in probe found a problem; nothing was applied | Read the error text; confirm prerequisites |
| `INVALID_STATE` on an accept | Session already settled or escalated | Expected (this is the concurrency guarantee) |
| Results differ between runs | LLM variability | Expected; see the limitations document |
