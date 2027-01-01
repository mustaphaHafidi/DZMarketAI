-- Droits d'acces : transporteurs, annonces moderees, photos de chat, garde generale.
-- Role superutilisateur (supabase_admin), de preference sur une copie jetable :
--   psql -U supabase_admin -f supabase/tests/access_rules_test.sql
-- Tout se passe dans une transaction annulee a la fin.
\set ON_ERROR_STOP on
begin;

create temp table results(n serial, name text, ok boolean, detail text);

-- Runs one statement as the API would (role + JWT claims) and returns the first value.
create function pg_temp.run(p_role text, p_sub text, p_sql text)
returns text language plpgsql as $$
declare out text;
begin
  begin
    perform set_config('request.jwt.claims',
      json_build_object('role', p_role, 'sub', p_sub)::text, true);
    perform set_config('request.jwt.claim.sub', coalesce(p_sub, ''), true);
    perform set_config('request.jwt.claim.role', p_role, true);
    execute format('set local role %I', p_role);
    execute p_sql into out;
    out := 'ok:' || coalesce(out, '-');
  exception when others then
    out := sqlstate || ' ' || sqlerrm;
  end;
  reset role;
  return out;
end $$;

create function pg_temp.expect(p_name text, p_ok boolean, p_detail text)
returns void language sql as $$
  insert into results(name, ok, detail) values (p_name, coalesce(p_ok, false), p_detail)
$$;

-- a = seller, b = buyer with an order, c = buyer answered by the seller,
-- d = stranger who opens a conversation alone, e = superadmin.
\set a '11111111-1111-1111-1111-111111111111'
\set b '22222222-2222-2222-2222-222222222222'
\set c '33333333-3333-3333-3333-333333333333'
\set d '44444444-4444-4444-4444-444444444444'
\set e '55555555-5555-5555-5555-555555555555'
insert into auth.users(id, email)
  select u::uuid, left(u, 1) || '@test.invalid'
  from unnest(array[:'a', :'b', :'c', :'d', :'e']) u;
insert into public.profiles(id, email)
  select u::uuid, left(u, 1) || '@test.invalid'
  from unnest(array[:'a', :'b', :'c', :'d', :'e']) u on conflict (id) do nothing;
update public.profiles set role = 'superadmin' where id = :'e';

insert into public.products(id, title, price, owner_id, moderation_status, is_archived) values
  (-1, 'visible', 100, :'a', 'approved', false),
  (-2, 'masquee', 100, :'a', 'masked', false),
  (-3, 'bloquee', 100, :'a', 'blocked', true),
  (-4, 'sans statut', 100, :'a', null, false),
  (-5, 'archivee par le vendeur', 100, :'a', 'approved', true);
insert into public.orders(product_id, buyer_id, seller_id, status)
  values (-2, :'b', :'a', 'pending');
insert into public.conversations(id, product_id, buyer_id, seller_id) values
  ('aaaaaaaa-0000-0000-0000-000000000001', -2, :'c', :'a');
insert into public.messages(conversation_id, sender_id, text)
  values ('aaaaaaaa-0000-0000-0000-000000000001', :'a', 'bonjour');

-- Listings -----------------------------------------------------------------
create temp table seen as
  select who, pg_temp.run(role, sub,
    'select string_agg(id::text, '','' order by id desc) from public.products where id between -5 and -1') as r
  from (values
    ('visiteur', 'anon', null), ('vendeur', 'authenticated', :'a'),
    ('acheteur avec commande', 'authenticated', :'b'),
    ('acheteur avec reponse', 'authenticated', :'c'),
    ('inconnu', 'authenticated', :'d'), ('superadmin', 'authenticated', :'e'),
    ('serveur', 'service_role', null)) v(who, role, sub);
select pg_temp.expect('annonces vues par ' || who, r = case
    when who in ('visiteur', 'inconnu') then 'ok:-1,-4,-5'
    when who in ('acheteur avec commande', 'acheteur avec reponse') then 'ok:-1,-2,-4,-5'
    else 'ok:-1,-2,-3,-4,-5' end, r) from seen;

create temp table forged as select pg_temp.run('authenticated', :'d', format(
  'insert into public.conversations(product_id, buyer_id, seller_id) values (-2, %L, %L) returning 1',
  :'d', :'a')) as r;
select pg_temp.expect('ouvrir une conversation ne donne pas acces a une annonce masquee',
  (select r = 'ok:1' from forged) and r = 'ok:0', r)
  from (select pg_temp.run('authenticated', :'d',
    'select count(*) from public.products where id = -2') r) s;

create temp table edit as select pg_temp.run('authenticated', :'a',
  'update public.products set title = ''masquee 2'' where id = -2 returning title') as r;
select pg_temp.expect('le vendeur modifie toujours son annonce masquee', r = 'ok:masquee 2', r) from edit;
create temp table hijack as select pg_temp.run('authenticated', :'d',
  'update public.products set title = ''x'' where id = -1 returning title') as r;
select pg_temp.expect('un autre compte ne modifie pas l''annonce', r = 'ok:-', r) from hijack;
create temp table masked_insert as select pg_temp.run('authenticated', :'a', format(
  'insert into public.products(title, price, owner_id, moderation_status)
   values (%L, 1, %L, %L) returning moderation_status', 'en revue', :'a', 'masked')) as r;
select pg_temp.expect('publier une annonce mise en revue fonctionne', r = 'ok:masked', r) from masked_insert;

-- Couriers -----------------------------------------------------------------
select pg_temp.expect('transporteurs lisibles par ' || role, r ~ '^ok:[1-9]', r)
  from (select role, pg_temp.run(role, null, 'select count(*) from public.couriers') r
        from unnest(array['anon', 'authenticated', 'service_role']) role) s;
select pg_temp.expect('transporteurs non modifiables : ' || role || ' ' || split_part(q, ' ', 1),
    r like '42501%', r)
  from (select role, q, pg_temp.run(role, null, q) r
        from unnest(array['anon', 'authenticated']) role,
             unnest(array['insert into public.couriers default values',
                          'update public.couriers set name = name where false',
                          'delete from public.couriers where false',
                          'truncate public.couriers cascade']) q) s;
select pg_temp.expect('transporteurs modifiables par le serveur', r = 'ok:-', r)
  from (select pg_temp.run('service_role', null,
    'update public.couriers set name = name where false returning name') r) s;

-- Files -------------------------------------------------------------------
insert into storage.objects(bucket_id, name, owner) values
  ('messages', 'test/a.jpg', :'a'), ('messages', 'test/b.jpg', :'b');
select pg_temp.expect('photos de chat listees par ' || who, r = expected, r)
  from (select who, expected, pg_temp.run(role, sub,
      'select string_agg(name, '','') from storage.objects where bucket_id = ''messages''') r
    from (values ('visiteur', 'anon', null, 'ok:-'),
      ('leur proprietaire', 'authenticated', :'a', 'ok:test/a.jpg'),
      ('un autre compte', 'authenticated', :'d', 'ok:-')) v(who, role, sub, expected)) s;
select pg_temp.expect('taille et type limites sur chaque espace public',
  bool_and(file_size_limit is not null and allowed_mime_types is not null), string_agg(id, ','))
  from storage.buckets where public;

-- Every table --------------------------------------------------------------
select pg_temp.expect('aucune table sans RLS modifiable par l''application',
  count(*) = 0, string_agg(c.relname, ','))
  from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind in ('r', 'p') and not c.relrowsecurity
    and (has_table_privilege('anon', c.oid, 'insert, update, delete, truncate')
      or has_table_privilege('authenticated', c.oid, 'insert, update, delete, truncate'));

select case when ok then 'PASS ' else 'FAIL ' end || name
  || case when ok then '' else ' -> ' || coalesce(detail, '') end from results order by n;
select 'total pass=' || count(*) filter (where ok) || ' fail=' || count(*) filter (where not ok) from results;
rollback;
