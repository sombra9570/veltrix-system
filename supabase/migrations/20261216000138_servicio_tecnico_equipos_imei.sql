-- Servicio técnico, fase 2, punto 3 (aprobado por el usuario, 15 dic):
-- inventario por IMEI de los celulares (y equipos) que se venden, con garantía de venta.
-- Solo el perfil 'devices' (servicio técnico): el taller mecánico y los demás rubros siguen igual.
--   * products.serialized: el producto se controla unidad por unidad (cada equipo con su IMEI o serie).
--     products.warranty_days: garantía de venta en días (0 = sin garantía).
--   * stock_units: cada equipo, con su IMEI / serie, almacén, costo y si está en inventario o vendido.
--     sale_units: en qué venta salió cada equipo y hasta cuándo tiene garantía (returned_at si la venta se anuló).
--   * Regla única del inventario (_units_match, al confirmar la transacción): en un producto controlado por IMEI,
--     el stock del almacén es SIEMPRE igual a la cantidad de equipos en inventario. Ningún movimiento suelto
--     (compra, ajuste, traspaso, orden de trabajo) puede descuadrarlo: falla con UNITS_REQUIRED.
--   * create_sale: un producto con IMEI se vende eligiendo sus equipos (items[].units); _units_sell los marca vendidos,
--     anota su garantía y agrega el IMEI a la descripción (sale en el recibo y en el detalle de la venta).
--   * apply_order_stock: si la venta se anula o se devuelve, sus equipos vuelven al inventario.
--   * units_product_setup / units_receive / units_list: la pestaña "Equipos" del servicio técnico.
--   * pos_catalog: lista los equipos disponibles de cada producto con IMEI. sale_detail y receipt_data: garantía por ítem.
--   * wo_identifier_check: al recibir un equipo, avisa si se vendió aquí y si su garantía de venta sigue vigente.
-- Permisos nuevos, uno por acción: workshop.units_view, workshop.units_receive, workshop.units_setup.

-- ---------- Producto controlado por IMEI y su garantía de venta ----------
alter table public.products
  add column if not exists serialized boolean not null default false,
  add column if not exists warranty_days integer not null default 0;
alter table public.products drop constraint if exists products_warranty_days_check;
alter table public.products add constraint products_warranty_days_check check (warranty_days between 0 and 3650);

-- ---------- Equipos (cada unidad con su IMEI / serie) ----------
create table if not exists public.stock_units (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id),
  company_id uuid not null references public.companies(id),
  branch_id uuid not null references public.branches(id),
  warehouse_id uuid not null references public.warehouses(id),
  product_id uuid not null references public.products(id),
  identifier text not null,
  status text not null default 'in_stock' check (status in ('in_stock', 'sold')),
  cost numeric(14,2) not null default 0 check (cost >= 0),
  received_at timestamptz not null default now(),
  received_by uuid references public.profiles(id),
  updated_at timestamptz not null default now()
);
-- Un IMEI / serie es un solo equipo en toda la empresa
create unique index if not exists stock_units_identifier on public.stock_units (company_id, identifier);
create index if not exists stock_units_in_stock on public.stock_units (warehouse_id, product_id) where status = 'in_stock';
create index if not exists stock_units_branch on public.stock_units (branch_id, received_at desc);

create table if not exists public.sale_units (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id),
  unit_id uuid not null references public.stock_units(id),
  order_id uuid not null references public.orders(id),
  order_item_id uuid not null references public.order_items(id),
  sold_at timestamptz not null default now(),
  warranty_until date,
  returned_at timestamptz
);
create index if not exists sale_units_unit on public.sale_units (unit_id, sold_at desc);
create index if not exists sale_units_order on public.sale_units (order_id);
create index if not exists sale_units_item on public.sale_units (order_item_id);

-- Solo se leen y escriben por las funciones de abajo
alter table public.stock_units enable row level security;
alter table public.sale_units enable row level security;
revoke all on public.stock_units, public.sale_units from anon, authenticated;

drop trigger if exists cuenta_solo_lectura on public.stock_units;
create trigger cuenta_solo_lectura after insert or update or delete on public.stock_units for each row execute function public.org_solo_lectura();
drop trigger if exists cuenta_solo_lectura on public.sale_units;
create trigger cuenta_solo_lectura after insert or update or delete on public.sale_units for each row execute function public.org_solo_lectura();
drop trigger if exists stock_units_audit on public.stock_units;
create trigger stock_units_audit after insert or update or delete on public.stock_units for each row execute function public.audit_row();

-- ---------- Regla única: stock del almacén = equipos en inventario ----------
create or replace function public._units_match()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_level numeric; v_units integer; v_name text;
begin
  select name into v_name from products where id = new.product_id and serialized;
  if v_name is null then return null; end if;
  select coalesce(sum(qty), 0) into v_level from stock_levels where warehouse_id = new.warehouse_id and product_id = new.product_id;
  select count(*) into v_units from stock_units where warehouse_id = new.warehouse_id and product_id = new.product_id and status = 'in_stock';
  if v_level <> v_units then raise exception 'UNITS_REQUIRED:%', v_name; end if;
  return null;
end $$;
revoke all on function public._units_match() from public, anon, authenticated;
drop trigger if exists stock_movements_units on public.stock_movements;
create constraint trigger stock_movements_units after insert on public.stock_movements
  deferrable initially deferred for each row execute function public._units_match();

-- Garantía de venta de un renglón vendido (la usan el detalle de la venta y el recibo)
create or replace function public._item_warranty(p_item uuid)
returns date language sql stable security definer set search_path = public as $$
  select max(warranty_until) from sale_units where order_item_id = p_item and returned_at is null;
$$;
revoke all on function public._item_warranty(uuid) from public, anon, authenticated;

-- IMEI o serie, como se escribe en la venta y el recibo
create or replace function public._unit_label(p_identifier text)
returns text language sql immutable set search_path = public as $$
  select case when _imei_valid(p_identifier) then 'IMEI ' else 'S/N ' end || p_identifier;
$$;
revoke all on function public._unit_label(text) from public, anon, authenticated;

-- ---------- Vender los equipos de un renglón ----------
create or replace function public._units_sell(p_item uuid, p_units jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare it order_items%rowtype; o orders%rowtype; pr products%rowtype; v_ids uuid[]; v_wh uuid; v_n integer; v_label text; v_until date;
begin
  select * into it from order_items where id = p_item;
  select * into pr from products where id = it.product_id;
  if not coalesce(pr.serialized, false) then
    if jsonb_typeof(p_units) = 'array' and jsonb_array_length(p_units) > 0 then raise exception 'UNITS_NOT_SERIAL'; end if;
    return;
  end if;
  if jsonb_typeof(p_units) is distinct from 'array' then raise exception 'SALE_UNITS:%', pr.name; end if;
  select array_agg(distinct x::uuid) into v_ids from jsonb_array_elements_text(p_units) x;
  if coalesce(cardinality(v_ids), 0) <> it.qty then raise exception 'SALE_UNITS:%', pr.name; end if;
  select * into o from orders where id = it.order_id;
  v_wh := coalesce(o.warehouse_id, default_warehouse(o.branch_id));
  perform 1 from stock_units where id = any(v_ids) order by id for update;
  select count(*), string_agg(_unit_label(identifier), ', ' order by identifier) into v_n, v_label
    from stock_units where id = any(v_ids) and product_id = pr.id and warehouse_id = v_wh and status = 'in_stock';
  if v_n <> cardinality(v_ids) then raise exception 'UNIT_NOT_AVAILABLE'; end if;
  v_until := case when pr.warranty_days > 0 then branch_today(o.branch_id) + pr.warranty_days end;
  update stock_units set status = 'sold', updated_at = now() where id = any(v_ids);
  insert into sale_units (org_id, unit_id, order_id, order_item_id, warranty_until)
  select o.org_id, u, o.id, it.id, v_until from unnest(v_ids) u;
  update order_items set description = left(description || ' · ' || v_label, 1000) where id = it.id;
end $$;
revoke all on function public._units_sell(uuid, jsonb) from public, anon, authenticated;

-- ---------- create_sale: igual que antes + los equipos del renglón (_units_sell) ----------
CREATE OR REPLACE FUNCTION public.create_sale(p_branch uuid, p_items jsonb, p_notes text, p_discount numeric DEFAULT 0, p_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_customer uuid DEFAULT NULL::uuid, p_type order_type DEFAULT 'counter'::order_type)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare b branches%rowtype; v_cur char(3); v_order uuid; v_customer uuid; it jsonb; pr products%rowtype; v_qty numeric;
  v_pct numeric := coalesce(p_discount, 0); v_cap numeric; v_full numeric := 0; v_net numeric := 0; v_price numeric;
  v_opt jsonb; v_base numeric; v_item uuid;
  -- Desde cuándo un precio cuenta como visto: una semana antes de la venta
  v_since timestamptz := least(coalesce(p_at, now()), now()) - interval '7 days';
  v_unit numeric; v_delta numeric; v_seen numeric; v_lo numeric; v_hi numeric;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found then raise exception 'Sucursal inexistente'; end if;
  if not can_sell(b.id) then raise exception 'Sin permiso para vender en esta sucursal'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'El pedido no tiene ítems'; end if;
  if jsonb_array_length(p_items) > 200 then raise exception 'Demasiados ítems en un solo pedido'; end if;
  if v_pct < 0 or v_pct >= 100 then raise exception 'Descuento inválido'; end if;
  if v_pct > 0 then
    v_cap := my_limit('discount_pct', b.id);
    if v_cap is not null and v_pct > v_cap then raise exception 'DISCOUNT_OVER_LIMIT:%', v_cap; end if;
  end if;
  select base_currency into v_cur from companies where id = b.company_id;
  -- Cliente elegido en caja (de la empresa); sin cliente, Consumidor final
  if p_customer is not null then
    select id into v_customer from customers
     where id = p_customer and company_id = b.company_id and (not is_walk_in or branch_id = b.id) and deleted_at is null;
    if v_customer is null then raise exception 'Cliente inexistente'; end if;
  end if;
  -- Preventa o venta en el momento: según los permisos de quien vende
  perform check_sale_type(b.id, coalesce(p_type, 'counter'), v_customer);
  if v_customer is null then v_customer := walk_in_customer(b.id); end if;
  perform ensure_default_warehouse(b.id);
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, notes)
  values (b.id, v_customer, auth.uid(), 'cash', v_cur, coalesce(p_type, 'counter'),
          nullif(concat_ws(' · ', nullif(trim(coalesce(p_notes, '')), ''), case when v_pct > 0 then 'Descuento ' || v_pct || '%' end), ''))
  returning id into v_order;
  for it in select * from jsonb_array_elements(p_items) loop
    v_qty := (it->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 or v_qty > 100000 then raise exception 'Cantidad inválida'; end if;
    select * into pr from products where id = (it->>'product_id')::uuid and company_id = b.company_id and is_active and is_sellable and deleted_at is null;
    if not found then raise exception 'Producto no disponible'; end if;
    v_opt := item_options_check(pr.id, it->'options');
    -- Precio del producto: el que vio el cajero, si fue real; si no, el actual
    v_unit := pr.unit_price;
    if jsonb_typeof(it->'price') = 'number' then
      v_seen := (it->>'price')::numeric;
      if v_seen = any(price_seen_values(pr.org_id, 'products', pr.id, 'unit_price', pr.unit_price, v_since)) then v_unit := v_seen; end if;
    end if;
    -- Opciones: lo que sumaron al verlas, si está entre lo mínimo y lo máximo que pudieron sumar; si no, lo actual
    v_delta := (v_opt->>'delta')::numeric;
    if jsonb_typeof(it->'delta') = 'number' and jsonb_array_length(v_opt->'ids') > 0 then
      v_seen := (it->>'delta')::numeric;
      select coalesce(sum((select min(x) from unnest(s.vals) x)), 0), coalesce(sum((select max(x) from unnest(s.vals) x)), 0)
        into v_lo, v_hi
        from (select price_seen_values(mo.org_id, 'modifier_options', mo.id, 'price_delta', mo.price_delta, v_since) vals
                from modifier_options mo where mo.id in (select x::uuid from jsonb_array_elements_text(v_opt->'ids') x)) s;
      if v_seen between v_lo and v_hi then v_delta := v_seen; end if;
    end if;
    v_base := v_unit + v_delta;
    v_price := round(v_base * (1 - v_pct / 100), 2);
    v_full := v_full + v_qty * v_base; v_net := v_net + v_qty * v_price;
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate)
    values (b.org_id, v_order, pr.id, pr.name || coalesce(' · ' || (v_opt->>'label'), ''), v_qty, v_price, pr.tax_rate)
    returning id into v_item;
    insert into order_item_modifiers (org_id, order_item_id, option_id, name, price_delta)
    select b.org_id, v_item, mo.id, mo.name, mo.price_delta from modifier_options mo
     where mo.id in (select x::uuid from jsonb_array_elements_text(v_opt->'ids') x);
    -- Producto controlado por IMEI: los equipos elegidos salen vendidos, con su garantía
    perform _units_sell(v_item, it->'units');
  end loop;
  update orders set status = 'confirmed' where id = v_order;
  if v_pct > 0 then
    insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
    values (b.org_id, b.id, 'orders', v_order, 'sale_discount', auth.uid(),
            jsonb_build_object('pct', v_pct, 'amount', round(v_full - v_net, 2)));
  end if;
  return v_order;
end $function$;

-- ---------- apply_order_stock: igual que antes + los equipos de una venta anulada vuelven al inventario ----------
CREATE OR REPLACE FUNCTION public.apply_order_stock(p_order uuid, p_branch uuid, p_warehouse uuid, p_type text, p_sign integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_wh uuid := coalesce(p_warehouse, default_warehouse(p_branch)); it record; rc record;
        v_type stock_movement_type;
begin
  v_type := case when p_sign < 0 then 'sale_return'
                 when p_type = 'work_order' then 'work_order' else 'sale' end;
  -- Venta anulada o devuelta: sus equipos (IMEI) vuelven al inventario
  if p_sign < 0 then
    update stock_units u set status = 'in_stock', updated_at = now()
      from sale_units s where s.unit_id = u.id and s.order_id = p_order and s.returned_at is null and u.status = 'sold';
    update sale_units set returned_at = now() where order_id = p_order and returned_at is null;
  end if;
  for it in
    select oi.product_id, oi.qty, p.track_stock, p.cost
      from order_items oi join products p on p.id = oi.product_id
     where oi.order_id = p_order and oi.kitchen_status is distinct from 'cancelled'
  loop
    if it.track_stock then
      if v_wh is null then raise exception 'La sucursal no tiene almacén por defecto'; end if;
      perform post_stock(p_branch, v_wh, it.product_id, -it.qty * p_sign, v_type, it.cost, 'orders', p_order);
    end if;
    for rc in
      select r.ingredient_id, r.qty, p2.track_stock, p2.cost
        from recipes r join products p2 on p2.id = r.ingredient_id
       where r.product_id = it.product_id
    loop
      if rc.track_stock then
        if v_wh is null then raise exception 'La sucursal no tiene almacén por defecto'; end if;
        perform post_stock(p_branch, v_wh, rc.ingredient_id, -it.qty * rc.qty * p_sign,
                           case when p_sign < 0 then 'sale_return' else 'recipe_consumption' end::stock_movement_type,
                           rc.cost, 'orders', p_order);
      end if;
    end loop;
  end loop;
end $function$;

-- ---------- Permisos (uno por acción) ----------
CREATE OR REPLACE FUNCTION public.workshop_perm_keys()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select array['workshop.create', 'workshop.assign', 'workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor',
    'workshop.price', 'workshop.remove_line', 'workshop.quote', 'workshop.progress', 'workshop.view_all', 'workshop.invoice',
    'workshop.deliver', 'workshop.deliver_unpaid', 'workshop.cancel', 'workshop.advance', 'workshop.parts_order',
    'workshop.warranty', 'workshop.appointments', 'workshop.reminders', 'workshop.reports',
    'workshop.parts_receive', 'workshop.packages', 'workshop.invoice_credit', 'workshop.pay_commission',
    'workshop.diag_fee', 'workshop.decline', 'workshop.tests', 'workshop.owner_change',
    'workshop.units_view', 'workshop.units_receive', 'workshop.units_setup'];
$function$;

CREATE OR REPLACE FUNCTION public.workshop_perm_default(p_role text, p_key text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
    when p_role in ('supervisor', 'manager') then true
    when p_role = 'reception' then p_key in ('workshop.create', 'workshop.assign', 'workshop.diagnose', 'workshop.add_parts',
      'workshop.add_labor', 'workshop.quote', 'workshop.progress', 'workshop.view_all', 'workshop.remove_line',
      'workshop.invoice', 'workshop.deliver', 'workshop.parts_order', 'workshop.warranty',
      'workshop.appointments', 'workshop.reminders', 'workshop.diag_fee', 'workshop.decline', 'workshop.tests',
      'workshop.owner_change', 'workshop.units_view')
    when p_role = 'technician' then p_key in ('workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor', 'workshop.progress', 'workshop.tests')
    when p_role = 'cashier' then p_key in ('workshop.invoice', 'workshop.deliver', 'workshop.advance', 'workshop.units_view')
    when p_role = 'storekeeper' then p_key in ('workshop.parts_order', 'workshop.parts_receive', 'workshop.units_view', 'workshop.units_receive')
    else false end;
$function$;

CREATE OR REPLACE FUNCTION public.workshop_offered_keys(p_role text)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
    when p_role in ('supervisor', 'manager') then workshop_perm_keys()
    when p_role = 'reception' then array_remove(array_remove(workshop_perm_keys(), 'workshop.advance'), 'workshop.pay_commission')
    when p_role = 'technician' then array['workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor', 'workshop.progress',
      'workshop.view_all', 'workshop.remove_line', 'workshop.parts_order', 'workshop.tests']
    when p_role = 'cashier' then array['workshop.invoice', 'workshop.deliver', 'workshop.deliver_unpaid', 'workshop.advance', 'workshop.invoice_credit',
      'workshop.units_view']
    when p_role = 'storekeeper' then array['workshop.parts_order', 'workshop.parts_receive', 'workshop.units_view', 'workshop.units_receive']
    else '{}'::text[] end;
$function$;

-- Sucursal del servicio técnico con el permiso pedido (regla común de las funciones de equipos)
create or replace function public._units_branch(p_branch uuid, p_perm text)
returns branches language plpgsql stable security definer set search_path = public as $$
declare b branches%rowtype;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_work_shop(b.id) then raise exception 'Sin permiso'; end if;
  if _workshop_profile(b.company_id) <> 'devices' then raise exception 'UNITS_PROFILE'; end if;
  if not has_perm(p_perm, b.id) then raise exception 'PERM_DENIED'; end if;
  return b;
end $$;
revoke all on function public._units_branch(uuid, text) from public, anon, authenticated;

-- ---------- Marcar un producto como equipo con IMEI y fijar su garantía de venta ----------
create or replace function public.units_product_setup(p_branch uuid, p_product uuid, p_serialized boolean, p_warranty_days integer)
returns void language plpgsql security definer set search_path = public as $$
declare b branches%rowtype; pr products%rowtype;
begin
  b := _units_branch(p_branch, 'workshop.units_setup');
  select * into pr from products where id = p_product and company_id = b.company_id and deleted_at is null for update;
  if not found then raise exception 'Producto no disponible'; end if;
  if p_warranty_days is null or p_warranty_days < 0 or p_warranty_days > 3650 then raise exception 'UNITS_WARRANTY'; end if;
  if coalesce(p_serialized, false) and not pr.serialized then
    if pr.product_type <> 'good' then raise exception 'UNITS_GOOD'; end if;
    -- Lo que ya hay en stock no tiene IMEI: primero se deja en cero
    if exists (select 1 from stock_levels where product_id = pr.id and qty <> 0) then raise exception 'UNITS_HAS_STOCK'; end if;
  elsif not coalesce(p_serialized, false) and pr.serialized then
    if exists (select 1 from stock_units where product_id = pr.id and status = 'in_stock') then raise exception 'UNITS_IN_STOCK'; end if;
  end if;
  update products set serialized = coalesce(p_serialized, false), warranty_days = p_warranty_days,
         track_stock = track_stock or coalesce(p_serialized, false)
   where id = pr.id;
end $$;
revoke all on function public.units_product_setup(uuid, uuid, boolean, integer) from public, anon;
grant execute on function public.units_product_setup(uuid, uuid, boolean, integer) to authenticated;

-- ---------- Ingresar equipos al inventario, cada uno con su IMEI / serie ----------
create or replace function public.units_receive(p_branch uuid, p_product uuid, p_identifiers text[], p_cost numeric)
returns integer language plpgsql security definer set search_path = public as $$
declare b branches%rowtype; pr products%rowtype; v_wh uuid; x text; v text; v_list text[] := '{}'; v_cost numeric;
begin
  b := _units_branch(p_branch, 'workshop.units_receive');
  select * into pr from products where id = p_product and company_id = b.company_id and is_active and deleted_at is null;
  if not found then raise exception 'Producto no disponible'; end if;
  if not pr.serialized then raise exception 'UNITS_NOT_SERIAL'; end if;
  if coalesce(cardinality(p_identifiers), 0) = 0 or cardinality(p_identifiers) > 100 then raise exception 'UNITS_COUNT'; end if;
  v_cost := coalesce(p_cost, pr.cost, 0);
  if v_cost < 0 then raise exception 'Costo inválido'; end if;
  foreach x in array p_identifiers loop
    begin
      v := _wo_identifier(x, b.company_id, 'device');
    exception when raise_exception then
      if sqlerrm = 'WO_IMEI' then raise exception 'UNIT_IMEI:%', trim(x); end if;
      raise;
    end;
    if v is null then continue; end if;
    if v = any(v_list) then raise exception 'UNIT_DUP:%', v; end if;
    if exists (select 1 from stock_units where company_id = b.company_id and identifier = v) then raise exception 'UNIT_EXISTS:%', v; end if;
    v_list := v_list || v;
  end loop;
  if cardinality(v_list) = 0 then raise exception 'UNITS_COUNT'; end if;
  perform ensure_default_warehouse(b.id);
  v_wh := default_warehouse(b.id);
  insert into stock_units (org_id, company_id, branch_id, warehouse_id, product_id, identifier, cost, received_by)
  select b.org_id, b.company_id, b.id, v_wh, pr.id, u, v_cost, auth.uid() from unnest(v_list) u;
  perform post_stock(b.id, v_wh, pr.id, cardinality(v_list), 'purchase', v_cost, 'stock_units', null, 'Ingreso por IMEI');
  return cardinality(v_list);
end $$;
revoke all on function public.units_receive(uuid, uuid, text[], numeric) from public, anon;
grant execute on function public.units_receive(uuid, uuid, text[], numeric) to authenticated;

-- ---------- Pestaña Equipos: productos con IMEI y equipos (en inventario y vendidos, con su garantía) ----------
create or replace function public.units_list(p_branch uuid, p_search text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare b branches%rowtype; v_wh uuid; q text := nullif(trim(coalesce(p_search, '')), ''); v_cost boolean; v_today date;
begin
  b := _units_branch(p_branch, 'workshop.units_view');
  v_wh := default_warehouse(b.id);
  v_cost := is_branch_manager(b.id);
  v_today := branch_today(b.id);
  return jsonb_build_object(
    -- Productos de inventario de la empresa: los que ya son equipos con IMEI y los que se pueden marcar
    'products', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', p.id, 'name', p.name, 'price', p.unit_price, 'serialized', p.serialized, 'warranty_days', p.warranty_days,
        'stock', coalesce((select sum(qty) from stock_levels where product_id = p.id and warehouse_id = v_wh), 0))
        order by p.serialized desc, p.name), '[]'::jsonb)
      from products p where p.company_id = b.company_id and p.is_active and p.deleted_at is null and p.product_type = 'good'),
    'units', (select coalesce(jsonb_agg(x.j order by x.received_at desc), '[]'::jsonb) from (
      select u.received_at, jsonb_build_object(
          'id', u.id, 'identifier', u.identifier, 'imei', _imei_valid(u.identifier), 'status', u.status, 'product', p.name,
          'received_at', u.received_at, 'cost', case when v_cost then u.cost end,
          'sale', (select jsonb_build_object('at', s.sold_at, 'until', s.warranty_until,
                     'active', s.warranty_until is not null and s.warranty_until >= v_today,
                     'customer', (select case when c.is_walk_in then null else c.name end from orders o join customers c on c.id = o.customer_id where o.id = s.order_id),
                     'receipt_no', (select o.receipt_no from orders o where o.id = s.order_id))
                   from sale_units s where s.unit_id = u.id and s.returned_at is null order by s.sold_at desc limit 1)) j
        from stock_units u join products p on p.id = u.product_id
       where u.branch_id = b.id
         and (q is null or u.identifier ilike '%' || regexp_replace(upper(q), '[\s\-./]', '', 'g') || '%' or p.name ilike '%' || q || '%')
       order by u.received_at desc limit 200) x));
end $$;
revoke all on function public.units_list(uuid, text) from public, anon;
grant execute on function public.units_list(uuid, text) to authenticated;

-- ---------- pos_catalog: igual que antes + los equipos disponibles de cada producto con IMEI ----------
CREATE OR REPLACE FUNCTION public.pos_catalog(p_branch uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_company uuid; v_wh uuid;
begin
  if not can_sell(p_branch) then raise exception 'Sin permiso para vender en esta sucursal'; end if;
  select company_id into v_company from branches where id = p_branch;
  v_wh := default_warehouse(p_branch);
  return (
    select coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'sku', p.sku, 'name', p.name, 'price', p.unit_price, 'type', p.product_type,
             'unit', p.unit, 'sold_out', p.sold_out or coalesce(portions_left(p.id, p_branch), 1) <= 0, 'left', portions_left(p.id, p_branch), 'mods', product_mods_json(p.id), 'station', p.kitchen_station, 'category', p.category_id, 'photo', p.photo_path,
             'stock', case when p.track_stock
                           then coalesce((select qty from stock_levels where warehouse_id = v_wh and product_id = p.id), 0)
                      end,
             -- Equipo con IMEI: se vende eligiendo cuál (con su garantía de venta)
             'units', case when p.serialized then
                        (select coalesce(jsonb_agg(jsonb_build_object('id', u.id, 'identifier', u.identifier) order by u.received_at), '[]'::jsonb)
                           from stock_units u where u.warehouse_id = v_wh and u.product_id = p.id and u.status = 'in_stock')
                      end,
             'warranty_days', case when p.serialized then p.warranty_days end)
           order by p.name), '[]'::jsonb)
      from products p
     where p.company_id = v_company and p.is_active and p.is_sellable and p.deleted_at is null
       and p.product_type in ('good', 'service', 'combo'));
end $function$;

-- ---------- sale_detail y receipt_data: igual que antes + garantía de venta por ítem ----------
CREATE OR REPLACE FUNCTION public.sale_detail(p_order uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare o orders%rowtype; v_sku boolean;
begin
  select * into o from orders where id = p_order and deleted_at is null;
  if not found or not branch_reader(o.branch_id) then raise exception 'Sin permiso'; end if; v_sku := has_perm('products.see_code', o.branch_id);
  return jsonb_build_object(
    'id', o.id, 'at', o.confirmed_at, 'status', o.status, 'condition', o.payment_condition,
    'approval', o.approval_status, 'type', o.order_type, 'total', o.total_amount, 'currency', o.currency,
    'notes', o.notes, 'paid', _order_paid(o.id),
    'customer', (select case when is_walk_in then null else name end from customers where id = o.customer_id),
    'vendor', (select full_name from profiles where id = o.vendor_id),
    'items', (select coalesce(jsonb_agg(jsonb_build_object(
                'description', i.description, 'qty', i.qty, 'price', i.unit_price, 'total', i.line_total, 'sku', case when v_sku then (select pr.sku from products pr where pr.id = i.product_id) end,
                'warranty', _item_warranty(i.id))
                order by i.created_at), '[]'::jsonb) from order_items i where i.order_id = o.id),
    'installments', (select coalesce(jsonb_agg(jsonb_build_object(
                'number', i.number, 'due', i.due_date, 'amount', i.amount, 'paid', installment_paid(i.id))
                order by i.number), '[]'::jsonb) from installments i where i.order_id = o.id),
    'payments', (select coalesce(jsonb_agg(jsonb_build_object(
                'at', p.collected_at, 'method', p.method, 'amount', a.amount,
                'by', pr.full_name, 'origin', p.origin_type) order by p.collected_at), '[]'::jsonb)
                from payment_allocations a
                join installments i on i.id = a.installment_id
                join payments p on p.id = a.payment_id
                left join profiles pr on pr.id = p.collected_by
               where i.order_id = o.id)
  );
end $function$;

CREATE OR REPLACE FUNCTION public.receipt_data(p_order uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare o orders%rowtype;
begin
  select * into o from orders where id = p_order and deleted_at is null;
  if not found or not (o.vendor_id = auth.uid() or branch_reader(o.branch_id) or has_branch_role(o.branch_id, '{cashier,waiter}')) then
    raise exception 'Sin permiso';
  end if;
  return jsonb_build_object(
    'id', o.id, 'receipt_no', o.receipt_no, 'at', coalesce(o.confirmed_at, o.created_at), 'status', o.status, 'condition', o.payment_condition,
    'currency', o.currency, 'total', o.total_amount, 'tip', o.tip_amount, 'notes', o.notes,
    'paid', _order_paid(o.id),
    'invoice', case when o.invoice_no is not null then jsonb_build_object('no', o.invoice_no, 'code', o.invoice_code, 'at', o.invoiced_at) end,
    'company', (select jsonb_build_object('name', c.legal_name, 'tax_id', c.tax_id) from companies c where c.id = o.company_id),
    'branch', (select jsonb_build_object('name', b.name, 'address', b.address, 'timezone', b.timezone) from branches b where b.id = o.branch_id),
    'customer', (select case when c.is_walk_in then null else c.name end from customers c where c.id = o.customer_id),
    'vendor', (select full_name from profiles where id = o.vendor_id),
    'items', (select coalesce(jsonb_agg(jsonb_build_object('description', i.description, 'qty', i.qty, 'price', i.unit_price, 'total', i.line_total,
                'warranty', _item_warranty(i.id)) order by i.created_at), '[]'::jsonb) from order_items i where i.order_id = o.id),
    'installments', (select coalesce(jsonb_agg(jsonb_build_object('number', i.number, 'due', i.due_date, 'amount', i.amount) order by i.number), '[]'::jsonb) from installments i where i.order_id = o.id));
end $function$;

-- ---------- wo_identifier_check: igual que antes + si el equipo se vendió aquí y su garantía de venta ----------
CREATE OR REPLACE FUNCTION public.wo_identifier_check(p_branch uuid, p_identifier text, p_kind text, p_customer uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare b branches%rowtype; v text; a assets%rowtype; w work_orders%rowtype; v_sale jsonb;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_work_shop(b.id) then raise exception 'Sin permiso'; end if;
  if not has_perm('workshop.create', b.id) then raise exception 'PERM_DENIED'; end if;
  begin
    v := _wo_identifier(p_identifier, b.company_id, p_kind);
  exception when raise_exception then
    if sqlerrm = 'WO_IMEI' then return jsonb_build_object('imei', 'bad'); end if;
    raise;
  end;
  if v is null then return jsonb_build_object('imei', null); end if;
  select * into a from assets where company_id = b.company_id and deleted_at is null and upper(identifier) = v
   order by created_at desc limit 1;
  if found then
    select * into w from work_orders where asset_id = a.id and status not in ('delivered', 'cancelled')
     order by received_at desc limit 1;
  end if;
  -- Vendido por la empresa: fecha, producto y garantía de venta
  select jsonb_build_object('at', s.sold_at, 'product', p.name, 'until', s.warranty_until,
           'active', s.warranty_until is not null and s.warranty_until >= branch_today(b.id))
    into v_sale
    from stock_units u join sale_units s on s.unit_id = u.id and s.returned_at is null join products p on p.id = u.product_id
   where u.company_id = b.company_id and u.identifier = v and u.status = 'sold'
   order by s.sold_at desc limit 1;
  return jsonb_build_object(
    'identifier', v,
    'imei', case when _imei_valid(v) then 'ok' end,
    'asset', case when a.id is not null then jsonb_build_object('id', a.id, 'kind', a.kind, 'brand', a.brand, 'model', a.model,
      'owner', (select name from customers where id = a.customer_id),
      'same_owner', p_customer is not null and a.customer_id = p_customer) end,
    'open', case when w.id is not null then jsonb_build_object('id', w.id, 'status', w.status, 'received_at', w.received_at) end,
    'sale', v_sale);
end $function$;
