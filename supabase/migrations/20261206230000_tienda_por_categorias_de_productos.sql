-- Tienda virtual y menú QR: las secciones son las categorías creadas en Productos (en su orden).
-- Si el negocio todavía no usa categorías en productos de la tienda, sigue con los títulos de la carta como antes.
-- Cada categoría puede tener su fondo (modo libro: un fondo por página).
alter table public.product_categories add column if not exists bg text;
do $c$ begin
  alter table public.product_categories add constraint product_categories_bg_check
    check (bg is null or bg ~ '^#[0-9a-fA-F]{6}(,#[0-9a-fA-F]{6})?$' or bg ~ '^img:[0-9a-f-]{36}/[0-9a-f-]{36}/[A-Za-z0-9._-]{1,120}$');
exception when duplicate_object then null; end $c$;

create or replace function public.store_uses_categories(p_company uuid)
 returns boolean language sql stable security definer set search_path to 'public'
as $$
  select exists (select 1 from products p join product_categories c on c.id = p.category_id and c.deleted_at is null
                  where p.company_id = p_company and p.in_store and p.is_active and p.deleted_at is null);
$$;
revoke all on function public.store_uses_categories(uuid) from public, anon;

-- Secciones de la tienda a partir de las categorías (las que tienen productos en la tienda)
create or replace function public.store_category_sections(p_company uuid)
 returns jsonb language sql stable security definer set search_path to 'public'
as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'level', 0, 'text', c.name, 'bg', c.bg) order by c.position, c.name), '[]'::jsonb)
    from product_categories c
   where c.company_id = p_company and c.deleted_at is null
     and exists (select 1 from products p where p.category_id = c.id and p.in_store and p.is_active and p.deleted_at is null);
$$;
revoke all on function public.store_category_sections(uuid) from public, anon;

do $mig$
declare d text; n text;
begin
  -- Tienda virtual
  d := pg_get_functiondef('public.public_store(text)'::regprocedure);
  n := replace(d, $x$'headings', (select coalesce(jsonb_agg(jsonb_build_object('id', h.id, 'level', h.level, 'text', h.text, 'bg', h.bg) order by h.position, h.created_at), '[]'::jsonb)
                   from store_headings h where h.company_id = s.company_id and h.deleted_at is null),$x$,
                  $x$'headings', case when store_uses_categories(s.company_id) then store_category_sections(s.company_id) else
                 (select coalesce(jsonb_agg(jsonb_build_object('id', h.id, 'level', h.level, 'text', h.text, 'bg', h.bg) order by h.position, h.created_at), '[]'::jsonb)
                   from store_headings h where h.company_id = s.company_id and h.deleted_at is null) end,$x$);
  assert n <> d, 'tienda secciones'; d := n;
  n := replace(d, $x$'heading', p.store_heading_id,$x$, $x$'heading', case when store_uses_categories(s.company_id) then p.category_id else p.store_heading_id end,$x$);
  assert n <> d, 'tienda producto'; execute n;

  -- Menú QR de la mesa
  d := pg_get_functiondef('public.public_table_menu(text)'::regprocedure);
  n := replace(d, $x$'headings', (select coalesce(jsonb_agg(jsonb_build_object('id', h.id, 'level', h.level, 'text', h.text, 'bg', h.bg) order by h.position, h.created_at), '[]'::jsonb)
                   from store_headings h where h.company_id = t.company_id and h.deleted_at is null),$x$,
                  $x$'headings', case when store_uses_categories(t.company_id) then store_category_sections(t.company_id) else
                 (select coalesce(jsonb_agg(jsonb_build_object('id', h.id, 'level', h.level, 'text', h.text, 'bg', h.bg) order by h.position, h.created_at), '[]'::jsonb)
                   from store_headings h where h.company_id = t.company_id and h.deleted_at is null) end,$x$);
  assert n <> d, 'mesa secciones'; d := n;
  n := replace(d, $x$'heading', p.store_heading_id,$x$, $x$'heading', case when store_uses_categories(t.company_id) then p.category_id else p.store_heading_id end,$x$);
  assert n <> d, 'mesa producto'; execute n;
end $mig$;

-- Panel de la tienda: con categorías, las secciones vienen de Productos (solo se elige el fondo de cada una)
create or replace function public.store_headings_admin(p_company uuid)
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $function$
declare v_cats boolean;
begin
  if not exists (select 1 from companies where id = p_company and org_id = (select org_id from profiles where id = auth.uid())) then raise exception 'PERM_DENIED'; end if;
  v_cats := store_uses_categories(p_company);
  return jsonb_build_object(
    'can', store_perm('store.publish', p_company),
    'from_categories', v_cats,
    'headings', case when v_cats then store_category_sections(p_company) else
                 (select coalesce(jsonb_agg(jsonb_build_object('id', h.id, 'level', h.level, 'text', h.text, 'bg', h.bg) order by h.position, h.created_at), '[]'::jsonb)
                   from store_headings h where h.company_id = p_company and h.deleted_at is null) end,
    'products', case when v_cats then
                 (select coalesce(jsonb_object_agg(p.id, p.category_id), '{}'::jsonb)
                   from products p where p.company_id = p_company and p.category_id is not null and p.deleted_at is null)
               else (select coalesce(jsonb_object_agg(p.id, p.store_heading_id), '{}'::jsonb)
                   from products p where p.company_id = p_company and p.store_heading_id is not null and p.deleted_at is null) end);
end $function$;

-- Fondo de una sección: sirve para títulos de la carta y para categorías
create or replace function public.set_store_heading_bg(p_id uuid, p_bg text)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare h store_headings%rowtype; c product_categories%rowtype; v text := nullif(trim(coalesce(p_bg, '')), '');
begin
  select * into h from store_headings where id = p_id and deleted_at is null;
  if found then
    if not store_perm('store.publish', h.company_id) then raise exception 'PERM_DENIED'; end if;
    if h.level <> 0 then raise exception 'HEADING_INVALID'; end if;
    if v like 'img:%' and v not like 'img:' || h.org_id || '/' || h.company_id || '/%' then raise exception 'HEADING_INVALID'; end if;
    update store_headings set bg = v where id = h.id;
    return;
  end if;
  select * into c from product_categories where id = p_id and deleted_at is null;
  if not found or not store_perm('store.publish', c.company_id) then raise exception 'PERM_DENIED'; end if;
  if v like 'img:%' and v not like 'img:' || c.org_id || '/' || c.company_id || '/%' then raise exception 'HEADING_INVALID'; end if;
  update product_categories set bg = v where id = c.id;
exception when check_violation then raise exception 'HEADING_INVALID';
end $function$;
