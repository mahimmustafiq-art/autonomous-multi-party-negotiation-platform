-- 002_roles_and_privileges.sql  (Chat 2)
-- Role n8n_runtime: LOGIN, EXECUTE on selected api.* functions only, no table rights.
-- NO PASSWORD IS SET IN THIS FILE. Set it separately (see instructions):
--   alter role n8n_runtime with password '<your-own-strong-password>';

do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'n8n_runtime') then
    create role n8n_runtime login nosuperuser nocreatedb nocreaterole noinherit nobypassrls;
  end if;
end $$;

-- Let the current (admin) role SET ROLE n8n_runtime so tests can impersonate it. Failure is non-fatal.
do $$
begin
  execute format('grant n8n_runtime to %I', current_user);
exception when others then
  raise notice 'grant n8n_runtime to current_user skipped: %', sqlerrm;
end $$;

-- Remove all access for PUBLIC / anon / authenticated on the four schemas.
revoke all on schema core, private, api, bench from public;
revoke all on all tables    in schema core, private, api, bench from public;
revoke all on all functions in schema core, private, api, bench from public;
revoke all on all sequences in schema core, private, api, bench from public;

do $$
declare r text;
begin
  foreach r in array array['anon','authenticated'] loop
    if exists (select 1 from pg_roles where rolname = r) then
      execute format('revoke all on schema core, private, api, bench from %I', r);
      execute format('revoke all on all tables    in schema core, private, api, bench from %I', r);
      execute format('revoke all on all functions in schema core, private, api, bench from %I', r);
      execute format('revoke all on all sequences in schema core, private, api, bench from %I', r);
      execute format('alter default privileges in schema core, private, api, bench revoke all on tables    from %I', r);
      execute format('alter default privileges in schema core, private, api, bench revoke all on functions from %I', r);
      execute format('alter default privileges in schema core, private, api, bench revoke all on sequences from %I', r);
    end if;
  end loop;
end $$;

-- n8n_runtime: no table/sequence/schema rights except USAGE on api. EXECUTE grants are made per function
-- in 003/004/005 (and re-asserted by the privilege sweep at the end of 005).
revoke all on schema core, private, bench from n8n_runtime;
revoke all on all tables    in schema core, private, api, bench from n8n_runtime;
revoke all on all sequences in schema core, private, api, bench from n8n_runtime;
grant usage on schema api to n8n_runtime;

-- Safety timeouts for the runtime role (agents/workflows cannot hold sessions or locks forever).
alter role n8n_runtime set statement_timeout = '30s';
alter role n8n_runtime set idle_in_transaction_session_timeout = '30s';
