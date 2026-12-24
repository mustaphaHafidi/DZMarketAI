-- DZMarket : droits d'ecriture sur les commandes pour les appels directs a l'API.
-- Applique en production le 2026-12-24.
-- Une nouvelle colonne que l'application doit ecrire est a ajouter aux listes.
begin;
set local lock_timeout = '3s';
set local statement_timeout = '30s';

create or replace function public.orders_guard_client_write()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_allowed text[];
  v_blocked text;
begin
  -- Only direct API calls are checked. Server jobs (service_role) and security
  -- definer functions (create_order, cancel_stale_orders) run as other roles.
  if current_user not in ('anon', 'authenticated') then
    return new;
  end if;

  -- Deny by default: a new column that the app must write has to be added to
  -- these lists. A generated column would need to be excluded from the check.
  if auth.uid() = old.seller_id then
    v_allowed := array[
      'status', 'payment_status', 'courier_id', 'courier_name',
      'delivery_method', 'shipping_cost', 'delivery_cost', 'fee_amount',
      'tracking_number', 'label_url', 'driver_id', 'shipping_selection'
    ];
  else
    v_allowed := array['shipping_selection'];
  end if;

  select string_agg(n.key, ', ' order by n.key)
    into v_blocked
    from jsonb_each(to_jsonb(new) - v_allowed) as n
   where n.value is distinct from to_jsonb(old) -> n.key;

  if v_blocked is not null then
    raise exception 'order columns are read-only for this user: %', v_blocked
      using errcode = '42501';
  end if;

  return new;
end;
$$;

-- Project rule for every new function (a trigger does not need EXECUTE).
revoke execute on function public.orders_guard_client_write()
  from public, anon, authenticated;

-- "00": must fire before the other BEFORE UPDATE triggers, so that it only sees
-- the changes requested by the caller (stock_applied is set by a later trigger).
drop trigger if exists orders_00_guard_client_write on public.orders;
create trigger orders_00_guard_client_write
  before update on public.orders
  for each row execute function public.orders_guard_client_write();

-- Orders are created through create_order() only.
drop policy if exists "orders insert buyer" on public.orders;

commit;
