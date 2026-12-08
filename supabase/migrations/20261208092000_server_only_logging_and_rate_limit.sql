-- Apply AFTER the edge functions call these with the service-role client
-- (create_shipment, courier-locations, estimate-shipping, seller-delivery-settings,
-- validate-courier). No app version ever called them directly.

do $$
declare f record;
begin
  for f in
    select p.oid::regprocedure as sig
    from pg_proc p
    where p.pronamespace = 'public'::regnamespace
      and p.proname = any (array['consume_rate_limit', 'enqueue_job', 'log_abuse', 'log_audit'])
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', f.sig);
    execute format('grant execute on function %s to service_role', f.sig);
  end loop;
end $$;
