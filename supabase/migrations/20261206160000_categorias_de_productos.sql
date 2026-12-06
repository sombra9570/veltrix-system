-- Categorías de productos (se crean en Productos) para vender más rápido en el Punto de venta:
-- el punto de venta muestra los productos en cuadros con foto, nombre y precio, agrupados por categoría.
alter table public.product_categories add column if not exists position int not null default 0;

create or replace function public.product_categories_list(p_company uuid)
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $function$
begin
  if not exists (select 1 from companies c where c.id = p_company and (is_org_member(c.org_id) or is_platform_admin())) then raise exception 'PERM_DENIED'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name,
            'n', (select count(*) from products p where p.category_id = c.id and p.deleted_at is null and p.is_active)) order by c.position, c.name)
          from product_categories c where c.company_id = p_company and c.deleted_at is null), '[]'::jsonb);
end $function$;

create or replace function public.save_product_category(p_company uuid, p_id uuid, p_name text)
 returns uuid language plpgsql security definer set search_path to 'public'
as $function$
declare v_org uuid; v_id uuid; v_name text := left(trim(coalesce(p_name, '')), 40);
begin
  select org_id into v_org from companies where id = p_company and deleted_at is null;
  if v_org is null or not can_manage_catalog(p_company) or not (has_perm_company('products.create', p_company) or has_perm_company('products.edit', p_company)) then raise exception 'PERM_DENIED'; end if;
  if not org_writable(v_org) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if v_name = '' then raise exception 'Indique el nombre'; end if;
  if exists (select 1 from product_categories where company_id = p_company and deleted_at is null and lower(name) = lower(v_name) and id is distinct from p_id) then
    raise exception 'CATEGORY_EXISTS';
  end if;
  if p_id is null then
    if (select count(*) from product_categories where company_id = p_company and deleted_at is null) >= 60 then raise exception 'CATEGORY_LIMIT'; end if;
    insert into product_categories (org_id, company_id, name, position)
    values (v_org, p_company, v_name, coalesce((select max(position) + 1 from product_categories where company_id = p_company and deleted_at is null), 0))
    returning id into v_id;
  else
    update product_categories set name = v_name where id = p_id and company_id = p_company and deleted_at is null returning id into v_id;
    if v_id is null then raise exception 'Categoría inexistente'; end if;
  end if;
  return v_id;
end $function$;

create or replace function public.delete_product_category(p_id uuid)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare c product_categories%rowtype;
begin
  select * into c from product_categories where id = p_id and deleted_at is null;
  if not found or not can_manage_catalog(c.company_id) or not has_perm_company('products.edit', c.company_id) then raise exception 'PERM_DENIED'; end if;
  update products set category_id = null where category_id = c.id;
  update product_categories set deleted_at = now() where id = c.id;
end $function$;

create or replace function public.move_product_category(p_id uuid, p_dir int)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare c product_categories%rowtype; o product_categories%rowtype;
begin
  select * into c from product_categories where id = p_id and deleted_at is null;
  if not found or not can_manage_catalog(c.company_id) or not has_perm_company('products.edit', c.company_id) then raise exception 'PERM_DENIED'; end if;
  -- Ordena primero (posiciones seguidas) y luego intercambia con la vecina
  update product_categories x set position = r.rn from (
    select id, row_number() over (order by position, name) - 1 rn from product_categories where company_id = c.company_id and deleted_at is null) r
   where x.id = r.id;
  select * into c from product_categories where id = p_id;
  select * into o from product_categories where company_id = c.company_id and deleted_at is null and position = c.position + sign(p_dir)::int;
  if found then
    update product_categories set position = c.position where id = o.id;
    update product_categories set position = o.position where id = c.id;
  end if;
end $function$;

create or replace function public.set_product_category(p_product uuid, p_category uuid)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare p products%rowtype;
begin
  select * into p from products where id = p_product and deleted_at is null;
  if not found or not can_manage_catalog(p.company_id) or not has_perm_company('products.edit', p.company_id) then raise exception 'PERM_DENIED'; end if;
  if p_category is not null and not exists (select 1 from product_categories where id = p_category and company_id = p.company_id and deleted_at is null) then
    raise exception 'Categoría inexistente';
  end if;
  update products set category_id = p_category where id = p.id;
end $function$;

revoke all on function public.product_categories_list(uuid) from public, anon;
revoke all on function public.save_product_category(uuid, uuid, text) from public, anon;
revoke all on function public.delete_product_category(uuid) from public, anon;
revoke all on function public.move_product_category(uuid, int) from public, anon;
revoke all on function public.set_product_category(uuid, uuid) from public, anon;
grant execute on function public.product_categories_list(uuid), public.save_product_category(uuid, uuid, text), public.delete_product_category(uuid),
  public.move_product_category(uuid, int), public.set_product_category(uuid, uuid) to authenticated;

do $mig$
declare d text; n text;
begin
  -- Productos: categoría y foto de cada producto
  d := pg_get_functiondef('public.products_admin(uuid)'::regprocedure);
  n := replace(d, $x$'cost', p.cost,$x$, $x$'cost', p.cost, 'category', p.category_id, 'photo', p.photo_path,$x$);
  assert n <> d, 'productos'; execute n;
  -- Punto de venta: categoría y foto (el orden de las categorías viene aparte)
  d := pg_get_functiondef('public.pos_catalog(uuid)'::regprocedure);
  n := replace(d, $x$'station', p.kitchen_station,$x$, $x$'station', p.kitchen_station, 'category', p.category_id, 'photo', p.photo_path,$x$);
  assert n <> d, 'punto de venta'; execute n;
end $mig$;

-- Punto de venta: las categorías en su orden (para cualquiera que pueda vender en la sucursal)
create or replace function public.pos_categories(p_branch uuid)
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $function$
begin
  if not can_sell(p_branch) then raise exception 'Sin permiso para vender en esta sucursal'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name) order by c.position, c.name)
          from product_categories c join branches b on b.company_id = c.company_id
         where b.id = p_branch and c.deleted_at is null), '[]'::jsonb);
end $function$;
revoke all on function public.pos_categories(uuid) from public, anon;
grant execute on function public.pos_categories(uuid) to authenticated;
