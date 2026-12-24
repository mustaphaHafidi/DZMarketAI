-- Droits d'ecriture sur les commandes. A lancer UNIQUEMENT sur une copie jetable
-- de la structure (jamais en production) :
--   psql -v guard=0 -f test.sql   avant up.sql (les acces abusifs passent)
--   psql -v guard=1 -f test.sql   apres up.sql (ils sont refuses)
-- Tout se passe dans une transaction annulee a la fin.
\set ON_ERROR_STOP on
\if :{?guard}
\else
  \set guard 1
\endif
begin;

create temp table results(n serial, name text, ok boolean, detail text);
create temp table ids(k text primary key, v text);

-- Runs one statement as a given role and returns 'ok:<rows>' or the error.
-- p_keep = false rolls the statement back so that each case is independent.
create function pg_temp.run(p_role text, p_sub text, p_sql text, p_keep boolean)
returns text language plpgsql as $$
declare n bigint; out text;
begin
  begin
    perform set_config('request.jwt.claims',
      json_build_object('role', p_role, 'sub', p_sub)::text, true);
    perform set_config('request.jwt.claim.sub', coalesce(p_sub, ''), true);
    perform set_config('request.jwt.claim.role', p_role, true);
    execute format('set local role %I', p_role);
    execute p_sql;
    get diagnostics n = row_count;
    if not p_keep then
      raise exception using errcode = 'P0099', message = n::text;
    end if;
    out := 'ok:' || n;
  exception
    when sqlstate 'P0099' then out := 'ok:' || sqlerrm;
    when others then out := sqlstate || ' ' || sqlerrm;
  end;
  reset role;
  return out;
end $$;

-- Expected: 'pass' = one row written, 'deny' = refused, 'none' = no row touched.
create function pg_temp.case_(p_guard int, p_name text, p_role text, p_sub text,
  p_sql text, p_before text, p_after text) returns void language plpgsql as $$
declare
  r text := pg_temp.run(p_role, p_sub, p_sql, false);
  want text := case when p_guard = 1 then p_after else p_before end;
begin
  insert into results(name, ok, detail) values (p_name || ' [' || want || ']',
    case want when 'pass' then r = 'ok:1' when 'none' then r = 'ok:0'
      else r like '42501%' end, r);
end $$;

create function pg_temp.check_(p_name text, p_ok boolean, p_detail text default '')
returns void language sql as
$$ insert into results(name, ok, detail) values (p_name, coalesce(p_ok, false), p_detail) $$;

insert into ids values
  ('buyer', '11111111-1111-1111-1111-111111111111'),
  ('seller', '22222222-2222-2222-2222-222222222222'),
  ('stranger', '33333333-3333-3333-3333-333333333333'),
  ('driver', '44444444-4444-4444-4444-444444444444');
insert into auth.users(id, email) select v::uuid, k || '@test.invalid' from ids;
insert into public.profiles(id, email)
  select v::uuid, k || '@test.invalid' from ids on conflict (id) do nothing;
select v as buyer from ids where k = 'buyer' \gset
select v as seller from ids where k = 'seller' \gset
select v as stranger from ids where k = 'stranger' \gset
select v as driver from ids where k = 'driver' \gset

insert into public.couriers(name, code)
  values ('Yalidine', 'yalidine'), ('Guepex', 'guepex') on conflict do nothing;

insert into public.products(title, price, owner_id, stock_quantity)
  values ('Test parcours', 1000, :'seller', 5) returning id as p1 \gset
insert into public.products(title, price, owner_id, stock_quantity)
  values ('Test matrice', 1000, :'seller', 5) returning id as p2 \gset
insert into public.products(title, price, owner_id, stock_quantity)
  values ('Test insertion', 1000, :'seller', 5) returning id as p3 \gset
insert into public.products(title, price, owner_id, stock_quantity)
  values ('Test expiration', 1000, :'seller', 5) returning id as p4 \gset

-- ===== Real journeys of the app (effects kept) =====
select pg_temp.run('authenticated', :'buyer', format(
  'select public.create_order(%s, null, %L, %L, %L, null, %L, %L, 500, 0, %L)',
  :p1, 'cod', 'standard', 'courier', 'yalidine', 'Yalidine', '{"fee":500}'),
  true) as created \gset
select coalesce(max(id), 0) as ord from public.orders where product_id = :p1 \gset
select pg_temp.check_('journey: buyer creates through create_order',
  :ord > 0, :'created');
select stock_quantity as stock_created from public.products where id = :p1 \gset

select pg_temp.run('authenticated', :'seller', format(
  'update public.orders set status = %L, courier_id = %L, courier_name = %L,
     tracking_number = %L, delivery_method = %L, shipping_cost = 600,
     delivery_cost = 600, fee_amount = 50 where id = %s',
  'shipped', 'guepex', 'Guepex', 'TRK-1', 'courier', :ord), true) as shipped \gset
select pg_temp.check_('journey: seller ships (same fields as the app)',
  :'shipped' = 'ok:1', :'shipped');

select pg_temp.run('authenticated', :'seller', format(
  'update public.orders set status = %L where id = %s', 'delivered', :ord),
  true) as delivered \gset
select pg_temp.check_('journey: seller marks delivered', :'delivered' = 'ok:1',
  :'delivered');
select pg_temp.check_('journey: stock witness set by the delivery trigger',
  (select stock_applied from public.orders where id = :ord));
select pg_temp.check_('journey: status notifications emitted',
  (select count(*) > 0 from public.notification_events
    where user_id = :'buyer' and dedupe_key like 'order:' || :ord || ':status:%'));
select stock_quantity as stock_delivered from public.products where id = :p1 \gset

select pg_temp.run('service_role', null, format(
  'update public.orders set courier_id = %L, courier_name = %L,
     delivery_method = %L, shipping_cost = 700, delivery_cost = 700,
     tracking_number = %L, label_url = %L, status = %L where id = %s',
  'yalidine', 'Yalidine', 'courier', 'TRK-2', 'https://example.invalid/l.pdf',
  'shipped', :ord), true) as server_ship \gset
select pg_temp.check_('journey: shipment function writes (service key)',
  :'server_ship' = 'ok:1', :'server_ship');

insert into public.orders(product_id, buyer_id, seller_id, status, created_at,
    delivery_method, shipping_option)
  values (:p4, :'buyer', :'seller', 'pending', now() - interval '10 days',
    'courier', 'standard')
  returning id as old_ord \gset
select pg_temp.run('service_role', null,
  $q$select public.cancel_stale_orders(interval '3 days')$q$, true) as stale \gset
select pg_temp.check_('journey: expired order cancelled by the server job',
  (select status = 'cancelled' from public.orders where id = :old_ord), :'stale');

-- ===== Write matrix (each case rolled back) =====
insert into public.orders(product_id, buyer_id, seller_id, driver_id, status,
    sale_price, courier_id)
  values (:p2, :'buyer', :'seller', :'driver', 'pending', 1000, 'yalidine')
  returning id as m \gset

select pg_temp.case_(:guard, 'buyer: ' || c.name, 'authenticated', :'buyer',
  format('update public.orders set %s where id = %s', c.set_, :m), c.b, c.a)
from (values
  ('choose delivery (app fallback)', $q$shipping_selection = '{"fee":1}'$q$, 'pass', 'pass'),
  ('rewrite the same value', $q$status = status$q$, 'pass', 'pass'),
  ('set delivered', $q$status = 'delivered'$q$, 'pass', 'deny'),
  ('set cancelled', $q$status = 'cancelled'$q$, 'pass', 'deny'),
  ('set paid', $q$payment_status = 'paid'$q$, 'pass', 'deny'),
  ('change date', $q$created_at = now() - interval '400 days'$q$, 'pass', 'deny'),
  ('change price', $q$sale_price = 1$q$, 'pass', 'deny'),
  ('change stock witness', $q$stock_applied = true$q$, 'pass', 'deny'),
  ('tracking number alone', $q$tracking_number = 'X'$q$, 'deny', 'deny'),
  ('become the seller', format('seller_id = %L', :'buyer'), 'pass', 'deny'),
  ('become the seller and set tracking',
     format($q$seller_id = %L, tracking_number = 'X'$q$, :'buyer'), 'pass', 'deny')
) as c(name, set_, b, a);

select pg_temp.case_(:guard, 'driver: set delivered', 'authenticated', :'driver',
  format('update public.orders set status = %L where id = %s', 'delivered', :m),
  'pass', 'deny');

select pg_temp.case_(:guard, 'seller: ' || c.name, 'authenticated', :'seller',
  format('update public.orders set %s where id = %s', c.set_, :m), c.b, c.a)
from (values
  ('status pending', $q$status = 'pending'$q$, 'pass', 'pass'),
  ('status paid', $q$status = 'paid'$q$, 'pass', 'pass'),
  ('status shipped', $q$status = 'shipped'$q$, 'pass', 'pass'),
  ('status delivered', $q$status = 'delivered'$q$, 'pass', 'pass'),
  ('cancel', $q$status = 'cancelled'$q$, 'pass', 'pass'),
  ('label and tracking', $q$tracking_number = 'T', label_url = 'https://example.invalid/a.pdf'$q$, 'pass', 'pass'),
  ('payment status', $q$payment_status = 'paid'$q$, 'pass', 'pass'),
  ('assign driver', format('driver_id = %L', :'stranger'), 'pass', 'pass'),
  ('delivery choice', $q$shipping_selection = '{"fee":2}'$q$, 'pass', 'pass'),
  ('change buyer', format('buyer_id = %L', :'stranger'), 'pass', 'deny'),
  ('give order to another seller', format('seller_id = %L', :'stranger'), 'deny', 'deny'),
  ('change product', format('product_id = %s', :p3), 'pass', 'deny'),
  ('change date', $q$created_at = now() - interval '400 days'$q$, 'pass', 'deny'),
  ('change price', $q$sale_price = 1$q$, 'pass', 'deny')
) as c(name, set_, b, a);

select pg_temp.case_(:guard, 'stranger: set delivered', 'authenticated', :'stranger',
  format('update public.orders set status = %L where id = %s', 'delivered', :m),
  'none', 'none');
select pg_temp.case_(:guard, 'guest: set delivered', 'anon', null,
  format('update public.orders set status = %L where id = %s', 'delivered', :m),
  'none', 'none');
select pg_temp.case_(:guard, 'buyer: direct insert, already delivered',
  'authenticated', :'buyer',
  format('insert into public.orders(product_id, buyer_id, seller_id, status, sale_price)
    values (%s, %L, %L, %L, 1)', :p3, :'buyer', :'seller', 'delivered'),
  'pass', 'deny');
select pg_temp.case_(:guard, 'stranger: insert for someone else',
  'authenticated', :'stranger',
  format('insert into public.orders(product_id, buyer_id, seller_id, status)
    values (%s, %L, %L, %L)', :p3, :'buyer', :'seller', 'pending'),
  'deny', 'deny');
select pg_temp.case_(:guard, 'server: service key changes anything',
  'service_role', null,
  format($q$update public.orders set status = 'cancelled', created_at = now(),
    sale_price = 2 where id = %s$q$, :m), 'pass', 'pass');
select pg_temp.case_(:guard, 'server: owner role (definer functions)',
  'postgres', null,
  format('update public.orders set buyer_id = %L where id = %s', :'stranger', :m),
  'pass', 'pass');

\pset footer off
select case when ok then 'PASS' else 'FAIL' end as r, name,
  case when ok then '' else left(detail, 110) end as detail
from results order by n;
select count(*) filter (where ok) as passed,
  count(*) filter (where not ok) as failed from results;
select 'INFO stock of the sold article: 5 before, ' || :stock_created ||
  ' after creation, ' || :stock_delivered || ' after delivery (one unit sold)'
  as stock;
rollback;
