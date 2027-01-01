-- DZMarket : refuser le message automatique "Nouveau contact" des versions deja installees.
-- Jusqu'a la 1.0.12, toucher "Contacter" ecrivait ce texte a la place de l'acheteur, a chaque
-- clic, et prevenait le vendeur. La 1.0.13 ne l'envoie plus.
--
-- Une ancienne version ignore ce refus et ouvre la conversation vide : l'acheteur ecrit alors
-- lui-meme. Une conversation sans message n'apparait dans aucune liste.
-- Forme visee : texte exact, type text, sans donnees jointes (les 94 lignes existantes).
-- Les messages systeme et tout autre texte passent. Les anciennes lignes ne changent pas.
begin;
set local lock_timeout = '3s';
set local statement_timeout = '30s';

create function public.reject_auto_contact_message() returns trigger
language plpgsql set search_path = '' as $$
begin
  raise exception 'auto_contact_ignored' using errcode = '22023';
end $$;
revoke all on function public.reject_auto_contact_message() from public, anon, authenticated;

create trigger messages_reject_auto_contact before insert on public.messages
  for each row
  when (new.type = 'text' and new.payload is null
        and new.text in ('Nouveau contact', 'جهة اتصال جديدة'))
  execute function public.reject_auto_contact_message();

commit;
