-- Qui recoit quoi en direct ? Test sur de vraies lignes, entierement annule a la fin.
-- N'affiche que des totaux. Role : supabase_admin (ecriture dans realtime.subscription).
-- Attendu : chaque ligne va a ses seuls participants, rien a un visiteur non connecte.
\set ON_ERROR_STOP on
begin;
set local statement_timeout = '15s';
set local lock_timeout = '3s';

do $$
declare v_tables text; v_actions text;
begin
  select string_agg(tablename, ',' order by tablename) into v_tables
    from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public';
  select concat_ws(',', case when pubinsert then 'insert' end, case when pubupdate then 'update' end,
                        case when pubdelete then 'delete' end) into v_actions
    from pg_publication where pubname = 'supabase_realtime';
  if v_tables is distinct from 'conversations,messages,reads' then
    raise exception 'tables diffusees inattendues : %', v_tables;
  end if;
  if v_actions <> 'insert,update' then
    raise exception 'evenements diffuses inattendus : %', v_actions;
  end if;
  if exists (select 1 from pg_class where oid in ('public.messages'::regclass,
      'public.conversations'::regclass, 'public.reads'::regclass) and not relrowsecurity) then
    raise exception 'regles de lecture desactivees sur une table diffusee';
  end if;
end $$;

-- Lignes tirees au sort, avec les seules personnes qui doivent les recevoir.
create temp table t_row on commit drop as
  (select 'public.messages'::regclass ent, m.id::text rk, to_jsonb(m) r, array[c.buyer_id, c.seller_id] who
     from public.messages m join public.conversations c on c.id = m.conversation_id order by random() limit 60)
  union all
  (select 'public.conversations'::regclass, id::text, to_jsonb(c), array[buyer_id, seller_id]
     from public.conversations c order by random() limit 60)
  union all
  (select 'public.reads'::regclass, conversation_id || '/' || user_id, to_jsonb(d), array[user_id]
     from public.reads d order by random() limit 60);

-- Abonnes simules : les participants, 20 etrangers et un visiteur non connecte, sans filtre.
create temp table t_sub on commit drop as
  select gen_random_uuid() sid, e.ent, u.uid
  from (select distinct ent from t_row) e
  cross join (select distinct unnest(who) uid from t_row
              union (select id from public.profiles order by random() limit 20)
              union select null) u;
insert into realtime.subscription (subscription_id, entity, filters, claims)
  select sid, ent, '{}', case when uid is null then jsonb_build_object('role', 'anon')
    else jsonb_build_object('role', 'authenticated', 'sub', uid) end from t_sub;

create function pg_temp.wal(tbl regclass, r jsonb) returns jsonb language sql as $$
  select jsonb_build_object('action', 'U', 'schema', 'public', 'timestamp', now(),
    'table', (select relname from pg_class where oid = tbl),
    'columns', (select jsonb_agg(jsonb_build_object('name', attname, 'type', format_type(atttypid, atttypmod),
        'typeoid', atttypid::int, 'value', r -> attname) order by attnum)
      from pg_attribute where attrelid = tbl and attnum > 0 and not attisdropped),
    'pk', (select jsonb_agg(jsonb_build_object('name', a.attname, 'type', format_type(a.atttypid, a.atttypmod),
        'typeoid', a.atttypid::int))
      from pg_index i join pg_attribute a on a.attrelid = tbl and a.attnum = any (i.indkey)
      where i.indrelid = tbl and i.indisprimary))
$$;

-- Les vrais utilisateurs connectes pendant le test recoivent aussi leurs lignes : on juge
-- donc chaque destinataire sur son identite, pas sur la liste des abonnes simules.
create temp table t_raw on commit drop as
  select t.ent, t.rk, t.who, unnest(x.subscription_ids) sid
  from t_row t cross join lateral realtime.apply_rls(pg_temp.wal(t.ent, t.r)) x;
create temp table t_got on commit drop as
  select g.ent, g.rk, g.sid, (s.claims ->> 'sub')::uuid = any (g.who) is true legitime
  from t_raw g left join realtime.subscription s on s.subscription_id = g.sid and s.entity = g.ent;
create temp table t_exp on commit drop as
  select t.ent, t.rk, s.sid from t_row t join t_sub s on s.ent = t.ent and s.uid = any (t.who);

do $$
declare v_rows int; v_exp int; v_leak int; v_missing int; v_open int;
begin
  select count(*) into v_rows from t_row;
  select count(*) into v_exp from t_exp;
  select count(*) into v_leak from t_got where not legitime;
  select count(*) into v_missing from (select * from t_exp except select ent, rk, sid from t_got) a;
  if v_rows = 0 or v_exp = 0 then raise exception 'aucune ligne testee'; end if;
  if v_leak > 0 or v_missing > 0 then
    raise exception 'destinataires en trop : %, manquants : %', v_leak, v_missing;
  end if;
  -- Controle du test lui-meme : sans la regle, les autres recoivent et le test le voit.
  create policy tmp_open on public.messages for select using (true);
  select max(cardinality(x.subscription_ids)) into v_open
    from (select * from t_row where ent = 'public.messages'::regclass limit 1) t
    cross join lateral realtime.apply_rls(pg_temp.wal(t.ent, t.r)) x;
  if coalesce(v_open, 0) <= 2 then raise exception 'le test ne detecte pas une fuite'; end if;
  raise notice 'OK : % lignes, % destinataires attendus, 0 en trop, 0 manquant', v_rows, v_exp;
end $$;
rollback;
