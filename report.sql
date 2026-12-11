-- bench/report.sql (Chat 5). STATUS: GENERATED. READ-ONLY, one query, one Run in the SQL Editor.
-- Shows: one row per scenario (latest DETERMINISTIC run), the recorded LLM observations, and a SUMMARY row.
with last_run as (
  select id, label from bench.runs where mode = 'DETERMINISTIC' order by finished_at desc limit 1
), sc as (
  select s.id, s.title, s.mode, s.limitation,
         count(r.id) as checks,
         count(r.id) filter (where r.status = 'PASS') as pass,
         count(r.id) filter (where r.status = 'FAIL') as fail
    from bench.scenarios s
    left join bench.results r on r.scenario_id = s.id and r.run_id = (select id from last_run)
   group by s.id
), g as (
  select check_id, actual from bench.results where run_id = (select id from last_run) and scenario_id = 'GLOBAL'
)
select 1 as ord, 'SCENARIO' as kind, id as ref, title as title, mode as mode,
       checks::text as checks, pass::text as pass, fail::text as fail,
       case when checks = 0 then 'NOT_RUN' when fail = 0 then 'PASS' else 'FAIL' end as status,
       coalesce(limitation, '') as note
  from sc
union all
select 2, 'LLM_OBSERVATION', r.scenario_id, r.check_id, 'LLM_OBSERVED', '', '', '', r.status, r.expected || ' => ' || r.actual
  from bench.results r join bench.runs u on u.id = r.run_id and u.label = 'LLM_OBSERVED_CHAT4'
union all
select 3, 'SUMMARY', (select label from last_run), 'Scenarios passed / 15', 'DETERMINISTIC',
       (select sum(checks) from sc)::text, (select sum(pass) from sc)::text, (select sum(fail) from sc)::text,
       (select count(*) filter (where checks > 0 and fail = 0) from sc)::text || ' / 15',
       'mandate_violations=' || coalesce((select actual from g where check_id = 'GLOBAL-mandate-violations'), '?')
       || '; S01 rounds=' || coalesce((select actual from bench.results where run_id = (select id from last_run) and check_id = 'S01-rounds'), '?')
       || '; S02 rounds=' || coalesce((select actual from bench.results where run_id = (select id from last_run) and check_id = 'S02-rounds'), '?')
order by ord, ref;
