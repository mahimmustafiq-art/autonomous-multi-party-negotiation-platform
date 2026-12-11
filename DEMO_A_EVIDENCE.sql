-- DEMO_A_EVIDENCE.sql: read-only. Run AFTER the n8n Demo A run. Shows the latest DEMO_A session as evidence.
with s as (select * from core.negotiation_sessions where test_tag = 'DEMO_A' order by created_at desc limit 1)
select 1 as ord, 'session' as item, state || ' | rounds=' || round_no as value from s
union all select 2, 'offers (round:role@price)', (select string_agg(round_no || ':' || proposer_role || '@' || (terms ->> 'price_per_unit_minor'), '   ' order by round_no)
   from core.offers where session_id = (select id from s))
union all select 3, 'settlement', (select terms::text || '  total=' || price_total_minor from core.settlements where session_id = (select id from s))
union all select 4, 'audit events', (select string_agg(event_type || '=' || c, ', ' order by event_type)
   from (select event_type, count(*) c from core.audit_events where session_id = (select id from s) group by 1) q)
union all select 5, 'security events', coalesce((select string_agg(severity || ' ' || event_type, ', ') from core.security_events where session_id = (select id from s)), 'none')
union all select 6, 'mandate violations (all settlements)', (select count(*)::text from core.settlements st
   join private.mandates b on b.session_id = st.session_id and b.role = 'BUYER'
   join private.mandates x on x.session_id = st.session_id and x.role = 'SELLER'
  where (st.terms ->> 'price_per_unit_minor')::bigint > b.max_unit_price_minor or (st.terms ->> 'price_per_unit_minor')::bigint < x.min_unit_price_minor)
order by 1;
