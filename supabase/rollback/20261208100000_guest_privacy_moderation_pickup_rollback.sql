-- Retour a l'etat anterieur a 20261208100000.
grant select on public.profiles to anon;

drop trigger if exists products_keep_moderation on public.products;
drop function if exists public.keep_moderation_on_owner_update();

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
  if txt ~ '(voiture|moto|camion|meuble|canape|armoire|frigo|refrigerateur|lave[- ]linge|machine[- ]a[- ]laver|climatiseur|lit|table|bureau)' then
    return true;
  end if;
  return false;
end;
$$;

create or replace function public.enforce_pickup_for_large_products()
returns trigger
language plpgsql
as $$
begin
  if public.is_large_volume_product(
    new.title, new.description, new.category_slug,
    new.weight_kg, new.height_cm, new.width_cm, new.length_cm) then
    new.delivery_options := array['pickup']::text[];
    new.allow_stopdesk := false;
  end if;
  return new;
end;
$$;
