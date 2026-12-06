-- Vista de la carta (Ajustes de la tienda): cada negocio elige cómo se ve su tienda y su menú QR
--   'book'   Libro: una página por sección, se pasa con botones (por defecto)
--   'scroll' Deslizar: todas las secciones seguidas hacia abajo en una sola página
alter table public.stores add column if not exists carta_mode text not null default 'book';
alter table public.stores drop constraint if exists stores_carta_mode_check;
alter table public.stores add constraint stores_carta_mode_check check (carta_mode in ('book', 'scroll'));

create or replace function public.set_store_carta_mode(p_company uuid, p_mode text)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
begin
  if not store_perm('store.edit_info', p_company) then raise exception 'PERM_DENIED'; end if;
  if p_mode not in ('book', 'scroll') then raise exception 'Valor inválido'; end if;
  update stores set carta_mode = p_mode, updated_at = now() where company_id = p_company;
  if not found then raise exception 'Tienda inexistente'; end if;
end $function$;
revoke all on function public.set_store_carta_mode(uuid, text) from public, anon;
grant execute on function public.set_store_carta_mode(uuid, text) to authenticated;

do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.public_store(text)'::regprocedure);
  n := replace(d, $x$'page_bg', s.page_bg,$x$, $x$'page_bg', s.page_bg, 'carta_mode', s.carta_mode,$x$);
  assert n <> d, 'tienda'; execute n;
  d := pg_get_functiondef('public.public_table_menu(text)'::regprocedure);
  n := replace(d, $x$'page_bg', s.page_bg,$x$, $x$'page_bg', s.page_bg, 'carta_mode', coalesce(s.carta_mode, 'book'),$x$);
  assert n <> d, 'menú QR'; execute n;
end $mig$;
