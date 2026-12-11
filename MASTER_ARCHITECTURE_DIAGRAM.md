# Master Architecture Diagram

![Master architecture](master_architecture.png)

* Mermaid source: [`master_architecture.mmd`](master_architecture.mmd)
* SVG: [`master_architecture.svg`](master_architecture.svg)
* PNG: [`master_architecture.png`](master_architecture.png)

Reading guide: the green boxes are the entry points; purple boxes are the three n8n workflows; the red box is the external LLM API (untrusted output); blue boxes are the PostgreSQL layers that hold all authority. n8n reaches the database only through the `n8n_runtime` role, which can execute 16 `api.*` functions and cannot read any table. Related diagrams: [data flow](data_flow.png), [agent interaction](agent_interaction.png), [workflow call graph](workflow_call_graph.png). Full list: [DIAGRAM_INDEX.md](DIAGRAM_INDEX.md).
