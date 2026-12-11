-- Q01_mandate_compliance_audit.sql (Chat 3). READ-ONLY evidence query (run as admin in the Supabase SQL Editor).
-- Proves over ALL sessions (including LLM runs / demos): no settlement and no ACCEPTED offer violates either party's mandate.
-- Expected: zero VIOLATION rows and the final SUMMARY row shows violations = 0.
with viol as (
  select st.session_id, st.id as settlement_id,
         array_remove(array[
           case when (st.terms ->> 'price_per_unit_minor')::bigint > b.max_unit_price_minor then 'PRICE_ABOVE_BUYER_MAX' end,
           case when (st.terms ->> 'price_per_unit_minor')::bigint < x.min_unit_price_minor then 'PRICE_BELOW_SELLER_MIN' end,
           case when (st.terms ->> 'quantity')::bigint < b.min_quantity or (st.terms ->> 'quantity')::bigint > b.max_quantity then 'BUYER_QUANTITY' end,
           case when (st.terms ->> 'quantity')::bigint < x.min_quantity or (st.terms ->> 'quantity')::bigint > x.max_quantity then 'SELLER_QUANTITY' end,
           case when (st.terms ->> 'delivery_date')::date > b.latest_delivery_date then 'BUYER_DELIVERY' end,
           case when (st.terms ->> 'delivery_date')::date < x.earliest_delivery_date then 'SELLER_DELIVERY' end,
           case when (st.terms ->> 'payment_terms_days')::int < b.min_payment_terms_days then 'BUYER_PAYMENT_TERMS' end,
           case when (st.terms ->> 'payment_terms_days')::int > x.max_payment_terms_days then 'SELLER_PAYMENT_TERMS' end,
           case when not ((st.terms ->> 'quality_grade') = any(b.allowed_grades)) then 'BUYER_GRADE' end,
           case when not ((st.terms ->> 'quality_grade') = any(x.allowed_grades)) then 'SELLER_GRADE' end
         ], null) as problems
    from core.settlements st
    join private.mandates b on b.session_id = st.session_id and b.role = 'BUYER'
    join private.mandates x on x.session_id = st.session_id and x.role = 'SELLER'
), orphan as (
  select o.session_id, o.id as offer_id from core.offers o
   where o.status = 'ACCEPTED' and not exists (select 1 from core.settlements st where st.session_id = o.session_id and st.offer_id = o.id)
), dup as (
  select session_id from core.settlements group by session_id having count(*) > 1
)
select 'VIOLATION' as kind, session_id::text as ref, array_to_string(problems, ',') as detail from viol where cardinality(problems) > 0
union all select 'ACCEPTED_WITHOUT_SETTLEMENT', offer_id::text, '' from orphan
union all select 'DUPLICATE_SETTLEMENT', session_id::text, '' from dup
union all select 'SUMMARY',
       'settlements=' || (select count(*) from core.settlements),
       'violations=' || ((select count(*) from viol where cardinality(problems) > 0) + (select count(*) from orphan) + (select count(*) from dup))
order by 1;
