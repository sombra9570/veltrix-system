-- Transporte (Mixto): cada empresa decide, por rol o por persona desde el panel de permisos,
-- si registra envíos de Mensajería, fletes de Carga por viaje o las dos. Cada permiso es una sola acción:
--   transport.courier : registrar un envío de mensajería, con la tarifa de la zona de Delivery
--   transport.freight : registrar un flete de carga, con el precio del viaje
-- El envío o flete es un pedido de entrega (order_type delivery): lo reparten, cobran y rinden el efectivo
-- con lo que ya tiene Delivery (repartidores, asignación, efectivo de reparto, caja).
-- Transporte deja de usar el módulo de la distribuidora (Preventa y Autoventa no le corresponden): tiene el suyo.

-- 1. Módulo propio de transporte
alter table public.org_modules drop constraint org_modules_module_check;
alter table public.org_modules add constraint org_modules_module_check
  check (module = any (array['inventory','purchasing','finance','retail','restaurant','workshop','field_collection','distribution','transport','hr']));

delete from public.niche_modules where category = 'transport' and module = 'distribution';
insert into public.niche_modules (category, module) select 'transport', 'transport'
 where not exists (select 1 from public.niche_modules where category = 'transport' and module = 'transport');

create or replace function public.category_modules(p_cat text)
 returns text[]
 language sql
 immutable
 set search_path to 'public'
as $function$
  select case
    when p_cat in ('grocery','hardware','pharmacy','clothing','tech','auto_parts','bakery','stationery','agro') then array['retail','inventory','purchasing']
    when p_cat = 'wholesale' then array['distribution','inventory','purchasing','field_collection']
    when p_cat = 'credit_sales' then array['retail','inventory','field_collection']
    when p_cat in ('restaurant','fast_food') then array['restaurant','inventory','purchasing']
    when p_cat = 'mechanic' then array['workshop','inventory','purchasing']
    when p_cat = 'tech_repair' then array['workshop','inventory']
    when p_cat in ('beauty','health','laundry') then array['workshop','retail']
    when p_cat in ('gym','education') then array['retail','field_collection']
    when p_cat = 'lodging' then array['retail','restaurant']
    when p_cat = 'transport' then array['transport','field_collection']
    when p_cat in ('microfinance','collections') then array['field_collection','finance']
    else array[]::text[] end
$function$;

-- Transporte cobra en mostrador y rinde el efectivo de reparto: usa caja como los demás que venden
create or replace function public.company_allows_withdrawals(p_company uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select company_modules(p_company) && array['retail','distribution','transport','restaurant','workshop'];
$function$;

create or replace function public.bootstrap_company(p_company uuid, p_modules text[] default null::text[])
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare c companies%rowtype; v_branch uuid; m text;
begin
  select * into c from companies where id = p_company;
  if not found or not is_org_owner(c.org_id) then raise exception 'Sin permiso'; end if;

  -- Solo los módulos del nicho del negocio (y que permita el plan); sin lista: todos los que permita el plan
  for m in select unnest(array['inventory','purchasing','finance','retail','restaurant',
                               'workshop','field_collection','distribution','transport','hr']) loop
    continue when p_modules is not null and not (m = any(p_modules));
    begin
      insert into org_modules (org_id, module) values (c.org_id, m) on conflict do nothing;
    exception when others then null;
    end;
  end loop;

  select id into v_branch from branches where company_id = c.id and deleted_at is null order by created_at limit 1;
  if v_branch is null then
    insert into branches (org_id, company_id, code, name)
    values (c.org_id, c.id, 'PRI', case when exists (select 1 from org_modules om where om.org_id = c.org_id and om.module = 'field_collection') then 'Sucursal Principal' else 'Casa matriz' end) returning id into v_branch;
  end if;
  if not exists (select 1 from cash_registers where branch_id = v_branch) then
    insert into cash_registers (org_id, company_id, branch_id, name) values (c.org_id, c.id, v_branch, 'Caja 01');
  end if;
  if module_enabled(c.org_id, 'inventory') and not exists (select 1 from warehouses where branch_id = v_branch) then
    insert into warehouses (org_id, company_id, branch_id, name, is_default)
    values (c.org_id, c.id, v_branch, 'Almacén principal', true);
  end if;
  return v_branch;
end $function$;

create or replace function public.admin_demo_create(p_niche text, p_label text, p_kind text, p_modules text[])
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_org uuid; v_company uuid; v_branch uuid; v_plan uuid; m text; v_mods text[]; v_sc int;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  select id into v_org from organizations where is_demo and demo_niche = p_niche and deleted_at is null;
  if v_org is not null then
    if not exists (select 1 from customers where org_id = v_org) then perform admin_demo_seed(v_org); end if;
    perform admin_demo_seed_comida(v_org);
    return v_org;
  end if;

  if p_kind not in ('products', 'services') or coalesce(trim(p_label), '') = '' then raise exception 'Rubro de demostración inválido'; end if;
  v_mods := array(select distinct x from unnest(p_modules || array['finance']) x
                   where x in ('retail','inventory','purchasing','finance','restaurant','workshop','field_collection','distribution','transport','hr'));
  if array_length(v_mods, 1) is null then raise exception 'Rubro de demostración inválido'; end if;

  select id into v_plan from plans where is_active order by price_usd desc limit 1;
  if 'field_collection' = any(v_mods) and p_niche in ('collections', 'microfinance') then
    select manager_after_collectors + 1 into v_sc from street_plan where id;
  end if;

  insert into organizations (name, billing_email, plan_id, subscription_status, is_demo, demo_niche, street_collectors, uses_credit, onboarding)
  values ('Demo · ' || p_label, 'demo-' || p_niche || '@veltrix.invalid', v_plan, 'active', true, p_niche, v_sc, 'field_collection' = any(v_mods) or p_niche = 'credit_sales',
          jsonb_build_object('categories', jsonb_build_array(p_niche), 'sells', p_kind))
  returning id into v_org;
  insert into companies (org_id, legal_name, country_code, base_currency, business_type, business_categories, business_sector, created_by)
  values (v_org, 'Demo · ' || p_label, 'BO', 'BOB', p_kind, array[p_niche], 'standard', auth.uid()) returning id into v_company;
  foreach m in array v_mods loop insert into org_modules (org_id, module) values (v_org, m) on conflict do nothing; end loop;
  insert into branches (org_id, company_id, code, name) values (v_org, v_company, 'PRI', case when v_sc is not null then 'Sucursal Principal' else 'Casa matriz' end) returning id into v_branch;
  insert into cash_registers (org_id, company_id, branch_id, name) values (v_org, v_company, v_branch, 'Caja 01');
  if 'inventory' = any(v_mods) then
    insert into warehouses (org_id, company_id, branch_id, name, is_default) values (v_org, v_company, v_branch, 'Almacén principal', true);
  end if;
  perform admin_demo_seed(v_org);
  perform admin_demo_seed_comida(v_org);
  return v_org;
end $function$;

-- 2. Permisos: Mensajería y Carga por viaje
create or replace function public.transport_perm_keys()
 returns text[]
 language sql
 immutable
 set search_path to 'public'
as $function$
  select array['transport.courier', 'transport.freight'];
$function$;
revoke all on function public.transport_perm_keys() from public, anon, authenticated;

-- Roles que ven estos permisos en el panel: quienes registran envíos en mostrador y quienes los supervisan
create or replace function public.transport_offered_keys(p_role text)
 returns text[]
 language sql
 immutable
 set search_path to 'public'
as $function$
  select case when p_role in ('reception', 'cashier', 'supervisor', 'manager') then transport_perm_keys() else '{}'::text[] end;
$function$;
revoke all on function public.transport_offered_keys(text) from public, anon, authenticated;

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
    || workshop_perm_keys() || distribution_perm_keys() || transport_perm_keys();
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
    else '{}'::text[] end) || workshop_offered_keys(p_role) || distribution_offered_keys(p_role) || transport_offered_keys(p_role);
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
    when p_key = any(transport_perm_keys()) then true
    when p_role = 'manager' then perm_default_base('supervisor', p_key)
    when p_key like 'workshop.%' then workshop_perm_default(p_role, p_key)
    when p_key = 'tables.remove_item' then p_role = 'supervisor' or p_key = any(role_offered_keys(p_role))
    when p_role in ('cashier','storekeeper','accountant','director','secretary','waiter','kitchen','technician','delivery','reception')
         and p_key = any(perm_catalog()) then p_key = any(role_default_keys(p_role))
    else perm_default_base(p_role, p_key) end;
$function$;

-- 3. Datos propios del envío o flete (el pedido de entrega lleva el precio, el cobro y el reparto)
create table public.shipments (
  order_id uuid primary key references public.orders(id) on delete cascade,
  org_id uuid not null references public.organizations(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  kind text not null check (kind in ('courier', 'freight')),
  zone_id uuid references public.delivery_zones(id) on delete set null,
  pickup_address text,
  recipient_name text not null,
  recipient_phone text,
  cargo text not null,
  vehicle_plate text,
  scheduled_on date,
  payer text not null check (payer in ('sender', 'recipient', 'credit')),
  collect_on_delivery numeric(14,2) not null default 0 check (collect_on_delivery >= 0),
  created_by uuid,
  created_at timestamptz not null default now()
);
alter table public.shipments enable row level security;
create index shipments_branch_idx on public.shipments (branch_id, created_at desc);
create trigger cuenta_solo_lectura after insert or delete or update on public.shipments
  for each row execute function public.org_solo_lectura();

-- 4. Lo que necesita la pantalla Envíos en esta sucursal
create or replace function public.transport_form(p_branch uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not 'transport' = any(company_modules(b.company_id)) then raise exception 'TRANSPORT_OFF'; end if;
  if not (can_delivery(b.id, 'transport.courier') or can_delivery(b.id, 'transport.freight')) then raise exception 'PERM_DENIED'; end if;
  return jsonb_build_object(
    'delivery_on', b.delivery_enabled,
    'can', jsonb_build_object('courier', can_delivery(b.id, 'transport.courier'), 'freight', can_delivery(b.id, 'transport.freight'),
                              'credit', has_perm('sales.credit', b.id) and org_uses_credit(b.org_id)),
    'zones', coalesce((select jsonb_agg(jsonb_build_object('id', z.id, 'name', z.name, 'fee', delivery_zone_fee(z.id, null), 'eta_min', z.eta_min) order by z.name)
                         from delivery_zones z where z.branch_id = b.id and z.is_active), '[]'::jsonb));
end $function$;
revoke all on function public.transport_form(uuid) from public, anon;
grant execute on function public.transport_form(uuid) to authenticated;

-- Sucursales donde quien entra puede registrar envíos o fletes (recepción también, aunque no venda productos)
create or replace function public.transport_branches()
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', b.id, 'name', b.name, 'company', c.legal_name, 'currency', c.base_currency)
         order by c.legal_name, b.code), '[]'::jsonb)
    from branches b join companies c on c.id = b.company_id
   where b.deleted_at is null and b.is_active and c.deleted_at is null
     and 'transport' = any(company_modules(b.company_id))
     and (can_delivery(b.id, 'transport.courier') or can_delivery(b.id, 'transport.freight'));
$function$;
revoke all on function public.transport_branches() from public, anon;
grant execute on function public.transport_branches() to authenticated;

-- 5. Registrar un envío (Mensajería) o un flete (Carga por viaje).
--    Quién paga: sender (se cobra ahora en la caja de quien registra), recipient (lo cobra el repartidor al entregar)
--    o credit (a cuenta del cliente, con sus cuotas). p_uuid evita duplicados si la señal falla y se reintenta.
create or replace function public.transport_shipment_create(
  p_branch uuid, p_shipment jsonb, p_uuid uuid, p_customer uuid default null,
  p_pay_method payment_method default null, p_shift uuid default null, p_pay_uuid uuid default null,
  p_credit jsonb default null)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; ex offline_sales%rowtype; v_zone uuid;
  v_kind text := p_shipment->>'kind'; v_payer text := p_shipment->>'payer';
  v_cargo text; v_name text; v_phone text; v_drop text; v_pickup text; v_plate text; v_date date; v_notes text;
  v_price numeric; v_cur char(3); v_customer uuid; v_walk boolean; v_prod uuid; v_order uuid; v_balance numeric;
  v_count int; v_every int; v_first date;
begin
  if p_uuid is null then raise exception 'Identificador de venta faltante'; end if;
  perform pg_advisory_xact_lock(hashtextextended(p_uuid::text, 0));
  select * into ex from offline_sales where uuid = p_uuid;
  if found then
    if ex.vendor_id <> auth.uid() then raise exception 'Sin permiso'; end if;
    return ex.order_id;  -- reintento: ya quedó registrado, con su cobro
  end if;

  select * into b from branches where id = p_branch and deleted_at is null;
  if not found then raise exception 'Sucursal inexistente'; end if;
  if not 'transport' = any(company_modules(b.company_id)) then raise exception 'TRANSPORT_OFF'; end if;
  if v_kind is null or v_kind not in ('courier', 'freight') then raise exception 'SHIPMENT_INVALID'; end if;
  if not can_delivery(b.id, 'transport.' || v_kind) then
    raise exception '%', case v_kind when 'courier' then 'COURIER_OFF' else 'FREIGHT_OFF' end;
  end if;
  if not b.delivery_enabled then raise exception 'DELIVERY_OFF'; end if;
  if v_payer is null or v_payer not in ('sender', 'recipient', 'credit') then raise exception 'SHIPMENT_INVALID'; end if;

  v_cargo  := nullif(left(trim(coalesce(p_shipment->>'cargo', '')), 200), '');
  v_name   := nullif(left(trim(coalesce(p_shipment->>'recipient', '')), 120), '');
  v_phone  := nullif(left(trim(coalesce(p_shipment->>'phone', '')), 40), '');
  v_drop   := nullif(left(trim(coalesce(p_shipment->>'drop', '')), 300), '');
  v_pickup := nullif(left(trim(coalesce(p_shipment->>'pickup', '')), 300), '');
  v_notes  := nullif(left(trim(coalesce(p_shipment->>'notes', '')), 200), '');
  if v_cargo is null or v_name is null or v_drop is null then raise exception 'SHIPMENT_INCOMPLETE'; end if;

  if v_kind = 'courier' then
    -- Mensajería: la tarifa es la de la zona de Delivery, en este momento
    if coalesce(p_shipment->>'zone_id', '') !~ '^[0-9a-fA-F-]{36}$' then raise exception 'ZONE_REQUIRED'; end if;
    select id into v_zone from delivery_zones where id = (p_shipment->>'zone_id')::uuid and branch_id = b.id and is_active;
    if v_zone is null then raise exception 'ZONE_REQUIRED'; end if;
    v_price := delivery_zone_fee(v_zone, null);
  else
    -- Carga por viaje: el precio se acuerda por viaje
    if coalesce(p_shipment->>'price', '') !~ '^[0-9]+(\.[0-9]+)?$' then raise exception 'PRICE_REQUIRED'; end if;
    v_price := round((p_shipment->>'price')::numeric, 2);
    v_plate := nullif(upper(left(trim(coalesce(p_shipment->>'plate', '')), 20)), '');
    if coalesce(p_shipment->>'date', '') ~ '^\d{4}-\d{2}-\d{2}$' then v_date := (p_shipment->>'date')::date; end if;
  end if;
  if v_price is null or v_price <= 0 or v_price > 100000000 then raise exception 'PRICE_REQUIRED'; end if;

  -- Cliente de la empresa (quien envía); sin cliente, Consumidor final
  if p_customer is not null then
    select id, is_walk_in into v_customer, v_walk from customers
     where id = p_customer and company_id = b.company_id and (not is_walk_in or branch_id = b.id) and deleted_at is null;
    if v_customer is null then raise exception 'Cliente inexistente'; end if;
  end if;
  if v_payer = 'credit' then
    if v_customer is null or v_walk then raise exception 'Elija un cliente registrado'; end if;
    if not has_perm('sales.credit', b.id) then raise exception 'Tu usuario no tiene permiso para vender a crédito'; end if;
    if not org_uses_credit(b.org_id) then raise exception 'CREDIT_OFF'; end if;
    v_count := coalesce((p_credit->>'count')::int, 1);
    v_every := coalesce((p_credit->>'every_days')::int, 30);
    v_first := (p_credit->>'first_due')::date;
    if v_count < 1 or v_count > 120 then raise exception 'Número de cuotas inválido'; end if;
    if v_every < 1 or v_every > 92 then raise exception 'Frecuencia inválida'; end if;
    if v_first is null or v_first < branch_today(b.id) then raise exception 'Fecha de primera cuota inválida'; end if;
  elsif v_payer = 'sender' then
    if p_pay_method is null or p_pay_uuid is null then raise exception 'PAY_REQUIRED'; end if;
  end if;
  if v_customer is null then v_customer := walk_in_customer(b.id); end if;

  -- El servicio que se cobra: Envío o Flete (uno por empresa, no se vende desde el catálogo)
  select base_currency into v_cur from companies where id = b.company_id;
  select id into v_prod from products
   where company_id = b.company_id and sku = case v_kind when 'courier' then 'TRANSPORTE-ENVIO' else 'TRANSPORTE-FLETE' end and deleted_at is null;
  if v_prod is null then
    insert into products (org_id, company_id, sku, name, unit_price, currency, product_type, is_sellable, in_store)
    values (b.org_id, b.company_id, case v_kind when 'courier' then 'TRANSPORTE-ENVIO' else 'TRANSPORTE-FLETE' end,
            case v_kind when 'courier' then 'Envío' else 'Flete' end, 0, v_cur, 'service', false, false)
    returning id into v_prod;
  end if;

  perform ensure_default_warehouse(b.id);
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, delivery_address, notes)
  values (b.id, v_customer, auth.uid(), (case when v_payer = 'credit' then 'credit' else 'cash' end)::payment_condition,
          v_cur, 'delivery', v_drop, v_notes)
  returning id into v_order;
  insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate)
  values (b.org_id, v_order, v_prod, (case v_kind when 'courier' then 'Envío' else 'Flete' end) || ' · ' || v_cargo, 1, v_price, 0);
  if v_payer = 'credit' then
    perform generate_installments(v_order, v_count, v_every, v_first, false);
  end if;
  update orders set status = 'confirmed' where id = v_order;

  insert into shipments (order_id, org_id, branch_id, kind, zone_id, pickup_address, recipient_name, recipient_phone, cargo,
                         vehicle_plate, scheduled_on, payer, collect_on_delivery, created_by)
  values (v_order, b.org_id, b.id, v_kind, v_zone, v_pickup, v_name, v_phone, v_cargo,
          v_plate, v_date, v_payer, case when v_payer = 'recipient' then v_price else 0 end, auth.uid());
  insert into offline_sales (uuid, org_id, order_id, vendor_id, client_at) values (p_uuid, b.org_id, v_order, auth.uid(), null);

  -- Paga quien envía: el cobro va en la misma operación, en la caja de quien registra
  if v_payer = 'sender' then
    select coalesce(sum(i.amount - installment_paid(i.id)), 0) into v_balance from installments i where i.order_id = v_order;
    if v_balance > 0 then
      perform register_payment(v_customer, 'pos_counter', p_pay_method, v_balance, p_shift, null, null, p_pay_uuid, now(), v_order);
    end if;
  end if;
  return v_order;
end $function$;
revoke all on function public.transport_shipment_create(uuid, jsonb, uuid, uuid, payment_method, uuid, uuid, jsonb) from public, anon;
grant execute on function public.transport_shipment_create(uuid, jsonb, uuid, uuid, payment_method, uuid, uuid, jsonb) to authenticated;

-- 6. Delivery reparte los envíos y fletes: muestra sus datos y cobra al entregar solo lo que paga quien recibe
create or replace function public.delivery_orders_list(p_branch uuid, p_done boolean default false)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare v_mgr boolean; v_mode text; v_sku boolean;
begin
  v_mgr := can_delivery(p_branch, 'delivery.view'); v_sku := has_perm('products.see_code', p_branch);
  if not v_mgr and not has_branch_role(p_branch, '{delivery}') then raise exception 'PERM_DENIED'; end if;
  select delivery_cash_mode into v_mode from branches where id = p_branch;
  return coalesce((
    select jsonb_agg(x order by (x->>'at') desc) from (
      select jsonb_build_object(
        'id', o.id, 'at', coalesce(o.confirmed_at, o.created_at), 'address', o.delivery_address, 'notes', o.notes,
        'status', o.delivery_status, 'total', o.total_amount, 'currency', o.currency,
        'paid', coalesce((select sum(pa.amount) from payment_allocations pa join installments i on i.id = pa.installment_id where i.order_id = o.id), 0),
        'driver', (select pf.full_name from delivery_assignments da join profiles pf on pf.id = da.driver_id where da.order_id = o.id),
        'mine', exists (select 1 from delivery_assignments da where da.order_id = o.id and da.driver_id = auth.uid()),
        'eta_min', coalesce(dr.eta_min, sz.eta_min), 'lat', dr.lat, 'lng', dr.lng,
        'phone', coalesce(dr.phone, sh.recipient_phone), 'customer', coalesce(dr.customer_name, sh.recipient_name),
        'cash_mode', v_mode,
        'expected', case when sh.order_id is not null then sh.collect_on_delivery
                      when v_mode = 'none' then 0
                      when v_mode = 'fee' then coalesce(dr.fee, 0)
                      else greatest(o.total_amount - coalesce((select sum(pa.amount) from payment_allocations pa join installments i on i.id = pa.installment_id where i.order_id = o.id), 0), 0) end,
        'shipment', case when sh.order_id is not null then jsonb_build_object(
                      'kind', sh.kind, 'pickup', sh.pickup_address, 'cargo', sh.cargo, 'plate', sh.vehicle_plate,
                      'date', sh.scheduled_on, 'payer', sh.payer, 'zone', sz.name) end,
        'collected', (select jsonb_build_object('amount', dc.amount, 'status', dc.status) from delivery_cash dc where dc.order_id = o.id),
        'items', (select coalesce(jsonb_agg(jsonb_build_object('description', oi.description, 'qty', oi.qty, 'sku', case when v_sku then (select pr.sku from products pr where pr.id = oi.product_id) end) order by oi.created_at), '[]'::jsonb)
                    from order_items oi where oi.order_id = o.id and oi.kitchen_status is distinct from 'cancelled' and oi.description <> 'Envío (delivery)')) x
        from orders o left join delivery_requests dr on dr.order_id = o.id
             left join shipments sh on sh.order_id = o.id
             left join delivery_zones sz on sz.id = sh.zone_id
       where o.branch_id = p_branch and o.order_type = 'delivery' and o.status = 'confirmed' and o.deleted_at is null
         and ((not p_done and o.delivery_status in ('pending', 'dispatched')) or (p_done and o.delivery_status in ('delivered', 'failed')))
         and (v_mgr or o.delivery_status = 'pending' or exists (select 1 from delivery_assignments da where da.order_id = o.id and da.driver_id = auth.uid()))
       limit 100) t), '[]'::jsonb);
end $function$;

create or replace function public.delivery_set_status(p_order uuid, p_status text, p_collected numeric default null::numeric)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare o orders%rowtype; v_mgr boolean; v_mine boolean; v_mode text; v_max numeric; v_limit numeric; v_held numeric; v_ship numeric;
begin
  select * into o from orders where id = p_order for update;
  if not found or o.order_type <> 'delivery' or o.status <> 'confirmed' then raise exception 'DELIVERY_INVALID'; end if;
  v_mgr := can_delivery(o.branch_id, 'delivery.assign');
  if not v_mgr and not has_branch_role(o.branch_id, '{delivery}') then raise exception 'PERM_DENIED'; end if;
  select exists (select 1 from delivery_assignments where order_id = o.id and driver_id = auth.uid()) into v_mine;
  if p_status = 'dispatched' then
    if o.delivery_status <> 'pending' then raise exception 'DELIVERY_TAKEN'; end if;
    -- si ya lleva el efectivo permitido, primero debe entregarlo en caja
    select delivery_cash_limit into v_limit from branches where id = o.branch_id;
    if v_limit is not null then
      select coalesce(sum(amount), 0) into v_held from delivery_cash
       where driver_id = auth.uid() and branch_id = o.branch_id and status = 'with_driver';
      if v_held >= v_limit then raise exception 'DRIVER_CASH_LIMIT'; end if;
    end if;
    insert into delivery_assignments (order_id, org_id, branch_id, driver_id) values (o.id, o.org_id, o.branch_id, auth.uid())
      on conflict (order_id) do nothing;
    update orders set delivery_status = 'dispatched' where id = o.id;
  elsif p_status in ('delivered', 'failed') then
    if o.delivery_status <> 'dispatched' then raise exception 'DELIVERY_INVALID'; end if;
    if not v_mine and not is_branch_manager(o.branch_id) then raise exception 'PERM_DENIED'; end if;
    if p_status = 'delivered' and coalesce(p_collected, 0) > 0 then
      -- Envío o flete de transporte: se cobra solo lo que paga quien recibe
      select collect_on_delivery into v_ship from shipments where order_id = o.id;
      if found then
        v_max := v_ship;
      else
        select delivery_cash_mode into v_mode from branches where id = o.branch_id;
        if v_mode = 'none' then raise exception 'CASH_NOT_ALLOWED'; end if;
        if v_mode = 'fee' then
          select coalesce(fee, 0) into v_max from delivery_requests where order_id = o.id;
        else
          select greatest(o.total_amount - coalesce(sum(pa.amount), 0), 0) into v_max
            from installments i left join payment_allocations pa on pa.installment_id = i.id where i.order_id = o.id;
        end if;
      end if;
      if p_collected > coalesce(v_max, 0) then raise exception 'CASH_OVER_LIMIT'; end if;
      insert into delivery_cash (order_id, org_id, branch_id, driver_id, amount)
      values (o.id, o.org_id, o.branch_id, auth.uid(), round(p_collected, 2))
      on conflict (order_id) do nothing;
    end if;
    update orders set delivery_status = p_status::delivery_status where id = o.id;
  else
    raise exception 'DELIVERY_INVALID';
  end if;
end $function$;
