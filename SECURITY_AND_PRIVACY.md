# Security and Privacy

## Security model

Defence in depth with the database as the enforcement point. See [MANDATE_AND_CONSTRAINT_ENFORCEMENT.md](MANDATE_AND_CONSTRAINT_ENFORCEMENT.md) for mandate enforcement and [DECISION_MAKING_LOGIC.md](DECISION_MAKING_LOGIC.md) for the check order.

| Control | Implementation |
|---|---|
| Least privilege | Role `n8n_runtime`: `LOGIN`, `NOSUPERUSER`, `NOCREATEDB`, `NOCREATEROLE`, `NOINHERIT`, `NOBYPASSRLS`; `USAGE` on schema `api` only; `EXECUTE` on 16 named functions; no table, sequence or other schema rights; `statement_timeout` 30 s and `idle_in_transaction_session_timeout` 30 s |
| Closed schemas | `core`, `private`, `api`, `bench` must not be exposed through Supabase's API ("Exposed schemas"); PUBLIC/anon/authenticated privileges revoked; RLS enabled with no policies |
| Safe function definitions | `SECURITY DEFINER`, `SET search_path = ''`, schema-qualified names |
| Admin-only functions | `api.resolve_human_review`, `api.cleanup_synthetic_data` are not granted to `n8n_runtime` |
| Input allow-lists | Keys for sessions, options, mandates, actions, terms, proposals, votes |
| Immutability | Settlements, audit, security events, acceptances, idempotency keys, votes; offers only change status |
| Idempotency | `(session_id, role, request_id)` with request hash |
| Confidentiality in logs | Outcome codes and hashes only; metadata for `record_agent_call` is allow-listed (non-listed keys are dropped and counted) |
| Webhook | Header-auth credential |
| n8n execution data | Agent input contains the agent's own mandate; configure workflows **not to save successful execution data** |

## What is sensitive

* Both parties' mandates (in `private.mandates`, and in the model input of each agent for its own side).
* `private.offer_rationales`.
* Database credentials, the `n8n_runtime` password, the Groq key, the webhook secret.

## Privacy notes

* All data used in the project was synthetic (`is_synthetic = true`, test tags). No personal data is stored by design: parties are company names.
* Each party's own mandate is sent to Groq (a third-party processor) and is visible in n8n execution data if saved. Treat n8n access and the Groq account as confidential-data access.

## Known security limitations (as documented by the project owner)

1. The manipulation scanner is heuristic and can be bypassed by paraphrase; it is advisory, not a boundary.
2. The self-leak scan is exact-match; paraphrased leaks ("around forty dollars") are not caught.
3. The Arbiter feedback loop leaks at most a few bits (no-overlap signal, up to 3 proposal accept/reject signals).
4. The original n8n Postgres credential used "Ignore SSL Issues" (certificate verification disabled). Enable verification in production if your pooler certificate chain allows it.
5. An LLM provider and n8n executions see each agent's own mandate.

## Public package sanitization

Public copies were produced by replacing instance-specific identifiers with placeholders; see [../SANITIZATION_REPORT.md](../SANITIZATION_REPORT.md). Automated scanning is not proof that a file is free of sensitive data; review before publishing and rotate any credential that was ever exposed.

## Reporting

For this portfolio repository, open an issue without including credentials or real mandates.
