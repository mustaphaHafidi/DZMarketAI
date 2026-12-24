-- DZMarket : une annonce epuisee a laquelle on remet du stock redevient en vente.
-- auto_archive_product() fermait l'annonce a stock 0 et rien ne la rouvrait.
-- Aucune donnee existante n'est modifiee. Applique en production le 2026-12-24.
-- Test : supabase/tests/products_restock_test.sql (copie jetable uniquement).
begin;
set local lock_timeout = '3s';
set local statement_timeout = '30s';

create or replace function public.auto_archive_product()
returns trigger
language plpgsql
as $function$
begin
  if new.stock_quantity is not null and new.stock_quantity <= 0 then
    new.is_archived = true;
    if new.status is distinct from 'sold' then
      new.status = 'sold';
    end if;
  elsif tg_op = 'UPDATE' then
    -- Restock of a sold-out listing: undo what the sell-out did. A status
    -- chosen by the same write is kept.
    if old.status = 'sold' and new.status = 'sold'
       and old.stock_quantity <= 0 and new.stock_quantity > 0 then
      new.status = 'active';
      -- A listing blocked by moderation stays hidden.
      if old.moderation_status is distinct from 'blocked'
         and new.moderation_status is distinct from 'blocked' then
        new.is_archived = false;
      end if;
    end if;
  end if;
  return new;
end;
$function$;

commit;
