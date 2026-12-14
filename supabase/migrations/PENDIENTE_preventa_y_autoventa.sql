-- Distribuidora mayorista (Mixto): cada empresa decide, por rol o por persona desde el panel de permisos,
-- si su vendedor vende en Preventa, en Autoventa o en las dos. Cada permiso es una sola acción:
--   sales.presale  : tomar el pedido del cliente para entregarlo después (pedido field_presale, pasa a Despacho)
--   sales.van_sale : vender y entregar en la misma visita (la venta de siempre)
-- Fuera de la distribución nada cambia: la venta de siempre no pide sales.van_sale.

create or replace function public.distribution_perm_keys()
 returns text[]
 language sql
 immutable
 set search_path to 'public'
as $function$
  select array['sales.presale', 'sales.van_sale'];
$function$;
revoke all on function public.distribution_perm_keys() from public, anon, authenticated;

-- Roles que ven estos permisos en el panel (el vendedor y quienes lo supervisan)
create or replace function public.distribution_offered_keys(p_role text)
 returns text[]
 language sql
 immutable
 set search_path to 'public'
as $function$
  select case when p_role in ('vendor', 'supervisor', 'manager') then distribution_perm_keys() else '{}'::text[] end;
$function$;
revoke all on function public.distribution_offered_keys(text) from public, anon, authenticated;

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
    'tables.qr_accept', 'tables.qr_reject']
    || workshop_perm_keys() || distribution_perm_keys();
$function$;

create or replace function public.role_offered_keys_base(p_role text)
 returns text[]
 language sql
 immutable
 set search_path to 'public'
as $function$
  select (case p_role
    when 'supervisor' then array['cash.see_expected','cash.expense','cash.withdraw','cash.deposit','cash.change_fund','payments.reverse','sales.credit','inv.see_cost','inv.adjust','products.price','products.delete','customers.edit','reports.export','store.publish','loans.create','loans.interest','loans.cancel','loans.reschedule','routes.invest','routes.liquidate','routes.approve_loans','loans.customers','payments.record_installment','payments.record_partial','collector.expenses','collector.pay_out','collector.delete_installments','collector.delete_credits','collector.delete_customers','collector.delete_expenses','collectors.rate','collectors.lock','tables.remove_item','tables.void_sent','tables.discount','tables.transfer','tables.others','tables.close','kitchen.sold_out','tables.split','tables.reopen','tables.reservations','tables.release','delivery.view','delivery.accept','delivery.assign','delivery.cash','tables.fire','tables.customer','tables.qr_alert','kitchen.alert_new','tables.alert_new','tables.alert_preparing','tables.alert_ready','tables.alert_togo','kitchen.alert_late','kitchen.alert_void','tables.merge','tables.history','tables.qr_accept','tables.qr_reject']
    when 'manager' then array['cash.see_expected','cash.expense','cash.withdraw','cash.deposit','cash.change_fund','payments.reverse','sales.credit','inv.see_cost','inv.adjust','products.price','products.delete','customers.edit','reports.export','store.publish','loans.create','loans.interest','loans.cancel','loans.reschedule','routes.invest','routes.liquidate','routes.approve_loans','loans.customers','payments.record_installment','payments.record_partial','collector.expenses','collector.pay_out','collector.delete_installments','collector.delete_credits','collector.delete_customers','collector.delete_expenses','perms.manage','routes.assign','reports.supervisors','loans.set_cap','collectors.lock','org.branding','tables.qr_alert','products.create','products.edit','products.delete','inv.receive','inv.purchase','inv.transfer','inv.photo','inv.out_waste','inv.out_damaged','inv.out_expired','inv.out_internal','inv.out_supplier_return','inv.out_other','store.photo','store.edit_info','store.orders','store.assign','delivery.view','delivery.accept','delivery.assign','delivery.cash','tables.remove_item','tables.void_sent','tables.discount','tables.transfer','tables.others','tables.close','kitchen.sold_out','tables.split','tables.reopen','tables.reservations','tables.release','tables.fire','tables.customer','kitchen.alert_new','tables.alert_new','tables.alert_preparing','tables.alert_ready','tables.alert_togo','kitchen.alert_late','kitchen.alert_void','tables.merge','tables.history','tables.qr_accept','tables.qr_reject','supplies.view','supplies.create','supplies.receive','supplies.waste','supplies.delete']
    when 'cashier' then array['products.see_code','cash.see_expected','cash.expense','cash.withdraw','cash.deposit','cash.change_fund','payments.reverse','sales.cancel_request','store.photo','store.publish','store.edit_info','store.orders','store.assign','store.portions','tables.remove_item','tables.void_sent','tables.discount','tables.transfer','tables.others','tables.close','tables.split','tables.reopen','tables.reservations','tables.release','delivery.view','delivery.accept','delivery.assign','delivery.cash','tables.fire','tables.customer','tables.qr_alert','tables.alert_new','tables.alert_ready','tables.alert_togo','kitchen.alert_late','tables.merge','tables.history','tables.qr_accept','tables.qr_reject']
    when 'vendor' then array['products.see_code','sales.credit','inv.see_cost','customers.create','customers.edit','customers.view_docs','customers.upload_docs','payments.reverse','sales.cancel_request','store.photo','store.publish','store.edit_info','store.orders','store.assign','tables.alert_togo']
    when 'collector' then array['collector.expenses','collector.pay_out','collector.portfolio','loans.create','loans.customers','loans.interest','loans.cancel','loans.reschedule','payments.reverse','routes.liquidate','routes.invest','customers.photo_gallery','customers.change_location']
    when 'storekeeper' then array['products.see_code','products.create','products.edit','products.price','products.delete','inv.receive','inv.purchase','inv.adjust','inv.out_waste','inv.out_damaged','inv.out_expired','inv.out_internal','inv.out_supplier_return','inv.out_other','inv.transfer','inv.see_cost','inv.photo','store.photo','store.publish','store.edit_info','store.orders','store.assign','supplies.create']
    when 'accountant' then array['reports.export','inv.see_cost','products.see_code','customers.view_docs']
    when 'director' then array['reports.export','inv.see_cost','products.see_code','customers.view_docs']
    when 'secretary' then array['reports.export','products.see_code','customers.view_docs']
    when 'waiter' then array['products.see_code','sales.cancel_request','tables.remove_item','tables.void_sent','tables.discount','tables.transfer','tables.others','tables.close','tables.split','tables.reopen','tables.reservations','tables.release','tables.fire','tables.customer','tables.qr_alert','tables.charge','tables.alert_new','tables.alert_preparing','tables.alert_ready','tables.merge','tables.history','tables.qr_accept','tables.qr_reject']
    when 'kitchen' then array['products.see_code','kitchen.sold_out','supplies.view','supplies.create','supplies.receive','supplies.waste','supplies.delete','kitchen.alert_new','kitchen.alert_late','kitchen.alert_void','inv.see_cost']
    when 'technician' then array['customers.create','customers.edit','customers.view_docs','customers.upload_docs','products.see_code']
    when 'delivery' then array['products.see_code']
    when 'reception' then array['customers.create','customers.edit','customers.view_docs','customers.upload_docs','products.see_code','sales.cancel_request','store.orders','cash.expense','cash.withdraw','cash.deposit','cash.change_fund','payments.reverse','delivery.view','delivery.accept','delivery.assign','delivery.cash','tables.alert_togo','tables.qr_accept','tables.qr_reject']
    else '{}'::text[] end) || workshop_offered_keys(p_role) || distribution_offered_keys(p_role);
$function$;

-- Mixto por defecto: las dos formas encendidas; la empresa apaga la que no usa
create or replace function public.perm_default(p_role text, p_key text)
 returns boolean
 language sql
 immutable
 set search_path to 'public'
as $function$
  select case
    when p_key = 'ai.use' then false
    when p_key = any(distribution_perm_keys()) then true
    when p_role = 'manager' then perm_default_base('supervisor', p_key)
    when p_key like 'workshop.%' then workshop_perm_default(p_role, p_key)
    when p_key = 'tables.remove_item' then p_role = 'supervisor' or p_key = any(role_offered_keys(p_role))
    when p_role in ('cashier','storekeeper','accountant','director','secretary','waiter','kitchen','technician','delivery','reception')
         and p_key = any(perm_catalog()) then p_key = any(role_default_keys(p_role))
    else perm_default_base(p_role, p_key) end;
$function$;

-- La preventa la toma el vendedor de la distribuidora, que no trabaja con ruta de cobranza: el pedido ya no exige ruta
alter table public.orders drop constraint orders_check2;

-- Qué forma de venta puede usar quien vende en esta sucursal. Fuera de la distribución solo existe la venta de siempre.
create or replace function public.check_sale_type(p_branch uuid, p_type order_type, p_customer uuid)
 returns void
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare v_company uuid;
begin
  select company_id into v_company from branches where id = p_branch;
  if p_type = 'field_presale' then
    if not 'distribution' = any(company_modules(v_company)) or not has_perm('sales.presale', p_branch) then
      raise exception 'PRESALE_OFF';
    end if;
    if p_customer is null or exists (select 1 from customers where id = p_customer and is_walk_in) then
      raise exception 'PRESALE_CUSTOMER';
    end if;
  elsif p_type = 'counter' then
    if 'distribution' = any(company_modules(v_company)) and not has_perm('sales.van_sale', p_branch) then
      raise exception 'VAN_SALE_OFF';
    end if;
  else
    raise exception 'Tipo de venta inválido';
  end if;
end $function$;
revoke all on function public.check_sale_type(uuid, order_type, uuid) from public, anon, authenticated;

drop function public.create_sale(uuid, jsonb, text, numeric, timestamp with time zone, uuid);
create function public.create_sale(p_branch uuid, p_items jsonb, p_notes text, p_discount numeric DEFAULT 0, p_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_customer uuid DEFAULT NULL::uuid, p_type order_type DEFAULT 'counter'::order_type)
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
  -- Cliente elegido en caja (de esta sucursal); sin cliente, Consumidor final
  if p_customer is not null then
    select id into v_customer from customers where id = p_customer and branch_id = b.id and deleted_at is null;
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
  end loop;
  update orders set status = 'confirmed' where id = v_order;
  if v_pct > 0 then
    insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
    values (b.org_id, b.id, 'orders', v_order, 'sale_discount', auth.uid(),
            jsonb_build_object('pct', v_pct, 'amount', round(v_full - v_net, 2)));
  end if;
  return v_order;
end $function$;
revoke all on function public.create_sale(uuid, jsonb, text, numeric, timestamp with time zone, uuid, order_type) from public, anon, authenticated;

drop function public.create_credit_sale(uuid, uuid, jsonb, integer, integer, date, text);
create function public.create_credit_sale(p_branch uuid, p_customer uuid, p_items jsonb, p_count integer, p_every_days integer, p_first_due date, p_notes text DEFAULT NULL::text, p_type order_type DEFAULT 'counter'::order_type)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare b branches%rowtype; c customers%rowtype; v_cur char(3); v_order uuid; it jsonb; pr products%rowtype;
        v_qty numeric; v_status approval_status;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found then raise exception 'Sucursal inexistente'; end if;
  if not can_sell(b.id) or not can_handle_customers(b.id) then raise exception 'Sin permiso para vender a crédito'; end if;
  if not has_perm('sales.credit', b.id) then raise exception 'Tu usuario no tiene permiso para vender a crédito'; end if;
  if not org_uses_credit(b.org_id) then raise exception 'CREDIT_OFF'; end if;
  select * into c from customers where id = p_customer and branch_id = b.id and deleted_at is null;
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
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate)
    values (b.org_id, v_order, pr.id, pr.name, v_qty, pr.unit_price, pr.tax_rate);
  end loop;

  perform generate_installments(v_order, p_count, p_every_days, p_first_due, false);
  update orders set status = 'confirmed' where id = v_order;
  select approval_status into v_status from orders where id = v_order;
  return jsonb_build_object('order_id', v_order, 'approval', v_status);
end $function$;
revoke all on function public.create_credit_sale(uuid, uuid, jsonb, integer, integer, date, text, order_type) from public, anon;
grant execute on function public.create_credit_sale(uuid, uuid, jsonb, integer, integer, date, text, order_type) to authenticated;

create or replace function public.create_sale_idem(p_branch uuid, p_items jsonb, p_notes text, p_discount numeric, p_uuid uuid, p_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_type text DEFAULT NULL::text, p_table uuid DEFAULT NULL::uuid, p_pay_method payment_method DEFAULT NULL::payment_method, p_shift uuid DEFAULT NULL::uuid, p_pay_uuid uuid DEFAULT NULL::uuid, p_customer uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_order uuid; v_org uuid; ex offline_sales%rowtype; v_at timestamptz; v_customer uuid; v_balance numeric;
begin
  if p_uuid is null then raise exception 'Identificador de venta faltante'; end if;
  if p_pay_method is not null and p_pay_uuid is null then raise exception 'Identificador de cobro faltante'; end if;
  perform pg_advisory_xact_lock(hashtextextended(p_uuid::text, 0));
  v_at := case when p_at is null then null else greatest(least(p_at, now()), now() - interval '30 days') end;
  select * into ex from offline_sales where uuid = p_uuid;
  if found then
    if ex.vendor_id <> auth.uid() then raise exception 'Sin permiso'; end if;
    v_order := ex.order_id;
  else
    v_order := create_sale(p_branch, p_items, p_notes, coalesce(p_discount, 0), v_at, p_customer,
                           case when p_type = 'field_presale' then 'field_presale' else 'counter' end::order_type);
    if p_type = 'takeaway' then
      update orders set order_type = 'takeaway' where id = v_order and order_type = 'counter';
    elsif p_table is not null then
      if not exists (select 1 from dining_tables where id = p_table and branch_id = p_branch and is_active) then raise exception 'Mesa inexistente'; end if;
      update orders set service_table_id = p_table where id = v_order;
    end if;
    select org_id into v_org from orders where id = v_order;
    insert into offline_sales (uuid, org_id, order_id, vendor_id, client_at)
    values (p_uuid, v_org, v_order, auth.uid(), v_at);
  end if;

  -- Cobro en la misma operación: el saldo exacto de esta venta, en la caja de quien vende
  if p_pay_method is not null and not exists (select 1 from payments where offline_uuid = p_pay_uuid) then
    select o.customer_id, coalesce(sum(i.amount - installment_paid(i.id)), 0) into v_customer, v_balance
      from orders o left join installments i on i.order_id = o.id
     where o.id = v_order group by o.customer_id;
    if v_balance > 0 then
      perform register_payment(v_customer, 'pos_counter', p_pay_method, v_balance, p_shift, null, null, p_pay_uuid,
                               coalesce(v_at, now()), v_order);
    end if;
  end if;
  return v_order;
end $function$;

-- Despacho: los pedidos de preventa entran a la cola del almacenero y del repartidor junto a las ventas de siempre
create or replace function public.dispatch_queue(p_branch uuid, p_done boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_since timestamptz; v_sku boolean;
begin
  if not can_dispatch(p_branch) then raise exception 'PERM_DENIED'; end if;
  select dispatch_since into v_since from branches where id = p_branch; v_sku := has_perm('products.see_code', p_branch);
  return jsonb_build_object(
    'enabled', v_since is not null,
    'manager', is_branch_manager(p_branch),
    'orders', case when v_since is null then '[]'::jsonb else coalesce((
      select jsonb_agg(x order by (x->>'at') desc) from (
        select jsonb_build_object(
          'id', o.id, 'at', coalesce(o.confirmed_at, o.created_at), 'total', o.total_amount, 'currency', o.currency,
          'customer', case when c.is_walk_in then null else c.name end, 'phone', case when c.is_walk_in then null else c.phone end,
          'vendor', (select coalesce(p.full_name, '') from profiles p where p.id = o.vendor_id),
          'notes', o.notes,
          'presale', o.order_type = 'field_presale',
          'items', (select coalesce(jsonb_agg(jsonb_build_object('description', i.description, 'qty', i.qty, 'sku', case when v_sku then pr.sku end) order by i.created_at), '[]'::jsonb)
                      from order_items i join products pr on pr.id = i.product_id
                     where i.order_id = o.id and pr.product_type in ('good', 'combo')),
          'delivered_at', d.delivered_at,
          'delivered_by', (select coalesce(p.full_name, '') from profiles p where p.id = d.delivered_by),
          'note', d.note) as x
          from orders o
          left join customers c on c.id = o.customer_id
          left join order_dispatches d on d.order_id = o.id
         where o.branch_id = p_branch and o.status = 'confirmed' and o.deleted_at is null
           and o.order_type in ('counter', 'takeaway', 'field_presale')
           and o.approval_status in ('auto_approved', 'approved')
           and coalesce(o.confirmed_at, o.created_at) >= v_since
           and (d.order_id is not null) = p_done
           and exists (select 1 from order_items i join products pr on pr.id = i.product_id
                        where i.order_id = o.id and pr.product_type in ('good', 'combo'))
         order by coalesce(o.confirmed_at, o.created_at) desc
         limit case when p_done then 50 else 200 end) t), '[]'::jsonb) end);
end $function$;

-- Al entregar un pedido de preventa, queda entregado también en su seguimiento de entrega
create or replace function public.dispatch_mark(p_order uuid, p_note text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare o orders%rowtype; v_since timestamptz;
begin
  select * into o from orders where id = p_order;
  if not found or o.status <> 'confirmed' then raise exception 'DISPATCH_INVALID'; end if;
  if not can_dispatch(o.branch_id) then raise exception 'PERM_DENIED'; end if;
  select dispatch_since into v_since from branches where id = o.branch_id;
  if v_since is null then raise exception 'DISPATCH_OFF'; end if;
  insert into order_dispatches (order_id, org_id, branch_id, delivered_by, note)
  values (o.id, o.org_id, o.branch_id, auth.uid(), nullif(left(trim(coalesce(p_note, '')), 200), ''))
  on conflict (order_id) do nothing;
  if o.order_type = 'field_presale' then
    update orders set delivery_status = 'delivered' where id = o.id and delivery_status is distinct from 'delivered';
  end if;
end $function$;
