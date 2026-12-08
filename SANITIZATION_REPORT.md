# Sanitization Report (public)

Public copies in this repository were created from the original project files, which are **not modified** and are kept only in the private handoff. Original values are intentionally not reproduced here.

## Method

1. Scan every supplied text file for: API keys (`gsk_...`, `sk-...`, JWT shapes), passwords, bearer tokens, database/Supabase URLs, e-mail addresses, n8n credential ids, workflow ids, instance ids, webhook ids, and synthetic session identifiers.
2. Replace instance-specific values with named placeholders; do not alter workflow logic or SQL logic.
3. Verify programmatically that each sanitized workflow has identical node names, node parameters and connections to the original (after applying the same replacements) and that no replaced value remains.
4. Hash every original and every public file.

## Findings

| Category | Result |
|---|---|
| API keys / tokens / JWTs | none found in the supplied text files |
| Passwords / connection strings | none found (SQL files use `<your-own-strong-password>` / `EDIT_ME` placeholders already) |
| Supabase / database hostnames | none found |
| E-mail addresses | none found |
| n8n credential ids, workflow ids, instance id, webhook id | found in the 3 workflow JSON files; replaced |
| Synthetic demo session short ids | found in `008_bench_schema.sql` and `DEMOS.md`; replaced with `<session-id>` |
| Personal photo / name | present only in two prior portfolio PDFs; **excluded** from this repository |
| Operational history (credential exposure note, recording scripts) | in `PROJECT_HANDOFF.md`, `LINKEDIN_PACK.md`, `LOOM_SCRIPT_CLIENT.md`; **excluded** from this repository |

## Replacements performed

| File | What | Occurrences | Placeholder |
|---|---|---:|---|
| `008_bench_schema.sql` | synthetic demo session short id | 1 | `<session-id>` |
| `008_bench_schema.sql` | synthetic demo session short id | 1 | `<session-id>` |
| `008_bench_schema.sql` | synthetic demo session short id | 1 | `<session-id>` |
| `008_bench_schema.sql` | synthetic demo session short id | 1 | `<session-id>` |
| `008_bench_schema.sql` | synthetic demo session short id | 1 | `<session-id>` |
| `WF_Negotiation_Orchestrator.json` | Webhook Header Auth credential id | 1 | `REPLACE_WITH_WEBHOOK_HEADER_AUTH_CREDENTIAL_ID` |
| `WF_Negotiation_Orchestrator.json` | Postgres (Supabase) credential id | 13 | `REPLACE_WITH_POSTGRES_CREDENTIAL_ID` |
| `WF_Negotiation_Orchestrator.json` | n8n instanceId (meta) | 1 | `REPLACE_WITH_N8N_INSTANCE_ID` |
| `WF_Negotiation_Orchestrator.json` | webhook node webhookId | 1 | `REPLACE_WITH_WEBHOOK_ID` |
| `WF_Negotiation_Orchestrator.json` | WF_Party_Agent workflow id (own id + references) | 4 | `REPLACE_WITH_PARTY_AGENT_WORKFLOW_ID` |
| `WF_Negotiation_Orchestrator.json` | WF_Arbiter workflow id (own id + references) | 2 | `REPLACE_WITH_ARBITER_WORKFLOW_ID` |
| `WF_Negotiation_Orchestrator.json` | WF_Negotiation_Orchestrator workflow id | 1 | `REPLACE_WITH_ORCHESTRATOR_WORKFLOW_ID` |
| `WF_Party_Agent.json` | Groq Header Auth credential id | 1 | `REPLACE_WITH_GROQ_CREDENTIAL_ID` |
| `WF_Party_Agent.json` | n8n instanceId (meta) | 1 | `REPLACE_WITH_N8N_INSTANCE_ID` |
| `WF_Party_Agent.json` | WF_Party_Agent workflow id (own id + references) | 1 | `REPLACE_WITH_PARTY_AGENT_WORKFLOW_ID` |
| `WF_Arbiter.json` | Groq Header Auth credential id | 1 | `REPLACE_WITH_GROQ_CREDENTIAL_ID` |
| `WF_Arbiter.json` | n8n instanceId (meta) | 1 | `REPLACE_WITH_N8N_INSTANCE_ID` |
| `WF_Arbiter.json` | WF_Arbiter workflow id (own id + references) | 1 | `REPLACE_WITH_ARBITER_WORKFLOW_ID` |
| `DEMOS.md` | synthetic demo session short id | 2 | `<session-id>` |
| `DEMOS.md` | synthetic demo session short id | 1 | `<session-id>` |
| `DEMOS.md` | synthetic demo session short id | 1 | `<session-id>` |
| `DEMOS.md` | synthetic demo session short id | 1 | `<session-id>` |
| `DEMOS.md` | synthetic demo session short id | 1 | `<session-id>` |
| `DEMOS.md` | synthetic demo session short id | 1 | `<session-id>` |

Files not listed are byte-identical to the originals (compare `checksums/`).

## Placeholders to replace after import

`REPLACE_WITH_POSTGRES_CREDENTIAL_ID`, `REPLACE_WITH_GROQ_CREDENTIAL_ID`, `REPLACE_WITH_WEBHOOK_HEADER_AUTH_CREDENTIAL_ID`, `REPLACE_WITH_PARTY_AGENT_WORKFLOW_ID`, `REPLACE_WITH_ARBITER_WORKFLOW_ID`, `REPLACE_WITH_ORCHESTRATOR_WORKFLOW_ID`, `REPLACE_WITH_WEBHOOK_ID`, `REPLACE_WITH_N8N_INSTANCE_ID`. In n8n, re-select credentials and the sub-workflows; the placeholders are not meant to be edited by hand. See [docs/SETUP_GUIDE.md](docs/SETUP_GUIDE.md).

## Limits of this review

Automated pattern scanning and visual review cannot prove the absence of sensitive data. Review the files yourself before publishing, and rotate any credential that has ever been shared outside your own systems.
