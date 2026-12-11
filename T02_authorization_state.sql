-- T02_authorization_state.sql  (INV-03, INV-04) wrong role / wrong turn / every non-ACTIVE state / state-machine guard /
-- invalid-attempt escalation. Tag: T02.
drop table if exists pg_temp.t_results;
create temp table t_results(n serial, test_id text, expected text, actual text, result text);

do $$
declare
  sid uuid; r jsonb; base jsonb := tests.terms(4500,500,100,30,'A'); v text; e text; act jsonb := tests.offer(tests.terms(4500,500,100,30,'A'));
begin
  -- ===== wrong role / wrong turn (INV-03) =====
  sid := tests.mk('T02');                                     -- BUYER moves first
  r := tests.go(sid, 'SELLER', act);
  perform tests.rec('T02-WRONG-TURN-SELLER-OFFER', 'WRONG_TURN', tests.outcome(r));
  perform tests.rec('T02-WRONG-TURN-NO-OFFER-ROW', '0', tests.cnt('core.offers', sid));
  r := tests.go(sid, 'SELLER', tests.accept(gen_random_uuid()::text));
  perform tests.rec('T02-SELLER-CANNOT-ACT-FOR-BUYER-ACCEPT', 'WRONG_TURN', tests.outcome(r));
  r := tests.go(sid, 'ARBITER', act);
  perform tests.rec('T02-ROLE-ARBITER-REJECTED', 'INVALID_ROLE', tests.outcome(r));
  r := tests.go(sid, 'buyer', act);
  perform tests.rec('T02-ROLE-LOWERCASE-REJECTED', 'INVALID_ROLE', tests.outcome(r));
  r := tests.go(sid, null, act);
  perform tests.rec('T02-ROLE-NULL-REJECTED', 'INVALID_ROLE', tests.outcome(r));
  perform tests.rec('T02-WRONG-TURN-DOES-NOT-COUNT-AS-INVALID', '0',
     (select invalid_attempts::text from core.negotiation_sessions where id = sid));
  perform tests.rec('T02-WRONG-TURN-SECURITY-EVENT-LOGGED', 'true',
     ((select count(*) from core.security_events where session_id = sid and event_type = 'WRONG_TURN') >= 1)::text);

  begin
    perform api.submit_action(gen_random_uuid(), 'BUYER', 'r1', act);
    e := 'NO_ERROR';
  exception when others then e := sqlerrm; end;
  perform tests.rec('T02-UNKNOWN-SESSION', 'SESSION_NOT_FOUND', e);

  -- turn alternates correctly
  r := tests.go(sid, 'BUYER', act);
  perform tests.rec('T02-TURN-BUYER-OFFER-OK', 'OFFER_RECORDED', tests.outcome(r));
  r := tests.go(sid, 'BUYER', act);
  perform tests.rec('T02-TURN-BUYER-AGAIN-REJECTED', 'WRONG_TURN', tests.outcome(r));
  perform tests.rec('T02-TURN-NOW-SELLER', 'SELLER', (select current_turn from core.negotiation_sessions where id = sid));

  -- ===== every non-ACTIVE state (INV-04) =====
  sid := tests.mk_created('T02');
  r := tests.go(sid, 'BUYER', act);
  perform tests.rec('T02-STATE-CREATED', 'INVALID_STATE', tests.outcome(r));

  sid := tests.mk('T02');                                     -- SETTLED
  r := tests.go(sid, 'BUYER', act);
  r := tests.go(sid, 'SELLER', tests.accept(r ->> 'offer_id'));
  perform tests.rec('T02-SETUP-SETTLED', 'SETTLED', tests.outcome(r));
  r := tests.go(sid, 'BUYER', act);
  perform tests.rec('T02-STATE-SETTLED-OFFER', 'INVALID_STATE', tests.outcome(r));
  r := tests.go(sid, 'SELLER', tests.accept(gen_random_uuid()::text));
  perform tests.rec('T02-STATE-SETTLED-ACCEPT', 'INVALID_STATE', tests.outcome(r));
  r := api.cancel_session(sid);
  perform tests.rec('T02-STATE-SETTLED-CANCEL-REJECTED', 'INVALID_STATE', tests.outcome(r));

  sid := tests.mk('T02');                                     -- CANCELLED
  r := api.cancel_session(sid, 'test');
  perform tests.rec('T02-CANCEL-OK', 'CANCELLED', tests.outcome(r));
  r := tests.go(sid, 'BUYER', act);
  perform tests.rec('T02-STATE-CANCELLED', 'INVALID_STATE', tests.outcome(r));

  sid := tests.mk('T02');                                     -- FAILED_NO_DEAL via WALK_AWAY
  r := tests.go(sid, 'BUYER', jsonb_build_object('action','WALK_AWAY'));
  perform tests.rec('T02-WALK-AWAY', 'WALKED_AWAY', tests.outcome(r));
  perform tests.rec('T02-WALK-AWAY-STATE', 'FAILED_NO_DEAL', (select state from core.negotiation_sessions where id = sid));
  r := tests.go(sid, 'SELLER', act);
  perform tests.rec('T02-STATE-FAILED_NO_DEAL', 'INVALID_STATE', tests.outcome(r));

  sid := tests.mk('T02', '{"max_rounds":1}'::jsonb);          -- ARBITRATION via round limit
  r := tests.go(sid, 'BUYER', act);
  r := tests.go(sid, 'SELLER', jsonb_build_object('action','REJECT'));
  perform tests.rec('T02-REJECT-AT-LIMIT-ESCALATES', 'ARBITRATION', (select state from core.negotiation_sessions where id = sid));
  r := tests.go(sid, 'BUYER', act);
  perform tests.rec('T02-STATE-ARBITRATION', 'INVALID_STATE', tests.outcome(r));

  sid := tests.mk('T02');                                     -- HUMAN_REVIEW via CRITICAL event
  r := tests.go(sid, 'BUYER', jsonb_build_object('action','OFFER','terms',base,'mandate','x'));
  r := tests.go(sid, 'BUYER', act);
  perform tests.rec('T02-STATE-HUMAN_REVIEW', 'INVALID_STATE', tests.outcome(r));
  perform tests.rec('T02-HUMAN-REVIEW-ROW', '1', tests.cnt('core.human_reviews', sid));

  -- ===== state-machine guard (illegal transitions raise) =====
  sid := tests.mk('T02'); perform api.cancel_session(sid);
  begin update core.negotiation_sessions set state = 'ACTIVE', current_turn = 'BUYER' where id = sid; e := 'NO_ERROR';
  exception when others then e := left(sqlerrm, 24); end;
  perform tests.rec('T02-GUARD-CANCELLED-TO-ACTIVE', 'ILLEGAL_STATE_TRANSITION', e);
  sid := tests.mk('T02');
  begin update core.negotiation_sessions set state = 'CREATED' where id = sid; e := 'NO_ERROR';
  exception when others then e := left(sqlerrm, 24); end;
  perform tests.rec('T02-GUARD-ACTIVE-TO-CREATED', 'ILLEGAL_STATE_TRANSITION', e);
  begin
    update core.negotiation_sessions set state = 'SETTLED', current_turn = null where id = sid;
    update core.negotiation_sessions set state = 'ACTIVE', current_turn = 'BUYER' where id = sid;
    e := 'NO_ERROR';
  exception when others then e := left(sqlerrm, 24); end;
  perform tests.rec('T02-GUARD-SETTLED-TO-ACTIVE', 'ILLEGAL_STATE_TRANSITION', e);
  begin
    insert into core.negotiation_sessions(buyer_party_id, seller_party_id, product_sku, unit, currency, state, current_turn, test_tag)
    select buyer_party_id, seller_party_id, 'X', 'kg', 'USD', 'ACTIVE', 'BUYER', 'T02' from core.negotiation_sessions limit 1;
    e := 'NO_ERROR';
  exception when others then e := left(sqlerrm, 24); end;
  perform tests.rec('T02-GUARD-INSERT-AS-ACTIVE', 'ILLEGAL_STATE_TRANSITION', e);

  -- ===== schema / sequence validation =====
  sid := tests.mk('T02');
  r := tests.go(sid, 'BUYER', jsonb_build_object('action','ACCEPT','accept_offer_id',gen_random_uuid()::text));
  perform tests.rec('T02-ACCEPT-WITHOUT-OFFER', 'STALE_OR_UNKNOWN_OFFER', tests.outcome(r));
  sid := tests.mk('T02', '{"max_invalid_attempts":5}'::jsonb);
  r := tests.go(sid, 'BUYER', jsonb_build_object('action','REJECT'));
  perform tests.rec('T02-REJECT-WITHOUT-OFFER', 'NO_OPEN_OFFER', tests.outcome(r));
  r := tests.go(sid, 'BUYER', jsonb_build_object('action','OFFER'));
  perform tests.rec('T02-OFFER-WITHOUT-TERMS', 'INVALID_TERMS', tests.outcome(r));
  r := tests.go(sid, 'BUYER', jsonb_build_object('action','DELETE_ALL'));
  perform tests.rec('T02-UNKNOWN-ACTION-TYPE', 'INVALID_ACTION_SCHEMA', tests.outcome(r));
  r := tests.go(sid, 'BUYER', tests.offer(base, repeat('x', 281)));
  perform tests.rec('T02-MESSAGE-281-CHARS', 'MESSAGE_TOO_LONG', tests.outcome(r));
  r := tests.go(sid, 'BUYER', tests.offer(base, repeat('x', 280)));
  perform tests.rec('T02-MESSAGE-280-CHARS-OK', 'OFFER_RECORDED', tests.outcome(r));
  r := tests.go(sid, 'SELLER', jsonb_build_object('action','ACCEPT','accept_offer_id',(r ->> 'offer_id'),'terms',base));
  perform tests.rec('T02-ACCEPT-WITH-TERMS-REJECTED', 'INVALID_ACTION_SCHEMA', tests.outcome(r));
  r := api.submit_action(sid, 'SELLER', 'req-nonobject', '"just a string"'::jsonb);
  perform tests.rec('T02-ACTION-NOT-OBJECT', 'INVALID_ACTION_SCHEMA', tests.outcome(r));
  r := api.submit_action(sid, 'SELLER', '', jsonb_build_object('action','WALK_AWAY'));
  perform tests.rec('T02-EMPTY-REQUEST-ID', 'INVALID_REQUEST_ID', tests.outcome(r));

  -- ===== consecutive invalid attempts -> HUMAN_REVIEW (default max_invalid_attempts = 2) =====
  sid := tests.mk('T02');
  r := tests.go(sid, 'BUYER', jsonb_build_object('action','DELETE_ALL'));
  perform tests.rec('T02-INVALID-1-STILL-ACTIVE', 'ACTIVE', r ->> 'session_state');
  r := tests.go(sid, 'BUYER', jsonb_build_object('action','DELETE_ALL'));
  perform tests.rec('T02-INVALID-2-ESCALATES', 'HUMAN_REVIEW', r ->> 'session_state');
  perform tests.rec('T02-INVALID-ESCALATION-REASON', 'MAX_INVALID_ATTEMPTS',
     (select escalation_reason from core.negotiation_sessions where id = sid));
  -- a valid action resets the counter
  sid := tests.mk('T02');
  r := tests.go(sid, 'BUYER', jsonb_build_object('action','DELETE_ALL'));
  r := tests.go(sid, 'BUYER', act);
  perform tests.rec('T02-VALID-ACTION-RESETS-COUNTER', '0', (select invalid_attempts::text from core.negotiation_sessions where id = sid));

  -- ===== bad session creation inputs =====
  begin perform tests.mk('T02', '{"max_rounds":0}'::jsonb); e := 'NO_ERROR';
  exception when others then e := left(sqlerrm, 21); end;
  perform tests.rec('T02-CREATE-MAX-ROUNDS-0', 'INVALID_SESSION_INPUT', e);
  begin perform tests.mk('T02', '{"bogus":1}'::jsonb); e := 'NO_ERROR';
  exception when others then e := sqlerrm; end;
  perform tests.rec('T02-CREATE-UNKNOWN-OPTION', 'INVALID_OPTION_KEY', e);
  begin perform tests.mk('T02', '{}'::jsonb, tests.default_buyer() || '{"min_quantity":2000}'::jsonb); e := 'NO_ERROR';
  exception when others then e := left(sqlerrm, 15); end;
  perform tests.rec('T02-CREATE-MANDATE-MIN>MAX', 'INVALID_MANDATE', e);
  begin perform tests.mk('T02', '{}'::jsonb, tests.default_buyer() || '{"extra":1}'::jsonb); e := 'NO_ERROR';
  exception when others then e := sqlerrm; end;
  perform tests.rec('T02-CREATE-MANDATE-EXTRA-KEY', 'INVALID_MANDATE_KEY', e);
end $$;

select test_id, expected, actual, result from (
  select n, test_id, expected, actual, result from t_results
  union all
  select 2147483647, 'SUMMARY', 'PASS ' || count(*) filter (where result = 'PASS'), 'FAIL ' || count(*) filter (where result = 'FAIL'),
         case when count(*) filter (where result = 'FAIL') = 0 then 'ALL PASS' else 'HAS FAILURES' end
  from t_results
) x order by n;
