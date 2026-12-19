-- Hotel / Hospedaje profesional (PMS): cada regla nueva es un permiso del rol, de una sola acción.
--   1. Habitaciones y tarifas: tipos (simple, doble, suite…) con su tarifa por noche y cada habitación con su número.
--   2. Reservas con calendario: disponibilidad por fecha, sin dos estadías en la misma habitación a la vez;
--      el anticipo se cobra en la caja de quien lo recibe.
--   3. Check-in con ficha del huésped (documento, nacionalidad, procedencia): arma el registro de huéspedes
--      extranjeros para Migración (DS 1923, art. 35).
--   4. Cuenta de la habitación: noches, consumos cargados (restaurante, servicio a la habitación, minibar…),
--      anticipos y pagos. Se cierra en el check-out con su recibo; el saldo se cobra en la caja.
--   5. Limpieza y mantenimiento: estado de cada habitación (sucia, limpia, revisada, fuera de servicio),
--      con el rol Camarera de pisos; e informe de ocupación, tarifa promedio (ADR) y RevPAR.
-- La cuenta es un pedido (orders) en borrador que se confirma en el check-out: usa la caja, los cobros,
-- el inventario y el recibo que ya existen, como la orden de trabajo del taller.

-- 1. Módulo propio de hospedaje
alter table public.org_modules drop constraint org_modules_module_check;
alter table public.org_modules add constraint org_modules_module_check
  check (module = any (array['inventory','purchasing','finance','retail','restaurant','workshop','field_collection','distribution','transport','lodging','hr']));

insert into public.niche_modules (category, module) select 'lodging', 'lodging'
 where not exists (select 1 from public.niche_modules where category = 'lodging' and module = 'lodging');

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
    when p_cat = 'lodging' then array['lodging','retail','restaurant']
    when p_cat = 'transport' then array['transport','field_collection']
    when p_cat in ('microfinance','collections') then array['field_collection','finance']
    else array[]::text[] end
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
                               'workshop','field_collection','distribution','transport','lodging','hr']) loop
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
                   where x in ('retail','inventory','purchasing','finance','restaurant','workshop','field_collection','distribution','transport','lodging','hr'));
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

-- Las cuentas que ya son hotel reciben su módulo
insert into public.org_modules (org_id, module)
select distinct c.org_id, 'lodging' from public.companies c
 where 'lodging' = any(c.business_categories) and c.deleted_at is null
on conflict do nothing;

-- 2. Rol Camarera de pisos (housekeeping): solo en hotel
insert into public.rubro_roles (category, role) select 'lodging', 'housekeeping'
 where not exists (select 1 from public.rubro_roles where category = 'lodging' and role = 'housekeeping');

create or replace function public.role_module_ok(p_org uuid, p_roles app_role[])
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select not exists (
    select 1 from unnest(coalesce(p_roles,'{}')) r
    where r::text in ('cashier','vendor','waiter','kitchen','technician','storekeeper','reception','delivery','collector','supervisor','housekeeping')
      and not role_in_org_rubros(p_org, r::text));
$function$;

create or replace function public.org_add_team_role(p_org uuid, p_role text)
 returns text[]
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare cur text[]; lim int; ok boolean;
begin
  if not is_org_owner(p_org) then raise exception 'Solo el administrador activa roles'; end if;
  if p_role not in ('supervisor','manager','cashier','vendor','collector','waiter','kitchen','technician','storekeeper','accountant','reception','delivery','housekeeping') then
    raise exception 'ROLE_NOT_IN_NICHE';
  end if;
  if p_role = 'delivery' and (module_enabled(p_org,'retail') or module_enabled(p_org,'restaurant') or module_enabled(p_org,'distribution'))
     and role_in_org_rubros(p_org, 'delivery')
     and not org_delivery_on(p_org) then
    raise exception 'ROLE_NEEDS_DELIVERY';
  end if;
  ok := role_in_org_rubros(p_org, p_role);
  if not ok then raise exception 'ROLE_NOT_IN_NICHE'; end if;
  if not role_plan_ok(p_org, array[p_role::app_role]) then raise exception 'ROLE_NOT_IN_PLAN'; end if;
  select coalesce(array(select jsonb_array_elements_text(o.onboarding->'roles')), '{}'), p.max_roles into cur, lim
    from organizations o join plans p on p.id = o.plan_id where o.id = p_org;
  if p_role = any(cur) then return cur; end if;
  if lim is not null and org_roles_used(p_org, null, array[p_role::app_role]) > lim then
    raise exception 'PLAN_ROLES_LIMIT:%:%', lim, array_to_string(org_roles_in_use(p_org), ',');
  end if;
  cur := cur || p_role;
  update organizations set onboarding = jsonb_set(coalesce(onboarding,'{}'::jsonb), '{roles}', to_jsonb(cur)), updated_at = now() where id = p_org;
  insert into audit_log(org_id, table_name, row_id, action, actor_id, new_data)
    values (p_org, 'organizations', p_org, 'add_team_role', auth.uid(), jsonb_build_object('role', p_role));
  return cur;
end $function$;

-- 3. Permisos del hotel (cada uno, una sola acción)
create or replace function public.hotel_perm_keys()
 returns text[]
 language sql
 immutable
 set search_path to 'public'
as $function$
  select array['hotel.rooms', 'hotel.reserve', 'hotel.cancel', 'hotel.deposit', 'hotel.checkin', 'hotel.checkout',
               'hotel.charge', 'hotel.charge_remove', 'hotel.rate', 'hotel.housekeeping', 'hotel.inspect',
               'hotel.out_of_service', 'hotel.guest_register', 'hotel.reports'];
$function$;
revoke all on function public.hotel_perm_keys() from public, anon, authenticated;

create or replace function public.hotel_offered_keys(p_role text)
 returns text[]
 language sql
 immutable
 set search_path to 'public'
as $function$
  select case p_role
    when 'supervisor' then hotel_perm_keys()
    when 'manager' then hotel_perm_keys()
    when 'reception' then array['hotel.reserve', 'hotel.cancel', 'hotel.deposit', 'hotel.checkin', 'hotel.checkout', 'hotel.charge',
                                'hotel.charge_remove', 'hotel.rate', 'hotel.housekeeping', 'hotel.inspect', 'hotel.guest_register', 'hotel.reports']
    when 'cashier' then array['hotel.deposit', 'hotel.checkout', 'hotel.charge', 'hotel.charge_remove']
    when 'waiter' then array['hotel.charge']
    when 'housekeeping' then array['hotel.housekeeping', 'hotel.inspect', 'hotel.out_of_service']
    when 'technician' then array['hotel.housekeeping', 'hotel.out_of_service']
    when 'accountant' then array['hotel.reports', 'hotel.guest_register']
    when 'director' then array['hotel.reports', 'hotel.guest_register']
    when 'secretary' then array['hotel.reports']
    else '{}'::text[] end;
$function$;
revoke all on function public.hotel_offered_keys(text) from public, anon, authenticated;

-- Lo que trae cada rol de entrada (el administrador lo cambia en Permisos)
create or replace function public.hotel_perm_default(p_role text, p_key text)
 returns boolean
 language sql
 immutable
 set search_path to 'public'
as $function$
  select case p_role
    when 'supervisor' then true
    when 'manager' then true
    when 'reception' then p_key in ('hotel.reserve', 'hotel.deposit', 'hotel.checkin', 'hotel.checkout', 'hotel.charge', 'hotel.housekeeping', 'hotel.guest_register')
    when 'cashier' then p_key in ('hotel.deposit', 'hotel.checkout', 'hotel.charge')
    when 'waiter' then p_key = 'hotel.charge'
    when 'housekeeping' then p_key in ('hotel.housekeeping', 'hotel.out_of_service')
    when 'technician' then p_key = 'hotel.out_of_service'
    when 'accountant' then p_key in ('hotel.reports', 'hotel.guest_register')
    when 'director' then p_key in ('hotel.reports', 'hotel.guest_register')
    when 'secretary' then p_key = 'hotel.reports'
    else false end;
$function$;
revoke all on function public.hotel_perm_default(text, text) from public, anon, authenticated;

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
    || workshop_perm_keys() || distribution_perm_keys() || transport_perm_keys() || retail_perm_keys() || pharmacy_perm_keys() || hotel_perm_keys();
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
    else '{}'::text[] end) || workshop_offered_keys(p_role) || distribution_offered_keys(p_role) || transport_offered_keys(p_role) || retail_offered_keys(p_role) || pharmacy_offered_keys(p_role) || hotel_offered_keys(p_role);
$function$;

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
    when p_key = any(hotel_perm_keys()) then hotel_perm_default(p_role, p_key)
    when p_key = 'sales.quote' then true
    when p_key = 'sales.wholesale_price' then p_role in ('supervisor', 'manager')
    when p_key in ('sales.controlled', 'inv.controlled_book') then p_role in ('supervisor', 'manager')
    when p_key = 'inv.lot_block' then p_role in ('storekeeper', 'supervisor', 'manager')
    when p_role = 'manager' then perm_default_base('supervisor', p_key)
    when p_key like 'workshop.%' then workshop_perm_default(p_role, p_key)
    when p_key = 'tables.remove_item' then p_role = 'supervisor' or p_key = any(role_offered_keys(p_role))
    when p_role in ('cashier','storekeeper','accountant','director','secretary','waiter','kitchen','technician','delivery','reception','housekeeping')
         and p_key = any(perm_catalog()) then p_key = any(role_default_keys(p_role))
    else perm_default_base(p_role, p_key) end;
$function$;

create or replace function public.permissions_admin(p_org uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare v_roles text[] := array['manager','supervisor','cashier','vendor','collector','waiter','kitchen','technician','storekeeper','accountant','director','secretary','reception','delivery','housekeeping'];
begin
  if not (is_org_owner(p_org) or is_platform_admin() or (street_org(p_org) and org_delegate_can(p_org, 'perms.manage'))) then raise exception 'Sin permiso'; end if;
  return jsonb_build_object(
    'keys', to_jsonb(perm_catalog()),
    'offered', (select jsonb_object_agg(r, to_jsonb(role_offered_keys(r))) from unnest(v_roles) r),
    'roles', (select jsonb_object_agg(r, (select jsonb_object_agg(k,
                coalesce((o.role_permissions->r->>k)::boolean, case when r = 'manager' and o.street_collectors is not null then manager_street_default(k) when r = 'supervisor' and o.street_collectors is not null and k = 'collector.delete_expenses' then false else perm_default(r, k) end)) from unnest(perm_catalog()) k))
              from unnest(v_roles) r, organizations o where o.id = p_org),
    'users', (select coalesce(jsonb_agg(jsonb_build_object(
                'membership_id', m.id, 'name', p.full_name, 'role', m.role, 'branch', b.name,
                'permissions', m.permissions) order by p.full_name, m.role), '[]'::jsonb)
                from memberships m
                join profiles p on p.id = m.user_id
                left join branches b on b.id = m.branch_id
               where m.org_id = p_org and m.is_active and m.deleted_at is null
                 and m.role <> 'owner')
  );
end $function$;

-- 4. Habitaciones, tarifas, estadías, huéspedes y la cuenta
create table public.hotel_room_types (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  name text not null check (length(trim(name)) between 1 and 60),
  capacity integer not null default 2 check (capacity between 1 and 20),
  rate numeric(12,2) not null check (rate >= 0),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  deleted_at timestamptz
);
create unique index hotel_room_types_name_uq on public.hotel_room_types (branch_id, lower(trim(name))) where deleted_at is null;

create table public.hotel_rooms (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  room_type_id uuid not null references public.hotel_room_types(id),
  number text not null check (length(trim(number)) between 1 and 12),
  floor text check (floor is null or length(floor) <= 20),
  -- Limpieza y mantenimiento: sucia, limpia, revisada (por supervisión) o fuera de servicio
  hk_status text not null default 'clean' check (hk_status in ('dirty', 'clean', 'inspected', 'out_of_service')),
  hk_note text check (hk_note is null or length(hk_note) <= 300),
  hk_at timestamptz,
  hk_by uuid,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  deleted_at timestamptz
);
create unique index hotel_rooms_number_uq on public.hotel_rooms (branch_id, lower(trim(number))) where deleted_at is null;

create table public.hotel_stays (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  room_id uuid not null references public.hotel_rooms(id),
  customer_id uuid not null references public.customers(id),
  order_id uuid not null unique references public.orders(id),
  status text not null default 'reserved' check (status in ('reserved', 'in_house', 'checked_out', 'cancelled', 'no_show')),
  arrival date not null,
  departure date not null,
  adults integer not null default 1 check (adults between 1 and 20),
  children integer not null default 0 check (children between 0 and 20),
  rate numeric(12,2) not null check (rate >= 0),
  channel text not null default 'phone' check (channel in ('walk_in', 'phone', 'message', 'web', 'agency')),
  notes text check (notes is null or length(notes) <= 500),
  checked_in_at timestamptz, checked_in_by uuid,
  checked_out_at timestamptz, checked_out_by uuid,
  cancelled_at timestamptz, cancelled_by uuid,
  cancel_reason text check (cancel_reason is null or length(cancel_reason) <= 200),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  check (departure > arrival),
  check (departure - arrival <= 365)
);
create index hotel_stays_room_idx on public.hotel_stays (room_id, arrival, departure) where status in ('reserved', 'in_house');
create index hotel_stays_branch_idx on public.hotel_stays (branch_id, arrival);

-- Ficha de cada huésped (registro de pasajeros; el de extranjeros va a Migración)
create table public.hotel_guests (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  stay_id uuid not null references public.hotel_stays(id) on delete cascade,
  is_primary boolean not null default false,
  full_name text not null check (length(trim(full_name)) between 1 and 120),
  doc_type text not null check (doc_type in ('ci', 'passport', 'dni', 'other')),
  doc_number text not null check (length(trim(doc_number)) between 1 and 30),
  nationality text not null check (nationality ~ '^[A-Z]{2}$'),
  birth_date date,
  profession text check (profession is null or length(profession) <= 60),
  origin text check (origin is null or length(origin) <= 80),
  destination text check (destination is null or length(destination) <= 80),
  phone text check (phone is null or length(phone) <= 30),
  created_at timestamptz not null default now()
);
create index hotel_guests_stay_idx on public.hotel_guests (stay_id);

-- Anticipos cobrados en caja para una estadía (se aplican a la cuenta en el check-out)
create table public.hotel_stay_deposits (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  stay_id uuid not null references public.hotel_stays(id) on delete cascade,
  payment_id uuid not null unique references public.payments(id),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create index hotel_stay_deposits_stay_idx on public.hotel_stay_deposits (stay_id);

-- Pedidos del restaurante o del servicio a la habitación cargados a la cuenta de la habitación
create table public.hotel_stay_orders (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  stay_id uuid not null references public.hotel_stays(id) on delete cascade,
  order_id uuid not null unique references public.orders(id),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create index hotel_stay_orders_stay_idx on public.hotel_stay_orders (stay_id);

do $t$
declare t text;
begin
  foreach t in array array['hotel_room_types', 'hotel_rooms', 'hotel_stays', 'hotel_guests', 'hotel_stay_deposits', 'hotel_stay_orders'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create trigger %I before insert or update of branch_id on public.%I for each row execute function public.fill_scope_from_branch()', t || '_scope', t);
    execute format('create trigger cuenta_solo_lectura after insert or delete or update on public.%I for each row execute function public.org_solo_lectura()', t);
  end loop;
  foreach t in array array['hotel_room_types', 'hotel_rooms', 'hotel_stays'] loop
    execute format('create trigger %I after insert or delete or update on public.%I for each row execute function public.audit_row()', t || '_audit', t);
  end loop;
end $t$;

-- 5. Reglas comunes
create or replace function public._hotel_branch(p_branch uuid)
 returns public.branches
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not 'lodging' = any(company_modules(b.company_id)) then raise exception 'HOTEL_OFF'; end if;
  return b;
end $function$;
revoke all on function public._hotel_branch(uuid) from public, anon, authenticated;

create or replace function public._hotel_need(p_branch uuid, p_key text)
 returns public.branches
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _hotel_branch(p_branch);
  if not has_perm(p_key, b.id) then raise exception 'PERM_DENIED'; end if;
  return b;
end $function$;
revoke all on function public._hotel_need(uuid, text) from public, anon, authenticated;

-- Ve el hotel de la sucursal quien tiene al menos un permiso del hotel ahí
create or replace function public._hotel_see(p_branch uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select exists (select 1 from unnest(hotel_perm_keys()) k where has_perm(k, p_branch));
$function$;
revoke all on function public._hotel_see(uuid) from public, anon, authenticated;

create or replace function public._hotel_stay(p_stay uuid, p_key text)
 returns public.hotel_stays
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare s hotel_stays%rowtype;
begin
  select * into s from hotel_stays where id = p_stay for update;
  if not found then raise exception 'STAY_NOT_FOUND'; end if;
  perform _hotel_need(s.branch_id, p_key);
  return s;
end $function$;
revoke all on function public._hotel_stay(uuid, text) from public, anon, authenticated;

-- Una habitación no tiene dos estadías a la vez (se llama con la habitación bloqueada)
create or replace function public._hotel_room_free(p_room uuid, p_arrival date, p_departure date, p_except uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select not exists (select 1 from hotel_stays s
                      where s.room_id = p_room and s.status in ('reserved', 'in_house')
                        and s.id is distinct from p_except
                        and s.arrival < p_departure and p_arrival < s.departure);
$function$;
revoke all on function public._hotel_room_free(uuid, date, date, uuid) from public, anon, authenticated;

create or replace function public._hotel_lock_room(p_room uuid, p_branch uuid)
 returns public.hotel_rooms
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare r hotel_rooms%rowtype;
begin
  select * into r from hotel_rooms where id = p_room and branch_id = p_branch and deleted_at is null for update;
  if not found then raise exception 'ROOM_NOT_FOUND'; end if;
  return r;
end $function$;
revoke all on function public._hotel_lock_room(uuid, uuid) from public, anon, authenticated;

-- Anticipos vigentes de una estadía (sin los devueltos)
create or replace function public.hotel_deposit_total(p_stay uuid)
 returns numeric
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(sum(p.amount), 0) from hotel_stay_deposits d join payments p on p.id = d.payment_id
   where d.stay_id = p_stay and not exists (select 1 from payments r where r.reverses_payment_id = p.id);
$function$;
revoke all on function public.hotel_deposit_total(uuid) from public, anon, authenticated;

-- Pedidos de la cuenta: el de la estadía primero y después los cargados, en orden
create or replace function public._hotel_folio_orders(p_stay uuid)
 returns table(order_id uuid, pos integer)
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select s.order_id, 0 from hotel_stays s where s.id = p_stay
  union all
  select so.order_id, (row_number() over (order by so.created_at))::int from hotel_stay_orders so where so.stay_id = p_stay;
$function$;
revoke all on function public._hotel_folio_orders(uuid) from public, anon, authenticated;

-- Aplica un cobro a las cuotas de la cuenta del mismo cliente (la de la estadía primero); devuelve lo que no se aplicó.
-- Un cobro solo se aplica a cuotas de su cliente: un pedido del restaurante a nombre de otro cliente lleva su propio cobro.
create or replace function public._hotel_allocate(p_stay uuid, p_payment uuid, p_amount numeric)
 returns numeric
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_left numeric := p_amount; v_take numeric; i record;
begin
  for i in select ins.id, ins.amount - installment_paid(ins.id) as bal
             from _hotel_folio_orders(p_stay) f
             join orders o on o.id = f.order_id and o.status = 'confirmed'
             join installments ins on ins.order_id = o.id
            where ins.customer_id = (select customer_id from payments where id = p_payment)
            order by f.pos, ins.number
              for update of ins loop
    exit when v_left <= 0;
    continue when i.bal <= 0;
    v_take := least(v_left, i.bal);
    insert into payment_allocations (payment_id, installment_id, amount) values (p_payment, i.id, v_take);
    v_left := v_left - v_take;
  end loop;
  return v_left;
end $function$;
revoke all on function public._hotel_allocate(uuid, uuid, numeric) from public, anon, authenticated;

-- Saldo de la cuenta cerrada
create or replace function public.hotel_folio_balance(p_stay uuid)
 returns numeric
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(sum(ins.amount - installment_paid(ins.id)), 0)
    from _hotel_folio_orders(p_stay) f
    join orders o on o.id = f.order_id and o.status = 'confirmed'
    join installments ins on ins.order_id = o.id;
$function$;
revoke all on function public.hotel_folio_balance(uuid) from public, anon, authenticated;

-- 6. Habitaciones y tarifas (permiso "Configurar habitaciones y tarifas")
create or replace function public.hotel_room_type_save(p_id uuid, p_branch uuid, p_name text, p_capacity integer, p_rate numeric)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid := p_id; v_name text := nullif(trim(coalesce(p_name, '')), '');
begin
  b := _hotel_need(p_branch, 'hotel.rooms');
  if v_name is null then raise exception 'ROOM_TYPE_NAME'; end if;
  if p_rate is null or p_rate < 0 then raise exception 'Precio inválido'; end if;
  if exists (select 1 from hotel_room_types where branch_id = b.id and deleted_at is null and lower(trim(name)) = lower(v_name) and id is distinct from p_id) then
    raise exception 'ROOM_TYPE_EXISTS';
  end if;
  if v_id is null then
    insert into hotel_room_types (branch_id, name, capacity, rate) values (b.id, left(v_name, 60), coalesce(p_capacity, 2), round(p_rate, 2))
    returning id into v_id;
  else
    update hotel_room_types set name = left(v_name, 60), capacity = coalesce(p_capacity, capacity), rate = round(p_rate, 2)
     where id = v_id and branch_id = b.id and deleted_at is null;
    if not found then raise exception 'ROOM_TYPE_NOT_FOUND'; end if;
  end if;
  return v_id;
end $function$;
revoke all on function public.hotel_room_type_save(uuid, uuid, text, integer, numeric) from public, anon;
grant execute on function public.hotel_room_type_save(uuid, uuid, text, integer, numeric) to authenticated;

create or replace function public.hotel_room_type_remove(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare t hotel_room_types%rowtype;
begin
  select * into t from hotel_room_types where id = p_id and deleted_at is null;
  if not found then raise exception 'ROOM_TYPE_NOT_FOUND'; end if;
  perform _hotel_need(t.branch_id, 'hotel.rooms');
  if exists (select 1 from hotel_rooms where room_type_id = t.id and deleted_at is null) then raise exception 'ROOM_TYPE_IN_USE'; end if;
  update hotel_room_types set deleted_at = now() where id = t.id;
end $function$;
revoke all on function public.hotel_room_type_remove(uuid) from public, anon;
grant execute on function public.hotel_room_type_remove(uuid) to authenticated;

create or replace function public.hotel_room_save(p_id uuid, p_branch uuid, p_type uuid, p_number text, p_floor text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid := p_id; v_num text := nullif(trim(coalesce(p_number, '')), '');
begin
  b := _hotel_need(p_branch, 'hotel.rooms');
  if v_num is null or length(v_num) > 12 then raise exception 'ROOM_NUMBER'; end if;
  if not exists (select 1 from hotel_room_types where id = p_type and branch_id = b.id and deleted_at is null) then raise exception 'ROOM_TYPE_NOT_FOUND'; end if;
  if exists (select 1 from hotel_rooms where branch_id = b.id and deleted_at is null and lower(trim(number)) = lower(v_num) and id is distinct from p_id) then
    raise exception 'ROOM_EXISTS';
  end if;
  if v_id is null then
    insert into hotel_rooms (branch_id, room_type_id, number, floor) values (b.id, p_type, v_num, nullif(left(trim(coalesce(p_floor, '')), 20), ''))
    returning id into v_id;
  else
    update hotel_rooms set room_type_id = p_type, number = v_num, floor = nullif(left(trim(coalesce(p_floor, '')), 20), '')
     where id = v_id and branch_id = b.id and deleted_at is null;
    if not found then raise exception 'ROOM_NOT_FOUND'; end if;
  end if;
  return v_id;
end $function$;
revoke all on function public.hotel_room_save(uuid, uuid, uuid, text, text) from public, anon;
grant execute on function public.hotel_room_save(uuid, uuid, uuid, text, text) to authenticated;

create or replace function public.hotel_room_remove(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare r hotel_rooms%rowtype;
begin
  select * into r from hotel_rooms where id = p_id and deleted_at is null for update;
  if not found then raise exception 'ROOM_NOT_FOUND'; end if;
  perform _hotel_need(r.branch_id, 'hotel.rooms');
  if exists (select 1 from hotel_stays where room_id = r.id and status in ('reserved', 'in_house')) then raise exception 'ROOM_HAS_STAYS'; end if;
  update hotel_rooms set deleted_at = now() where id = r.id;
end $function$;
revoke all on function public.hotel_room_remove(uuid) from public, anon;
grant execute on function public.hotel_room_remove(uuid) to authenticated;

-- 7. Limpieza y mantenimiento: cada cambio de estado es su permiso
--    sucia ↔ limpia: "Limpieza de habitaciones" · revisada: "Revisar habitaciones" · fuera de servicio (y de vuelta): "Fuera de servicio"
create or replace function public.hotel_room_status(p_room uuid, p_status text, p_note text default null)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare r hotel_rooms%rowtype; v_key text;
begin
  select * into r from hotel_rooms where id = p_room and deleted_at is null for update;
  if not found then raise exception 'ROOM_NOT_FOUND'; end if;
  if p_status not in ('dirty', 'clean', 'inspected', 'out_of_service') then raise exception 'ROOM_STATUS'; end if;
  v_key := case when p_status = 'out_of_service' or r.hk_status = 'out_of_service' then 'hotel.out_of_service'
                when p_status = 'inspected' then 'hotel.inspect'
                else 'hotel.housekeeping' end;
  perform _hotel_need(r.branch_id, v_key);
  if p_status = 'inspected' and r.hk_status <> 'clean' then raise exception 'ROOM_NOT_CLEAN'; end if;
  if p_status = 'out_of_service' then
    if coalesce(trim(p_note), '') = '' then raise exception 'ROOM_OOS_NOTE'; end if;
    if exists (select 1 from hotel_stays where room_id = r.id and status = 'in_house') then raise exception 'ROOM_OCCUPIED'; end if;
  end if;
  update hotel_rooms set hk_status = p_status,
         hk_note = case when p_status = 'out_of_service' then left(trim(p_note), 300) else nullif(left(trim(coalesce(p_note, '')), 300), '') end,
         hk_at = now(), hk_by = auth.uid()
   where id = r.id;
end $function$;
revoke all on function public.hotel_room_status(uuid, text, text) from public, anon;
grant execute on function public.hotel_room_status(uuid, text, text) to authenticated;

-- 8. Reservas (calendario y disponibilidad)
--    p_rate: la tarifa de la estadía; distinta a la del tipo de habitación pide "Cambiar la tarifa".
--    p_customer: un cliente ya registrado; si no, se busca o crea por su teléfono.
create or replace function public.hotel_reserve(
  p_branch uuid, p_room uuid, p_arrival date, p_departure date, p_name text, p_phone text,
  p_adults integer default 1, p_children integer default 0, p_channel text default 'phone',
  p_notes text default null, p_rate numeric default null, p_customer uuid default null)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; r hotel_rooms%rowtype; v_type_rate numeric; v_rate numeric; v_cust uuid; v_order uuid; v_id uuid; v_cur char(3);
begin
  b := _hotel_need(p_branch, 'hotel.reserve');
  r := _hotel_lock_room(p_room, b.id);
  if r.hk_status = 'out_of_service' then raise exception 'ROOM_OUT_OF_SERVICE'; end if;
  if p_arrival is null or p_departure is null or p_departure <= p_arrival then raise exception 'STAY_DATES'; end if;
  if p_arrival < branch_today(b.id) then raise exception 'STAY_PAST'; end if;
  if p_departure - p_arrival > 365 then raise exception 'STAY_DATES'; end if;
  if not _hotel_room_free(r.id, p_arrival, p_departure, null) then raise exception 'ROOM_TAKEN'; end if;
  select rate into v_type_rate from hotel_room_types where id = r.room_type_id;
  v_rate := round(coalesce(p_rate, v_type_rate), 2);
  if v_rate < 0 then raise exception 'Precio inválido'; end if;
  if v_rate <> v_type_rate and not has_perm('hotel.rate', b.id) then raise exception 'PERM_DENIED'; end if;
  if p_customer is not null then
    select id into v_cust from customers where id = p_customer and company_id = b.company_id and deleted_at is null;
    if v_cust is null then raise exception 'Cliente inexistente'; end if;
  else
    if coalesce(trim(p_name), '') = '' then raise exception 'STAY_GUEST_NAME'; end if;
    v_cust := customer_by_phone(b.id, p_name, p_phone, null);
  end if;
  select base_currency into v_cur from companies where id = b.company_id;
  -- La cuenta de la habitación: un pedido en borrador que se confirma en el check-out
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, notes)
  values (b.id, v_cust, auth.uid(), 'cash', v_cur, 'counter', 'Hab. ' || r.number)
  returning id into v_order;
  insert into hotel_stays (branch_id, room_id, customer_id, order_id, arrival, departure, adults, children, rate, channel, notes)
  values (b.id, r.id, v_cust, v_order, p_arrival, p_departure, coalesce(p_adults, 1), coalesce(p_children, 0), v_rate,
          coalesce(p_channel, 'phone'), nullif(left(trim(coalesce(p_notes, '')), 500), ''))
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.hotel_reserve(uuid, uuid, date, date, text, text, integer, integer, text, text, numeric, uuid) from public, anon;
grant execute on function public.hotel_reserve(uuid, uuid, date, date, text, text, integer, integer, text, text, numeric, uuid) to authenticated;

-- Cambiar fechas, habitación o personas de una reserva; en una estadía en curso: alargarla o cambiar de habitación
create or replace function public.hotel_stay_update(
  p_stay uuid, p_room uuid, p_arrival date, p_departure date, p_adults integer, p_children integer, p_notes text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare s hotel_stays%rowtype; r hotel_rooms%rowtype; v_arrival date;
begin
  s := _hotel_stay(p_stay, 'hotel.reserve');
  if s.status not in ('reserved', 'in_house') then raise exception 'STAY_CLOSED'; end if;
  v_arrival := case when s.status = 'in_house' then s.arrival else coalesce(p_arrival, s.arrival) end;
  if p_departure is null or p_departure <= v_arrival or p_departure - v_arrival > 365 then raise exception 'STAY_DATES'; end if;
  if s.status = 'reserved' and v_arrival < branch_today(s.branch_id) then raise exception 'STAY_PAST'; end if;
  if s.status = 'in_house' and p_departure < branch_today(s.branch_id) then raise exception 'STAY_DATES'; end if;
  r := _hotel_lock_room(coalesce(p_room, s.room_id), s.branch_id);
  if r.id <> s.room_id then
    perform _hotel_lock_room(s.room_id, s.branch_id);
    if r.hk_status = 'out_of_service' then raise exception 'ROOM_OUT_OF_SERVICE'; end if;
    if s.status = 'in_house' and r.hk_status not in ('clean', 'inspected') then raise exception 'ROOM_NOT_READY'; end if;
  end if;
  if not _hotel_room_free(r.id, v_arrival, p_departure, s.id) then raise exception 'ROOM_TAKEN'; end if;
  -- Cambio de habitación con el huésped adentro: la que deja queda para limpiar
  if r.id <> s.room_id and s.status = 'in_house' then
    update hotel_rooms set hk_status = 'dirty', hk_at = now(), hk_by = auth.uid() where id = s.room_id;
  end if;
  update hotel_stays set room_id = r.id, arrival = v_arrival, departure = p_departure,
         adults = coalesce(p_adults, adults), children = coalesce(p_children, children),
         notes = nullif(left(trim(coalesce(p_notes, '')), 500), '')
   where id = s.id;
  update orders set notes = 'Hab. ' || r.number where id = s.order_id and status = 'draft';
end $function$;
revoke all on function public.hotel_stay_update(uuid, uuid, date, date, integer, integer, text) from public, anon;
grant execute on function public.hotel_stay_update(uuid, uuid, date, date, integer, integer, text) to authenticated;

create or replace function public.hotel_set_rate(p_stay uuid, p_rate numeric)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare s hotel_stays%rowtype;
begin
  s := _hotel_stay(p_stay, 'hotel.rate');
  if s.status not in ('reserved', 'in_house') then raise exception 'STAY_CLOSED'; end if;
  if p_rate is null or p_rate < 0 then raise exception 'Precio inválido'; end if;
  update hotel_stays set rate = round(p_rate, 2) where id = s.id;
end $function$;
revoke all on function public.hotel_set_rate(uuid, numeric) from public, anon;
grant execute on function public.hotel_set_rate(uuid, numeric) to authenticated;

-- 9. Anticipo: se cobra en la caja abierta de quien lo recibe; p_uuid evita cobrarlo dos veces
create or replace function public.hotel_deposit(p_stay uuid, p_method payment_method, p_amount numeric, p_uuid uuid)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare s hotel_stays%rowtype; sh register_shifts%rowtype; v_pay uuid; v_cur char(3);
begin
  if p_uuid is not null then
    select id into v_pay from payments where offline_uuid = p_uuid;
    if v_pay is not null then return v_pay; end if;
  end if;
  s := _hotel_stay(p_stay, 'hotel.deposit');
  if s.status not in ('reserved', 'in_house') then raise exception 'STAY_CLOSED'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Monto inválido'; end if;
  sh := my_open_shift();
  if sh.id is null or sh.branch_id <> s.branch_id then raise exception 'Necesita un turno de caja abierto propio en esta sucursal'; end if;
  select base_currency into v_cur from companies where id = s.company_id;
  insert into payments (branch_id, customer_id, origin_type, shift_id, collected_by, method, amount, currency, custody_status, offline_uuid, collected_at)
  values (s.branch_id, s.customer_id, 'pos_counter', sh.id, auth.uid(), p_method, round(p_amount, 2), v_cur,
          (case when p_method <> 'cash' then 'direct_to_account' else 'in_register' end)::custody_status, p_uuid, now())
  returning id into v_pay;
  insert into hotel_stay_deposits (branch_id, stay_id, payment_id) values (s.branch_id, s.id, v_pay);
  return v_pay;
end $function$;
revoke all on function public.hotel_deposit(uuid, payment_method, numeric, uuid) from public, anon;
grant execute on function public.hotel_deposit(uuid, payment_method, numeric, uuid) to authenticated;

-- 10. Check-in con la ficha de cada huésped (también corrige las fichas de una estadía en curso).
--     p_guests: [{full_name, doc_type, doc_number, nationality, birth_date, profession, origin, destination, phone}], el primero es el titular.
create or replace function public.hotel_checkin(p_stay uuid, p_guests jsonb)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare s hotel_stays%rowtype; r hotel_rooms%rowtype; g jsonb; v_today date; n int := 0;
begin
  s := _hotel_stay(p_stay, 'hotel.checkin');
  if s.status not in ('reserved', 'in_house') then raise exception 'STAY_CLOSED'; end if;
  if jsonb_typeof(p_guests) <> 'array' or jsonb_array_length(p_guests) = 0 then raise exception 'GUEST_REQUIRED'; end if;
  if jsonb_array_length(p_guests) > 20 then raise exception 'GUEST_REQUIRED'; end if;
  for g in select * from jsonb_array_elements(p_guests) loop
    if coalesce(trim(g->>'full_name'), '') = '' or coalesce(trim(g->>'doc_number'), '') = ''
       or coalesce(g->>'nationality', '') !~ '^[A-Za-z]{2}$' or coalesce(g->>'doc_type', '') not in ('ci', 'passport', 'dni', 'other') then
      raise exception 'GUEST_INCOMPLETE';
    end if;
  end loop;
  if s.status = 'reserved' then
    v_today := branch_today(s.branch_id);
    if s.arrival > v_today then raise exception 'STAY_NOT_TODAY'; end if;
    if s.departure <= v_today then raise exception 'STAY_DATES'; end if;
    r := _hotel_lock_room(s.room_id, s.branch_id);
    if r.hk_status not in ('clean', 'inspected') then raise exception 'ROOM_NOT_READY'; end if;
    if exists (select 1 from hotel_stays x where x.room_id = r.id and x.status = 'in_house' and x.id <> s.id) then raise exception 'ROOM_OCCUPIED'; end if;
    -- Llegó después de la fecha reservada: la estadía empieza hoy
    update hotel_stays set status = 'in_house', arrival = v_today, checked_in_at = now(), checked_in_by = auth.uid() where id = s.id;
  end if;
  delete from hotel_guests where stay_id = s.id;
  for g in select * from jsonb_array_elements(p_guests) loop
    n := n + 1;
    insert into hotel_guests (branch_id, stay_id, is_primary, full_name, doc_type, doc_number, nationality, birth_date, profession, origin, destination, phone)
    values (s.branch_id, s.id, n = 1, left(trim(g->>'full_name'), 120), g->>'doc_type', left(trim(g->>'doc_number'), 30), upper(g->>'nationality'),
            nullif(g->>'birth_date', '')::date, nullif(left(trim(coalesce(g->>'profession', '')), 60), ''),
            nullif(left(trim(coalesce(g->>'origin', '')), 80), ''), nullif(left(trim(coalesce(g->>'destination', '')), 80), ''),
            nullif(left(trim(coalesce(g->>'phone', '')), 30), ''));
  end loop;
end $function$;
revoke all on function public.hotel_checkin(uuid, jsonb) from public, anon;
grant execute on function public.hotel_checkin(uuid, jsonb) to authenticated;

-- 11. Cuenta de la habitación: consumos cargados
--     Con producto: a su precio de lista. Sin producto: descripción y precio (minibar, lavandería…).
create or replace function public.hotel_add_charge(p_stay uuid, p_product uuid, p_description text, p_qty numeric, p_price numeric)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare s hotel_stays%rowtype; pr products%rowtype; v_id uuid;
begin
  s := _hotel_stay(p_stay, 'hotel.charge');
  if s.status <> 'in_house' then raise exception 'STAY_NOT_IN_HOUSE'; end if;
  if p_qty is null or p_qty <= 0 or p_qty > 1000 then raise exception 'Cantidad inválida'; end if;
  if p_product is not null then
    select * into pr from products where id = p_product and company_id = s.company_id and is_active and is_sellable and deleted_at is null
       and not coalesce(rx_required, false) and not coalesce(controlled, false) and product_type in ('good', 'service');
    if not found then raise exception 'Producto no disponible'; end if;
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate, item_kind)
    values (s.org_id, s.order_id, pr.id, pr.name, p_qty, pr.unit_price, pr.tax_rate,
            case when pr.product_type = 'service' then 'service' else 'product' end)
    returning id into v_id;
  else
    if coalesce(trim(p_description), '') = '' then raise exception 'CHARGE_DESCRIPTION'; end if;
    if p_price is null or p_price <= 0 then raise exception 'Precio inválido'; end if;
    insert into order_items (org_id, order_id, description, qty, unit_price, tax_rate, item_kind)
    values (s.org_id, s.order_id, left(trim(p_description), 200), p_qty, round(p_price, 2), 0, 'service')
    returning id into v_id;
  end if;
  return v_id;
end $function$;
revoke all on function public.hotel_add_charge(uuid, uuid, text, numeric, numeric) from public, anon;
grant execute on function public.hotel_add_charge(uuid, uuid, text, numeric, numeric) to authenticated;

create or replace function public.hotel_remove_charge(p_item uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_stay uuid; s hotel_stays%rowtype;
begin
  select hs.id into v_stay from order_items i join hotel_stays hs on hs.order_id = i.order_id where i.id = p_item;
  if v_stay is null then raise exception 'CHARGE_NOT_FOUND'; end if;
  s := _hotel_stay(v_stay, 'hotel.charge_remove');
  if s.status <> 'in_house' then raise exception 'STAY_NOT_IN_HOUSE'; end if;
  delete from order_items where id = p_item and order_id = s.order_id;
end $function$;
revoke all on function public.hotel_remove_charge(uuid) from public, anon;
grant execute on function public.hotel_remove_charge(uuid) to authenticated;

-- Pedido que se puede cargar a una habitación: confirmado, al contado, sin cobros, del mismo local,
-- que no sea la cuenta de otra estadía ni esté cargado a otra; un delivery, recién entregado y sin efectivo rendido.
create or replace function public._hotel_order_chargeable(o public.orders)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select o.status = 'confirmed' and o.payment_condition = 'cash'
     and o.approval_status in ('auto_approved', 'approved')
     and o.order_type in ('counter', 'dine_in', 'takeaway', 'delivery')
     and not exists (select 1 from installments i where i.order_id = o.id and installment_paid(i.id) <> 0)
     and not exists (select 1 from hotel_stays hs where hs.order_id = o.id)
     and not exists (select 1 from hotel_stay_orders so where so.order_id = o.id)
     and (o.order_type <> 'delivery' or (o.delivery_status = 'delivered' and not exists (select 1 from delivery_cash dc where dc.order_id = o.id)));
$function$;
revoke all on function public._hotel_order_chargeable(public.orders) from public, anon, authenticated;

create or replace function public.hotel_chargeable_orders(p_branch uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _hotel_need(p_branch, 'hotel.charge');
  return coalesce((select jsonb_agg(jsonb_build_object(
           'id', o.id, 'ticket_no', o.ticket_no, 'total', o.total_amount, 'at', o.created_at, 'type', o.order_type,
           'label', coalesce((select dt.name from dining_tables dt where dt.id = o.table_id), o.delivery_address, c.name))
         order by o.created_at desc)
    from orders o join customers c on c.id = o.customer_id
   where o.branch_id = b.id and o.created_at > now() - interval '3 days' and _hotel_order_chargeable(o)), '[]'::jsonb);
end $function$;
revoke all on function public.hotel_chargeable_orders(uuid) from public, anon;
grant execute on function public.hotel_chargeable_orders(uuid) to authenticated;

create or replace function public.hotel_charge_order(p_stay uuid, p_order uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare s hotel_stays%rowtype; o orders%rowtype;
begin
  s := _hotel_stay(p_stay, 'hotel.charge');
  if s.status <> 'in_house' then raise exception 'STAY_NOT_IN_HOUSE'; end if;
  select * into o from orders where id = p_order for update;
  if not found or o.branch_id <> s.branch_id or not _hotel_order_chargeable(o) then raise exception 'ORDER_NOT_CHARGEABLE'; end if;
  insert into hotel_stay_orders (branch_id, stay_id, order_id) values (s.branch_id, s.id, o.id);
end $function$;
revoke all on function public.hotel_charge_order(uuid, uuid) from public, anon;
grant execute on function public.hotel_charge_order(uuid, uuid) to authenticated;

create or replace function public.hotel_uncharge_order(p_stay uuid, p_order uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare s hotel_stays%rowtype;
begin
  s := _hotel_stay(p_stay, 'hotel.charge_remove');
  if s.status <> 'in_house' then raise exception 'STAY_NOT_IN_HOUSE'; end if;
  delete from hotel_stay_orders where stay_id = s.id and order_id = p_order;
  if not found then raise exception 'CHARGE_NOT_FOUND'; end if;
end $function$;
revoke all on function public.hotel_uncharge_order(uuid, uuid) from public, anon;
grant execute on function public.hotel_uncharge_order(uuid, uuid) to authenticated;

-- 12. Check-out: suma las noches, cierra la cuenta (con su recibo), aplica los anticipos y deja la habitación para limpiar.
--     Noches: desde la llegada hasta hoy, mínimo una. El saldo se cobra con hotel_folio_pay.
create or replace function public.hotel_checkout(p_stay uuid)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare s hotel_stays%rowtype; r hotel_rooms%rowtype; v_today date; v_nights int; v_total numeric; d record; v_left numeric;
begin
  s := _hotel_stay(p_stay, 'hotel.checkout');
  if s.status <> 'in_house' then raise exception 'STAY_NOT_IN_HOUSE'; end if;
  select * into r from hotel_rooms where id = s.room_id;
  v_today := branch_today(s.branch_id);
  v_nights := greatest(1, v_today - s.arrival);
  if s.rate > 0 then
    insert into order_items (org_id, order_id, description, qty, unit_price, tax_rate, item_kind)
    values (s.org_id, s.order_id, 'Alojamiento · Hab. ' || r.number || ' · ' || to_char(s.arrival, 'DD/MM') || '–' || to_char(s.arrival + v_nights, 'DD/MM'),
            v_nights, s.rate, 0, 'service');
  end if;
  if not exists (select 1 from order_items where order_id = s.order_id and kitchen_status is distinct from 'cancelled') then raise exception 'FOLIO_EMPTY'; end if;
  -- Los anticipos se aplican a la cuenta de la estadía y no pueden pasar su total: el sobrante se devuelve antes (reverso del cobro)
  v_total := coalesce((select sum(i.line_total + round(i.line_total * i.tax_rate, 2)) from order_items i where i.order_id = s.order_id and i.kitchen_status is distinct from 'cancelled'), 0);
  if hotel_deposit_total(s.id) > v_total + 0.004 then raise exception 'DEPOSIT_EXCEEDS'; end if;
  update orders set status = 'confirmed' where id = s.order_id;
  for d in select p.id, p.amount - coalesce((select sum(x.amount) from payment_allocations x where x.payment_id = p.id), 0) as free
             from hotel_stay_deposits sd join payments p on p.id = sd.payment_id
            where sd.stay_id = s.id and not exists (select 1 from payments rv where rv.reverses_payment_id = p.id)
            order by p.collected_at loop
    continue when d.free <= 0;
    v_left := _hotel_allocate(s.id, d.id, d.free);
  end loop;
  update hotel_stays set status = 'checked_out', departure = s.arrival + v_nights, checked_out_at = now(), checked_out_by = auth.uid() where id = s.id;
  update hotel_rooms set hk_status = 'dirty', hk_note = null, hk_at = now(), hk_by = auth.uid() where id = s.room_id;
  return s.order_id;
end $function$;
revoke all on function public.hotel_checkout(uuid) from public, anon;
grant execute on function public.hotel_checkout(uuid) to authenticated;

-- Cobrar el saldo de la cuenta en la caja abierta de quien cobra (uno o varios pagos, con distintos medios).
-- Un pago del huésped cubre toda la cuenta: si un pedido cargado está a nombre de otro cliente, se registra
-- un cobro por cliente con el mismo medio (cada cobro solo se aplica a las cuotas de su cliente).
create or replace function public.hotel_folio_pay(p_stay uuid, p_method payment_method, p_amount numeric, p_uuid uuid)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare s hotel_stays%rowtype; sh register_shifts%rowtype; v_first uuid; v_pay uuid; v_cur char(3); v_left numeric; v_take numeric; c record;
begin
  if p_uuid is not null then
    select id into v_pay from payments where offline_uuid = p_uuid;
    if v_pay is not null then return v_pay; end if;
  end if;
  s := _hotel_stay(p_stay, 'hotel.checkout');
  if s.status <> 'checked_out' then raise exception 'STAY_NOT_CHECKED_OUT'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Monto inválido'; end if;
  v_left := round(p_amount, 2);
  if v_left > hotel_folio_balance(s.id) + 0.004 then raise exception 'El monto excede la deuda pendiente'; end if;
  sh := my_open_shift();
  if sh.id is null or sh.branch_id <> s.branch_id then raise exception 'Necesita un turno de caja abierto propio en esta sucursal'; end if;
  select base_currency into v_cur from companies where id = s.company_id;
  for c in select ins.customer_id, min(f.pos) as pos, sum(ins.amount - installment_paid(ins.id)) as bal
             from _hotel_folio_orders(s.id) f
             join orders o on o.id = f.order_id and o.status = 'confirmed'
             join installments ins on ins.order_id = o.id
            group by ins.customer_id
           having sum(ins.amount - installment_paid(ins.id)) > 0
            order by min(f.pos) loop
    exit when v_left <= 0;
    v_take := least(v_left, c.bal);
    insert into payments (branch_id, customer_id, origin_type, shift_id, collected_by, method, amount, currency, custody_status, offline_uuid, collected_at)
    values (s.branch_id, c.customer_id, 'pos_counter', sh.id, auth.uid(), p_method, v_take, v_cur,
            (case when p_method <> 'cash' then 'direct_to_account' else 'in_register' end)::custody_status,
            case when v_first is null then p_uuid end, now())
    returning id into v_pay;
    if _hotel_allocate(s.id, v_pay, v_take) > 0.004 then raise exception 'El monto excede la deuda pendiente'; end if;
    v_first := coalesce(v_first, v_pay);
    v_left := v_left - v_take;
  end loop;
  if v_left > 0.004 then raise exception 'El monto excede la deuda pendiente'; end if;
  return v_first;
end $function$;
revoke all on function public.hotel_folio_pay(uuid, payment_method, numeric, uuid) from public, anon;
grant execute on function public.hotel_folio_pay(uuid, payment_method, numeric, uuid) to authenticated;

-- 13. Cancelar una reserva o marcarla como no presentada.
--     p_keep_deposit: el anticipo queda como retención (se cierra la cuenta con ese cargo); si no, se devuelve.
create or replace function public.hotel_cancel(p_stay uuid, p_no_show boolean, p_keep_deposit boolean, p_reason text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare s hotel_stays%rowtype; p payments%rowtype; v_dep numeric; v_late boolean; v_left numeric;
begin
  s := _hotel_stay(p_stay, 'hotel.cancel');
  if s.status <> 'reserved' then raise exception 'STAY_NOT_RESERVED'; end if;
  if coalesce(p_no_show, false) and s.arrival > branch_today(s.branch_id) then raise exception 'STAY_NOT_TODAY'; end if;
  v_dep := hotel_deposit_total(s.id);
  if coalesce(p_keep_deposit, false) and v_dep > 0 then
    delete from order_items where order_id = s.order_id;
    insert into order_items (org_id, order_id, description, qty, unit_price, tax_rate, item_kind)
    values (s.org_id, s.order_id, case when coalesce(p_no_show, false) then 'No presentado' else 'Cancelación' end || ' · ' || to_char(s.arrival, 'DD/MM/YYYY'),
            1, v_dep, 0, 'service');
    update orders set status = 'confirmed' where id = s.order_id;
    for p in select py.* from hotel_stay_deposits sd join payments py on py.id = sd.payment_id
              where sd.stay_id = s.id and not exists (select 1 from payments r where r.reverses_payment_id = py.id) loop
      v_left := _hotel_allocate(s.id, p.id, p.amount);
    end loop;
  else
    for p in select py.* from hotel_stay_deposits sd join payments py on py.id = sd.payment_id
              where sd.stay_id = s.id and not exists (select 1 from payments r where r.reverses_payment_id = py.id) loop
      v_late := exists (select 1 from register_shifts where id = p.shift_id and status <> 'open');
      insert into payments (branch_id, customer_id, origin_type, shift_id, collected_by, method, amount, currency,
                            custody_status, reverses_payment_id, needs_review, review_note, collected_at)
      values (p.branch_id, p.customer_id, p.origin_type, p.shift_id, auth.uid(), p.method, -p.amount, p.currency,
              p.custody_status, p.id, v_late,
              case when v_late then 'Devolución de anticipo de hotel después del cierre de caja' end, now());
    end loop;
    update orders set status = 'cancelled' where id = s.order_id and status = 'draft';
  end if;
  update hotel_stays set status = case when coalesce(p_no_show, false) then 'no_show' else 'cancelled' end,
         cancelled_at = now(), cancelled_by = auth.uid(), cancel_reason = nullif(left(trim(coalesce(p_reason, '')), 200), '')
   where id = s.id;
end $function$;
revoke all on function public.hotel_cancel(uuid, boolean, boolean, text) from public, anon;
grant execute on function public.hotel_cancel(uuid, boolean, boolean, text) to authenticated;

-- 14. La caja no cobra por su cuenta lo que va a la cuenta de una habitación: se cobra en el check-out
create or replace function public.get_cashier_queue()
 returns table(order_id uuid, customer_id uuid, customer_name text, vendor_name text, total numeric, balance numeric, created_at timestamp with time zone, detail text)
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select o.id, c.id, coalesce((select dt.name from dining_tables dt where dt.id = o.table_id), c.name), pv.full_name, o.total_amount,
         o.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0),
         o.created_at,
         (select nullif(trim(concat_ws(' ', a.brand, a.model, a.identifier)), '')
            from work_orders w join assets a on a.id = w.asset_id where w.order_id = o.id)
    from orders o
    join customers c on c.id = o.customer_id
    join profiles pv on pv.id = o.vendor_id
   where o.status = 'confirmed' and o.payment_condition = 'cash'
     and o.approval_status in ('auto_approved','approved')
     and o.branch_id = (my_open_shift()).branch_id
     and o.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0) > 0
     and not exists (select 1 from hotel_stays hs where hs.order_id = o.id)
     and not exists (select 1 from hotel_stay_orders so where so.order_id = o.id)
     and (has_branch_role(o.branch_id, '{cashier}') or owner_of_branch(o.branch_id) or is_branch_manager(o.branch_id)
          or (o.table_id is not null and can_charge_tables(o.branch_id)
              and (o.vendor_id = auth.uid() or has_perm('tables.others', o.branch_id))))
   order by o.created_at;
$function$;

-- 15. Lecturas para la pantalla del hotel
create or replace function public._hotel_perms(p_branch uuid)
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(jsonb_object_agg(k, has_perm(k, p_branch)), '{}'::jsonb) from unnest(hotel_perm_keys()) k;
$function$;
revoke all on function public._hotel_perms(uuid) from public, anon, authenticated;

create or replace function public.hotel_branches()
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'company', c.legal_name, 'today', branch_today(b.id),
                                               'country', c.country_code, 'currency', c.base_currency,
                                               'perms', _hotel_perms(b.id)) order by c.legal_name, b.code), '[]'::jsonb)
    from branches b join companies c on c.id = b.company_id
   where b.deleted_at is null and b.is_active and c.deleted_at is null
     and 'lodging' = any(company_modules(b.company_id))
     and _hotel_see(b.id);
$function$;
revoke all on function public.hotel_branches() from public, anon;
grant execute on function public.hotel_branches() to authenticated;

create or replace function public.hotel_setup(p_branch uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _hotel_branch(p_branch);
  if not _hotel_see(b.id) then raise exception 'PERM_DENIED'; end if;
  return jsonb_build_object(
    'types', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'capacity', t.capacity, 'rate', t.rate,
                                  'rooms', (select count(*) from hotel_rooms r where r.room_type_id = t.id and r.deleted_at is null)) order by t.name)
                         from hotel_room_types t where t.branch_id = b.id and t.deleted_at is null), '[]'::jsonb),
    'rooms', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'number', r.number, 'floor', r.floor, 'type_id', r.room_type_id,
                                  'type', t.name, 'capacity', t.capacity, 'rate', t.rate, 'hk_status', r.hk_status, 'hk_note', r.hk_note,
                                  'hk_at', r.hk_at, 'hk_by', (select full_name from profiles where id = r.hk_by),
                                  'occupied', exists (select 1 from hotel_stays s where s.room_id = r.id and s.status = 'in_house'))
                                order by r.floor nulls first, r.number)
                         from hotel_rooms r join hotel_room_types t on t.id = r.room_type_id
                        where r.branch_id = b.id and r.deleted_at is null), '[]'::jsonb),
    'perms', _hotel_perms(b.id));
end $function$;
revoke all on function public.hotel_setup(uuid) from public, anon;
grant execute on function public.hotel_setup(uuid) to authenticated;

-- Calendario: estadías que tocan el rango, con su habitación
create or replace function public.hotel_board(p_branch uuid, p_from date, p_days integer)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_to date;
begin
  b := _hotel_branch(p_branch);
  if not _hotel_see(b.id) then raise exception 'PERM_DENIED'; end if;
  v_to := p_from + least(greatest(coalesce(p_days, 14), 1), 62);
  return coalesce((select jsonb_agg(jsonb_build_object(
           'id', s.id, 'room_id', s.room_id, 'status', s.status, 'arrival', s.arrival, 'departure', s.departure,
           'guest', c.name, 'adults', s.adults, 'children', s.children, 'channel', s.channel,
           'deposit', hotel_deposit_total(s.id)) order by s.arrival)
    from hotel_stays s join customers c on c.id = s.customer_id
   where s.branch_id = b.id and s.status in ('reserved', 'in_house', 'checked_out')
     and s.arrival < v_to and p_from < s.departure), '[]'::jsonb);
end $function$;
revoke all on function public.hotel_board(uuid, date, integer) from public, anon;
grant execute on function public.hotel_board(uuid, date, integer) to authenticated;

-- Estadías del día: llegadas, en casa y salidas
create or replace function public.hotel_today(p_branch uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_today date;
begin
  b := _hotel_branch(p_branch);
  if not _hotel_see(b.id) then raise exception 'PERM_DENIED'; end if;
  v_today := branch_today(b.id);
  return coalesce((select jsonb_agg(jsonb_build_object(
           'id', s.id, 'room', r.number, 'room_id', r.id, 'hk_status', r.hk_status, 'status', s.status,
           'arrival', s.arrival, 'departure', s.departure, 'guest', c.name, 'phone', c.phone,
           'adults', s.adults, 'children', s.children, 'deposit', hotel_deposit_total(s.id),
           'balance', case when s.status = 'checked_out' then hotel_folio_balance(s.id) end)
         order by s.status, r.number)
    from hotel_stays s join hotel_rooms r on r.id = s.room_id join customers c on c.id = s.customer_id
   where s.branch_id = b.id
     and ((s.status = 'reserved' and s.arrival <= v_today)
          or s.status = 'in_house'
          or (s.status = 'checked_out' and s.checked_out_at > now() - interval '3 days' and hotel_folio_balance(s.id) > 0))), '[]'::jsonb);
end $function$;
revoke all on function public.hotel_today(uuid) from public, anon;
grant execute on function public.hotel_today(uuid) to authenticated;

-- Ficha de una estadía: huéspedes, anticipos, cuenta y saldo
create or replace function public.hotel_stay_detail(p_stay uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare s hotel_stays%rowtype; o orders%rowtype; v_nights int; v_lines numeric; v_linked numeric;
begin
  select * into s from hotel_stays where id = p_stay;
  if not found then raise exception 'STAY_NOT_FOUND'; end if;
  perform _hotel_branch(s.branch_id);
  if not _hotel_see(s.branch_id) then raise exception 'PERM_DENIED'; end if;
  select * into o from orders where id = s.order_id;
  v_nights := case when s.status = 'in_house' then greatest(1, branch_today(s.branch_id) - s.arrival)
                   else s.departure - s.arrival end;
  v_lines := coalesce((select sum(i.line_total + round(i.line_total * i.tax_rate, 2)) from order_items i
                        where i.order_id = s.order_id and i.kitchen_status is distinct from 'cancelled'), 0);
  v_linked := coalesce((select sum(lo.total_amount) from hotel_stay_orders so join orders lo on lo.id = so.order_id where so.stay_id = s.id), 0);
  return jsonb_build_object(
    'stay', to_jsonb(s) - 'org_id' - 'company_id',
    'room', (select jsonb_build_object('id', r.id, 'number', r.number, 'type', t.name, 'hk_status', r.hk_status)
               from hotel_rooms r join hotel_room_types t on t.id = r.room_type_id where r.id = s.room_id),
    'customer', (select jsonb_build_object('id', c.id, 'name', c.name, 'phone', c.phone) from customers c where c.id = s.customer_id),
    'guests', coalesce((select jsonb_agg(to_jsonb(g) - 'org_id' - 'company_id' order by g.is_primary desc, g.created_at)
                          from hotel_guests g where g.stay_id = s.id), '[]'::jsonb),
    'deposits', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'method', p.method, 'amount', p.amount, 'at', p.collected_at,
                                   'receipt_no', p.receipt_no,
                                   'refunded', exists (select 1 from payments r where r.reverses_payment_id = p.id)) order by p.collected_at)
                            from hotel_stay_deposits d join payments p on p.id = d.payment_id where d.stay_id = s.id), '[]'::jsonb),
    'lines', coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'description', i.description, 'qty', i.qty, 'price', i.unit_price,
                                'total', i.line_total + round(i.line_total * i.tax_rate, 2), 'at', i.created_at) order by i.created_at)
                         from order_items i where i.order_id = s.order_id and i.kitchen_status is distinct from 'cancelled'), '[]'::jsonb),
    'orders', coalesce((select jsonb_agg(jsonb_build_object('id', lo.id, 'ticket_no', lo.ticket_no, 'type', lo.order_type,
                                 'total', lo.total_amount, 'at', lo.created_at, 'receipt_no', lo.receipt_no) order by so.created_at)
                          from hotel_stay_orders so join orders lo on lo.id = so.order_id where so.stay_id = s.id), '[]'::jsonb),
    'nights', v_nights,
    'lodging', case when s.status = 'in_house' then v_nights * s.rate else 0 end,
    'charges', v_lines + v_linked,
    'deposit', hotel_deposit_total(s.id),
    'balance', case when s.status = 'checked_out' then hotel_folio_balance(s.id) end,
    'order_status', o.status,
    'receipt_no', o.receipt_no,
    'currency', o.currency,
    'perms', _hotel_perms(s.branch_id));
end $function$;
revoke all on function public.hotel_stay_detail(uuid) from public, anon;
grant execute on function public.hotel_stay_detail(uuid) to authenticated;

-- 16. Informe: ocupación, tarifa promedio (ADR) e ingreso por habitación disponible (RevPAR)
--     Noches vendidas = noches de estadías en casa o cerradas dentro del rango. Ingreso de alojamiento = noches × tarifa.
create or replace function public.hotel_report(p_branch uuid, p_from date, p_to date)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_days int; v_rooms int; v_sold numeric; v_rev numeric;
begin
  b := _hotel_need(p_branch, 'hotel.reports');
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'Rango de fechas inválido'; end if;
  v_days := p_to - p_from + 1;
  v_rooms := (select count(*) from hotel_rooms where branch_id = b.id and deleted_at is null and hk_status <> 'out_of_service');
  select coalesce(sum(n), 0), coalesce(sum(n * rate), 0) into v_sold, v_rev
    from (select s.rate, greatest(0, least(s.departure, p_to + 1) - greatest(s.arrival, p_from)) as n
            from hotel_stays s where s.branch_id = b.id and s.status in ('in_house', 'checked_out')
             and s.arrival <= p_to and s.departure > p_from) x;
  return jsonb_build_object(
    'rooms', v_rooms, 'days', v_days, 'available', v_rooms * v_days, 'sold', v_sold, 'revenue', v_rev,
    'occupancy', case when v_rooms * v_days > 0 then round(v_sold * 100 / (v_rooms * v_days), 1) end,
    'adr', case when v_sold > 0 then round(v_rev / v_sold, 2) end,
    'revpar', case when v_rooms * v_days > 0 then round(v_rev / (v_rooms * v_days), 2) end,
    'arrivals', (select count(*) from hotel_stays where branch_id = b.id and status in ('in_house', 'checked_out') and arrival between p_from and p_to),
    'departures', (select count(*) from hotel_stays where branch_id = b.id and status = 'checked_out' and departure between p_from and p_to),
    'cancelled', (select count(*) from hotel_stays where branch_id = b.id and status = 'cancelled' and arrival between p_from and p_to),
    'no_show', (select count(*) from hotel_stays where branch_id = b.id and status = 'no_show' and arrival between p_from and p_to),
    'guests', (select count(*) from hotel_guests g join hotel_stays s on s.id = g.stay_id
                where s.branch_id = b.id and s.status in ('in_house', 'checked_out') and s.arrival between p_from and p_to),
    'foreign', (select count(*) from hotel_guests g join hotel_stays s on s.id = g.stay_id join companies c on c.id = s.company_id
                 where s.branch_id = b.id and s.status in ('in_house', 'checked_out') and s.arrival between p_from and p_to
                   and g.nationality <> c.country_code),
    'channels', coalesce((select jsonb_object_agg(channel, n) from (select channel, count(*) n from hotel_stays
                            where branch_id = b.id and status in ('in_house', 'checked_out') and arrival between p_from and p_to group by channel) x), '{}'::jsonb));
end $function$;
revoke all on function public.hotel_report(uuid, date, date) from public, anon;
grant execute on function public.hotel_report(uuid, date, date) to authenticated;

-- 17. Registro de huéspedes (DS 1923 art. 35: el de extranjeros se entrega a Migración)
create or replace function public.hotel_guest_register(p_branch uuid, p_from date, p_to date, p_foreign_only boolean)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _hotel_need(p_branch, 'hotel.guest_register');
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'Rango de fechas inválido'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
           'full_name', g.full_name, 'doc_type', g.doc_type, 'doc_number', g.doc_number, 'nationality', g.nationality,
           'birth_date', g.birth_date, 'profession', g.profession, 'origin', g.origin, 'destination', g.destination,
           'room', r.number, 'checked_in_at', s.checked_in_at, 'arrival', s.arrival, 'departure', s.departure,
           'checked_out_at', s.checked_out_at) order by s.checked_in_at, g.is_primary desc)
    from hotel_guests g join hotel_stays s on s.id = g.stay_id join hotel_rooms r on r.id = s.room_id
    join companies c on c.id = s.company_id
   where s.branch_id = b.id and s.status in ('in_house', 'checked_out')
     and s.arrival <= p_to and s.departure >= p_from
     and (not coalesce(p_foreign_only, false) or g.nationality <> c.country_code)), '[]'::jsonb);
end $function$;
revoke all on function public.hotel_guest_register(uuid, date, date, boolean) from public, anon;
grant execute on function public.hotel_guest_register(uuid, date, date, boolean) to authenticated;
