-- Bandeja de avisos de la plataforma: cada aviso es de un tipo (ventas, clientes, Veltrix IA, errores)
-- y cada persona puede archivar los suyos. Archivar también lo marca como leído.
alter table public.platform_event_reads add column if not exists archived_at timestamptz;

create or replace function public.platform_event_group(p_kind text)
 returns text
 language sql
 immutable
 set search_path to 'public'
as $function$
  select case p_kind
    when 'lead' then 'sales' when 'company' then 'sales'
    when 'support_msg' then 'clients'
    when 'ai_request' then 'ai'
    when 'app_error' then 'errors' when 'error_review' then 'errors'
    else 'other' end;
$function$;
revoke all on function public.platform_event_group(text) from public, anon, authenticated;

drop function public.platform_events_list();
create function public.platform_events_list(p_group text default null, p_archived boolean default false)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
begin
  if not is_platform_staff() then raise exception 'PERM_DENIED'; end if;
  return (
    with mine as (
      select e.id, e.created_at, e.kind, e.ref_id, e.title, e.detail,
             coalesce(r.read_at, case when e.kind = 'lead' then e.read_at end) as read_at,
             r.archived_at, platform_event_group(e.kind) as grp
        from platform_events e
        left join platform_event_reads r on r.event_id = e.id and r.user_id = auth.uid()
       where platform_event_visible(e.kind))
    select jsonb_build_object(
      'unread', (select count(*) from mine where read_at is null and archived_at is null),
      'groups', (select coalesce(jsonb_object_agg(grp, n), '{}'::jsonb)
                   from (select grp, count(*) n from mine where read_at is null and archived_at is null group by grp) g),
      'items', coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at desc) from (
        select id, created_at, kind, ref_id, title, detail, read_at, archived_at from mine
         where (p_group is null or grp = p_group) and (archived_at is not null) = coalesce(p_archived, false)
         order by created_at desc limit 100) x), '[]'::jsonb)));
end $function$;
revoke all on function public.platform_events_list(text, boolean) from public, anon;
grant execute on function public.platform_events_list(text, boolean) to authenticated;

-- Archivar un aviso, todos los leídos, o devolver uno archivado a la bandeja
create or replace function public.platform_events_archive(p_id uuid default null, p_restore boolean default false)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  if not is_platform_staff() then raise exception 'PERM_DENIED'; end if;
  if coalesce(p_restore, false) then
    update platform_event_reads set archived_at = null where user_id = auth.uid() and event_id = p_id;
    return;
  end if;
  if p_id is not null then
    insert into platform_event_reads (event_id, user_id, archived_at)
    select e.id, auth.uid(), now() from platform_events e where e.id = p_id and platform_event_visible(e.kind)
    on conflict (event_id, user_id) do update set archived_at = now();
    if is_platform_admin() then
      update platform_events set read_at = now(), read_by = auth.uid() where id = p_id and read_at is null;
    end if;
    return;
  end if;
  -- Todos los leídos: los que ya leí y las solicitudes que ya atendió el superadmin
  update platform_event_reads r set archived_at = now()
    from platform_events e
   where r.event_id = e.id and r.user_id = auth.uid() and r.archived_at is null and platform_event_visible(e.kind);
  insert into platform_event_reads (event_id, user_id, archived_at)
  select e.id, auth.uid(), now() from platform_events e
   where e.kind = 'lead' and e.read_at is not null and platform_event_visible(e.kind)
  on conflict (event_id, user_id) do nothing;
end $function$;
revoke all on function public.platform_events_archive(uuid, boolean) from public, anon;
grant execute on function public.platform_events_archive(uuid, boolean) to authenticated;
