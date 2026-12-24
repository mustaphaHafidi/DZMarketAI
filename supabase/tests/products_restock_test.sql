-- Reassort d'une annonce epuisee. UNIQUEMENT sur une copie jetable.
--   psql -v fix=0 -f products_restock_test.sql   avant la migration (ancien comportement)
--   psql -f products_restock_test.sql            apres la migration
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

-- What the seller's app writes (edit screen, archive menu).
create function pg_temp.edit(p_product bigint, p_set text) returns void
language plpgsql as $$
declare r text;
begin
  r := pg_temp.run('authenticated', pg_temp.uid('seller'),
    format('update public.products set %s where id = %s', p_set, p_product));
  if r <> 'ok:1' then raise exception 'edit failed: %', r; end if;
end $$;

-- Listing state as 'stock/status/archived/moderation'.
create function pg_temp.state(p_product bigint) returns text language sql as $$
  select stock_quantity || '/' || status || '/' || is_archived || '/' || moderation_status
  from public.products where id = p_product
$$;

create function pg_temp.expect(p_name text, p_got text, p_before text,
  p_after text, p_fix int) returns void language sql as $$
  insert into results(name, ok, detail)
  select p_name || ' [' || w || ']', p_got = w, p_got
  from (select case when p_fix = 1 then p_after else p_before end as w) s
$$;

create function pg_temp.offer(p_product bigint) returns text language sql as $$
  select pg_temp.run('authenticated', pg_temp.uid('buyer'),
    format('select public.make_offer(%s, 600, null)', p_product))
$$;

-- 1. Last unit ordered, then the seller puts stock back.
select pg_temp.product('vendue puis reapprovisionnee', 1) as p \gset
select pg_temp.run('authenticated', pg_temp.uid('buyer'), format(
  'select public.create_order(%s, null, %L, %L, %L, null, %L, %L, 500, 0, null)',
  :p, 'cod', 'standard', 'courier', 'yalidine', 'Yalidine')) as r \gset
select pg_temp.expect('last unit ordered: listing closed', pg_temp.state(:p),
  '0/sold/true/approved', '0/sold/true/approved', :fix);
select pg_temp.edit(:p, 'stock_quantity = 5') \g /dev/null
select pg_temp.expect('restock: listing back on sale', pg_temp.state(:p),
  '5/sold/true/approved', '5/active/false/approved', :fix);
select pg_temp.edit(:p, 'is_archived = false') \g /dev/null
select pg_temp.expect('after the Restore menu', pg_temp.state(:p),
  '5/sold/false/approved', '5/active/false/approved', :fix);
select pg_temp.expect('a buyer can make an offer', pg_temp.offer(:p),
  'P0001 product_unavailable', 'ok:1', :fix);

-- 2. Sold out from the edit screen, then restocked.
select pg_temp.product('stock mis a zero', 3) as p \gset
select pg_temp.edit(:p, 'stock_quantity = 0') \g /dev/null
select pg_temp.edit(:p, 'price = 1200') \g /dev/null
select pg_temp.expect('edit without stock: stays closed', pg_temp.state(:p),
  '0/sold/true/approved', '0/sold/true/approved', :fix);
select pg_temp.edit(:p, 'stock_quantity = 2') \g /dev/null
select pg_temp.expect('restocked after manual zero', pg_temp.state(:p),
  '2/sold/true/approved', '2/active/false/approved', :fix);
select pg_temp.edit(:p, 'stock_quantity = 0') \g /dev/null
select pg_temp.expect('sold out again: closed again', pg_temp.state(:p),
  '0/sold/true/approved', '0/sold/true/approved', :fix);

-- 3. Blocked by moderation (server write).
select pg_temp.product('bloquee', 1) as p \gset
select pg_temp.edit(:p, 'stock_quantity = 0') \g /dev/null
update public.products set moderation_status = 'blocked', is_archived = true where id = :p;
select pg_temp.edit(:p, 'stock_quantity = 4') \g /dev/null
select pg_temp.expect('restock never shows a blocked listing', pg_temp.state(:p),
  '4/sold/true/blocked', '4/active/true/blocked', :fix);
select pg_temp.product('bloquee, levee tentee', 1) as p \gset
select pg_temp.edit(:p, 'stock_quantity = 0') \g /dev/null
update public.products set moderation_status = 'blocked', is_archived = true where id = :p;
select pg_temp.edit(:p, 'stock_quantity = 4, moderation_status = ''approved''') \g /dev/null
select pg_temp.expect('seller cannot lift the block by restocking', pg_temp.state(:p),
  '4/sold/true/blocked', '4/active/true/blocked', :fix);

-- 4. Hidden by the seller while stock remains: stays hidden.
select pg_temp.product('masquee avec stock', 3) as p \gset
select pg_temp.edit(:p, 'is_archived = true') \g /dev/null
select pg_temp.edit(:p, 'stock_quantity = 8') \g /dev/null
select pg_temp.expect('hidden listing with stock stays hidden', pg_temp.state(:p),
  '8/active/true/approved', '8/active/true/approved', :fix);

-- 5. A status written together with the stock is kept.
select pg_temp.product('en pause', 1) as p \gset
select pg_temp.edit(:p, 'stock_quantity = 0') \g /dev/null
select pg_temp.edit(:p, 'stock_quantity = 2, status = ''paused''') \g /dev/null
select pg_temp.expect('explicit status kept', pg_temp.state(:p),
  '2/paused/true/approved', '2/paused/true/approved', :fix);

-- 6. Creation is unchanged.
select pg_temp.expect('created without stock',
  pg_temp.state(pg_temp.product('creee vide', 0)),
  '0/sold/true/approved', '0/sold/true/approved', :fix);
select pg_temp.expect('created with stock',
  pg_temp.state(pg_temp.product('creee', 3)),
  '3/active/false/approved', '3/active/false/approved', :fix);

-- 7. Rows already stuck (stock > 0 and sold) are not repaired on their own.
select pg_temp.product('deja bloquee vendue', 3) as p \gset
update public.products set status = 'sold' where id = :p;
select pg_temp.edit(:p, 'price = 1500') \g /dev/null
select pg_temp.expect('existing stuck row left as is', pg_temp.state(:p),
  '3/sold/false/approved', '3/sold/false/approved', :fix);

\pset footer off
select case when ok then 'PASS' else 'FAIL' end as r, name,
  case when ok then '' else left(detail, 110) end as detail
from results order by n;
select count(*) filter (where ok) as passed,
  count(*) filter (where not ok) as failed from results;
rollback;
