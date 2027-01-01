-- Retour a l'etat precedent : les versions 1.0.12 et plus anciennes ecrivent de nouveau
-- "Nouveau contact" au clic. Aucune donnee n'est touchee.
begin;
set local lock_timeout = '3s';
set local statement_timeout = '30s';

drop trigger messages_reject_auto_contact on public.messages;
drop function public.reject_auto_contact_message();

commit;
