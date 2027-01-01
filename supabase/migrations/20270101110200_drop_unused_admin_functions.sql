-- DZMarket : retrait de deux anciennes fonctions d'administration sans appelant.
-- Elles ecrivaient des colonnes absentes et echouaient toujours ; l'ecran de moderation
-- passe par la fonction serveur admin-moderation. Role : postgres.
begin;
set local lock_timeout = '3s';
set local statement_timeout = '30s';

drop function if exists public.admin_set_product_moderation(bigint, text, text);
drop function if exists public.admin_set_user_status(uuid, text, text);

commit;
