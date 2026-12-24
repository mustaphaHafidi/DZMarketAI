-- Annonce bloquee par la moderation. UNIQUEMENT sur une copie jetable.
--   psql -v fix=0 -f products_blocked_test.sql   avant la migration (ancien comportement)
--   psql -f products_blocked_test.sql            apres la migration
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

-- What the seller's app writes (edit screen, Restore menu). Must succeed.
create function pg_temp.edit(p_product bigint, p_set text) returns void
language plpgsql as $$
declare r text;
begin
  r := pg_temp.run('authenticated', pg_temp.uid('seller'),
    format('update public.products set %s where id = %s', p_set, p_product));
  if r <> 'ok:1' then raise exception 'edit failed: %', r; end if;
end $$;

-- What the admin-moderation function writes.
create function pg_temp.moderate(p_product bigint, p_status text) returns void
language plpgsql as $$
declare r text;
begin
  r := pg_temp.run('service_role', null, format(
    'update public.products set moderation_status = %L, moderation_updated_at = now()%s where id = %s',
    p_status, case when p_status = 'blocked' then ', is_archived = true' else '' end,
    p_product));
  if r <> 'ok:1' then raise exception 'moderation failed: %', r; end if;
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

-- 1. The seller taps Restore on a blocked listing.
select pg_temp.product('bloquee puis restauree', 3) as p \gset
select pg_temp.moderate(:p, 'blocked') \g /dev/null
select pg_temp.expect('blocking hides the listing', pg_temp.state(:p),
  '3/active/true/blocked', '3/active/true/blocked', :fix);
select pg_temp.edit(:p, 'is_archived = false') \g /dev/null
select pg_temp.expect('Restore does not show a blocked listing', pg_temp.state(:p),
  '3/active/false/blocked', '3/active/true/blocked', :fix);
select pg_temp.edit(:p, 'is_archived = false, moderation_status = ''approved''') \g /dev/null
select pg_temp.expect('nor with a forged moderation status', pg_temp.state(:p),
  '3/active/false/blocked', '3/active/true/blocked', :fix);
select pg_temp.edit(:p, 'price = 1700') \g /dev/null
select pg_temp.expect('seller can still edit it',
  (select price::int::text from public.products where id = :p), '1700', '1700', :fix);

-- 2. An order is cancelled after the listing was blocked.
select pg_temp.product('bloquee avec commande', 1) as p \gset
select pg_temp.run('authenticated', pg_temp.uid('buyer'), format(
  'select public.create_order(%s, null, %L, %L, %L, null, %L, %L, 500, 0, null)',
  :p, 'cod', 'standard', 'courier', 'yalidine', 'Yalidine')) as r \gset
select pg_temp.moderate(:p, 'blocked') \g /dev/null
select pg_temp.run('authenticated', pg_temp.uid('seller'), format(
  'update public.orders set status = %L where product_id = %s', 'cancelled', :p)) as r \gset
insert into results(name, ok, detail)
  values ('cancellation still succeeds', :'r' = 'ok:1', :'r');
select pg_temp.expect('cancelling does not show a blocked listing', pg_temp.state(:p),
  '1/active/false/blocked', '1/active/true/blocked', :fix);

-- 3. Restock of a blocked, sold out listing.
select pg_temp.product('bloquee reapprovisionnee', 1) as p \gset
select pg_temp.edit(:p, 'stock_quantity = 0') \g /dev/null
select pg_temp.moderate(:p, 'blocked') \g /dev/null
select pg_temp.edit(:p, 'stock_quantity = 4') \g /dev/null
select pg_temp.expect('restock keeps it hidden', pg_temp.state(:p),
  '4/active/true/blocked', '4/active/true/blocked', :fix);

-- 4. The admin lifts the block: the seller can restore again.
select pg_temp.product('debloquee', 3) as p \gset
select pg_temp.moderate(:p, 'blocked') \g /dev/null
select pg_temp.moderate(:p, 'approved') \g /dev/null
select pg_temp.expect('unblocking leaves it archived', pg_temp.state(:p),
  '3/active/true/approved', '3/active/true/approved', :fix);
select pg_temp.edit(:p, 'is_archived = false') \g /dev/null
select pg_temp.expect('then Restore works', pg_temp.state(:p),
  '3/active/false/approved', '3/active/false/approved', :fix);

-- 5. A server write that blocks without archiving.
select pg_temp.product('bloquee sans archive', 3) as p \gset
update public.products set moderation_status = 'blocked' where id = :p;
select pg_temp.expect('blocked always means hidden', pg_temp.state(:p),
  '3/active/false/blocked', '3/active/true/blocked', :fix);

-- 6. Other listings are not affected.
select pg_temp.product('normale', 3) as p \gset
select pg_temp.edit(:p, 'is_archived = true') \g /dev/null
select pg_temp.edit(:p, 'is_archived = false') \g /dev/null
select pg_temp.expect('approved listing: archive and restore', pg_temp.state(:p),
  '3/active/false/approved', '3/active/false/approved', :fix);
select pg_temp.product('en attente', 3) as p \gset
select pg_temp.moderate(:p, 'masked') \g /dev/null
select pg_temp.edit(:p, 'is_archived = true') \g /dev/null
select pg_temp.edit(:p, 'is_archived = false') \g /dev/null
select pg_temp.expect('waiting listing: unchanged', pg_temp.state(:p),
  '3/active/false/masked', '3/active/false/masked', :fix);

\pset footer off
select case when ok then 'PASS' else 'FAIL' end as r, name,
  case when ok then '' else left(detail, 110) end as detail
from results order by n;
select count(*) filter (where ok) as passed,
  count(*) filter (where not ok) as failed from results;
rollback;
