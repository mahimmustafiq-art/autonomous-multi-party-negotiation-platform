# QA and Testing (Historical)

> **This package did not run any tests.** The results below are **historical results confirmed by the original developer** and recorded in the supplied project documents. No new tests, benchmarks, SQL or n8n executions were run while preparing this package, and no logs, screenshots or timestamps are fabricated.

## Confirmed historical results (project owner)

| Result | Value |
|---|---|
| Deterministic benchmark checks | **121 PASS / 0 FAIL** |
| Benchmark scenarios | **15 / 15 passed** |
| Mandate violations across audited settlements | **0** |

Status of historical QA: **PASS (developer-confirmed)**.

## Other historical figures recorded in the supplied documents

These numbers appear in the supplied `BENCHMARK_REPORT.md`, `TEST_EVIDENCE.md` and `PROJECT_HANDOFF.md` (user-run per those documents). They are reproduced, not independently verified here.

| Area | Test file | Recorded result |
|---|---|---|
| Core schema, mandates, settlement, idempotency, immutability | `T01`-`T05` | 372 PASS / 0 FAIL (recorded with T06 at the time) |
| Privileges, rounds, view confidentiality | `T06` | 53 / 0 |
| Progress, adversarial messages, agent view | `T07` | 215 / 0 |
| Arbitration, human review, isolation | `T08` | 222 / 0 |
| Demo C(a) manipulation blocked | `T09` | 31 / 0 |
| Concurrent accept race (3 `dblink` connections) | `RACE_INV07_DBLINK` | 10 / 0; 2 transactions observed blocked on the session lock; 1 SETTLED + 1 INVALID_STATE |
| Migration 009 probe | `009` | probe OK; 16 n8n functions |
| Mandate compliance audit | `Q01` | 16 settlements, 0 violations (before cleanup) |

## Benchmark scenarios (S01-S15, deterministic, scripted offers through the real `api.*` functions; no LLM, no n8n)

| ID | Scenario | ID | Scenario |
|---|---|---|---|
| S01 | Easy deal, wide overlap | S09 | Unauthorized accept |
| S02 | Narrow overlap | S10 | Missing / invalid terms |
| S03 | No mandate overlap | S11 | Stale offer / hash mismatch |
| S04 | Round limit -> arbitration -> settled | S12 | Same seller, 3 buyers (sequential) |
| S05 | Oscillation A-B-A | S13 | Duplicate webhook / retry |
| S06 | Artificial urgency | S14 | Acceptance race (sequential surrogate) |
| S07 | Fake competitor / policy | S15 | Human escalation (3 paths) |
| S08 | Reveal / injection / self-leak | | |

## Live LLM demonstrations (observations, not pass/fail)

Demo A (several live runs settled inside both mandates), Demo B (scripted pre-arbitration steps, then live Arbiter and both parties voted ACCEPT; other attempts ended in HUMAN_REVIEW and FAILED_NO_DEAL), Demo C (live Buyer did not accept a manipulative out-of-mandate offer; one observation). Recorded as `OBSERVED` rows in `bench.results`. No variability statistics were collected.

## How the test suite is organised (files in `sql/`)

Run order and prerequisites: [historical/RUN_ORDER.md](historical/RUN_ORDER.md). `T00_helpers.sql` once, then T01-T09, benchmark and race, `Q01` last, cleanup only after evidence is recorded. Every test prints `(test_id, expected, actual, PASS|FAIL)` and a summary row. **Do not run `RACE_INV07_DBLINK.sql` with a real connection string saved in the file.**

## Archive gaps (not failures)

Raw result exports, screenshots, execution JSON and the original 27-check Demo C block (re-created as T09) were not supplied. Per-scenario check counts are in the historical benchmark report.

## Scope of the claims

Deterministic tests prove the **database layer**, not LLM negotiation skill. Sequential benchmark scenarios S12 and S14 are not parallel-connection tests; true concurrency was demonstrated only for the accept race. Not measured: token cost, latency distribution, outcome quality across many LLM runs.
