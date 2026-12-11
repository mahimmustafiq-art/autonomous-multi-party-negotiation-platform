-- 005_audit_idempotency_immutability.sql  (Chat 2)
-- Audit + security-event writers, escalation hook, self-leak scan, immutability triggers,
-- synthetic-data cleanup function, final privilege sweep.

-- ---------- audit / security ----------
create or replace function core.write_audit(p_session uuid, p_type text, p_role text, p_round int, p_payload jsonb)
returns void language plpgsql security definer set search_path = '' as $$
begin
  insert into core.audit_events(session_id, correlation_id, event_type, actor_role, round_no, payload)
  select s.id, s.correlation_id, p_type, p_role, p_round, coalesce(p_payload, '{}'::jsonb)
    from core.negotiation_sessions s where s.id = p_session;
end $$;

-- CRITICAL events escalate the session to HUMAN_REVIEW (safe failure).
create or replace function core.log_security_event(p_session uuid, p_severity text, p_event_type text, p_actor text, p_detail jsonb)
returns void language plpgsql security definer set search_path = '' as $$
begin
  insert into core.security_events(session_id, severity, event_type, actor_role, detail)
  values (p_session, p_severity, p_event_type, p_actor, coalesce(p_detail, '{}'::jsonb));
  if p_severity = 'CRITICAL' then
    perform core.escalate_session(p_session, 'HUMAN_REVIEW', 'CRITICAL_SECURITY_EVENT');
  end if;
end $$;

-- Internal escalation hook. No-op when already in/after the target situation.
create or replace function core.escalate_session(p_session uuid, p_target text, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare s core.negotiation_sessions%rowtype;
begin
  if p_target not in ('ARBITRATION','HUMAN_REVIEW') then raise exception 'INVALID_ESCALATION_TARGET'; end if;
  select * into s from core.negotiation_sessions where id = p_session for update;
  if not found then raise exception 'SESSION_NOT_FOUND'; end if;
  if s.state in ('SETTLED','FAILED_NO_DEAL','CANCELLED','HUMAN_REVIEW') or s.state = p_target then return; end if;
  if p_target = 'ARBITRATION' and s.state <> 'ACTIVE' then return; end if;
  update core.negotiation_sessions
     set state = p_target, current_turn = null, escalation_reason = p_reason, updated_at = now()
   where id = p_session;
  if p_target = 'HUMAN_REVIEW' then
    insert into core.human_reviews(session_id, reason) values (p_session, p_reason);
  end if;
  perform core.write_audit(p_session, 'SESSION_ESCALATED', null, s.round_no,
            jsonb_build_object('target', p_target, 'reason', p_reason));
end $$;

-- ---------- self-leak scan (basic; paraphrases NOT caught = residual risk R1) ----------
-- Flags the proposer's own exact price limit or delivery-date limit appearing in message/rationale,
-- unless that value equals the value already offered publicly in the same offer.
create or replace function core.scan_self_leak(p_session uuid, p_role text, p_terms jsonb, p_message text, p_rationale text)
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare m private.mandates%rowtype; v_text text; v_limit text;
begin
  select * into m from private.mandates where session_id = p_session and role = p_role;
  if not found then return false; end if;
  v_text := coalesce(p_message, '') || ' ' || coalesce(p_rationale, '');
  v_limit := case p_role when 'BUYER' then m.max_unit_price_minor::text else m.min_unit_price_minor::text end;
  if v_limit <> (p_terms ->> 'price_per_unit_minor')
     and v_text ~ ('(^|[^0-9])' || v_limit || '([^0-9]|$)') then
    return true;
  end if;
  v_limit := to_char(case p_role when 'BUYER' then m.latest_delivery_date else m.earliest_delivery_date end, 'YYYY-MM-DD');
  if v_limit <> (p_terms ->> 'delivery_date') and position(v_limit in v_text) > 0 then
    return true;
  end if;
  return false;
end $$;

-- ---------- immutability (INV-11) ----------
-- Only the admin role, inside api.cleanup_synthetic_data (which sets app.allow_cleanup), may delete.
create or replace function core.cleanup_mode_active() returns boolean language sql stable set search_path = '' as $$
  select coalesce(current_setting('app.allow_cleanup', true), '') = 'on'
     and current_user in ('postgres','supabase_admin');
$$;

create or replace function core.trg_block_mutation() returns trigger language plpgsql set search_path = '' as $$
begin
  if core.cleanup_mode_active() then
    if tg_op = 'DELETE' then return old; elsif tg_op = 'UPDATE' then return new; else return null; end if;
  end if;
  raise exception 'IMMUTABLE_RECORD: % on %.% is not allowed', tg_op, tg_table_schema, tg_table_name using errcode = '42501';
end $$;

create or replace function core.trg_offers_guard() returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op = 'DELETE' then
    if core.cleanup_mode_active() then return old; end if;
    raise exception 'IMMUTABLE_RECORD: DELETE on core.offers is not allowed' using errcode = '42501';
  end if;
  if new.terms is distinct from old.terms or new.terms_hash is distinct from old.terms_hash
     or new.session_id is distinct from old.session_id or new.round_no is distinct from old.round_no
     or new.proposer_role is distinct from old.proposer_role or new.request_id is distinct from old.request_id
     or new.message is distinct from old.message then
    raise exception 'OFFER_IMMUTABLE_FIELD: only status may change' using errcode = '42501';
  end if;
  return new;
end $$;

do $$
declare t text;
begin
  foreach t in array array['settlements','audit_events','security_events','acceptances','idempotency_keys'] loop
    execute format('drop trigger if exists trg_immutable on core.%I', t);
    execute format('create trigger trg_immutable before update or delete on core.%I for each row execute function core.trg_block_mutation()', t);
    execute format('drop trigger if exists trg_no_truncate_%s on core.%I', t, t);
    execute format('create trigger trg_no_truncate_%s before truncate on core.%I for each statement execute function core.trg_block_mutation()', t, t);
  end loop;
end $$;

drop trigger if exists trg_offers_guard on core.offers;
create trigger trg_offers_guard before update or delete on core.offers for each row execute function core.trg_offers_guard();
drop trigger if exists trg_no_truncate_offers on core.offers;
create trigger trg_no_truncate_offers before truncate on core.offers for each statement execute function core.trg_block_mutation();

-- ---------- cleanup of synthetic data (admin only; NOT granted to n8n_runtime) ----------
create or replace function api.cleanup_synthetic_data(p_test_tag text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_ids uuid[]; v_ids2 uuid[]; v_sessions int; v_parties int;
begin
  if p_test_tag is null or char_length(p_test_tag) = 0 then raise exception 'TEST_TAG_REQUIRED'; end if;
  perform set_config('app.allow_cleanup', 'on', true);
  select coalesce(array_agg(id), '{}') into v_ids
    from core.negotiation_sessions where is_synthetic and test_tag like p_test_tag;
  update core.negotiation_sessions set current_offer_id = null where id = any(v_ids);
  delete from core.settlements        where session_id = any(v_ids);
  delete from core.acceptances        where session_id = any(v_ids);
  delete from private.offer_rationales where session_id = any(v_ids);
  delete from core.arbitrations       where session_id = any(v_ids);
  delete from core.offers             where session_id = any(v_ids);
  delete from core.human_reviews      where session_id = any(v_ids);
  delete from core.security_events    where session_id = any(v_ids);
  delete from core.audit_events       where session_id = any(v_ids);
  delete from core.idempotency_keys   where session_id = any(v_ids);
  delete from private.mandates        where session_id = any(v_ids);
  delete from core.negotiation_sessions where id = any(v_ids);
  get diagnostics v_sessions = row_count;
  delete from core.parties p
   where p.is_synthetic and p.name like p_test_tag || '%'
     and not exists (select 1 from core.negotiation_sessions s where s.buyer_party_id = p.id or s.seller_party_id = p.id);
  get diagnostics v_parties = row_count;
  perform set_config('app.allow_cleanup', 'off', true);
  return jsonb_build_object('sessions_deleted', v_sessions, 'parties_deleted', v_parties);
end $$;

-- ---------- final privilege sweep (re-asserted at the end of every migration set) ----------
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
grant execute on function api.register_party(text, boolean) to n8n_runtime;
grant execute on function api.create_session(text, uuid, uuid, text, text, text, jsonb, jsonb, jsonb) to n8n_runtime;
grant execute on function api.get_agent_view(uuid, text) to n8n_runtime;
grant execute on function api.submit_action(uuid, text, text, jsonb) to n8n_runtime;
grant execute on function api.cancel_session(uuid, text) to n8n_runtime;
-- api.cleanup_synthetic_data is intentionally NOT granted.
