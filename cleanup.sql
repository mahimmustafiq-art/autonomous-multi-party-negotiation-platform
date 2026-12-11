-- cleanup.sql  Deletes ALL synthetic data created by the tests (tags T01..T06) and, optionally, drops helper schema.
-- Run as the admin role (postgres) in the Supabase SQL Editor. Safe to run repeatedly.
select 'T01' as tag, api.cleanup_synthetic_data('T01') as result
union all select 'T02', api.cleanup_synthetic_data('T02')
union all select 'T03', api.cleanup_synthetic_data('T03')
union all select 'T04', api.cleanup_synthetic_data('T04')
union all select 'T05', api.cleanup_synthetic_data('T05')
union all select 'T06', api.cleanup_synthetic_data('T06');

-- Verify nothing synthetic is left for these tags (all counts should be 0):
select
  (select count(*) from core.negotiation_sessions where test_tag in ('T01','T02','T03','T04','T05','T06')) as sessions_left,
  (select count(*) from core.parties where name like 'T0_%') as parties_left;

-- Optional (leave helper functions installed if you will re-run tests):
-- drop schema tests cascade;
