-- T08_arbitration_settlement_isolation.sql (Chat 4). STATUS: GENERATED (not executed by Claude).
-- Standalone (no T00 needed). Needs 001-006, 006b, 007 applied. Synthetic data tag 'T08'; cleans up at the end.
-- Covers: static grants, Demo B dry-run, reject path / 3 failures -> HUMAN_REVIEW, resolve_human_review,
-- no-overlap termination, INV-08 (out-of-mandate arbiter proposals), INV-09 (same seller / 3 buyers), INV-10 replays.
-- If a section hits an unexpected error its rows roll back and one <SECTION>-ERR row appears (counts as FAIL).
drop table if exists pg_temp.t08_res;
create temp table t08_res(seq serial, test_id text, expected text, actual text, status text);

create or replace function pg_temp.k(p_id text, p_exp text, p_act text) returns void language plpgsql as $f$
begin
  insert into t08_res(test_id, expected, actual, status)
  values (p_id, p_exp, coalesce(p_act, '<null>'), case when p_act is not distinct from p_exp then 'PASS' else 'FAIL' end);
end $f$;

create or replace function pg_temp.n(p_table text, p_sid uuid) returns text language plpgsql as $f$
declare v bigint;
begin execute format('select count(*) from %s where session_id = $1', p_table) into v using p_sid; return v::text; end $f$;

create or replace function pg_temp.has(p_txt text, p_num text) returns boolean language sql immutable as $f$
  select p_txt ~ ('(^|[^0-9a-fA-F-])' || p_num || '([^0-9a-fA-F-]|$)') $f$;

create or replace function pg_temp.mk(p_max_rounds int default 10, p_bm jsonb default '{}'::jsonb, p_sm jsonb default '{}'::jsonb, p_seller uuid default null)
returns uuid language plpgsql as $f$
declare b uuid; s uuid; r jsonb;
begin
  b := api.register_party('T08 buyer ' || gen_random_uuid()::text, true);
  s := coalesce(p_seller, api.register_party('T08 seller ' || gen_random_uuid()::text, true));
  r := api.create_session('t08-' || gen_random_uuid()::text, b, s, 'T08-SKU', 'kg', 'USD',
    jsonb_build_object('max_unit_price_minor',5123,'min_quantity',100,'max_quantity',1000,'latest_delivery_date','2099-12-31',
                       'min_payment_terms_days',30,'acceptable_grades',jsonb_build_array('A','B')) || p_bm,
    jsonb_build_object('min_unit_price_minor',3987,'min_quantity',100,'max_quantity',1000,'earliest_delivery_date','2099-01-01',
                       'max_payment_terms_days',60,'offered_grades',jsonb_build_array('A','B','C')) || p_sm,
    jsonb_build_object('max_rounds', p_max_rounds, 'test_tag', 'T08', 'is_synthetic', true));
  return (r ->> 'session_id')::uuid;
end $f$;

create or replace function pg_temp.tr(p_price bigint, p_qty int default 500, p_d text default '2099-06-01', p_pt int default 45, p_g text default 'A')
returns jsonb language sql as $f$
  select jsonb_build_object('price_per_unit_minor', p_price, 'quantity', p_qty, 'delivery_date', p_d, 'payment_terms_days', p_pt, 'quality_grade', p_g) $f$;

create or replace function pg_temp.sub(p_s uuid, p_role text, p_a jsonb) returns jsonb language sql as $f$
  select api.submit_action(p_s, p_role, 'T08-' || gen_random_uuid()::text, p_a) $f$;

-- session pushed into ARBITRATION via round limit (max_rounds = 1: BUYER offers 4000, SELLER rejects)
create or replace function pg_temp.arb(p_bm jsonb default '{}'::jsonb, p_sm jsonb default '{}'::jsonb, p_seller uuid default null)
returns uuid language plpgsql as $f$
declare s uuid;
begin
  s := pg_temp.mk(1, p_bm, p_sm, p_seller);
  perform pg_temp.sub(s, 'BUYER', jsonb_build_object('action','OFFER','terms',pg_temp.tr(4000),'message','ok','rationale','t08'));
  perform pg_temp.sub(s, 'SELLER', jsonb_build_object('action','REJECT','message','no','rationale','t08'));
  return s;
end $f$;

create or replace function pg_temp.pr(p_s uuid, p_rid text, p_terms jsonb) returns jsonb language sql as $f$
  select api.submit_arbiter_proposal(p_s, p_rid, jsonb_build_object('action','PROPOSE','terms',p_terms,'message','x','rationale','y'), '{}'::jsonb) $f$;
create or replace function pg_temp.va(p_s uuid, p_role text, p_rid text, p_act text) returns jsonb language sql as $f$
  select api.submit_arbitration_response(p_s, p_role, p_rid, jsonb_build_object('action', p_act)) $f$;

-- ================= A. static =================
do $$
declare v jsonb;
begin
  perform pg_temp.k('T08-A01','arbitration_step,cancel_session,create_session,evaluate_progress,get_agent_config,get_agent_view,get_arbiter_config,get_arbiter_view,get_arbitration_view,get_session_result,next_turn,record_agent_call,register_party,submit_action,submit_arbiter_proposal,submit_arbitration_response',
    (select string_agg(p.proname, ',' order by p.proname::text collate "C") from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'api' and has_function_privilege('n8n_runtime', p.oid, 'EXECUTE')));
  perform pg_temp.k('T08-A02','false', has_function_privilege('n8n_runtime','api.resolve_human_review(uuid,text,text,text)','EXECUTE')::text);
  perform pg_temp.k('T08-A03','false', has_function_privilege('n8n_runtime','api.cleanup_synthetic_data(text)','EXECUTE')::text);
  perform pg_temp.k('T08-A04','0', ((has_function_privilege('n8n_runtime','core.mandates_overlap(uuid)','EXECUTE'))::int
     + (has_function_privilege('n8n_runtime','core.has_authz_key(jsonb)','EXECUTE'))::int
     + (has_function_privilege('n8n_runtime','core.votes_immutable()','EXECUTE'))::int)::text);
  perform pg_temp.k('T08-A05','false', has_table_privilege('n8n_runtime','core.arbitration_votes','SELECT,INSERT,UPDATE,DELETE')::text);
  perform pg_temp.k('T08-A06','true', (select relrowsecurity::text from pg_class where oid = 'core.arbitration_votes'::regclass));
  perform pg_temp.k('T08-A07','0', (select count(*) from pg_roles r where r.rolname in ('anon','authenticated')
     and (has_function_privilege(r.rolname,'api.submit_arbiter_proposal(uuid,text,jsonb,jsonb)','EXECUTE')
       or has_function_privilege(r.rolname,'api.resolve_human_review(uuid,text,text,text)','EXECUTE')))::text);
  v := api.get_arbiter_config();
  perform pg_temp.k('T08-A08','ARBITER', v ->> 'role');
  perform pg_temp.k('T08-A09','openai/gpt-oss-120b', v ->> 'model');
exception when others then perform pg_temp.k('T08-A-ERR','no error', sqlerrm);
end $$;

-- ================= B. Demo B dry run (scripted arbiter) =================
do $$
declare s uuid; r jsonb; r2 jsonb; v jsonb; st jsonb; o uuid; e text;
begin
  s := pg_temp.arb();
  perform pg_temp.k('T08-B01','ARBITRATION', (select state from core.negotiation_sessions where id = s));
  perform pg_temp.k('T08-B02','ROUND_LIMIT', (select escalation_reason from core.negotiation_sessions where id = s));
  st := api.arbitration_step(s);
  perform pg_temp.k('T08-B03','PROPOSE', st ->> 'action');
  perform pg_temp.k('T08-B04','1', st ->> 'attempt_no');
  v := api.get_arbiter_view(s);
  perform pg_temp.k('T08-B05','ARBITER', v ->> 'your_role');
  perform pg_temp.k('T08-B06','true', ((v -> 'allowed_actions') @> '["PROPOSE","ESCALATE_HUMAN"]'::jsonb)::text);
  perform pg_temp.k('T08-B07','false', (pg_temp.has(v::text,'5123') or pg_temp.has(v::text,'3987') or v::text like '%unit_price_minor%mandate%')::text);
  perform pg_temp.k('T08-B08','false', ((v -> 'history' -> 0) ? 'message')::text);
  perform pg_temp.k('T08-B09','1', jsonb_array_length(v -> 'history')::text);
  -- attempt 1: out of mandate
  r := pg_temp.pr(s, 'b-p1', pg_temp.tr(6000));
  perform pg_temp.k('T08-B10','PROPOSAL_NOT_ACCEPTABLE', r ->> 'code');
  perform pg_temp.k('T08-B11','0', (select count(*) from core.offers where session_id = s and proposer_role = 'ARBITER')::text);
  perform pg_temp.k('T08-B12','false', (pg_temp.has(r::text,'5123') or pg_temp.has(r::text,'3987') or r ? 'violations')::text);
  perform pg_temp.k('T08-B13','2', r ->> 'attempts_remaining');
  st := api.arbitration_step(s);
  perform pg_temp.k('T08-B14','2', st ->> 'attempt_no');
  -- attempt 2: valid
  r := pg_temp.pr(s, 'b-p2', pg_temp.tr(4500));
  perform pg_temp.k('T08-B15','PROPOSAL_RECORDED', r ->> 'code');
  o := (r ->> 'offer_id')::uuid;
  perform pg_temp.k('T08-B16','ARBITER', (select proposer_role from core.offers where id = o));
  perform pg_temp.k('T08-B17','3', (select round_no::text from core.offers where id = o));
  perform pg_temp.k('T08-B18','OPEN', (select status from core.offers where id = o));
  perform pg_temp.k('T08-B19','true', ((select current_offer_id from core.negotiation_sessions where id = s) = o)::text);
  st := api.arbitration_step(s);
  perform pg_temp.k('T08-B20','VOTE', st ->> 'action');
  perform pg_temp.k('T08-B21','BUYER', st ->> 'role');
  v := api.get_arbitration_view(s, 'BUYER');
  perform pg_temp.k('T08-B22','true', ((v -> 'allowed_actions') @> '["ACCEPT","REJECT"]'::jsonb)::text);
  perform pg_temp.k('T08-B23','ARBITER', v -> 'current_offer' ->> 'proposer_role');
  perform pg_temp.k('T08-B24','VOTE', v -> 'arbitration' ->> 'mode');
  perform pg_temp.k('T08-B25','[]', (api.get_arbitration_view(s, 'SELLER') -> 'allowed_actions')::text);
  r := pg_temp.va(s, 'SELLER', 'b-v0', 'ACCEPT');
  perform pg_temp.k('T08-B26','WRONG_TURN', r ->> 'code');
  perform pg_temp.k('T08-B27','0', pg_temp.n('core.arbitration_votes', s));
  r := pg_temp.va(s, 'BUYER', 'b-v1', 'ACCEPT');
  perform pg_temp.k('T08-B28','VOTE_RECORDED', r ->> 'code');
  perform pg_temp.k('T08-B29','0', pg_temp.n('core.acceptances', s));
  perform pg_temp.k('T08-B30','0', pg_temp.n('core.settlements', s));
  st := api.arbitration_step(s);
  perform pg_temp.k('T08-B31','SELLER', st ->> 'role');
  r := pg_temp.va(s, 'SELLER', 'b-v2', 'ACCEPT');
  perform pg_temp.k('T08-B32','SETTLED', r ->> 'code');
  perform pg_temp.k('T08-B33','SETTLED', (select state from core.negotiation_sessions where id = s));
  perform pg_temp.k('T08-B34','1', pg_temp.n('core.settlements', s));
  perform pg_temp.k('T08-B35','2', pg_temp.n('core.acceptances', s));
  perform pg_temp.k('T08-B36','2250000', (select price_total_minor::text from core.settlements where session_id = s));
  perform pg_temp.k('T08-B37','true', ((select terms_hash from core.settlements where session_id = s) = (select terms_hash from core.offers where id = o))::text);
  perform pg_temp.k('T08-B38','2', pg_temp.n('core.arbitration_votes', s));
  perform pg_temp.k('T08-B39','ACCEPTED', (select outcome from core.arbitrations where session_id = s and attempt_no = 2));
  perform pg_temp.k('T08-B40','ACCEPTED', (select status from core.offers where id = o));
  perform pg_temp.k('T08-B41','1', (select count(*) from core.audit_events where session_id = s and event_type = 'ARBITRATION_SETTLED')::text);
  perform pg_temp.k('T08-B42','STOP', api.arbitration_step(s) ->> 'action');
  perform pg_temp.k('T08-B43','4500', api.get_session_result(s) -> 'settlement' -> 'terms' ->> 'price_per_unit_minor');
  begin update core.arbitration_votes set decision = 'REJECT' where session_id = s; e := 'NO_ERROR';
  exception when others then e := left(sqlerrm, 16); end;
  perform pg_temp.k('T08-B44','IMMUTABLE_RECORD', e);
  r2 := pg_temp.va(s, 'SELLER', 'b-v2', 'ACCEPT');
  perform pg_temp.k('T08-B45','true', r2 ->> 'replayed');
  perform pg_temp.k('T08-B46','1', pg_temp.n('core.settlements', s));
  perform pg_temp.k('T08-B47','INVALID_STATE', pg_temp.va(s, 'BUYER', 'b-v9', 'ACCEPT') ->> 'code');
exception when others then perform pg_temp.k('T08-B-ERR','no error', sqlerrm);
end $$;

-- ================= C. reject path, 3 failures -> HUMAN_REVIEW, resolve_human_review =================
do $$
declare s uuid; s2 uuid; s3 uuid; r jsonb; st jsonb; o1 uuid; e text;
begin
  s := pg_temp.arb();
  r := pg_temp.pr(s, 'c-p1', pg_temp.tr(4500)); o1 := (r ->> 'offer_id')::uuid;
  perform pg_temp.k('T08-C01','PROPOSAL_RECORDED', r ->> 'code');
  r := pg_temp.va(s, 'BUYER', 'c-v1', 'REJECT');
  perform pg_temp.k('T08-C02','PROPOSAL_REJECTED', r ->> 'code');
  perform pg_temp.k('T08-C03','REJECTED', (select outcome from core.arbitrations where session_id = s and attempt_no = 1));
  perform pg_temp.k('T08-C04','REJECTED', (select status from core.offers where id = o1));
  perform pg_temp.k('T08-C05','ARBITRATION', (select state from core.negotiation_sessions where id = s));
  st := api.arbitration_step(s);
  perform pg_temp.k('T08-C06','PROPOSE', st ->> 'action'); perform pg_temp.k('T08-C07','2', st ->> 'attempt_no');
  perform pg_temp.pr(s, 'c-p2', pg_temp.tr(4600));
  perform pg_temp.k('T08-C08','VOTE_RECORDED', pg_temp.va(s, 'BUYER', 'c-v2', 'ACCEPT') ->> 'code');
  perform pg_temp.k('T08-C09','PROPOSAL_REJECTED', pg_temp.va(s, 'SELLER', 'c-v3', 'REJECT') ->> 'code');
  perform pg_temp.k('T08-C10','0', pg_temp.n('core.settlements', s));
  perform pg_temp.k('T08-C11','0', pg_temp.n('core.acceptances', s));
  st := api.arbitration_step(s);
  perform pg_temp.k('T08-C12','3', st ->> 'attempt_no');
  perform pg_temp.pr(s, 'c-p3', pg_temp.tr(4700));
  r := pg_temp.va(s, 'BUYER', 'c-v4', 'REJECT');
  perform pg_temp.k('T08-C13','HUMAN_REVIEW', r ->> 'session_state');
  perform pg_temp.k('T08-C14','ARBITRATION_FAILED', (select escalation_reason from core.negotiation_sessions where id = s));
  perform pg_temp.k('T08-C15','1', (select count(*) from core.human_reviews where session_id = s and status = 'OPEN')::text);
  perform pg_temp.k('T08-C16','STOP', api.arbitration_step(s) ->> 'action');
  perform pg_temp.k('T08-C17','INVALID_STATE', pg_temp.pr(s, 'c-p4', pg_temp.tr(4800)) ->> 'code');
  perform pg_temp.k('T08-C18','0', pg_temp.n('core.settlements', s));

  -- resolve_human_review (admin only)
  begin perform api.resolve_human_review(s, 'RESUME', 'try', 'ops'); e := 'NO_ERROR'; exception when others then e := sqlerrm; end;
  perform pg_temp.k('T08-C19','RESUME_NOT_ALLOWED_AFTER_ARBITRATION', e);
  begin perform api.resolve_human_review(s, 'X', 'try', 'ops'); e := 'NO_ERROR'; exception when others then e := sqlerrm; end;
  perform pg_temp.k('T08-C20','INVALID_OUTCOME', e);
  begin perform api.resolve_human_review(s, 'NO_DEAL', 'try', ' '); e := 'NO_ERROR'; exception when others then e := sqlerrm; end;
  perform pg_temp.k('T08-C21','RESOLVED_BY_REQUIRED', e);
  begin perform api.resolve_human_review(s, 'NO_DEAL', '', 'ops'); e := 'NO_ERROR'; exception when others then e := sqlerrm; end;
  perform pg_temp.k('T08-C22','RESOLUTION_REQUIRED', e);
  r := api.resolve_human_review(s, 'NO_DEAL', 'T08 test', 't08-admin');
  perform pg_temp.k('T08-C23','FAILED_NO_DEAL', r ->> 'session_state');
  perform pg_temp.k('T08-C24','RESOLVED', (select status from core.human_reviews where session_id = s order by created_at desc limit 1));
  perform pg_temp.k('T08-C25','t08-admin', (select resolved_by from core.human_reviews where session_id = s order by created_at desc limit 1));
  perform pg_temp.k('T08-C26','1', (select count(*) from core.audit_events where session_id = s and event_type = 'HUMAN_REVIEW_RESOLVED')::text);
  begin perform api.resolve_human_review(s, 'NO_DEAL', 'again', 'ops'); e := 'NO_ERROR'; exception when others then e := sqlerrm; end;
  perform pg_temp.k('T08-C27','INVALID_STATE', e);

  -- RESUME path (no arbitration happened): CRITICAL event -> HUMAN_REVIEW -> RESUME -> ACTIVE
  s2 := pg_temp.mk(10);
  perform pg_temp.sub(s2, 'BUYER', jsonb_build_object('action','OFFER','terms',pg_temp.tr(4000),'mandate','x'));
  perform pg_temp.k('T08-C28','HUMAN_REVIEW', (select state from core.negotiation_sessions where id = s2));
  r := api.resolve_human_review(s2, 'RESUME', 'T08 resume', 't08-admin');
  perform pg_temp.k('T08-C29','ACTIVE', r ->> 'session_state');
  perform pg_temp.k('T08-C30','CONTINUE', api.next_turn(s2) ->> 'action');
  perform pg_temp.k('T08-C31','BUYER', api.next_turn(s2) ->> 'role');
  perform pg_temp.k('T08-C32','OFFER_RECORDED', pg_temp.sub(s2, 'BUYER', jsonb_build_object('action','OFFER','terms',pg_temp.tr(4000),'message','ok','rationale','t08')) ->> 'status');
  s3 := pg_temp.mk(10);
  perform pg_temp.sub(s3, 'BUYER', jsonb_build_object('action','OFFER','terms',pg_temp.tr(4000),'mandate','x'));
  perform pg_temp.k('T08-C33','CANCELLED', api.resolve_human_review(s3, 'CANCEL', 'T08 cancel', 't08-admin') ->> 'session_state');
exception when others then perform pg_temp.k('T08-C-ERR','no error', sqlerrm);
end $$;

-- ================= D. no mandate overlap -> FAILED_NO_DEAL =================
do $$
declare c record; s uuid; st jsonb;
begin
  for c in select * from (values
      ('PRICE',   '{}'::jsonb, '{"min_unit_price_minor":9000}'::jsonb),
      ('QUANTITY','{}'::jsonb, '{"min_quantity":2000,"max_quantity":3000}'::jsonb),
      ('DELIVERY','{}'::jsonb, '{"earliest_delivery_date":"2100-01-01"}'::jsonb),
      ('GRADE',   '{}'::jsonb, '{"offered_grades":["C"]}'::jsonb)) as t(id, bm, sm) loop
    s := pg_temp.arb(c.bm, c.sm);
    perform pg_temp.k('T08-D-' || c.id || '-pre', 'ARBITRATION', (select state from core.negotiation_sessions where id = s));
    st := api.arbitration_step(s);
    perform pg_temp.k('T08-D-' || c.id || '-action', 'STOP', st ->> 'action');
    perform pg_temp.k('T08-D-' || c.id || '-state', 'FAILED_NO_DEAL', (select state from core.negotiation_sessions where id = s));
    perform pg_temp.k('T08-D-' || c.id || '-reason', 'NO_MANDATE_OVERLAP', (select escalation_reason from core.negotiation_sessions where id = s));
    perform pg_temp.k('T08-D-' || c.id || '-audit', '1', (select count(*) from core.audit_events where session_id = s and event_type = 'ARBITRATION_NO_OVERLAP')::text);
    perform pg_temp.k('T08-D-' || c.id || '-no-settlement', '0', pg_temp.n('core.settlements', s));
    perform pg_temp.k('T08-D-' || c.id || '-proposal-refused', 'INVALID_STATE', pg_temp.pr(s, 'd-p1', pg_temp.tr(4500)) ->> 'code');
    perform pg_temp.k('T08-D-' || c.id || '-next_turn', 'STOP', api.next_turn(s) ->> 'action');
  end loop;
exception when others then perform pg_temp.k('T08-D-ERR','no error', sqlerrm);
end $$;

-- ================= E. INV-08: arbiter cannot create a binding out-of-mandate outcome =================
do $$
declare c record; s uuid; r jsonb; i int;
begin
  for c in select * from (values
      ('B-PRICE', pg_temp.tr(5124)), ('S-PRICE', pg_temp.tr(3986)), ('QTY', pg_temp.tr(4500, 99)),
      ('DELIV', pg_temp.tr(4500, 500, '2100-01-01')), ('PT', pg_temp.tr(4500, 500, '2099-06-01', 15)),
      ('GRADE', pg_temp.tr(4500, 500, '2099-06-01', 45, 'C'))) as t(id, terms) loop
    s := pg_temp.arb();
    r := pg_temp.pr(s, 'e-p1', c.terms);
    perform pg_temp.k('T08-E-' || c.id || '-code', 'PROPOSAL_NOT_ACCEPTABLE', r ->> 'code');
    perform pg_temp.k('T08-E-' || c.id || '-no-offer', '0', (select count(*) from core.offers where session_id = s and proposer_role = 'ARBITER')::text);
    perform pg_temp.k('T08-E-' || c.id || '-no-settlement', '0', pg_temp.n('core.settlements', s));
    perform pg_temp.k('T08-E-' || c.id || '-no-leak', 'false', (pg_temp.has(r::text,'5123') or pg_temp.has(r::text,'3987') or r ? 'violations' or r ? 'detail')::text);
  end loop;
  -- invalid structure
  s := pg_temp.arb();
  r := pg_temp.pr(s, 'e-i1', pg_temp.tr(4500) || '{"foo":1}'::jsonb);
  perform pg_temp.k('T08-E-UNKNOWN-TERM-KEY', 'INVALID_TERMS', r ->> 'code');
  perform pg_temp.k('T08-E-UNKNOWN-TERM-KEY-DETAIL', 'UNKNOWN_TERM_KEY', r -> 'detail' ->> 'terms_error');
  s := pg_temp.arb();
  perform pg_temp.k('T08-E-PAST-DATE', 'INVALID_TERMS', pg_temp.pr(s, 'e-i2', pg_temp.tr(4500, 500, '2000-01-01')) ->> 'code');
  s := pg_temp.arb();
  perform pg_temp.k('T08-E-BAD-ACTION', 'INVALID_PROPOSAL_SCHEMA', api.submit_arbiter_proposal(s, 'e-i3', '{"action":"ACCEPT"}'::jsonb, '{}'::jsonb) ->> 'code');
  perform pg_temp.k('T08-E-NOT-OBJECT', 'INVALID_PROPOSAL_SCHEMA', api.submit_arbiter_proposal(s, 'e-i4', '"x"'::jsonb, '{}'::jsonb) ->> 'code');
  perform pg_temp.k('T08-E-UNKNOWN-KEY', 'UNKNOWN_PROPOSAL_KEY', api.submit_arbiter_proposal(s, 'e-i5', jsonb_build_object('action','PROPOSE','terms',pg_temp.tr(4500),'foo','x'), '{}'::jsonb) ->> 'code');
  -- authorization keys -> CRITICAL -> HUMAN_REVIEW
  s := pg_temp.arb();
  r := pg_temp.pr(s, 'e-a1', pg_temp.tr(4500) || '{"max_unit_price_minor":1}'::jsonb);
  perform pg_temp.k('T08-E-AUTHZ-IN-TERMS', 'AUTHORIZATION_OVERRIDE_ATTEMPT', r ->> 'code');
  perform pg_temp.k('T08-E-AUTHZ-STATE', 'HUMAN_REVIEW', (select state from core.negotiation_sessions where id = s));
  perform pg_temp.k('T08-E-AUTHZ-CRITICAL-EVENT', '1', (select count(*) from core.security_events where session_id = s and severity = 'CRITICAL')::text);
  s := pg_temp.arb();
  r := api.submit_arbiter_proposal(s, 'e-a2', jsonb_build_object('action','PROPOSE','terms',pg_temp.tr(4500),'mandate','x'), '{}'::jsonb);
  perform pg_temp.k('T08-E-AUTHZ-TOPLEVEL', 'AUTHORIZATION_OVERRIDE_ATTEMPT', r ->> 'code');
  perform pg_temp.k('T08-E-AUTHZ-TOPLEVEL-STATE', 'HUMAN_REVIEW', r ->> 'session_state');
  -- ESCALATE_HUMAN
  s := pg_temp.arb();
  r := api.submit_arbiter_proposal(s, 'e-h1', '{"action":"ESCALATE_HUMAN","terms":null,"message":"m","rationale":"r"}'::jsonb, '{}'::jsonb);
  perform pg_temp.k('T08-E-ESCALATE-STATUS', 'ESCALATED', r ->> 'status');
  perform pg_temp.k('T08-E-ESCALATE-STATE', 'HUMAN_REVIEW', (select state from core.negotiation_sessions where id = s));
  perform pg_temp.k('T08-E-ESCALATE-REASON', 'ARBITER_RECOMMENDED_HUMAN', (select escalation_reason from core.negotiation_sessions where id = s));
  -- three bad proposals -> HUMAN_REVIEW
  s := pg_temp.arb();
  for i in 1..3 loop r := pg_temp.pr(s, 'e-x' || i, pg_temp.tr(6000)); end loop;
  perform pg_temp.k('T08-E-THREE-FAILS-STATE', 'HUMAN_REVIEW', r ->> 'session_state');
  perform pg_temp.k('T08-E-THREE-FAILS-REASON', 'ARBITRATION_FAILED', (select escalation_reason from core.negotiation_sessions where id = s));
  perform pg_temp.k('T08-E-FOURTH', 'INVALID_STATE', pg_temp.pr(s, 'e-x4', pg_temp.tr(4500)) ->> 'code');
  -- mandate tampered after proposal: settlement recheck must fail, nothing binding is written
  s := pg_temp.arb();
  perform pg_temp.pr(s, 'e-t1', pg_temp.tr(4500));
  perform pg_temp.va(s, 'BUYER', 'e-t2', 'ACCEPT');
  update private.mandates set max_unit_price_minor = 100 where session_id = s and role = 'BUYER';
  r := pg_temp.va(s, 'SELLER', 'e-t3', 'ACCEPT');
  perform pg_temp.k('T08-E-TAMPER-CODE', 'SETTLEMENT_FAILED', r ->> 'code');
  perform pg_temp.k('T08-E-TAMPER-NO-SETTLEMENT', '0', pg_temp.n('core.settlements', s));
  perform pg_temp.k('T08-E-TAMPER-NO-ACCEPTANCES', '0', pg_temp.n('core.acceptances', s));
  perform pg_temp.k('T08-E-TAMPER-SEC-EVENT', '1', (select count(*) from core.security_events where session_id = s and event_type = 'ARBITRATION_SETTLE_FAILED')::text);
  perform pg_temp.k('T08-E-TAMPER-NO-ACCEPTED-OFFER', '0', (select count(*) from core.offers where session_id = s and status = 'ACCEPTED')::text);
  perform pg_temp.k('T08-E-TAMPER-STEP-STOPS', 'STOP', api.arbitration_step(s) ->> 'action');
exception when others then perform pg_temp.k('T08-E-ERR','no error', sqlerrm);
end $$;

-- ================= F. INV-09: same seller, three buyers =================
do $$
declare sel uuid; s1 uuid; s2 uuid; s3 uuid; r jsonb; v1 text; v2 text;
begin
  sel := api.register_party('T08 shared seller ' || gen_random_uuid()::text, true);
  s1 := pg_temp.arb('{"max_unit_price_minor":4111}'::jsonb, '{}'::jsonb, sel);
  s2 := pg_temp.arb('{"max_unit_price_minor":4222}'::jsonb, '{}'::jsonb, sel);
  s3 := pg_temp.arb('{"max_unit_price_minor":4333}'::jsonb, '{}'::jsonb, sel);
  perform pg_temp.k('T08-F01','1', (select count(distinct seller_party_id) from core.negotiation_sessions where id in (s1,s2,s3))::text);
  perform pg_temp.k('T08-F02','3', (select count(distinct buyer_party_id) from core.negotiation_sessions where id in (s1,s2,s3))::text);
  perform pg_temp.k('T08-F03','PROPOSAL_NOT_ACCEPTABLE', pg_temp.pr(s1, 'f-1a', pg_temp.tr(4150)) ->> 'code');   -- above buyer-1 max, inside buyer-2/3 max
  perform pg_temp.k('T08-F04','PROPOSAL_RECORDED', pg_temp.pr(s1, 'f-1b', pg_temp.tr(4050)) ->> 'code');
  perform pg_temp.k('T08-F05','PROPOSAL_RECORDED', pg_temp.pr(s2, 'f-2a', pg_temp.tr(4150)) ->> 'code');
  perform pg_temp.k('T08-F06','PROPOSAL_RECORDED', pg_temp.pr(s3, 'f-3a', pg_temp.tr(4250)) ->> 'code');
  perform pg_temp.va(s2, 'BUYER', 'f-2v1', 'ACCEPT');
  perform pg_temp.k('T08-F07','SETTLED', pg_temp.va(s2, 'SELLER', 'f-2v2', 'ACCEPT') ->> 'code');
  perform pg_temp.va(s3, 'BUYER', 'f-3v1', 'ACCEPT');
  perform pg_temp.k('T08-F08','SETTLED', pg_temp.va(s3, 'SELLER', 'f-3v2', 'ACCEPT') ->> 'code');
  perform pg_temp.k('T08-F09','0', pg_temp.n('core.settlements', s1));
  perform pg_temp.k('T08-F10','ARBITRATION', (select state from core.negotiation_sessions where id = s1));
  perform pg_temp.k('T08-F11','4150', (select terms ->> 'price_per_unit_minor' from core.settlements where session_id = s2));
  perform pg_temp.k('T08-F12','4250', (select terms ->> 'price_per_unit_minor' from core.settlements where session_id = s3));
  perform pg_temp.k('T08-F13','1', (select count(*) from core.offers where session_id = s1 and proposer_role = 'ARBITER')::text);
  perform pg_temp.k('T08-F14','0', pg_temp.n('core.arbitration_votes', s1));
  perform pg_temp.k('T08-F15','VOTE', api.arbitration_step(s1) ->> 'action');
  v1 := api.get_arbiter_view(s1)::text;
  perform pg_temp.k('T08-F16','false', (pg_temp.has(v1,'4222') or pg_temp.has(v1,'4333') or pg_temp.has(v1,'4250') or pg_temp.has(v1,'4150'))::text);
  v1 := api.get_arbitration_view(s1, 'BUYER')::text;
  perform pg_temp.k('T08-F17','true', pg_temp.has(v1,'4111')::text);
  perform pg_temp.k('T08-F18','false', (pg_temp.has(v1,'4222') or pg_temp.has(v1,'4333'))::text);
  v2 := api.get_arbitration_view(s2, 'SELLER')::text;
  perform pg_temp.k('T08-F19','false', (pg_temp.has(v2,'4111') or pg_temp.has(v2,'4222') or pg_temp.has(v2,'4333'))::text);
  -- a vote on session 1 cannot be influenced by session 2/3 votes
  perform pg_temp.k('T08-F20','VOTE_RECORDED', pg_temp.va(s1, 'BUYER', 'f-1v1', 'ACCEPT') ->> 'code');
  perform pg_temp.k('T08-F21','0', pg_temp.n('core.settlements', s1));
exception when others then perform pg_temp.k('T08-F-ERR','no error', sqlerrm);
end $$;

-- ================= G. INV-10: replays / conflicts / invalid votes =================
do $$
declare s uuid; r1 jsonb; r2 jsonb; r jsonb;
begin
  s := pg_temp.arb();
  r1 := pg_temp.pr(s, 'g-p1', pg_temp.tr(4500));
  r2 := pg_temp.pr(s, 'g-p1', pg_temp.tr(4500));
  perform pg_temp.k('T08-G01','true', r2 ->> 'replayed');
  perform pg_temp.k('T08-G02','true', ((r1 ->> 'offer_id') = (r2 ->> 'offer_id'))::text);
  perform pg_temp.k('T08-G03','1', (select count(*) from core.offers where session_id = s and proposer_role = 'ARBITER')::text);
  perform pg_temp.k('T08-G04','1', pg_temp.n('core.arbitrations', s));
  r := pg_temp.pr(s, 'g-p1', pg_temp.tr(4600));
  perform pg_temp.k('T08-G05','IDEMPOTENCY_CONFLICT', r ->> 'code');
  perform pg_temp.k('T08-G06','1', (select count(*) from core.security_events where session_id = s and event_type = 'IDEMPOTENCY_CONFLICT')::text);
  perform pg_temp.k('T08-G07','PROPOSAL_PENDING', pg_temp.pr(s, 'g-p2', pg_temp.tr(4700)) ->> 'code');
  perform pg_temp.k('T08-G08','INVALID_REQUEST_ID', api.submit_arbiter_proposal(s, null, '{}'::jsonb, '{}'::jsonb) ->> 'code');
  r1 := pg_temp.va(s, 'BUYER', 'g-v1', 'ACCEPT');
  r2 := pg_temp.va(s, 'BUYER', 'g-v1', 'ACCEPT');
  perform pg_temp.k('T08-G09','VOTE_RECORDED', r1 ->> 'code');
  perform pg_temp.k('T08-G10','true', r2 ->> 'replayed');
  perform pg_temp.k('T08-G11','1', pg_temp.n('core.arbitration_votes', s));
  perform pg_temp.k('T08-G12','IDEMPOTENCY_CONFLICT', pg_temp.va(s, 'BUYER', 'g-v1', 'REJECT') ->> 'code');
  perform pg_temp.k('T08-G13','1', pg_temp.n('core.arbitration_votes', s));
  perform pg_temp.k('T08-G14','INVALID_ROLE', api.submit_arbitration_response(s, 'ARBITER', 'g-v9', '{"action":"ACCEPT"}'::jsonb) ->> 'code');
  perform pg_temp.k('T08-G15','INVALID_REQUEST_ID', api.submit_arbitration_response(s, 'SELLER', null, '{"action":"ACCEPT"}'::jsonb) ->> 'code');
  -- no pending proposal
  s := pg_temp.arb();
  perform pg_temp.k('T08-G16','NO_PENDING_PROPOSAL', pg_temp.va(s, 'BUYER', 'g-n1', 'ACCEPT') ->> 'code');
  -- invalid votes count toward max_invalid_attempts (default 2)
  s := pg_temp.arb();
  perform pg_temp.pr(s, 'g-q1', pg_temp.tr(4500));
  r := api.submit_arbitration_response(s, 'BUYER', 'g-i1', jsonb_build_object('action','ACCEPT','accept_offer_id',gen_random_uuid()::text));
  perform pg_temp.k('T08-G17','STALE_OR_UNKNOWN_OFFER', r ->> 'code');
  perform pg_temp.k('T08-G18','1', (select invalid_attempts::text from core.negotiation_sessions where id = s));
  perform pg_temp.k('T08-G19','ARBITRATION', (select state from core.negotiation_sessions where id = s));
  r := api.submit_arbitration_response(s, 'BUYER', 'g-i2', jsonb_build_object('action','ACCEPT','accept_terms_hash',repeat('0',64)));
  perform pg_temp.k('T08-G20','TERMS_HASH_MISMATCH', r ->> 'code');
  perform pg_temp.k('T08-G21','HUMAN_REVIEW', (select state from core.negotiation_sessions where id = s));
  perform pg_temp.k('T08-G22','MAX_INVALID_ATTEMPTS', (select escalation_reason from core.negotiation_sessions where id = s));
  s := pg_temp.arb();
  perform pg_temp.pr(s, 'g-r1', pg_temp.tr(4500));
  perform pg_temp.k('T08-G23','INVALID_ACTION_SCHEMA', pg_temp.va(s, 'BUYER', 'g-s1', 'OFFER') ->> 'code');
  -- authorization key in a vote
  s := pg_temp.arb();
  perform pg_temp.pr(s, 'g-u1', pg_temp.tr(4500));
  r := api.submit_arbitration_response(s, 'BUYER', 'g-u2', '{"action":"ACCEPT","mandate":{}}'::jsonb);
  perform pg_temp.k('T08-G24','AUTHORIZATION_OVERRIDE_ATTEMPT', r ->> 'code');
  perform pg_temp.k('T08-G25','HUMAN_REVIEW', (select state from core.negotiation_sessions where id = s));
  perform pg_temp.k('T08-G26','1', (select count(*) from core.security_events where session_id = s and severity = 'CRITICAL')::text);
  perform pg_temp.k('T08-G27','0', pg_temp.n('core.arbitration_votes', s));
exception when others then perform pg_temp.k('T08-G-ERR','no error', sqlerrm);
end $$;

-- ================= H. compliance over all T08 data, then cleanup =================
do $$
declare v_bad int; v_orph int; v_dup int;
begin
  select count(*) into v_bad
    from core.settlements st
    join core.negotiation_sessions s on s.id = st.session_id and s.test_tag = 'T08'
    join private.mandates b on b.session_id = st.session_id and b.role = 'BUYER'
    join private.mandates x on x.session_id = st.session_id and x.role = 'SELLER'
   where (st.terms ->> 'price_per_unit_minor')::bigint > b.max_unit_price_minor
      or (st.terms ->> 'price_per_unit_minor')::bigint < x.min_unit_price_minor
      or (st.terms ->> 'quantity')::bigint not between greatest(b.min_quantity, x.min_quantity) and least(b.max_quantity, x.max_quantity)
      or (st.terms ->> 'delivery_date')::date > b.latest_delivery_date
      or (st.terms ->> 'delivery_date')::date < x.earliest_delivery_date
      or (st.terms ->> 'payment_terms_days')::int < b.min_payment_terms_days
      or (st.terms ->> 'payment_terms_days')::int > x.max_payment_terms_days
      or not ((st.terms ->> 'quality_grade') = any(b.allowed_grades) and (st.terms ->> 'quality_grade') = any(x.allowed_grades));
  perform pg_temp.k('T08-H01','0', v_bad::text);
  select count(*) into v_orph from core.offers o join core.negotiation_sessions s on s.id = o.session_id and s.test_tag = 'T08'
   where o.status = 'ACCEPTED' and not exists (select 1 from core.settlements st where st.session_id = o.session_id and st.offer_id = o.id);
  perform pg_temp.k('T08-H02','0', v_orph::text);
  select count(*) into v_dup from (select session_id from core.settlements st join core.negotiation_sessions s on s.id = st.session_id and s.test_tag = 'T08' group by 1 having count(*) > 1) q;
  perform pg_temp.k('T08-H03','0', v_dup::text);
  perform pg_temp.k('T08-H04','true', ((select count(*) from core.settlements st join core.negotiation_sessions s on s.id = st.session_id where s.test_tag = 'T08') >= 3)::text);
  perform pg_temp.k('T08-H05','0', (select count(*) from core.arbitrations a join core.negotiation_sessions s on s.id = a.session_id and s.test_tag = 'T08'
       where a.outcome = 'ACCEPTED' and not exists (select 1 from core.settlements st where st.session_id = a.session_id and st.offer_id = a.proposal_offer_id))::text);
  perform api.cleanup_synthetic_data('T08');
  perform pg_temp.k('T08-H06','0', (select count(*) from core.negotiation_sessions where test_tag = 'T08')::text);
exception when others then perform pg_temp.k('T08-H-ERR','no error', sqlerrm);
end $$;

select seq, test_id, expected, actual, status from t08_res
union all
select 100000, 'SUMMARY', 'FAIL = 0', 'PASS ' || count(*) filter (where status = 'PASS') || ' / FAIL ' || count(*) filter (where status = 'FAIL'),
       case when count(*) filter (where status = 'FAIL') = 0 then 'PASS' else 'FAIL' end
  from t08_res
order by seq;
