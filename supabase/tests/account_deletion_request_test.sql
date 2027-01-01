-- Demande de suppression de compte. UNIQUEMENT sur une copie jetable.
--   psql -v fix=0 -f account_deletion_request_test.sql   avant la migration (ancien comportement)
--   psql -f account_deletion_request_test.sql            apres la migration
-- Tout se passe dans une transaction annulee a la fin.
\set ON_ERROR_STOP on
\if :{?fix}
\else
  \set fix 1
\endif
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

\set a '11111111-1111-1111-1111-111111111111'
\set b '22222222-2222-2222-2222-222222222222'
insert into auth.users(id, email) values
  (:'a', 'a@test.invalid'), (:'b', 'b@test.invalid');
insert into public.profiles(id, email) values
  (:'a', 'a@test.invalid'), (:'b', 'b@test.invalid') on conflict (id) do nothing;
update public.profiles set full_name = 'Compte A', bio = 'bio', is_public = true where id = :'a';
update public.profiles set is_public = true where id = :'b';
insert into public.device_tokens(token, user_id, platform) values
  ('tok-a-web', :'a', 'web'), ('tok-a-android', :'a', 'android'), ('tok-b', :'b', 'ios');

create temp table snap as
  select to_jsonb(p) - 'is_public' as row from public.profiles p where id = :'a';

create temp table call1 as select pg_temp.run('authenticated', :'a',
  $q$select public.submit_account_deletion_request('motif 1')$q$) as r;

\if :fix
  select pg_temp.expect('envoi accepte', r like 'ok:%"pending"%', r) from call1;
  select pg_temp.expect('une demande enregistree avec motif et e-mail',
    count(*) = 1 and min(reason) = 'motif 1' and min(email) = 'a@test.invalid'
      and min(status) = 'pending', count(*)::text)
    from public.account_deletion_requests where user_id = :'a';
  select pg_temp.expect('profil A devient prive', not is_public, is_public::text)
    from public.profiles where id = :'a';
  select pg_temp.expect('rien d''autre ne change sur le profil A',
    (select row from snap) = to_jsonb(p) - 'is_public', null)
    from public.profiles p where id = :'a';
  select pg_temp.expect('jetons de notification de A retires', count(*) = 0, count(*)::text)
    from public.device_tokens where user_id = :'a';
  select pg_temp.expect('compte B intact (profil et jeton)',
    (select is_public from public.profiles where id = :'b')
      and (select count(*) from public.device_tokens where user_id = :'b') = 1, null);

  -- Each call is its own statement: a query does not see rows changed by a function it calls.
  create temp table first_id as
    select id from public.account_deletion_requests where user_id = :'a';
  create temp table call2 as select pg_temp.run('authenticated', :'a',
    $q$select public.submit_account_deletion_request('motif 2')$q$) as r;
  select pg_temp.expect('deuxieme envoi : meme demande, motif mis a jour',
    (select r like 'ok:%' from call2) and count(*) = 1 and min(reason) = 'motif 2'
      and min(id) = (select id from first_id), count(*) || ' ' || min(reason))
    from public.account_deletion_requests where user_id = :'a';
  create temp table call3 as select pg_temp.run('authenticated', :'a',
    'select public.submit_account_deletion_request()') as r;
  select pg_temp.expect('envoi sans motif : motif conserve',
    (select r like 'ok:%' from call3) and reason = 'motif 2', reason)
    from public.account_deletion_requests where user_id = :'a';
  create temp table call4 as select pg_temp.run('authenticated', :'a',
    $q$select public.submit_account_deletion_request(repeat('x', 900))$q$) as r;
  select pg_temp.expect('motif trop long coupe a 500',
    (select r like 'ok:%' from call4) and length(reason) = 500, length(reason)::text)
    from public.account_deletion_requests where user_id = :'a';

  select pg_temp.expect('sans identite : refuse', r like '42501%', r)
    from (select pg_temp.run('authenticated', null,
      'select public.submit_account_deletion_request()') r) s;
  select pg_temp.expect('visiteur anonyme : refuse', r like '42501%', r)
    from (select pg_temp.run('anon', null,
      'select public.submit_account_deletion_request()') r) s;

  -- What the app reads back on the profile screen.
  select pg_temp.expect('A relit sa demande (requete de l''application)', r = 'ok:1', r)
    from (select pg_temp.run('authenticated', :'a',
      $q$select count(*) from (select id,status,reason,requested_at,processed_at,updated_at,admin_note
         from public.account_deletion_requests) q$q$) r) s;
  select pg_temp.expect('B ne voit pas la demande de A', r = 'ok:0', r)
    from (select pg_temp.run('authenticated', :'b',
      'select count(*) from public.account_deletion_requests') r) s;

  -- What the admin-moderation function writes (service role).
  select pg_temp.expect('admin : suspendre le compte', r = 'ok:' || :'a', r)
    from (select pg_temp.run('service_role', null, format(
      'update public.profiles set status = %L where id = %L returning id', 'suspended', :'a')) r) s;
  select pg_temp.expect('admin : cloturer la demande', r like 'ok:%', r)
    from (select pg_temp.run('service_role', null, format(
      'update public.account_deletion_requests set status = %L, processed_by = %L,
       updated_at = now(), account_status_before = %L, account_status_after = %L,
       admin_note = %L, processed_at = now() where user_id = %L returning id',
      'completed', :'b', 'active', 'suspended', 'note', :'a')) r) s;
  create temp table call5 as select pg_temp.run('authenticated', :'a',
    'select public.submit_account_deletion_request()') as r;
  select pg_temp.expect('apres cloture, une nouvelle demande est possible',
    (select r like 'ok:%' from call5) and count(*) = 2
      and count(*) filter (where status = 'pending') = 1, count(*)::text)
    from public.account_deletion_requests where user_id = :'a';

  -- Removing the account removes its requests (used to clean a test account).
  delete from auth.users where id = :'a';
  select pg_temp.expect('supprimer le compte efface profil et demandes',
    (select count(*) from public.profiles where id = :'a') = 0
      and (select count(*) from public.account_deletion_requests where user_id = :'a') = 0, null);
\else
  select pg_temp.expect('ancien comportement : envoi refuse (colonne absente)',
    r like '42703%updated_at%profiles%', r) from call1;
  select pg_temp.expect('ancien comportement : aucune demande enregistree',
    count(*) = 0, count(*)::text) from public.account_deletion_requests where user_id = :'a';
  select pg_temp.expect('ancien comportement : profil et jetons inchanges',
    (select is_public from public.profiles where id = :'a')
      and (select count(*) from public.device_tokens where user_id = :'a') = 2, null);
\endif

select case when ok then 'PASS ' else 'FAIL ' end || name
  || case when ok then '' else ' -> ' || coalesce(detail, '') end from results order by n;
select 'total pass=' || count(*) filter (where ok) || ' fail=' || count(*) filter (where not ok) from results;
rollback;
