-- Rollback of 20261208090000 (and 20261208092000): restores the previous, open grants.
-- Use only to undo a regression, then fix forward quickly: these grants are unsafe.
do $$
declare f record;
begin
  for f in
    select p.oid::regprocedure as sig
    from pg_proc p
    where p.pronamespace = 'public'::regnamespace
      and p.proname = any (array[
        'cancel_stale_orders', 'claim_jobs', 'complete_job', 'refresh_buyer_return_stats',
        'emit_notification', 'emit_offer_system_message', 'ensure_conversation',
        'ensure_order_conversation', 'post_order_event', 'enqueue_job', 'log_abuse',
        'log_audit', 'consume_rate_limit'])
  loop
    execute format('grant execute on function %s to anon, authenticated, service_role', f.sig);
  end loop;
end $$;
-- post_order_event previous body: restore from the dump taken before the deployment,
-- /opt/supabase/backups/db-postgres-20261208-082750.dump (pg_restore --schema-only -P).
