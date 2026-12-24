-- Stock des commandes. A lancer UNIQUEMENT sur une copie jetable de la structure :
--   psql -v fix=0 -f orders_stock_test.sql   avant la migration (ancien comportement)
--   psql -f orders_stock_test.sql            apres la migration
-- Tout se passe dans une transaction annulee a la fin.
\set ON_ERROR_STOP on
\if :{?fix}
\else
  \set fix 1
\endif
begin;

create temp table results(n serial, name text, ok boolean, detail text);
create temp table ids(k text primary key, v text);

create function pg_temp.run(p_role text, p_sub text, p_sql text)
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
    out := 'ok:' || n;
  exception when others then
    out := sqlstate || ' ' || sqlerrm;
  end;
  reset role;
  return out;
end $$;

insert into ids values
  ('buyer', '11111111-1111-1111-1111-111111111111'),
  ('seller', '22222222-2222-2222-2222-222222222222');
insert into auth.users(id, email) select v::uuid, k || '@test.invalid' from ids;
insert into public.profiles(id, email)
  select v::uuid, k || '@test.invalid' from ids on conflict (id) do nothing;
insert into public.couriers(name, code)
  values ('Yalidine', 'yalidine') on conflict do nothing;

create function pg_temp.uid(p text) returns text language sql as
$$ select v from ids where k = p $$;

create function pg_temp.product(p_title text, p_stock int) returns bigint
language sql as $$
  insert into public.products(title, price, owner_id, stock_quantity)
  values (p_title, 1000, pg_temp.uid('seller')::uuid, p_stock) returning id
$$;

-- Buys through create_order(), like the app, and returns the order id.
create function pg_temp.buy(p_product bigint) returns bigint
language plpgsql as $$
declare r text; o bigint;
begin
  r := pg_temp.run('authenticated', pg_temp.uid('buyer'), format(
    'select public.create_order(%s, null, %L, %L, %L, null, %L, %L, 500, 0, null)',
    p_product, 'cod', 'standard', 'courier', 'yalidine', 'Yalidine'));
  if r <> 'ok:1' then raise exception 'create_order failed: %', r; end if;
  select max(id) into o from public.orders where product_id = p_product;
  -- create_order() refuses a second identical order within 20 seconds.
  update public.orders set created_at = created_at - interval '1 minute' where id = o;
  return o;
end $$;

-- Changes a status as the seller (the app sends the status alone).
create function pg_temp.set_status(p_order bigint, p_status text,
  p_role text default 'authenticated') returns text language sql as $$
  select pg_temp.run(p_role,
    case when p_role = 'authenticated' then pg_temp.uid('seller') end,
    format('update public.orders set status = %L where id = %s', p_status, p_order))
$$;

-- Product state as 'stock/sold_count/status/archived'.
create function pg_temp.state(p_product bigint) returns text language sql as $$
  select stock_quantity || '/' || sold_count || '/' || status || '/' || is_archived
  from public.products where id = p_product
$$;

-- p_before is the expected state today, p_after with the fix.
create function pg_temp.expect(p_name text, p_product bigint, p_before text,
  p_after text, p_fix int) returns void language sql as $$
  insert into results(name, ok, detail)
  select p_name || ' [' || w || ']', pg_temp.state(p_product) = w,
         pg_temp.state(p_product)
  from (select case when p_fix = 1 then p_after else p_before end as w) s
$$;

-- 1. Delivery: one unit sold must remove one unit.
select pg_temp.product('livraison', 5) as p \gset
select pg_temp.buy(:p) as o \gset
select pg_temp.expect('creation takes one unit', :p,
  '4/0/active/false', '4/0/active/false', :fix);
select pg_temp.set_status(:o, 'shipped') as r \gset
select pg_temp.set_status(:o, 'delivered') as r \gset
select pg_temp.expect('delivery counts the sale only', :p,
  '3/1/active/false', '4/1/active/false', :fix);
select pg_temp.set_status(:o, 'cancelled') as r \gset
select pg_temp.expect('delivered then cancelled: nothing given back', :p,
  '3/1/active/false', '4/1/active/false', :fix);

-- 2. Seller cancellation, repeated, then reactivation.
select pg_temp.product('annulation', 5) as p \gset
select pg_temp.buy(:p) as o \gset
select pg_temp.set_status(:o, 'cancelled') as r \gset
select pg_temp.expect('seller cancels: unit given back', :p,
  '4/0/active/false', '5/0/active/false', :fix);
select pg_temp.set_status(:o, 'cancelled') as r \gset
select pg_temp.expect('cancelling twice gives back once', :p,
  '4/0/active/false', '5/0/active/false', :fix);
select pg_temp.set_status(:o, 'pending') as r \gset
select pg_temp.expect('reactivated order takes the unit again', :p,
  '4/0/active/false', '4/0/active/false', :fix);
select pg_temp.set_status(:o, 'cancelled') as r \gset
select pg_temp.expect('cancelled again: given back again', :p,
  '4/0/active/false', '5/0/active/false', :fix);
update public.products set stock_quantity = 0 where id = :p;
select pg_temp.set_status(:o, 'pending') as r \gset
select pg_temp.set_status(:o, 'cancelled') as r \gset
select pg_temp.expect('reactivated with no stock left: no unit invented', :p,
  '0/0/sold/true', '0/0/sold/true', :fix);

-- 3. Last unit: the listing hidden by the order comes back.
select pg_temp.product('derniere unite', 1) as p \gset
select pg_temp.buy(:p) as o \gset
select pg_temp.expect('last unit sold: listing hidden', :p,
  '0/0/sold/true', '0/0/sold/true', :fix);
select pg_temp.set_status(:o, 'cancelled') as r \gset
select pg_temp.expect('last unit cancelled: listing visible again', :p,
  '0/0/sold/true', '1/0/active/false', :fix);

-- 4. A listing the seller hid by hand stays hidden.
select pg_temp.product('masquee par le vendeur', 3) as p \gset
select pg_temp.buy(:p) as o \gset
update public.products set status = 'sold', is_archived = true where id = :p;
select pg_temp.set_status(:o, 'cancelled') as r \gset
select pg_temp.expect('hidden by hand: stock back, still hidden', :p,
  '2/0/sold/true', '3/0/sold/true', :fix);

-- 4b. A listing blocked by moderation stays blocked.
select pg_temp.product('bloquee par la moderation', 1) as p \gset
select pg_temp.buy(:p) as o \gset
update public.products set moderation_status = 'blocked' where id = :p;
select pg_temp.set_status(:o, 'cancelled') as r \gset
insert into results(name, ok, detail)
  select 'cancel never lifts a moderation block', moderation_status = 'blocked',
         moderation_status from public.products where id = :p;

-- 5. Automatic cancellation by the server job.
select pg_temp.product('expiration', 5) as p \gset
select pg_temp.buy(:p) as o \gset
update public.orders set created_at = now() - interval '10 days' where id = :o;
select pg_temp.run('service_role', null,
  $q$select public.cancel_stale_orders(interval '3 days')$q$) as r \gset
select pg_temp.expect('expired order: unit given back', :p,
  '4/0/active/false', '5/0/active/false', :fix);

-- 6. Delivery written by a server job.
select pg_temp.product('livraison serveur', 5) as p \gset
select pg_temp.buy(:p) as o \gset
select pg_temp.set_status(:o, 'delivered', 'service_role') as r \gset
select pg_temp.expect('server delivery removes nothing more', :p,
  '3/1/active/false', '4/1/active/false', :fix);

-- 7. Order cancelled before the fix (holds its unit, never given back).
select pg_temp.product('ancienne annulee', 4) as p \gset
insert into public.orders(product_id, buyer_id, seller_id, status)
  values (:p, pg_temp.uid('buyer')::uuid, pg_temp.uid('seller')::uuid, 'cancelled')
  returning id as o \gset
select pg_temp.expect('existing cancelled order: stock untouched', :p,
  '4/0/active/false', '4/0/active/false', :fix);
select pg_temp.set_status(:o, 'pending') as r \gset
select pg_temp.expect('existing order reactivated: nothing taken twice', :p,
  '4/0/active/false', '4/0/active/false', :fix);
select pg_temp.set_status(:o, 'cancelled') as r \gset
select pg_temp.expect('then cancelled: its unit is given back', :p,
  '4/0/active/false', '5/0/active/false', :fix);

\if :fix
-- 8. Users cannot write the flag themselves.
select pg_temp.run('authenticated', pg_temp.uid('seller'), format(
  'update public.orders set stock_released = false where id = %s', :o)) as r \gset
insert into results(name, ok, detail)
  values ('seller cannot write stock_released', :'r' like '42501%', :'r');
select pg_temp.run('authenticated', pg_temp.uid('buyer'), format(
  'update public.orders set stock_released = false where id = %s', :o)) as r \gset
insert into results(name, ok, detail)
  values ('buyer cannot write stock_released', :'r' like '42501%', :'r');
\endif

\pset footer off
select case when ok then 'PASS' else 'FAIL' end as r, name,
  case when ok then '' else left(detail, 110) end as detail
from results order by n;
select count(*) filter (where ok) as passed,
  count(*) filter (where not ok) as failed from results;
rollback;
