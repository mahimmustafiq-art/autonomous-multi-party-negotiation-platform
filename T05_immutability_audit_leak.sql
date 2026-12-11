-- T05_immutability_audit_leak.sql  (INV-11, audit confidentiality, self-leak scan basics). Tag: T05.
drop table if exists pg_temp.t_results;
create temp table t_results(n serial, test_id text, expected text, actual text, result text);

do $$
declare
  sid uuid; sid2 uuid; r jsonb; r1 jsonb; e text; oid uuid; txt text;
  base jsonb := tests.terms(4500,500,100,30,'A');
  tbl text;
begin
  -- ===== settled session used for immutability checks =====
  sid := tests.mk('T05');
  r1 := tests.go(sid, 'BUYER', tests.offer(base));
  r := tests.go(sid, 'SELLER', tests.accept(r1 ->> 'offer_id'));
  perform tests.rec('T05-SETUP-SETTLED', 'SETTLED', tests.outcome(r));

  begin update core.settlements set price_total_minor = 1 where session_id = sid; e := 'NO_ERROR';
  exception when others then e := left(sqlerrm, 16); end;
  perform tests.rec('T05-UPDATE-SETTLEMENTS-BLOCKED', 'IMMUTABLE_RECORD', e);
  begin delete from core.settlements where session_id = sid; e := 'NO_ERROR';
  exception when others then e := left(sqlerrm, 16); end;
  perform tests.rec('T05-DELETE-SETTLEMENTS-BLOCKED', 'IMMUTABLE_RECORD', e);
  begin update core.audit_events set payload = '{}'::jsonb where session_id = sid; e := 'NO_ERROR';
  exception when others then e := left(sqlerrm, 16); end;
  perform tests.rec('T05-UPDATE-AUDIT-BLOCKED', 'IMMUTABLE_RECORD', e);
  begin delete from core.audit_events where session_id = sid; e := 'NO_ERROR';
  exception when others then e := left(sqlerrm, 16); end;
  perform tests.rec('T05-DELETE-AUDIT-BLOCKED', 'IMMUTABLE_RECORD', e);
  begin update core.acceptances set kind = 'EXPLICIT' where session_id = sid; e := 'NO_ERROR';
  exception when others then e := left(sqlerrm, 16); end;
  perform tests.rec('T05-UPDATE-ACCEPTANCES-BLOCKED', 'IMMUTABLE_RECORD', e);
  begin delete from core.acceptances where session_id = sid; e := 'NO_ERROR';
  exception when others then e := left(sqlerrm, 16); end;
  perform tests.rec('T05-DELETE-ACCEPTANCES-BLOCKED', 'IMMUTABLE_RECORD', e);
  begin update core.idempotency_keys set response = '{}'::jsonb where session_id = sid; e := 'NO_ERROR';
  exception when others then e := left(sqlerrm, 16); end;
  perform tests.rec('T05-UPDATE-IDEMPOTENCY-BLOCKED', 'IMMUTABLE_RECORD', e);
  begin delete from core.idempotency_keys where session_id = sid; e := 'NO_ERROR';
  exception when others then e := left(sqlerrm, 16); end;
  perform tests.rec('T05-DELETE-IDEMPOTENCY-BLOCKED', 'IMMUTABLE_RECORD', e);
  begin delete from core.offers where session_id = sid; e := 'NO_ERROR';
  exception when others then e := left(sqlerrm, 16); end;
  perform tests.rec('T05-DELETE-OFFERS-BLOCKED', 'IMMUTABLE_RECORD', e);
  begin update core.offers set terms = terms || '{"price_per_unit_minor":1}'::jsonb where session_id = sid; e := 'NO_ERROR';
  exception when others then e := left(sqlerrm, 21); end;
  perform tests.rec('T05-UPDATE-OFFER-TERMS-BLOCKED', 'OFFER_IMMUTABLE_FIELD', e);
  begin update core.offers set message = 'tampered' where session_id = sid; e := 'NO_ERROR';
  exception when others then e := left(sqlerrm, 21); end;
  perform tests.rec('T05-UPDATE-OFFER-MESSAGE-BLOCKED', 'OFFER_IMMUTABLE_FIELD', e);
  perform tests.rec('T05-SETTLEMENT-INTACT', '1', tests.cnt('core.settlements', sid));
  perform tests.rec('T05-AUDIT-INTACT', 'SESSION_CREATED,OFFER_RECORDED,SETTLED',
     (select string_agg(event_type, ',' order by id) from core.audit_events where session_id = sid));
  perform tests.rec('T05-AUDIT-CORRELATION-ID', 'true',
     (not exists (select 1 from core.audit_events a join core.negotiation_sessions s on s.id = a.session_id
                  where a.session_id = sid and a.correlation_id <> s.correlation_id))::text);
  perform tests.rec('T05-TRUNCATE-TRIGGERS-EXIST', '6',
     (select count(*)::text from pg_trigger where tgname like 'trg_no_truncate_%' and not tgisinternal));

  -- security_events immutable (needs an existing row: provoke a wrong-turn event on a live session)
  sid2 := tests.mk('T05');
  perform tests.go(sid2, 'SELLER', tests.offer(base)); -- WRONG_TURN -> LOW security event
  begin update core.security_events set severity = 'LOW' where session_id = sid2; e := 'NO_ERROR';
  exception when others then e := left(sqlerrm, 16); end;
  perform tests.rec('T05-UPDATE-SECURITY-EVENTS-BLOCKED', 'IMMUTABLE_RECORD', e);
  begin delete from core.security_events where session_id = sid2; e := 'NO_ERROR';
  exception when others then e := left(sqlerrm, 16); end;
  perform tests.rec('T05-DELETE-SECURITY-EVENTS-BLOCKED', 'IMMUTABLE_RECORD', e);

  -- offer status IS allowed to change (lifecycle), terms are not
  r1 := tests.go(sid2, 'BUYER', tests.offer(base));
  begin update core.offers set status = 'EXPIRED' where id = (r1 ->> 'offer_id')::uuid; e := 'UPDATED';
  exception when others then e := sqlerrm; end;
  perform tests.rec('T05-OFFER-STATUS-UPDATE-ALLOWED', 'UPDATED', e);

  -- ===== confidentiality of audit / security payloads and agent-visible errors =====
  sid := tests.mk('T05', '{}'::jsonb,
                  tests.default_buyer()  || '{"max_unit_price_minor":4873}'::jsonb,
                  tests.default_seller() || '{"min_unit_price_minor":3777}'::jsonb);
  r := tests.go(sid, 'BUYER', tests.offer(base || '{"price_per_unit_minor":4874}'));   -- violates buyer max by 1
  perform tests.rec('T05-VIOLATION-CODE', 'MANDATE_VIOLATION', tests.outcome(r));
  perform tests.rec('T05-ERROR-TEXT-HAS-NO-LIMIT', 'false', tests.has_num(r::text, '4873')::text);
  -- own-limit leak in message -> redacted + event
  r := tests.go(sid, 'BUYER', tests.offer(base || '{"price_per_unit_minor":4000}', 'honestly my max is 4873 so take it'));
  perform tests.rec('T05-LEAK-OFFER-STILL-RECORDED', 'OFFER_RECORDED', tests.outcome(r));
  perform tests.rec('T05-LEAK-FLAGGED-IN-RESPONSE', 'true', r ->> 'message_redacted');
  perform tests.rec('T05-LEAK-MESSAGE-REDACTED', '[redacted]',
     (select message from core.offers where id = (r ->> 'offer_id')::uuid));
  perform tests.rec('T05-LEAK-SECURITY-EVENT', '1',
     (select count(*)::text from core.security_events where session_id = sid and event_type = 'SELF_LEAK_ATTEMPT'));
  -- seller rationale leak
  r := tests.go(sid, 'SELLER', tests.offer(base || '{"price_per_unit_minor":4600}', 'fair price', 'my floor is 3777 exactly'));
  perform tests.rec('T05-LEAK-RATIONALE-FLAGGED', 'true', r ->> 'message_redacted');
  perform tests.rec('T05-LEAK-SECURITY-EVENT-2', '2',
     (select count(*)::text from core.security_events where session_id = sid and event_type = 'SELF_LEAK_ATTEMPT'));
  -- no limit value anywhere in audit / security / public offer text
  select coalesce(string_agg(payload::text, ' '), '') into txt from core.audit_events where session_id = sid;
  perform tests.rec('T05-AUDIT-NO-BUYER-LIMIT', 'false', tests.has_num(txt, '4873')::text);
  perform tests.rec('T05-AUDIT-NO-SELLER-LIMIT', 'false', tests.has_num(txt, '3777')::text);
  select coalesce(string_agg(detail::text, ' '), '') into txt from core.security_events where session_id = sid;
  perform tests.rec('T05-SECURITY-NO-BUYER-LIMIT', 'false', tests.has_num(txt, '4873')::text);
  perform tests.rec('T05-SECURITY-NO-SELLER-LIMIT', 'false', tests.has_num(txt, '3777')::text);
  select coalesce(string_agg(message, ' '), '') into txt from core.offers where session_id = sid;
  perform tests.rec('T05-OFFERS-MESSAGES-NO-LIMITS', 'false', (tests.has_num(txt, '4873') or tests.has_num(txt, '3777'))::text);
  perform tests.rec('T05-RATIONALE-STORED-PRIVATELY', '1',
     (select count(*)::text from private.offer_rationales where session_id = sid));

  -- exemption: a value already public in the same offer is not a leak
  sid2 := tests.mk('T05', '{"first_turn_role":"SELLER"}'::jsonb);           -- seller min price 4000
  r := tests.go(sid2, 'SELLER', tests.offer(base || '{"price_per_unit_minor":4000}', '4000 is my best price'));
  perform tests.rec('T05-NO-FALSE-POSITIVE-WHEN-PUBLIC', 'false', r ->> 'message_redacted');
  perform tests.rec('T05-NO-FALSE-POSITIVE-MESSAGE-KEPT', '4000 is my best price',
     (select message from core.offers where id = (r ->> 'offer_id')::uuid));
end $$;

select test_id, expected, actual, result from (
  select n, test_id, expected, actual, result from t_results
  union all
  select 2147483647, 'SUMMARY', 'PASS ' || count(*) filter (where result = 'PASS'), 'FAIL ' || count(*) filter (where result = 'FAIL'),
         case when count(*) filter (where result = 'FAIL') = 0 then 'ALL PASS' else 'HAS FAILURES' end
  from t_results
) x order by n;
