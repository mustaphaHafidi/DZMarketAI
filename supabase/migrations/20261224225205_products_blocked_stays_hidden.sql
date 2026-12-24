-- DZMarket : une annonce bloquee par la moderation reste masquee, quel que soit
-- l'ecrivain (vendeur, annulation de commande, tache serveur).
-- Aucune donnee existante n'est modifiee. Applique en production le 2026-12-24.
-- Test : supabase/tests/products_blocked_test.sql (copie jetable uniquement).
begin;
set local lock_timeout = '3s';
set local statement_timeout = '30s';

create or replace function public.keep_moderation_on_owner_update()
returns trigger
language plpgsql
set search_path to 'public'
as $function$
begin
  if current_user in ('anon', 'authenticated') then
    new.moderation_status := old.moderation_status;
    new.moderation_reason := old.moderation_reason;
    new.moderation_score := old.moderation_score;
    new.moderation_labels := old.moderation_labels;
    new.moderation_updated_at := old.moderation_updated_at;
  end if;
  -- A blocked listing is never put back on display. Silent on purpose: an error
  -- would also stop order cancellations that write to the listing.
  if new.moderation_status = 'blocked' then
    new.is_archived := true;
  end if;
  return new;
end;
$function$;

commit;
