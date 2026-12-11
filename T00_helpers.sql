-- T00_helpers.sql  Run ONCE before T01..T06. Creates schema "tests" with helper functions (no data).
create schema if not exists tests;

create or replace function tests.d(p_offset int) returns text language sql stable as $$
  select to_char(((now() at time zone 'UTC')::date + p_offset), 'YYYY-MM-DD');
$$;

create or replace function tests.terms(p_price bigint, p_qty bigint, p_days int, p_pt int, p_grade text) returns jsonb
language sql stable as $$
  select jsonb_build_object('price_per_unit_minor', p_price, 'quantity', p_qty, 'delivery_date', tests.d(p_days),
                            'payment_terms_days', p_pt, 'quality_grade', p_grade);
$$;

-- Default mandates. BUYER: price<=5000, qty 100..1000, delivery<=d+240, payment>=30, grades A,B
-- SELLER: price>=4000, qty 200..800, delivery>=d+30, payment<=45, grades A,B
create or replace function tests.default_buyer() returns jsonb language sql stable as $$
  select jsonb_build_object('max_unit_price_minor',5000,'min_quantity',100,'max_quantity',1000,
    'latest_delivery_date',tests.d(240),'min_payment_terms_days',30,'acceptable_grades',jsonb_build_array('A','B'));
$$;
create or replace function tests.default_seller() returns jsonb language sql stable as $$
  select jsonb_build_object('min_unit_price_minor',4000,'min_quantity',200,'max_quantity',800,
    'earliest_delivery_date',tests.d(30),'max_payment_terms_days',45,'offered_grades',jsonb_build_array('A','B'));
$$;

create or replace function tests.rec(p_id text, p_expected text, p_actual text) returns void language plpgsql as $$
begin
  insert into pg_temp.t_results(test_id, expected, actual, result)
  values (p_id, p_expected, p_actual, case when p_expected is not distinct from p_actual then 'PASS' else 'FAIL' end);
end $$;

-- New ACTIVE session via api.create_session (fresh parties). p_opts may set first_turn_role, max_rounds, ...
create or replace function tests.mk(p_tag text, p_opts jsonb default '{}'::jsonb, p_bmand jsonb default null, p_smand jsonb default null)
returns uuid language plpgsql as $$
declare b uuid; s uuid; r jsonb;
begin
  b := api.register_party(p_tag || '_BUYER');
  s := api.register_party(p_tag || '_SELLER');
  r := api.create_session(p_tag || '_' || gen_random_uuid()::text, b, s, 'SKU-TEST-1', 'kg', 'USD',
         coalesce(p_bmand, tests.default_buyer()), coalesce(p_smand, tests.default_seller()),
         jsonb_build_object('test_tag', p_tag) || coalesce(p_opts, '{}'::jsonb));
  return (r ->> 'session_id')::uuid;
end $$;

-- New session left in CREATED state (direct insert, no mandates).
create or replace function tests.mk_created(p_tag text) returns uuid language plpgsql as $$
declare b uuid; s uuid; v uuid;
begin
  b := api.register_party(p_tag || '_BUYER');
  s := api.register_party(p_tag || '_SELLER');
  insert into core.negotiation_sessions(buyer_party_id, seller_party_id, product_sku, unit, currency, test_tag)
  values (b, s, 'SKU-TEST-1', 'kg', 'USD', p_tag) returning id into v;
  return v;
end $$;

create or replace function tests.go(p_session uuid, p_role text, p_action jsonb) returns jsonb language sql as $$
  select api.submit_action(p_session, p_role, gen_random_uuid()::text, p_action);
$$;
create or replace function tests.offer(p_terms jsonb, p_msg text default null, p_rat text default null) returns jsonb language sql immutable as $$
  select jsonb_build_object('action','OFFER','terms',p_terms,'message',p_msg,'rationale',p_rat);
$$;
create or replace function tests.accept(p_offer_id text) returns jsonb language sql immutable as $$
  select jsonb_build_object('action','ACCEPT','accept_offer_id',p_offer_id);
$$;
create or replace function tests.outcome(r jsonb) returns text language sql immutable as $$
  select coalesce(r ->> 'code', r ->> 'status');
$$;
create or replace function tests.cnt(p_table text, p_session uuid) returns text language plpgsql as $$
declare n bigint;
begin
  execute format('select count(*) from %s where session_id = $1', p_table) into n using p_session;
  return n::text;
end $$;
-- True if the standalone number p_val appears in p_txt (UUID fragments / hex groups are not matched).
create or replace function tests.has_num(p_txt text, p_val text) returns boolean language sql immutable as $$
  select p_txt ~ ('(^|[^0-9a-fA-F-])' || p_val || '([^0-9a-fA-F-]|$)');
$$;
select 'T00 helpers installed' as status;
