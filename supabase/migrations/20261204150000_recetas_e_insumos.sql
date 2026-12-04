-- Recetas e insumos (restaurante, comida rápida, cafetería, panadería)
-- Insumo = producto de tipo 'ingredient' (no se vende; se compra y se descuenta por receta).
-- Cada plato puede tener su receta: al venderse descuenta sus insumos (apply_order_stock ya lo hacía)
-- y muestra su costo y margen.

-- Productos: también los insumos, con su costo y el costo de su receta
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.products_admin(uuid)'::regprocedure);
  n := replace(d, $x$'type', p.product_type, 'track', p.track_stock, 'unit', p.unit, 'active', p.is_active,$x$,
                  $x$'type', p.product_type, 'track', p.track_stock, 'unit', p.unit, 'active', p.is_active,
               'cost', p.cost,
               'recipe_n', (select count(*) from recipes r where r.product_id = p.id),
               'recipe_cost', (select round(sum(r.qty * coalesce(i.cost, 0)), 2) from recipes r join products i on i.id = r.ingredient_id where r.product_id = p.id),$x$);
  n := replace(n, $x$p.product_type in ('good', 'service'))$x$, $x$p.product_type in ('good', 'service', 'ingredient'))$x$);
  assert n <> d, 'products_admin';
  execute n;
end $mig$;

-- Costo de un insumo o producto (lo que cuesta comprarlo)
create or replace function public.set_product_cost(p_product uuid, p_cost numeric)
 returns void language plpgsql security definer set search_path to 'public'
as $$
declare p products%rowtype;
begin
  select * into p from products where id = p_product and deleted_at is null;
  if not found or not can_manage_catalog(p.company_id) or not has_perm_company('products.edit', p.company_id) then raise exception 'PERM_DENIED'; end if;
  if p_cost is null or p_cost < 0 then raise exception 'Monto inválido'; end if;
  update products set cost = round(p_cost, 4) where id = p.id;
end $$;

-- Receta de un plato
create or replace function public.product_recipe(p_product uuid)
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $$
declare p products%rowtype;
begin
  select * into p from products where id = p_product and deleted_at is null;
  if not found or not can_manage_catalog(p.company_id) then raise exception 'PERM_DENIED'; end if;
  return jsonb_build_object('price', p.unit_price,
    'items', (select coalesce(jsonb_agg(jsonb_build_object('ingredient_id', i.id, 'name', i.name, 'unit', i.unit, 'qty', r.qty, 'cost', i.cost) order by i.name), '[]'::jsonb)
                from recipes r join products i on i.id = r.ingredient_id where r.product_id = p.id));
end $$;

create or replace function public.save_product_recipe(p_product uuid, p_items jsonb)
 returns void language plpgsql security definer set search_path to 'public'
as $$
declare p products%rowtype; it jsonb; v_ing uuid; v_qty numeric;
begin
  select * into p from products where id = p_product and deleted_at is null;
  if not found or not can_manage_catalog(p.company_id) or not has_perm_company('products.edit', p.company_id) then raise exception 'PERM_DENIED'; end if;
  if not org_writable(p.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) > 60 then raise exception 'RECIPE_INVALID'; end if;
  delete from recipes where product_id = p.id;
  for it in select * from jsonb_array_elements(p_items) loop
    v_ing := nullif(it->>'ingredient_id', '')::uuid;
    v_qty := (it->>'qty')::numeric;
    if v_ing is null or v_qty is null or v_qty <= 0 or v_qty > 100000 then raise exception 'RECIPE_INVALID'; end if;
    if v_ing = p.id or not exists (select 1 from products x where x.id = v_ing and x.company_id = p.company_id and x.deleted_at is null and x.track_stock) then
      raise exception 'RECIPE_INVALID';
    end if;
    insert into recipes (org_id, product_id, ingredient_id, qty) values (p.org_id, p.id, v_ing, v_qty)
    on conflict (product_id, ingredient_id) do update set qty = recipes.qty + excluded.qty;
  end loop;
end $$;

revoke all on function public.set_product_cost(uuid, numeric) from public, anon;
revoke all on function public.product_recipe(uuid) from public, anon;
revoke all on function public.save_product_recipe(uuid, jsonb) from public, anon;
grant execute on function public.set_product_cost(uuid, numeric) to authenticated;
grant execute on function public.product_recipe(uuid) to authenticated;
grant execute on function public.save_product_recipe(uuid, jsonb) to authenticated;

-- Crear y editar insumos desde Productos: siempre con control de stock y nunca a la venta
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.save_product(uuid,uuid,text,numeric,product_type,boolean,text,text,boolean)'::regprocedure);
  n := replace(d, $x$if p_type not in ('good', 'service') then$x$, $x$if p_type not in ('good', 'service', 'ingredient') then$x$);
  n := replace(n, $x$product_type, track_stock, unit, is_active, created_by)$x$, $x$product_type, track_stock, unit, is_active, created_by, is_sellable)$x$);
  n := replace(n, $x$p_type, p_type = 'good' and p_track, coalesce(nullif(trim(p_unit), ''), 'unid'), p_active, auth.uid())$x$,
                  $x$p_type, p_type = 'ingredient' or (p_type = 'good' and p_track), coalesce(nullif(trim(p_unit), ''), 'unid'), p_active, auth.uid(), p_type <> 'ingredient')$x$);
  n := replace(n, $x$track_stock = p_type = 'good' and p_track,$x$, $x$track_stock = p_type = 'ingredient' or (p_type = 'good' and p_track), is_sellable = p_type <> 'ingredient',$x$);
  assert n <> d, 'save_product';
  assert position('is_sellable = p_type' in n) > 0 and position('p_type <> ''ingredient'')' in n) > 0, 'save_product partes';
  execute n;
end $mig$;
