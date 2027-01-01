-- DZMarket : la base journalise les erreurs des requetes de l'API (role authenticator).
-- Le reste garde log_min_messages=fatal, fixe au demarrage pour taire le temps reel.
-- terse : pas de DETAIL, qui contient des valeurs de ligne. Les requetes de l'API sont
-- parametrees, le texte journalise ne contient donc pas les valeurs envoyees.
-- Effet a la prochaine connexion de PostgREST. Role : supabase_admin.
begin;
alter role authenticator set log_min_messages = 'error';
alter role authenticator set log_error_verbosity = 'terse';
commit;
