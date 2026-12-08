-- Hardening: pin search_path on the remaining SECURITY DEFINER functions, and index
-- foreign keys (joins and ON DELETE checks). Tables are small: locks last milliseconds.

alter function public.delete_conversation(uuid) set search_path = public;
alter function public.ensure_conversation(bigint, uuid, uuid) set search_path = public;
alter function public.handle_new_user() set search_path = public;
alter function public.mark_read(uuid, uuid) set search_path = public;
alter function public.restore_conversation(uuid) set search_path = public;

do $$
declare r record;
begin
  for r in
    select c.conrelid::regclass as tbl,
           cl.relname as tname,
           array_agg(a.attname order by k.ord) as cols
    from pg_constraint c
    join pg_class cl on cl.oid = c.conrelid
    join lateral unnest(c.conkey) with ordinality k(attnum, ord) on true
    join pg_attribute a on a.attrelid = c.conrelid and a.attnum = k.attnum
    where c.contype = 'f'
      and c.connamespace = 'public'::regnamespace
      and not exists (
        select 1 from pg_index i
        where i.indrelid = c.conrelid and i.indpred is null
          and (i.indkey::int2[])[0:array_length(c.conkey, 1) - 1] @> c.conkey)
    group by c.oid, c.conrelid, cl.relname
  loop
    execute format('create index if not exists %I on %s (%s)',
      left(r.tname || '_' || array_to_string(r.cols, '_') || '_fk_idx', 63),
      r.tbl,
      (select string_agg(quote_ident(x), ', ') from unnest(r.cols) x));
  end loop;
end $$;
