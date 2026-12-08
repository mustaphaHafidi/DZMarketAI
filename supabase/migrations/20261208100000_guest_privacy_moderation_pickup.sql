-- 1) Un visiteur non connecte ne lit plus que les colonnes publiques des profils
--    (plus d'email, de telephone ni de position GPS).
revoke select on public.profiles from anon;
grant select (id, full_name, avatar_url, is_public, wilaya, bio, role, is_seller, created_at)
  on public.profiles to anon;

-- 2) Un vendeur ne peut plus lever lui-meme un masquage ou un blocage de moderation.
--    Les fonctions SECURITY DEFINER et service_role ne sont pas concernees.
create or replace function public.keep_moderation_on_owner_update()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if current_user in ('anon', 'authenticated') then
    new.moderation_status := old.moderation_status;
    new.moderation_reason := old.moderation_reason;
    new.moderation_score := old.moderation_score;
    new.moderation_labels := old.moderation_labels;
    new.moderation_updated_at := old.moderation_updated_at;
  end if;
  return new;
end;
$$;

drop trigger if exists products_keep_moderation on public.products;
create trigger products_keep_moderation
  before update on public.products
  for each row execute function public.keep_moderation_on_owner_update();

-- 3) Retrait impose : mots entiers seulement ("portable", "qualite", "litres" ne
--    comptent plus), et toute categorie vehicule reconnue par category_id.
create or replace function public.is_large_volume_product(
  p_title text, p_description text, p_category_slug text,
  p_weight_kg integer, p_height_cm integer, p_width_cm integer, p_length_cm integer)
returns boolean
language plpgsql
immutable
as $$
declare
  txt text := lower(coalesce(p_title, '') || ' ' || coalesce(p_description, ''));
  slug text := lower(coalesce(p_category_slug, ''));
  volume integer := coalesce(p_height_cm, 0) * coalesce(p_width_cm, 0) * coalesce(p_length_cm, 0);
begin
  if coalesce(p_weight_kg, 0) > 15 then
    return true;
  end if;
  if coalesce(p_height_cm, 0) > 120
     or coalesce(p_width_cm, 0) > 120
     or coalesce(p_length_cm, 0) > 200 then
    return true;
  end if;
  if volume > 900000 then
    return true;
  end if;
  if slug ~ '(vehicle|car|moto|truck|furniture|appliance|electro)' then
    return true;
  end if;
  if txt ~ '\m(voitures?|motos?|camions?|meubles?|canapes?|armoires?|frigos?|refrigerateurs?|climatiseurs?|lits?|tables?|bureau|bureaux)\M'
     or txt ~ '(lave[- ]linge|machine[- ]a[- ]laver)' then
    return true;
  end if;
  return false;
end;
$$;

create or replace function public.enforce_pickup_for_large_products()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if exists (
       select 1 from public.categories c
       where c.id = new.category_id
         and (c.slug = 'vehicles' or c.slug like 'vehicles-%'))
     or public.is_large_volume_product(
       new.title, new.description, new.category_slug,
       new.weight_kg, new.height_cm, new.width_cm, new.length_cm) then
    new.delivery_options := array['pickup']::text[];
    new.allow_stopdesk := false;
  end if;
  return new;
end;
$$;
