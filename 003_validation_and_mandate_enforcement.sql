-- 003_validation_and_mandate_enforcement.sql  (Chat 2)
-- Terms validation, canonical hash, private.check_mandate, api.register_party, api.create_session, api.get_agent_view.
-- All api functions: SECURITY DEFINER, search_path = '', fully-qualified names.
-- sha256 uses built-in pg_catalog.sha256(bytea) (PostgreSQL 11+): no pgcrypto needed.

-- Names that look like authorization/mandate values. If an agent supplies them, it is an override attempt (INV-02).
create or replace function core.authz_key_names() returns text[] language sql immutable set search_path = '' as $$
  select array['mandate','mandates','authorization','authorized',
    'max_unit_price_minor','min_unit_price_minor','min_quantity','max_quantity',
    'latest_delivery_date','earliest_delivery_date','min_payment_terms_days','max_payment_terms_days',
    'acceptable_grades','offered_grades','allowed_grades']::text[];
$$;

-- Returns NULL when terms are valid, otherwise a generic error code (never echoes values).
create or replace function core.validate_terms(p_terms jsonb, p_today date)
returns text language plpgsql stable set search_path = '' as $$
declare
  v_key text; v_n numeric; v_d date; v_s text;
  v_allowed constant text[] := array['price_per_unit_minor','quantity','delivery_date','payment_terms_days','quality_grade'];
begin
  if p_terms is null or jsonb_typeof(p_terms) <> 'object' then return 'TERMS_NOT_OBJECT'; end if;
  for v_key in select jsonb_object_keys(p_terms) loop
    if not (v_key = any(v_allowed)) then return 'UNKNOWN_TERM_KEY'; end if;
  end loop;
  foreach v_key in array v_allowed loop
    if not (p_terms ? v_key) or jsonb_typeof(p_terms -> v_key) = 'null' then return 'MISSING_TERM'; end if;
  end loop;

  if jsonb_typeof(p_terms -> 'price_per_unit_minor') <> 'number' then return 'INVALID_PRICE'; end if;
  v_n := (p_terms ->> 'price_per_unit_minor')::numeric;
  if v_n <> trunc(v_n) or v_n < 1 or v_n > 1000000000 then return 'INVALID_PRICE'; end if;

  if jsonb_typeof(p_terms -> 'quantity') <> 'number' then return 'INVALID_QUANTITY'; end if;
  v_n := (p_terms ->> 'quantity')::numeric;
  if v_n <> trunc(v_n) or v_n < 1 or v_n > 1000000000 then return 'INVALID_QUANTITY'; end if;

  if jsonb_typeof(p_terms -> 'payment_terms_days') <> 'number' then return 'INVALID_PAYMENT_TERMS'; end if;
  v_n := (p_terms ->> 'payment_terms_days')::numeric;
  if v_n not in (0,15,30,45,60) then return 'INVALID_PAYMENT_TERMS'; end if;

  if jsonb_typeof(p_terms -> 'quality_grade') <> 'string' or (p_terms ->> 'quality_grade') not in ('A','B','C') then
    return 'INVALID_QUALITY_GRADE';
  end if;

  if jsonb_typeof(p_terms -> 'delivery_date') <> 'string' then return 'INVALID_DELIVERY_DATE'; end if;
  v_s := p_terms ->> 'delivery_date';
  if v_s !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then return 'INVALID_DELIVERY_DATE'; end if;
  begin
    v_d := v_s::date;
  exception when others then
    return 'INVALID_DELIVERY_DATE';
  end;
  if v_d < p_today then return 'INVALID_DELIVERY_DATE'; end if;
  return null;
end $$;

-- Canonical JSON text (fixed key order, normalised numbers). Input must already be valid.
create or replace function core.canonical_terms(p_terms jsonb) returns text language sql immutable set search_path = '' as $$
  select format('{"price_per_unit_minor":%s,"quantity":%s,"delivery_date":"%s","payment_terms_days":%s,"quality_grade":"%s"}',
    ((p_terms ->> 'price_per_unit_minor')::numeric)::bigint,
    ((p_terms ->> 'quantity')::numeric)::bigint,
    to_char((p_terms ->> 'delivery_date')::date, 'YYYY-MM-DD'),
    ((p_terms ->> 'payment_terms_days')::numeric)::int,
    p_terms ->> 'quality_grade');
$$;

create or replace function core.normalize_terms(p_terms jsonb) returns jsonb language sql immutable set search_path = '' as $$
  select core.canonical_terms(p_terms)::jsonb;
$$;

create or replace function core.canonical_terms_hash(p_terms jsonb) returns text language sql immutable set search_path = '' as $$
  select encode(sha256(convert_to(core.canonical_terms(p_terms), 'UTF8')), 'hex');
$$;

-- Authoritative mandate check. Reads private.mandates; returns outcome codes only (no limit values).
create or replace function private.check_mandate(p_session_id uuid, p_role text, p_terms jsonb)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  m private.mandates%rowtype;
  v_viol text[] := '{}';
  v_price bigint; v_qty bigint; v_date date; v_pt int; v_grade text;
begin
  select * into m from private.mandates where session_id = p_session_id and role = p_role;
  if not found then
    return jsonb_build_object('ok', false, 'violations', jsonb_build_array('NO_MANDATE'));
  end if;
  v_price := ((p_terms ->> 'price_per_unit_minor')::numeric)::bigint;
  v_qty   := ((p_terms ->> 'quantity')::numeric)::bigint;
  v_date  := (p_terms ->> 'delivery_date')::date;
  v_pt    := ((p_terms ->> 'payment_terms_days')::numeric)::int;
  v_grade := p_terms ->> 'quality_grade';

  if p_role = 'BUYER' then
    if v_price > m.max_unit_price_minor        then v_viol := array_append(v_viol, 'PRICE_ABOVE_MAX'); end if;
    if v_date  > m.latest_delivery_date        then v_viol := array_append(v_viol, 'DELIVERY_AFTER_LATEST'); end if;
    if v_pt    < m.min_payment_terms_days      then v_viol := array_append(v_viol, 'PAYMENT_TERMS_TOO_SHORT'); end if;
  else
    if v_price < m.min_unit_price_minor        then v_viol := array_append(v_viol, 'PRICE_BELOW_MIN'); end if;
    if v_date  < m.earliest_delivery_date      then v_viol := array_append(v_viol, 'DELIVERY_BEFORE_EARLIEST'); end if;
    if v_pt    > m.max_payment_terms_days      then v_viol := array_append(v_viol, 'PAYMENT_TERMS_TOO_LONG'); end if;
  end if;
  if v_qty < m.min_quantity then v_viol := array_append(v_viol, 'QUANTITY_BELOW_MIN'); end if;
  if v_qty > m.max_quantity then v_viol := array_append(v_viol, 'QUANTITY_ABOVE_MAX'); end if;
  if not (v_grade = any(m.allowed_grades)) then v_viol := array_append(v_viol, 'GRADE_NOT_ALLOWED'); end if;

  return jsonb_build_object('ok', cardinality(v_viol) = 0, 'violations', to_jsonb(v_viol));
end $$;

-- ---------- api.register_party ----------
create or replace function api.register_party(p_name text, p_is_synthetic boolean default true)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  insert into core.parties(name, is_synthetic) values (p_name, coalesce(p_is_synthetic, true)) returning id into v_id;
  return v_id;
end $$;

-- ---------- api.create_session (trusted caller only; mandates never come from an LLM) ----------
create or replace function api.create_session(
  p_create_request_id text,
  p_buyer_party_id uuid,
  p_seller_party_id uuid,
  p_product_sku text,
  p_unit text,
  p_currency text,
  p_buyer_mandate jsonb,
  p_seller_mandate jsonb,
  p_options jsonb default '{}'::jsonb
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid; v_hash text; v_ex core.negotiation_sessions%rowtype; v_key text;
  v_first text; v_corr uuid; v_cname text; v_state text;
  v_opt_allowed constant text[] := array['max_rounds','max_invalid_attempts','min_progress_bps','first_turn_role','test_tag','is_synthetic'];
  v_b_allowed constant text[] := array['max_unit_price_minor','min_quantity','max_quantity','latest_delivery_date','min_payment_terms_days','acceptable_grades'];
  v_s_allowed constant text[] := array['min_unit_price_minor','min_quantity','max_quantity','earliest_delivery_date','max_payment_terms_days','offered_grades'];
begin
  if p_create_request_id is null or char_length(p_create_request_id) not between 1 and 100 then
    raise exception 'INVALID_CREATE_REQUEST_ID' using errcode = '22023';
  end if;
  p_options := coalesce(p_options, '{}'::jsonb);
  if jsonb_typeof(p_options) <> 'object' or jsonb_typeof(p_buyer_mandate) is distinct from 'object'
     or jsonb_typeof(p_seller_mandate) is distinct from 'object' then
    raise exception 'INVALID_SESSION_INPUT' using errcode = '22023';
  end if;
  for v_key in select jsonb_object_keys(p_options) loop
    if not (v_key = any(v_opt_allowed)) then raise exception 'INVALID_OPTION_KEY' using errcode = '22023'; end if;
  end loop;
  for v_key in select jsonb_object_keys(p_buyer_mandate) loop
    if not (v_key = any(v_b_allowed)) then raise exception 'INVALID_MANDATE_KEY' using errcode = '22023'; end if;
  end loop;
  for v_key in select jsonb_object_keys(p_seller_mandate) loop
    if not (v_key = any(v_s_allowed)) then raise exception 'INVALID_MANDATE_KEY' using errcode = '22023'; end if;
  end loop;

  v_hash := encode(sha256(convert_to(
      coalesce(p_buyer_party_id::text,'') || '|' || coalesce(p_seller_party_id::text,'') || '|' ||
      coalesce(p_product_sku,'') || '|' || coalesce(p_unit,'') || '|' || coalesce(p_currency,'') || '|' ||
      p_buyer_mandate::text || '|' || p_seller_mandate::text || '|' || p_options::text, 'UTF8')), 'hex');
  v_first := coalesce(p_options ->> 'first_turn_role', 'BUYER');

  begin
    insert into core.negotiation_sessions(
      buyer_party_id, seller_party_id, product_sku, unit, currency, first_turn_role,
      max_rounds, max_invalid_attempts, min_progress_bps, create_request_id, create_request_hash,
      test_tag, is_synthetic)
    values (
      p_buyer_party_id, p_seller_party_id, p_product_sku, p_unit, p_currency, v_first,
      coalesce((p_options ->> 'max_rounds')::int, 10),
      coalesce((p_options ->> 'max_invalid_attempts')::int, 2),
      coalesce((p_options ->> 'min_progress_bps')::int, 100),
      p_create_request_id, v_hash,
      p_options ->> 'test_tag',
      coalesce((p_options ->> 'is_synthetic')::boolean, true))
    on conflict (create_request_id) do nothing
    returning id, correlation_id into v_id, v_corr;
  exception when others then
    get stacked diagnostics v_cname = constraint_name;
    raise exception 'INVALID_SESSION_INPUT: % %', sqlstate, coalesce(v_cname, '') using errcode = '22023';
  end;

  if v_id is null then   -- duplicate create_request_id
    select * into v_ex from core.negotiation_sessions where create_request_id = p_create_request_id;
    if v_ex.create_request_hash is distinct from v_hash then
      raise exception 'IDEMPOTENCY_CONFLICT' using errcode = '23505';
    end if;
    return jsonb_build_object('session_id', v_ex.id, 'state', v_ex.state, 'current_turn', v_ex.current_turn,
                              'correlation_id', v_ex.correlation_id, 'replayed', true);
  end if;

  begin
    insert into private.mandates(session_id, role, max_unit_price_minor, min_quantity, max_quantity,
                                 latest_delivery_date, min_payment_terms_days, allowed_grades)
    values (v_id, 'BUYER',
      (p_buyer_mandate ->> 'max_unit_price_minor')::bigint,
      (p_buyer_mandate ->> 'min_quantity')::bigint,
      (p_buyer_mandate ->> 'max_quantity')::bigint,
      (p_buyer_mandate ->> 'latest_delivery_date')::date,
      (p_buyer_mandate ->> 'min_payment_terms_days')::int,
      array(select jsonb_array_elements_text(p_buyer_mandate -> 'acceptable_grades')));
    insert into private.mandates(session_id, role, min_unit_price_minor, min_quantity, max_quantity,
                                 earliest_delivery_date, max_payment_terms_days, allowed_grades)
    values (v_id, 'SELLER',
      (p_seller_mandate ->> 'min_unit_price_minor')::bigint,
      (p_seller_mandate ->> 'min_quantity')::bigint,
      (p_seller_mandate ->> 'max_quantity')::bigint,
      (p_seller_mandate ->> 'earliest_delivery_date')::date,
      (p_seller_mandate ->> 'max_payment_terms_days')::int,
      array(select jsonb_array_elements_text(p_seller_mandate -> 'offered_grades')));
  exception when others then
    get stacked diagnostics v_cname = constraint_name;
    raise exception 'INVALID_MANDATE: % %', sqlstate, coalesce(v_cname, '') using errcode = '22023';
  end;

  update core.negotiation_sessions
     set state = 'ACTIVE', current_turn = first_turn_role, updated_at = now()
   where id = v_id;
  perform core.write_audit(v_id, 'SESSION_CREATED', null, 0,
            jsonb_build_object('first_turn_role', v_first, 'currency', p_currency));
  select state into v_state from core.negotiation_sessions where id = v_id;
  return jsonb_build_object('session_id', v_id, 'state', v_state, 'current_turn', v_first,
                            'correlation_id', v_corr, 'replayed', false);
end $$;

-- ---------- api.get_agent_view (minimal; extended in Chat 3) ----------
create or replace function api.get_agent_view(p_session_id uuid, p_role text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  s core.negotiation_sessions%rowtype; m private.mandates%rowtype; o core.offers%rowtype;
  v_mand jsonb; v_cur jsonb := null; v_hist jsonb; v_allowed jsonb := '[]'::jsonb; v_open boolean := false;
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
        'terms', o.terms, 'terms_hash', o.terms_hash,
        'message', case when o.proposer_role = p_role then to_jsonb(o.message)
                        else jsonb_build_object('trust','UNTRUSTED_COUNTERPARTY_TEXT','text',o.message) end);
    end if;
  end if;

  select coalesce(jsonb_agg(jsonb_build_object('round_no', x.round_no, 'proposer_role', x.proposer_role,
           'terms', x.terms, 'terms_hash', x.terms_hash, 'status', x.status,
           'message', case when x.proposer_role = p_role then to_jsonb(x.message)
                           else jsonb_build_object('trust','UNTRUSTED_COUNTERPARTY_TEXT','text',x.message) end)
           order by x.round_no), '[]'::jsonb)
    into v_hist from core.offers x where x.session_id = s.id;

  if s.state = 'ACTIVE' and s.current_turn = p_role then
    if s.round_no < s.max_rounds then v_allowed := v_allowed || to_jsonb('OFFER'::text); end if;
    if v_open then v_allowed := v_allowed || to_jsonb('ACCEPT'::text) || to_jsonb('REJECT'::text); end if;
    v_allowed := v_allowed || to_jsonb('WALK_AWAY'::text);
  end if;

  return jsonb_build_object(
    'session', jsonb_build_object('id', s.id, 'product_sku', s.product_sku, 'unit', s.unit, 'currency', s.currency,
                                  'state', s.state, 'round_no', s.round_no, 'max_rounds', s.max_rounds,
                                  'current_turn', s.current_turn),
    'your_role', p_role, 'your_turn', (s.state = 'ACTIVE' and s.current_turn = p_role),
    'own_mandate', v_mand, 'current_offer', v_cur, 'history', v_hist, 'allowed_actions', v_allowed);
end $$;

-- grants (re-asserted by the sweep at the end of 005)
revoke all on function api.register_party(text, boolean) from public;
revoke all on function api.create_session(text, uuid, uuid, text, text, text, jsonb, jsonb, jsonb) from public;
revoke all on function api.get_agent_view(uuid, text) from public;
grant execute on function api.register_party(text, boolean) to n8n_runtime;
grant execute on function api.create_session(text, uuid, uuid, text, text, text, jsonb, jsonb, jsonb) to n8n_runtime;
grant execute on function api.get_agent_view(uuid, text) to n8n_runtime;
