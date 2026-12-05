-- Fondo de la tienda pública y del menú QR (Ajustes de la tienda): cubre toda la pantalla.
--   '#rrggbb' un color · '#rrggbb,#rrggbb' dos colores mezclados · 'img:<org>/<empresa>/<archivo>' una foto (comprimida al subir)
-- Cada sección de la carta puede tener el suyo; si no, usa este.
alter table public.stores add column if not exists page_bg text;
alter table public.stores drop constraint if exists stores_page_bg_check;
alter table public.stores add constraint stores_page_bg_check check (
  page_bg is null or page_bg ~ '^#[0-9a-fA-F]{6}(,#[0-9a-fA-F]{6})?$' or page_bg ~ '^img:[0-9a-f-]{36}/[0-9a-f-]{36}/[A-Za-z0-9._-]{1,120}$');

create or replace function public.set_store_page_bg(p_company uuid, p_bg text)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare s stores%rowtype; v text := nullif(trim(coalesce(p_bg, '')), '');
begin
  if not store_perm('store.edit_info', p_company) then raise exception 'PERM_DENIED'; end if;
  select * into s from stores where company_id = p_company;
  if not found then raise exception 'Tienda inexistente'; end if;
  if v like 'img:%' and v not like 'img:' || s.org_id || '/' || s.company_id || '/%' then raise exception 'Valor inválido'; end if;
  update stores set page_bg = v, updated_at = now() where id = s.id;
exception when check_violation then raise exception 'Valor inválido';
end $function$;
revoke all on function public.set_store_page_bg(uuid, text) from public, anon;
grant execute on function public.set_store_page_bg(uuid, text) to authenticated;

do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.public_store(text)'::regprocedure);
  n := replace(d, $x$'logo', s.logo_path, 'theme', s.theme,$x$, $x$'logo', s.logo_path, 'theme', s.theme, 'page_bg', s.page_bg,$x$);
  assert n <> d, 'tienda'; execute n;

  d := pg_get_functiondef('public.public_table_menu(text)'::regprocedure);
  n := replace(d, $x$'logo', s.logo_path, 'currency', v_cur,$x$, $x$'logo', s.logo_path, 'page_bg', s.page_bg, 'currency', v_cur,$x$);
  assert n <> d, 'menú QR'; execute n;
end $mig$;
