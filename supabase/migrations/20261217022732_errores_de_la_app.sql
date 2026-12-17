-- Errores de la app: la lista (permiso de ver errores) y marcar uno como revisado con una nota
-- (permiso de revisar errores). La nota le llega al superadmin en su campana.
alter table public.platform_events drop constraint platform_events_kind_check;
alter table public.platform_events add constraint platform_events_kind_check
  check (kind = any (array['lead', 'company', 'support_msg', 'ai_request', 'app_error', 'error_review']));

create or replace function public.errors_my_access()
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select jsonb_build_object('view', staff_can('errors_view'), 'review', staff_can('errors_review'));
$function$;
revoke all on function public.errors_my_access() from public, anon;
grant execute on function public.errors_my_access() to authenticated;

create or replace function public.app_errors_list(p_status text default 'open')
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
begin
  if not staff_can('errors_view') then raise exception 'PERM_DENIED'; end if;
  return coalesce((select jsonb_agg(to_jsonb(x) order by x.last_seen desc) from (
    select a.id, a.source, a.message, a.detail, a.path, a.release, a.hits, a.first_seen, a.last_seen,
           a.reviewed_at, a.review_note, p.full_name as reviewed_by_name
      from app_errors a left join profiles p on p.id = a.reviewed_by
     where case when p_status = 'reviewed' then a.reviewed_at is not null else a.reviewed_at is null end
     order by a.last_seen desc limit 100) x), '[]'::jsonb);
end $function$;
revoke all on function public.app_errors_list(text) from public, anon;
grant execute on function public.app_errors_list(text) to authenticated;

create or replace function public.app_error_review(p_id uuid, p_note text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_note text := left(btrim(coalesce(p_note, '')), 1000); r app_errors%rowtype; v_name text;
begin
  if not staff_can('errors_review') then raise exception 'PERM_DENIED'; end if;
  if v_note = '' then raise exception 'ERROR_NOTE_REQUIRED'; end if;
  update app_errors set reviewed_at = now(), reviewed_by = auth.uid(), review_note = v_note
   where id = p_id and reviewed_at is null
  returning * into r;
  if not found then raise exception 'ERROR_NOT_OPEN'; end if;
  -- Lo revisó alguien del equipo: le avisa al superadmin
  if not is_platform_admin() then
    select coalesce(nullif(full_name, ''), email) into v_name from profiles where id = auth.uid();
    insert into platform_events (kind, ref_id, title, detail)
    values ('error_review', r.id, left(coalesce(v_name, 'Equipo') || ': ' || r.message, 140), left(v_note, 300));
    perform realtime.send('{}'::jsonb, 'ping', 'plat:inbox', false);
  end if;
end $function$;
revoke all on function public.app_error_review(uuid, text) from public, anon;
grant execute on function public.app_error_review(uuid, text) to authenticated;
