-- DZMarket : photos de chat listables par leur proprietaire seulement, et limites de
-- taille et de type par espace de fichiers. Aucun fichier modifie : les liens publics
-- existants continuent de fonctionner. Role : supabase_admin (tables du schema storage).
-- Test : supabase/tests/access_rules_test.sql.
begin;
set local lock_timeout = '3s';
set local statement_timeout = '30s';

drop policy if exists "message images public read" on storage.objects;
drop policy if exists "message images read own" on storage.objects;
create policy "message images read own" on storage.objects
  for select using (bucket_id = 'messages' and (select auth.uid()) = owner);

-- The app sends jpeg, png, webp or gif; heic exists in older listings.
update storage.buckets
set file_size_limit = 20 * 1024 * 1024,
    allowed_mime_types = array[
      'image/jpeg', 'image/png', 'image/webp', 'image/gif', 'image/heic', 'image/heif'
    ]
where id in ('products', 'avatars', 'messages');

-- Labels are written by the server only.
update storage.buckets set file_size_limit = 10 * 1024 * 1024 where id = 'labels';

commit;
