-- DZMarket : la liste des transporteurs est en lecture seule pour l'application.
-- Aucune donnee modifiee. L'application la lit (couriers(name)) et n'y ecrit jamais.
-- Role : postgres. Test : supabase/tests/access_rules_test.sql.
begin;
set local lock_timeout = '3s';
set local statement_timeout = '30s';

revoke insert, update, delete, truncate, references, trigger
  on public.couriers from anon, authenticated;

commit;
