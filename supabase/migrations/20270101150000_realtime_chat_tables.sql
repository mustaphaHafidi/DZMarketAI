-- DZMarket : messages, conversations et marques de lecture affiches en direct.
-- L'app ecoute deja ces tables, mais la publication ne contenait aucune table : le serveur
-- refusait l'abonnement et un message recu n'apparaissait qu'en rouvrant la conversation.
--
-- public.reads est inclus pour que le compteur de non-lus redescende aussi en direct.
-- public.notification_events reste dehors : jusqu'a la 1.0.12, l'app mobile affiche une alerte
-- pour chaque ligne recue en direct, en plus du push. Chaque alerte apparaitrait deux fois.
-- Les suppressions ne sont pas diffusees : l'app masque au lieu de supprimer (deleted_at,
-- buyer_hidden_at, seller_hidden_at). A revoir si une table ajoutee plus tard en a besoin.
-- Role : postgres. Aucun redemarrage : Realtime relit la publication.
begin;
set local lock_timeout = '3s';
set local statement_timeout = '30s';

alter publication supabase_realtime set (publish = 'insert, update');
alter publication supabase_realtime
  add table public.messages, public.conversations, public.reads;

commit;
