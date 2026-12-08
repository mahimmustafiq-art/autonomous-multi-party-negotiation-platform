# FOUNDATION TEST PLAN (Chat 1)

Chat 1 produces design artifacts only. Its tests are consistency checks and an environment readiness check. Behavioural tests start in Chat 2.

## F-checks (Chat 1)

| ID | Check | Method | Status |
|----|-------|--------|--------|
| F01 | Every INV-xx has an enforcement point and planned test | Manual review of ARCHITECTURE §7 | EXECUTED in Chat 1 (see handoff) |
| F02 | Every scenario S01–S15 appears in roadmap and maps to an invariant/behaviour | Script grep (run in Chat 1) | EXECUTED in Chat 1 |
| F03 | Files listed in manifest exist | `ls` in Chat 1 container | EXECUTED in Chat 1 |
| F04 | Mermaid diagram renders | Paste into https://mermaid.live | NOT EXECUTED — user may check |
| F05 | Supabase project reachable, Postgres version known | User runs `select version();` | PENDING user evidence |
| F06 | `pgcrypto`/`digest` availability for sha256 | User runs `select encode(digest('a','sha256'),'hex');` after `create extension if not exists pgcrypto;` | PENDING user evidence |

## Invariant → test matrix (to implement in Chat 2+)

| Invariant | Test file (planned) | Key cases |
|-----------|--------------------|-----------|
| INV-01 | T01_mandate_boundaries.sql | price = max, max+1; min, min−1; quantity/delivery/payment/grade edges, both roles |
| INV-02 | T01 | extra `mandate` key in action → rejected |
| INV-03/04 | T02_authorization_state.sql | wrong role, wrong turn, each non-ACTIVE state |
| INV-05/06 | T03_acceptance_settlement.sql | hash mismatch, stale offer, proposer self-accept, rollback row counts |
| INV-10 | T04_idempotency.sql | replay, same id/different payload |
| INV-11 | T05_immutability.sql | UPDATE/DELETE on settlements, audit_events |
| INV-12/13 | T06_privileges_rounds.sql | `n8n_runtime` cannot SELECT private/core; round > max rejected |
| INV-07/09 | T08 (Chat 4) | parallel acceptance, multi-session isolation |
| INV-08 | T08 (Chat 4) | arbiter proposal out of mandate |

Every SQL test file prints rows `(test_id, expected, actual, PASS|FAIL)` and ends with a summary `PASS n / FAIL m`, and runs inside a transaction that is rolled back (or uses `cleanup.sql`).
