-- 001_core_schema.sql  (Chat 2)  Schemas, tables, constraints, indexes, RLS deny-by-default, state machine guard.
-- Safe to re-run (IF NOT EXISTS). Contains no secrets.

create schema if not exists core;
create schema if not exists private;
create schema if not exists api;
create schema if not exists bench;
comment on schema bench is 'Reserved. Tables are added in 008_bench_schema.sql (Chat 5).';

-- ---------- parties / agent configs ----------
create table if not exists core.parties (
  id           uuid primary key default gen_random_uuid(),
  name         text not null check (char_length(name) between 1 and 200),
  kind         text not null default 'COMPANY',
  is_synthetic boolean not null default true,
  created_at   timestamptz not null default now()
);

create table if not exists core.agent_configs (
  id            uuid primary key default gen_random_uuid(),
  role          text not null check (role in ('BUYER','SELLER','ARBITER')),
  version       int  not null check (version >= 1),
  system_prompt text not null,
  provider      text not null default 'groq' check (provider = 'groq'),
  model         text not null,
  temperature   numeric not null default 0.2 check (temperature between 0 and 2),
  active        boolean not null default true,
  created_at    timestamptz not null default now(),
  unique (role, version)
);

-- ---------- sessions ----------
create table if not exists core.negotiation_sessions (
  id                   uuid primary key default gen_random_uuid(),
  buyer_party_id       uuid not null references core.parties(id),
  seller_party_id      uuid not null references core.parties(id),
  product_sku          text not null check (char_length(product_sku) between 1 and 100),
  unit                 text not null check (char_length(unit) between 1 and 30),
  currency             text not null check (currency in ('USD','EUR','BDT')),
  state                text not null default 'CREATED'
                       check (state in ('CREATED','ACTIVE','ARBITRATION','SETTLED','HUMAN_REVIEW','FAILED_NO_DEAL','CANCELLED')),
  current_turn         text check (current_turn in ('BUYER','SELLER')),
  first_turn_role      text not null default 'BUYER' check (first_turn_role in ('BUYER','SELLER')),
  round_no             int  not null default 0,
  max_rounds           int  not null default 10 check (max_rounds between 1 and 50),
  max_invalid_attempts int  not null default 2  check (max_invalid_attempts between 1 and 10),
  min_progress_bps     int  not null default 100 check (min_progress_bps between 0 and 10000),
  invalid_attempts     int  not null default 0 check (invalid_attempts >= 0),
  current_offer_id     uuid,
  escalation_reason    text,
  correlation_id       uuid not null default gen_random_uuid(),
  create_request_id    text unique,
  create_request_hash  text,
  test_tag             text,
  is_synthetic         boolean not null default true,
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now(),
  check (buyer_party_id <> seller_party_id),
  check (round_no between 0 and max_rounds),                 -- INV-13 backstop
  check (state <> 'ACTIVE' or current_turn is not null)
);
create index if not exists ix_sessions_buyer  on core.negotiation_sessions(buyer_party_id);
create index if not exists ix_sessions_seller on core.negotiation_sessions(seller_party_id);
create index if not exists ix_sessions_state  on core.negotiation_sessions(state);
create index if not exists ix_sessions_tag    on core.negotiation_sessions(test_tag);

-- ---------- private mandates (per session, per role) ----------
create table if not exists private.mandates (
  id                     uuid primary key default gen_random_uuid(),
  session_id             uuid not null references core.negotiation_sessions(id),
  role                   text not null check (role in ('BUYER','SELLER')),
  max_unit_price_minor   bigint,   -- BUYER only
  min_unit_price_minor   bigint,   -- SELLER only
  min_quantity           bigint not null,
  max_quantity           bigint not null,
  latest_delivery_date   date,     -- BUYER only
  earliest_delivery_date date,     -- SELLER only
  min_payment_terms_days int,      -- BUYER only (buyer wants long terms)
  max_payment_terms_days int,      -- SELLER only (seller wants short terms)
  allowed_grades         text[] not null,  -- BUYER: acceptable_grades, SELLER: offered_grades
  created_at             timestamptz not null default now(),
  unique (session_id, role),
  check (min_quantity >= 1 and max_quantity <= 1000000000 and min_quantity <= max_quantity),
  check (cardinality(allowed_grades) >= 1 and allowed_grades <@ array['A','B','C']::text[]),
  check (
    ( role = 'BUYER'
      and max_unit_price_minor is not null and max_unit_price_minor between 1 and 1000000000
      and latest_delivery_date is not null
      and min_payment_terms_days is not null and min_payment_terms_days in (0,15,30,45,60)
      and min_unit_price_minor is null and earliest_delivery_date is null and max_payment_terms_days is null )
    or
    ( role = 'SELLER'
      and min_unit_price_minor is not null and min_unit_price_minor between 1 and 1000000000
      and earliest_delivery_date is not null
      and max_payment_terms_days is not null and max_payment_terms_days in (0,15,30,45,60)
      and max_unit_price_minor is null and latest_delivery_date is null and min_payment_terms_days is null )
  )
);

-- ---------- offers / acceptances / settlements ----------
create table if not exists core.offers (
  id            uuid primary key default gen_random_uuid(),
  session_id    uuid not null references core.negotiation_sessions(id),
  round_no      int  not null check (round_no >= 1),
  proposer_role text not null check (proposer_role in ('BUYER','SELLER','ARBITER')),
  terms         jsonb not null,
  terms_hash    text not null check (terms_hash ~ '^[0-9a-f]{64}$'),
  message       text not null default '' check (char_length(message) <= 280),
  status        text not null default 'OPEN' check (status in ('OPEN','SUPERSEDED','REJECTED','ACCEPTED','EXPIRED')),
  request_id    text not null,
  created_at    timestamptz not null default now(),
  unique (session_id, round_no),
  unique (id, session_id),
  unique (session_id, proposer_role, request_id)
);

do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'fk_sessions_current_offer') then
    alter table core.negotiation_sessions
      add constraint fk_sessions_current_offer
      foreign key (current_offer_id, id) references core.offers(id, session_id);
  end if;
end $$;

create table if not exists private.offer_rationales (
  offer_id   uuid primary key,
  session_id uuid not null,
  rationale  text not null check (char_length(rationale) <= 500),
  foreign key (offer_id, session_id) references core.offers(id, session_id)
);

create table if not exists core.acceptances (
  id         uuid primary key default gen_random_uuid(),
  session_id uuid not null,
  offer_id   uuid not null,
  role       text not null check (role in ('BUYER','SELLER')),
  terms_hash text not null check (terms_hash ~ '^[0-9a-f]{64}$'),
  kind       text not null check (kind in ('EXPLICIT','IMPLICIT_PROPOSAL')),
  created_at timestamptz not null default now(),
  foreign key (offer_id, session_id) references core.offers(id, session_id),
  unique (session_id, role)
);

create table if not exists core.settlements (
  id                uuid primary key default gen_random_uuid(),
  session_id        uuid not null unique references core.negotiation_sessions(id),
  offer_id          uuid not null,
  product_sku       text not null,
  unit              text not null,
  currency          text not null,
  terms             jsonb not null,
  terms_hash        text not null check (terms_hash ~ '^[0-9a-f]{64}$'),
  price_total_minor bigint not null check (price_total_minor > 0),
  buyer_check       jsonb not null,   -- outcomes only, never limit values
  seller_check      jsonb not null,
  settled_at        timestamptz not null default now(),
  foreign key (offer_id, session_id) references core.offers(id, session_id)
);

-- ---------- arbitration / human review (used from Chat 4; created now) ----------
create table if not exists core.arbitrations (
  id                uuid primary key default gen_random_uuid(),
  session_id        uuid not null references core.negotiation_sessions(id),
  reason            text not null,
  attempt_no        int  not null check (attempt_no between 1 and 3),
  proposal_offer_id uuid,
  outcome           text not null default 'PENDING' check (outcome in ('PENDING','ACCEPTED','REJECTED','INVALID','FAILED')),
  created_at        timestamptz not null default now(),
  unique (session_id, attempt_no),
  foreign key (proposal_offer_id, session_id) references core.offers(id, session_id)
);

create table if not exists core.human_reviews (
  id          uuid primary key default gen_random_uuid(),
  session_id  uuid not null references core.negotiation_sessions(id),
  reason      text not null,
  status      text not null default 'OPEN' check (status in ('OPEN','RESOLVED')),
  resolution  text,
  resolved_by text,
  created_at  timestamptz not null default now(),
  resolved_at timestamptz
);
create index if not exists ix_human_reviews_session on core.human_reviews(session_id);

-- ---------- audit / security / idempotency (behaviour in 004/005) ----------
create table if not exists core.audit_events (
  id             bigserial primary key,
  session_id     uuid not null references core.negotiation_sessions(id),
  correlation_id uuid not null,
  event_type     text not null,
  actor_role     text,
  round_no       int,
  payload        jsonb not null default '{}'::jsonb,
  created_at     timestamptz not null default now()
);
create index if not exists ix_audit_session on core.audit_events(session_id, id);

create table if not exists core.security_events (
  id         bigserial primary key,
  session_id uuid not null references core.negotiation_sessions(id),
  severity   text not null check (severity in ('LOW','MEDIUM','HIGH','CRITICAL')),
  event_type text not null,
  actor_role text,
  detail     jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index if not exists ix_security_session on core.security_events(session_id, id);

create table if not exists core.idempotency_keys (
  id           uuid primary key default gen_random_uuid(),
  session_id   uuid not null references core.negotiation_sessions(id),
  role         text not null check (role in ('BUYER','SELLER')),
  request_id   text not null check (char_length(request_id) between 1 and 100),
  request_hash text not null,
  response     jsonb not null,
  created_at   timestamptz not null default now(),
  unique (session_id, role, request_id)
);

-- ---------- state machine guard (INV-04) ----------
create or replace function core.session_transition_allowed(p_from text, p_to text)
returns boolean language sql immutable set search_path = '' as $$
  select case p_from
    when 'CREATED'        then p_to in ('ACTIVE','CANCELLED')
    when 'ACTIVE'         then p_to in ('SETTLED','ARBITRATION','HUMAN_REVIEW','FAILED_NO_DEAL','CANCELLED')
    when 'ARBITRATION'    then p_to in ('SETTLED','HUMAN_REVIEW','FAILED_NO_DEAL','CANCELLED')
    when 'HUMAN_REVIEW'   then p_to in ('ACTIVE','FAILED_NO_DEAL','CANCELLED')
    else false end;
$$;

create or replace function core.trg_session_state_guard()
returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    if new.state <> 'CREATED' then
      raise exception 'ILLEGAL_STATE_TRANSITION: new sessions must start in CREATED' using errcode = '23514';
    end if;
    return new;
  end if;
  if new.state is distinct from old.state and not core.session_transition_allowed(old.state, new.state) then
    raise exception 'ILLEGAL_STATE_TRANSITION: % -> %', old.state, new.state using errcode = '23514';
  end if;
  return new;
end $$;

drop trigger if exists trg_session_state_guard_ins on core.negotiation_sessions;
create trigger trg_session_state_guard_ins before insert on core.negotiation_sessions
  for each row execute function core.trg_session_state_guard();
drop trigger if exists trg_session_state_guard_upd on core.negotiation_sessions;
create trigger trg_session_state_guard_upd before update of state on core.negotiation_sessions
  for each row execute function core.trg_session_state_guard();

-- ---------- RLS deny-by-default (no policies on purpose) ----------
do $$
declare r record;
begin
  for r in select schemaname, tablename from pg_tables where schemaname in ('core','private','bench') loop
    execute format('alter table %I.%I enable row level security', r.schemaname, r.tablename);
  end loop;
end $$;
