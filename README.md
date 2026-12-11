# Autonomous Multi-Party Negotiation and Settlement Platform

> AI agents negotiate for two companies. **The language models talk; PostgreSQL decides what is binding.**

An AI-powered B2B negotiation platform built around two independent LLM agents: Buyer and Seller. A neutral Arbiter intervenes when negotiations stall. Each party's private mandate is enforced through Supabase PostgreSQL, keeping authorization and settlement decisions outside the agents themselves.

The system is designed around controlled negotiation, database-enforced authorization, structured offers, idempotent operations, and auditable settlement.

![Master architecture](master_architecture.png)

*Portfolio project using synthetic data. Not a production deployment or client delivery.*

## Implementation Availability

This repository is a public portfolio and technical documentation showcase. It provides an overview of the platform's architecture, agent responsibilities, database design, security model, workflow documentation, and historical testing evidence.

The proprietary implementation artifacts, including SQL source files, database migrations, and executable n8n workflow JSON exports, are maintained separately in a private repository and are not distributed as part of this public project.

This separation protects the underlying implementation while allowing reviewers to evaluate the system's design, engineering approach, and documented results.

**Note:** This public repository is not a standalone, deployable distribution of the platform.

## Project Demo

Watch the project demonstration: [Autonomous Multi-Party Negotiation & Settlement Platform](https://youtu.be/1v8O8Za3aHU).

## Highlights

| Capability | Description |
|---|---|
| **Database-enforced authorization** | Mandates are accessed through `SECURITY DEFINER` SQL functions. Agents do not receive the other party's limits or direct database access. |
| **Manipulation-aware negotiation** | Counterparty text is treated as untrusted input. Injection and authorization-override patterns trigger protective handling and escalation. |
| **Race-safe and idempotent operations** | Session-level locking, unique constraints, and request-ID replay protection. |
| **Auditable decisions** | Immutable audit, security, acceptance, and settlement records with outcome codes rather than sensitive mandate values. |
| **Three-agent architecture** | `WF_Negotiation_Orchestrator` (32 nodes), `WF_Party_Agent` (7 nodes), and `WF_Arbiter` (7 nodes). |
| **Safe failure handling** | Round limits, repeated or oscillating offers, invalid actions, stalled progress, and failed arbitration cannot produce unauthorized settlements. |

## Historical Results

**121 PASS / 0 FAIL · 15/15 scenarios passed · 0 mandate violations**

These are historical results confirmed by the original developer. They are not a claim of tests rerun during this README update.

See [QA and Testing](QA_AND_TESTING.md) and [Test Evidence](TEST_EVIDENCE.md).

## How It Works

1. A trusted caller creates a negotiation session with both parties' mandates through `api.create_session`.
2. PostgreSQL determines the active party through `api.next_turn` and prepares the appropriate agent view through `api.get_agent_view`.
3. `WF_Party_Agent` requests a strict-JSON action from the LLM and validates the response.
4. `api.submit_action` locks the session and checks its state, turn, schema, mandate, and idempotency before recording or rejecting an action.
5. `api.evaluate_progress` detects stalled negotiations and escalates when required.
6. The Arbiter proposes settlement terms. Both parties vote, acceptances are rechecked, and `core.settle_session` records the settlement.

## Architecture and Technical Documentation

| Topic | Documentation |
|---|---|
| Project overview | [Project Overview](PROJECT_OVERVIEW.md) · [System Design](SYSTEM_DESIGN.md) |
| Architecture | [System Architecture](SYSTEM_ARCHITECTURE.md) · [Original Architecture Design](ARCHITECTURE_original_design.md) · [Master Architecture Diagram](MASTER_ARCHITECTURE_DIAGRAM.md) |
| Agents and workflows | [Agent Responsibilities](AGENT_RESPONSIBILITIES.md) · [Workflow Documentation](WORKFLOW_DOCUMENTATION.md) · [Workflow Version Classification](WORKFLOW_VERSION_CLASSIFICATION.md) |
| Negotiation logic | [Negotiation Engine](NEGOTIATION_ENGINE.md) · [Decision-Making Logic](DECISION_MAKING_LOGIC.md) · [Mandate and Constraint Enforcement](MANDATE_AND_CONSTRAINT_ENFORCEMENT.md) |
| Settlement | [Settlement Process](SETTLEMENT_PROCESS.md) |
| Database | [Database Schema](DATABASE_SCHEMA.md) · [Database Relationships](DATABASE_RELATIONSHIPS.md) · [Database Design and Roadmap](DATABASE_DESIGN_AND_ROADMAP.md) |
| Setup and operations | [Setup Guide](SETUP_GUIDE.md) · [Configuration Guide](CONFIGURATION_GUIDE.md) · [Deployment Guide](DEPLOYMENT_GUIDE.md) · [Maintenance Guide](MAINTENANCE_GUIDE.md) · [Troubleshooting](TROUBLESHOOTING.md) |
| Security and reliability | [Security and Privacy](SECURITY_AND_PRIVACY.md) · [Error Handling](ERROR_HANDLING.md) · [Limitations and Future Improvements](LIMITATIONS_AND_FUTURE_IMPROVEMENTS.md) |
| Testing and evidence | [QA and Testing](QA_AND_TESTING.md) · [Test Evidence](TEST_EVIDENCE.md) · [Benchmark Report](BENCHMARK_REPORT.md) · [Foundation Test Plan](FOUNDATION_TEST_PLAN.md) |
| Project handoff | [Project Handoff](PROJECT_HANDOFF.md) · [Artifact Manifest](ARTIFACT_MANIFEST.md) · [Source Inventory](SOURCE_INVENTORY.md) · [Run Order](RUN_ORDER.md) |

## Architecture Diagrams

The repository includes architecture and process diagrams in Mermaid, SVG, and PNG formats.

- [Master Architecture](master_architecture.png)
- [Agent Interaction](agent_interaction.png)
- [Negotiation Lifecycle](negotiation_lifecycle.png)
- [Settlement Lifecycle](settlement_lifecycle.png)
- [Database Relationships](database_relationships.png)
- [Workflow Call Graph](workflow_call_graph.png)
- [SQL Function Dependencies](sql_function_dependencies.png)
- [SQL Migration Order](sql_migration_order.png)

## Technology Stack

- **Orchestration:** n8n
- **Database:** Supabase / PostgreSQL 17
- **LLM runtime:** Groq (`openai/gpt-oss-120b`, configurable)
- **Backend enforcement:** PostgreSQL SQL functions
- **Agent communication:** Structured JSON outputs

## Limitations

The documented LLM-mode demonstrations are single, partly scripted observations. The manipulation scanner is heuristic, the Arbiter configuration is hard-coded in SQL, and workflow exports may contain placeholder IDs. Review [Limitations and Future Improvements](LIMITATIONS_AND_FUTURE_IMPROVEMENTS.md) before interpreting the historical results as production readiness.

## Author

**Khalid Mostafiq Mahim**
AI Automation Specialist · AI Agents
