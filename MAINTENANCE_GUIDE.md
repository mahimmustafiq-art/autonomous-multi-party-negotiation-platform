# Maintenance Guide

## Routine

* **Compliance query:** run `sql/tools/Q01_mandate_compliance_audit.sql` periodically; expect `violations=0`.
* **Open human reviews:** `select * from core.human_reviews where status = 'OPEN';` then resolve with `api.resolve_human_review`.
* **Security events:** review `core.security_events` for HIGH/CRITICAL.
* **Synthetic data:** remove test/demo data with `select api.cleanup_synthetic_data('<TAG>');` only after evidence is recorded (irreversible).
* **Model changes:** insert a new `core.agent_configs` version (BUYER/SELLER) and deactivate the old; for the Arbiter edit `api.get_arbiter_config()`. Re-verify the model name with the provider first.

## Changing rules safely

1. Edit SQL via a **new migration file**; never modify an applied one.
2. If you change terms validation or mandate logic, update `WF_Party_Agent`'s JavaScript pre-check to match (optional but avoids wasted calls).
3. After any `create or replace` of an `api` function, confirm grants (expected 16 functions executable by `n8n_runtime`).
4. Re-run the relevant tests (T01-T09, benchmark) on a non-production project and keep the output.

## Credentials

Rotate the `n8n_runtime` password, Groq key and webhook secret on a schedule; update n8n credentials only. No secret lives in SQL or workflow JSON.

## Backups and retention

Audit, security, acceptance, settlement and idempotency tables are immutable; back them up with normal database backups. Cleanup is admin-only and synthetic-only.

## Keeping this documentation accurate

The diagrams were generated from the workflow JSON and SQL by script. If workflows change, regenerate diagrams from the new JSON rather than editing images; update [SOURCE_INVENTORY.md](SOURCE_INVENTORY.md) and the checksums.
