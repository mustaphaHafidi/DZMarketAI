-- Le message automatique est refuse, tout le reste passe. Entierement annule a la fin.
-- Ecrit comme un vrai utilisateur (role authenticated, fonction send_message de l'app).
\set ON_ERROR_STOP on
begin;
set local statement_timeout = '10s';
set local lock_timeout = '2s';

create temp table t_conv on commit drop as
  select c.id, c.buyer_id from public.conversations c
   where c.buyer_id <> c.seller_id and public.is_user_active(c.buyer_id)
     and not exists (select 1 from public.user_blocks b
                      where b.user_id in (c.buyer_id, c.seller_id)
                        and b.blocked_user_id in (c.buyer_id, c.seller_id))
   order by c.created_at desc limit 1;
grant select on t_conv to authenticated;
select set_config('request.jwt.claims',
  json_build_object('sub', buyer_id, 'role', 'authenticated')::text, true) is not null from t_conv;
set local role authenticated;

do $$
declare v_case record; v_ok boolean; v_conv uuid := (select id from t_conv); v_bad int := 0;
begin
  if v_conv is null then raise exception 'aucune conversation pour le test'; end if;
  for v_case in select * from (values
      ('Nouveau contact', 'text', null::jsonb, false),
      ('جهة اتصال جديدة', 'text', null, false),
      ('Bonjour, toujours disponible ?', 'text', null, true),
      ('Nouveau contact svp', 'text', null, true),
      ('السلام عليكم', 'text', null, true),
      ('order.system.pickup_request', 'system', '{"i18n_key":"order.system.pickup_request"}', true)
    ) as t(txt, typ, payload, attendu) loop
    begin
      perform public.send_message(v_conv, v_case.txt, v_case.typ, v_case.payload, null);
      v_ok := true;
    exception when sqlstate '22023' then
      v_ok := false;
    end;
    if v_ok is distinct from v_case.attendu then
      v_bad := v_bad + 1;
      raise warning 'ECHEC : % (%) accepte=%', v_case.txt, v_case.typ, v_ok;
    end if;
  end loop;
  if v_bad > 0 then raise exception '% cas en echec', v_bad; end if;
  raise notice 'OK : 2 messages automatiques refuses, 4 autres acceptes';
end $$;

rollback;
