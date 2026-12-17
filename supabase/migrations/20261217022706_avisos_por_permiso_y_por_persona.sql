-- Campana de la plataforma: cada aviso le llega solo a quien tiene el permiso de esa acción,
-- y cada persona marca como leído lo suyo (lo que lee el equipo no se le esconde al superadmin).
-- platform_events.read_at sigue significando "atendido por el superadmin" (lo usan la solicitud de Veltrix IA y las solicitudes de ayuda).
create table public.platform_event_reads (
  event_id uuid not null references public.platform_events(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  read_at timestamptz not null default now(),
  primary key (event_id, user_id)
);
alter table public.platform_event_reads enable row level security;
revoke all on table public.platform_event_reads from public, anon, authenticated;

insert into public.platform_event_reads (event_id, user_id, read_at)
select id, read_by, read_at from public.platform_events where read_by is not null and read_at is not null
on conflict do nothing;

-- Qué avisos ve cada quien: solicitudes de ayuda y mensajes de clientes, todo el equipo (igual que sus pestañas);
-- empresas nuevas y solicitudes de Veltrix IA, quien ve empresa y plan; errores, quien ve los errores;
-- un error revisado, el superadmin.
create or replace function public.platform_event_visible(p_kind text)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select case p_kind
    when 'lead' then is_platform_staff()
    when 'support_msg' then is_platform_staff()
    when 'company' then staff_can('orgs')
    when 'ai_request' then staff_can('orgs')
    when 'app_error' then staff_can('errors_view')
    else is_platform_admin() end;
$function$;
revoke all on function public.platform_event_visible(text) from public, anon, authenticated;

create or replace function public.platform_events_list()
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
begin
  if not is_platform_staff() then raise exception 'PERM_DENIED'; end if;
  return jsonb_build_object(
    'unread', (select count(*) from platform_events e
                where platform_event_visible(e.kind)
                  and not (e.kind = 'lead' and e.read_at is not null)
                  and not exists (select 1 from platform_event_reads r where r.event_id = e.id and r.user_id = auth.uid())),
    'items', coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at desc) from (
      select e.id, e.created_at, e.kind, e.ref_id, e.title, e.detail,
             coalesce(r.read_at, case when e.kind = 'lead' then e.read_at end) as read_at
        from platform_events e
        left join platform_event_reads r on r.event_id = e.id and r.user_id = auth.uid()
       where platform_event_visible(e.kind)
       order by e.created_at desc limit 40) x), '[]'::jsonb));
end $function$;

create or replace function public.platform_events_read(p_id uuid default null)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  if not is_platform_staff() then raise exception 'PERM_DENIED'; end if;
  insert into platform_event_reads (event_id, user_id)
  select e.id, auth.uid() from platform_events e
   where (p_id is null or e.id = p_id) and platform_event_visible(e.kind)
  on conflict do nothing;
  -- Atendido por el superadmin
  if is_platform_admin() then
    update platform_events set read_at = now(), read_by = auth.uid() where read_at is null and (p_id is null or id = p_id);
  end if;
end $function$;
