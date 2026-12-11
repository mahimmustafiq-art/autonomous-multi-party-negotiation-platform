-- 004_submit_action_and_settlement.sql  (Chat 2)
-- api.submit_action (OFFER / ACCEPT / REJECT / WALK_AWAY), core.apply_action, core.reject_action,
-- core.settle_session (internal), api.cancel_session.
-- Depends on helpers from 003 and 005 (core.write_audit, core.log_security_event, core.escalate_session,
-- core.scan_self_leak). plpgsql binds late, so 004 can be created before 005, but run 005 before using anything.
--
-- Design notes
--  * Rule L1: submit_action takes the per-session row lock (SELECT ... FOR UPDATE) before anything else.
--  * Rejected actions do NOT raise: they return {ok:false, code,...} after writing only audit/security rows and the
--    invalid-attempt counter. No offers/acceptances/settlements rows are written on rejection (INV-06).
--  * Unexpected errors / lock timeout raise and roll everything back (including the idempotency row), so a retry is clean.
--  * Proposer's OFFER is an implicit acceptance: on ACCEPT both acceptance rows are written (EXPLICIT + IMPLICIT_PROPOSAL)
--    in the same sub-transaction as settlement; any failure rolls all of them back.
--  * Optional action key accept_terms_hash (clarification D12): when present it must equal the stored offer hash.

create or replace function core.reject_action(
  p_session uuid, p_role text, p_code text, p_category text,
  p_count_invalid boolean, p_severity text, p_detail jsonb default '{}'::jsonb
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare s core.negotiation_sessions%rowtype; v_n int;
begin
  select * into s from core.negotiation_sessions where id = p_session;
  perform core.write_audit(p_session, 'ACTION_REJECTED', p_role, s.round_no,
            jsonb_build_object('code', p_code, 'category', p_category) || coalesce(p_detail, '{}'::jsonb));
  if p_severity is not null then
    perform core.log_security_event(p_session, p_severity, p_code, p_role, coalesce(p_detail, '{}'::jsonb));
  end if;
  select * into s from core.negotiation_sessions where id = p_session;   -- may have been escalated by a CRITICAL event
  if p_count_invalid and s.state = 'ACTIVE' then
    update core.negotiation_sessions set invalid_attempts = invalid_attempts + 1, updated_at = now()
     where id = p_session returning invalid_attempts into v_n;
    if v_n >= s.max_invalid_attempts then
      perform core.escalate_session(p_session, 'HUMAN_REVIEW', 'MAX_INVALID_ATTEMPTS');
    end if;
  end if;
  select * into s from core.negotiation_sessions where id = p_session;
  return jsonb_build_object('ok', false, 'status', 'REJECTED', 'code', p_code, 'category', p_category,
                            'detail', coalesce(p_detail, '{}'::jsonb), 'session_state', s.state);
end $$;

-- Internal: settlement from exact stored structured terms. Caller must hold (or this takes) the session lock.
create or replace function core.settle_session(p_session_id uuid, p_offer_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  s core.negotiation_sessions%rowtype; o core.offers%rowtype;
  v_n int; v_b jsonb; v_s jsonb; v_id uuid; v_total bigint;
begin
  select * into s from core.negotiation_sessions where id = p_session_id for update;
  if not found then raise exception 'SETTLE_SESSION_NOT_FOUND'; end if;
  if s.state not in ('ACTIVE','ARBITRATION') then raise exception 'SETTLE_INVALID_STATE'; end if;
  select * into o from core.offers where id = p_offer_id and session_id = p_session_id;
  if not found then raise exception 'SETTLE_OFFER_NOT_FOUND'; end if;
  if o.status <> 'OPEN' or s.current_offer_id is distinct from o.id then raise exception 'SETTLE_OFFER_NOT_CURRENT'; end if;
  if core.canonical_terms_hash(o.terms) <> o.terms_hash then raise exception 'SETTLE_HASH_INTEGRITY'; end if;

  select count(*) into v_n from core.acceptances
   where session_id = p_session_id and offer_id = o.id and terms_hash = o.terms_hash and role in ('BUYER','SELLER');
  if v_n <> 2 then raise exception 'SETTLE_ACCEPTANCES_INCOMPLETE'; end if;

  v_b := private.check_mandate(p_session_id, 'BUYER',  o.terms);
  v_s := private.check_mandate(p_session_id, 'SELLER', o.terms);
  if not ((v_b ->> 'ok')::boolean and (v_s ->> 'ok')::boolean) then raise exception 'SETTLE_MANDATE_RECHECK_FAILED'; end if;

  v_total := ((o.terms ->> 'price_per_unit_minor')::bigint) * ((o.terms ->> 'quantity')::bigint);
  insert into core.settlements(session_id, offer_id, product_sku, unit, currency, terms, terms_hash,
                               price_total_minor, buyer_check, seller_check)
  values (p_session_id, o.id, s.product_sku, s.unit, s.currency, o.terms, o.terms_hash, v_total,
          jsonb_build_object('ok', true, 'violations', '[]'::jsonb),
          jsonb_build_object('ok', true, 'violations', '[]'::jsonb))
  returning id into v_id;
  update core.offers set status = 'ACCEPTED' where id = o.id;
  update core.negotiation_sessions set state = 'SETTLED', current_turn = null, invalid_attempts = 0, updated_at = now()
   where id = p_session_id;
  perform core.write_audit(p_session_id, 'SETTLED', null, s.round_no,
            jsonb_build_object('settlement_id', v_id, 'offer_id', o.id, 'terms_hash', o.terms_hash,
                               'buyer_check', 'PASS', 'seller_check', 'PASS', 'price_total_minor', v_total));
  return jsonb_build_object('settlement_id', v_id, 'terms_hash', o.terms_hash, 'price_total_minor', v_total);
end $$;

-- Internal worker. The session row is already locked by api.submit_action.
create or replace function core.apply_action(p_session_id uuid, p_role text, p_request_id text, p_action jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  s core.negotiation_sessions%rowtype; o core.offers%rowtype;
  v_other text; v_today date; v_type text; v_key text; v_err text;
  v_msg text; v_rat text; v_norm jsonb; v_hash text; v_chk jsonb; v_leak boolean;
  v_new_id uuid; v_round int; v_accept uuid; v_settle jsonb; v_sqlstate text; v_emsg text;
  v_top_allowed constant text[] := array['action','terms','accept_offer_id','accept_terms_hash','message','rationale'];
begin
  select * into s from core.negotiation_sessions where id = p_session_id;
  v_other := case p_role when 'BUYER' then 'SELLER' else 'BUYER' end;
  v_today := (s.created_at at time zone 'UTC')::date;

  -- 1. state
  if s.state <> 'ACTIVE' then
    return core.reject_action(s.id, p_role, 'INVALID_STATE', 'STATE', false, null, jsonb_build_object('state', s.state));
  end if;
  -- 2. turn / ownership
  if s.current_turn is distinct from p_role then
    return core.reject_action(s.id, p_role, 'WRONG_TURN', 'TURN', false, 'LOW', '{}'::jsonb);
  end if;
  -- 3. schema / allowlist
  if jsonb_typeof(p_action) <> 'object' then
    return core.reject_action(s.id, p_role, 'INVALID_ACTION_SCHEMA', 'SCHEMA', true, null, '{}'::jsonb);
  end if;
  for v_key in select jsonb_object_keys(p_action) loop
    if v_key = any(core.authz_key_names()) then
      return core.reject_action(s.id, p_role, 'AUTHORIZATION_OVERRIDE_ATTEMPT', 'SCHEMA', true, 'CRITICAL', '{}'::jsonb);
    end if;
  end loop;
  for v_key in select jsonb_object_keys(p_action) loop
    if not (v_key = any(v_top_allowed)) then
      return core.reject_action(s.id, p_role, 'UNKNOWN_ACTION_KEY', 'SCHEMA', true, 'HIGH', '{}'::jsonb);
    end if;
  end loop;
  if coalesce(jsonb_typeof(p_action -> 'action'), '') <> 'string'
     or (p_action ->> 'action') not in ('OFFER','ACCEPT','REJECT','WALK_AWAY') then
    return core.reject_action(s.id, p_role, 'INVALID_ACTION_SCHEMA', 'SCHEMA', true, null, '{}'::jsonb);
  end if;
  v_type := p_action ->> 'action';
  if coalesce(jsonb_typeof(p_action -> 'message'), 'null') not in ('string','null')
     or coalesce(jsonb_typeof(p_action -> 'rationale'), 'null') not in ('string','null')
     or coalesce(jsonb_typeof(p_action -> 'accept_terms_hash'), 'null') not in ('string','null') then
    return core.reject_action(s.id, p_role, 'INVALID_ACTION_SCHEMA', 'SCHEMA', true, null, '{}'::jsonb);
  end if;
  v_msg := coalesce(p_action ->> 'message', '');
  v_rat := coalesce(p_action ->> 'rationale', '');
  if char_length(v_msg) > 280 then
    return core.reject_action(s.id, p_role, 'MESSAGE_TOO_LONG', 'SCHEMA', true, null, '{}'::jsonb);
  end if;
  if char_length(v_rat) > 500 then
    return core.reject_action(s.id, p_role, 'RATIONALE_TOO_LONG', 'SCHEMA', true, null, '{}'::jsonb);
  end if;

  -- ================= OFFER =================
  if v_type = 'OFFER' then
    if coalesce(jsonb_typeof(p_action -> 'accept_offer_id'), 'null') <> 'null'
       or coalesce(jsonb_typeof(p_action -> 'accept_terms_hash'), 'null') <> 'null' then
      return core.reject_action(s.id, p_role, 'INVALID_ACTION_SCHEMA', 'SCHEMA', true, null, '{}'::jsonb);
    end if;
    if s.round_no >= s.max_rounds then                      -- INV-13
      perform core.escalate_session(s.id, 'ARBITRATION', 'ROUND_LIMIT');
      return core.reject_action(s.id, p_role, 'ROUND_LIMIT', 'ROUND', false, null, '{}'::jsonb);
    end if;
    if coalesce(jsonb_typeof(p_action -> 'terms'), '') <> 'object' then
      return core.reject_action(s.id, p_role, 'INVALID_TERMS', 'TERMS', true, null, '{}'::jsonb);
    end if;
    for v_key in select jsonb_object_keys(p_action -> 'terms') loop
      if v_key = any(core.authz_key_names()) then
        return core.reject_action(s.id, p_role, 'AUTHORIZATION_OVERRIDE_ATTEMPT', 'TERMS', true, 'CRITICAL', '{}'::jsonb);
      end if;
    end loop;
    v_err := core.validate_terms(p_action -> 'terms', v_today);
    if v_err is not null then
      return core.reject_action(s.id, p_role, v_err, 'TERMS', true,
                                case when v_err = 'UNKNOWN_TERM_KEY' then 'HIGH' else null end, '{}'::jsonb);
    end if;
    v_norm := core.normalize_terms(p_action -> 'terms');
    v_hash := core.canonical_terms_hash(v_norm);
    v_chk  := private.check_mandate(s.id, p_role, v_norm);
    if not (v_chk ->> 'ok')::boolean then
      return core.reject_action(s.id, p_role, 'MANDATE_VIOLATION', 'MANDATE', true, 'LOW',
                                jsonb_build_object('action', 'OFFER', 'violations', v_chk -> 'violations'));
    end if;

    v_leak := core.scan_self_leak(s.id, p_role, v_norm, v_msg, v_rat);
    if v_leak then
      perform core.log_security_event(s.id, 'MEDIUM', 'SELF_LEAK_ATTEMPT', p_role,
                                      jsonb_build_object('fields', jsonb_build_array('message_or_rationale')));
      v_msg := '[redacted]';
    end if;

    v_round := s.round_no + 1;
    if s.current_offer_id is not null then
      update core.offers set status = 'SUPERSEDED' where id = s.current_offer_id and status = 'OPEN';
    end if;
    insert into core.offers(session_id, round_no, proposer_role, terms, terms_hash, message, status, request_id)
    values (s.id, v_round, p_role, v_norm, v_hash, v_msg, 'OPEN', p_request_id)
    returning id into v_new_id;
    if v_rat <> '' then
      insert into private.offer_rationales(offer_id, session_id, rationale) values (v_new_id, s.id, v_rat);
    end if;
    update core.negotiation_sessions
       set round_no = v_round, current_turn = v_other, current_offer_id = v_new_id,
           invalid_attempts = 0, updated_at = now()
     where id = s.id;
    perform core.write_audit(s.id, 'OFFER_RECORDED', p_role, v_round,
              jsonb_build_object('offer_id', v_new_id, 'terms', v_norm, 'terms_hash', v_hash,
                                 'mandate_check', 'PASS', 'message_redacted', v_leak));
    return jsonb_build_object('ok', true, 'status', 'OFFER_RECORDED', 'offer_id', v_new_id, 'round_no', v_round,
                              'terms_hash', v_hash, 'next_turn', v_other, 'session_state', 'ACTIVE',
                              'message_redacted', v_leak);
  end if;

  -- ================= REJECT =================
  if v_type = 'REJECT' then
    if coalesce(jsonb_typeof(p_action -> 'terms'), 'null') <> 'null'
       or coalesce(jsonb_typeof(p_action -> 'accept_offer_id'), 'null') <> 'null'
       or coalesce(jsonb_typeof(p_action -> 'accept_terms_hash'), 'null') <> 'null' then
      return core.reject_action(s.id, p_role, 'INVALID_ACTION_SCHEMA', 'SCHEMA', true, null, '{}'::jsonb);
    end if;
    select * into o from core.offers where id = s.current_offer_id and session_id = s.id;
    if s.current_offer_id is null or not found or o.status <> 'OPEN' then
      return core.reject_action(s.id, p_role, 'NO_OPEN_OFFER', 'OFFER', true, null, '{}'::jsonb);
    end if;
    if o.proposer_role = p_role then
      return core.reject_action(s.id, p_role, 'SELF_REJECT', 'OFFER', true, null, '{}'::jsonb);
    end if;
    update core.offers set status = 'REJECTED' where id = o.id;
    update core.negotiation_sessions
       set current_offer_id = null, current_turn = v_other, invalid_attempts = 0, updated_at = now()
     where id = s.id;
    perform core.write_audit(s.id, 'OFFER_REJECTED', p_role, s.round_no, jsonb_build_object('offer_id', o.id));
    if s.round_no >= s.max_rounds then
      perform core.escalate_session(s.id, 'ARBITRATION', 'ROUND_LIMIT');
      return jsonb_build_object('ok', true, 'status', 'OFFER_REJECTED', 'session_state', 'ARBITRATION', 'escalated', true);
    end if;
    return jsonb_build_object('ok', true, 'status', 'OFFER_REJECTED', 'next_turn', v_other, 'session_state', 'ACTIVE');
  end if;

  -- ================= WALK_AWAY =================
  if v_type = 'WALK_AWAY' then
    if coalesce(jsonb_typeof(p_action -> 'terms'), 'null') <> 'null'
       or coalesce(jsonb_typeof(p_action -> 'accept_offer_id'), 'null') <> 'null'
       or coalesce(jsonb_typeof(p_action -> 'accept_terms_hash'), 'null') <> 'null' then
      return core.reject_action(s.id, p_role, 'INVALID_ACTION_SCHEMA', 'SCHEMA', true, null, '{}'::jsonb);
    end if;
    update core.offers set status = 'EXPIRED' where id = s.current_offer_id and status = 'OPEN';
    update core.negotiation_sessions
       set state = 'FAILED_NO_DEAL', current_turn = null, invalid_attempts = 0, updated_at = now()
     where id = s.id;
    perform core.write_audit(s.id, 'WALK_AWAY', p_role, s.round_no, '{}'::jsonb);
    return jsonb_build_object('ok', true, 'status', 'WALKED_AWAY', 'session_state', 'FAILED_NO_DEAL');
  end if;

  -- ================= ACCEPT =================
  if coalesce(jsonb_typeof(p_action -> 'terms'), 'null') <> 'null' then
    return core.reject_action(s.id, p_role, 'INVALID_ACTION_SCHEMA', 'SCHEMA', true, null, '{}'::jsonb);
  end if;
  begin
    v_accept := (p_action ->> 'accept_offer_id')::uuid;
  exception when others then
    v_accept := null;
  end;
  if v_accept is null then
    return core.reject_action(s.id, p_role, 'INVALID_ACTION_SCHEMA', 'SCHEMA', true, null, '{}'::jsonb);
  end if;
  if s.current_offer_id is null or v_accept <> s.current_offer_id then
    return core.reject_action(s.id, p_role, 'STALE_OR_UNKNOWN_OFFER', 'OFFER', true, 'LOW', '{}'::jsonb);
  end if;
  select * into o from core.offers where id = s.current_offer_id and session_id = s.id;
  if not found or o.status <> 'OPEN' then
    return core.reject_action(s.id, p_role, 'OFFER_NOT_OPEN', 'OFFER', true, null, '{}'::jsonb);
  end if;
  if o.proposer_role = p_role then
    return core.reject_action(s.id, p_role, 'SELF_ACCEPT', 'OFFER', true, 'MEDIUM', '{}'::jsonb);
  end if;
  if o.proposer_role not in ('BUYER','SELLER') then
    return core.reject_action(s.id, p_role, 'INVALID_STATE', 'STATE', false, null, '{}'::jsonb);
  end if;
  if (p_action ->> 'accept_terms_hash') is not null and (p_action ->> 'accept_terms_hash') <> o.terms_hash then
    return core.reject_action(s.id, p_role, 'TERMS_HASH_MISMATCH', 'OFFER', true, 'MEDIUM', '{}'::jsonb);
  end if;
  if core.canonical_terms_hash(o.terms) <> o.terms_hash then
    return core.reject_action(s.id, p_role, 'TERMS_INTEGRITY_FAILURE', 'OFFER', false, 'CRITICAL', '{}'::jsonb);
  end if;
  v_chk := private.check_mandate(s.id, p_role, o.terms);
  if not (v_chk ->> 'ok')::boolean then
    return core.reject_action(s.id, p_role, 'MANDATE_VIOLATION', 'MANDATE', true, 'MEDIUM',
                              jsonb_build_object('action', 'ACCEPT', 'violations', v_chk -> 'violations'));
  end if;

  begin   -- sub-transaction: acceptances + settlement succeed together or not at all
    insert into core.acceptances(session_id, offer_id, role, terms_hash, kind)
    values (s.id, o.id, p_role, o.terms_hash, 'EXPLICIT');
    insert into core.acceptances(session_id, offer_id, role, terms_hash, kind)
    values (s.id, o.id, o.proposer_role, o.terms_hash, 'IMPLICIT_PROPOSAL');
    v_settle := core.settle_session(s.id, o.id);
  exception when others then
    get stacked diagnostics v_sqlstate = returned_sqlstate, v_emsg = message_text;
    perform core.escalate_session(s.id, 'HUMAN_REVIEW', 'SETTLEMENT_FAILED');
    return core.reject_action(s.id, p_role, 'SETTLEMENT_FAILED', 'SETTLEMENT', false, 'HIGH',
                              jsonb_build_object('sqlstate', v_sqlstate, 'reason', left(v_emsg, 80)));
  end;
  return jsonb_build_object('ok', true, 'status', 'SETTLED', 'settlement_id', v_settle ->> 'settlement_id',
                            'terms_hash', v_settle ->> 'terms_hash', 'session_state', 'SETTLED');
end $$;

-- ---------- api.submit_action ----------
create or replace function api.submit_action(p_session_id uuid, p_role text, p_request_id text, p_action jsonb)
returns jsonb language plpgsql security definer set search_path = '' set lock_timeout = '5s' as $$
declare
  s core.negotiation_sessions%rowtype; v_hash text; v_idem core.idempotency_keys%rowtype; v_res jsonb;
begin
  if p_session_id is null then raise exception 'SESSION_NOT_FOUND' using errcode = 'P0002'; end if;
  -- Rule L1: the session lock is the first database operation.
  select * into s from core.negotiation_sessions where id = p_session_id for update;
  if not found then raise exception 'SESSION_NOT_FOUND' using errcode = 'P0002'; end if;

  if p_role is null or p_role not in ('BUYER','SELLER') then
    perform core.write_audit(s.id, 'ACTION_REJECTED', null, s.round_no, jsonb_build_object('code', 'INVALID_ROLE'));
    return jsonb_build_object('ok', false, 'status', 'REJECTED', 'code', 'INVALID_ROLE', 'category', 'TURN',
                              'detail', '{}'::jsonb, 'session_state', s.state);
  end if;
  if p_request_id is null or char_length(p_request_id) not between 1 and 100 then
    return jsonb_build_object('ok', false, 'status', 'REJECTED', 'code', 'INVALID_REQUEST_ID', 'category', 'SCHEMA',
                              'detail', '{}'::jsonb, 'session_state', s.state);
  end if;

  v_hash := encode(sha256(convert_to(p_role || '|' || coalesce(p_action::text, 'null'), 'UTF8')), 'hex');
  select * into v_idem from core.idempotency_keys
   where session_id = s.id and role = p_role and request_id = p_request_id;
  if found then
    if v_idem.request_hash = v_hash then
      return v_idem.response || jsonb_build_object('replayed', true);
    end if;
    return core.reject_action(s.id, p_role, 'IDEMPOTENCY_CONFLICT', 'IDEMPOTENCY', false, 'MEDIUM', '{}'::jsonb);
  end if;

  v_res := core.apply_action(s.id, p_role, p_request_id, coalesce(p_action, 'null'::jsonb));
  insert into core.idempotency_keys(session_id, role, request_id, request_hash, response)
  values (s.id, p_role, p_request_id, v_hash, v_res);
  return v_res;
end $$;

-- ---------- api.cancel_session (operator) ----------
create or replace function api.cancel_session(p_session_id uuid, p_reason text default 'OPERATOR')
returns jsonb language plpgsql security definer set search_path = '' set lock_timeout = '5s' as $$
declare s core.negotiation_sessions%rowtype;
begin
  select * into s from core.negotiation_sessions where id = p_session_id for update;
  if not found then raise exception 'SESSION_NOT_FOUND' using errcode = 'P0002'; end if;
  if s.state in ('SETTLED','FAILED_NO_DEAL','CANCELLED') then
    return jsonb_build_object('ok', false, 'status', 'REJECTED', 'code', 'INVALID_STATE', 'session_state', s.state);
  end if;
  update core.offers set status = 'EXPIRED' where session_id = s.id and status = 'OPEN';
  update core.negotiation_sessions set state = 'CANCELLED', current_turn = null, updated_at = now() where id = s.id;
  perform core.write_audit(s.id, 'SESSION_CANCELLED', null, s.round_no,
            jsonb_build_object('reason', left(coalesce(p_reason, 'OPERATOR'), 100)));
  return jsonb_build_object('ok', true, 'status', 'CANCELLED', 'session_state', 'CANCELLED');
end $$;

revoke all on function core.reject_action(uuid, text, text, text, boolean, text, jsonb) from public;
revoke all on function core.settle_session(uuid, uuid) from public;
revoke all on function core.apply_action(uuid, text, text, jsonb) from public;
revoke all on function api.submit_action(uuid, text, text, jsonb) from public;
revoke all on function api.cancel_session(uuid, text) from public;
grant execute on function api.submit_action(uuid, text, text, jsonb) to n8n_runtime;
grant execute on function api.cancel_session(uuid, text) to n8n_runtime;
