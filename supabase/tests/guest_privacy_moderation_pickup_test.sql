-- Test for 20261208100000. Run on a THROWAWAY copy of the schema only (never production):
--   psql -d <db> -f this_file      Everything is rolled back.
\set ON_ERROR_STOP on
begin;

create temp table results(n serial, name text, ok boolean, detail text);

create function pg_temp.run(p_role text, p_sub text, p_sql text) returns text
language plpgsql as $$
declare out text := 'ok';
begin
  perform set_config('request.jwt.claims',
    json_build_object('role', p_role, 'sub', p_sub)::text, true);
  perform set_config('request.jwt.claim.sub', coalesce(p_sub, ''), true);
  perform set_config('request.jwt.claim.role', p_role, true);
  execute format('set local role %I', p_role);
  begin
    execute p_sql;
  exception when others then
    out := sqlstate || ' ' || sqlerrm;
  end;
  reset role;
  return out;
end $$;

create function pg_temp.check_(p_name text, p_ok boolean, p_detail text default '')
returns void language sql as $$
  insert into results(name, ok, detail) values (p_name, coalesce(p_ok, false), p_detail);
$$;

-- fixtures
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-00000000000a', 'seller@test.invalid'),
  ('00000000-0000-0000-0000-00000000000b', 'buyer@test.invalid');
insert into public.profiles(id, email, full_name, phone, is_public) values
  ('00000000-0000-0000-0000-00000000000a', 'seller@test.invalid', 'Seller', '+213550000001', true),
  ('00000000-0000-0000-0000-00000000000b', 'buyer@test.invalid', 'Buyer', '+213550000002', true)
on conflict (id) do update set phone = excluded.phone, full_name = excluded.full_name;
insert into public.categories(id, slug, name, name_fr, name_ar) values
  (990001, 'vehicles-cars-t', 'Voitures T', 'Voitures T', 'T'),
  (990002, 'electronics-t', 'Electro T', 'Electro T', 'T');

-- 1) guest privacy
select pg_temp.check_('guest reads public profile columns', r = 'ok', r) from (select pg_temp.run('anon', null,
  'select id, full_name, avatar_url, is_public, wilaya, bio, role, is_seller, created_at from public.profiles') r) s;
select pg_temp.check_('guest cannot read ' || col, r like '42501%', r)
from (select col, pg_temp.run('anon', null, format('select %I from public.profiles', col)) r
      from unnest(array['email', 'phone', 'location_lat', 'location_lng', 'daira', 'status']) col) s;
select pg_temp.check_('guest select * on profiles refused', r like '42501%', r)
from (select pg_temp.run('anon', null, 'select * from public.profiles') r) s;
select pg_temp.check_('signed-in user still reads own full profile', r = 'ok', r) from (select pg_temp.run(
  'authenticated', '00000000-0000-0000-0000-00000000000a',
  'select * from public.profiles where id = auth.uid()') r) s;
select pg_temp.check_('signed-in user still updates own profile', r = 'ok', r) from (select pg_temp.run(
  'authenticated', '00000000-0000-0000-0000-00000000000a',
  'update public.profiles set bio = ''x'' where id = auth.uid()') r) s;

-- 2) moderation
insert into public.products(id, title, price, owner_id, moderation_status, category_id)
values (990001, 'Casque', 100, '00000000-0000-0000-0000-00000000000a', 'blocked', 990002);
select pg_temp.run('authenticated', '00000000-0000-0000-0000-00000000000a',
  'update public.products set moderation_status = ''approved'', title = ''Casque 2'' where id = 990001');
select pg_temp.check_('owner cannot lift a block', moderation_status = 'blocked', moderation_status),
       pg_temp.check_('owner can still edit the title', title = 'Casque 2', title)
from public.products where id = 990001;
select pg_temp.run('service_role', null,
  'update public.products set moderation_status = ''approved'' where id = 990001');
select pg_temp.check_('server can change moderation', moderation_status = 'approved', moderation_status)
from public.products where id = 990001;

-- 3) delivery rule
create function pg_temp.options_for(p_id bigint, p_title text, p_desc text, p_cat bigint)
returns text language plpgsql as $$
declare r text; o text;
begin
  r := pg_temp.run('authenticated', '00000000-0000-0000-0000-00000000000a', format(
    'insert into public.products(id, title, description, price, owner_id, category_id, delivery_options)
     values (%s, %L, %L, 100, auth.uid(), %s, array[''cod'', ''pickup''])', p_id, p_title, p_desc, p_cat));
  if r <> 'ok' then return r; end if;
  select array_to_string(delivery_options, ',') into o from public.products where id = p_id;
  return o;
end $$;

select pg_temp.check_(name, got = want, got) from (values
  ('"portable" keeps COD', pg_temp.options_for(990010, 'PC portable', '', 990002), 'cod,pickup'),
  ('"qualite" keeps COD', pg_temp.options_for(990011, 'Robe', 'bonne qualité', 990002), 'cod,pickup'),
  ('"litres" keeps COD', pg_temp.options_for(990012, 'Cocotte 8 litres', '', 990002), 'cod,pickup'),
  ('a table is pickup', pg_temp.options_for(990013, 'Table en bois', '', 990002), 'pickup'),
  ('a bed is pickup', pg_temp.options_for(990014, 'Lit 2 places', '', 990002), 'pickup'),
  ('washing machine is pickup', pg_temp.options_for(990015, 'Machine a laver', '', 990002), 'pickup'),
  ('vehicle category is pickup', pg_temp.options_for(990016, 'Ibiza 2019', '', 990001), 'pickup')
) v(name, got, want);

update public.products set delivery_options = array[]::text[] where id = 990016;
select pg_temp.check_('an emptied vehicle list goes back to pickup',
  delivery_options = array['pickup'], array_to_string(delivery_options, ','))
from public.products where id = 990016;

select n, name, ok, case when ok then '' else detail end detail from results order by n;
select count(*) filter (where ok) passed, count(*) filter (where not ok) failed from results;
rollback;
