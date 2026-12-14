-- Aviso automático de errores.
-- Cada falla real de la app (pantalla, servidor o base) se guarda una sola vez por tipo en app_errors,
-- se cuenta cuántas veces pasó y avisa en la campana de la plataforma la primera vez
-- (y otra vez si sigue pasando un día después). Los rechazos de negocio ("sin permiso", "sin stock") no son errores.

create table public.app_errors (
  id uuid primary key default gen_random_uuid(),
  fingerprint text not null unique,
  source text not null check (source in ('pantalla', 'servidor', 'base')),
  message text not null,
  detail text,
  path text,
  user_id uuid,
  release text,
  hits integer not null default 1,
  first_seen timestamptz not null default now(),
  last_seen timestamptz not null default now(),
  notified_at timestamptz
);
comment on table public.app_errors is 'Errores de la app agrupados por tipo. Solo se escribe con report_app_error; lo lee el equipo de la plataforma.';
create index app_errors_first_seen on public.app_errors (first_seen desc);
create index app_errors_last_seen on public.app_errors (last_seen);

-- Sin reglas de lectura directa: solo por funciones
alter table public.app_errors enable row level security;
revoke all on table public.app_errors from anon, authenticated;

-- La campana de la plataforma acepta el aviso de error
alter table public.platform_events drop constraint platform_events_kind_check;
alter table public.platform_events add constraint platform_events_kind_check
  check (kind = any (array['lead'::text, 'company'::text, 'support_msg'::text, 'ai_request'::text, 'app_error'::text]));

create or replace function public.report_app_error(
  p_source text, p_message text, p_detail text default null, p_path text default null, p_release text default null)
returns void
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_source text := case when p_source in ('pantalla', 'servidor', 'base') then p_source else 'pantalla' end;
  v_msg text := left(btrim(coalesce(p_message, '')), 500);
  -- Solo la dirección, sin lo que va después de '?' y sin códigos largos (enlaces de mesa, tienda o taller)
  v_path text := nullif(left(regexp_replace(split_part(btrim(coalesce(p_path, '')), '?', 1), '(?=[A-Za-z_-]*[0-9])[A-Za-z0-9_-]{16,}', ':codigo', 'g'), 300), '');
  v_key text;
  r app_errors%rowtype;
  v_where text;
begin
  if v_msg = '' then return; end if;
  -- Solo la clave de servicio (las rutas del servidor) informa errores del servidor
  if v_source = 'servidor' and coalesce(auth.role(), '') <> 'service_role' then v_source := 'pantalla'; end if;

  -- El mismo error con otros números o identificadores es el mismo tipo de error
  v_key := md5(v_source || '|'
    || regexp_replace(regexp_replace(v_msg, '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}', ':id', 'g'), '[0-9]+', '#', 'g')
    || '|' || regexp_replace(regexp_replace(coalesce(v_path, ''), '[0-9a-fA-F]{8}-[0-9a-fA-F-]{27}', ':id', 'g'), '[0-9]+', '#', 'g'));

  -- Tope: como mucho 100 tipos de error nuevos por hora (evita que alguien llene la tabla o la campana)
  if not exists (select 1 from app_errors where fingerprint = v_key)
     and (select count(*) from app_errors where first_seen > now() - interval '1 hour') >= 100 then
    return;
  end if;

  insert into app_errors (fingerprint, source, message, detail, path, user_id, release)
  values (v_key, v_source, v_msg, nullif(left(btrim(coalesce(p_detail, '')), 4000), ''), v_path, auth.uid(), nullif(left(btrim(coalesce(p_release, '')), 60), ''))
  on conflict (fingerprint) do update
    set hits = app_errors.hits + 1, last_seen = now(),
        message = excluded.message, detail = coalesce(excluded.detail, app_errors.detail),
        path = coalesce(excluded.path, app_errors.path), user_id = coalesce(excluded.user_id, app_errors.user_id),
        release = coalesce(excluded.release, app_errors.release)
  returning * into r;

  -- Aviso en la campana: la primera vez, y de nuevo si sigue pasando un día después del último aviso
  if r.notified_at is null or r.notified_at < now() - interval '1 day' then
    update app_errors set notified_at = now() where id = r.id;
    v_where := case r.source when 'servidor' then 'Servidor' when 'base' then 'Base de datos' else 'Pantalla' end;
    insert into platform_events (kind, ref_id, title, detail)
    values ('app_error', r.id, left(r.message, 140),
            concat_ws(' · ', v_where, r.path, r.hits || case when r.hits = 1 then ' vez' else ' veces' end));
    perform realtime.send('{}'::jsonb, 'ping', 'plat:inbox', false);
  end if;
end $$;

revoke all on function public.report_app_error(text, text, text, text, text) from public;
grant execute on function public.report_app_error(text, text, text, text, text) to anon, authenticated, service_role;

-- Se borran los errores que no se repiten hace 90 días
create or replace function public.app_errors_cleanup()
returns void
language sql
security definer
set search_path to 'public'
as $$
  delete from app_errors where last_seen < now() - interval '90 days';
$$;
revoke all on function public.app_errors_cleanup() from public, anon, authenticated;

select cron.schedule('veltrix-app-errors-cleanup', '23 4 * * *', 'select public.app_errors_cleanup()');
