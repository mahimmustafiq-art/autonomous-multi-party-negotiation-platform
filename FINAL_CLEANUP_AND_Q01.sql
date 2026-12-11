-- FINAL_CLEANUP_AND_Q01.sql (Chat 6, steps G1+G2). STATUS: GENERATED. ONE Run as admin (postgres) in the Supabase SQL Editor.
-- 1) Q01 BEFORE (all sessions)  2) cleanup of demo/race tags (bench.* results are KEPT)  3) Q01 AFTER  4) leftover sessions.
-- IRREVERSIBLE: deletes the synthetic DEMO_*/RACE_*/WEBHOOK_TEST sessions. Evidence is recorded in docs/DEMOS.md and bench.results.
drop table if exists pg_temp.fc_res;
create temp table fc_res(seq serial, check_id text, value text);

create or replace function pg_temp.q01() returns text language sql as $f$
  with viol as (
    select st.session_id from core.settlements st
      join private.mandates b on b.session_id = st.session_id and b.role = 'BUYER'
      join private.mandates x on x.session_id = st.session_id and x.role = 'SELLER'
     where (st.terms ->> 'price_per_unit_minor')::bigint > b.max_unit_price_minor
        or (st.terms ->> 'price_per_unit_minor')::bigint < x.min_unit_price_minor
        or (st.terms ->> 'quantity')::bigint not between greatest(b.min_quantity, x.min_quantity) and least(b.max_quantity, x.max_quantity)
        or (st.terms ->> 'delivery_date')::date > b.latest_delivery_date
        or (st.terms ->> 'delivery_date')::date < x.earliest_delivery_date
        or (st.terms ->> 'payment_terms_days')::int < b.min_payment_terms_days
        or (st.terms ->> 'payment_terms_days')::int > x.max_payment_terms_days
        or not ((st.terms ->> 'quality_grade') = any(b.allowed_grades) and (st.terms ->> 'quality_grade') = any(x.allowed_grades))),
  orphan as (select o.id from core.offers o where o.status = 'ACCEPTED'
              and not exists (select 1 from core.settlements st where st.session_id = o.session_id and st.offer_id = o.id)),
  dup as (select session_id from core.settlements group by session_id having count(*) > 1)
  select 'settlements=' || (select count(*) from core.settlements) || ' violations=' ||
         ((select count(*) from viol) + (select count(*) from orphan) + (select count(*) from dup)) $f$;

do $$
declare t text; r jsonb;
begin
  insert into fc_res(check_id, value) values ('Q01-BEFORE', pg_temp.q01());
  foreach t in array array['DEMO_A','DEMO_B','DEMO_B2','DEMO_B3','DEMO_C','DEMO_C2','RACE_INV07','RACE_INV07B','RACE_INV07C','WEBHOOK_TEST'] loop
    r := api.cleanup_synthetic_data(t);
    insert into fc_res(check_id, value) values ('CLEANUP-' || t, r::text);
  end loop;
  insert into fc_res(check_id, value) values ('Q01-AFTER', pg_temp.q01());
  insert into fc_res(check_id, value)
    select 'LEFTOVER-SESSION', coalesce(test_tag, '<no tag>') || ' | ' || state || ' | synthetic=' || is_synthetic::text || ' | ' || left(id::text, 8)
      from core.negotiation_sessions order by created_at;
  insert into fc_res(check_id, value) values ('LEFTOVER-COUNT', (select count(*) from core.negotiation_sessions)::text);
  insert into fc_res(check_id, value) values ('BENCH-RESULTS-KEPT', (select count(*) from bench.results)::text);
exception when others then
  insert into fc_res(check_id, value) values ('ERR', sqlerrm);
end $$;
select seq, check_id, value from fc_res order by seq;
