# Diagram Index

Each diagram exists as Mermaid source (`.mmd`), SVG and PNG. Workflow and SQL diagrams were generated from the supplied JSON/SQL; conceptual diagrams were built from the verified sources (see notes). PNG/SVG were rendered with Graphviz; `.mmd` files were **not** rendered with Mermaid in this environment (no headless browser), so treat them as source to be rendered in your own tooling.

| Diagram | PNG | SVG | Mermaid | Derived from |
|---|---|---|---|---|
| Master system architecture | [png](master_architecture.png) | [svg](master_architecture.svg) | [mmd](master_architecture.mmd) | verified components |
| Workflow call graph | [png](workflow_call_graph.png) | [svg](workflow_call_graph.svg) | [mmd](workflow_call_graph.mmd) | `executeWorkflow` nodes in the orchestrator JSON |
| WF_Negotiation_Orchestrator | [png](wf_negotiation_orchestrator.png) | [svg](wf_negotiation_orchestrator.svg) | [mmd](wf_negotiation_orchestrator.mmd) | all 32 nodes, 41 connections from the JSON |
| WF_Party_Agent | [png](wf_party_agent.png) | [svg](wf_party_agent.svg) | [mmd](wf_party_agent.mmd) | 7 nodes, 7 connections from the JSON |
| WF_Arbiter | [png](wf_arbiter.png) | [svg](wf_arbiter.svg) | [mmd](wf_arbiter.mmd) | 7 nodes, 7 connections from the JSON |
| Agent interaction | [png](agent_interaction.png) | [svg](agent_interaction.svg) | [mmd](agent_interaction.mmd) | workflows + SQL views |
| Negotiation (session) lifecycle | [png](negotiation_lifecycle.png) | [svg](negotiation_lifecycle.svg) | [mmd](negotiation_lifecycle.mmd) | `core.session_transition_allowed` + escalation code |
| Settlement lifecycle | [png](settlement_lifecycle.png) | [svg](settlement_lifecycle.svg) | [mmd](settlement_lifecycle.mmd) | `apply_action`, `submit_arbitration_response`, `settle_session` |
| Data flow | [png](data_flow.png) | [svg](data_flow.svg) | [mmd](data_flow.mmd) | views, workflows, submit functions |
| Database relationships (ER) | [png](database_relationships.png) | [svg](database_relationships.svg) | [mmd](database_relationships.mmd) | foreign keys parsed from 001/007/008 |
| SQL function dependencies | [png](sql_function_dependencies.png) | [svg](sql_function_dependencies.svg) | [mmd](sql_function_dependencies.mmd) | call references parsed from function bodies (42 functions) |
| SQL migration order | [png](sql_migration_order.png) | [svg](sql_migration_order.svg) | [mmd](sql_migration_order.mmd) | migration headers |

Historical workflows are not drawn as separate production diagrams; see [WORKFLOW_VERSION_CLASSIFICATION.md](WORKFLOW_VERSION_CLASSIFICATION.md).
