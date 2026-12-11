-- T04_idempotency.sql  (INV-10) replay, same id / different payload, per-role keys, create_session replay. Tag: T04.
drop table if exists pg_temp.t_results;
create temp table t_results(n serial, test_id text, expected text, actual text, result text);

do $$
declare
  sid uuid; r1 jsonb; r2 jsonb; r jsonb; e text; b uuid; s uuid; cs1 jsonb; cs2 jsonb; ckey text;
  base jsonb := tests.terms(4500,500,100,30,'A');
  a1 jsonb := tests.offer(tests.terms(4500,500,100,30,'A'));
begin
  -- ===== replay of a successful OFFER =====
  sid := tests.mk('T04');
  r1 := api.submit_action(sid, 'BUYER', 'REQ-1', a1);
  r2 := api.submit_action(sid, 'BUYER', 'REQ-1', a1);
  perform tests.rec('T04-FIRST-CALL', 'OFFER_RECORDED', tests.outcome(r1));
  perform tests.rec('T04-REPLAY-FLAG', 'true', coalesce(r2 ->> 'replayed', 'false'));
  perform tests.rec('T04-REPLAY-SAME-OFFER-ID', 'true', ((r1 ->> 'offer_id') = (r2 ->> 'offer_id'))::text);
  perform tests.rec('T04-REPLAY-ONE-OFFER-ROW', '1', tests.cnt('core.offers', sid));
  perform tests.rec('T04-REPLAY-ROUND-STILL-1', '1', (select round_no::text from core.negotiation_sessions where id = sid));
  r2 := api.submit_action(sid, 'BUYER', 'REQ-1', a1);
  perform tests.rec('T04-REPLAY-TWICE-STILL-ONE-ROW', '1', tests.cnt('core.offers', sid));
  perform tests.rec('T04-REPLAY-ONE-IDEMPOTENCY-ROW', '1', tests.cnt('core.idempotency_keys', sid));

  -- ===== same request_id, different payload =====
  r2 := api.submit_action(sid, 'BUYER', 'REQ-1', tests.offer(base || '{"price_per_unit_minor":4400}'));
  perform tests.rec('T04-CONFLICT-DIFFERENT-PAYLOAD', 'IDEMPOTENCY_CONFLICT', tests.outcome(r2));
  perform tests.rec('T04-CONFLICT-NO-NEW-OFFER', '1', tests.cnt('core.offers', sid));
  perform tests.rec('T04-CONFLICT-SECURITY-EVENT', '1',
     (select count(*)::text from core.security_events where session_id = sid and event_type = 'IDEMPOTENCY_CONFLICT'));

  -- ===== same request_id used by the OTHER role is a different key =====
  r := api.submit_action(sid, 'SELLER', 'REQ-1', tests.offer(base || '{"price_per_unit_minor":4600}'));
  perform tests.rec('T04-SAME-ID-OTHER-ROLE-PROCESSED', 'OFFER_RECORDED', tests.outcome(r));

  -- ===== replay of a REJECTED action does not double count invalid attempts =====
  sid := tests.mk('T04');
  r1 := api.submit_action(sid, 'BUYER', 'BAD-1', jsonb_build_object('action','DELETE_ALL'));
  r2 := api.submit_action(sid, 'BUYER', 'BAD-1', jsonb_build_object('action','DELETE_ALL'));
  perform tests.rec('T04-REJECT-REPLAY-SAME-CODE', 'INVALID_ACTION_SCHEMA', tests.outcome(r2));
  perform tests.rec('T04-REJECT-REPLAY-COUNTED-ONCE', '1', (select invalid_attempts::text from core.negotiation_sessions where id = sid));
  perform tests.rec('T04-REJECT-REPLAY-STILL-ACTIVE', 'ACTIVE', (select state from core.negotiation_sessions where id = sid));

  -- ===== replay of ACCEPT -> one settlement, same response =====
  sid := tests.mk('T04');
  r1 := api.submit_action(sid, 'BUYER', 'O-1', a1);
  r := api.submit_action(sid, 'SELLER', 'A-1', tests.accept(r1 ->> 'offer_id'));
  r2 := api.submit_action(sid, 'SELLER', 'A-1', tests.accept(r1 ->> 'offer_id'));
  perform tests.rec('T04-ACCEPT-FIRST', 'SETTLED', tests.outcome(r));
  perform tests.rec('T04-ACCEPT-REPLAY-SAME-STATUS', 'SETTLED', tests.outcome(r2));
  perform tests.rec('T04-ACCEPT-REPLAY-FLAG', 'true', coalesce(r2 ->> 'replayed', 'false'));
  perform tests.rec('T04-ACCEPT-REPLAY-SAME-SETTLEMENT-ID', 'true', ((r ->> 'settlement_id') = (r2 ->> 'settlement_id'))::text);
  perform tests.rec('T04-ACCEPT-REPLAY-ONE-SETTLEMENT', '1', tests.cnt('core.settlements', sid));
  perform tests.rec('T04-ACCEPT-REPLAY-TWO-ACCEPTANCES', '2', tests.cnt('core.acceptances', sid));
  -- same payload with a NEW request id after settlement is rejected by state, not replayed
  r := api.submit_action(sid, 'SELLER', 'A-2', tests.accept(r1 ->> 'offer_id'));
  perform tests.rec('T04-ACCEPT-NEW-ID-AFTER-SETTLED', 'INVALID_STATE', tests.outcome(r));

  -- ===== request id validation =====
  r := api.submit_action(sid, 'SELLER', repeat('x', 101), a1);
  perform tests.rec('T04-REQUEST-ID-101-CHARS', 'INVALID_REQUEST_ID', tests.outcome(r));
  r := api.submit_action(sid, 'SELLER', null, a1);
  perform tests.rec('T04-REQUEST-ID-NULL', 'INVALID_REQUEST_ID', tests.outcome(r));

  -- ===== create_session replay =====
  b := api.register_party('T04_BUYER'); s := api.register_party('T04_SELLER');
  ckey := 'T04_CREATE_' || gen_random_uuid()::text;
  cs1 := api.create_session(ckey, b, s, 'SKU-T04', 'kg', 'USD', tests.default_buyer(), tests.default_seller(), '{"test_tag":"T04"}'::jsonb);
  cs2 := api.create_session(ckey, b, s, 'SKU-T04', 'kg', 'USD', tests.default_buyer(), tests.default_seller(), '{"test_tag":"T04"}'::jsonb);
  perform tests.rec('T04-CREATE-FIRST-NOT-REPLAYED', 'false', cs1 ->> 'replayed');
  perform tests.rec('T04-CREATE-REPLAY-FLAG', 'true', cs2 ->> 'replayed');
  perform tests.rec('T04-CREATE-REPLAY-SAME-SESSION', 'true', ((cs1 ->> 'session_id') = (cs2 ->> 'session_id'))::text);
  perform tests.rec('T04-CREATE-ONE-SESSION-ROW', '1',
     (select count(*)::text from core.negotiation_sessions where create_request_id = ckey));
  perform tests.rec('T04-CREATE-ONE-PAIR-OF-MANDATES', '2',
     (select count(*)::text from private.mandates where session_id = (cs1 ->> 'session_id')::uuid));
  begin
    perform api.create_session(ckey, b, s, 'SKU-T04-DIFFERENT', 'kg', 'USD', tests.default_buyer(), tests.default_seller(), '{"test_tag":"T04"}'::jsonb);
    e := 'NO_ERROR';
  exception when others then e := sqlerrm; end;
  perform tests.rec('T04-CREATE-SAME-ID-DIFFERENT-PARAMS', 'IDEMPOTENCY_CONFLICT', e);
  perform tests.rec('T04-CREATE-RESPONSE-HAS-NO-MANDATE', 'false', (cs1::text like '%max_unit_price_minor%')::text);
end $$;

select test_id, expected, actual, result from (
  select n, test_id, expected, actual, result from t_results
  union all
  select 2147483647, 'SUMMARY', 'PASS ' || count(*) filter (where result = 'PASS'), 'FAIL ' || count(*) filter (where result = 'FAIL'),
         case when count(*) filter (where result = 'FAIL') = 0 then 'ALL PASS' else 'HAS FAILURES' end
  from t_results
) x order by n;
