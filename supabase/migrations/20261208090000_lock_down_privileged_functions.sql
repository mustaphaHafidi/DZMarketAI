-- SECURITY DEFINER functions were executable by guests (Supabase default privileges
-- grant EXECUTE to anon/authenticated; "revoke ... from public" does not remove it).
-- Rollback: supabase/rollback/20261208_privileged_functions_rollback.sql

do $$
declare
  f record;
  -- Only the server (service_role) or other SECURITY DEFINER functions call these.
  server_only text[] := array[
    'cancel_stale_orders', 'claim_jobs', 'complete_job',
    'refresh_buyer_return_stats', 'emit_notification', 'emit_offer_system_message'
  ];
  -- Signed-in users (app or edge functions with the user's JWT) still need these.
  -- Guests must not: their caller checks let a NULL auth.uid() through, or are absent.
  no_guest text[] := array[
    'ensure_conversation', 'ensure_order_conversation', 'post_order_event',
    'enqueue_job', 'log_abuse', 'log_audit'
  ];
begin
  for f in
    select p.oid::regprocedure as sig, p.proname
    from pg_proc p
    where p.pronamespace = 'public'::regnamespace
      and p.proname = any (server_only || no_guest)
  loop
    execute format('revoke execute on function %s from public, anon', f.sig);
    execute format('grant execute on function %s to service_role', f.sig);
    if f.proname = any (server_only) then
      execute format('revoke execute on function %s from authenticated', f.sig);
    else
      execute format('grant execute on function %s to authenticated', f.sig);
    end if;
  end loop;
end $$;
