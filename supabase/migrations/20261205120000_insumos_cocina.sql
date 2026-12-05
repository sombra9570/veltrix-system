-- Restaurante: Insumos (lo que se usa para preparar los platos).
-- El administrador los ve en el menú "Insumos" (antes Inventario, en restaurantes).
-- El rol Cocina los ve si el administrador se lo permite, con un permiso por acción:
--   supplies.view     ver los insumos y su stock (por defecto encendido)
--   supplies.create   agregar un insumo nuevo
--   supplies.receive  registrar el ingreso de un insumo (compra o reposición)
--   supplies.waste    registrar una merma (se botó, se venció, se dañó)

do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.perm_catalog()'::regprocedure);
  n := replace(d, $x$'tables.release']$x$, $x$'tables.release', 'supplies.view', 'supplies.create', 'supplies.receive', 'supplies.waste']$x$);
  assert n <> d, 'catálogo';
  execute n;

  d := pg_get_functiondef('public.role_offered_keys_base(text)'::regprocedure);
  n := replace(d, $x$when 'kitchen' then array['products.see_code','kitchen.sold_out']$x$,
                  $x$when 'kitchen' then array['products.see_code','kitchen.sold_out','supplies.view','supplies.create','supplies.receive','supplies.waste']$x$);
  assert n <> d, 'ofrecidos';
  execute n;

  d := pg_get_functiondef('public.role_default_keys(text)'::regprocedure);
  n := replace(d, $x$when 'kitchen' then array['products.see_code','kitchen.sold_out']$x$,
                  $x$when 'kitchen' then array['products.see_code','kitchen.sold_out','supplies.view']$x$);
  assert n <> d, 'por defecto';
  execute n;
end $mig$;

-- Quién entra a Insumos en una sucursal: administración, bodega o cocina (y luego cada acción pide su permiso)
create or replace function public.can_supplies(p_branch uuid)
 returns boolean language sql stable security definer set search_path to 'public'
as $$ select is_branch_manager(p_branch) or has_branch_role(p_branch, '{storekeeper,kitchen}'); $$;

create or replace function public.supplies_list(p_branch uuid)
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $function$
declare b branches%rowtype; v_wh uuid; v_cost boolean;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_supplies(b.id) or not has_perm('supplies.view', b.id) then raise exception 'PERM_DENIED'; end if;
  v_wh := default_warehouse(b.id);
  v_cost := has_perm('inv.see_cost', b.id);
  return jsonb_build_object(
    'currency', (select base_currency from companies where id = b.company_id),
    'can', jsonb_build_object('create', has_perm('supplies.create', b.id), 'receive', has_perm('supplies.receive', b.id),
                              'waste', has_perm('supplies.waste', b.id), 'cost', v_cost),
    'items', (select coalesce(jsonb_agg(jsonb_build_object(
                 'id', p.id, 'name', p.name, 'unit', p.unit, 'min', p.min_stock,
                 'cost', case when v_cost then p.cost end,
                 'qty', coalesce((select s.qty from stock_levels s where s.warehouse_id = v_wh and s.product_id = p.id), 0))
               order by p.name), '[]'::jsonb)
                from products p
               where p.company_id = b.company_id and p.deleted_at is null and p.is_active and p.product_type = 'ingredient'));
end $function$;

create or replace function public.supplies_create(p_branch uuid, p_name text, p_unit text, p_cost numeric, p_min numeric)
 returns uuid language plpgsql security definer set search_path to 'public'
as $function$
declare b branches%rowtype; c companies%rowtype; v_sku text; v_id uuid;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_supplies(b.id) or not has_perm('supplies.create', b.id) then raise exception 'PERM_DENIED'; end if;
  if not org_writable(b.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  select * into c from companies where id = b.company_id;
  if coalesce(trim(p_name), '') = '' then raise exception 'Indique el nombre'; end if;
  if coalesce(p_cost, 0) < 0 or coalesce(p_min, 0) < 0 then raise exception 'Cantidad inválida'; end if;
  if exists (select 1 from products where company_id = c.id and deleted_at is null and product_type = 'ingredient' and lower(name) = lower(trim(p_name))) then
    raise exception 'SUPPLY_EXISTS';
  end if;
  v_sku := 'I' || lpad((select count(*) + 1 from products where company_id = c.id)::text, 5, '0');
  while exists (select 1 from products where company_id = c.id and sku = v_sku) loop
    v_sku := 'I' || lpad((floor(random() * 99999) + 1)::int::text, 5, '0');
  end loop;
  insert into products (org_id, company_id, sku, name, unit_price, currency, tax_rate, product_type, track_stock, unit,
                        is_active, created_by, is_sellable, cost, min_stock)
  values (c.org_id, c.id, v_sku, trim(p_name), 0, c.base_currency, 0, 'ingredient', true,
          coalesce(nullif(trim(p_unit), ''), 'unid'), true, auth.uid(), false,
          case when has_perm('inv.see_cost', b.id) then coalesce(p_cost, 0) else 0 end, coalesce(p_min, 0))
  returning id into v_id;
  return v_id;
end $function$;

create or replace function public.supplies_receive(p_branch uuid, p_product uuid, p_qty numeric, p_cost numeric)
 returns numeric language plpgsql security definer set search_path to 'public'
as $function$
declare b branches%rowtype; v_wh uuid; v_onhand numeric; v_old numeric; v_cost numeric := coalesce(p_cost, 0);
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_supplies(b.id) or not has_perm('supplies.receive', b.id) then raise exception 'PERM_DENIED'; end if;
  if not org_writable(b.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if p_qty is null or p_qty <= 0 or v_cost < 0 then raise exception 'Cantidad inválida'; end if;
  if not exists (select 1 from products where id = p_product and company_id = b.company_id and deleted_at is null and product_type = 'ingredient') then
    raise exception 'Producto inválido';
  end if;
  if not has_perm('inv.see_cost', b.id) then v_cost := 0; end if;
  v_wh := ensure_default_warehouse(b.id);
  select coalesce(sum(sl.qty), 0) into v_onhand
    from stock_levels sl join warehouses w on w.id = sl.warehouse_id
   where sl.product_id = p_product and w.company_id = b.company_id and sl.qty > 0;
  select cost into v_old from products where id = p_product;
  update products
     set cost = case when v_cost > 0 then round((v_onhand * coalesce(v_old, 0) + p_qty * v_cost) / (v_onhand + p_qty), 4) else cost end,
         updated_at = now()
   where id = p_product;
  perform post_stock(b.id, v_wh, p_product, p_qty, 'purchase', case when v_cost > 0 then v_cost else coalesce(v_old, 0) end, 'manual_entry', null, 'Ingreso de insumo');
  return coalesce((select qty from stock_levels where warehouse_id = v_wh and product_id = p_product), 0);
end $function$;

create or replace function public.supplies_waste(p_branch uuid, p_product uuid, p_qty numeric, p_reason text)
 returns numeric language plpgsql security definer set search_path to 'public'
as $function$
declare b branches%rowtype; v_wh uuid; v_have numeric; v_cost numeric;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_supplies(b.id) or not has_perm('supplies.waste', b.id) then raise exception 'PERM_DENIED'; end if;
  if not org_writable(b.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if p_qty is null or p_qty <= 0 then raise exception 'Cantidad inválida'; end if;
  if coalesce(trim(p_reason), '') = '' then raise exception 'Indique el motivo de la salida'; end if;
  select cost into v_cost from products where id = p_product and company_id = b.company_id and deleted_at is null and product_type = 'ingredient';
  if not found then raise exception 'Producto inválido'; end if;
  v_wh := ensure_default_warehouse(b.id);
  v_have := coalesce((select qty from stock_levels where warehouse_id = v_wh and product_id = p_product), 0);
  if p_qty > v_have then raise exception 'No hay suficiente stock'; end if;
  perform post_stock(b.id, v_wh, p_product, -p_qty, 'adjustment', v_cost, 'stock_out', null, left('Merma: ' || trim(p_reason), 200));
  return v_have - p_qty;
end $function$;

-- Menú: Insumos aparece para quien tiene "ver insumos" en alguna de sus sucursales
create or replace function public.my_supplies_access()
 returns boolean language sql stable security definer set search_path to 'public'
as $$
  select exists (select 1 from memberships m where m.user_id = auth.uid() and m.is_active and m.deleted_at is null
                   and m.branch_id is not null and can_supplies(m.branch_id) and has_perm('supplies.view', m.branch_id));
$$;

-- Sucursales donde la persona puede ver insumos (para elegir cuál)
create or replace function public.my_supplies_branches()
 returns jsonb language sql stable security definer set search_path to 'public'
as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name) order by b.name), '[]'::jsonb)
    from branches b
   where b.deleted_at is null and b.org_id = (select org_id from profiles where id = auth.uid())
     and can_supplies(b.id) and has_perm('supplies.view', b.id);
$$;

revoke all on function public.can_supplies(uuid) from public, anon, authenticated;
revoke all on function public.supplies_list(uuid) from public, anon;
revoke all on function public.supplies_create(uuid, text, text, numeric, numeric) from public, anon;
revoke all on function public.supplies_receive(uuid, uuid, numeric, numeric) from public, anon;
revoke all on function public.supplies_waste(uuid, uuid, numeric, text) from public, anon;
revoke all on function public.my_supplies_access() from public, anon;
revoke all on function public.my_supplies_branches() from public, anon;
grant execute on function public.supplies_list(uuid) to authenticated;
grant execute on function public.supplies_create(uuid, text, text, numeric, numeric) to authenticated;
grant execute on function public.supplies_receive(uuid, uuid, numeric, numeric) to authenticated;
grant execute on function public.supplies_waste(uuid, uuid, numeric, text) to authenticated;
grant execute on function public.my_supplies_access() to authenticated;
grant execute on function public.my_supplies_branches() to authenticated;
