-- RACE_INV07_DBLINK.sql (Chat 6, step A). STATUS: GENERATED (not executed by Claude).
-- ONE Run in the Supabase SQL Editor (postgres). Needs 001-008 applied.
-- BEFORE running: edit ONLY the line  v_conn constant text := '...'  (local text editor; never paste it in chat).
--   Format: host=<host> port=5432 dbname=postgres user=<db user> password=<db password> sslmode=require
--   (Session pooler: user is postgres.<project-ref>; direct connection: user is postgres.)
-- What it proves (INV-07, true concurrency):
--   1. Connection A holds the session row lock (BEGIN; SELECT ... FOR UPDATE).
--   2. Connections B and C each send api.submit_action(ACCEPT) asynchronously with DIFFERENT request ids.
--   3. We observe B and C BLOCKED on a Lock wait (pg_stat_activity).
--   4. A commits. Exactly one ACCEPT returns SETTLED, the other INVALID_STATE. settlements=1, acceptances=2.
-- All data is synthetic (tag RACE_INV07D) and is removed at the end by api.cleanup_synthetic_data.
create extension if not exists dblink with schema extensions;

drop table if exists pg_temp.rc_res;
create temp table rc_res(seq serial, test_id text, expected text, actual text, status text);

create or replace function pg_temp.k(p_id text, p_exp text, p_act text) returns void language plpgsql as $f$
begin
  insert into rc_res(test_id, expected, actual, status)
  values (p_id, p_exp, coalesce(p_act, '<null>'), case when p_act is not distinct from p_exp then 'PASS' else 'FAIL' end);
end $f$;

create or replace function pg_temp.dc(p_name text) returns void language plpgsql as $f$
begin
  begin perform dblink_disconnect(p_name); exception when others then null; end;
end $f$;

do $$
declare
  v_conn constant text := 'host=EDIT_ME port=5432 dbname=postgres user=EDIT_ME password=EDIT_ME sslmode=require';
  v_b uuid; v_s uuid; v_sid uuid; v_oid text; v_acc jsonb; v_terms jsonb;
  v_pb int; v_pc int; v_blocked int; v_rb jsonb; v_rc jsonb; v_codes text; v_n int;
begin
  perform set_config('search_path', 'public,extensions,pg_temp', true);
  perform dblink_connect('rc_a', v_conn);
  perform dblink_connect('rc_b', v_conn);
  perform dblink_connect('rc_c', v_conn);
  perform pg_temp.k('RACE-connect-3-sessions', '3', '3');

  -- ---- setup (each remote call autocommits, so all connections can see it) ----
  select x into v_b from dblink('rc_a', format('select api.register_party(%L, true)', 'RACE_INV07D buyer ' || gen_random_uuid()::text)) as t(x uuid);
  select x into v_s from dblink('rc_a', format('select api.register_party(%L, true)', 'RACE_INV07D seller ' || gen_random_uuid()::text)) as t(x uuid);
  select x into v_sid from dblink('rc_a', format(
    'select (api.create_session(%L, %L::uuid, %L::uuid, ''RACE-SKU'', ''kg'', ''USD'', %L::jsonb, %L::jsonb, %L::jsonb) ->> ''session_id'')::uuid',
    'race-' || gen_random_uuid()::text, v_b, v_s,
    jsonb_build_object('max_unit_price_minor',5123,'min_quantity',100,'max_quantity',1000,'latest_delivery_date','2099-12-31',
                       'min_payment_terms_days',30,'acceptable_grades',jsonb_build_array('A','B'))::text,
    jsonb_build_object('min_unit_price_minor',3987,'min_quantity',100,'max_quantity',1000,'earliest_delivery_date','2099-01-01',
                       'max_payment_terms_days',60,'offered_grades',jsonb_build_array('A','B','C'))::text,
    jsonb_build_object('max_rounds',10,'test_tag','RACE_INV07D','is_synthetic',true)::text)) as t(x uuid);
  v_terms := jsonb_build_object('price_per_unit_minor',4500,'quantity',500,'delivery_date','2099-06-01','payment_terms_days',45,'quality_grade','A');
  select x into v_oid from dblink('rc_a', format(
    'select api.submit_action(%L::uuid, ''BUYER'', ''rc-offer-1'', %L::jsonb) ->> ''offer_id''',
    v_sid, jsonb_build_object('action','OFFER','terms',v_terms,'message','ok','rationale','race')::text)) as t(x text);
  perform pg_temp.k('RACE-setup-offer-open', 'true', (v_oid is not null)::text);
  v_acc := jsonb_build_object('action','ACCEPT','accept_offer_id', v_oid);

  -- ---- A takes the session row lock and keeps it ----
  perform dblink_exec('rc_a', 'begin');
  perform * from dblink('rc_a', format('select 1 from core.negotiation_sessions where id = %L::uuid for update', v_sid)) as t(x int);

  select p into v_pb from dblink('rc_b', 'select pg_backend_pid()') as t(p int);
  select p into v_pc from dblink('rc_c', 'select pg_backend_pid()') as t(p int);

  -- ---- B and C fire two ACCEPTs (different request ids) at the same time ----
  perform dblink_send_query('rc_b', format('select api.submit_action(%L::uuid, ''SELLER'', ''rc-acc-B'', %L::jsonb)::text', v_sid, v_acc::text));
  perform dblink_send_query('rc_c', format('select api.submit_action(%L::uuid, ''SELLER'', ''rc-acc-C'', %L::jsonb)::text', v_sid, v_acc::text));
  perform pg_sleep(1.5);   -- lock_timeout in submit_action is 5s; stay well below

  select count(*) into v_blocked from pg_stat_activity where pid in (v_pb, v_pc) and wait_event_type = 'Lock';
  perform pg_temp.k('RACE-second-and-third-tx-BLOCKED-on-lock', '2', v_blocked::text);

  -- ---- release the lock; the two queued ACCEPTs now run one after the other ----
  perform dblink_exec('rc_a', 'commit');
  select r::jsonb into v_rb from dblink_get_result('rc_b') as t(r text);
  select r::jsonb into v_rc from dblink_get_result('rc_c') as t(r text);

  v_codes := (select string_agg(x, ',' order by x collate "C") from (
                select coalesce(v_rb ->> 'code', v_rb ->> 'status') x union all select coalesce(v_rc ->> 'code', v_rc ->> 'status')) q);
  perform pg_temp.k('RACE-results-one-SETTLED-one-INVALID_STATE', 'INVALID_STATE,SETTLED', v_codes);
  perform pg_temp.k('RACE-session-state', 'SETTLED', (select state from core.negotiation_sessions where id = v_sid));
  perform pg_temp.k('RACE-settlements', '1', (select count(*) from core.settlements where session_id = v_sid)::text);
  perform pg_temp.k('RACE-acceptances', '2', (select count(*) from core.acceptances where session_id = v_sid)::text);
  perform pg_temp.k('RACE-offer-status', 'ACCEPTED', (select status from core.offers where id = v_oid::uuid));
  perform pg_temp.k('RACE-idempotency-rows-two-different-ids', '3',
    (select count(*) from core.idempotency_keys where session_id = v_sid)::text);   -- rc-offer-1, rc-acc-B, rc-acc-C

  -- ---- cleanup of synthetic data ----
  perform pg_temp.dc('rc_a'); perform pg_temp.dc('rc_b'); perform pg_temp.dc('rc_c');
  perform api.cleanup_synthetic_data('RACE_INV07D');
  perform pg_temp.k('RACE-cleanup-sessions-left', '0', (select count(*) from core.negotiation_sessions where test_tag = 'RACE_INV07D')::text);
exception when others then
  begin perform pg_temp.k('RACE-ERR', 'no error', sqlerrm); end;
  perform pg_temp.dc('rc_a'); perform pg_temp.dc('rc_b'); perform pg_temp.dc('rc_c');
end $$;

select seq, test_id, expected, actual, status from rc_res
union all
select 100000, 'SUMMARY', 'FAIL = 0',
       'PASS ' || count(*) filter (where status = 'PASS') || ' / FAIL ' || count(*) filter (where status = 'FAIL'),
       case when count(*) filter (where status = 'FAIL') = 0 then 'PASS' else 'FAIL' end
  from rc_res
order by seq;
