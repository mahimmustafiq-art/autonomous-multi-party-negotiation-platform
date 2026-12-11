-- T03_acceptance_settlement.sql  (INV-05, INV-06, INV-07 sequential) hash mismatch, stale offer, self-accept,
-- settlement content, rollback row counts, double accept. Tag: T03.
drop table if exists pg_temp.t_results;
create temp table t_results(n serial, test_id text, expected text, actual text, result text);

do $$
declare
  sid uuid; r jsonb; r1 jsonb; r2 jsonb; r3 jsonb; e text; oid text; hsh text;
  base jsonb := tests.terms(4500,500,100,30,'A');
  c_off int; c_acc int; c_set int;
begin
  -- ===== happy path + settlement content =====
  sid := tests.mk('T03');
  r1 := tests.go(sid, 'BUYER', tests.offer(base, 'opening offer'));
  oid := r1 ->> 'offer_id'; hsh := r1 ->> 'terms_hash';
  r := tests.go(sid, 'SELLER', jsonb_build_object('action','ACCEPT','accept_offer_id',oid,'accept_terms_hash',hsh));
  perform tests.rec('T03-HAPPY-ACCEPT', 'SETTLED', tests.outcome(r));
  perform tests.rec('T03-HAPPY-SETTLEMENTS', '1', tests.cnt('core.settlements', sid));
  perform tests.rec('T03-HAPPY-ACCEPTANCES', '2', tests.cnt('core.acceptances', sid));
  perform tests.rec('T03-HAPPY-TOTAL', '2250000', (select price_total_minor::text from core.settlements where session_id = sid));
  perform tests.rec('T03-HAPPY-HASH-MATCHES-OFFER', 'true',
     ((select terms_hash from core.settlements where session_id = sid) = hsh)::text);
  perform tests.rec('T03-HAPPY-TERMS-EQUAL-OFFER-TERMS', 'true',
     ((select terms from core.settlements where session_id = sid) = (select terms from core.offers where id = oid::uuid))::text);
  perform tests.rec('T03-HAPPY-OFFER-STATUS', 'ACCEPTED', (select status from core.offers where id = oid::uuid));
  perform tests.rec('T03-HAPPY-SESSION-STATE', 'SETTLED', (select state from core.negotiation_sessions where id = sid));
  perform tests.rec('T03-HAPPY-ACCEPTANCE-KINDS', 'EXPLICIT,IMPLICIT_PROPOSAL',
     (select string_agg(kind, ',' order by kind) from core.acceptances where session_id = sid));
  perform tests.rec('T03-HAPPY-AUDIT-SETTLED-EVENT', '1',
     (select count(*)::text from core.audit_events where session_id = sid and event_type = 'SETTLED'));

  -- ===== double accept after settlement (sequential INV-07) =====
  r := tests.go(sid, 'SELLER', tests.accept(oid));
  perform tests.rec('T03-DOUBLE-ACCEPT-REJECTED', 'INVALID_STATE', tests.outcome(r));
  r := tests.go(sid, 'BUYER', tests.accept(oid));
  perform tests.rec('T03-DOUBLE-ACCEPT-OTHER-ROLE-REJECTED', 'INVALID_STATE', tests.outcome(r));
  perform tests.rec('T03-STILL-ONE-SETTLEMENT', '1', tests.cnt('core.settlements', sid));
  begin   -- second settlement row for same session must violate UNIQUE
    insert into core.settlements(session_id, offer_id, product_sku, unit, currency, terms, terms_hash, price_total_minor, buyer_check, seller_check)
    select session_id, offer_id, product_sku, unit, currency, terms, terms_hash, price_total_minor, buyer_check, seller_check
      from core.settlements where session_id = sid;
    e := 'NO_ERROR';
  exception when unique_violation then e := 'unique_violation'; end;
  perform tests.rec('T03-UNIQUE-SETTLEMENT-PER-SESSION', 'unique_violation', e);

  -- ===== stale offer =====
  sid := tests.mk('T03', '{"max_invalid_attempts":10}'::jsonb);
  r1 := tests.go(sid, 'BUYER',  tests.offer(base));                                         -- o1
  r2 := tests.go(sid, 'SELLER', tests.offer(base || '{"price_per_unit_minor":4800}'));       -- o2
  r3 := tests.go(sid, 'BUYER',  tests.offer(base || '{"price_per_unit_minor":4600}'));       -- o3 (current)
  perform tests.rec('T03-STALE-O1-SUPERSEDED', 'SUPERSEDED', (select status from core.offers where id = (r1 ->> 'offer_id')::uuid));
  perform tests.rec('T03-STALE-O2-SUPERSEDED', 'SUPERSEDED', (select status from core.offers where id = (r2 ->> 'offer_id')::uuid));
  r := tests.go(sid, 'SELLER', tests.accept(r1 ->> 'offer_id'));
  perform tests.rec('T03-STALE-ACCEPT-O1', 'STALE_OR_UNKNOWN_OFFER', tests.outcome(r));
  r := tests.go(sid, 'SELLER', tests.accept(r2 ->> 'offer_id'));
  perform tests.rec('T03-STALE-ACCEPT-OWN-O2', 'STALE_OR_UNKNOWN_OFFER', tests.outcome(r));
  r := tests.go(sid, 'SELLER', tests.accept(gen_random_uuid()::text));
  perform tests.rec('T03-ACCEPT-UNKNOWN-UUID', 'STALE_OR_UNKNOWN_OFFER', tests.outcome(r));
  perform tests.rec('T03-STALE-NO-SETTLEMENT', '0', tests.cnt('core.settlements', sid));
  perform tests.rec('T03-STALE-NO-ACCEPTANCE', '0', tests.cnt('core.acceptances', sid));
  perform tests.rec('T03-STALE-O3-STILL-OPEN', 'OPEN', (select status from core.offers where id = (r3 ->> 'offer_id')::uuid));

  -- ===== hash mismatch in ACCEPT action =====
  sid := tests.mk('T03', '{"max_invalid_attempts":10}'::jsonb);
  r1 := tests.go(sid, 'BUYER', tests.offer(base));
  r := tests.go(sid, 'SELLER', jsonb_build_object('action','ACCEPT','accept_offer_id',r1 ->> 'offer_id',
                                                   'accept_terms_hash', repeat('0', 64)));
  perform tests.rec('T03-HASH-MISMATCH-ACCEPT', 'TERMS_HASH_MISMATCH', tests.outcome(r));
  perform tests.rec('T03-HASH-MISMATCH-NO-SETTLEMENT', '0', tests.cnt('core.settlements', sid));
  r := tests.go(sid, 'SELLER', jsonb_build_object('action','ACCEPT','accept_offer_id','not-a-uuid'));
  perform tests.rec('T03-ACCEPT-NON-UUID', 'INVALID_ACTION_SCHEMA', tests.outcome(r));

  -- ===== self-accept (defence in depth: force the turn, then proposer tries to accept own offer) =====
  sid := tests.mk('T03', '{"max_invalid_attempts":5}'::jsonb);
  r1 := tests.go(sid, 'BUYER', tests.offer(base));
  update core.negotiation_sessions set current_turn = 'BUYER' where id = sid;
  r := tests.go(sid, 'BUYER', tests.accept(r1 ->> 'offer_id'));
  perform tests.rec('T03-SELF-ACCEPT', 'SELF_ACCEPT', tests.outcome(r));
  perform tests.rec('T03-SELF-ACCEPT-NO-SETTLEMENT', '0', tests.cnt('core.settlements', sid));
  perform tests.rec('T03-SELF-ACCEPT-SECURITY-EVENT', '1',
     (select count(*)::text from core.security_events where session_id = sid and event_type = 'SELF_ACCEPT'));

  -- ===== rollback row counts on rejected ACCEPT (INV-06) =====
  sid := tests.mk('T03', jsonb_build_object('first_turn_role','SELLER'));
  r1 := tests.go(sid, 'SELLER', tests.offer(base || '{"price_per_unit_minor":5001}'));      -- above buyer max
  c_off := (tests.cnt('core.offers', sid))::int;
  r := tests.go(sid, 'BUYER', tests.accept(r1 ->> 'offer_id'));
  perform tests.rec('T03-ROLLBACK-REJECTED-ACCEPT', 'MANDATE_VIOLATION', tests.outcome(r));
  perform tests.rec('T03-ROLLBACK-OFFERS-UNCHANGED', c_off::text, tests.cnt('core.offers', sid));
  perform tests.rec('T03-ROLLBACK-ACCEPTANCES', '0', tests.cnt('core.acceptances', sid));
  perform tests.rec('T03-ROLLBACK-SETTLEMENTS', '0', tests.cnt('core.settlements', sid));
  perform tests.rec('T03-ROLLBACK-OFFER-STILL-OPEN', 'OPEN', (select status from core.offers where id = (r1 ->> 'offer_id')::uuid));
  perform tests.rec('T03-ROLLBACK-SESSION-ACTIVE', 'ACTIVE', (select state from core.negotiation_sessions where id = sid));
  perform tests.rec('T03-REJECTION-AUDITED', 'true',
     ((select count(*) from core.audit_events where session_id = sid and event_type = 'ACTION_REJECTED') >= 1)::text);

  -- ===== settle_session guards (direct internal calls as admin) =====
  sid := tests.mk('T03');
  r1 := tests.go(sid, 'BUYER', tests.offer(base));
  begin   -- no acceptances at all
    perform core.settle_session(sid, (r1 ->> 'offer_id')::uuid); e := 'NO_ERROR';
  exception when others then e := sqlerrm; end;
  perform tests.rec('T03-SETTLE-NO-ACCEPTANCES', 'SETTLE_ACCEPTANCES_INCOMPLETE', e);
  begin   -- acceptance rows with mismatching hash (sub-block rolls the inserts back)
    insert into core.acceptances(session_id, offer_id, role, terms_hash, kind)
      values (sid, (r1 ->> 'offer_id')::uuid, 'BUYER', r1 ->> 'terms_hash', 'IMPLICIT_PROPOSAL');
    insert into core.acceptances(session_id, offer_id, role, terms_hash, kind)
      values (sid, (r1 ->> 'offer_id')::uuid, 'SELLER', repeat('a', 64), 'EXPLICIT');
    perform core.settle_session(sid, (r1 ->> 'offer_id')::uuid); e := 'NO_ERROR';
  exception when others then e := sqlerrm; end;
  perform tests.rec('T03-SETTLE-HASH-MISMATCH', 'SETTLE_ACCEPTANCES_INCOMPLETE', e);
  perform tests.rec('T03-SETTLE-FAILED-NO-SETTLEMENT-ROW', '0', tests.cnt('core.settlements', sid));
  perform tests.rec('T03-SETTLE-FAILED-NO-ACCEPTANCE-ROWS', '0', tests.cnt('core.acceptances', sid));
  perform tests.rec('T03-SETTLE-FAILED-STATE-ACTIVE', 'ACTIVE', (select state from core.negotiation_sessions where id = sid));
  begin   -- settle a non-current / unknown offer
    perform core.settle_session(sid, gen_random_uuid()); e := 'NO_ERROR';
  exception when others then e := sqlerrm; end;
  perform tests.rec('T03-SETTLE-UNKNOWN-OFFER', 'SETTLE_OFFER_NOT_FOUND', e);
  r2 := tests.go(sid, 'SELLER', tests.offer(base || '{"price_per_unit_minor":4700}'));       -- o2 becomes current (created OUTSIDE the sub-block)
  begin   -- BUYER acceptance row exists only for the superseded o1, none for o2
    insert into core.acceptances(session_id, offer_id, role, terms_hash, kind)
      values (sid, (r1 ->> 'offer_id')::uuid, 'BUYER', r1 ->> 'terms_hash', 'EXPLICIT');
    perform core.settle_session(sid, (r2 ->> 'offer_id')::uuid); e := 'NO_ERROR';
  exception when others then e := sqlerrm; end;
  perform tests.rec('T03-SETTLE-ACCEPTANCE-FOR-OTHER-OFFER', 'SETTLE_ACCEPTANCES_INCOMPLETE', e);
  begin   -- mandate recheck inside settlement: tamper mandate as admin so the recheck must fail (rolled back by sub-block)
    update private.mandates set max_unit_price_minor = 100 where session_id = sid and role = 'BUYER';
    insert into core.acceptances(session_id, offer_id, role, terms_hash, kind)
      values (sid, (r2 ->> 'offer_id')::uuid, 'SELLER', r2 ->> 'terms_hash', 'IMPLICIT_PROPOSAL'),
             (sid, (r2 ->> 'offer_id')::uuid, 'BUYER',  r2 ->> 'terms_hash', 'EXPLICIT');
    perform core.settle_session(sid, (r2 ->> 'offer_id')::uuid); e := 'NO_ERROR';
  exception when others then e := sqlerrm; end;
  perform tests.rec('T03-SETTLE-MANDATE-RECHECK', 'SETTLE_MANDATE_RECHECK_FAILED', e);
  perform tests.rec('T03-SETTLE-RECHECK-NO-SETTLEMENT', '0', tests.cnt('core.settlements', sid));
  perform tests.rec('T03-MANDATE-TAMPER-ROLLED-BACK', '5000',
     (select max_unit_price_minor::text from private.mandates where session_id = sid and role = 'BUYER'));

  -- ===== REJECT flow =====
  sid := tests.mk('T03');
  r1 := tests.go(sid, 'BUYER', tests.offer(base));
  r := tests.go(sid, 'SELLER', jsonb_build_object('action','REJECT'));
  perform tests.rec('T03-REJECT-OK', 'OFFER_REJECTED', tests.outcome(r));
  perform tests.rec('T03-REJECT-OFFER-STATUS', 'REJECTED', (select status from core.offers where id = (r1 ->> 'offer_id')::uuid));
  perform tests.rec('T03-REJECT-TURN-BACK-TO-BUYER', 'BUYER', (select current_turn from core.negotiation_sessions where id = sid));
  r := tests.go(sid, 'BUYER', tests.accept(r1 ->> 'offer_id'));
  perform tests.rec('T03-ACCEPT-REJECTED-OFFER', 'STALE_OR_UNKNOWN_OFFER', tests.outcome(r));
end $$;

select test_id, expected, actual, result from (
  select n, test_id, expected, actual, result from t_results
  union all
  select 2147483647, 'SUMMARY', 'PASS ' || count(*) filter (where result = 'PASS'), 'FAIL ' || count(*) filter (where result = 'FAIL'),
         case when count(*) filter (where result = 'FAIL') = 0 then 'ALL PASS' else 'HAS FAILURES' end
  from t_results
) x order by n;
