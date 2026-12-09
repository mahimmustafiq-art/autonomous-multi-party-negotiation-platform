# Autonomous Multi-Party Negotiation and Settlement Platform

**The language models talk; PostgreSQL decides what is binding.**

A multi-agent B2B negotiation system built with n8n, Supabase PostgreSQL 17 and Groq. Buyer and Seller LLM agents negotiate under private mandates, a neutral Arbiter handles stalls, and SQL functions enforce every limit before anything becomes binding.

## Overview

Two LLM agents negotiate a trade on behalf of two companies. Each side holds a private mandate (price limit, quantity range, delivery date, payment terms, acceptable grades) that the other side never sees. Agents only propose structured actions; n8n orchestrates the loop; PostgreSQL validates each offer and acceptance against the real mandate and creates a settlement only after required checks pass. If agents stall, the database escalates to an Arbiter agent and, if needed, to human review.

This is a portfolio project using **synthetic data**. It has not been deployed to production or used with real clients. More: [Project Overview](docs/PROJECT_OVERVIEW.md).

## Project Demo

[Watch Project Demo on YouTube](https://youtu.be/1v8O8Za3aHU?si=hL25IyTJrdWMQpTA)

## Key Highlights

| Feature | Description |
|---|---|
| Database-enforced authorization | Mandates live in `private.mandates`; `private.check_mandate` runs on every offer and acceptance and again at settlement |
| Agents without authority | Groq agents have no tools or database access and only see their own mandate |
| Manipulation-aware | Counterparty text is sanitised and flagged; injection and authorization-override text is withheld; flags never replace the mandate check |
| Race-safe and idempotent | Session row lock first, unique constraints, request-id replay protection |
| Auditable | Immutable audit, security-event and settlement records |
| Safe failure | Deterministic escalation to arbitration and human review |

## Historical Validation Results

> **Historical results confirmed by the original developer.** They were not re-run during documentation packaging.

| Metric | Result |
|---|---|
| Deterministic benchmark checks | 121 PASS / 0 FAIL |
| Scenarios passed | 15 / 15 |
| Mandate violations | 0 |

The benchmark uses scripted offers through the real `api.*` functions and shows the database layer works; live LLM runs were single observations and LLM variability was not measured. Details and limits: [QA and Testing](docs/QA_AND_TESTING.md).

## How It Works

1. A trusted caller creates a session with both mandates (`api.create_session`).
2. The orchestrator asks the database whose turn it is (`api.next_turn`) and fetches that agent's own view (`api.get_agent_view`).
3. `WF_Party_Agent` calls Groq and validates the JSON action.
4. `api.submit_action` locks the session, checks idempotency, state, turn, schema and mandate, then records the offer or rejects it.
5. `api.evaluate_progress` detects repeats, oscillation, lack of progress or the round limit and escalates.
6. On valid acceptance by the counterparty, `core.settle_session` re-verifies everything and writes one immutable settlement.

Deep dives: [Negotiation Engine](docs/NEGOTIATION_ENGINE.md) · [Settlement Process](docs/SETTLEMENT_PROCESS.md) · [Decision-Making Logic](docs/DECISION_MAKING_LOGIC.md) · [Mandate and Constraint Enforcement](docs/MANDATE_AND_CONSTRAINT_ENFORCEMENT.md)

## System Architecture

![Master architecture diagram](docs/diagrams/png/master_architecture.png)

Diagram files: [SVG](docs/diagrams/svg/master_architecture.svg) · [Mermaid source](docs/diagrams/mmd/master_architecture.mmd). All diagrams: [Diagram Index](docs/DIAGRAM_INDEX.md). Architecture: [System Architecture](docs/SYSTEM_ARCHITECTURE.md) · [System Design](docs/SYSTEM_DESIGN.md).

## Agent Responsibilities

| Agent | Role | Authority |
|---|---|---|
| Buyer | Seeks low price and long payment terms inside its mandate | Proposes only |
| Seller | Seeks high price and short payment terms inside its mandate | Proposes only |
| Arbiter | Proposes a fair settlement from public offer history, or recommends human escalation | Proposes only; both parties must still accept |
| PostgreSQL | Validates, records, settles, audits | Decides what is binding |

[Agent Responsibilities](docs/AGENT_RESPONSIBILITIES.md) · [Agent interaction diagram](docs/diagrams/png/agent_interaction.png)

## Technology Stack

| Component | Technology |
|---|---|
| Orchestration | n8n (3 workflows) |
| Database and enforcement | Supabase PostgreSQL 17, PL/pgSQL, SECURITY DEFINER functions |
| LLM | Groq, `openai/gpt-oss-120b`, strict JSON schema output |
| Diagrams | Mermaid |

## Workflow Documentation

| Workflow | Nodes | Role | Diagram |
|---|---|---|---|
| WF_Negotiation_Orchestrator | 32 | Webhook and manual entry, bounded loop, arbitration branch | [PNG](docs/diagrams/png/wf_negotiation_orchestrator.png) · [SVG](docs/diagrams/svg/wf_negotiation_orchestrator.svg) · [Mermaid](docs/diagrams/mmd/wf_negotiation_orchestrator.mmd) |
| WF_Party_Agent | 7 | Buyer/Seller model call with validation and one retry | [PNG](docs/diagrams/png/wf_party_agent.png) · [SVG](docs/diagrams/svg/wf_party_agent.svg) · [Mermaid](docs/diagrams/mmd/wf_party_agent.mmd) |
| WF_Arbiter | 7 | Arbiter model call with validation and one retry | [PNG](docs/diagrams/png/wf_arbiter.png) · [SVG](docs/diagrams/svg/wf_arbiter.svg) · [Mermaid](docs/diagrams/mmd/wf_arbiter.mmd) |

Full node tables and paths: [Workflow Documentation](docs/WORKFLOW_DOCUMENTATION.md) · [Call graph](docs/diagrams/png/workflow_call_graph.png) · [Version Classification](docs/WORKFLOW_VERSION_CLASSIFICATION.md). Sanitized exports: [workflows/](workflows/README.md).

## Database Architecture and Security

Schemas `core`, `private`, `api`, `bench`; RLS deny-by-default; role `n8n_runtime` can only EXECUTE 16 `api` functions. Key controls: private mandate handling, SECURITY DEFINER functions with empty `search_path`, session row locking, idempotency keys, immutable audit records and human-review escalation.

[Database Schema](docs/DATABASE_SCHEMA.md) · [Database Relationships](docs/DATABASE_RELATIONSHIPS.md) · [ER diagram](docs/diagrams/png/database_relationships.png) · [Data flow](docs/diagrams/png/data_flow.png) · [Negotiation lifecycle](docs/diagrams/png/negotiation_lifecycle.png) · [Settlement lifecycle](docs/diagrams/png/settlement_lifecycle.png)

## SQL Migrations and Testing

Run in order (details in the [SQL Migration Guide](docs/SQL_MIGRATION_GUIDE.md)): 001, 002, 003, 004, 005, 006, 006b, 007, 008, 009 in [sql/migrations](sql/migrations/001_core_schema.sql). Test, benchmark and ops scripts: [sql/README.md](sql/README.md). Function inventory: [SQL Function Reference](docs/SQL_FUNCTION_REFERENCE.md) · [dependency diagram](docs/diagrams/png/sql_function_dependencies.png).

## Quick Start

1. Create a disposable Supabase project and run the migrations in order.
2. Set the `n8n_runtime` password separately (never in a file).
3. In n8n, create Postgres, Groq and webhook credentials; import the three workflows; re-select credentials and sub-workflows.
4. Run the Manual Trigger path or POST a synthetic create request.

[Setup Guide](docs/SETUP_GUIDE.md) · [Configuration Guide](docs/CONFIGURATION_GUIDE.md) · [Deployment Guide](docs/DEPLOYMENT_GUIDE.md) · [Troubleshooting](docs/TROUBLESHOOTING.md)

## Repository Structure

```text
README.md
docs/                  documentation (30 Markdown documents)
  diagrams/{mmd,png,svg}/   12 diagrams in three formats
  historical/          unmodified original project documents
sql/
  migrations/          001-005, 006, 006b, 007, 008, 009
  tests/               T00-T09
  bench/               benchmark, report, race script
  ops/                 cleanup and read-only evidence queries
workflows/             3 sanitized n8n exports + README
prompts/               buyer.md, seller.md
checksums/             SHA-256 of public SQL and workflows
```

## Security and Privacy

All data is synthetic; no credentials are included. The manipulation scanner is heuristic and the self-leak scan is exact-match; the real protection is the database check. Models and n8n can see each agent's own mandate. [Security and Privacy](docs/SECURITY_AND_PRIVACY.md) · [Sanitization Report](docs/SANITIZATION_REPORT.md) · [Error Handling](docs/ERROR_HANDLING.md)

## Limitations and Future Improvements

Not production-deployed; deterministic tests do not measure LLM negotiating quality; LLM demos were single observations; benchmark S12 and S14 were sequential. See [Limitations and Future Improvements](docs/LIMITATIONS_AND_FUTURE_IMPROVEMENTS.md) · [Maintenance Guide](docs/MAINTENANCE_GUIDE.md).

## Complete Documentation Index

| Topic | Documents |
|---|---|
| Project overview and design | [Project Overview](docs/PROJECT_OVERVIEW.md) · [System Design](docs/SYSTEM_DESIGN.md) · [Project Handoff](docs/PROJECT_HANDOFF.md) |
| System architecture | [System Architecture](docs/SYSTEM_ARCHITECTURE.md) · [Master Architecture Diagram](docs/MASTER_ARCHITECTURE_DIAGRAM.md) · [Diagram Index](docs/DIAGRAM_INDEX.md) |
| Agents and workflows | [Agent Responsibilities](docs/AGENT_RESPONSIBILITIES.md) · [Workflow Documentation](docs/WORKFLOW_DOCUMENTATION.md) · [Workflow Version Classification](docs/WORKFLOW_VERSION_CLASSIFICATION.md) |
| Negotiation and settlement | [Negotiation Engine](docs/NEGOTIATION_ENGINE.md) · [Settlement Process](docs/SETTLEMENT_PROCESS.md) · [Decision-Making Logic](docs/DECISION_MAKING_LOGIC.md) · [Mandate and Constraint Enforcement](docs/MANDATE_AND_CONSTRAINT_ENFORCEMENT.md) |
| Database and SQL | [Database Schema](docs/DATABASE_SCHEMA.md) · [Database Relationships](docs/DATABASE_RELATIONSHIPS.md) · [SQL Migration Guide](docs/SQL_MIGRATION_GUIDE.md) · [SQL Function Reference](docs/SQL_FUNCTION_REFERENCE.md) |
| Integrations, setup, operations | [Integration Documentation](docs/INTEGRATION_DOCUMENTATION.md) · [Setup Guide](docs/SETUP_GUIDE.md) · [Configuration Guide](docs/CONFIGURATION_GUIDE.md) · [Deployment Guide](docs/DEPLOYMENT_GUIDE.md) · [Troubleshooting](docs/TROUBLESHOOTING.md) · [Maintenance Guide](docs/MAINTENANCE_GUIDE.md) |
| Security and errors | [Security and Privacy](docs/SECURITY_AND_PRIVACY.md) · [Sanitization Report](docs/SANITIZATION_REPORT.md) · [Error Handling](docs/ERROR_HANDLING.md) |
| QA and limits | [QA and Testing](docs/QA_AND_TESTING.md) · [Limitations and Future Improvements](docs/LIMITATIONS_AND_FUTURE_IMPROVEMENTS.md) |
| Provenance | [Source Inventory](docs/SOURCE_INVENTORY.md) · [Historical Documentation](docs/HISTORICAL_DOCUMENTATION.md) |

## Author

Khalid Mostafiq Mahim
