-- DZMarket : stock des commandes. create_order() retire une unite a la creation ;
-- la livraison n'en retire plus une seconde et l'annulation la rend.
-- Aucune commande ni aucun stock existant n'est modifie.
-- Applique en production le 2026-12-24.
-- Test : supabase/tests/orders_stock_test.sql (copie jetable uniquement).
begin;
set local lock_timeout = '3s';
set local statement_timeout = '30s';

-- false = the order still holds the unit taken at creation (true of every
-- existing row). Not in the guard lists, so app users cannot write it.
alter table public.orders
  add column if not exists stock_released boolean not null default false;

-- Delivery counts the sale only.
create or replace function public.apply_order_delivery()
returns trigger
language plpgsql
as $function$
  begin
    if new.status = 'delivered'
      and old.status is distinct from 'delivered'
      and coalesce(new.stock_applied, false) = false then
      update public.products
      set sold_count = sold_count + 1
      where id = new.product_id;
      new.stock_applied = true;
    end if;
    return new;
  end;
$function$;

create or replace function public.orders_sync_stock_on_cancel()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.status = 'cancelled' then
    -- A delivered order never gives its unit back automatically.
    if not old.stock_released and not coalesce(old.stock_applied, false) then
      update public.products
         set stock_quantity = stock_quantity + 1,
             -- auto_archive_product() hid the listing when the last unit went.
             is_archived = case when stock_quantity <= 0 and status = 'sold'
                                then false else is_archived end,
             status = case when stock_quantity <= 0 and status = 'sold'
                           then 'active' else status end
       where id = new.product_id
         and stock_quantity is not null;
      if found then
        new.stock_released := true;
      end if;
    end if;
  elsif old.status = 'cancelled' and old.stock_released then
    -- Reactivated order: take the unit again if one is left.
    update public.products
       set stock_quantity = stock_quantity - 1
     where id = new.product_id
       and stock_quantity > 0;
    if found then
      new.stock_released := false;
    end if;
  end if;
  return new;
end;
$$;

-- Project rule for every new function (a trigger does not need EXECUTE).
revoke execute on function public.orders_sync_stock_on_cancel()
  from public, anon, authenticated;

-- Fires after orders_00_guard_client_write (name order) and only on a real
-- status change, so two concurrent cancellations give back one unit.
drop trigger if exists orders_stock_on_cancel on public.orders;
create trigger orders_stock_on_cancel
  before update on public.orders
  for each row when (old.status is distinct from new.status)
  execute function public.orders_sync_stock_on_cancel();

commit;
