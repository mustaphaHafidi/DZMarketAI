-- post_order_event with an already used dedupe key must change nothing. The job runner
-- calls it every minute: it was un-hiding conversations and putting the old reminder
-- back as last message.

create or replace function public.post_order_event(
  p_order_id bigint,
  p_event text,
  p_payload jsonb,
  p_dedupe_key text
)
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  conv public.conversations;
  msg public.messages;
  v_text text;
  v_sender uuid;
begin
  -- Return before ensure_order_conversation, which itself re-opens the thread.
  if coalesce(p_dedupe_key, '') <> '' and exists (
    select 1
    from public.orders o
    join public.conversations c
      on c.product_id = o.product_id
     and c.buyer_id = o.buyer_id
     and c.seller_id = o.seller_id
    join public.messages m
      on m.conversation_id = c.id
     and m.dedupe_key = p_dedupe_key
    where o.id = p_order_id
      and (auth.uid() is null or auth.uid() in (o.buyer_id, o.seller_id))
  ) then
    return;
  end if;

  conv := public.ensure_order_conversation(p_order_id);

  if auth.uid() is not null
     and auth.uid() not in (conv.buyer_id, conv.seller_id)
     and auth.role() <> 'service_role' then
    raise exception 'Forbidden' using errcode = '42501';
  end if;

  v_text := coalesce(p_payload->>'text', p_payload->>'i18n_key', p_event);
  v_sender := coalesce(auth.uid(), conv.seller_id, conv.buyer_id);

  if p_dedupe_key is null or p_dedupe_key = '' then
    insert into public.messages (conversation_id, sender_id, text, type, payload)
    values (conv.id, v_sender, v_text, 'system', p_payload)
    returning * into msg;
  else
    insert into public.messages (conversation_id, sender_id, text, type, payload, dedupe_key)
    values (conv.id, v_sender, v_text, 'system', p_payload, p_dedupe_key)
    on conflict (conversation_id, dedupe_key) do nothing
    returning * into msg;
  end if;

  -- Only a newly inserted message moves the conversation.
  if msg.id is not null then
    update public.conversations
    set last_message_at   = msg.created_at,
        last_message_text = msg.text,
        updated_at        = now()
    where id = conv.id;
  end if;
end;
$function$;
