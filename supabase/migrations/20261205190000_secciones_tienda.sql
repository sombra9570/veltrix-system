-- Tienda virtual (todos los rubros) y menú QR: títulos y subtítulos para separar los productos.
-- Ej. restaurante: «Almuerzo completo» (título) · «13 Bs + refresco» (subtítulo) y debajo los platos;
-- «Extras», «Refrescos», «Soda» · «Complementos» (llajua, salsas, sin precio).
-- Cada encabezado tiene nivel (1 = título, 2 = subtítulo), texto y orden. Cada producto puede ir debajo de uno.
-- Lo maneja quien tiene el permiso de elegir los productos de la tienda (store.publish).

create table if not exists public.store_headings (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references organizations(id),
  company_id uuid not null references companies(id),
  level smallint not null default 1 check (level in (1, 2)),
  text text not null check (length(trim(text)) between 1 and 80),
  position int not null default 0,
  created_at timestamptz not null default now(),
  deleted_at timestamptz
);
create index if not exists store_headings_company_idx on public.store_headings (company_id, position) where deleted_at is null;
create index if not exists store_headings_org_idx on public.store_headings (org_id);
alter table public.store_headings enable row level security;

alter table public.products add column if not exists store_heading_id uuid references public.store_headings(id) on delete set null;
create index if not exists products_store_heading_idx on public.products (store_heading_id) where store_heading_id is not null;

-- Encabezados de la tienda de una empresa (para administrar)
create or replace function public.store_headings_admin(p_company uuid)
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $function$
begin
  if not exists (select 1 from companies where id = p_company and org_id = (select org_id from profiles where id = auth.uid())) then raise exception 'PERM_DENIED'; end if;
  return jsonb_build_object(
    'can', store_perm('store.publish', p_company),
    'headings', (select coalesce(jsonb_agg(jsonb_build_object('id', h.id, 'level', h.level, 'text', h.text) order by h.position, h.created_at), '[]'::jsonb)
                   from store_headings h where h.company_id = p_company and h.deleted_at is null),
    'products', (select coalesce(jsonb_object_agg(p.id, p.store_heading_id), '{}'::jsonb)
                   from products p where p.company_id = p_company and p.store_heading_id is not null and p.deleted_at is null));
end $function$;

-- Crear o cambiar un encabezado (al crear va al final)
create or replace function public.save_store_heading(p_company uuid, p_id uuid, p_level int, p_text text)
 returns uuid language plpgsql security definer set search_path to 'public'
as $function$
declare v_id uuid; v_org uuid;
begin
  if not store_perm('store.publish', p_company) then raise exception 'PERM_DENIED'; end if;
  if coalesce(trim(p_text), '') = '' or length(trim(p_text)) > 80 then raise exception 'HEADING_INVALID'; end if;
  if p_level not in (1, 2) then raise exception 'HEADING_INVALID'; end if;
  select org_id into v_org from companies where id = p_company;
  if p_id is null then
    if (select count(*) from store_headings where company_id = p_company and deleted_at is null) >= 60 then raise exception 'HEADING_LIMIT'; end if;
    insert into store_headings (org_id, company_id, level, text, position)
    values (v_org, p_company, p_level, trim(p_text),
            coalesce((select max(position) + 1 from store_headings where company_id = p_company and deleted_at is null), 0))
    returning id into v_id;
  else
    update store_headings set level = p_level, text = trim(p_text) where id = p_id and company_id = p_company and deleted_at is null
    returning id into v_id;
    if v_id is null then raise exception 'HEADING_INVALID'; end if;
  end if;
  return v_id;
end $function$;

-- Subir o bajar un encabezado
create or replace function public.move_store_heading(p_id uuid, p_dir int)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare h store_headings%rowtype; o store_headings%rowtype;
begin
  select * into h from store_headings where id = p_id and deleted_at is null;
  if not found or not store_perm('store.publish', h.company_id) then raise exception 'PERM_DENIED'; end if;
  -- ordena posiciones seguidas antes de mover
  update store_headings s set position = x.rn from (
    select id, row_number() over (order by position, created_at) - 1 as rn from store_headings where company_id = h.company_id and deleted_at is null) x
   where s.id = x.id;
  select * into h from store_headings where id = p_id;
  select * into o from store_headings where company_id = h.company_id and deleted_at is null
     and position = h.position + case when p_dir < 0 then -1 else 1 end;
  if not found then return; end if;
  update store_headings set position = o.position where id = h.id;
  update store_headings set position = h.position where id = o.id;
end $function$;

-- Quitar un encabezado: sus productos quedan sin encabezado (siguen en la tienda)
create or replace function public.remove_store_heading(p_id uuid)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare h store_headings%rowtype;
begin
  select * into h from store_headings where id = p_id and deleted_at is null;
  if not found or not store_perm('store.publish', h.company_id) then raise exception 'PERM_DENIED'; end if;
  update products set store_heading_id = null where store_heading_id = h.id;
  update store_headings set deleted_at = now() where id = h.id;
end $function$;

-- Poner un producto debajo de un encabezado (o ninguno)
create or replace function public.set_product_heading(p_product uuid, p_heading uuid)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare v_company uuid;
begin
  select company_id into v_company from products where id = p_product and deleted_at is null;
  if v_company is null or not store_perm('store.publish', v_company) then raise exception 'PERM_DENIED'; end if;
  if p_heading is not null and not exists (select 1 from store_headings where id = p_heading and company_id = v_company and deleted_at is null) then
    raise exception 'HEADING_INVALID';
  end if;
  update products set store_heading_id = p_heading where id = p_product;
end $function$;

-- La tienda y el menú QR entregan los encabezados y en cuál va cada producto
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.public_store(text)'::regprocedure);
  n := replace(d, $x$'left', portions_left(p.id, s.branch_id),$x$, $x$'left', portions_left(p.id, s.branch_id), 'heading', p.store_heading_id,$x$);
  assert n <> d, 'tienda: producto';
  d := n;
  n := replace(d, $x$    'products', (select coalesce(jsonb_agg(jsonb_build_object($x$, $x$    'headings', (select coalesce(jsonb_agg(jsonb_build_object('id', h.id, 'level', h.level, 'text', h.text) order by h.position, h.created_at), '[]'::jsonb)
                   from store_headings h where h.company_id = s.company_id and h.deleted_at is null),
    'products', (select coalesce(jsonb_agg(jsonb_build_object($x$);
  assert n <> d, 'tienda: encabezados';
  execute n;

  d := pg_get_functiondef('public.public_table_menu(text)'::regprocedure);
  n := replace(d, $x$'left', portions_left(p.id, t.branch_id),$x$, $x$'left', portions_left(p.id, t.branch_id), 'heading', p.store_heading_id,$x$);
  assert n <> d, 'qr: producto';
  d := n;
  n := replace(d, $x$    'products', (select coalesce(jsonb_agg(jsonb_build_object($x$, $x$    'headings', (select coalesce(jsonb_agg(jsonb_build_object('id', h.id, 'level', h.level, 'text', h.text) order by h.position, h.created_at), '[]'::jsonb)
                   from store_headings h where h.company_id = t.company_id and h.deleted_at is null),
    'products', (select coalesce(jsonb_agg(jsonb_build_object($x$);
  assert n <> d, 'qr: encabezados';
  execute n;
end $mig$;

revoke all on function public.store_headings_admin(uuid) from public, anon;
revoke all on function public.save_store_heading(uuid, uuid, int, text) from public, anon;
revoke all on function public.move_store_heading(uuid, int) from public, anon;
revoke all on function public.remove_store_heading(uuid) from public, anon;
revoke all on function public.set_product_heading(uuid, uuid) from public, anon;
grant execute on function public.store_headings_admin(uuid) to authenticated;
grant execute on function public.save_store_heading(uuid, uuid, int, text) to authenticated;
grant execute on function public.move_store_heading(uuid, int) to authenticated;
grant execute on function public.remove_store_heading(uuid) to authenticated;
grant execute on function public.set_product_heading(uuid, uuid) to authenticated;
