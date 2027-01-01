-- DZMarket : une annonce masquee ou bloquee par la moderation n'est lisible que par
-- son proprietaire, un superadmin, les parties d'une commande sur cette annonce, et
-- l'acheteur a qui le proprietaire a deja repondu dans la conversation.
-- Aucune donnee modifiee. Role : postgres. Test : supabase/tests/access_rules_test.sql.
begin;
set local lock_timeout = '3s';
set local statement_timeout = '30s';

-- Security definer: reads orders, conversations and messages without their policies.
-- A conversation alone proves nothing (anyone can open one on any listing id), hence
-- the condition on a message written by the owner.
create or replace function public.can_read_moderated_product(p_product_id bigint)
returns boolean
language sql
stable
security definer
set search_path to ''
as $function$
  select auth.uid() is not null and (
    exists (
      select 1 from public.products p
      where p.id = p_product_id and p.owner_id = auth.uid()
    )
    or public.is_superadmin(auth.uid())
    or exists (
      select 1 from public.orders o
      where o.product_id = p_product_id
        and auth.uid() in (o.buyer_id, o.driver_id, o.seller_id)
    )
    or exists (
      select 1
      from public.products p
      join public.conversations c on c.product_id = p.id and c.seller_id = p.owner_id
      join public.messages m on m.conversation_id = c.id and m.sender_id = p.owner_id
      where p.id = p_product_id and c.buyer_id = auth.uid()
    )
  );
$function$;

-- Evaluated by the policy below with the caller's rights, guests included.
revoke execute on function public.can_read_moderated_product(bigint) from public;
grant execute on function public.can_read_moderated_product(bigint)
  to anon, authenticated, service_role;

drop policy if exists "products readable by all" on public.products;
drop policy if exists "products readable unless moderated" on public.products;
create policy "products readable unless moderated" on public.products
  for select using (
    coalesce(moderation_status, 'approved') not in ('masked', 'blocked')
    or owner_id = (select auth.uid())
    or public.can_read_moderated_product(id)
  );

commit;
