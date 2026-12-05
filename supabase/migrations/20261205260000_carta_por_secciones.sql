-- Tienda virtual y menú QR por secciones, como una carta: cada sección es una pantalla (ej. «Desayunos», «Almuerzos», «Bebidas»)
-- y dentro van sus títulos y subtítulos con los productos. Cada sección puede tener su fondo:
--   '#rrggbb'           un color
--   '#rrggbb,#rrggbb'   dos colores mezclados
--   'img:<ruta>'        una imagen subida a la tienda (store-images/<org>/<empresa>/...)
-- Nivel 0 = sección, 1 = título, 2 = subtítulo. Lo maneja quien tiene el permiso store.publish.

alter table public.store_headings drop constraint if exists store_headings_level_check;
alter table public.store_headings add constraint store_headings_level_check check (level in (0, 1, 2));
alter table public.store_headings add column if not exists bg text;
alter table public.store_headings drop constraint if exists store_headings_bg_check;
alter table public.store_headings add constraint store_headings_bg_check check (
  bg is null or bg ~ '^#[0-9a-fA-F]{6}(,#[0-9a-fA-F]{6})?$' or (bg ~ '^img:[0-9a-f-]{36}/[0-9a-f-]{36}/[A-Za-z0-9._-]{1,120}$'));

do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.save_store_heading(uuid,uuid,integer,text)'::regprocedure);
  n := replace(d, $x$if p_level not in (1, 2) then$x$, $x$if p_level not in (0, 1, 2) then$x$);
  assert n <> d, 'nivel'; execute n;

  -- Los encabezados se entregan con su fondo (administración, tienda y menú QR)
  d := pg_get_functiondef('public.store_headings_admin(uuid)'::regprocedure);
  n := replace(d, $x$jsonb_build_object('id', h.id, 'level', h.level, 'text', h.text)$x$, $x$jsonb_build_object('id', h.id, 'level', h.level, 'text', h.text, 'bg', h.bg)$x$);
  assert n <> d, 'admin'; execute n;

  d := pg_get_functiondef('public.public_store(text)'::regprocedure);
  n := replace(d, $x$jsonb_build_object('id', h.id, 'level', h.level, 'text', h.text)$x$, $x$jsonb_build_object('id', h.id, 'level', h.level, 'text', h.text, 'bg', h.bg)$x$);
  assert n <> d, 'tienda'; execute n;

  d := pg_get_functiondef('public.public_table_menu(text)'::regprocedure);
  n := replace(d, $x$jsonb_build_object('id', h.id, 'level', h.level, 'text', h.text)$x$, $x$jsonb_build_object('id', h.id, 'level', h.level, 'text', h.text, 'bg', h.bg)$x$);
  assert n <> d, 'menú QR'; execute n;
end $mig$;

-- Fondo de una sección (null = el de la tienda)
create or replace function public.set_store_heading_bg(p_id uuid, p_bg text)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare h store_headings%rowtype; v text := nullif(trim(coalesce(p_bg, '')), '');
begin
  select * into h from store_headings where id = p_id and deleted_at is null;
  if not found or not store_perm('store.publish', h.company_id) then raise exception 'PERM_DENIED'; end if;
  if h.level <> 0 then raise exception 'HEADING_INVALID'; end if;
  if v like 'img:%' and v not like 'img:' || h.org_id || '/' || h.company_id || '/%' then raise exception 'HEADING_INVALID'; end if;
  update store_headings set bg = v where id = h.id;
exception when check_violation then raise exception 'HEADING_INVALID';
end $function$;

revoke all on function public.set_store_heading_bg(uuid, text) from public, anon;
grant execute on function public.set_store_heading_bg(uuid, text) to authenticated;
