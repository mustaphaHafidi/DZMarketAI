-- DZMarket : la demande de suppression de compte etait refusee.
-- submit_account_deletion_request() ecrivait profiles.updated_at, colonne absente.
-- Seule cette ligne est retiree. Aucune donnee modifiee. Applique en production le 2027-01-01.
-- Test : supabase/tests/account_deletion_request_test.sql (tout est annule a la fin).
begin;
set local lock_timeout = '3s';
set local statement_timeout = '30s';

CREATE OR REPLACE FUNCTION public.submit_account_deletion_request(p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_reason text := nullif(left(trim(coalesce(p_reason, '')), 500), '');
  v_email text;
  v_existing_id bigint;
begin
  if auth.uid() is null then
    raise exception 'Unauthorized' using errcode = '42501';
  end if;

  select email
    into v_email
  from public.profiles
  where id = auth.uid();

  select id
    into v_existing_id
  from public.account_deletion_requests
  where user_id = auth.uid()
    and status in ('pending', 'processing')
  order by requested_at desc
  limit 1;

  if v_existing_id is not null then
    update public.account_deletion_requests
    set reason = coalesce(v_reason, reason),
        requested_at = now(),
        updated_at = now()
    where id = v_existing_id;
  else
    insert into public.account_deletion_requests (
      user_id,
      email,
      reason,
      status
    ) values (
      auth.uid(),
      v_email,
      v_reason,
      'pending'
    )
    returning id into v_existing_id;
  end if;

  update public.profiles
  set is_public = false
  where id = auth.uid();

  delete from public.device_tokens where user_id = auth.uid();

  return jsonb_build_object(
    'status', 'pending',
    'request_id', v_existing_id
  );
end;
$function$
;

commit;
