# Diagram Index

Each diagram exists as Mermaid source (`.mmd`), SVG and PNG. Workflow and SQL diagrams were generated from the supplied JSON/SQL; conceptual diagrams were built from the verified sources (see notes). PNG/SVG were rendered with Graphviz; `.mmd` files were **not** rendered with Mermaid in this environment (no headless browser), so treat them as source to be rendered in your own tooling.

| Diagram | PNG | SVG | Mermaid | Derived from |
|---|---|---|---|---|
| Master system architecture | [png](diagrams/png/master_architecture.png) | [svg](diagrams/svg/master_architecture.svg) | [mmd](diagrams/mmd/master_architecture.mmd) | verified components |
| Workflow call graph | [png](diagrams/png/workflow_call_graph.png) | [svg](diagrams/svg/workflow_call_graph.svg) | [mmd](diagrams/mmd/workflow_call_graph.mmd) | `executeWorkflow` nodes in the orchestrator JSON |
| WF_Negotiation_Orchestrator | [png](diagrams/png/wf_negotiation_orchestrator.png) | [svg](diagrams/svg/wf_negotiation_orchestrator.svg) | [mmd](diagrams/mmd/wf_negotiation_orchestrator.mmd) | all 32 nodes, 41 connections from the JSON |
| WF_Party_Agent | [png](diagrams/png/wf_party_agent.png) | [svg](diagrams/svg/wf_party_agent.svg) | [mmd](diagrams/mmd/wf_party_agent.mmd) | 7 nodes, 7 connections from the JSON |
| WF_Arbiter | [png](diagrams/png/wf_arbiter.png) | [svg](diagrams/svg/wf_arbiter.svg) | [mmd](diagrams/mmd/wf_arbiter.mmd) | 7 nodes, 7 connections from the JSON |
| Agent interaction | [png](diagrams/png/agent_interaction.png) | [svg](diagrams/svg/agent_interaction.svg) | [mmd](diagrams/mmd/agent_interaction.mmd) | workflows + SQL views |
| Negotiation (session) lifecycle | [png](diagrams/png/negotiation_lifecycle.png) | [svg](diagrams/svg/negotiation_lifecycle.svg) | [mmd](diagrams/mmd/negotiation_lifecycle.mmd) | `core.session_transition_allowed` + escalation code |
| Settlement lifecycle | [png](diagrams/png/settlement_lifecycle.png) | [svg](diagrams/svg/settlement_lifecycle.svg) | [mmd](diagrams/mmd/settlement_lifecycle.mmd) | `apply_action`, `submit_arbitration_response`, `settle_session` |
| Data flow | [png](diagrams/png/data_flow.png) | [svg](diagrams/svg/data_flow.svg) | [mmd](diagrams/mmd/data_flow.mmd) | views, workflows, submit functions |
| Database relationships (ER) | [png](diagrams/png/database_relationships.png) | [svg](diagrams/svg/database_relationships.svg) | [mmd](diagrams/mmd/database_relationships.mmd) | foreign keys parsed from 001/007/008 |
| SQL function dependencies | [png](diagrams/png/sql_function_dependencies.png) | [svg](diagrams/svg/sql_function_dependencies.svg) | [mmd](diagrams/mmd/sql_function_dependencies.mmd) | call references parsed from function bodies (42 functions) |
| SQL migration order | [png](diagrams/png/sql_migration_order.png) | [svg](diagrams/svg/sql_migration_order.svg) | [mmd](diagrams/mmd/sql_migration_order.mmd) | migration headers |

Historical workflows are not drawn as separate production diagrams; see [WORKFLOW_VERSION_CLASSIFICATION.md](WORKFLOW_VERSION_CLASSIFICATION.md).
