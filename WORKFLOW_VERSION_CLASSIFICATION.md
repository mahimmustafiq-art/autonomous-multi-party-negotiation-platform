# Workflow Version Classification

Classification is based on the supplied JSON and the supplied project documents (`ARTIFACT_MANIFEST.md`, `PROJECT_HANDOFF.md`, `DEMOS.md`). Only three workflow JSON files were supplied, so no two supplied files compete for the same role.

| Workflow | Nodes / connections | Classification | Evidence |
|---|---|---|---|
| `WF_Negotiation_Orchestrator` | 32 / 41 | **Canonical / current (top-level)** | Contains the webhook and manual entry points and calls both sub-workflows. The manifest states the Demo A manual path was restored and the "Resume Session" node removed (32 nodes, structure checked). The manifest also states this version was **not re-imported or re-run** after restoration; an earlier version was executed live. Runtime status of this exact file is therefore *structure-checked, not re-executed*. |
| `WF_Party_Agent` | 7 / 7 | **Canonical / current (supporting sub-workflow)** | Called by two orchestrator nodes (`Call Party Agent`, `Call Party Agent (Vote)`). Manifest: executed live earlier (Demos A, B3, C2); not re-imported in Chat 6. |
| `WF_Arbiter` | 7 / 7 | **Canonical / current (supporting sub-workflow)** | Called by `Call Arbiter`. Same evidence as above. |

## Historical / unresolved (no file supplied)

| Item | Status |
|---|---|
| Orchestrator "Demo C2" variant with a `Resume Session` node | Historical. Mentioned in README/manifest; not supplied; documented here as version history only. |
| `WF_Benchmark_Runner` | Design-only (ARCHITECTURE.md). Never supplied; the benchmark runs as pure SQL. |
| Earlier live-executed orchestrator versions | Historical; not supplied. |

## Test / utility workflows

None supplied. No workflow in this package is a test harness. All test and benchmark logic is SQL (see [QA_AND_TESTING.md](QA_AND_TESTING.md)).

## Cross-workflow identifiers

Workflow ids inside the Execute Workflow nodes were replaced with placeholders in the public copies. After import, re-select the target sub-workflow in these nodes: `Call Party Agent` and `Call Party Agent (Vote)` (target `WF_Party_Agent`), `Call Arbiter` (target `WF_Arbiter`). See [SETUP_GUIDE.md](SETUP_GUIDE.md).
