# Autonomous Multi-Party Negotiation and Settlement Platform

> AI agents negotiate for two companies. **The language models talk; PostgreSQL decides what is binding.**

Two independent LLM agents (Buyer and Seller) negotiate a B2B deal through **n8n** workflows. A neutral **Arbiter** steps in when they stall. Each side's private mandate lives in **Supabase PostgreSQL**, and every offer and acceptance is checked in SQL against that mandate before anything is recorded. Settlement is built only from validated structured terms. Unsafe or ambiguous cases escalate to a human.

![Master architecture](docs/diagrams/png/master_architecture.png)

*Portfolio project, synthetic data only. Not a production deployment and not a client delivery.*

## Highlights

| | |
|---|---|
| **Database-enforced authorization** | Mandates are read only inside `SECURITY DEFINER` SQL functions; agents never see the other side's limits and have no database access |
| **Manipulation-aware** | Counterparty text is wrapped as untrusted, scanned, and withheld on injection or authorization-override patterns; authorization-looking keys trip a critical escalation |
| **Race-safe and idempotent** | Per-session row lock, unique constraints, request-id replay |
| **Fully audited** | Immutable audit, security, acceptance and settlement records with outcome codes only (no limit values) |
| **Three-agent workflow system** | `WF_Negotiation_Orchestrator` (32 nodes), `WF_Party_Agent` (7), `WF_Arbiter` (7) |
| **Safe failure** | Round limit, repeated or oscillating offers, no progress, invalid actions, and failed arbitration all end in arbitration, human review or no deal, never in an unauthorized settlement |

## Historical results (confirmed by the original developer)

**121 PASS / 0 FAIL** · **15 / 15 scenarios passed** · **0 mandate violations**

These are historical results. No tests were run while preparing this repository. Details and scope: [docs/QA_AND_TESTING.md](docs/QA_AND_TESTING.md).

## How it works

1. A trusted caller creates a session with both mandates (`api.create_session`).
2. The database says whose turn it is (`api.next_turn`) and builds each agent's view (`api.get_agent_view`).
3. `WF_Party_Agent` asks the LLM for a strict-JSON action and validates it.
4. `api.submit_action` locks the session, checks state, turn, schema, mandate and idempotency, then records or rejects.
5. `api.evaluate_progress` detects stalls and escalates to arbitration.
6. The Arbiter proposes terms; each party votes; both acceptances are re-checked; `core.settle_session` writes one immutable settlement.

More: [System architecture](docs/SYSTEM_ARCHITECTURE.md) · [Workflows](docs/WORKFLOW_DOCUMENTATION.md) · [Negotiation engine](docs/NEGOTIATION_ENGINE.md) · [Settlement](docs/SETTLEMENT_PROCESS.md)

## Documentation

| Topic | Documents |
|---|---|
| Overview | [Project overview](docs/PROJECT_OVERVIEW.md) · [System design](docs/SYSTEM_DESIGN.md) · [Master diagram](docs/MASTER_ARCHITECTURE_DIAGRAM.md) · [Diagram index](docs/DIAGRAM_INDEX.md) |
| Workflows and agents | [Workflows](docs/WORKFLOW_DOCUMENTATION.md) · [Agents](docs/AGENT_RESPONSIBILITIES.md) · [Workflow classification](docs/WORKFLOW_VERSION_CLASSIFICATION.md) |
| Logic | [Negotiation engine](docs/NEGOTIATION_ENGINE.md) · [Settlement](docs/SETTLEMENT_PROCESS.md) · [Decision logic](docs/DECISION_MAKING_LOGIC.md) · [Mandate enforcement](docs/MANDATE_AND_CONSTRAINT_ENFORCEMENT.md) |
| Database | [Schema](docs/DATABASE_SCHEMA.md) · [Relationships](docs/DATABASE_RELATIONSHIPS.md) · [Migration guide](docs/SQL_MIGRATION_GUIDE.md) |
| Operations | [Setup](docs/SETUP_GUIDE.md) · [Configuration](docs/CONFIGURATION_GUIDE.md) · [Deployment](docs/DEPLOYMENT_GUIDE.md) · [Troubleshooting](docs/TROUBLESHOOTING.md) · [Maintenance](docs/MAINTENANCE_GUIDE.md) · [Integration](docs/INTEGRATION_DOCUMENTATION.md) |
| Assurance | [Security and privacy](docs/SECURITY_AND_PRIVACY.md) · [Error handling](docs/ERROR_HANDLING.md) · [QA and testing](docs/QA_AND_TESTING.md) · [Limitations](docs/LIMITATIONS_AND_FUTURE_IMPROVEMENTS.md) |
| Provenance | [Source inventory](docs/SOURCE_INVENTORY.md) · [Handoff](docs/PROJECT_HANDOFF.md) · [Sanitization report](SANITIZATION_REPORT.md) · [Historical project documents](docs/historical/) |

## Repository layout

```
README.md
SANITIZATION_REPORT.md
checksums/            SHA-256 of original sources and of every file here
docs/                 documentation, docs/diagrams/{mmd,svg,png}, docs/historical/
workflows/            sanitized n8n workflow JSON (*.public.json)
sql/migrations/       001-009 (+006b) in run order
sql/tests/            T00-T09 database tests
sql/bench/            deterministic benchmark, report, concurrency race test
sql/tools/            compliance query, evidence and cleanup utilities
prompts/              Buyer and Seller agent prompts
```

## Quick start (summary)

1. Run `sql/migrations/001`-`009` in order in Supabase ([guide](docs/SQL_MIGRATION_GUIDE.md)); set the `n8n_runtime` password yourself.
2. Create the n8n credentials, import the three `workflows/*.public.json` files, re-select credentials and sub-workflows ([guide](docs/SETUP_GUIDE.md)).
3. Run the orchestrator's **Manual Trigger (Demo A)** with synthetic data.

## Stack

n8n · Supabase / PostgreSQL 17 · Groq (`openai/gpt-oss-120b`, configurable) · SQL functions · JSON-schema-constrained LLM output

## Limitations (short)

LLM-mode demos are single, partly scripted observations; the manipulation scanner is heuristic; the Arbiter configuration is hard-coded in SQL; the workflow files here contain placeholder ids. Full list: [docs/LIMITATIONS_AND_FUTURE_IMPROVEMENTS.md](docs/LIMITATIONS_AND_FUTURE_IMPROVEMENTS.md).

## Author

Khalid Mostafiq Mahim: AI automation and AI agents. No license file is included; add one of your choice before publishing.
