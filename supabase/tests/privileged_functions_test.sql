-- Regression test for function privileges and order events. Run on a THROWAWAY copy of
-- the schema only (never production):  psql -v phase=1 -d <db> -f this_file
-- Everything happens in one transaction that is rolled back.
\set ON_ERROR_STOP on
\if :{?phase}
\else
  \set phase 1
\endif
begin;

create temp table results(n serial, name text, ok boolean, detail text);
create temp table ids(k text primary key, v text);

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

create function pg_temp.allowed(p_name text, p_role text, p_sub text, p_sql text)
returns void language plpgsql as $$
declare r text := pg_temp.run(p_role, p_sub, p_sql);
begin insert into results(name, ok, detail) values (p_name, r = 'ok', r); end $$;

create function pg_temp.denied(p_name text, p_role text, p_sub text, p_sql text)
returns void language plpgsql as $$
declare r text := pg_temp.run(p_role, p_sub, p_sql);
begin insert into results(name, ok, detail) values (p_name, r like '42501%', r); end $$;

create function pg_temp.check_(p_name text, p_ok boolean, p_detail text default '')
returns void language sql as
$$ insert into results(name, ok, detail) values (p_name, coalesce(p_ok, false), p_detail) $$;

-- Synthetic accounts and one listing
insert into ids values
  ('buyer', '11111111-1111-1111-1111-111111111111'),
  ('seller', '22222222-2222-2222-2222-222222222222'),
  ('stranger', '33333333-3333-3333-3333-333333333333');
insert into auth.users(id, email)
  select v::uuid, k || '@test.invalid' from ids;
insert into public.profiles(id, email)
  select v::uuid, k || '@test.invalid' from ids on conflict (id) do nothing;
with p as (
  insert into public.products(title, price, owner_id, stock_quantity, is_negotiable)
  select 'Article de test', 1000, v::uuid, 5, true from ids where k = 'seller'
  returning id
) insert into ids select 'product', id::text from p;

select v as buyer from ids where k = 'buyer' \gset
select v as seller from ids where k = 'seller' \gset
select v as stranger from ids where k = 'stranger' \gset
select v as product from ids where k = 'product' \gset

-- ===== Normal user journeys =====
select pg_temp.allowed('offer: buyer makes an offer', 'authenticated', :'buyer',
  format('select public.make_offer(%s, 900, %L)', :product, 'bonjour'));
select pg_temp.allowed('offer: seller accepts', 'authenticated', :'seller',
  format('select public.respond_offer((select max(id) from public.offers where product_id = %s), %L, null, null)', :product, 'accept'));
select pg_temp.allowed('order: buyer creates', 'authenticated', :'buyer',
  format('select public.create_order(%s, null, %L, %L, %L, 900, null, null, 0, 0, null)', :product, 'cod', 'standard', 'courier'));
select coalesce((select max(id) from public.orders where product_id = :product), 0) as ord \gset
select pg_temp.check_('order: row exists', :ord > 0);
select pg_temp.allowed('chat: buyer opens order thread', 'authenticated', :'buyer',
  format('select public.ensure_order_conversation(%s)', :ord));
select id as conv from public.conversations where product_id = :product limit 1 \gset
select pg_temp.allowed('chat: buyer ensures conversation', 'authenticated', :'buyer',
  format('select public.ensure_conversation(%s, %L, %L)', :product, :'buyer', :'seller'));
select pg_temp.allowed('chat: buyer sends', 'authenticated', :'buyer',
  format('select public.send_message(%L, %L, %L, null, null)', :'conv', 'salut', 'text'));
select pg_temp.allowed('chat: seller replies', 'authenticated', :'seller',
  format('select public.send_message(%L, %L, %L, null, null)', :'conv', 'oui', 'text'));
select pg_temp.allowed('chat: seller marks read', 'authenticated', :'seller',
  format('select public.mark_read(%L, null)', :'conv'));
select pg_temp.allowed('order event: participant posts', 'authenticated', :'buyer',
  format('select public.post_order_event(%s, %L, %L, %L)', :ord, 'evt', '{"i18n_key":"order.system.test"}', 'order:evt1'));
select pg_temp.check_('notifications: created for users',
  (select count(*) > 0 from public.notification_events where user_id in (:'buyer', :'seller')),
  (select count(*)::text from public.notification_events where user_id in (:'buyer', :'seller')));

-- ===== Server jobs =====
select pg_temp.allowed('server: order event', 'service_role', null,
  format('select public.post_order_event(%s, %L, %L, %L)', :ord, 'order_carrier_scan_reminder', '{"i18n_key":"order.system.carrier_scan_reminder"}', 'order:reminder'));
select pg_temp.allowed('server: enqueue', 'service_role', null, $q$select public.enqueue_job('test', '{}'::jsonb, now())$q$);
select pg_temp.allowed('server: claim', 'service_role', null, $q$select * from public.claim_jobs('test', 1)$q$);
select pg_temp.allowed('server: complete', 'service_role', null,
  $q$select public.complete_job((select max(id) from public.job_queue), true, null)$q$);
select pg_temp.allowed('server: cancel stale orders', 'service_role', null, $q$select public.cancel_stale_orders(interval '3 days')$q$);
select pg_temp.allowed('server: return stats', 'service_role', null, 'select public.refresh_buyer_return_stats()');
select pg_temp.allowed('server: notification', 'service_role', null,
  format('select public.emit_notification(%L, %L, %L, %L, %L, %L)', :'buyer', 'system', 't', 'b', '{}', 'k-server'));
select pg_temp.allowed('server: rate limit', 'service_role', null, $q$select public.consume_rate_limit('t:server', 5, 60)$q$);
select pg_temp.allowed('guest: delivery couriers', 'anon', null,
  format('select * from public.get_enabled_couriers_for_seller(%L)', :'seller'));
select pg_temp.allowed('guest: browse listings', 'anon', null, 'select id from public.products limit 1');

-- ===== Reminder must not rewrite the conversation =====
select pg_temp.run('authenticated', :'buyer',
  format('select public.send_message(%L, %L, %L, null, null)', :'conv', 'message plus recent', 'text'));
update public.messages set created_at = now() - interval '1 day' where dedupe_key = 'order:reminder';
select pg_temp.allowed('chat: seller hides thread', 'authenticated', :'seller',
  format('select public.delete_conversation(%L)', :'conv'));
select pg_temp.allowed('chat: buyer restores thread', 'authenticated', :'buyer',
  format('select public.restore_conversation(%L)', :'conv'));
select pg_temp.run('service_role', null,
  format('select public.post_order_event(%s, %L, %L, %L)', :ord, 'order_carrier_scan_reminder', '{"i18n_key":"order.system.carrier_scan_reminder"}', 'order:reminder'));
select pg_temp.check_('reminder repeat: newer preview kept',
  (select last_message_text = 'message plus recent' from public.conversations where id = :'conv'),
  (select last_message_text from public.conversations where id = :'conv'));
select pg_temp.check_('reminder repeat: thread stays hidden',
  (select seller_hidden_at is not null from public.conversations where id = :'conv'));
select pg_temp.check_('reminder repeat: no duplicate message',
  (select count(*) = 1 from public.messages where dedupe_key = 'order:reminder'));

-- ===== Abuse attempts =====
select pg_temp.denied('guest cannot ' || c.name, 'anon', null, c.sql) from (values
  ('cancel orders', $q$select public.cancel_stale_orders(interval '0')$q$),
  ('claim jobs', $q$select * from public.claim_jobs('test', 1)$q$),
  ('complete jobs', $q$select public.complete_job(1, true, null)$q$),
  ('refresh stats', 'select public.refresh_buyer_return_stats()'),
  ('enqueue jobs', $q$select public.enqueue_job('x', '{}'::jsonb, now())$q$),
  ('write audit', $q$select public.log_audit(null, 'x', 'x', 'x', '{}'::jsonb)$q$),
  ('write abuse log', $q$select public.log_abuse(null, 'x', 'x', '{}'::jsonb)$q$),
  ('send notification', format('select public.emit_notification(%L, %L, %L, %L, %L, null)', :'buyer', 'system', 't', 'b', '{}')),
  ('post order event', format('select public.post_order_event(%s, %L, %L, null)', :ord, 'x', '{"text":"faux"}')),
  ('read order thread', format('select public.ensure_order_conversation(%s)', :ord)),
  ('create conversation', format('select public.ensure_conversation(%s, %L, %L)', :product, :'stranger', :'seller')),
  ('forge offer message', format('select public.emit_offer_system_message(%s, %L, %L, 1, %L, 1, null)', :product, :'buyer', :'seller', 'accepted'))
) as c(name, sql);
select pg_temp.denied('user cannot ' || c.name, 'authenticated', :'stranger', c.sql) from (values
  ('cancel orders', $q$select public.cancel_stale_orders(interval '0')$q$),
  ('claim jobs', $q$select * from public.claim_jobs('test', 1)$q$),
  ('complete jobs', $q$select public.complete_job(1, true, null)$q$),
  ('refresh stats', 'select public.refresh_buyer_return_stats()'),
  ('send notification', format('select public.emit_notification(%L, %L, %L, %L, %L, null)', :'buyer', 'system', 't', 'b', '{}')),
  ('forge offer message', format('select public.emit_offer_system_message(%s, %L, %L, 1, %L, 1, null)', :product, :'stranger', :'seller', 'accepted')),
  ('post on others'' order', format('select public.post_order_event(%s, %L, %L, null)', :ord, 'x', '{"text":"faux"}')),
  ('post on others'' order with known key', format('select public.post_order_event(%s, %L, %L, %L)', :ord, 'x', '{"text":"faux"}', 'order:reminder')),
  ('read others'' order thread', format('select public.ensure_order_conversation(%s)', :ord))
) as c(name, sql);

-- ===== Phase-dependent: server-side calls made with the user's JWT =====
select case when :phase = 1
  then pg_temp.allowed('phase1: user ' || c.name, 'authenticated', :'buyer', c.sql)
  else pg_temp.denied('phase2: user cannot ' || c.name, 'authenticated', :'buyer', c.sql) end
from (values
  ('enqueue_job', $q$select public.enqueue_job('test', '{}'::jsonb, now())$q$),
  ('log_audit', format('select public.log_audit(%L, %L, %L, %L, %L)', :'buyer', 'a', 'e', '1', '{}')),
  ('log_abuse', format('select public.log_abuse(%L, %L, %L, %L)', :'buyer', 'ip', 't', '{}')),
  ('consume_rate_limit', $q$select public.consume_rate_limit('t:user', 5, 60)$q$)
) as c(name, sql);
select case when :phase = 1
  then pg_temp.allowed('phase1: guest consume_rate_limit', 'anon', null, $q$select public.consume_rate_limit('t:anon', 5, 60)$q$)
  else pg_temp.denied('phase2: guest cannot consume_rate_limit', 'anon', null, $q$select public.consume_rate_limit('t:anon', 5, 60)$q$) end;

\pset footer off
select case when ok then 'PASS' else 'FAIL' end as r, name, case when ok then '' else left(detail, 110) end as detail
from results order by n;
select count(*) filter (where ok) as passed, count(*) filter (where not ok) as failed from results;
rollback;
