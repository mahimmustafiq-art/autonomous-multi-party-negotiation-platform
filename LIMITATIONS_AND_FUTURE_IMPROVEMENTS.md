# Limitations and Future Improvements

## Honest limitations

### From the project's own records
1. Live LLM demonstrations are single observations, partly scripted (Demo B pre-arbitration steps); no variability statistics were collected.
2. True parallel-connection concurrency was demonstrated for one session and two competing ACCEPTs; benchmark scenarios S12 and S14 are sequential.
3. The manipulation scanner is heuristic; the self-leak scan is exact-match.
4. Postgres credential in the original deployment ignored SSL certificate verification.
5. The restored orchestrator JSON was not re-imported or re-run after the final edit.
6. Not measured: token cost, latency distribution, outcome quality across many LLM runs.

### Found while documenting
7. **Arbiter configuration is hard-coded** in `api.get_arbiter_config()` rather than versioned in `core.agent_configs`.
8. **Grant sweep hazard:** re-running 005 or 006 after 007 revokes the six arbitration grants (see [SQL_MIGRATION_GUIDE.md](SQL_MIGRATION_GUIDE.md)).
9. `core.arbitrations.outcome` default `'PENDING'` conflicts with the CHECK installed by 007 (unused in practice).
10. The design document and implementation differ in several places (listed in [SYSTEM_ARCHITECTURE.md](SYSTEM_ARCHITECTURE.md)); the code is authoritative.
11. `WF_Party_Agent` duplicates the mandate comparison logic in JavaScript; if SQL rules change, the n8n copy must be changed too (SQL stays authoritative).
12. The supplied package lacks the `000` reset script, raw evidence files, and the generated architecture images referenced in the original manifest.
13. Public workflow copies contain placeholder ids; imports need manual re-linking.
14. Mermaid sources in this package were **not rendered with Mermaid** (no headless browser was available); the PNG/SVG files were rendered with Graphviz from the same extracted graph data.
15. The n8n Cloud trial used by the project was noted as ending around mid-November 2026; verify your own n8n availability.

## Possible future improvements

* Version and store the Arbiter prompt in `core.agent_configs`.
* Replace the sweep-style privilege scripts with idempotent per-function grants.
* A repeatable multi-run LLM benchmark recording outcome distributions, cost and latency.
* Parallel-connection isolation tests (S12-style) using `dblink`.
* Replace regex flagging with a reviewed classifier, keeping SQL authorization unchanged.
* An operator UI for `HUMAN_REVIEW` cases.
* Multi-currency or multi-item contracts (currently one SKU, fixed currency, five terms).
* Certificate-verified database connectivity and secret rotation runbook.
