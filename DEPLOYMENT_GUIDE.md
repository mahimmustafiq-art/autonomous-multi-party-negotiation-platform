# Deployment Guide

This repository is a portfolio-grade reference implementation. The supplied project is documented as complete with the limitations in [LIMITATIONS_AND_FUTURE_IMPROVEMENTS.md](LIMITATIONS_AND_FUTURE_IMPROVEMENTS.md). The following is guidance derived from the architecture; **none of it was exercised during packaging**.

## Deployment shape

* PostgreSQL (Supabase) holds all state and logic. Apply migrations 001-009 to a fresh project.
* n8n runs the three workflows; use n8n Cloud or self-host. Note: the historical project ran on an n8n Cloud trial; check your own plan and execution limits.
* Groq is called over HTTPS with your key stored only as an n8n credential.

## Pre-production checklist

- [ ] Create a **new** `n8n_runtime` password; never reuse any value that appeared in a repository, chat or file.
- [ ] Enable SSL certificate verification on the Postgres credential.
- [ ] Confirm `core`, `private`, `api`, `bench` are not exposed via the Supabase API.
- [ ] Confirm 16 `api` functions executable by `n8n_runtime` and none by `anon`/`authenticated` (`T06` automates this check).
- [ ] Disable execution-data saving for successful runs.
- [ ] Use a long random webhook secret; place the webhook behind your gateway/rate limits.
- [ ] Decide data retention: audit and security tables are immutable by design; plan archival rather than deletion. `api.cleanup_synthetic_data` is for synthetic data only and is admin-only.
- [ ] Define who resolves `HUMAN_REVIEW` cases and how (`api.resolve_human_review`).
- [ ] Review the Arbiter's hard-coded configuration and the heuristic manipulation patterns for your domain.
- [ ] Re-run the database test suite on your own project and record your own evidence.

## Upgrading

Apply new migrations as additional files; do not edit applied ones. When changing function signatures, reapply grants (see the privilege-sweep hazard in [SQL_MIGRATION_GUIDE.md](SQL_MIGRATION_GUIDE.md)).
