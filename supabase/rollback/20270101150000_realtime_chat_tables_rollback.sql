-- Retour a l'etat du 2027-01-01 avant la migration : publication vide, tous les evenements.
-- L'app continue de fonctionner : un message recu s'affiche en rouvrant la conversation.
begin;
set local lock_timeout = '3s';
set local statement_timeout = '30s';

alter publication supabase_realtime
  drop table public.messages, public.conversations, public.reads;
alter publication supabase_realtime set (publish = 'insert, update, delete, truncate');

commit;
