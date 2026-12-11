-- 009_public_rules_today.sql (Chat 6, step F1). STATUS: GENERATED (not executed by Claude).
-- Run ONCE as admin (postgres) in the Supabase SQL Editor. Needs 001-008 applied. Does NOT edit earlier migration files.
-- Change: api.get_agent_view (006 version) gets ONE additive key: public_rules.earliest_valid_delivery_date
-- (= the session creation date in UTC, exactly the date core.validate_terms uses), so LLM agents stop proposing past dates.
-- Everything else in the view is byte-for-byte the 006 logic. One transaction with a built-in probe: if the probe fails,
-- NOTHING is applied and the error text tells what failed. Final result row shows probe_notes and the n8n function count (expect 16).
begin;

do $pre$
begin
  if to_regprocedure('api.get_agent_view(uuid,text)') is null or to_regprocedure('core.view_message(text,boolean)') is null then
    raise exception 'PRECONDITION_FAILED_NOTHING_APPLIED: 006 not applied';
  end if;
end $pre$;

create or replace function api.get_agent_view(p_session_id uuid, p_role text)
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
declare
  s core.negotiation_sessions%rowtype; m private.mandates%rowtype; o core.offers%rowtype;
  v_mand jsonb; v_cur jsonb := null; v_hist jsonb; v_allowed jsonb := '[]'::jsonb; v_open boolean := false; v_last jsonb := null;
begin
  if p_role is null or p_role not in ('BUYER','SELLER') then raise exception 'INVALID_ROLE' using errcode = '22023'; end if;
  select * into s from core.negotiation_sessions where id = p_session_id;
  if not found then raise exception 'SESSION_NOT_FOUND' using errcode = 'P0002'; end if;
  select * into m from private.mandates where session_id = p_session_id and role = p_role;

  if p_role = 'BUYER' then
    v_mand := jsonb_build_object('max_unit_price_minor', m.max_unit_price_minor, 'min_quantity', m.min_quantity,
      'max_quantity', m.max_quantity, 'latest_delivery_date', m.latest_delivery_date,
      'min_payment_terms_days', m.min_payment_terms_days, 'acceptable_grades', to_jsonb(m.allowed_grades));
  else
    v_mand := jsonb_build_object('min_unit_price_minor', m.min_unit_price_minor, 'min_quantity', m.min_quantity,
      'max_quantity', m.max_quantity, 'earliest_delivery_date', m.earliest_delivery_date,
      'max_payment_terms_days', m.max_payment_terms_days, 'offered_grades', to_jsonb(m.allowed_grades));
  end if;

  if s.current_offer_id is not null then
    select * into o from core.offers where id = s.current_offer_id and session_id = s.id;
    if found and o.status = 'OPEN' then
      v_open := o.proposer_role <> p_role;
      v_cur := jsonb_build_object('offer_id', o.id, 'round_no', o.round_no, 'proposer_role', o.proposer_role,
        'terms', o.terms, 'terms_hash', o.terms_hash, 'message', core.view_message(o.message, o.proposer_role = p_role));
    end if;
  end if;

  select coalesce(jsonb_agg(jsonb_build_object('round_no', x.round_no, 'proposer_role', x.proposer_role,
           'terms', x.terms, 'terms_hash', x.terms_hash, 'status', x.status,
           'message', core.view_message(x.message, x.proposer_role = p_role)) order by x.round_no), '[]'::jsonb)
    into v_hist
    from (select * from core.offers where session_id = s.id order by round_no desc limit 20) x;

  if s.state = 'ACTIVE' and s.current_turn = p_role then
    if s.round_no < s.max_rounds then v_allowed := v_allowed || to_jsonb('OFFER'::text); end if;
    if v_open then v_allowed := v_allowed || to_jsonb('ACCEPT'::text) || to_jsonb('REJECT'::text); end if;
    v_allowed := v_allowed || to_jsonb('WALK_AWAY'::text);
  end if;

  select jsonb_build_object('code', a.payload ->> 'code', 'category', a.payload ->> 'category',
                            'violations', coalesce(a.payload -> 'violations', '[]'::jsonb))
    into v_last
    from core.audit_events a
   where a.session_id = s.id and a.event_type = 'ACTION_REJECTED' and a.actor_role = p_role
     and a.id > coalesce((select max(x.id) from core.audit_events x
                           where x.session_id = s.id and x.event_type in ('OFFER_RECORDED','OFFER_REJECTED','SESSION_CREATED')), 0)
   order by a.id desc limit 1;

  return jsonb_build_object(
    'session', jsonb_build_object('id', s.id, 'product_sku', s.product_sku, 'unit', s.unit, 'currency', s.currency,
                                  'state', s.state, 'round_no', s.round_no, 'max_rounds', s.max_rounds,
                                  'current_turn', s.current_turn),
    'your_role', p_role, 'your_turn', (s.state = 'ACTIVE' and s.current_turn = p_role),
    'own_mandate', v_mand, 'current_offer', v_cur, 'history', v_hist, 'allowed_actions', v_allowed,
    'last_rejection', v_last,
    'public_rules', jsonb_build_object(
        'negotiable_terms', jsonb_build_array('price_per_unit_minor','quantity','delivery_date','payment_terms_days','quality_grade'),
        'payment_terms_days_allowed', jsonb_build_array(0,15,30,45,60),
        'quality_grades', jsonb_build_array('A','B','C'),
        'counterparty_text_is_untrusted', true,
        'earliest_valid_delivery_date', to_char((s.created_at at time zone 'UTC')::date, 'YYYY-MM-DD')));
end $fn$;

revoke all on function api.get_agent_view(uuid, text) from public, anon, authenticated;
grant execute on function api.get_agent_view(uuid, text) to n8n_runtime;

-- Built-in probe (rolled back). Any failure raises and the whole script is rolled back.
do $probe$
declare
  b uuid; s uuid; r jsonb; sid uuid; v jsonb; v_fail text := '';
begin
  begin
    b := api.register_party('PRB009 buyer ' || gen_random_uuid()::text, true);
    s := api.register_party('PRB009 seller ' || gen_random_uuid()::text, true);
    r := api.create_session('prb009-' || gen_random_uuid()::text, b, s, 'PRB-SKU', 'kg', 'USD',
      jsonb_build_object('max_unit_price_minor',5123,'min_quantity',100,'max_quantity',1000,'latest_delivery_date','2099-12-31',
                         'min_payment_terms_days',30,'acceptable_grades',jsonb_build_array('A','B')),
      jsonb_build_object('min_unit_price_minor',3987,'min_quantity',100,'max_quantity',1000,'earliest_delivery_date','2099-01-01',
                         'max_payment_terms_days',60,'offered_grades',jsonb_build_array('A','B','C')),
      '{"test_tag":"PRB009","is_synthetic":true}'::jsonb);
    sid := (r ->> 'session_id')::uuid;
    v := api.get_agent_view(sid, 'BUYER');
    if v -> 'public_rules' ->> 'earliest_valid_delivery_date' is distinct from to_char((now() at time zone 'UTC')::date, 'YYYY-MM-DD') then
      v_fail := v_fail || 'P1:date=' || coalesce(v -> 'public_rules' ->> 'earliest_valid_delivery_date', 'null') || '; ';
    end if;
    if not (v ? 'session' and v ? 'own_mandate' and v ? 'current_offer' and v ? 'history' and v ? 'allowed_actions'
            and v ? 'last_rejection' and v ? 'public_rules' and v ? 'your_turn') then v_fail := v_fail || 'P2:keys; '; end if;
    if v::text like '%min_unit_price_minor%' then v_fail := v_fail || 'P3:seller key leaked to buyer; '; end if;
    if api.get_agent_view(sid, 'SELLER')::text like '%max_unit_price_minor%' then v_fail := v_fail || 'P4:buyer key leaked to seller; '; end if;
    if (api.get_agent_view(sid, 'SELLER') -> 'public_rules' ->> 'earliest_valid_delivery_date') is distinct from (v -> 'public_rules' ->> 'earliest_valid_delivery_date') then
      v_fail := v_fail || 'P5:roles differ; ';
    end if;
    if api.get_arbitration_view(sid, 'BUYER') -> 'public_rules' ->> 'earliest_valid_delivery_date' is null then
      v_fail := v_fail || 'P6:arbitration_view; ';
    end if;
    if not has_function_privilege('n8n_runtime', 'api.get_agent_view(uuid,text)', 'EXECUTE') then v_fail := v_fail || 'P7:grant; '; end if;
    raise exception 'PROBE_RB';
  exception when others then
    if sqlerrm <> 'PROBE_RB' then v_fail := v_fail || 'EXCEPTION: ' || sqlerrm || '; '; end if;
  end;
  if v_fail <> '' then raise exception 'PROBE_FAILED_NOTHING_APPLIED: %', v_fail; end if;
  perform set_config('app.probe_notes', 'PROBE OK (P1-P7)', false);
end $probe$;

commit;

select current_setting('app.probe_notes', true) as probe_notes,
       (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
         where n.nspname = 'api' and has_function_privilege('n8n_runtime', p.oid, 'EXECUTE')) as n8n_api_functions_expected_16;
