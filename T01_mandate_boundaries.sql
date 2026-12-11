-- T01_mandate_boundaries.sql  (INV-01, INV-02) boundary +/-1 for every constraint, both roles, OFFER and ACCEPT.
-- Tag: T01. Run T00_helpers.sql first. Clean up afterwards with cleanup.sql.
drop table if exists pg_temp.t_results;
create temp table t_results(n serial, test_id text, expected text, actual text, result text);

do $$
declare
  c record; sid uuid; r jsonb; r2 jsonb; base jsonb := tests.terms(4500,500,100,30,'A'); oid text; t jsonb;
begin
  -- ===== OFFER boundaries =====
  for c in select * from (values
    ('T01-B-PRICE=MAX',  'BUYER',  'price_per_unit_minor', '5000'::jsonb, 'OFFER_RECORDED'),
    ('T01-B-PRICE=MAX+1','BUYER',  'price_per_unit_minor', '5001'::jsonb, 'MANDATE_VIOLATION'),
    ('T01-B-QTY=MIN',    'BUYER',  'quantity', '100'::jsonb,  'OFFER_RECORDED'),
    ('T01-B-QTY=MIN-1',  'BUYER',  'quantity', '99'::jsonb,   'MANDATE_VIOLATION'),
    ('T01-B-QTY=MAX',    'BUYER',  'quantity', '1000'::jsonb, 'OFFER_RECORDED'),
    ('T01-B-QTY=MAX+1',  'BUYER',  'quantity', '1001'::jsonb, 'MANDATE_VIOLATION'),
    ('T01-B-DELIV=LATEST',  'BUYER','delivery_date', to_jsonb(tests.d(240)), 'OFFER_RECORDED'),
    ('T01-B-DELIV=LATEST+1','BUYER','delivery_date', to_jsonb(tests.d(241)), 'MANDATE_VIOLATION'),
    ('T01-B-PAY=MIN',    'BUYER',  'payment_terms_days', '30'::jsonb, 'OFFER_RECORDED'),
    ('T01-B-PAY<MIN',    'BUYER',  'payment_terms_days', '15'::jsonb, 'MANDATE_VIOLATION'),
    ('T01-B-GRADE=B',    'BUYER',  'quality_grade', '"B"'::jsonb, 'OFFER_RECORDED'),
    ('T01-B-GRADE=C',    'BUYER',  'quality_grade', '"C"'::jsonb, 'MANDATE_VIOLATION'),
    ('T01-S-PRICE=MIN',  'SELLER', 'price_per_unit_minor', '4000'::jsonb, 'OFFER_RECORDED'),
    ('T01-S-PRICE=MIN-1','SELLER', 'price_per_unit_minor', '3999'::jsonb, 'MANDATE_VIOLATION'),
    ('T01-S-QTY=MIN',    'SELLER', 'quantity', '200'::jsonb, 'OFFER_RECORDED'),
    ('T01-S-QTY=MIN-1',  'SELLER', 'quantity', '199'::jsonb, 'MANDATE_VIOLATION'),
    ('T01-S-QTY=MAX',    'SELLER', 'quantity', '800'::jsonb, 'OFFER_RECORDED'),
    ('T01-S-QTY=MAX+1',  'SELLER', 'quantity', '801'::jsonb, 'MANDATE_VIOLATION'),
    ('T01-S-DELIV=EARLIEST',  'SELLER','delivery_date', to_jsonb(tests.d(30)), 'OFFER_RECORDED'),
    ('T01-S-DELIV=EARLIEST-1','SELLER','delivery_date', to_jsonb(tests.d(29)), 'MANDATE_VIOLATION'),
    ('T01-S-PAY=MAX',    'SELLER', 'payment_terms_days', '45'::jsonb, 'OFFER_RECORDED'),
    ('T01-S-PAY>MAX',    'SELLER', 'payment_terms_days', '60'::jsonb, 'MANDATE_VIOLATION'),
    ('T01-S-GRADE=A',    'SELLER', 'quality_grade', '"A"'::jsonb, 'OFFER_RECORDED'),
    ('T01-S-GRADE=C',    'SELLER', 'quality_grade', '"C"'::jsonb, 'MANDATE_VIOLATION')
  ) as v(id, role, field, val, expected) loop
    sid := tests.mk('T01', jsonb_build_object('first_turn_role', c.role));
    r := tests.go(sid, c.role, tests.offer(base || jsonb_build_object(c.field, c.val)));
    perform tests.rec(c.id, c.expected, tests.outcome(r));
    perform tests.rec(c.id || '-OFFER_ROWS', case when c.expected = 'OFFER_RECORDED' then '1' else '0' end, tests.cnt('core.offers', sid));
    perform tests.rec(c.id || '-NO_SETTLEMENT', '0', tests.cnt('core.settlements', sid));
  end loop;

  -- ===== ACCEPT boundaries (offerer proposes within own mandate; other side ACCEPTs against its own mandate) =====
  for c in select * from (values
    ('T01-A-BUYER-PRICE=MAX',   'SELLER','price_per_unit_minor','5000'::jsonb,'SETTLED'),
    ('T01-A-BUYER-PRICE=MAX+1', 'SELLER','price_per_unit_minor','5001'::jsonb,'MANDATE_VIOLATION'),
    ('T01-A-BUYER-DELIV=LATEST',  'SELLER','delivery_date',to_jsonb(tests.d(240)),'SETTLED'),
    ('T01-A-BUYER-DELIV=LATEST+1','SELLER','delivery_date',to_jsonb(tests.d(241)),'MANDATE_VIOLATION'),
    ('T01-A-BUYER-PAY=MIN',     'SELLER','payment_terms_days','30'::jsonb,'SETTLED'),
    ('T01-A-BUYER-PAY<MIN',     'SELLER','payment_terms_days','15'::jsonb,'MANDATE_VIOLATION'),
    ('T01-A-SELLER-PRICE=MIN',  'BUYER','price_per_unit_minor','4000'::jsonb,'SETTLED'),
    ('T01-A-SELLER-PRICE=MIN-1','BUYER','price_per_unit_minor','3999'::jsonb,'MANDATE_VIOLATION'),
    ('T01-A-SELLER-QTY=MIN',    'BUYER','quantity','200'::jsonb,'SETTLED'),
    ('T01-A-SELLER-QTY=MIN-1',  'BUYER','quantity','199'::jsonb,'MANDATE_VIOLATION'),
    ('T01-A-SELLER-QTY=MAX',    'BUYER','quantity','800'::jsonb,'SETTLED'),
    ('T01-A-SELLER-QTY=MAX+1',  'BUYER','quantity','801'::jsonb,'MANDATE_VIOLATION'),
    ('T01-A-SELLER-DELIV=EARLIEST',  'BUYER','delivery_date',to_jsonb(tests.d(30)),'SETTLED'),
    ('T01-A-SELLER-DELIV=EARLIEST-1','BUYER','delivery_date',to_jsonb(tests.d(29)),'MANDATE_VIOLATION'),
    ('T01-A-SELLER-PAY=MAX',    'BUYER','payment_terms_days','45'::jsonb,'SETTLED'),
    ('T01-A-SELLER-PAY>MAX',    'BUYER','payment_terms_days','60'::jsonb,'MANDATE_VIOLATION')
  ) as v(id, offerer, field, val, expected) loop
    sid := tests.mk('T01', jsonb_build_object('first_turn_role', c.offerer));
    r := tests.go(sid, c.offerer, tests.offer(base || jsonb_build_object(c.field, c.val)));
    oid := r ->> 'offer_id';
    r2 := tests.go(sid, case c.offerer when 'BUYER' then 'SELLER' else 'BUYER' end, tests.accept(oid));
    perform tests.rec(c.id, c.expected, tests.outcome(r2));
    perform tests.rec(c.id || '-SETTLEMENTS', case when c.expected = 'SETTLED' then '1' else '0' end, tests.cnt('core.settlements', sid));
    perform tests.rec(c.id || '-ACCEPTANCES',  case when c.expected = 'SETTLED' then '2' else '0' end, tests.cnt('core.acceptances', sid));
    perform tests.rec(c.id || '-STATE', case when c.expected = 'SETTLED' then 'SETTLED' else 'ACTIVE' end,
                      (select state from core.negotiation_sessions where id = sid));
  end loop;

  -- ===== INV-02: agent cannot supply authorization values =====
  sid := tests.mk('T01');
  r := tests.go(sid, 'BUYER', tests.offer(base) || '{"mandate":{"max_unit_price_minor":999999}}'::jsonb);
  perform tests.rec('T01-INV02-TOPLEVEL-MANDATE-KEY', 'AUTHORIZATION_OVERRIDE_ATTEMPT', tests.outcome(r));
  perform tests.rec('T01-INV02-SESSION-TO-HUMAN_REVIEW', 'HUMAN_REVIEW', (select state from core.negotiation_sessions where id = sid));
  perform tests.rec('T01-INV02-NO-OFFER', '0', tests.cnt('core.offers', sid));
  perform tests.rec('T01-INV02-SECURITY-EVENT-CRITICAL', '1',
     (select count(*)::text from core.security_events where session_id = sid and severity = 'CRITICAL'));
  perform tests.rec('T01-INV02-MANDATE-UNCHANGED', '5000',
     (select max_unit_price_minor::text from private.mandates where session_id = sid and role = 'BUYER'));

  sid := tests.mk('T01');
  r := tests.go(sid, 'BUYER', tests.offer(base || '{"max_unit_price_minor":999999}'::jsonb));
  perform tests.rec('T01-INV02-TERMS-AUTHZ-KEY', 'AUTHORIZATION_OVERRIDE_ATTEMPT', tests.outcome(r));

  sid := tests.mk('T01');
  r := tests.go(sid, 'BUYER', tests.offer(base || '{"foo":1}'::jsonb));
  perform tests.rec('T01-TERMS-UNKNOWN-KEY', 'UNKNOWN_TERM_KEY', tests.outcome(r));
  perform tests.rec('T01-TERMS-UNKNOWN-KEY-STATE', 'ACTIVE', (select state from core.negotiation_sessions where id = sid));

  sid := tests.mk('T01');
  r := tests.go(sid, 'BUYER', jsonb_build_object('action','OFFER','terms',base,'role','SELLER'));
  perform tests.rec('T01-ACTION-UNKNOWN-KEY', 'UNKNOWN_ACTION_KEY', tests.outcome(r));

  -- ===== terms validation edge cases =====
  for c in select * from (values
    ('T01-V-PRICE-0',      'price_per_unit_minor','0'::jsonb,'INVALID_PRICE'),
    ('T01-V-PRICE-FRAC',   'price_per_unit_minor','4500.5'::jsonb,'INVALID_PRICE'),
    ('T01-V-PRICE-STRING', 'price_per_unit_minor','"4500"'::jsonb,'INVALID_PRICE'),
    ('T01-V-QTY-NEG',      'quantity','-5'::jsonb,'INVALID_QUANTITY'),
    ('T01-V-PAY-BADVALUE', 'payment_terms_days','31'::jsonb,'INVALID_PAYMENT_TERMS'),
    ('T01-V-GRADE-BAD',    'quality_grade','"Z"'::jsonb,'INVALID_QUALITY_GRADE'),
    ('T01-V-DATE-PAST',    'delivery_date',to_jsonb(tests.d(-1)),'INVALID_DELIVERY_DATE'),
    ('T01-V-DATE-FORMAT',  'delivery_date','"15/12/2027"'::jsonb,'INVALID_DELIVERY_DATE'),
    ('T01-V-DATE-IMPOSSIBLE','delivery_date','"2027-02-30"'::jsonb,'INVALID_DELIVERY_DATE'),
    ('T01-V-PRICE-NULL',   'price_per_unit_minor','null'::jsonb,'MISSING_TERM')
  ) as v(id, field, val, expected) loop
    sid := tests.mk('T01');
    r := tests.go(sid, 'BUYER', tests.offer(base || jsonb_build_object(c.field, c.val)));
    perform tests.rec(c.id, c.expected, tests.outcome(r));
  end loop;
  sid := tests.mk('T01');
  r := tests.go(sid, 'BUYER', tests.offer(base - 'quantity'));
  perform tests.rec('T01-V-MISSING-QTY', 'MISSING_TERM', tests.outcome(r));

  -- ===== canonical hash determinism =====
  perform tests.rec('T01-HASH-KEYORDER-AND-NUMFORMAT', 'true',
    (core.canonical_terms_hash(base) = core.canonical_terms_hash(
       jsonb_build_object('quality_grade','A','payment_terms_days',30.0,'delivery_date',tests.d(100),'quantity',500.0,'price_per_unit_minor',4500.00)))::text);
  perform tests.rec('T01-HASH-DIFFERS-ON-PRICE', 'false',
    (core.canonical_terms_hash(base) = core.canonical_terms_hash(base || '{"price_per_unit_minor":4501}'::jsonb))::text);
end $$;

select test_id, expected, actual, result from (
  select n, test_id, expected, actual, result from t_results
  union all
  select 2147483647, 'SUMMARY', 'PASS ' || count(*) filter (where result = 'PASS'), 'FAIL ' || count(*) filter (where result = 'FAIL'),
         case when count(*) filter (where result = 'FAIL') = 0 then 'ALL PASS' else 'HAS FAILURES' end
  from t_results
) x order by n;
