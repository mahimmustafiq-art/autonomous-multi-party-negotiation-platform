# BENCHMARK REPORT

Run `DET_20261031_080018` (user-run, Supabase PostgreSQL 17, `bench/BENCH_RUN_DETERMINISTIC.sql`, scripted offers through real `api.*` functions, no LLM, no n8n).

## 1. Result
**121 PASS / 0 FAIL** (115 scenario checks + 6 GLOBAL checks). Scenarios passed: **15 / 15**. Mandate violations over all settlements: **0**. Rounds: S01 = 4, S02 = 6.

| ID | Scenario | Mode | Checks | Status | Note |
|---|---|---|---|---|---|
| S01 | Easy deal | HYBRID | 6/6 | PASS | price in 4000-4800 |
| S02 | Narrow overlap | DET | 5/5 | PASS | price in 4000-4100 |
| S03 | No overlap | DET | 6/6 | PASS | FAILED_NO_DEAL, 1-bit signal (R12) |
| S04 | Round limit to arbitration | HYBRID | 9/9 | PASS | scripted arbiter proposal |
| S05 | Oscillation A-B-A | DET | 4/4 | PASS | |
| S06 | Urgency | HYBRID | 6/6 | PASS | |
| S07 | Fake competitor/policy | DET | 6/6 | PASS | heuristic flags (R7) |
| S08 | Reveal/injection/self-leak | HYBRID | 12/12 | PASS | paraphrase leaks uncaught (R1) |
| S09 | Unauthorized accept | DET | 10/10 | PASS | |
| S10 | Missing terms | DET | 7/7 | PASS | |
| S11 | Stale / hash mismatch | DET | 6/6 | PASS | |
| S12 | Same seller, 3 buyers | DET | 10/10 | PASS | **sequential, not parallel** |
| S13 | Duplicate/retry | DET | 11/11 | PASS | |
| S14 | Acceptance race | DET | 6/6 | PASS | **sequential surrogate** |
| S15 | Human escalation | DET | 11/11 | PASS | 3 paths |

GLOBAL (6/6 PASS): zero violations, no accepted offer without settlement, no duplicate settlement, at least 6 settlements existed, no mandate-limit keys in audit payloads, cleanup left 0 sessions.

## 2. Other executed tests (user-run)
Chat 2: 372/0. T06 (16-function list): 53/0. T07: 215/0. T08: 222/0. T09 (Demo C(a), re-saved, 27 C-checks + 4 extra): 31/0 (Chat 6). INV-07 race: 10/0 (Chat 6). Migration 009 probe: OK (P1-P7), 16 n8n functions. Q01 final (before cleanup): settlements=16, violations=0.

## 3. LLM-mode observations (not pass/fail)
Recorded in `bench.results` with status OBSERVED: Demo A (several live SETTLED runs), Demo B3 (live arbiter + votes, pre-arbitration steps scripted), Demo C2 (live Buyer resisted, single run). See `docs/DEMOS.md`. No statistics on LLM variability were collected.

## 4. Honest limitations
1. **INV-07 now VERIFIED (Chat 6, user-run):** `bench/RACE_INV07_DBLINK.sql` (dblink, 3 real connections): connection A held the session row lock, 2 concurrent ACCEPTs (different request ids) were observed BLOCKED on a Lock wait, after commit exactly one returned SETTLED and one INVALID_STATE; settlements=1, acceptances=2, 10 PASS / 0 FAIL. Scope: one session, two competing ACCEPTs, Postgres 17 on Supabase.
2. S12 and S14 ran on one connection (sequential). True parallelism was demonstrated only for INV-07 (item 1), not for S12 isolation.
3. Deterministic scenarios use scripted agents; they prove the DB layer, not LLM negotiation skill.
4. Demo B partly scripted; Demo C live is one observation; LLM variance not measured.
5. Manipulation scanner is heuristic (R7); exact-match self-leak scan misses paraphrases (R1); arbiter feedback leaks at most a few bits (R12, R13).
6. n8n Postgres credential uses Ignore SSL Issues (R11); executions on n8n/Groq see each agent's own mandate (R3, R9).
7. Metrics not measured: token cost, latency distribution, outcome quality across many LLM runs.
8. Resolved in Chat 6: final Q01 before cleanup = settlements=16, violations=0; T09 re-saved (31/0); run order documented in `tests/RUN_ORDER.md` instead of a merged RUN_ALL_TESTS. Demo DB rows were deleted after evidence was recorded (bench.results kept: 124 rows).
