-- Ferretería (y todo rubro que vende productos): lo que usa una tienda profesional de materiales.
--   1. Venta fraccionada: el producto marcado se vende por su unidad de medida con decimales (2,5 m · 0,75 kg).
--      Los demás se venden siempre en cantidades enteras (lo decide la base, no la pantalla).
--   2. Código de barras: único por empresa; el punto de venta lo busca exacto (lector o cámara).
--   3. Cotización: se guarda con su número, cliente y vigencia; al pasar a venta se respeta el precio cotizado.
--   4. Precio por mayor: un segundo precio del producto; venderlo es un permiso de una sola acción.
--   5. Compra sugerida: la arma la pantalla de Inventario con el stock y el mínimo que ya existen (sin cambios aquí).
-- Permisos nuevos (cada uno una sola acción, por rol o por persona desde el panel de permisos):
--   sales.quote           : Cotizar (guardar, ver, imprimir, anular y pasar a venta las cotizaciones)
--   sales.wholesale_price : Vender a precio por mayor

-- 1. Producto: venta fraccionada y precio por mayor; el código de barras ya existía
alter table public.products
  add column if not exists fractional boolean not null default false,
  add column if not exists wholesale_price numeric(14,2) check (wholesale_price is null or wholesale_price >= 0);

-- El código de barras ya es único por empresa (índice products_barcode)

-- 2. Permisos de venta de los rubros que venden productos
create or replace function public.retail_perm_keys()
 returns text[]
 language sql
 immutable
 set search_path to 'public'
as $function$
  select array['sales.quote', 'sales.wholesale_price'];
$function$;
revoke all on function public.retail_perm_keys() from public, anon, authenticated;

create or replace function public.retail_offered_keys(p_role text)
 returns text[]
 language sql
 immutable
 set search_path to 'public'
as $function$
  select case when p_role in ('vendor', 'cashier', 'supervisor', 'manager') then retail_perm_keys() else '{}'::text[] end;
$function$;
revoke all on function public.retail_offered_keys(text) from public, anon, authenticated;

create or replace function public.perm_catalog()
 returns text[]
 language sql
 immutable
 set search_path to 'public'
as $function$
  select array['cash.see_expected', 'cash.expense', 'cash.withdraw', 'cash.deposit', 'cash.change_fund',
    'sales.credit', 'customers.create', 'customers.edit', 'customers.view_docs', 'customers.upload_docs', 'collector.expenses', 'collector.pay_out',
    'loans.create', 'loans.customers', 'loans.interest', 'loans.cancel', 'loans.reschedule',
    'routes.liquidate', 'routes.invest', 'routes.approve_loans',
    'payments.reverse', 'products.create', 'products.edit', 'products.price', 'products.delete', 'products.see_code',
    'inv.receive', 'inv.purchase', 'inv.adjust',
    'inv.out_waste', 'inv.out_damaged', 'inv.out_expired', 'inv.out_internal', 'inv.out_supplier_return', 'inv.out_other',
    'inv.transfer', 'reports.export', 'sales.cancel_request', 'inv.see_cost', 'inv.photo',
    'store.photo', 'store.publish', 'store.edit_info', 'store.orders', 'store.assign', 'store.portions',
    'tables.remove_item', 'ai.use',
    'payments.record_installment', 'payments.record_partial', 'collector.delete_installments', 'collector.delete_credits', 'collector.delete_customers', 'collector.delete_expenses', 'perms.manage', 'routes.assign', 'reports.supervisors', 'collectors.rate', 'customers.photo_gallery', 'loans.set_cap', 'customers.change_location', 'collectors.lock',
    'tables.void_sent', 'tables.discount', 'tables.transfer', 'tables.others', 'tables.close', 'kitchen.sold_out', 'tables.split', 'tables.reopen', 'tables.reservations', 'tables.release', 'supplies.view', 'supplies.create', 'supplies.receive', 'supplies.waste', 'supplies.delete', 'delivery.view', 'delivery.accept', 'delivery.assign', 'delivery.cash', 'tables.fire', 'tables.customer', 'org.branding', 'tables.qr_alert', 'tables.charge', 'kitchen.alert_new', 'tables.alert_new', 'tables.alert_preparing', 'tables.alert_ready', 'tables.alert_togo', 'kitchen.alert_late', 'kitchen.alert_void', 'tables.merge', 'tables.history',
    'tables.qr_accept', 'tables.qr_reject', 'tables.setup', 'collector.send_statement']
    || workshop_perm_keys() || distribution_perm_keys() || transport_perm_keys() || retail_perm_keys();
$function$;

create or replace function public.role_offered_keys_base(p_role text)
 returns text[]
 language sql
 immutable
 set search_path to 'public'
as $function$
  select (case p_role
    when 'supervisor' then array['cash.see_expected','cash.expense','cash.withdraw','cash.deposit','cash.change_fund','payments.reverse','sales.credit','inv.see_cost','inv.adjust','products.price','products.delete','customers.edit','reports.export','store.publish','loans.create','loans.interest','loans.cancel','loans.reschedule','routes.invest','routes.liquidate','routes.approve_loans','loans.customers','payments.record_installment','payments.record_partial','collector.expenses','collector.pay_out','collector.delete_installments','collector.delete_credits','collector.delete_customers','collector.delete_expenses','collectors.rate','collectors.lock','tables.remove_item','tables.void_sent','tables.discount','tables.transfer','tables.others','tables.close','kitchen.sold_out','tables.split','tables.reopen','tables.reservations','tables.release','delivery.view','delivery.accept','delivery.assign','delivery.cash','tables.fire','tables.customer','tables.qr_alert','kitchen.alert_new','tables.alert_new','tables.alert_preparing','tables.alert_ready','tables.alert_togo','kitchen.alert_late','kitchen.alert_void','tables.merge','tables.history','tables.qr_accept','tables.qr_reject','tables.setup']
    when 'manager' then array['cash.see_expected','cash.expense','cash.withdraw','cash.deposit','cash.change_fund','payments.reverse','sales.credit','inv.see_cost','inv.adjust','products.price','products.delete','customers.edit','reports.export','store.publish','loans.create','loans.interest','loans.cancel','loans.reschedule','routes.invest','routes.liquidate','routes.approve_loans','loans.customers','payments.record_installment','payments.record_partial','collector.expenses','collector.pay_out','collector.delete_installments','collector.delete_credits','collector.delete_customers','collector.delete_expenses','perms.manage','routes.assign','reports.supervisors','loans.set_cap','collectors.lock','org.branding','tables.qr_alert','products.create','products.edit','products.delete','inv.receive','inv.purchase','inv.transfer','inv.photo','inv.out_waste','inv.out_damaged','inv.out_expired','inv.out_internal','inv.out_supplier_return','inv.out_other','store.photo','store.edit_info','store.orders','store.assign','delivery.view','delivery.accept','delivery.assign','delivery.cash','tables.remove_item','tables.void_sent','tables.discount','tables.transfer','tables.others','tables.close','kitchen.sold_out','tables.split','tables.reopen','tables.reservations','tables.release','tables.fire','tables.customer','kitchen.alert_new','tables.alert_new','tables.alert_preparing','tables.alert_ready','tables.alert_togo','kitchen.alert_late','kitchen.alert_void','tables.merge','tables.history','tables.qr_accept','tables.qr_reject','supplies.view','supplies.create','supplies.receive','supplies.waste','supplies.delete']
    when 'cashier' then array['products.see_code','cash.see_expected','cash.expense','cash.withdraw','cash.deposit','cash.change_fund','payments.reverse','sales.cancel_request','store.photo','store.publish','store.edit_info','store.orders','store.assign','store.portions','tables.remove_item','tables.void_sent','tables.discount','tables.transfer','tables.others','tables.close','tables.split','tables.reopen','tables.reservations','tables.release','delivery.view','delivery.accept','delivery.assign','delivery.cash','tables.fire','tables.customer','tables.qr_alert','tables.alert_new','tables.alert_ready','tables.alert_togo','kitchen.alert_late','tables.merge','tables.history','tables.qr_accept','tables.qr_reject','tables.setup']
    when 'vendor' then array['products.see_code','sales.credit','inv.see_cost','customers.create','customers.edit','customers.view_docs','customers.upload_docs','payments.reverse','sales.cancel_request','store.photo','store.publish','store.edit_info','store.orders','store.assign','tables.alert_togo']
    when 'collector' then array['collector.expenses','collector.pay_out','collector.portfolio','loans.create','loans.customers','loans.interest','loans.cancel','loans.reschedule','payments.reverse','routes.liquidate','routes.invest','customers.photo_gallery','customers.change_location','collector.send_statement']
    when 'storekeeper' then array['products.see_code','products.create','products.edit','products.price','products.delete','inv.receive','inv.purchase','inv.adjust','inv.out_waste','inv.out_damaged','inv.out_expired','inv.out_internal','inv.out_supplier_return','inv.out_other','inv.transfer','inv.see_cost','inv.photo','store.photo','store.publish','store.edit_info','store.orders','store.assign','supplies.create']
    when 'accountant' then array['reports.export','inv.see_cost','products.see_code','customers.view_docs']
    when 'director' then array['reports.export','inv.see_cost','products.see_code','customers.view_docs']
    when 'secretary' then array['reports.export','products.see_code','customers.view_docs']
    when 'waiter' then array['products.see_code','sales.cancel_request','tables.remove_item','tables.void_sent','tables.discount','tables.transfer','tables.others','tables.close','tables.split','tables.reopen','tables.reservations','tables.release','tables.fire','tables.customer','tables.qr_alert','tables.charge','tables.alert_new','tables.alert_preparing','tables.alert_ready','tables.merge','tables.history','tables.qr_accept','tables.qr_reject','tables.setup']
    when 'kitchen' then array['products.see_code','kitchen.sold_out','supplies.view','supplies.create','supplies.receive','supplies.waste','supplies.delete','kitchen.alert_new','kitchen.alert_late','kitchen.alert_void','inv.see_cost']
    when 'technician' then array['customers.create','customers.edit','customers.view_docs','customers.upload_docs','products.see_code']
    when 'delivery' then array['products.see_code']
    when 'reception' then array['customers.create','customers.edit','customers.view_docs','customers.upload_docs','products.see_code','sales.cancel_request','store.orders','cash.expense','cash.withdraw','cash.deposit','cash.change_fund','payments.reverse','delivery.view','delivery.accept','delivery.assign','delivery.cash','tables.alert_togo','tables.qr_accept','tables.qr_reject']
    else '{}'::text[] end) || workshop_offered_keys(p_role) || distribution_offered_keys(p_role) || transport_offered_keys(p_role) || retail_offered_keys(p_role);
$function$;

-- Cotizar: encendido para todos los que venden. Precio por mayor: solo supervisor y administrador;
-- al vendedor y al cajero se lo da el dueño desde el panel de permisos.
create or replace function public.perm_default(p_role text, p_key text)
 returns boolean
 language sql
 immutable
 set search_path to 'public'
as $function$
  select case
    when p_key = 'ai.use' then false
    when p_key = 'tables.setup' then false
    when p_key = any(distribution_perm_keys()) then true
    when p_key = any(transport_perm_keys()) then true
    when p_key = 'sales.quote' then true
    when p_key = 'sales.wholesale_price' then p_role in ('supervisor', 'manager')
    when p_role = 'manager' then perm_default_base('supervisor', p_key)
    when p_key like 'workshop.%' then workshop_perm_default(p_role, p_key)
    when p_key = 'tables.remove_item' then p_role = 'supervisor' or p_key = any(role_offered_keys(p_role))
    when p_role in ('cashier','storekeeper','accountant','director','secretary','waiter','kitchen','technician','delivery','reception')
         and p_key = any(perm_catalog()) then p_key = any(role_default_keys(p_role))
    else perm_default_base(p_role, p_key) end;
$function$;

-- 3. Cotizaciones
create table public.quotes (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  number integer not null,
  customer_id uuid references public.customers(id) on delete set null,
  currency char(3) not null,
  total numeric(14,2) not null default 0 check (total >= 0),
  valid_until date not null,
  notes text,
  status text not null default 'open' check (status in ('open', 'converted', 'cancelled')),
  order_id uuid references public.orders(id) on delete set null,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  unique (company_id, number)
);
alter table public.quotes enable row level security;
create index quotes_branch_idx on public.quotes (branch_id, created_at desc);
create trigger cuenta_solo_lectura after insert or delete or update on public.quotes
  for each row execute function public.org_solo_lectura();

create table public.quote_items (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  quote_id uuid not null references public.quotes(id) on delete cascade,
  product_id uuid not null references public.products(id),
  description text not null,
  qty numeric(12,3) not null check (qty > 0),
  unit_price numeric(14,2) not null check (unit_price >= 0),
  tier text check (tier = 'wholesale'),
  position integer not null default 0
);
alter table public.quote_items enable row level security;
create index quote_items_quote_idx on public.quote_items (quote_id);
create trigger cuenta_solo_lectura after insert or delete or update on public.quote_items
  for each row execute function public.org_solo_lectura();

-- 4. Precio de un ítem al vender o cotizar (una sola regla para todos):
--    cotización → el precio cotizado (si sigue vigente) · por mayor → con permiso, el precio por mayor que vio ·
--    normal → el precio que vio el cajero, si fue real (p_seen), o el actual
create or replace function public._sale_item_price(p_branch uuid, pr public.products, p_item jsonb, p_since timestamptz, p_seen boolean)
 returns numeric
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_seen numeric; q record;
begin
  if nullif(p_item->>'quote_line', '') is not null then
    select qi.unit_price, qi.product_id, qu.status, qu.valid_until, qu.branch_id, qu.company_id into q
      from quote_items qi join quotes qu on qu.id = qi.quote_id
     where qi.id = (p_item->>'quote_line')::uuid
       for update of qu;
    if not found or q.company_id <> pr.company_id or q.product_id <> pr.id then raise exception 'QUOTE_GONE'; end if;
    if q.status <> 'open' then raise exception 'QUOTE_CLOSED'; end if;
    if q.valid_until < branch_today(q.branch_id) then raise exception 'QUOTE_EXPIRED'; end if;
    return q.unit_price;
  end if;
  if p_item ? 'tier' and p_item->>'tier' is distinct from 'wholesale' then raise exception 'Precio inválido'; end if;
  if p_item->>'tier' = 'wholesale' then
    if not has_perm('sales.wholesale_price', p_branch) then raise exception 'WHOLESALE_OFF'; end if;
    if pr.wholesale_price is null then raise exception 'WHOLESALE_NONE:%', pr.name; end if;
    if jsonb_typeof(p_item->'price') = 'number' then
      v_seen := (p_item->>'price')::numeric;
      if v_seen = any(price_seen_values(pr.org_id, 'products', pr.id, 'wholesale_price', pr.wholesale_price, p_since)) then return v_seen; end if;
    end if;
    return pr.wholesale_price;
  end if;
  if p_seen and jsonb_typeof(p_item->'price') = 'number' then
    v_seen := (p_item->>'price')::numeric;
    if v_seen = any(price_seen_values(pr.org_id, 'products', pr.id, 'unit_price', pr.unit_price, p_since)) then return v_seen; end if;
  end if;
  return pr.unit_price;
end $function$;
revoke all on function public._sale_item_price(uuid, public.products, jsonb, timestamptz, boolean) from public, anon, authenticated;

-- Cantidad del ítem: entera, salvo en los productos de venta fraccionada
create or replace function public._sale_qty_check(pr public.products, p_qty numeric)
 returns void
 language plpgsql
 set search_path to 'public'
as $function$
begin
  if p_qty <> trunc(p_qty) and not pr.fractional then raise exception 'QTY_WHOLE:%', pr.name; end if;
end $function$;
revoke all on function public._sale_qty_check(public.products, numeric) from public, anon, authenticated;

-- Las cotizaciones usadas en la venta quedan pasadas a venta, con su venta
create or replace function public._quotes_convert(p_order uuid, p_items jsonb)
 returns void
 language sql
 security definer
 set search_path to 'public'
as $function$
  update quotes set status = 'converted', order_id = p_order
   where status = 'open' and id in (
     select qi.quote_id from quote_items qi
      where qi.id in (select (e->>'quote_line')::uuid from jsonb_array_elements(p_items) e where nullif(e->>'quote_line', '') is not null));
$function$;
revoke all on function public._quotes_convert(uuid, jsonb) from public, anon, authenticated;

-- 5. Vender al contado: cantidad según el producto y precio según la regla común
create or replace function public.create_sale(p_branch uuid, p_items jsonb, p_notes text, p_discount numeric default 0, p_at timestamp with time zone default null::timestamp with time zone, p_customer uuid default null::uuid, p_type order_type default 'counter'::order_type)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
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
    perform _sale_qty_check(pr, v_qty);
    v_opt := item_options_check(pr.id, it->'options');
    -- Precio del producto: cotizado, por mayor o el que vio el cajero (si fue real); si no, el actual
    v_unit := _sale_item_price(b.id, pr, it, v_since, true);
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
  perform _quotes_convert(v_order, p_items);
  update orders set status = 'confirmed' where id = v_order;
  if v_pct > 0 then
    insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
    values (b.org_id, b.id, 'orders', v_order, 'sale_discount', auth.uid(),
            jsonb_build_object('pct', v_pct, 'amount', round(v_full - v_net, 2)));
  end if;
  return v_order;
end $function$;

-- Vender a crédito: misma regla de cantidad; el precio es el actual, salvo cotizado o por mayor
create or replace function public.create_credit_sale(p_branch uuid, p_customer uuid, p_items jsonb, p_count integer, p_every_days integer, p_first_due date, p_notes text default null::text, p_type order_type default 'counter'::order_type)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; c customers%rowtype; v_cur char(3); v_order uuid; it jsonb; pr products%rowtype;
        v_qty numeric; v_status approval_status;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found then raise exception 'Sucursal inexistente'; end if;
  if not can_sell(b.id) or not can_handle_customers(b.id) then raise exception 'Sin permiso para vender a crédito'; end if;
  if not has_perm('sales.credit', b.id) then raise exception 'Tu usuario no tiene permiso para vender a crédito'; end if;
  if not org_uses_credit(b.org_id) then raise exception 'CREDIT_OFF'; end if;
  select * into c from customers where id = p_customer and company_id = b.company_id and deleted_at is null;
  if not found or c.is_walk_in then raise exception 'Elija un cliente registrado'; end if;
  -- Preventa o venta en el momento: según los permisos de quien vende
  perform check_sale_type(b.id, coalesce(p_type, 'counter'), c.id);
  if p_count is null or p_count < 1 or p_count > 120 then raise exception 'Número de cuotas inválido'; end if;
  if p_every_days is null or p_every_days < 1 or p_every_days > 92 then raise exception 'Frecuencia inválida'; end if;
  if p_first_due is null or p_first_due < branch_today(b.id) then raise exception 'Fecha de primera cuota inválida'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'El pedido no tiene ítems';
  end if;

  select base_currency into v_cur from companies where id = b.company_id;
  perform ensure_default_warehouse(b.id);

  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, notes)
  values (b.id, c.id, auth.uid(), 'credit', v_cur, coalesce(p_type, 'counter'), nullif(trim(coalesce(p_notes, '')), ''))
  returning id into v_order;

  for it in select * from jsonb_array_elements(p_items) loop
    v_qty := (it->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 or v_qty > 100000 then raise exception 'Cantidad inválida'; end if;
    select * into pr from products
     where id = (it->>'product_id')::uuid and company_id = b.company_id and is_active and is_sellable and deleted_at is null;
    if not found then raise exception 'Producto no disponible'; end if;
    perform _sale_qty_check(pr, v_qty);
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate)
    values (b.org_id, v_order, pr.id, pr.name, v_qty, _sale_item_price(b.id, pr, it, now() - interval '7 days', false), pr.tax_rate);
  end loop;

  perform _quotes_convert(v_order, p_items);
  perform generate_installments(v_order, p_count, p_every_days, p_first_due, false);
  update orders set status = 'confirmed' where id = v_order;
  select approval_status into v_status from orders where id = v_order;
  return jsonb_build_object('order_id', v_order, 'approval', v_status);
end $function$;

-- 6. Guardar una cotización (con permiso Cotizar). Ítems: [{product_id, qty, price, tier}]
create or replace function public.save_quote(p_branch uuid, p_items jsonb, p_customer uuid default null, p_valid_days integer default 15, p_notes text default null)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_cur char(3); v_id uuid; v_no integer; it jsonb; pr products%rowtype; v_qty numeric; v_price numeric;
        v_total numeric := 0; v_pos integer := 0;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found then raise exception 'Sucursal inexistente'; end if;
  if not can_sell(b.id) then raise exception 'Sin permiso para vender en esta sucursal'; end if;
  if not has_perm('sales.quote', b.id) then raise exception 'QUOTE_OFF'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'El pedido no tiene ítems'; end if;
  if jsonb_array_length(p_items) > 200 then raise exception 'Demasiados ítems en un solo pedido'; end if;
  if p_valid_days is null or p_valid_days < 1 or p_valid_days > 90 then raise exception 'QUOTE_DAYS'; end if;
  if p_customer is not null and not exists (select 1 from customers where id = p_customer and company_id = b.company_id and not is_walk_in and deleted_at is null) then
    raise exception 'Cliente inexistente';
  end if;
  select base_currency into v_cur from companies where id = b.company_id;
  -- Número correlativo por empresa
  perform pg_advisory_xact_lock(hashtext('quote:' || b.company_id::text));
  select coalesce(max(number), 0) + 1 into v_no from quotes where company_id = b.company_id;
  insert into quotes (org_id, company_id, branch_id, number, customer_id, currency, valid_until, notes)
  values (b.org_id, b.company_id, b.id, v_no, p_customer, v_cur, branch_today(b.id) + p_valid_days, nullif(trim(coalesce(p_notes, '')), ''))
  returning id into v_id;
  for it in select * from jsonb_array_elements(p_items) loop
    if it ? 'quote_line' or jsonb_array_length(coalesce(it->'options', '[]'::jsonb)) > 0 or jsonb_array_length(coalesce(it->'units', '[]'::jsonb)) > 0 then
      raise exception 'QUOTE_ITEM';
    end if;
    v_qty := (it->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 or v_qty > 100000 then raise exception 'Cantidad inválida'; end if;
    select * into pr from products where id = (it->>'product_id')::uuid and company_id = b.company_id and is_active and is_sellable and deleted_at is null;
    if not found then raise exception 'Producto no disponible'; end if;
    perform _sale_qty_check(pr, v_qty);
    v_price := _sale_item_price(b.id, pr, it, now() - interval '7 days', true);
    v_pos := v_pos + 1;
    insert into quote_items (org_id, quote_id, product_id, description, qty, unit_price, tier, position)
    values (b.org_id, v_id, pr.id, pr.name, v_qty, v_price, case when it->>'tier' = 'wholesale' then 'wholesale' end, v_pos);
    v_total := v_total + round(v_qty * v_price, 2);
  end loop;
  update quotes set total = v_total where id = v_id;
  return jsonb_build_object('id', v_id, 'number', v_no, 'total', v_total);
end $function$;
revoke all on function public.save_quote(uuid, jsonb, uuid, integer, text) from public, anon;
grant execute on function public.save_quote(uuid, jsonb, uuid, integer, text) to authenticated;

-- Cotizaciones de la sucursal: vigentes primero (las vencidas se muestran como vencidas)
create or replace function public.quotes_list(p_branch uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare v_today date;
begin
  if not can_sell(p_branch) or not has_perm('sales.quote', p_branch) then raise exception 'QUOTE_OFF'; end if;
  v_today := branch_today(p_branch);
  return (
    select coalesce(jsonb_agg(jsonb_build_object(
             'id', q.id, 'number', q.number, 'at', q.created_at, 'valid_until', q.valid_until, 'total', q.total,
             'status', case when q.status = 'open' and q.valid_until < v_today then 'expired' else q.status end,
             'customer', (select jsonb_build_object('id', c.id, 'name', c.name, 'tax_id', c.tax_id, 'credit_status', c.credit_status,
                                                    'balance', 0, 'credit_limit', coalesce(c.credit_limit, 0))
                            from customers c where c.id = q.customer_id),
             'by', (select full_name from profiles where id = q.created_by),
             'items', (select coalesce(jsonb_agg(jsonb_build_object('id', i.id, 'product_id', i.product_id, 'name', i.description,
                                                                    'qty', i.qty, 'price', i.unit_price, 'tier', i.tier) order by i.position), '[]'::jsonb)
                         from quote_items i where i.quote_id = q.id))
           order by (q.status = 'open' and q.valid_until >= v_today) desc, q.created_at desc), '[]'::jsonb)
      from (select * from quotes where branch_id = p_branch and created_at > now() - interval '120 days'
             order by created_at desc limit 100) q);
end $function$;
revoke all on function public.quotes_list(uuid) from public, anon;
grant execute on function public.quotes_list(uuid) to authenticated;

-- Anular una cotización vigente
create or replace function public.cancel_quote(p_quote uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare q quotes%rowtype;
begin
  select * into q from quotes where id = p_quote for update;
  if not found or not can_sell(q.branch_id) or not has_perm('sales.quote', q.branch_id) then raise exception 'QUOTE_OFF'; end if;
  if q.status <> 'open' then raise exception 'QUOTE_CLOSED'; end if;
  update quotes set status = 'cancelled' where id = q.id;
end $function$;
revoke all on function public.cancel_quote(uuid) from public, anon;
grant execute on function public.cancel_quote(uuid) to authenticated;

-- Datos para imprimir o enviar la cotización
create or replace function public.quote_receipt_data(p_quote uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare q quotes%rowtype;
begin
  select * into q from quotes where id = p_quote;
  if not found or not can_sell(q.branch_id) or not has_perm('sales.quote', q.branch_id) then raise exception 'QUOTE_OFF'; end if;
  return jsonb_build_object(
    'id', q.id, 'number', q.number, 'at', q.created_at, 'valid_until', q.valid_until, 'currency', q.currency, 'total', q.total,
    'notes', q.notes, 'status', case when q.status = 'open' and q.valid_until < branch_today(q.branch_id) then 'expired' else q.status end,
    'company', (select jsonb_build_object('name', c.legal_name, 'tax_id', c.tax_id) from companies c where c.id = q.company_id),
    'branch', (select jsonb_build_object('name', b.name, 'address', b.address, 'timezone', b.timezone) from branches b where b.id = q.branch_id),
    'customer', (select c.name from customers c where c.id = q.customer_id),
    'vendor', (select full_name from profiles where id = q.created_by),
    'items', (select coalesce(jsonb_agg(jsonb_build_object('description', i.description, 'qty', i.qty, 'price', i.unit_price,
                                                           'total', round(i.qty * i.unit_price, 2)) order by i.position), '[]'::jsonb)
                from quote_items i where i.quote_id = q.id));
end $function$;
revoke all on function public.quote_receipt_data(uuid) from public, anon;
grant execute on function public.quote_receipt_data(uuid) to authenticated;

-- 7. Producto: código de barras, venta fraccionada y precio por mayor.
--    Se guardan aparte, como la categoría y el costo (save_product queda igual); cambiar el precio por mayor
--    pide el mismo permiso que cambiar el precio.
create or replace function public.set_product_sale_info(p_product uuid, p_barcode text, p_fractional boolean, p_wholesale numeric)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare pr products%rowtype; v_barcode text := nullif(trim(coalesce(p_barcode, '')), ''); v_whole numeric := round(p_wholesale, 2);
begin
  select * into pr from products where id = p_product and deleted_at is null;
  if not found then raise exception 'Producto inexistente'; end if;
  if not can_manage_catalog(pr.company_id) or not has_perm_company('products.edit', pr.company_id) then raise exception 'PERM_DENIED'; end if;
  if pr.wholesale_price is distinct from v_whole and not (pr.created_at > now() - interval '10 minutes' and pr.created_by = auth.uid())
     and not has_perm_company('products.price', pr.company_id) then raise exception 'PERM_DENIED'; end if;
  if v_whole is not null and v_whole < 0 then raise exception 'Precio inválido'; end if;
  if v_barcode is not null and (length(v_barcode) > 64 or v_barcode !~ '^[0-9A-Za-z.\-_/ ]+$') then raise exception 'BARCODE_INVALID'; end if;
  if v_barcode is not null and exists (select 1 from products x where x.company_id = pr.company_id and x.barcode = v_barcode and x.id <> pr.id) then
    raise exception 'BARCODE_TAKEN';
  end if;
  update products
     set barcode = v_barcode,
         -- Venta fraccionada: solo productos (no servicios, combos, insumos ni equipos con IMEI)
         fractional = coalesce(p_fractional, false) and product_type = 'good' and not serialized,
         wholesale_price = case when product_type in ('good', 'combo') then v_whole end
   where id = pr.id;
end $function$;
revoke all on function public.set_product_sale_info(uuid, text, boolean, numeric) from public, anon;
grant execute on function public.set_product_sale_info(uuid, text, boolean, numeric) to authenticated;

-- 8. Catálogo del punto de venta y de Productos: código de barras, venta fraccionada y precio por mayor
create or replace function public.pos_catalog(p_branch uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare v_company uuid; v_wh uuid; v_whole boolean;
begin
  if not can_sell(p_branch) then raise exception 'Sin permiso para vender en esta sucursal'; end if;
  select company_id into v_company from branches where id = p_branch;
  v_wh := default_warehouse(p_branch);
  -- El precio por mayor solo lo recibe quien puede venderlo
  v_whole := has_perm('sales.wholesale_price', p_branch);
  return (
    select coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'sku', p.sku, 'name', p.name, 'price', p.unit_price, 'type', p.product_type,
             'unit', p.unit, 'sold_out', p.sold_out or coalesce(portions_left(p.id, p_branch), 1) <= 0, 'left', portions_left(p.id, p_branch), 'mods', product_mods_json(p.id), 'station', p.kitchen_station, 'category', p.category_id, 'photo', p.photo_path,
             'stock', case when p.track_stock
                           then coalesce((select qty from stock_levels where warehouse_id = v_wh and product_id = p.id), 0)
                      end,
             'units', case when p.serialized then
                        (select coalesce(jsonb_agg(jsonb_build_object('id', u.id, 'identifier', u.identifier) order by u.received_at), '[]'::jsonb)
                           from stock_units u where u.warehouse_id = v_wh and u.product_id = p.id and u.status = 'in_stock')
                      end,
             'warranty_days', case when p.serialized then p.warranty_days end,
             'barcode', p.barcode, 'fractional', p.fractional,
             'wholesale', case when v_whole then p.wholesale_price end)
           order by p.name), '[]'::jsonb)
      from products p
     where p.company_id = v_company and p.is_active and p.is_sellable and p.deleted_at is null
       and p.product_type in ('good', 'service', 'combo'));
end $function$;

create or replace function public.products_admin(p_company uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
begin
  if not can_manage_catalog(p_company) then raise exception 'Sin permiso'; end if;
  return jsonb_build_object(
    'branches', (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name) order by b.code), '[]'::jsonb)
                   from branches b where b.company_id = p_company and b.deleted_at is null and b.is_active),
    'products', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'id', p.id, 'sku', p.sku, 'name', p.name, 'price', p.unit_price, 'currency', p.currency,
               'model', p.model, 'size', p.size, 'color', p.color, 'type', p.product_type, 'track', p.track_stock, 'unit', p.unit, 'active', p.is_active,
               'cost', p.cost, 'category', p.category_id, 'photo', p.photo_path,
               'barcode', p.barcode, 'fractional', p.fractional, 'wholesale', p.wholesale_price,
               'recipe_n', (select count(*) from recipes r where r.product_id = p.id),
               'recipe_cost', (select round(sum(r.qty * coalesce(i.cost, 0)), 2) from recipes r join products i on i.id = r.ingredient_id where r.product_id = p.id),
               'stock', (select coalesce(jsonb_object_agg(w.branch_id, s.qty), '{}'::jsonb)
                           from stock_levels s join warehouses w on w.id = s.warehouse_id
                          where s.product_id = p.id and w.is_default))
             order by p.is_active desc, p.name), '[]'::jsonb)
        from products p
       where p.company_id = p_company and p.deleted_at is null and p.product_type in ('good', 'service', 'ingredient', 'combo'))
  );
end $function$;
