# TEST RUN ORDER (replaces RUN_ALL_TESTS.sql)

The Supabase SQL Editor cannot include other files, so each test is ONE Run of ONE file (admin/postgres). Order:

| # | File | Needs | Last user-run result |
|---|---|---|---|
| 0 | `T00_helpers.sql` (once) | 001-005 | helpers installed |
| 1 | `T01` ... `T05`, `T06_privileges_rounds.sql` | 001-007 | Chat 2: 372/0; T06 53/0 |
| 2 | `T07_progress_view_adversarial.sql` | 006, 006b | 215/0 |
| 3 | `T08_arbitration_settlement_isolation.sql` | 007 | 222/0 |
| 4 | `T09_demoC_manipulation.sql` | 006, 007 | 31/0 (27 C-checks + 4 extra), Chat 6 |
| 5 | `bench/RACE_INV07_DBLINK.sql` | 001-008, dblink, local connection string | 10/0 (2 blocked on lock, 1 SETTLED, 1 INVALID_STATE, settlements=1), Chat 6 |
| 6 | `bench/BENCH_RUN_DETERMINISTIC.sql`, then `bench/report.sql` | 008 | 121/0, 15/15 |
| 7 | `Q01_mandate_compliance_audit.sql` | any | run last; expect violations=0 |
| 8 | `cleanup.sql` / `select api.cleanup_synthetic_data('<TAG>')` | admin | only after evidence is recorded |

Notes: T01-T06 use tags T01-T06 and `cleanup.sql`; T07-T09, bench and race clean up after themselves. Never keep a connection string or password in a saved SQL file.
