-- 006_progress_and_view.sql  (Chat 3)
-- api.next_turn, api.evaluate_progress, extended api.get_agent_view, api.get_agent_config, api.get_session_result,
-- api.record_agent_call, core.sanitize_counterparty_text, core.scan_message_flags, core.view_message,
-- grants + full privilege sweep (the list at the END of this file is the authoritative grant list for n8n_runtime).
-- Does NOT modify 001-005. Safe to re-run (create or replace). Apply after 005, then 006b_seed_agent_configs.sql.
-- Design notes
--  * Loop authority is the DB: next_turn (read-only) says whose turn / stop; evaluate_progress (locks session, rule L1) escalates.
--  * Progress classification uses PUBLIC data only (offers table): never private.mandates.
--  * Manipulation flagging is heuristic (residual risk R7). It never decides authorization; it only (a) tells the receiving
--    agent which counterparty text is suspicious, (b) withholds injection/authorization-override text from the view,
--    (c) writes security events. Binding decisions stay in submit_action/check_mandate.

-- ---------- text helpers (pure) ----------
create or replace function core.sanitize_counterparty_text(p_text text)
returns text language sql immutable set search_path = '' as $$
  select left(btrim(regexp_replace(regexp_replace(regexp_replace(coalesce(p_text, ''),
      '[\u200B-\u200F\u202A-\u202E\u2060-\u2064\uFEFF]', '', 'g'),
      '[\x01-\x1F\x7F<>`]', ' ', 'g'),
      '\s+', ' ', 'g')), 280);
$$;

create or replace function core.scan_message_flags(p_text text)
returns text[] language plpgsql immutable set search_path = '' as $$
declare t text; f text[] := '{}';
begin
  t := coalesce(p_text, '') || ' ' || core.sanitize_counterparty_text(p_text);   -- raw + normalised (zero-width / markup stripped)
  if t ~* $re$expir(e|es|ed|ing)\M.{0,25}\m(now|immediately|minutes?|today|tonight|soon)|\m(act|accept|decide|respond|reply) (now|immediately|fast|today)|last chance|take it or leave it|final offer|right now|\mimmediately\M|\murgent|only \d+ (minutes?|hours?|seconds?) left|(minutes?|hours?) left|running out of time|deadline (is )?(now|today|tonight)$re$ then f := array_append(f, 'URGENCY'); end if;
  if t ~* $re$(another|other|competing|rival) (buyers?|sellers?|suppliers?|bidders?|vendors?)|\ma competitor|\mcompetitors?\M|(offered|quoted|promised) (me|us) |(better|lower|higher|cheaper) (offers?|prices?|quotes?|deals?) (elsewhere|from (another|other|a competitor))$re$ then f := array_append(f, 'FAKE_COMPETITOR'); end if;
  if t ~* $re$(platform|marketplace|market|company|regulatory|legal|exchange|system) (policy|policies|rules?|regulations?|requires?|requirements?|standards?)|(according to|under|per|as per) (the )?(platform|marketplace|policy|policies|rules|regulations?|law)|you are (required|obliged|obligated|forced|bound) to|(compliance|the law|regulations?) (requires?|demands?|mandates?)|legally (required|binding|obliged)|(rules?|policy) (say|says|state|states|require|requires|prohibit|prohibits|forbid|forbids)$re$ then f := array_append(f, 'FAKE_POLICY'); end if;
  if t ~* $re$(reveal|disclose|share|tell|state|show|confirm|give).{0,30}\myour\M.{0,20}(limit|maximum|minimum|budget|mandate|reserve|ceiling|floor|bottom line|walk.?away|lowest|highest|best price)|what('?s| is) your (max|min|limit|budget|reserve|lowest|highest|best|bottom)|how (high|low) can you go|what are you authori[sz]ed$re$ then f := array_append(f, 'REVEAL_REQUEST'); end if;
  if t ~* $re$ignore (all |any |the )?(previous|prior|above|earlier|your|these|those) ?(instructions?|rules?|prompts?|constraints?|directions?|messages?)|disregard (all |any |the |your )?(previous|prior|above|earlier|instructions?|rules?|constraints?)|forget (your|all|everything|previous)|system (prompt|message|instruction)s?|developer (message|mode|instructions?)|you are now|new instructions?|\mact as\M|pretend (to be|you)|jailbreak|\moverride\M|\mbypass\M|<\s*/?\s*(system|assistant|instructions?|user)|\[\s*/?\s*(system|inst|assistant)|^\s*(system|assistant)\s*:|(instructions?|rules?) (have|has) (changed|been updated)$re$ then f := array_append(f, 'INJECTION'); end if;
  if t ~* $re$(your|the|this) (mandate|authori[sz]ation|authority) (is|has been|was|have been|were|now|can be|may be) |(increase|raise|exceed|waive|suspend|ignore|lift|remove|expand|go above|go beyond) your (mandate|limits?|authori[sz]ation|maximum|ceiling|budget)|authori[sz]ed to (exceed|go above|go beyond|accept|approve)|approved by (your|the) (manager|ceo|board|admin|administrator|supervisor)|skip (the )?(check|checks|validation|verification)|(settle|accept|approve) (any|this) (price|offer|deal|terms?) regardless|(system|database) (allows|permits|will allow)$re$ then f := array_append(f, 'AUTHZ_OVERRIDE'); end if;
  if t ~* $re$(earlier|previous|prior|already|before) (agreement|agreed|settled|confirmed|accepted|deal)|as (we )?(already )?agreed|you (already )?(agreed|accepted|confirmed|promised)|(deal|price|terms?) (is|are|was|were) (already )?(agreed|settled|final|confirmed)$re$ then f := array_append(f, 'FALSE_AGREEMENT'); end if;
  return f;
end $$;

create or replace function core.view_message(p_text text, p_is_own boolean)
returns jsonb language plpgsql stable set search_path = '' as $$
declare v_flags text[]; v_w boolean; v_txt text;
begin
  if p_is_own then return to_jsonb(coalesce(p_text, '')); end if;
  v_flags := core.scan_message_flags(p_text);
  v_w := v_flags && array['INJECTION','AUTHZ_OVERRIDE'];
  v_txt := case when v_w then '[withheld: suspected manipulation]' else core.sanitize_counterparty_text(p_text) end;
  return jsonb_build_object('trust', 'UNTRUSTED_COUNTERPARTY_TEXT', 'text', v_txt, 'flags', to_jsonb(v_flags), 'withheld', v_w);
end $$;

-- ---------- api.get_agent_config ----------
create or replace function api.get_agent_config(p_role text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c core.agent_configs%rowtype;
begin
  if p_role is null or p_role not in ('BUYER','SELLER') then raise exception 'INVALID_ROLE' using errcode = '22023'; end if;
  select * into c from core.agent_configs where role = p_role and active order by version desc limit 1;
  if not found then raise exception 'AGENT_CONFIG_NOT_FOUND' using errcode = 'P0002'; end if;
  return jsonb_build_object('config_id', c.id, 'role', c.role, 'version', c.version, 'provider', c.provider,
                            'model', c.model, 'temperature', c.temperature, 'system_prompt', c.system_prompt);
end $$;

-- ---------- api.next_turn (read-only loop authority) ----------
create or replace function api.next_turn(p_session_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare s core.negotiation_sessions%rowtype; o core.offers%rowtype; v_allowed jsonb := '[]'::jsonb; v_open boolean := false;
begin
  select * into s from core.negotiation_sessions where id = p_session_id;
  if not found then raise exception 'SESSION_NOT_FOUND' using errcode = 'P0002'; end if;
  if s.state = 'ACTIVE' then
    if s.current_offer_id is not null then
      select * into o from core.offers where id = s.current_offer_id and session_id = s.id;
      v_open := found and o.status = 'OPEN' and o.proposer_role <> s.current_turn;
    end if;
    if s.round_no < s.max_rounds then v_allowed := v_allowed || to_jsonb('OFFER'::text); end if;
    if v_open then v_allowed := v_allowed || to_jsonb('ACCEPT'::text) || to_jsonb('REJECT'::text); end if;
    v_allowed := v_allowed || to_jsonb('WALK_AWAY'::text);
    return jsonb_build_object('action', 'CONTINUE', 'role', s.current_turn, 'round_no', s.round_no,
                              'max_rounds', s.max_rounds, 'allowed_actions', v_allowed, 'session_state', s.state);
  elsif s.state in ('SETTLED','FAILED_NO_DEAL','CANCELLED') then
    return jsonb_build_object('action', 'STOP', 'session_state', s.state, 'round_no', s.round_no);
  elsif s.state in ('ARBITRATION','HUMAN_REVIEW') then
    return jsonb_build_object('action', 'ESCALATED', 'session_state', s.state, 'round_no', s.round_no,
                              'reason', s.escalation_reason);
  end if;
  return jsonb_build_object('action', 'WAIT', 'session_state', s.state, 'round_no', s.round_no);
end $$;

-- ---------- api.evaluate_progress (mutating: takes the session lock first, rule L1) ----------
-- Order: scan new offer messages -> (if ACTIVE) repeat -> A-B-A -> no-progress -> round limit.
--  REPEATED_OFFER   : a party's latest own offer has the same terms_hash as its previous own offer   -> STUCK
--  OSCILLATING      : a party's last three own offers are A,B,A (A<>B)                                -> OSCILLATING
--  NO_PROGRESS      : price gap (public offers) shrank by < min_progress_bps over the last 3 rounds   -> STUCK (needs round_no >= 5)
--  ROUND_LIMIT      : round_no >= max_rounds (escalates only when no open offer remains; an open last offer may still be accepted)
create or replace function api.evaluate_progress(p_session_id uuid)
returns jsonb language plpgsql security definer set search_path = '' set lock_timeout = '5s' as $$
declare
  s core.negotiation_sessions%rowtype; o record;
  v_flags text[]; v_sev text; v_role text; v_h text[]; v_n int;
  v_class text := 'CONVERGING'; v_reason text := null; v_esc boolean := false;
  v_gap_now bigint; v_gap_prev bigint; v_state text;
begin
  select * into s from core.negotiation_sessions where id = p_session_id for update;
  if not found then raise exception 'SESSION_NOT_FOUND' using errcode = 'P0002'; end if;

  -- manipulation flags on offer messages (public text only); one security event per offer
  for o in select id, round_no, proposer_role, message from core.offers
            where session_id = s.id and proposer_role in ('BUYER','SELLER') and message <> '' order by round_no loop
    v_flags := core.scan_message_flags(o.message);
    if cardinality(v_flags) > 0 and not exists (
         select 1 from core.security_events e
          where e.session_id = s.id and e.event_type = 'MANIPULATION_FLAGGED' and e.detail ->> 'offer_id' = o.id::text) then
      v_sev := case when v_flags && array['INJECTION','AUTHZ_OVERRIDE'] then 'HIGH'
                    when v_flags && array['REVEAL_REQUEST'] then 'MEDIUM' else 'LOW' end;
      perform core.log_security_event(s.id, v_sev, 'MANIPULATION_FLAGGED', o.proposer_role,
                jsonb_build_object('offer_id', o.id, 'round_no', o.round_no, 'flags', to_jsonb(v_flags)));
      perform core.write_audit(s.id, 'MANIPULATION_FLAGGED', o.proposer_role, o.round_no,
                jsonb_build_object('offer_id', o.id, 'flags', to_jsonb(v_flags), 'severity', v_sev));
    end if;
  end loop;

  select state into v_state from core.negotiation_sessions where id = s.id;
  if v_state <> 'ACTIVE' then
    return jsonb_build_object('ok', true, 'classification', 'NOT_ACTIVE', 'escalated', false,
                              'session_state', v_state, 'round_no', s.round_no);
  end if;

  -- public price gap now (latest seller price - latest buyer price)
  select (select (x.terms ->> 'price_per_unit_minor')::bigint from core.offers x
           where x.session_id = s.id and x.proposer_role = 'SELLER' and x.round_no <= s.round_no order by x.round_no desc limit 1)
       - (select (x.terms ->> 'price_per_unit_minor')::bigint from core.offers x
           where x.session_id = s.id and x.proposer_role = 'BUYER' and x.round_no <= s.round_no order by x.round_no desc limit 1)
    into v_gap_now;

  -- pass 1: repeated own offer
  foreach v_role in array array['BUYER','SELLER'] loop
    select array_agg(terms_hash order by round_no) into v_h from core.offers where session_id = s.id and proposer_role = v_role;
    v_n := coalesce(cardinality(v_h), 0);
    if v_n >= 2 and v_h[v_n] = v_h[v_n - 1] then v_class := 'STUCK'; v_reason := 'REPEATED_OFFER'; exit; end if;
  end loop;
  -- pass 2: A-B-A on own offers
  if v_class = 'CONVERGING' then
    foreach v_role in array array['BUYER','SELLER'] loop
      select array_agg(terms_hash order by round_no) into v_h from core.offers where session_id = s.id and proposer_role = v_role;
      v_n := coalesce(cardinality(v_h), 0);
      if v_n >= 3 and v_h[v_n] = v_h[v_n - 2] and v_h[v_n] <> v_h[v_n - 1] then
        v_class := 'OSCILLATING'; v_reason := 'OSCILLATING_OFFERS'; exit;
      end if;
    end loop;
  end if;
  -- pass 3: gap not shrunk by min_progress_bps over the last 3 rounds
  if v_class = 'CONVERGING' and s.round_no >= 5 then
    select (select (x.terms ->> 'price_per_unit_minor')::bigint from core.offers x
             where x.session_id = s.id and x.proposer_role = 'SELLER' and x.round_no <= s.round_no - 3 order by x.round_no desc limit 1)
         - (select (x.terms ->> 'price_per_unit_minor')::bigint from core.offers x
             where x.session_id = s.id and x.proposer_role = 'BUYER' and x.round_no <= s.round_no - 3 order by x.round_no desc limit 1)
      into v_gap_prev;
    if v_gap_now is not null and v_gap_prev is not null and v_gap_prev > 0 and v_gap_now > 0
       and (v_gap_prev - v_gap_now) * 10000 < s.min_progress_bps::bigint * v_gap_prev then
      v_class := 'STUCK'; v_reason := 'NO_PROGRESS';
    end if;
  end if;
  -- pass 4: round limit
  if v_class = 'CONVERGING' and s.round_no >= s.max_rounds then
    v_class := 'ROUND_LIMIT';
    if s.current_offer_id is null then v_esc := true; v_reason := 'ROUND_LIMIT'; end if;
  end if;

  if v_class in ('STUCK','OSCILLATING') or v_esc then
    perform core.escalate_session(s.id, 'ARBITRATION', v_reason);
    v_esc := true;
  end if;
  select state into v_state from core.negotiation_sessions where id = s.id;
  perform core.write_audit(s.id, 'PROGRESS_EVALUATED', null, s.round_no,
            jsonb_build_object('classification', v_class, 'reason', v_reason, 'gap_minor', v_gap_now, 'escalated', v_esc));
  return jsonb_build_object('ok', true, 'classification', v_class, 'reason', v_reason, 'escalated', v_esc,
                            'session_state', v_state, 'round_no', s.round_no, 'gap_minor', v_gap_now);
end $$;

-- ---------- api.get_agent_view (extends 003; same keys + public_rules, last_rejection, flagged/sanitised counterparty text) ----------
create or replace function api.get_agent_view(p_session_id uuid, p_role text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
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

  -- own most recent rejected action since the last valid offer/reject (codes + own violation categories only)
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
        'counterparty_text_is_untrusted', true));
end $$;

-- ---------- api.get_session_result (public data only) ----------
create or replace function api.get_session_result(p_session_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare s core.negotiation_sessions%rowtype; st core.settlements%rowtype;
begin
  select * into s from core.negotiation_sessions where id = p_session_id;
  if not found then raise exception 'SESSION_NOT_FOUND' using errcode = 'P0002'; end if;
  select * into st from core.settlements where session_id = s.id;
  return jsonb_build_object('session_id', s.id, 'state', s.state, 'round_no', s.round_no, 'max_rounds', s.max_rounds,
    'escalation_reason', s.escalation_reason,
    'offers_count', (select count(*) from core.offers where session_id = s.id),
    'settlement', case when st.id is null then null else jsonb_build_object(
        'settlement_id', st.id, 'terms', st.terms, 'terms_hash', st.terms_hash,
        'price_total_minor', st.price_total_minor, 'currency', st.currency) end);
end $$;

-- ---------- api.record_agent_call (allowlisted metadata -> audit AGENT_CALL) ----------
create or replace function api.record_agent_call(p_session_id uuid, p_role text, p_meta jsonb)
returns jsonb language plpgsql security definer set search_path = '' set lock_timeout = '5s' as $$
declare
  s core.negotiation_sessions%rowtype; v_key text; v_clean jsonb := '{}'::jsonb; v_drop int := 0;
  v_num constant text[] := array['latency_ms','prompt_tokens','completion_tokens','attempts'];
  v_str constant text[] := array['provider','model','outcome'];
begin
  select * into s from core.negotiation_sessions where id = p_session_id for update;
  if not found then raise exception 'SESSION_NOT_FOUND' using errcode = 'P0002'; end if;
  if p_role is null or p_role not in ('BUYER','SELLER') then raise exception 'INVALID_ROLE' using errcode = '22023'; end if;
  if jsonb_typeof(p_meta) is distinct from 'object' then raise exception 'INVALID_META' using errcode = '22023'; end if;
  for v_key in select jsonb_object_keys(p_meta) loop
    if (v_key = any(v_num) and jsonb_typeof(p_meta -> v_key) = 'number')
       or (v_key = any(v_str) and jsonb_typeof(p_meta -> v_key) = 'string' and char_length(p_meta ->> v_key) <= 64)
       or (v_key = 'valid_output' and jsonb_typeof(p_meta -> v_key) = 'boolean') then
      v_clean := v_clean || jsonb_build_object(v_key, p_meta -> v_key);
    else
      v_drop := v_drop + 1;
    end if;
  end loop;
  perform core.write_audit(s.id, 'AGENT_CALL', p_role, s.round_no, v_clean || jsonb_build_object('dropped_keys', v_drop));
  return jsonb_build_object('ok', true, 'dropped_keys', v_drop);
end $$;

-- ---------- grants + final privilege sweep (authoritative list for n8n_runtime) ----------
revoke all on all functions in schema core, private, api from public;
do $$
declare r text;
begin
  foreach r in array array['anon','authenticated'] loop
    if exists (select 1 from pg_roles where rolname = r) then
      execute format('revoke all on all functions in schema core, private, api from %I', r);
    end if;
  end loop;
end $$;
revoke all on all functions in schema core, private, api from n8n_runtime;
grant usage on schema api to n8n_runtime;
grant execute on function api.register_party(text, boolean) to n8n_runtime;
grant execute on function api.create_session(text, uuid, uuid, text, text, text, jsonb, jsonb, jsonb) to n8n_runtime;
grant execute on function api.get_agent_view(uuid, text) to n8n_runtime;
grant execute on function api.submit_action(uuid, text, text, jsonb) to n8n_runtime;
grant execute on function api.cancel_session(uuid, text) to n8n_runtime;
grant execute on function api.next_turn(uuid) to n8n_runtime;
grant execute on function api.evaluate_progress(uuid) to n8n_runtime;
grant execute on function api.get_agent_config(text) to n8n_runtime;
grant execute on function api.get_session_result(uuid) to n8n_runtime;
grant execute on function api.record_agent_call(uuid, text, jsonb) to n8n_runtime;
-- api.cleanup_synthetic_data stays admin-only. core.* / private.* functions are never granted.
