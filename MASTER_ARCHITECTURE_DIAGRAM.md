# Master Architecture Diagram

![Master architecture](diagrams/png/master_architecture.png)

* Mermaid source: [`diagrams/mmd/master_architecture.mmd`](diagrams/mmd/master_architecture.mmd)
* SVG: [`diagrams/svg/master_architecture.svg`](diagrams/svg/master_architecture.svg)
* PNG: [`diagrams/png/master_architecture.png`](diagrams/png/master_architecture.png)

Reading guide: the green boxes are the entry points; purple boxes are the three n8n workflows; the red box is the external LLM API (untrusted output); blue boxes are the PostgreSQL layers that hold all authority. n8n reaches the database only through the `n8n_runtime` role, which can execute 16 `api.*` functions and cannot read any table. Related diagrams: [data flow](diagrams/png/data_flow.png), [agent interaction](diagrams/png/agent_interaction.png), [workflow call graph](diagrams/png/workflow_call_graph.png). Full list: [DIAGRAM_INDEX.md](DIAGRAM_INDEX.md).
