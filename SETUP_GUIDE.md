# Setup Guide

Prerequisites: a Supabase project (PostgreSQL), an n8n instance (Cloud or self-hosted), a Groq API key. This guide reproduces the setup described by the supplied sources; it has not been executed as part of this packaging task.

## 1. Database

1. In the Supabase SQL Editor, as `postgres`, run `sql/migrations/001` ... `009` in the order given in [SQL_MIGRATION_GUIDE.md](SQL_MIGRATION_GUIDE.md), one Run per file.
2. Set the runtime role password (choose your own; never store it in a file): `alter role n8n_runtime with password '<your-own-strong-password>';`
3. Confirm the end state: 16 `api` functions executable by `n8n_runtime` (007 and 009 print this).
4. In Supabase settings, make sure the schemas `core`, `private`, `api`, `bench` are **not** exposed through the API.

## 2. n8n credentials (names only; secrets are yours)

| Credential | Type | Settings |
|---|---|---|
| `Supabase Credential` | Postgres | Supabase **Session pooler** host; user `n8n_runtime.<project-ref>`; the runtime password; SSL on. The original setup used "Ignore SSL Issues"; prefer certificate verification where possible |
| `Groq API` | HTTP Header Auth | Name `Authorization`, Value `Bearer <your Groq key>` |
| `Header Auth account` | HTTP Header Auth (webhook) | Name `X-API-Key`, Value = your webhook secret |

## 3. Import workflows (public copies)

Import in this order: `WF_Party_Agent.public.json`, `WF_Arbiter.public.json`, then `WF_Negotiation_Orchestrator.public.json`.

After import:

1. In each workflow, select your credentials on every Postgres node, the `Groq Chat` node and the `Webhook` node.
2. In the orchestrator, open `Call Party Agent` and `Call Party Agent (Vote)` and select **WF_Party_Agent**; open `Call Arbiter` and select **WF_Arbiter** (the ids in the public files are placeholders).
3. In workflow settings, disable saving of successful execution data (agent input contains each agent's mandate).
4. Activate the orchestrator to enable the webhook (production URL path `/webhook/negotiate`).

## 4. First run (Demo A, synthetic data)

Execute the orchestrator from `Manual Trigger (Demo A)`. It registers two demo parties and runs a full negotiation with the fixed demo mandates (test tag `DEMO_A`). Inspect with `sql/tools/DEMO_A_EVIDENCE.sql` and `sql/tools/Q01_mandate_compliance_audit.sql`. Remove demo data afterwards with `select api.cleanup_synthetic_data('DEMO_A');`.

LLM results vary run to run: a run may settle, end in arbitration, or end in human review or no deal. All are valid outcomes.

## 5. Optional: database tests

Install `sql/tests/T00_helpers.sql` once, then run the other test files as described in [QA_AND_TESTING.md](QA_AND_TESTING.md). These insert synthetic data and clean up after themselves (T01-T06 use `cleanup.sql`).
