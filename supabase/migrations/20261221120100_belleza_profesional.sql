-- Belleza profesional (salón, barbería, spa): cada regla nueva es un permiso del rol, de una sola acción.
-- Se armó después de revisar Booksy, Vagaro, Phorest, Zenoti, Fresha, AgendaPro y Koibox.
--   1. Agenda por profesional: una cita lleva uno o varios servicios, cada uno con su profesional y, si el servicio lo
--      pide, su sillón o cabina. Las citas no se cruzan: ni el profesional ni el sillón atienden dos cosas a la vez,
--      salvo en la pausa del servicio (el color que procesa), donde el profesional puede atender a otra persona.
--      Cada profesional tiene su horario por día y sus días libres; sin el permiso de ver toda la agenda, ve solo la suya.
--   2. Servicios: un servicio es un producto de tipo servicio (se vende también en la caja), con su duración, su pausa,
--      su precio y quiénes lo hacen. Al terminar, la cita se cobra en la caja con los productos vendidos.
--   3. Comisiones: un porcentaje por servicio (y, si se quiere, uno propio de cada profesional para ese servicio), otro
--      para los productos que vende el profesional, y las propinas. Cada profesional ve solo lo suyo; pagarlas desde la
--      caja es un permiso aparte.
--   4. Ficha de cliente: historial de citas, preferencias, alergias, fórmulas de color de cada visita y fotos de antes
--      y después (en el almacenamiento privado de archivos de clientes, con enlace temporal).
--   5. Avisos con WhatsApp: las citas de mañana, quienes no vinieron, el aviso para volver según el servicio y los
--      clientes que llevan tiempo sin venir; quien ya fue contactado sale de la lista.
-- Opcionales (vienen apagados para todos los roles; el administrador los activa en Permisos):
--   6. Seña al agendar: se cobra en la caja abierta de quien la recibe y se descuenta al cobrar la cita. Si cancela
--      tarde (dentro del plazo de la sucursal) o no viene, la seña queda retenida; si cancela a tiempo, se devuelve.
--   7. Lista de espera: el cliente pide un día y un rango de horas; cuando se libera un horario que le sirve, sale en avisos.
--   8. Paquetes de sesiones y tarjetas de regalo: el paquete se paga en la caja y cada visita usa una sesión; la tarjeta
--      de regalo tiene un código y su saldo se descuenta al cobrar una cita.
--   9. Consentimiento y ficha de salud: el cliente los firma en el equipo de recepción; los servicios que lo piden no se
--      empiezan sin consentimiento.
--  10. Consumo por servicio: el tinte o el producto que usa un servicio se descuenta del inventario al cobrarlo.
-- Rol nuevo: Profesional, en lugar del Técnico que este rubro no usaba.

-- 1. Módulo propio de belleza (las órdenes de taller no le servían: no tienen agenda ni profesionales)
alter table public.org_modules drop constraint org_modules_module_check;
alter table public.org_modules add constraint org_modules_module_check
  check (module = any (array['inventory','purchasing','finance','retail','restaurant','workshop','field_collection','distribution','transport','lodging','membership','salon','hr']));

delete from public.niche_modules where category = 'beauty' and module = 'workshop';
insert into public.niche_modules (category, module)
select 'beauty', m from unnest(array['salon', 'inventory']) m
 where not exists (select 1 from public.niche_modules n where n.category = 'beauty' and n.module = m);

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
    when p_cat = 'beauty' then array['salon','retail','inventory']
    when p_cat in ('health','laundry') then array['workshop','retail']
    when p_cat in ('gym','education') then array['membership','retail','field_collection']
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

  for m in select unnest(array['inventory','purchasing','finance','retail','restaurant',
                               'workshop','field_collection','distribution','transport','lodging','membership','salon','hr']) loop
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
                   where x in ('retail','inventory','purchasing','finance','restaurant','workshop','field_collection','distribution','transport','lodging','membership','salon','hr'));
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

-- Las cuentas que ya son de belleza reciben su módulo (hoy no hay ninguna)
insert into public.org_modules (org_id, module)
select distinct c.org_id, m from public.companies c, unnest(array['salon', 'inventory']) m
 where c.business_categories && array['beauty'] and c.deleted_at is null
on conflict do nothing;

-- 2. Rol Profesional en belleza (el Técnico no tenía nada que hacer aquí)
delete from public.rubro_roles where category = 'beauty' and role = 'technician';
insert into public.rubro_roles (category, role)
select 'beauty', 'professional' where not exists (select 1 from public.rubro_roles x where x.category = 'beauty' and x.role = 'professional');

create or replace function public.role_module_ok(p_org uuid, p_roles app_role[])
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select not exists (
    select 1 from unnest(coalesce(p_roles,'{}')) r
    where r::text in ('cashier','vendor','waiter','kitchen','technician','storekeeper','reception','delivery','collector','supervisor','housekeeping','instructor','teacher','professional')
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
  if p_role not in ('supervisor','manager','cashier','vendor','collector','waiter','kitchen','technician','storekeeper','accountant','reception','delivery','housekeeping','instructor','teacher','professional') then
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

-- 3. Permisos de belleza (cada uno, una sola acción)
create or replace function public.salon_perm_keys()
 returns text[]
 language sql
 immutable
 set search_path to 'public'
as $function$
  select array['salon.setup', 'salon.services', 'salon.resources', 'salon.hours', 'salon.book', 'salon.cancel', 'salon.agenda_all',
               'salon.checkin', 'salon.no_show', 'salon.checkout', 'salon.price', 'salon.tips', 'salon.commissions', 'salon.pay_commission',
               'salon.client_notes', 'salon.formulas', 'salon.photos', 'salon.alerts', 'salon.reports',
               'salon.deposit_setup', 'salon.deposit', 'salon.waitlist', 'salon.packages_setup', 'salon.packages', 'salon.gift_cards',
               'salon.consent_setup', 'salon.consent', 'salon.consumption'];
$function$;
revoke all on function public.salon_perm_keys() from public, anon, authenticated;

-- Los opcionales: vienen apagados para todos los roles hasta que el administrador los activa
create or replace function public.salon_optional_keys()
 returns text[]
 language sql
 immutable
 set search_path to 'public'
as $function$
  select array['salon.deposit_setup', 'salon.deposit', 'salon.waitlist', 'salon.packages_setup', 'salon.packages', 'salon.gift_cards',
               'salon.consent_setup', 'salon.consent', 'salon.consumption'];
$function$;
revoke all on function public.salon_optional_keys() from public, anon, authenticated;

create or replace function public.salon_offered_keys(p_role text)
 returns text[]
 language sql
 immutable
 set search_path to 'public'
as $function$
  select case p_role
    when 'supervisor' then salon_perm_keys()
    when 'manager' then salon_perm_keys()
    when 'reception' then array['salon.book', 'salon.cancel', 'salon.agenda_all', 'salon.checkin', 'salon.no_show', 'salon.checkout',
                                'salon.price', 'salon.tips', 'salon.hours', 'salon.client_notes', 'salon.formulas', 'salon.photos',
                                'salon.alerts', 'salon.reports', 'salon.deposit', 'salon.waitlist', 'salon.packages', 'salon.gift_cards',
                                'salon.consent']
    when 'cashier' then array['salon.book', 'salon.cancel', 'salon.agenda_all', 'salon.checkin', 'salon.checkout', 'salon.price',
                              'salon.tips', 'salon.deposit', 'salon.packages', 'salon.gift_cards', 'salon.consent']
    when 'professional' then array['salon.book', 'salon.cancel', 'salon.agenda_all', 'salon.checkin', 'salon.no_show', 'salon.checkout',
                                   'salon.tips', 'salon.commissions', 'salon.client_notes', 'salon.formulas', 'salon.photos',
                                   'salon.alerts', 'salon.deposit', 'salon.waitlist', 'salon.consent']
    when 'accountant' then array['salon.reports', 'salon.commissions']
    when 'director' then array['salon.reports', 'salon.commissions', 'salon.alerts']
    when 'secretary' then array['salon.book', 'salon.cancel', 'salon.agenda_all', 'salon.reports', 'salon.alerts', 'salon.waitlist']
    else '{}'::text[] end;
$function$;
revoke all on function public.salon_offered_keys(text) from public, anon, authenticated;

-- Lo que trae cada rol de entrada (el administrador lo cambia en Permisos)
create or replace function public.salon_perm_default(p_role text, p_key text)
 returns boolean
 language sql
 immutable
 set search_path to 'public'
as $function$
  select case
    when p_key = any(salon_optional_keys()) then false
    else case p_role
    when 'supervisor' then true
    when 'manager' then true
    when 'reception' then p_key in ('salon.book', 'salon.cancel', 'salon.agenda_all', 'salon.checkin', 'salon.no_show', 'salon.checkout',
                                    'salon.tips', 'salon.client_notes', 'salon.alerts')
    when 'cashier' then p_key in ('salon.agenda_all', 'salon.checkout', 'salon.tips')
    when 'professional' then p_key in ('salon.book', 'salon.checkin', 'salon.commissions', 'salon.client_notes', 'salon.formulas',
                                       'salon.photos')
    when 'accountant' then p_key in ('salon.reports', 'salon.commissions')
    when 'director' then p_key = 'salon.reports'
    when 'secretary' then p_key in ('salon.agenda_all', 'salon.reports')
    else false end end;
$function$;
revoke all on function public.salon_perm_default(text, text) from public, anon, authenticated;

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
    || workshop_perm_keys() || distribution_perm_keys() || transport_perm_keys() || retail_perm_keys() || pharmacy_perm_keys() || hotel_perm_keys() || members_perm_keys()
    || salon_perm_keys();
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
    when 'professional' then array['customers.create','customers.edit','products.see_code']
    when 'reception' then array['customers.create','customers.edit','customers.view_docs','customers.upload_docs','products.see_code','sales.cancel_request','store.orders','cash.expense','cash.withdraw','cash.deposit','cash.change_fund','payments.reverse','delivery.view','delivery.accept','delivery.assign','delivery.cash','tables.alert_togo','tables.qr_accept','tables.qr_reject']
    else '{}'::text[] end) || workshop_offered_keys(p_role) || distribution_offered_keys(p_role) || transport_offered_keys(p_role) || retail_offered_keys(p_role) || pharmacy_offered_keys(p_role) || hotel_offered_keys(p_role) || members_offered_keys(p_role) || salon_offered_keys(p_role);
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
    when p_key = any(members_perm_keys()) then members_perm_default(p_role, p_key)
    when p_key = any(salon_perm_keys()) then salon_perm_default(p_role, p_key)
    when p_key = 'sales.quote' then true
    when p_key = 'sales.wholesale_price' then p_role in ('supervisor', 'manager')
    when p_key in ('sales.controlled', 'inv.controlled_book') then p_role in ('supervisor', 'manager')
    when p_key = 'inv.lot_block' then p_role in ('storekeeper', 'supervisor', 'manager')
    when p_role = 'manager' then perm_default_base('supervisor', p_key)
    when p_key like 'workshop.%' then workshop_perm_default(p_role, p_key)
    when p_key = 'tables.remove_item' then p_role = 'supervisor' or p_key = any(role_offered_keys(p_role))
    when p_role in ('cashier','storekeeper','accountant','director','secretary','waiter','kitchen','technician','delivery','reception','housekeeping','instructor','teacher','professional')
         and p_key = any(perm_catalog()) then p_key = any(role_default_keys(p_role))
    else perm_default_base(p_role, p_key) end;
$function$;

create or replace function public.permissions_admin(p_org uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare v_roles text[] := array['manager','supervisor','cashier','vendor','collector','waiter','kitchen','technician','storekeeper','accountant','director','secretary','reception','delivery','housekeeping','instructor','teacher','professional'];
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


-- 4. Ajustes, servicios, sillones y cabinas, horarios, citas, comisiones, ficha de cliente y avisos
-- Ajustes de la sucursal (los de seña y consentimiento son de los opcionales)
create table public.sl_settings (
  branch_id uuid primary key references public.branches(id),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  slot_minutes integer not null default 15 check (slot_minutes in (5, 10, 15, 20, 30, 60)),   -- intervalo de la agenda
  product_commission_pct numeric(5,2) not null default 0 check (product_commission_pct between 0 and 100),
  inactive_days integer not null default 60 check (inactive_days between 15 and 365),          -- cliente que no vuelve
  cancel_hours integer check (cancel_hours between 1 and 168),                                 -- plazo para cancelar sin perder la seña
  deposit_pct numeric(5,2) not null default 0 check (deposit_pct between 0 and 100),          -- seña sobre el precio de la cita
  consent_text text check (consent_text is null or length(consent_text) <= 6000),
  updated_by uuid default auth.uid(),
  updated_at timestamptz not null default now()
);

-- Un servicio es un producto de tipo servicio de la empresa: el nombre y el precio están en el producto
create table public.sl_services (
  product_id uuid primary key references public.products(id),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  duration_min integer not null check (duration_min between 5 and 600),
  processing_start_min integer,                        -- desde el inicio, cuándo empieza la pausa (el color que procesa)
  processing_min integer,                              -- cuánto dura la pausa: el profesional puede atender a otra persona
  commission_pct numeric(5,2) not null default 0 check (commission_pct between 0 and 100),
  rebook_days integer check (rebook_days between 1 and 365),        -- aviso para volver
  resource_kind text check (resource_kind is null or length(resource_kind) between 1 and 40),   -- sillón, cabina, lavacabezas…
  deposit boolean not null default false,              -- pide seña al agendar
  consent_required boolean not null default false,     -- no se empieza sin consentimiento firmado
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  deleted_at timestamptz,
  check ((processing_start_min is null) = (processing_min is null)),
  check (processing_start_min is null or (processing_start_min >= 5 and processing_min >= 5 and processing_start_min + processing_min < duration_min))
);

-- Quiénes hacen cada servicio en la sucursal (sin nadie: lo hace cualquier profesional), con su comisión propia si tiene
create table public.sl_service_staff (
  product_id uuid not null references public.sl_services(product_id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  user_id uuid not null references public.profiles(id),
  commission_pct numeric(5,2) check (commission_pct between 0 and 100),
  primary key (product_id, branch_id, user_id)
);

create table public.sl_resources (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  name text not null check (length(trim(name)) between 1 and 40),
  kind text not null check (length(trim(kind)) between 1 and 40),
  created_at timestamptz not null default now(),
  deleted_at timestamptz
);
create unique index sl_resources_name_uq on public.sl_resources (branch_id, lower(trim(name))) where deleted_at is null;

-- Horario de cada profesional por día de la semana (1 lunes … 7 domingo); puede tener dos tramos por día
create table public.sl_hours (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  user_id uuid not null references public.profiles(id),
  weekday smallint not null check (weekday between 1 and 7),
  start_time time not null,
  end_time time not null,
  check (end_time > start_time)
);
create index sl_hours_user_idx on public.sl_hours (branch_id, user_id, weekday);

create table public.sl_time_off (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  user_id uuid not null references public.profiles(id),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  note text check (note is null or length(note) <= 120),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  check (ends_at > starts_at)
);
create index sl_time_off_user_idx on public.sl_time_off (branch_id, user_id, starts_at);

create table public.sl_appointments (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  customer_id uuid not null references public.customers(id),
  status text not null default 'booked' check (status in ('booked', 'arrived', 'done', 'cancelled', 'no_show')),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  note text check (note is null or length(note) <= 300),
  order_id uuid references public.orders(id),          -- la cuenta cobrada en la caja
  arrived_at timestamptz,
  done_at timestamptz,
  cancelled_at timestamptz, cancelled_by uuid,
  cancel_reason text check (cancel_reason is null or length(cancel_reason) <= 200),
  late_cancel boolean not null default false,          -- canceló dentro del plazo de la sucursal
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  check (ends_at > starts_at)
);
create index sl_appointments_day_idx on public.sl_appointments (branch_id, starts_at);
create index sl_appointments_customer_idx on public.sl_appointments (customer_id, starts_at);

-- Cada servicio de la cita: su profesional, su sillón o cabina y su pausa
create table public.sl_items (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  appointment_id uuid not null references public.sl_appointments(id) on delete cascade,
  product_id uuid not null references public.sl_services(product_id),
  staff_id uuid not null references public.profiles(id),
  resource_id uuid references public.sl_resources(id),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  proc_from timestamptz,
  proc_to timestamptz,
  price numeric(12,2) not null check (price >= 0),     -- precio al agendar
  client_package_id uuid,                              -- pagado con una sesión de un paquete
  order_item_id uuid references public.order_items(id),
  sort smallint not null default 0,
  check (ends_at > starts_at),
  check ((proc_from is null) = (proc_to is null)),
  check (proc_from is null or (proc_from > starts_at and proc_to > proc_from and proc_to < ends_at))
);
create index sl_items_staff_idx on public.sl_items (staff_id, starts_at);
create index sl_items_resource_idx on public.sl_items (resource_id, starts_at) where resource_id is not null;
create index sl_items_appointment_idx on public.sl_items (appointment_id);

-- Comisiones ganadas al cobrar: por servicio, por producto vendido y propinas
create table public.sl_commissions (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  appointment_id uuid references public.sl_appointments(id) on delete cascade,
  order_id uuid references public.orders(id),
  staff_id uuid not null references public.profiles(id),
  kind text not null check (kind in ('service', 'product', 'tip')),
  description text not null,
  base numeric(12,2) not null check (base >= 0),
  pct numeric(5,2) not null check (pct between 0 and 100),
  amount numeric(12,2) not null check (amount >= 0),
  earned_on date not null,
  created_at timestamptz not null default now()
);
create index sl_commissions_staff_idx on public.sl_commissions (branch_id, staff_id, earned_on);

create table public.sl_commission_payouts (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  user_id uuid not null references public.profiles(id),
  period_from date not null,
  period_to date not null,
  amount numeric(12,2) not null check (amount > 0),
  cash_movement_id uuid,
  paid_by uuid default auth.uid(),
  paid_at timestamptz not null default now(),
  check (period_to >= period_from)
);

-- Ficha del cliente: preferencias y alergias (de la empresa), fórmulas de color y fotos por visita
create table public.sl_client_notes (
  customer_id uuid primary key references public.customers(id),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  preferences text check (preferences is null or length(preferences) <= 500),
  allergies text check (allergies is null or length(allergies) <= 300),
  updated_by uuid default auth.uid(),
  updated_at timestamptz not null default now()
);

create table public.sl_formulas (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  customer_id uuid not null references public.customers(id),
  appointment_id uuid references public.sl_appointments(id) on delete set null,
  staff_id uuid references public.profiles(id),
  formula text not null check (length(trim(formula)) between 1 and 500),
  note text check (note is null or length(note) <= 300),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create index sl_formulas_customer_idx on public.sl_formulas (customer_id, created_at);

create table public.sl_photos (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  customer_id uuid not null references public.customers(id),
  appointment_id uuid references public.sl_appointments(id) on delete set null,
  kind text not null check (kind in ('before', 'after')),
  path text not null unique check (length(path) <= 300),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create index sl_photos_customer_idx on public.sl_photos (customer_id, created_at);

create table public.sl_contacts (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  customer_id uuid not null references public.customers(id),
  appointment_id uuid references public.sl_appointments(id) on delete cascade,
  kind text not null check (kind in ('tomorrow', 'no_show', 'rebook', 'inactive', 'waitlist')),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create index sl_contacts_customer_idx on public.sl_contacts (customer_id, kind, created_at);

-- Opcionales: señas, lista de espera, paquetes, tarjetas de regalo y consentimientos
create table public.sl_deposits (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  appointment_id uuid not null references public.sl_appointments(id) on delete cascade,
  payment_id uuid not null unique references public.payments(id),
  status text not null default 'held' check (status in ('held', 'applied', 'refunded', 'kept')),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create index sl_deposits_appointment_idx on public.sl_deposits (appointment_id);

create table public.sl_waitlist (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  customer_id uuid not null references public.customers(id),
  product_id uuid references public.sl_services(product_id),
  staff_id uuid references public.profiles(id),
  wanted_on date not null,
  from_time time not null,
  to_time time not null,
  note text check (note is null or length(note) <= 200),
  status text not null default 'waiting' check (status in ('waiting', 'booked', 'left')),
  appointment_id uuid references public.sl_appointments(id) on delete set null,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (to_time > from_time)
);
create index sl_waitlist_day_idx on public.sl_waitlist (branch_id, wanted_on) where status = 'waiting';

create table public.sl_packages (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  name text not null check (length(trim(name)) between 1 and 60),
  product_id uuid not null references public.sl_services(product_id),
  sessions integer not null check (sessions between 2 and 100),
  price numeric(12,2) not null check (price > 0),
  valid_days integer not null check (valid_days between 7 and 730),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  deleted_at timestamptz
);
create unique index sl_packages_name_uq on public.sl_packages (branch_id, lower(trim(name))) where deleted_at is null;

create table public.sl_client_packages (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  customer_id uuid not null references public.customers(id),
  package_id uuid not null references public.sl_packages(id),
  product_id uuid not null references public.sl_services(product_id),
  sessions_total integer not null,
  sessions_left integer not null check (sessions_left >= 0),
  unit_value numeric(12,2) not null check (unit_value >= 0),   -- lo que vale cada sesión (para la comisión)
  expires_on date not null,
  order_id uuid not null references public.orders(id),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create index sl_client_packages_customer_idx on public.sl_client_packages (customer_id, product_id);
alter table public.sl_items add constraint sl_items_client_package_fk foreign key (client_package_id) references public.sl_client_packages(id);

create table public.sl_gift_cards (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  code text not null unique check (code ~ '^GC[0-9A-Z]{8}$'),
  amount numeric(12,2) not null check (amount > 0),
  balance numeric(12,2) not null check (balance >= 0),
  to_name text check (to_name is null or length(to_name) <= 80),
  buyer_id uuid not null references public.customers(id),
  order_id uuid not null references public.orders(id),
  expires_on date not null,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);

create table public.sl_gift_uses (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  gift_card_id uuid not null references public.sl_gift_cards(id),
  appointment_id uuid not null references public.sl_appointments(id) on delete cascade,
  order_id uuid references public.orders(id),
  amount numeric(12,2) not null check (amount > 0),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);

create table public.sl_consents (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  customer_id uuid not null references public.customers(id),
  signer_name text not null check (length(trim(signer_name)) between 3 and 120),
  consent_text text not null,
  health jsonb not null default '{}'::jsonb,           -- respuestas sí/no del cuestionario
  health_flag boolean not null default false,          -- respondió que sí a alguna: revisar antes de empezar
  health_note text check (health_note is null or length(health_note) <= 500),
  signature text not null check (length(signature) between 100 and 300000),  -- imagen de la firma (PNG en base64)
  signed_at timestamptz not null default now(),
  created_by uuid default auth.uid()
);
create index sl_consents_customer_idx on public.sl_consents (customer_id, signed_at desc);

do $t$
declare t text;
begin
  -- Con sucursal: la organización y la empresa salen de la sucursal
  foreach t in array array['sl_settings', 'sl_service_staff', 'sl_resources', 'sl_hours', 'sl_time_off', 'sl_appointments', 'sl_items',
                           'sl_commissions', 'sl_commission_payouts', 'sl_client_notes', 'sl_formulas', 'sl_photos', 'sl_contacts',
                           'sl_deposits', 'sl_waitlist', 'sl_packages', 'sl_client_packages', 'sl_gift_cards', 'sl_gift_uses', 'sl_consents'] loop
    execute format('create trigger %I before insert or update of branch_id on public.%I for each row execute function public.fill_scope_from_branch()', t || '_scope', t);
  end loop;
  foreach t in array array['sl_settings', 'sl_services', 'sl_service_staff', 'sl_resources', 'sl_hours', 'sl_time_off', 'sl_appointments', 'sl_items',
                           'sl_commissions', 'sl_commission_payouts', 'sl_client_notes', 'sl_formulas', 'sl_photos', 'sl_contacts',
                           'sl_deposits', 'sl_waitlist', 'sl_packages', 'sl_client_packages', 'sl_gift_cards', 'sl_gift_uses', 'sl_consents'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create trigger cuenta_solo_lectura after insert or delete or update on public.%I for each row execute function public.org_solo_lectura()', t);
  end loop;
  foreach t in array array['sl_services', 'sl_resources', 'sl_appointments', 'sl_commission_payouts', 'sl_formulas', 'sl_packages',
                           'sl_client_packages', 'sl_gift_cards', 'sl_waitlist'] loop
    execute format('create trigger %I after insert or delete or update on public.%I for each row execute function public.audit_row()', t || '_audit', t);
  end loop;
end $t$;

-- 5. Ayudas internas
create or replace function public._sl_branch(p_branch uuid)
 returns public.branches
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not 'salon' = any(company_modules(b.company_id)) then raise exception 'SALON_OFF'; end if;
  return b;
end $function$;
revoke all on function public._sl_branch(uuid) from public, anon, authenticated;

create or replace function public._sl_need(p_branch uuid, p_key text)
 returns public.branches
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _sl_branch(p_branch);
  if not has_perm(p_key, b.id) then raise exception 'PERM_DENIED'; end if;
  return b;
end $function$;
revoke all on function public._sl_need(uuid, text) from public, anon, authenticated;

create or replace function public._sl_see(p_branch uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select exists (select 1 from unnest(salon_perm_keys()) k where has_perm(k, p_branch));
$function$;
revoke all on function public._sl_see(uuid) from public, anon, authenticated;

create or replace function public._sl_perms(p_branch uuid)
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(jsonb_object_agg(k, has_perm(k, p_branch)), '{}'::jsonb) from unnest(salon_perm_keys()) k;
$function$;
revoke all on function public._sl_perms(uuid) from public, anon, authenticated;

-- Sin el permiso de ver toda la agenda, cada uno ve y toca solo sus propias citas
create or replace function public._sl_all(p_branch uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select has_perm('salon.agenda_all', p_branch);
$function$;
revoke all on function public._sl_all(uuid) from public, anon, authenticated;

-- El profesional (que no administra la sucursal) ve solo sus comisiones
create or replace function public._sl_staff_only(p_branch uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select not (is_platform_admin() or owner_of_branch(p_branch) or is_branch_manager(p_branch))
     and exists (select 1 from memberships m join branches b on b.id = p_branch
                  where m.user_id = auth.uid() and m.is_active and m.deleted_at is null and m.org_id = b.org_id
                    and m.role::text = 'professional'
                    and (m.branch_id = b.id or (m.branch_id is null and (m.company_id is null or m.company_id = b.company_id))));
$function$;
revoke all on function public._sl_staff_only(uuid) from public, anon, authenticated;

-- Quien puede atender: el profesional y quien administra (supervisor, gerente o dueño)
create or replace function public._sl_staff_ok(p_branch uuid, p_user uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select exists (select 1 from memberships m join branches b on b.id = p_branch
                  where m.user_id = p_user and m.is_active and m.deleted_at is null and m.org_id = b.org_id
                    and (m.branch_id = b.id or m.branch_id is null)
                    and m.role::text in ('professional', 'supervisor', 'manager', 'owner'));
$function$;
revoke all on function public._sl_staff_ok(uuid, uuid) from public, anon, authenticated;

-- Ajustes de la sucursal (con sus valores de entrada si nadie los cambió)
create or replace function public._sl_cfg(p_branch uuid)
 returns public.sl_settings
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare s sl_settings%rowtype;
begin
  select * into s from sl_settings where branch_id = p_branch;
  if not found then
    s.branch_id := p_branch; s.slot_minutes := 15; s.product_commission_pct := 0; s.inactive_days := 60; s.deposit_pct := 0;
  end if;
  return s;
end $function$;
revoke all on function public._sl_cfg(uuid) from public, anon, authenticated;

create or replace function public._sl_tz(p_branch uuid)
 returns text
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce((select timezone from branches where id = p_branch), 'UTC');
$function$;
revoke all on function public._sl_tz(uuid) from public, anon, authenticated;

-- Una cita, con el permiso pedido; sin ver toda la agenda, solo si uno de sus servicios es del que la toca
create or replace function public._sl_appointment(p_id uuid, p_key text)
 returns public.sl_appointments
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare a sl_appointments%rowtype;
begin
  select * into a from sl_appointments where id = p_id for update;
  if not found then raise exception 'SL_NOT_FOUND'; end if;
  perform _sl_need(a.branch_id, p_key);
  if not _sl_all(a.branch_id) and not exists (select 1 from sl_items i where i.appointment_id = a.id and i.staff_id = auth.uid()) then
    raise exception 'SL_NOT_YOURS';
  end if;
  return a;
end $function$;
revoke all on function public._sl_appointment(uuid, text) from public, anon, authenticated;

-- Lo que ocupa a un profesional en un servicio: todo el servicio menos su pausa
create or replace function public._sl_ranges(p_from timestamptz, p_to timestamptz, p_pfrom timestamptz, p_pto timestamptz)
 returns setof tstzrange
 language sql
 immutable
 set search_path to 'public'
as $function$
  select tstzrange(p_from, coalesce(p_pfrom, p_to))
  union all
  select tstzrange(p_pto, p_to) where p_pto is not null and p_pto < p_to;
$function$;
revoke all on function public._sl_ranges(timestamptz, timestamptz, timestamptz, timestamptz) from public, anon, authenticated;

-- Por qué no se puede poner un servicio en ese horario (o null si se puede)
create or replace function public._sl_item_problem(p_branch uuid, p_staff uuid, p_resource uuid, p_from timestamptz, p_to timestamptz,
  p_pfrom timestamptz, p_pto timestamptz, p_exclude uuid)
 returns text
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare v_tz text := _sl_tz(p_branch); v_ls timestamp := p_from at time zone v_tz; v_le timestamp := p_to at time zone v_tz;
begin
  -- Dentro del horario del profesional (si tiene horario cargado) y en un solo día
  if exists (select 1 from sl_hours h where h.branch_id = p_branch and h.user_id = p_staff) then
    if v_ls::date <> (v_le - interval '1 second')::date
       or not exists (select 1 from sl_hours h where h.branch_id = p_branch and h.user_id = p_staff
                         and h.weekday = extract(isodow from v_ls)::smallint
                         and v_ls::time >= h.start_time and v_le::time <= h.end_time and v_le::date = v_ls::date) then
      return 'SL_STAFF_HOURS';
    end if;
  end if;
  if exists (select 1 from sl_time_off t where t.branch_id = p_branch and t.user_id = p_staff
                and tstzrange(t.starts_at, t.ends_at) && tstzrange(p_from, p_to)) then
    return 'SL_STAFF_OFF';
  end if;
  if exists (select 1 from sl_items i join sl_appointments a on a.id = i.appointment_id
              where i.staff_id = p_staff and a.status in ('booked', 'arrived') and a.id is distinct from p_exclude
                and i.starts_at < p_to and i.ends_at > p_from
                and exists (select 1 from _sl_ranges(i.starts_at, i.ends_at, i.proc_from, i.proc_to) x,
                                          _sl_ranges(p_from, p_to, p_pfrom, p_pto) y where x && y)) then
    return 'SL_STAFF_BUSY';
  end if;
  if p_resource is not null and exists (select 1 from sl_items i join sl_appointments a on a.id = i.appointment_id
              where i.resource_id = p_resource and a.status in ('booked', 'arrived') and a.id is distinct from p_exclude
                and tstzrange(i.starts_at, i.ends_at) && tstzrange(p_from, p_to)) then
    return 'SL_RESOURCE_BUSY';
  end if;
  return null;
end $function$;
revoke all on function public._sl_item_problem(uuid, uuid, uuid, timestamptz, timestamptz, timestamptz, timestamptz, uuid) from public, anon, authenticated;

-- El primer sillón o cabina libre del tipo que pide el servicio
create or replace function public._sl_free_resource(p_branch uuid, p_kind text, p_from timestamptz, p_to timestamptz, p_exclude uuid)
 returns uuid
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select r.id from sl_resources r
   where r.branch_id = p_branch and r.deleted_at is null and lower(trim(r.kind)) = lower(trim(p_kind))
     and not exists (select 1 from sl_items i join sl_appointments a on a.id = i.appointment_id
                      where i.resource_id = r.id and a.status in ('booked', 'arrived') and a.id is distinct from p_exclude
                        and tstzrange(i.starts_at, i.ends_at) && tstzrange(p_from, p_to))
   order by r.name limit 1;
$function$;
revoke all on function public._sl_free_resource(uuid, text, timestamptz, timestamptz, uuid) from public, anon, authenticated;

-- Cliente de la cita: uno existente de la empresa, o uno nuevo con su nombre y teléfono
create or replace function public._sl_customer(b public.branches, p_customer uuid, p_name text, p_phone text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_cust uuid; v_name text := nullif(left(trim(coalesce(p_name, '')), 120), '');
begin
  if p_customer is not null then
    select id into v_cust from customers where id = p_customer and company_id = b.company_id and deleted_at is null and not is_walk_in;
    if v_cust is null then raise exception 'Cliente inexistente'; end if;
    return v_cust;
  end if;
  if v_name is null then raise exception 'SL_NAME'; end if;
  if length(coalesce(phone_key(p_phone), '')) >= 7 then
    v_cust := customer_by_phone(b.id, v_name, p_phone, null);
  else
    insert into customers (branch_id, name, created_by) values (b.id, v_name, auth.uid()) returning id into v_cust;
  end if;
  return v_cust;
end $function$;
revoke all on function public._sl_customer(public.branches, uuid, text, text) from public, anon, authenticated;

-- Saldo de un pedido al contado (lo que falta cobrar en la caja)
create or replace function public._sl_balance(p_order uuid)
 returns numeric
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(sum(i.amount - installment_paid(i.id)), 0) from installments i join orders o on o.id = i.order_id
   where i.order_id = p_order and o.status = 'confirmed';
$function$;
revoke all on function public._sl_balance(uuid) from public, anon, authenticated;

-- Señas vigentes de una cita (sin las devueltas ni las ya usadas)
create or replace function public._sl_deposit_total(p_appointment uuid)
 returns numeric
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(sum(p.amount), 0) from sl_deposits d join payments p on p.id = d.payment_id
   where d.appointment_id = p_appointment and d.status = 'held';
$function$;
revoke all on function public._sl_deposit_total(uuid) from public, anon, authenticated;

-- Aplica un cobro ya hecho (la seña) a las cuotas de un pedido; devuelve lo que no se aplicó
create or replace function public._sl_allocate(p_order uuid, p_payment uuid, p_amount numeric)
 returns numeric
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_left numeric := p_amount; v_take numeric; i record;
begin
  for i in select ins.id, ins.amount - installment_paid(ins.id) as bal from installments ins
            where ins.order_id = p_order order by ins.number for update loop
    exit when v_left <= 0;
    continue when i.bal <= 0;
    v_take := least(v_left, i.bal);
    insert into payment_allocations (payment_id, installment_id, amount) values (p_payment, i.id, v_take);
    v_left := v_left - v_take;
  end loop;
  return v_left;
end $function$;
revoke all on function public._sl_allocate(uuid, uuid, numeric) from public, anon, authenticated;

-- Un pedido al contado de la sucursal para cobrar en la caja (paquete, tarjeta de regalo, seña retenida)
create or replace function public._sl_order(b public.branches, p_customer uuid, p_label text, p_amount numeric)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_order uuid;
begin
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, notes)
  values (b.id, p_customer, auth.uid(), 'cash', (select base_currency from companies where id = b.company_id), 'counter', left(p_label, 120))
  returning id into v_order;
  insert into order_items (org_id, order_id, description, qty, unit_price, tax_rate, item_kind)
  values (b.org_id, v_order, left(p_label, 120), 1, round(p_amount, 2), 0, 'service');
  update orders set status = 'confirmed' where id = v_order;
  return v_order;
end $function$;
revoke all on function public._sl_order(public.branches, uuid, text, numeric) from public, anon, authenticated;

-- Consentimiento firmado por el cliente en la empresa
create or replace function public._sl_has_consent(p_customer uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select exists (select 1 from sl_consents k join customers c on c.id = p_customer where k.customer_id = p_customer and k.company_id = c.company_id);
$function$;
revoke all on function public._sl_has_consent(uuid) from public, anon, authenticated;

-- Fotos de antes y después en los archivos del cliente: ruta <org>/<cliente>/salon-…
create or replace function public._sl_photo_access(p_name text)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select split_part(p_name, '/', 3) like 'salon-%' and exists (
    select 1 from customers c join branches b on b.company_id = c.company_id and b.deleted_at is null
     where c.id::text = split_part(p_name, '/', 2) and c.org_id::text = split_part(p_name, '/', 1) and c.deleted_at is null
       and 'salon' = any(company_modules(c.company_id)) and has_perm('salon.photos', b.id));
$function$;
revoke all on function public._sl_photo_access(text) from public, anon, authenticated;

create or replace function public.can_access_customer_file(p_name text)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select exists (
    select 1 from customers c
     where c.id::text = split_part(p_name, '/', 2)
       and c.org_id::text = split_part(p_name, '/', 1)
       and c.deleted_at is null
       and (
         exists (select 1 from branches b where b.company_id = c.company_id and b.deleted_at is null
                   and (is_branch_manager(b.id) or has_branch_role(b.id, '{supervisor,vendor}')) and has_perm('customers.view_docs', b.id))
         or exists (select 1 from collection_routes r where r.id = c.route_id and r.collector_id = auth.uid() and r.is_active and r.deleted_at is null
                      and has_perm('loans.customers', c.branch_id))
       ))
    or _used_doc_access(p_name)
    or _sl_photo_access(p_name);
$function$;

create or replace function public.can_upload_customer_file(p_name text)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select exists (
    select 1 from customers c
     where c.id::text = split_part(p_name, '/', 2)
       and c.org_id::text = split_part(p_name, '/', 1)
       and c.deleted_at is null
       and (
         exists (select 1 from branches b where b.company_id = c.company_id and b.deleted_at is null
                   and (is_branch_manager(b.id) or has_branch_role(b.id, '{supervisor,vendor}')) and has_perm('customers.upload_docs', b.id))
         or exists (select 1 from collection_routes r where r.id = c.route_id and r.collector_id = auth.uid() and r.is_active and r.deleted_at is null
                      and has_perm('loans.customers', c.branch_id))
       ))
    or _used_doc_access(p_name)
    or _sl_photo_access(p_name);
$function$;

-- 6. Ajustes, servicios, consumo, sillones y cabinas, horarios y días libres
create or replace function public.sl_setup_save(p_branch uuid, p_slot_minutes integer, p_product_commission numeric, p_inactive_days integer)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _sl_need(p_branch, 'salon.setup');
  if p_slot_minutes is null or p_slot_minutes not in (5, 10, 15, 20, 30, 60) then raise exception 'SL_SLOT'; end if;
  if p_product_commission is null or p_product_commission < 0 or p_product_commission > 100 then raise exception 'SL_COMMISSION'; end if;
  if p_inactive_days is null or p_inactive_days < 15 or p_inactive_days > 365 then raise exception 'SL_INACTIVE_DAYS'; end if;
  insert into sl_settings (branch_id, slot_minutes, product_commission_pct, inactive_days, updated_by, updated_at)
  values (b.id, p_slot_minutes, round(p_product_commission, 2), p_inactive_days, auth.uid(), now())
  on conflict (branch_id) do update set slot_minutes = excluded.slot_minutes, product_commission_pct = excluded.product_commission_pct,
         inactive_days = excluded.inactive_days, updated_by = auth.uid(), updated_at = now();
end $function$;
revoke all on function public.sl_setup_save(uuid, integer, numeric, integer) from public, anon;
grant execute on function public.sl_setup_save(uuid, integer, numeric, integer) to authenticated;

-- Regla de la seña: el porcentaje que se pide al agendar y el plazo para cancelar sin perderla
create or replace function public.sl_deposit_rules_save(p_branch uuid, p_deposit_pct numeric, p_cancel_hours integer)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _sl_need(p_branch, 'salon.deposit_setup');
  if p_deposit_pct is null or p_deposit_pct < 0 or p_deposit_pct > 100 then raise exception 'SL_DEPOSIT_PCT'; end if;
  if p_cancel_hours is not null and (p_cancel_hours < 1 or p_cancel_hours > 168) then raise exception 'SL_CANCEL_HOURS'; end if;
  insert into sl_settings (branch_id, deposit_pct, cancel_hours, updated_by, updated_at)
  values (b.id, round(p_deposit_pct, 2), p_cancel_hours, auth.uid(), now())
  on conflict (branch_id) do update set deposit_pct = excluded.deposit_pct, cancel_hours = excluded.cancel_hours, updated_by = auth.uid(), updated_at = now();
end $function$;
revoke all on function public.sl_deposit_rules_save(uuid, numeric, integer) from public, anon;
grant execute on function public.sl_deposit_rules_save(uuid, numeric, integer) to authenticated;

create or replace function public.sl_consent_text_save(p_branch uuid, p_text text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_text text := nullif(trim(coalesce(p_text, '')), '');
begin
  b := _sl_need(p_branch, 'salon.consent_setup');
  if v_text is not null and length(v_text) > 6000 then raise exception 'SL_CONSENT_TEXT'; end if;
  insert into sl_settings (branch_id, consent_text, updated_by, updated_at) values (b.id, v_text, auth.uid(), now())
  on conflict (branch_id) do update set consent_text = excluded.consent_text, updated_by = auth.uid(), updated_at = now();
end $function$;
revoke all on function public.sl_consent_text_save(uuid, text) from public, anon;
grant execute on function public.sl_consent_text_save(uuid, text) to authenticated;

-- Servicio: nombre y precio en su producto (tipo servicio); duración, pausa, comisión, aviso para volver, sillón o cabina
-- y quiénes lo hacen en la sucursal. Pedir seña y pedir consentimiento son de sus propios permisos.
--   p_staff: [{user_id, commission_pct}] (vacío: lo hace cualquier profesional)
create or replace function public.sl_service_save(p_product uuid, p_branch uuid, p_name text, p_price numeric, p_duration integer,
  p_processing_start integer, p_processing integer, p_commission numeric, p_rebook_days integer, p_resource_kind text, p_staff jsonb,
  p_deposit boolean default null, p_consent boolean default null)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; s sl_services%rowtype; v_id uuid := p_product; v_name text := nullif(left(trim(coalesce(p_name, '')), 80), '');
        v_kind text := nullif(left(trim(coalesce(p_resource_kind, '')), 40), ''); x jsonb; v_user uuid; v_pct numeric; v_sku text;
begin
  b := _sl_need(p_branch, 'salon.services');
  if v_name is null then raise exception 'SL_SERVICE_NAME'; end if;
  if p_price is null or p_price < 0 then raise exception 'Precio inválido'; end if;
  if p_duration is null or p_duration < 5 or p_duration > 600 then raise exception 'SL_DURATION'; end if;
  if (p_processing_start is null) <> (p_processing is null)
     or (p_processing_start is not null and (p_processing_start < 5 or p_processing < 5 or p_processing_start + p_processing >= p_duration)) then
    raise exception 'SL_PROCESSING';
  end if;
  if p_commission is null or p_commission < 0 or p_commission > 100 then raise exception 'SL_COMMISSION'; end if;
  if p_rebook_days is not null and (p_rebook_days < 1 or p_rebook_days > 365) then raise exception 'SL_REBOOK_DAYS'; end if;
  if p_staff is not null and jsonb_typeof(p_staff) <> 'array' then raise exception 'err.invalidData'; end if;
  if exists (select 1 from sl_services x join products p on p.id = x.product_id
              where x.company_id = b.company_id and x.deleted_at is null and lower(trim(p.name)) = lower(v_name) and x.product_id is distinct from p_product) then
    raise exception 'SL_SERVICE_EXISTS';
  end if;
  if v_id is not null then
    select * into s from sl_services where product_id = v_id and company_id = b.company_id and deleted_at is null for update;
    if not found then raise exception 'SL_SERVICE_NOT_FOUND'; end if;
  end if;
  -- Pedir seña y pedir consentimiento: solo con su permiso (sin él, queda como estaba)
  if p_deposit is not null and p_deposit is distinct from coalesce(s.deposit, false) and not has_perm('salon.deposit_setup', b.id) then raise exception 'PERM_DENIED'; end if;
  if p_consent is not null and p_consent is distinct from coalesce(s.consent_required, false) and not has_perm('salon.consent_setup', b.id) then raise exception 'PERM_DENIED'; end if;
  if v_id is null then
    -- Código del servicio: S y un número, como los insumos (I)
    v_sku := 'S' || lpad((select count(*) + 1 from products where company_id = b.company_id)::text, 5, '0');
    while exists (select 1 from products where company_id = b.company_id and sku = v_sku) loop
      v_sku := 'S' || lpad((floor(random() * 99999) + 1)::int::text, 5, '0');
    end loop;
    insert into products (org_id, company_id, sku, name, unit_price, currency, tax_rate, product_type, track_stock, is_sellable, created_by)
    values (b.org_id, b.company_id, v_sku, v_name, round(p_price, 2), (select base_currency from companies where id = b.company_id), 0, 'service', false, true, auth.uid())
    returning id into v_id;
    insert into sl_services (product_id, org_id, company_id, duration_min, processing_start_min, processing_min, commission_pct, rebook_days,
                             resource_kind, deposit, consent_required)
    values (v_id, b.org_id, b.company_id, p_duration, p_processing_start, p_processing, round(p_commission, 2), p_rebook_days, v_kind,
            coalesce(p_deposit, false), coalesce(p_consent, false));
  else
    update products set name = v_name, unit_price = round(p_price, 2), is_active = true where id = v_id;
    update sl_services set duration_min = p_duration, processing_start_min = p_processing_start, processing_min = p_processing,
           commission_pct = round(p_commission, 2), rebook_days = p_rebook_days, resource_kind = v_kind,
           deposit = coalesce(p_deposit, deposit), consent_required = coalesce(p_consent, consent_required)
     where product_id = v_id;
  end if;
  delete from sl_service_staff where product_id = v_id and branch_id = b.id;
  for x in select * from jsonb_array_elements(coalesce(p_staff, '[]'::jsonb)) loop
    v_user := (x->>'user_id')::uuid;
    v_pct := nullif(x->>'commission_pct', '')::numeric;
    if v_user is null or not _sl_staff_ok(b.id, v_user) then raise exception 'SL_STAFF'; end if;
    if v_pct is not null and (v_pct < 0 or v_pct > 100) then raise exception 'SL_COMMISSION'; end if;
    insert into sl_service_staff (product_id, branch_id, user_id, commission_pct) values (v_id, b.id, v_user, round(v_pct, 2))
    on conflict do nothing;
  end loop;
  return v_id;
end $function$;
revoke all on function public.sl_service_save(uuid, uuid, text, numeric, integer, integer, integer, numeric, integer, text, jsonb, boolean, boolean) from public, anon;
grant execute on function public.sl_service_save(uuid, uuid, text, numeric, integer, integer, integer, numeric, integer, text, jsonb, boolean, boolean) to authenticated;

create or replace function public.sl_service_remove(p_product uuid, p_branch uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _sl_need(p_branch, 'salon.services');
  if not exists (select 1 from sl_services where product_id = p_product and company_id = b.company_id and deleted_at is null) then raise exception 'SL_SERVICE_NOT_FOUND'; end if;
  if exists (select 1 from sl_items i join sl_appointments a on a.id = i.appointment_id
              where i.product_id = p_product and a.status in ('booked', 'arrived')) then
    raise exception 'SL_SERVICE_IN_USE';
  end if;
  if exists (select 1 from sl_packages where product_id = p_product and deleted_at is null) then raise exception 'SL_SERVICE_HAS_PACKAGES'; end if;
  update sl_services set deleted_at = now() where product_id = p_product;
  update products set is_active = false where id = p_product;
  delete from sl_service_staff where product_id = p_product;
end $function$;
revoke all on function public.sl_service_remove(uuid, uuid) from public, anon;
grant execute on function public.sl_service_remove(uuid, uuid) to authenticated;

-- Consumo por servicio: lo que se descuenta del inventario cada vez que se cobra (la receta del producto del servicio)
--   p_items: [{product_id, qty}]
create or replace function public.sl_consumption_save(p_product uuid, p_branch uuid, p_items jsonb)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; x jsonb; v_ing uuid; v_qty numeric;
begin
  b := _sl_need(p_branch, 'salon.consumption');
  if not exists (select 1 from sl_services where product_id = p_product and company_id = b.company_id and deleted_at is null) then raise exception 'SL_SERVICE_NOT_FOUND'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) > 30 then raise exception 'err.invalidData'; end if;
  delete from recipes where product_id = p_product;
  for x in select * from jsonb_array_elements(p_items) loop
    v_ing := (x->>'product_id')::uuid;
    v_qty := (x->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 or v_qty > 100000 then raise exception 'Cantidad inválida'; end if;
    if not exists (select 1 from products p where p.id = v_ing and p.company_id = b.company_id and p.deleted_at is null
                     and p.product_type in ('good', 'ingredient') and p.id <> p_product) then
      raise exception 'SL_CONSUMPTION_PRODUCT';
    end if;
    insert into recipes (org_id, product_id, ingredient_id, qty) values (b.org_id, p_product, v_ing, v_qty);
  end loop;
end $function$;
revoke all on function public.sl_consumption_save(uuid, uuid, jsonb) from public, anon;
grant execute on function public.sl_consumption_save(uuid, uuid, jsonb) to authenticated;

create or replace function public.sl_resource_save(p_id uuid, p_branch uuid, p_name text, p_kind text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid := p_id; v_name text := nullif(left(trim(coalesce(p_name, '')), 40), '');
        v_kind text := nullif(left(trim(coalesce(p_kind, '')), 40), '');
begin
  b := _sl_need(p_branch, 'salon.resources');
  if v_name is null or v_kind is null then raise exception 'SL_RESOURCE_NAME'; end if;
  if exists (select 1 from sl_resources where branch_id = b.id and deleted_at is null and lower(trim(name)) = lower(v_name) and id is distinct from p_id) then
    raise exception 'SL_RESOURCE_EXISTS';
  end if;
  if v_id is null then
    insert into sl_resources (branch_id, name, kind) values (b.id, v_name, v_kind) returning id into v_id;
  else
    update sl_resources set name = v_name, kind = v_kind where id = v_id and branch_id = b.id and deleted_at is null;
    if not found then raise exception 'SL_RESOURCE_NOT_FOUND'; end if;
  end if;
  return v_id;
end $function$;
revoke all on function public.sl_resource_save(uuid, uuid, text, text) from public, anon;
grant execute on function public.sl_resource_save(uuid, uuid, text, text) to authenticated;

create or replace function public.sl_resource_remove(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare r sl_resources%rowtype;
begin
  select * into r from sl_resources where id = p_id and deleted_at is null for update;
  if not found then raise exception 'SL_RESOURCE_NOT_FOUND'; end if;
  perform _sl_need(r.branch_id, 'salon.resources');
  if exists (select 1 from sl_items i join sl_appointments a on a.id = i.appointment_id
              where i.resource_id = r.id and a.status in ('booked', 'arrived')) then
    raise exception 'SL_RESOURCE_IN_USE';
  end if;
  update sl_resources set deleted_at = now() where id = r.id;
end $function$;
revoke all on function public.sl_resource_remove(uuid) from public, anon;
grant execute on function public.sl_resource_remove(uuid) to authenticated;

-- Horario semanal de un profesional: reemplaza todo su horario en la sucursal. p_rows: [{weekday, start, end}]
create or replace function public.sl_hours_save(p_branch uuid, p_user uuid, p_rows jsonb)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; x jsonb;
begin
  b := _sl_need(p_branch, 'salon.hours');
  if not _sl_staff_ok(b.id, p_user) then raise exception 'SL_STAFF'; end if;
  if p_rows is null or jsonb_typeof(p_rows) <> 'array' or jsonb_array_length(p_rows) > 21 then raise exception 'err.invalidData'; end if;
  delete from sl_hours where branch_id = b.id and user_id = p_user;
  for x in select * from jsonb_array_elements(p_rows) loop
    if (x->>'weekday')::int not between 1 and 7 or (x->>'start')::time is null or (x->>'end')::time is null
       or (x->>'end')::time <= (x->>'start')::time then
      raise exception 'SL_HOURS';
    end if;
    if exists (select 1 from sl_hours h where h.branch_id = b.id and h.user_id = p_user and h.weekday = (x->>'weekday')::smallint
                  and h.start_time < (x->>'end')::time and h.end_time > (x->>'start')::time) then
      raise exception 'SL_HOURS_OVERLAP';
    end if;
    insert into sl_hours (branch_id, user_id, weekday, start_time, end_time)
    values (b.id, p_user, (x->>'weekday')::smallint, (x->>'start')::time, (x->>'end')::time);
  end loop;
end $function$;
revoke all on function public.sl_hours_save(uuid, uuid, jsonb) from public, anon;
grant execute on function public.sl_hours_save(uuid, uuid, jsonb) to authenticated;

-- Día libre o ausencia: no se puede poner encima de citas ya agendadas (hay que moverlas antes)
create or replace function public.sl_time_off_add(p_branch uuid, p_user uuid, p_from timestamptz, p_to timestamptz, p_note text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid;
begin
  b := _sl_need(p_branch, 'salon.hours');
  if not _sl_staff_ok(b.id, p_user) then raise exception 'SL_STAFF'; end if;
  if p_from is null or p_to is null or p_to <= p_from or p_to - p_from > interval '120 days' then raise exception 'SL_TIME_OFF_DATES'; end if;
  if exists (select 1 from sl_items i join sl_appointments a on a.id = i.appointment_id
              where i.staff_id = p_user and i.branch_id = b.id and a.status in ('booked', 'arrived')
                and tstzrange(i.starts_at, i.ends_at) && tstzrange(p_from, p_to)) then
    raise exception 'SL_TIME_OFF_BUSY';
  end if;
  insert into sl_time_off (branch_id, user_id, starts_at, ends_at, note) values (b.id, p_user, p_from, p_to, nullif(left(trim(coalesce(p_note, '')), 120), ''))
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.sl_time_off_add(uuid, uuid, timestamptz, timestamptz, text) from public, anon;
grant execute on function public.sl_time_off_add(uuid, uuid, timestamptz, timestamptz, text) to authenticated;

create or replace function public.sl_time_off_remove(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare t sl_time_off%rowtype;
begin
  select * into t from sl_time_off where id = p_id for update;
  if not found then raise exception 'SL_TIME_OFF_NOT_FOUND'; end if;
  perform _sl_need(t.branch_id, 'salon.hours');
  delete from sl_time_off where id = t.id;
end $function$;
revoke all on function public.sl_time_off_remove(uuid) from public, anon;
grant execute on function public.sl_time_off_remove(uuid) to authenticated;

-- 7. Citas: agendar, mover, cancelar, llegada, no vino, seña y cobro
-- p_items: [{product_id, staff_id, resource_id, starts_at}] en orden; sin starts_at, cada servicio empieza cuando termina el anterior.
create or replace function public.sl_book(p_branch uuid, p_customer uuid, p_name text, p_phone text, p_starts timestamptz, p_items jsonb,
  p_note text, p_waitlist uuid default null)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_cust uuid; v_id uuid; x jsonb; s sl_services%rowtype; pr products%rowtype; v_staff uuid; v_res uuid;
        v_from timestamptz; v_to timestamptz; v_pf timestamptz; v_pt timestamptz; v_cursor timestamptz := p_starts; v_err text; n int := 0;
        v_all boolean;
begin
  b := _sl_need(p_branch, 'salon.book');
  v_all := _sl_all(b.id);
  if p_starts is null or p_starts < now() - interval '1 hour' or p_starts > now() + interval '366 days' then raise exception 'SL_START'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 or jsonb_array_length(p_items) > 8 then
    raise exception 'SL_NO_SERVICES';
  end if;
  perform pg_advisory_xact_lock(hashtext('salon:' || b.id::text));
  v_cust := _sl_customer(b, p_customer, p_name, p_phone);
  insert into sl_appointments (branch_id, customer_id, starts_at, ends_at, note)
  values (b.id, v_cust, p_starts, p_starts + interval '5 minutes', nullif(left(trim(coalesce(p_note, '')), 300), ''))
  returning id into v_id;
  for x in select * from jsonb_array_elements(p_items) loop
    select * into s from sl_services where product_id = (x->>'product_id')::uuid and company_id = b.company_id and deleted_at is null;
    if not found then raise exception 'SL_SERVICE_NOT_FOUND'; end if;
    select * into pr from products where id = s.product_id;
    v_staff := (x->>'staff_id')::uuid;
    if v_staff is null or not _sl_staff_ok(b.id, v_staff) then raise exception 'SL_STAFF'; end if;
    if not v_all and v_staff <> auth.uid() then raise exception 'SL_NOT_YOURS'; end if;
    if exists (select 1 from sl_service_staff ss where ss.product_id = s.product_id and ss.branch_id = b.id)
       and not exists (select 1 from sl_service_staff ss where ss.product_id = s.product_id and ss.branch_id = b.id and ss.user_id = v_staff) then
      raise exception 'SL_STAFF_SERVICE';
    end if;
    v_from := coalesce((x->>'starts_at')::timestamptz, v_cursor);
    v_to := v_from + make_interval(mins => s.duration_min);
    v_pf := case when s.processing_start_min is not null then v_from + make_interval(mins => s.processing_start_min) end;
    v_pt := case when s.processing_start_min is not null then v_pf + make_interval(mins => s.processing_min) end;
    v_res := nullif(x->>'resource_id', '')::uuid;
    if s.resource_kind is not null then
      if v_res is null then
        v_res := _sl_free_resource(b.id, s.resource_kind, v_from, v_to, null);
        if v_res is null then raise exception 'SL_NO_RESOURCE'; end if;
      elsif not exists (select 1 from sl_resources r where r.id = v_res and r.branch_id = b.id and r.deleted_at is null
                          and lower(trim(r.kind)) = lower(trim(s.resource_kind))) then
        raise exception 'SL_RESOURCE_KIND';
      end if;
    elsif v_res is not null and not exists (select 1 from sl_resources r where r.id = v_res and r.branch_id = b.id and r.deleted_at is null) then
      raise exception 'SL_RESOURCE_NOT_FOUND';
    end if;
    v_err := _sl_item_problem(b.id, v_staff, v_res, v_from, v_to, v_pf, v_pt, null);
    if v_err is not null then raise exception '%', v_err; end if;
    insert into sl_items (branch_id, appointment_id, product_id, staff_id, resource_id, starts_at, ends_at, proc_from, proc_to, price, sort)
    values (b.id, v_id, s.product_id, v_staff, v_res, v_from, v_to, v_pf, v_pt, pr.unit_price, n);
    v_cursor := v_to;
    n := n + 1;
  end loop;
  update sl_appointments set starts_at = (select min(starts_at) from sl_items where appointment_id = v_id),
         ends_at = (select max(ends_at) from sl_items where appointment_id = v_id)
   where id = v_id;
  if p_waitlist is not null then
    update sl_waitlist set status = 'booked', appointment_id = v_id, updated_at = now()
     where id = p_waitlist and branch_id = b.id and status = 'waiting' and customer_id = v_cust;
    if not found then raise exception 'SL_WAITLIST_NOT_FOUND'; end if;
  end if;
  return v_id;
end $function$;
revoke all on function public.sl_book(uuid, uuid, text, text, timestamptz, jsonb, text, uuid) from public, anon;
grant execute on function public.sl_book(uuid, uuid, text, text, timestamptz, jsonb, text, uuid) to authenticated;

-- Mover una cita a otra hora (los servicios conservan su orden y su profesional)
create or replace function public.sl_move(p_appointment uuid, p_starts timestamptz)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare a sl_appointments%rowtype; v_delta interval; i record; v_err text;
begin
  a := _sl_appointment(p_appointment, 'salon.book');
  if a.status <> 'booked' then raise exception 'SL_NOT_BOOKED'; end if;
  if p_starts is null or p_starts < now() - interval '1 hour' or p_starts > now() + interval '366 days' then raise exception 'SL_START'; end if;
  perform pg_advisory_xact_lock(hashtext('salon:' || a.branch_id::text));
  v_delta := p_starts - a.starts_at;
  update sl_items set starts_at = starts_at + v_delta, ends_at = ends_at + v_delta, proc_from = proc_from + v_delta, proc_to = proc_to + v_delta
   where appointment_id = a.id;
  for i in select * from sl_items where appointment_id = a.id loop
    v_err := _sl_item_problem(a.branch_id, i.staff_id, i.resource_id, i.starts_at, i.ends_at, i.proc_from, i.proc_to, a.id);
    if v_err is not null then raise exception '%', v_err; end if;
  end loop;
  update sl_appointments set starts_at = starts_at + v_delta, ends_at = ends_at + v_delta where id = a.id;
end $function$;
revoke all on function public.sl_move(uuid, timestamptz) from public, anon;
grant execute on function public.sl_move(uuid, timestamptz) to authenticated;

-- Seña de la cita retenida (cancelación tarde o no vino): se cierra un pedido por la seña y se le aplica
create or replace function public._sl_keep_deposits(a public.sl_appointments, p_label text)
 returns numeric
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_dep numeric := _sl_deposit_total(a.id); v_order uuid; d record;
begin
  if v_dep <= 0 then return 0; end if;
  select * into b from branches where id = a.branch_id;
  v_order := _sl_order(b, a.customer_id, p_label || ' · ' || to_char(a.starts_at at time zone _sl_tz(a.branch_id), 'DD/MM/YYYY HH24:MI'), v_dep);
  for d in select sd.id, p.id as payment_id, p.amount from sl_deposits sd join payments p on p.id = sd.payment_id
            where sd.appointment_id = a.id and sd.status = 'held' loop
    perform _sl_allocate(v_order, d.payment_id, d.amount);
    update sl_deposits set status = 'kept' where id = d.id;
  end loop;
  return v_dep;
end $function$;
revoke all on function public._sl_keep_deposits(public.sl_appointments, text) from public, anon, authenticated;

-- Devuelve las señas de la cita (reverso del cobro en la caja donde se cobró)
create or replace function public._sl_refund_deposits(p_appointment uuid)
 returns numeric
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare p payments%rowtype; sd record; v_late boolean; v_total numeric := 0;
begin
  for sd in select d.id, d.payment_id from sl_deposits d where d.appointment_id = p_appointment and d.status = 'held' loop
    select * into p from payments where id = sd.payment_id;
    v_late := exists (select 1 from register_shifts where id = p.shift_id and status <> 'open');
    insert into payments (branch_id, customer_id, origin_type, shift_id, collected_by, method, amount, currency,
                          custody_status, reverses_payment_id, needs_review, review_note, collected_at)
    values (p.branch_id, p.customer_id, p.origin_type, p.shift_id, auth.uid(), p.method, -p.amount, p.currency,
            p.custody_status, p.id, v_late, case when v_late then 'Devolución de seña del salón después del cierre de caja' end, now());
    update sl_deposits set status = 'refunded' where id = sd.id;
    v_total := v_total + p.amount;
  end loop;
  return v_total;
end $function$;
revoke all on function public._sl_refund_deposits(uuid) from public, anon, authenticated;

-- Cancelar: dentro del plazo de la sucursal es cancelación tarde y la seña queda retenida; si no, se devuelve
create or replace function public.sl_cancel(p_appointment uuid, p_reason text)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare a sl_appointments%rowtype; c sl_settings%rowtype; v_late boolean; v_kept numeric := 0; v_refund numeric := 0;
begin
  a := _sl_appointment(p_appointment, 'salon.cancel');
  if a.status not in ('booked', 'arrived') then raise exception 'SL_NOT_BOOKED'; end if;
  c := _sl_cfg(a.branch_id);
  v_late := c.cancel_hours is not null and now() > a.starts_at - make_interval(hours => c.cancel_hours);
  if v_late then v_kept := _sl_keep_deposits(a, 'Seña retenida por cancelación tarde');
  else v_refund := _sl_refund_deposits(a.id); end if;
  update sl_appointments set status = 'cancelled', cancelled_at = now(), cancelled_by = auth.uid(), late_cancel = v_late,
         cancel_reason = nullif(left(trim(coalesce(p_reason, '')), 200), '')
   where id = a.id;
  return jsonb_build_object('late', v_late, 'deposit_kept', v_kept, 'deposit_refunded', v_refund);
end $function$;
revoke all on function public.sl_cancel(uuid, text) from public, anon;
grant execute on function public.sl_cancel(uuid, text) to authenticated;

-- Llegó el cliente: los servicios que piden consentimiento no se empiezan sin él
create or replace function public.sl_arrive(p_appointment uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare a sl_appointments%rowtype;
begin
  a := _sl_appointment(p_appointment, 'salon.checkin');
  if a.status <> 'booked' then raise exception 'SL_NOT_BOOKED'; end if;
  if (a.starts_at at time zone _sl_tz(a.branch_id))::date <> branch_today(a.branch_id) then raise exception 'SL_NOT_TODAY'; end if;
  if exists (select 1 from sl_items i join sl_services s on s.product_id = i.product_id where i.appointment_id = a.id and s.consent_required)
     and not _sl_has_consent(a.customer_id) then
    raise exception 'SL_CONSENT';
  end if;
  update sl_appointments set status = 'arrived', arrived_at = now() where id = a.id;
end $function$;
revoke all on function public.sl_arrive(uuid) from public, anon;
grant execute on function public.sl_arrive(uuid) to authenticated;

-- No vino: la cita ya empezó y el cliente no llegó; la seña queda retenida
create or replace function public.sl_no_show(p_appointment uuid)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare a sl_appointments%rowtype; v_kept numeric;
begin
  a := _sl_appointment(p_appointment, 'salon.no_show');
  if a.status <> 'booked' then raise exception 'SL_NOT_BOOKED'; end if;
  if a.starts_at > now() then raise exception 'SL_NOT_STARTED'; end if;
  v_kept := _sl_keep_deposits(a, 'Seña retenida por no presentarse');
  update sl_appointments set status = 'no_show' where id = a.id;
  return jsonb_build_object('deposit_kept', v_kept);
end $function$;
revoke all on function public.sl_no_show(uuid) from public, anon;
grant execute on function public.sl_no_show(uuid) to authenticated;

-- Seña: se cobra en la caja abierta de quien la recibe; p_uuid evita cobrarla dos veces
create or replace function public.sl_deposit_pay(p_appointment uuid, p_method payment_method, p_amount numeric, p_uuid uuid)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare a sl_appointments%rowtype; sh register_shifts%rowtype; v_pay uuid; v_total numeric;
begin
  if p_uuid is not null then
    select id into v_pay from payments where offline_uuid = p_uuid;
    if v_pay is not null then return v_pay; end if;
  end if;
  a := _sl_appointment(p_appointment, 'salon.deposit');
  if a.status not in ('booked', 'arrived') then raise exception 'SL_NOT_BOOKED'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Monto inválido'; end if;
  v_total := (select coalesce(sum(price), 0) from sl_items where appointment_id = a.id);
  if _sl_deposit_total(a.id) + p_amount > v_total + 0.004 then raise exception 'SL_DEPOSIT_EXCEEDS'; end if;
  sh := my_open_shift();
  if sh.id is null or sh.branch_id <> a.branch_id then raise exception 'Necesita un turno de caja abierto propio en esta sucursal'; end if;
  insert into payments (branch_id, customer_id, origin_type, shift_id, collected_by, method, amount, currency, custody_status, offline_uuid, collected_at)
  values (a.branch_id, a.customer_id, 'pos_counter', sh.id, auth.uid(), p_method, round(p_amount, 2),
          (select base_currency from companies where id = a.company_id),
          (case when p_method <> 'cash' then 'direct_to_account' else 'in_register' end)::custody_status, p_uuid, now())
  returning id into v_pay;
  insert into sl_deposits (branch_id, appointment_id, payment_id) values (a.branch_id, a.id, v_pay);
  return v_pay;
end $function$;
revoke all on function public.sl_deposit_pay(uuid, payment_method, numeric, uuid) from public, anon;
grant execute on function public.sl_deposit_pay(uuid, payment_method, numeric, uuid) to authenticated;

-- Descuenta del inventario lo que se usó cuando la cita no deja nada por cobrar (todo pagado con paquete o tarjeta)
create or replace function public._sl_consume(p_branch uuid, p_product uuid, p_qty numeric, p_appointment uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_wh uuid := default_warehouse(p_branch); pr products%rowtype; rc record;
begin
  select * into pr from products where id = p_product;
  if pr.track_stock then
    if v_wh is null then raise exception 'La sucursal no tiene almacén por defecto'; end if;
    perform post_stock(p_branch, v_wh, pr.id, -p_qty, 'sale', pr.cost, 'sl_appointments', p_appointment);
  end if;
  for rc in select r.ingredient_id, r.qty, p2.track_stock, p2.cost from recipes r join products p2 on p2.id = r.ingredient_id where r.product_id = p_product loop
    if rc.track_stock then
      if v_wh is null then raise exception 'La sucursal no tiene almacén por defecto'; end if;
      perform post_stock(p_branch, v_wh, rc.ingredient_id, -p_qty * rc.qty, 'recipe_consumption', rc.cost, 'sl_appointments', p_appointment);
    end if;
  end loop;
end $function$;
revoke all on function public._sl_consume(uuid, uuid, numeric, uuid) from public, anon, authenticated;

-- Cobrar la cita: arma la cuenta con sus servicios, los productos vendidos y la propina; descuenta la sesión del paquete,
-- el saldo de la tarjeta de regalo y la seña; deja las comisiones de cada profesional. La cuenta se cobra ahí mismo (sl_pay)
-- o en la caja.
--   p_items: [{id, price, client_package_id}] (sin precio: el de la cita; cambiarlo es un permiso aparte)
--   p_products: [{product_id, qty, staff_id}]
create or replace function public.sl_checkout(p_appointment uuid, p_items jsonb, p_products jsonb, p_tip numeric, p_tip_staff uuid,
  p_gift_code text, p_gift_amount numeric)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare a sl_appointments%rowtype; b branches%rowtype; c sl_settings%rowtype; v_today date; i record; x jsonb; v_price numeric;
        cp sl_client_packages%rowtype; g sl_gift_cards%rowtype; pr products%rowtype; v_lines jsonb := '[]'::jsonb; v_line jsonb;
        v_total numeric := 0; v_gift numeric := 0; v_left numeric; v_cut numeric; k int; v_order uuid; v_item uuid; v_pct numeric;
        v_tip numeric := round(coalesce(p_tip, 0), 2); v_tip_staff uuid; v_staff uuid; d record; v_dep numeric := 0; v_qty numeric;
begin
  a := _sl_appointment(p_appointment, 'salon.checkout');
  if a.status not in ('booked', 'arrived') then raise exception 'SL_NOT_BOOKED'; end if;
  select * into b from branches where id = a.branch_id;
  c := _sl_cfg(b.id);
  v_today := branch_today(b.id);
  if (a.starts_at at time zone _sl_tz(b.id))::date > v_today then raise exception 'SL_NOT_TODAY'; end if;
  if exists (select 1 from sl_items it join sl_services s on s.product_id = it.product_id where it.appointment_id = a.id and s.consent_required)
     and not _sl_has_consent(a.customer_id) then
    raise exception 'SL_CONSENT';
  end if;
  if p_items is not null and jsonb_typeof(p_items) <> 'array' then raise exception 'err.invalidData'; end if;
  if p_products is not null and (jsonb_typeof(p_products) <> 'array' or jsonb_array_length(p_products) > 50) then raise exception 'err.invalidData'; end if;

  -- Servicios de la cita
  for i in select it.*, pd.name, pd.tax_rate, s.commission_pct as service_pct,
                  (select ss.commission_pct from sl_service_staff ss where ss.product_id = it.product_id and ss.branch_id = it.branch_id and ss.user_id = it.staff_id) as staff_pct
             from sl_items it join products pd on pd.id = it.product_id join sl_services s on s.product_id = it.product_id
            where it.appointment_id = a.id order by it.sort, it.starts_at loop
    x := (select e from jsonb_array_elements(coalesce(p_items, '[]'::jsonb)) e where (e->>'id')::uuid = i.id);
    v_price := round(coalesce((x->>'price')::numeric, i.price), 2);
    if v_price < 0 then raise exception 'Precio inválido'; end if;
    if v_price <> i.price and not has_perm('salon.price', b.id) then raise exception 'PERM_DENIED'; end if;
    v_pct := coalesce(i.staff_pct, i.service_pct);
    if nullif(x->>'client_package_id', '') is not null then
      select * into cp from sl_client_packages where id = (x->>'client_package_id')::uuid for update;
      if not found or cp.customer_id <> a.customer_id or cp.product_id <> i.product_id or cp.company_id <> a.company_id then raise exception 'SL_PACKAGE'; end if;
      if cp.sessions_left <= 0 or cp.expires_on < v_today then raise exception 'SL_PACKAGE_USED'; end if;
      if _sl_balance(cp.order_id) > 0.004 then raise exception 'SL_PACKAGE_UNPAID'; end if;
      update sl_client_packages set sessions_left = sessions_left - 1 where id = cp.id;
      update sl_items set client_package_id = cp.id where id = i.id;
      v_lines := v_lines || jsonb_build_object('item', i.id, 'product', i.product_id, 'desc', left(i.name, 80) || ' · paquete', 'qty', 1,
                                               'price', 0, 'tax', i.tax_rate, 'kind', 'service', 'staff', i.staff_id,
                                               'base', cp.unit_value, 'pct', v_pct, 'service', true);
    else
      v_lines := v_lines || jsonb_build_object('item', i.id, 'product', i.product_id, 'desc', left(i.name, 80), 'qty', 1,
                                               'price', v_price, 'tax', i.tax_rate, 'kind', 'service', 'staff', i.staff_id,
                                               'base', v_price, 'pct', v_pct, 'service', true);
    end if;
    update sl_items set price = v_price where id = i.id;
  end loop;

  -- Productos vendidos en la cita, con el profesional que los vendió
  for x in select * from jsonb_array_elements(coalesce(p_products, '[]'::jsonb)) loop
    select * into pr from products where id = (x->>'product_id')::uuid and company_id = b.company_id and is_active and is_sellable
       and deleted_at is null and product_type in ('good', 'combo');
    if not found then raise exception 'Producto no disponible'; end if;
    v_qty := (x->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 or v_qty > 1000 then raise exception 'Cantidad inválida'; end if;
    v_staff := nullif(x->>'staff_id', '')::uuid;
    if v_staff is not null and not _sl_staff_ok(b.id, v_staff) then raise exception 'SL_STAFF'; end if;
    v_lines := v_lines || jsonb_build_object('product', pr.id, 'desc', left(pr.name, 80), 'qty', v_qty, 'price', pr.unit_price, 'tax', pr.tax_rate,
                                             'kind', 'product', 'staff', v_staff, 'base', round(v_qty * pr.unit_price, 2),
                                             'pct', c.product_commission_pct, 'service', false);
  end loop;

  -- Tarjeta de regalo: su saldo se descuenta de los servicios
  if nullif(trim(coalesce(p_gift_code, '')), '') is not null then
    select * into g from sl_gift_cards where code = upper(trim(p_gift_code)) and company_id = a.company_id for update;
    if not found then raise exception 'SL_GIFT_NOT_FOUND'; end if;
    if g.balance <= 0 or g.expires_on < v_today then raise exception 'SL_GIFT_EMPTY'; end if;
    if _sl_balance(g.order_id) > 0.004 then raise exception 'SL_GIFT_UNPAID'; end if;
    v_left := least(g.balance, coalesce(nullif(p_gift_amount, 0), g.balance),
                    (select coalesce(sum((l->>'price')::numeric), 0) from jsonb_array_elements(v_lines) l where (l->>'service')::boolean));
    if v_left <= 0 then raise exception 'SL_GIFT_NOTHING'; end if;
    v_gift := v_left;
    for k in 0 .. jsonb_array_length(v_lines) - 1 loop
      exit when v_left <= 0;
      v_line := v_lines->k;
      continue when not (v_line->>'service')::boolean or (v_line->>'price')::numeric <= 0;
      v_cut := least(v_left, (v_line->>'price')::numeric);
      v_lines := jsonb_set(v_lines, array[k::text], v_line || jsonb_build_object('price', (v_line->>'price')::numeric - v_cut,
                                                                              'desc', (v_line->>'desc') || ' · tarjeta de regalo'));
      v_left := v_left - v_cut;
    end loop;
    update sl_gift_cards set balance = balance - v_gift where id = g.id;
  end if;

  -- Propina: para el profesional que se indique (o el del primer servicio)
  if v_tip < 0 then raise exception 'Monto inválido'; end if;
  if v_tip > 0 then
    if not has_perm('salon.tips', b.id) then raise exception 'PERM_DENIED'; end if;
    v_tip_staff := coalesce(p_tip_staff, (select staff_id from sl_items where appointment_id = a.id order by sort, starts_at limit 1));
    if not exists (select 1 from sl_items where appointment_id = a.id and staff_id = v_tip_staff) then raise exception 'SL_STAFF'; end if;
  end if;

  v_total := (select coalesce(sum(round((l->>'qty')::numeric * (l->>'price')::numeric, 2)), 0) from jsonb_array_elements(v_lines) l) + v_tip;
  v_dep := _sl_deposit_total(a.id);
  if v_dep > v_total + 0.004 then raise exception 'SL_DEPOSIT_EXCEEDS'; end if;

  if v_total > 0 then
    insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, notes, tip_amount)
    values (b.id, a.customer_id, auth.uid(), 'cash', (select base_currency from companies where id = b.company_id), 'counter',
            'Cita · ' || to_char(a.starts_at at time zone _sl_tz(b.id), 'DD/MM/YYYY HH24:MI'), v_tip)
    returning id into v_order;
    for v_line in select * from jsonb_array_elements(v_lines) loop
      insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate, item_kind, technician_id)
      values (b.org_id, v_order, (v_line->>'product')::uuid, v_line->>'desc', (v_line->>'qty')::numeric, (v_line->>'price')::numeric,
              coalesce((v_line->>'tax')::numeric, 0), v_line->>'kind', nullif(v_line->>'staff', '')::uuid)
      returning id into v_item;
      if v_line ? 'item' then update sl_items set order_item_id = v_item where id = (v_line->>'item')::uuid; end if;
    end loop;
    update orders set status = 'confirmed' where id = v_order;
    for d in select sd.id, p.id as payment_id, p.amount from sl_deposits sd join payments p on p.id = sd.payment_id
              where sd.appointment_id = a.id and sd.status = 'held' loop
      if _sl_allocate(v_order, d.payment_id, d.amount) > 0.004 then raise exception 'SL_DEPOSIT_EXCEEDS'; end if;
      update sl_deposits set status = 'applied' where id = d.id;
    end loop;
  else
    -- Nada por cobrar: igual se descuenta del inventario lo que se usó
    for v_line in select * from jsonb_array_elements(v_lines) loop
      perform _sl_consume(b.id, (v_line->>'product')::uuid, (v_line->>'qty')::numeric, a.id);
    end loop;
  end if;
  if g.id is not null then
    insert into sl_gift_uses (branch_id, gift_card_id, appointment_id, order_id, amount) values (b.id, g.id, a.id, v_order, v_gift);
  end if;

  -- Comisiones de cada profesional
  insert into sl_commissions (branch_id, appointment_id, order_id, staff_id, kind, description, base, pct, amount, earned_on)
  select b.id, a.id, v_order, (l->>'staff')::uuid, l->>'kind', l->>'desc', (l->>'base')::numeric, (l->>'pct')::numeric,
         round((l->>'base')::numeric * (l->>'pct')::numeric / 100, 2), v_today
    from jsonb_array_elements(v_lines) l
   where nullif(l->>'staff', '') is not null and (l->>'pct')::numeric > 0 and (l->>'base')::numeric > 0;
  if v_tip > 0 then
    insert into sl_commissions (branch_id, appointment_id, order_id, staff_id, kind, description, base, pct, amount, earned_on)
    values (b.id, a.id, v_order, v_tip_staff, 'tip', 'Propina', v_tip, 100, v_tip, v_today);
  end if;
  update sl_appointments set status = 'done', done_at = now(), order_id = v_order, arrived_at = coalesce(arrived_at, now()) where id = a.id;
  return jsonb_build_object('order_id', v_order, 'total', v_total, 'deposit', v_dep, 'gift', v_gift,
                            'balance', case when v_order is not null then _sl_balance(v_order) else 0 end);
end $function$;
revoke all on function public.sl_checkout(uuid, jsonb, jsonb, numeric, uuid, text, numeric) from public, anon;
grant execute on function public.sl_checkout(uuid, jsonb, jsonb, numeric, uuid, text, numeric) to authenticated;

-- Cobrar en la caja propia, desde la agenda, una cuenta de belleza: la de una cita (permiso "Cobrar la cita"), la de un
-- paquete (permiso "Vender paquetes") o la de una tarjeta de regalo (permiso "Vender tarjetas de regalo"). Lo que no se
-- cobre aquí queda para cobrar en la caja.
create or replace function public.sl_pay(p_order uuid, p_method payment_method, p_amount numeric, p_uuid uuid)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare o orders%rowtype; v_branch uuid; v_perm text; sh register_shifts%rowtype; v_pay uuid;
begin
  if p_uuid is not null then
    select id into v_pay from payments where offline_uuid = p_uuid;
    if v_pay is not null then return v_pay; end if;
  end if;
  select * into o from orders where id = p_order for update;
  if not found or o.status <> 'confirmed' then raise exception 'SL_NOT_FOUND'; end if;
  select branch_id, 'salon.checkout' into v_branch, v_perm from sl_appointments where order_id = o.id;
  if v_branch is null then select branch_id, 'salon.packages' into v_branch, v_perm from sl_client_packages where order_id = o.id; end if;
  if v_branch is null then select branch_id, 'salon.gift_cards' into v_branch, v_perm from sl_gift_cards where order_id = o.id; end if;
  if v_branch is null then raise exception 'SL_NOT_FOUND'; end if;
  perform _sl_need(v_branch, v_perm);
  if p_amount is null or p_amount <= 0 then raise exception 'Monto inválido'; end if;
  if round(p_amount, 2) > _sl_balance(o.id) + 0.004 then raise exception 'El monto excede la deuda pendiente'; end if;
  sh := my_open_shift();
  if sh.id is null or sh.branch_id <> v_branch then raise exception 'Necesita un turno de caja abierto propio en esta sucursal'; end if;
  insert into payments (branch_id, customer_id, origin_type, shift_id, collected_by, method, amount, currency, custody_status, offline_uuid, collected_at)
  values (v_branch, o.customer_id, 'pos_counter', sh.id, auth.uid(), p_method, round(p_amount, 2), o.currency,
          (case when p_method <> 'cash' then 'direct_to_account' else 'in_register' end)::custody_status, p_uuid, now())
  returning id into v_pay;
  if _sl_allocate(o.id, v_pay, round(p_amount, 2)) > 0.004 then raise exception 'El monto excede la deuda pendiente'; end if;
  return v_pay;
end $function$;
revoke all on function public.sl_pay(uuid, payment_method, numeric, uuid) from public, anon;
grant execute on function public.sl_pay(uuid, payment_method, numeric, uuid) to authenticated;

-- 8. Lista de espera, paquetes, tarjetas de regalo y consentimiento (opcionales)
create or replace function public.sl_waitlist_add(p_branch uuid, p_customer uuid, p_name text, p_phone text, p_product uuid, p_staff uuid,
  p_date date, p_from time, p_to time, p_note text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_cust uuid; v_id uuid;
begin
  b := _sl_need(p_branch, 'salon.waitlist');
  if p_date is null or p_date < branch_today(b.id) or p_date > branch_today(b.id) + 90 then raise exception 'SL_WAITLIST_DATE'; end if;
  if p_from is null or p_to is null or p_to <= p_from then raise exception 'SL_WAITLIST_TIME'; end if;
  if p_product is not null and not exists (select 1 from sl_services where product_id = p_product and company_id = b.company_id and deleted_at is null) then
    raise exception 'SL_SERVICE_NOT_FOUND';
  end if;
  if p_staff is not null and not _sl_staff_ok(b.id, p_staff) then raise exception 'SL_STAFF'; end if;
  v_cust := _sl_customer(b, p_customer, p_name, p_phone);
  insert into sl_waitlist (branch_id, customer_id, product_id, staff_id, wanted_on, from_time, to_time, note)
  values (b.id, v_cust, p_product, p_staff, p_date, p_from, p_to, nullif(left(trim(coalesce(p_note, '')), 200), ''))
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.sl_waitlist_add(uuid, uuid, text, text, uuid, uuid, date, time, time, text) from public, anon;
grant execute on function public.sl_waitlist_add(uuid, uuid, text, text, uuid, uuid, date, time, time, text) to authenticated;

create or replace function public.sl_waitlist_remove(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare w sl_waitlist%rowtype;
begin
  select * into w from sl_waitlist where id = p_id and status = 'waiting' for update;
  if not found then raise exception 'SL_WAITLIST_NOT_FOUND'; end if;
  perform _sl_need(w.branch_id, 'salon.waitlist');
  update sl_waitlist set status = 'left', updated_at = now() where id = w.id;
end $function$;
revoke all on function public.sl_waitlist_remove(uuid) from public, anon;
grant execute on function public.sl_waitlist_remove(uuid) to authenticated;

create or replace function public.sl_package_save(p_id uuid, p_branch uuid, p_name text, p_product uuid, p_sessions integer, p_price numeric, p_valid_days integer)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid := p_id; v_name text := nullif(left(trim(coalesce(p_name, '')), 60), '');
begin
  b := _sl_need(p_branch, 'salon.packages_setup');
  if v_name is null then raise exception 'SL_PACKAGE_NAME'; end if;
  if not exists (select 1 from sl_services where product_id = p_product and company_id = b.company_id and deleted_at is null) then raise exception 'SL_SERVICE_NOT_FOUND'; end if;
  if p_sessions is null or p_sessions < 2 or p_sessions > 100 then raise exception 'SL_PACKAGE_SESSIONS'; end if;
  if p_price is null or p_price <= 0 then raise exception 'Precio inválido'; end if;
  if p_valid_days is null or p_valid_days < 7 or p_valid_days > 730 then raise exception 'SL_PACKAGE_DAYS'; end if;
  if exists (select 1 from sl_packages where branch_id = b.id and deleted_at is null and lower(trim(name)) = lower(v_name) and id is distinct from p_id) then
    raise exception 'SL_PACKAGE_EXISTS';
  end if;
  if v_id is null then
    insert into sl_packages (branch_id, name, product_id, sessions, price, valid_days) values (b.id, v_name, p_product, p_sessions, round(p_price, 2), p_valid_days)
    returning id into v_id;
  else
    update sl_packages set name = v_name, product_id = p_product, sessions = p_sessions, price = round(p_price, 2), valid_days = p_valid_days
     where id = v_id and branch_id = b.id and deleted_at is null;
    if not found then raise exception 'SL_PACKAGE_NOT_FOUND'; end if;
  end if;
  return v_id;
end $function$;
revoke all on function public.sl_package_save(uuid, uuid, text, uuid, integer, numeric, integer) from public, anon;
grant execute on function public.sl_package_save(uuid, uuid, text, uuid, integer, numeric, integer) to authenticated;

create or replace function public.sl_package_remove(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare p sl_packages%rowtype;
begin
  select * into p from sl_packages where id = p_id and deleted_at is null for update;
  if not found then raise exception 'SL_PACKAGE_NOT_FOUND'; end if;
  perform _sl_need(p.branch_id, 'salon.packages_setup');
  update sl_packages set deleted_at = now() where id = p.id;   -- los paquetes vendidos siguen valiendo
end $function$;
revoke all on function public.sl_package_remove(uuid) from public, anon;
grant execute on function public.sl_package_remove(uuid) to authenticated;

-- Vender un paquete: queda una cuenta al contado para la caja; las sesiones se usan al cobrar cada cita, ya pagado
create or replace function public.sl_package_sell(p_package uuid, p_customer uuid, p_name text, p_phone text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare p sl_packages%rowtype; b branches%rowtype; v_cust uuid; v_order uuid; v_id uuid;
begin
  select * into p from sl_packages where id = p_package and deleted_at is null;
  if not found then raise exception 'SL_PACKAGE_NOT_FOUND'; end if;
  b := _sl_need(p.branch_id, 'salon.packages');
  v_cust := _sl_customer(b, p_customer, p_name, p_phone);
  v_order := _sl_order(b, v_cust, 'Paquete · ' || p.name, p.price);
  insert into sl_client_packages (branch_id, customer_id, package_id, product_id, sessions_total, sessions_left, unit_value, expires_on, order_id)
  values (b.id, v_cust, p.id, p.product_id, p.sessions, p.sessions, round(p.price / p.sessions, 2), branch_today(b.id) + p.valid_days, v_order)
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.sl_package_sell(uuid, uuid, text, text) from public, anon;
grant execute on function public.sl_package_sell(uuid, uuid, text, text) to authenticated;

-- Vender una tarjeta de regalo: su código sirve en cualquier sucursal de la empresa, ya pagada, hasta su vencimiento
create or replace function public.sl_gift_card_sell(p_branch uuid, p_amount numeric, p_customer uuid, p_name text, p_phone text, p_to_name text,
  p_valid_days integer default 365)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_cust uuid; v_code text; v_order uuid; v_id uuid;
begin
  b := _sl_need(p_branch, 'salon.gift_cards');
  if p_amount is null or p_amount <= 0 or p_amount > 100000 then raise exception 'Monto inválido'; end if;
  if p_valid_days is null or p_valid_days < 30 or p_valid_days > 730 then raise exception 'SL_GIFT_DAYS'; end if;
  v_cust := _sl_customer(b, p_customer, p_name, p_phone);
  loop
    v_code := 'GC' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8));
    exit when not exists (select 1 from sl_gift_cards where code = v_code);
  end loop;
  v_order := _sl_order(b, v_cust, 'Tarjeta de regalo · ' || v_code, p_amount);
  insert into sl_gift_cards (branch_id, code, amount, balance, to_name, buyer_id, order_id, expires_on)
  values (b.id, v_code, round(p_amount, 2), round(p_amount, 2), nullif(left(trim(coalesce(p_to_name, '')), 80), ''), v_cust, v_order,
          branch_today(b.id) + p_valid_days)
  returning id into v_id;
  return jsonb_build_object('id', v_id, 'code', v_code, 'order_id', v_order);
end $function$;
revoke all on function public.sl_gift_card_sell(uuid, numeric, uuid, text, text, text, integer) from public, anon;
grant execute on function public.sl_gift_card_sell(uuid, numeric, uuid, text, text, text, integer) to authenticated;

create or replace function public.sl_gift_card_check(p_branch uuid, p_code text)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; g sl_gift_cards%rowtype;
begin
  b := _sl_branch(p_branch);
  if not (has_perm('salon.checkout', b.id) or has_perm('salon.gift_cards', b.id)) then raise exception 'PERM_DENIED'; end if;
  select * into g from sl_gift_cards where code = upper(trim(coalesce(p_code, ''))) and company_id = b.company_id;
  if not found then raise exception 'SL_GIFT_NOT_FOUND'; end if;
  return jsonb_build_object('code', g.code, 'balance', g.balance, 'amount', g.amount, 'expires_on', g.expires_on, 'to_name', g.to_name,
                            'paid', _sl_balance(g.order_id) <= 0.004, 'expired', g.expires_on < branch_today(b.id));
end $function$;
revoke all on function public.sl_gift_card_check(uuid, text) from public, anon;
grant execute on function public.sl_gift_card_check(uuid, text) to authenticated;

create or replace function public.sl_consent_sign(p_branch uuid, p_customer uuid, p_signer text, p_health jsonb, p_health_note text, p_signature text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_text text; v_signer text := nullif(trim(coalesce(p_signer, '')), ''); v_health jsonb; v_id uuid;
begin
  b := _sl_need(p_branch, 'salon.consent');
  if not exists (select 1 from customers where id = p_customer and company_id = b.company_id and deleted_at is null and not is_walk_in) then
    raise exception 'Cliente inexistente';
  end if;
  v_text := (_sl_cfg(b.id)).consent_text;
  if v_text is null then raise exception 'SL_CONSENT_TEXT'; end if;
  if v_signer is null or length(v_signer) < 3 then raise exception 'SL_SIGNER'; end if;
  if p_signature is null or p_signature !~ '^data:image/png;base64,[A-Za-z0-9+/=]+$' or length(p_signature) not between 100 and 300000 then
    raise exception 'SL_SIGNATURE';
  end if;
  select coalesce(jsonb_object_agg(k, coalesce((p_health->>k)::boolean, false)), '{}'::jsonb) into v_health
    from unnest(array['q1', 'q2', 'q3', 'q4', 'q5', 'q6']) k;
  insert into sl_consents (branch_id, customer_id, signer_name, consent_text, health, health_flag, health_note, signature)
  values (b.id, p_customer, left(v_signer, 120), v_text, v_health, exists (select 1 from jsonb_each_text(v_health) e where e.value = 'true'),
          nullif(left(trim(coalesce(p_health_note, '')), 500), ''), p_signature)
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.sl_consent_sign(uuid, uuid, text, jsonb, text, text) from public, anon;
grant execute on function public.sl_consent_sign(uuid, uuid, text, jsonb, text, text) to authenticated;

create or replace function public.sl_consent_get(p_branch uuid, p_customer uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _sl_need(p_branch, 'salon.consent');
  return (select jsonb_build_object('id', k.id, 'signer', k.signer_name, 'text', k.consent_text, 'health', k.health, 'health_flag', k.health_flag,
                                    'health_note', k.health_note, 'signature', k.signature, 'signed_at', k.signed_at,
                                    'customer', c.name, 'doc', c.tax_id, 'company', co.legal_name)
            from sl_consents k join customers c on c.id = k.customer_id join companies co on co.id = k.company_id
           where k.customer_id = p_customer and k.company_id = b.company_id order by k.signed_at desc limit 1);
end $function$;
revoke all on function public.sl_consent_get(uuid, uuid) from public, anon;
grant execute on function public.sl_consent_get(uuid, uuid) to authenticated;

-- 9. Ficha del cliente: preferencias y alergias, fórmulas de color y fotos de antes y después
create or replace function public.sl_note_save(p_branch uuid, p_customer uuid, p_preferences text, p_allergies text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _sl_need(p_branch, 'salon.client_notes');
  if not exists (select 1 from customers where id = p_customer and company_id = b.company_id and deleted_at is null and not is_walk_in) then
    raise exception 'Cliente inexistente';
  end if;
  insert into sl_client_notes (customer_id, branch_id, preferences, allergies, updated_by, updated_at)
  values (p_customer, b.id, nullif(left(trim(coalesce(p_preferences, '')), 500), ''), nullif(left(trim(coalesce(p_allergies, '')), 300), ''), auth.uid(), now())
  on conflict (customer_id) do update set preferences = excluded.preferences, allergies = excluded.allergies, branch_id = excluded.branch_id,
         updated_by = auth.uid(), updated_at = now();
end $function$;
revoke all on function public.sl_note_save(uuid, uuid, text, text) from public, anon;
grant execute on function public.sl_note_save(uuid, uuid, text, text) to authenticated;

create or replace function public.sl_formula_add(p_branch uuid, p_customer uuid, p_appointment uuid, p_formula text, p_note text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid;
begin
  b := _sl_need(p_branch, 'salon.formulas');
  if not exists (select 1 from customers where id = p_customer and company_id = b.company_id and deleted_at is null and not is_walk_in) then
    raise exception 'Cliente inexistente';
  end if;
  if coalesce(trim(p_formula), '') = '' then raise exception 'SL_FORMULA'; end if;
  if p_appointment is not null and not exists (select 1 from sl_appointments where id = p_appointment and customer_id = p_customer and branch_id = b.id) then
    raise exception 'SL_NOT_FOUND';
  end if;
  insert into sl_formulas (branch_id, customer_id, appointment_id, staff_id, formula, note)
  values (b.id, p_customer, p_appointment, auth.uid(), left(trim(p_formula), 500), nullif(left(trim(coalesce(p_note, '')), 300), ''))
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.sl_formula_add(uuid, uuid, uuid, text, text) from public, anon;
grant execute on function public.sl_formula_add(uuid, uuid, uuid, text, text) to authenticated;

create or replace function public.sl_formula_remove(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare f sl_formulas%rowtype;
begin
  select * into f from sl_formulas where id = p_id for update;
  if not found then raise exception 'SL_FORMULA_NOT_FOUND'; end if;
  perform _sl_need(f.branch_id, 'salon.formulas');
  if f.created_at < now() - interval '1 day' then raise exception 'SL_FORMULA_LOCKED'; end if;   -- el historial no se borra
  delete from sl_formulas where id = f.id;
end $function$;
revoke all on function public.sl_formula_remove(uuid) from public, anon;
grant execute on function public.sl_formula_remove(uuid) to authenticated;

-- La foto ya se subió a los archivos del cliente (ruta <org>/<cliente>/salon-…): aquí queda registrada
create or replace function public.sl_photo_add(p_branch uuid, p_customer uuid, p_appointment uuid, p_kind text, p_path text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid;
begin
  b := _sl_need(p_branch, 'salon.photos');
  if not exists (select 1 from customers where id = p_customer and company_id = b.company_id and deleted_at is null and not is_walk_in) then
    raise exception 'Cliente inexistente';
  end if;
  if p_kind not in ('before', 'after') then raise exception 'err.invalidData'; end if;
  if p_path is null or split_part(p_path, '/', 1) <> b.org_id::text or split_part(p_path, '/', 2) <> p_customer::text
     or split_part(p_path, '/', 3) not like 'salon-%' or length(p_path) > 300 then
    raise exception 'SL_PHOTO_PATH';
  end if;
  if p_appointment is not null and not exists (select 1 from sl_appointments where id = p_appointment and customer_id = p_customer and branch_id = b.id) then
    raise exception 'SL_NOT_FOUND';
  end if;
  insert into sl_photos (branch_id, customer_id, appointment_id, kind, path) values (b.id, p_customer, p_appointment, p_kind, p_path)
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.sl_photo_add(uuid, uuid, uuid, text, text) from public, anon;
grant execute on function public.sl_photo_add(uuid, uuid, uuid, text, text) to authenticated;

-- Quita la foto de la ficha y devuelve su ruta para borrar el archivo
create or replace function public.sl_photo_remove(p_id uuid)
 returns text
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare p sl_photos%rowtype;
begin
  select * into p from sl_photos where id = p_id for update;
  if not found then raise exception 'SL_PHOTO_NOT_FOUND'; end if;
  perform _sl_need(p.branch_id, 'salon.photos');
  delete from sl_photos where id = p.id;
  return p.path;
end $function$;
revoke all on function public.sl_photo_remove(uuid) from public, anon;
grant execute on function public.sl_photo_remove(uuid) to authenticated;

-- 10. Comisiones: cuánto ganó cada profesional (servicios, productos y propinas) y lo que ya se le pagó
create or replace function public.sl_commissions_get(p_branch uuid, p_from date, p_to date)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_mine boolean;
begin
  b := _sl_need(p_branch, 'salon.commissions');
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'Rango de fechas inválido'; end if;
  v_mine := _sl_staff_only(b.id);
  return jsonb_build_object(
    'staff', coalesce((select jsonb_agg(jsonb_build_object('staff_id', x.staff_id, 'name', p.full_name, 'services', x.services, 'products', x.products,
                                     'tips', x.tips, 'total', x.services + x.products + x.tips,
                                     'paid', coalesce((select sum(po.amount) from sl_commission_payouts po where po.branch_id = b.id and po.user_id = x.staff_id
                                                        and po.period_from >= p_from and po.period_to <= p_to), 0)) order by p.full_name)
                         from (select staff_id, sum(amount) filter (where kind = 'service') services, coalesce(sum(amount) filter (where kind = 'product'), 0) products,
                                      coalesce(sum(amount) filter (where kind = 'tip'), 0) tips
                                 from sl_commissions where branch_id = b.id and earned_on between p_from and p_to and (not v_mine or staff_id = auth.uid())
                                group by staff_id) x
                         join profiles p on p.id = x.staff_id), '[]'::jsonb),
    'rows', coalesce((select jsonb_agg(jsonb_build_object('date', r.earned_on, 'staff', p.full_name, 'kind', r.kind, 'description', r.description,
                                    'client', (select c.name from sl_appointments a join customers c on c.id = a.customer_id where a.id = r.appointment_id),
                                    'base', r.base, 'pct', r.pct, 'amount', r.amount) order by r.earned_on desc, r.created_at desc)
                        from (select * from sl_commissions where branch_id = b.id and earned_on between p_from and p_to and (not v_mine or staff_id = auth.uid())
                               order by earned_on desc, created_at desc limit 500) r
                        join profiles p on p.id = r.staff_id), '[]'::jsonb),
    'can_pay', has_perm('salon.pay_commission', b.id));
end $function$;
revoke all on function public.sl_commissions_get(uuid, date, date) from public, anon;
grant execute on function public.sl_commissions_get(uuid, date, date) to authenticated;

-- Pagar comisiones: desde la caja es un gasto del turno abierto de quien paga
create or replace function public.sl_pay_commission(p_branch uuid, p_user uuid, p_from date, p_to date, p_amount numeric, p_from_cash boolean)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid; v_mov uuid; v_name text;
begin
  b := _sl_need(p_branch, 'salon.pay_commission');
  if not _sl_staff_ok(b.id, p_user) then raise exception 'SL_STAFF'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Monto inválido'; end if;
  if p_from is null or p_to is null or p_to < p_from then raise exception 'Rango de fechas inválido'; end if;
  select full_name into v_name from profiles where id = p_user;
  if coalesce(p_from_cash, false) then
    v_mov := add_cash_movement('expense', p_amount, format('Comisión de belleza · %s · %s a %s', v_name, p_from, p_to));
  end if;
  insert into sl_commission_payouts (branch_id, user_id, period_from, period_to, amount, cash_movement_id)
  values (b.id, p_user, p_from, p_to, round(p_amount, 2), v_mov) returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.sl_pay_commission(uuid, uuid, date, date, numeric, boolean) from public, anon;
grant execute on function public.sl_pay_commission(uuid, uuid, date, date, numeric, boolean) to authenticated;

-- 11. Avisos con WhatsApp: citas de mañana, quienes no vinieron, aviso para volver, clientes que no vuelven y lista de espera
create or replace function public.sl_alerts(p_branch uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_today date; v_tz text; v_all boolean; c sl_settings%rowtype; v_wait boolean;
begin
  b := _sl_need(p_branch, 'salon.alerts');
  v_today := branch_today(b.id); v_tz := _sl_tz(b.id); v_all := _sl_all(b.id); c := _sl_cfg(b.id);
  v_wait := has_perm('salon.waitlist', b.id);
  return coalesce((select jsonb_agg(x order by x->>'sort', x->>'date', x->>'name') from (
    -- Citas de mañana para confirmar
    select jsonb_build_object('kind', 'tomorrow', 'sort', '1', 'customer_id', a.customer_id, 'appointment_id', a.id, 'name', cu.name, 'phone', cu.phone,
             'date', (a.starts_at at time zone v_tz)::date, 'time', to_char(a.starts_at at time zone v_tz, 'HH24:MI'),
             'detail', (select string_agg(p.name, ', ' order by i.sort) from sl_items i join products p on p.id = i.product_id where i.appointment_id = a.id)) x
      from sl_appointments a join customers cu on cu.id = a.customer_id
     where a.branch_id = b.id and a.status = 'booked' and (a.starts_at at time zone v_tz)::date = v_today + 1
       and (v_all or exists (select 1 from sl_items i where i.appointment_id = a.id and i.staff_id = auth.uid()))
       and not exists (select 1 from sl_contacts k where k.appointment_id = a.id and k.kind = 'tomorrow')
    union all
    -- No vinieron (y no volvieron a agendar)
    select jsonb_build_object('kind', 'no_show', 'sort', '2', 'customer_id', a.customer_id, 'appointment_id', a.id, 'name', cu.name, 'phone', cu.phone,
             'date', (a.starts_at at time zone v_tz)::date, 'time', to_char(a.starts_at at time zone v_tz, 'HH24:MI'),
             'detail', (select string_agg(p.name, ', ' order by i.sort) from sl_items i join products p on p.id = i.product_id where i.appointment_id = a.id))
      from sl_appointments a join customers cu on cu.id = a.customer_id
     where a.branch_id = b.id and a.status = 'no_show' and (a.starts_at at time zone v_tz)::date >= v_today - 14
       and (v_all or exists (select 1 from sl_items i where i.appointment_id = a.id and i.staff_id = auth.uid()))
       and not exists (select 1 from sl_appointments f where f.customer_id = a.customer_id and f.status = 'booked' and f.starts_at > now())
       and not exists (select 1 from sl_contacts k where k.appointment_id = a.id and k.kind = 'no_show')
    union all
    -- Ya le toca volver según el servicio que se hizo
    select jsonb_build_object('kind', 'rebook', 'sort', '3', 'customer_id', r.customer_id, 'name', cu.name, 'phone', cu.phone,
             'date', r.last_day, 'detail', r.service)
      from (select distinct on (a.customer_id) a.customer_id, (i.starts_at at time zone v_tz)::date last_day, p.name service, s.rebook_days, i.staff_id
              from sl_items i join sl_appointments a on a.id = i.appointment_id join sl_services s on s.product_id = i.product_id
              join products p on p.id = i.product_id
             where a.branch_id = b.id and a.status = 'done' and s.rebook_days is not null
             order by a.customer_id, i.starts_at desc) r
      join customers cu on cu.id = r.customer_id
     where r.last_day + r.rebook_days <= v_today and r.last_day + r.rebook_days > v_today - 60
       and (v_all or r.staff_id = auth.uid())
       and not exists (select 1 from sl_appointments f where f.customer_id = r.customer_id and f.status in ('booked', 'arrived') and f.starts_at > now() - interval '12 hours')
       and not exists (select 1 from sl_appointments f where f.customer_id = r.customer_id and f.status = 'done' and (f.starts_at at time zone v_tz)::date > r.last_day)
       and not exists (select 1 from sl_contacts k where k.customer_id = r.customer_id and k.kind = 'rebook' and k.created_at > now() - interval '14 days')
    union all
    -- Clientes que dejaron de venir
    select jsonb_build_object('kind', 'inactive', 'sort', '4', 'customer_id', v.customer_id, 'name', cu.name, 'phone', cu.phone, 'date', v.last_day)
      from (select a.customer_id, max((a.starts_at at time zone v_tz)::date) last_day,
                   (array_agg(i.staff_id order by a.starts_at desc))[1] staff_id
              from sl_appointments a join sl_items i on i.appointment_id = a.id
             where a.branch_id = b.id and a.status = 'done' group by a.customer_id) v
      join customers cu on cu.id = v.customer_id
     where v.last_day <= v_today - c.inactive_days and v.last_day > v_today - 365
       and (v_all or v.staff_id = auth.uid())
       and not exists (select 1 from sl_appointments f where f.customer_id = v.customer_id and f.status in ('booked', 'arrived') and f.starts_at > now() - interval '12 hours')
       and not exists (select 1 from sl_contacts k where k.customer_id = v.customer_id and k.kind in ('inactive', 'rebook') and k.created_at > now() - interval '30 days')
    union all
    -- Lista de espera: se liberó un horario que le sirve
    select jsonb_build_object('kind', 'waitlist', 'sort', '0', 'customer_id', w.customer_id, 'waitlist_id', w.id, 'name', cu.name, 'phone', cu.phone,
             'date', w.wanted_on, 'time', to_char(w.from_time, 'HH24:MI') || '–' || to_char(w.to_time, 'HH24:MI'),
             'detail', (select name from products where id = w.product_id))
      from sl_waitlist w join customers cu on cu.id = w.customer_id
     where v_wait and w.branch_id = b.id and w.status = 'waiting' and w.wanted_on >= v_today
       and (v_all or w.staff_id = auth.uid())
       and exists (select 1 from sl_appointments a join sl_items i on i.appointment_id = a.id
                    where a.branch_id = b.id and a.status = 'cancelled' and a.cancelled_at >= w.created_at
                      and (i.starts_at at time zone v_tz)::date = w.wanted_on
                      and (i.starts_at at time zone v_tz)::time < w.to_time and (i.ends_at at time zone v_tz)::time > w.from_time
                      and (w.staff_id is null or i.staff_id = w.staff_id))
       and not exists (select 1 from sl_contacts k where k.customer_id = w.customer_id and k.kind = 'waitlist' and k.created_at > w.created_at)
    limit 500) t), '[]'::jsonb);
end $function$;
revoke all on function public.sl_alerts(uuid) from public, anon;
grant execute on function public.sl_alerts(uuid) to authenticated;

create or replace function public.sl_alert_done(p_branch uuid, p_kind text, p_customer uuid, p_appointment uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _sl_need(p_branch, 'salon.alerts');
  if p_kind not in ('tomorrow', 'no_show', 'rebook', 'inactive', 'waitlist') then raise exception 'err.invalidData'; end if;
  if not exists (select 1 from customers where id = p_customer and company_id = b.company_id) then raise exception 'Cliente inexistente'; end if;
  if p_appointment is not null and not exists (select 1 from sl_appointments where id = p_appointment and branch_id = b.id and customer_id = p_customer) then
    raise exception 'SL_NOT_FOUND';
  end if;
  insert into sl_contacts (branch_id, customer_id, appointment_id, kind) values (b.id, p_customer, p_appointment, p_kind);
end $function$;
revoke all on function public.sl_alert_done(uuid, text, uuid, uuid) from public, anon;
grant execute on function public.sl_alert_done(uuid, text, uuid, uuid) to authenticated;

-- 12. Lecturas para las pantallas
create or replace function public.sl_branches()
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'company', c.legal_name, 'today', branch_today(b.id),
                                               'currency', c.base_currency, 'timezone', coalesce(b.timezone, 'UTC'), 'me', auth.uid(),
                                               'all', _sl_all(b.id), 'staff_only', _sl_staff_only(b.id),
                                               'perms', _sl_perms(b.id)) order by c.legal_name, b.code), '[]'::jsonb)
    from branches b join companies c on c.id = b.company_id
   where b.deleted_at is null and b.is_active and c.deleted_at is null
     and 'salon' = any(company_modules(b.company_id))
     and _sl_see(b.id);
$function$;
revoke all on function public.sl_branches() from public, anon;
grant execute on function public.sl_branches() to authenticated;

create or replace function public.sl_setup(p_branch uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; c sl_settings%rowtype; v_today date;
begin
  b := _sl_branch(p_branch);
  if not _sl_see(b.id) then raise exception 'PERM_DENIED'; end if;
  c := _sl_cfg(b.id); v_today := branch_today(b.id);
  return jsonb_build_object(
    'settings', jsonb_build_object('slot_minutes', c.slot_minutes, 'product_commission_pct', c.product_commission_pct, 'inactive_days', c.inactive_days,
                                   'cancel_hours', c.cancel_hours, 'deposit_pct', c.deposit_pct, 'consent_text', c.consent_text),
    'services', coalesce((select jsonb_agg(jsonb_build_object('id', s.product_id, 'name', p.name, 'price', p.unit_price, 'duration', s.duration_min,
                                  'processing_start', s.processing_start_min, 'processing', s.processing_min, 'commission_pct', s.commission_pct,
                                  'rebook_days', s.rebook_days, 'resource_kind', s.resource_kind, 'deposit', s.deposit, 'consent', s.consent_required,
                                  'staff', coalesce((select jsonb_agg(jsonb_build_object('user_id', ss.user_id, 'commission_pct', ss.commission_pct))
                                                       from sl_service_staff ss where ss.product_id = s.product_id and ss.branch_id = b.id), '[]'::jsonb),
                                  'consumption', case when has_perm('salon.consumption', b.id) then
                                      coalesce((select jsonb_agg(jsonb_build_object('product_id', r.ingredient_id, 'name', ip.name, 'qty', r.qty, 'unit', ip.unit))
                                                  from recipes r join products ip on ip.id = r.ingredient_id where r.product_id = s.product_id), '[]'::jsonb) end)
                                order by p.name)
                           from sl_services s join products p on p.id = s.product_id
                          where s.company_id = b.company_id and s.deleted_at is null), '[]'::jsonb),
    'resources', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'name', r.name, 'kind', r.kind) order by r.kind, r.name)
                            from sl_resources r where r.branch_id = b.id and r.deleted_at is null), '[]'::jsonb),
    'staff', coalesce((select jsonb_agg(jsonb_build_object('id', u.user_id, 'name', p.full_name, 'role', u.role,
                               'hours', coalesce((select jsonb_agg(jsonb_build_object('weekday', h.weekday, 'start', to_char(h.start_time, 'HH24:MI'),
                                                                                      'end', to_char(h.end_time, 'HH24:MI')) order by h.weekday, h.start_time)
                                                    from sl_hours h where h.branch_id = b.id and h.user_id = u.user_id), '[]'::jsonb),
                               'time_off', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'from', t.starts_at, 'to', t.ends_at, 'note', t.note) order by t.starts_at)
                                                       from sl_time_off t where t.branch_id = b.id and t.user_id = u.user_id and t.ends_at > now()), '[]'::jsonb))
                             order by p.full_name)
                        from (select distinct on (m.user_id) m.user_id, m.role::text as role from memberships m
                               where m.org_id = b.org_id and m.is_active and m.deleted_at is null and (m.branch_id = b.id or m.branch_id is null)
                                 and m.role::text in ('professional', 'supervisor', 'manager', 'owner')
                               order by m.user_id, (m.role::text = 'professional') desc) u
                        join profiles p on p.id = u.user_id), '[]'::jsonb),
    'packages', coalesce((select jsonb_agg(jsonb_build_object('id', k.id, 'name', k.name, 'product_id', k.product_id, 'service', p.name,
                                  'sessions', k.sessions, 'price', k.price, 'valid_days', k.valid_days) order by k.name)
                           from sl_packages k join products p on p.id = k.product_id where k.branch_id = b.id and k.deleted_at is null), '[]'::jsonb),
    'products', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'price', p.unit_price, 'unit', p.unit, 'type', p.product_type) order by p.name)
                           from products p where p.company_id = b.company_id and p.deleted_at is null and p.is_active and p.product_type in ('good', 'ingredient', 'combo')), '[]'::jsonb),
    'perms', _sl_perms(b.id));
end $function$;
revoke all on function public.sl_setup(uuid) from public, anon;
grant execute on function public.sl_setup(uuid) to authenticated;

-- Agenda de un día: citas con sus servicios, horarios y ausencias de cada profesional y la lista de espera
create or replace function public.sl_day(p_branch uuid, p_date date)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_tz text; v_all boolean; v_from timestamptz; v_to timestamptz;
begin
  b := _sl_branch(p_branch);
  if not _sl_see(b.id) then raise exception 'PERM_DENIED'; end if;
  if p_date is null then raise exception 'err.invalidData'; end if;
  v_tz := _sl_tz(b.id); v_all := _sl_all(b.id);
  v_from := p_date::timestamp at time zone v_tz; v_to := (p_date + 1)::timestamp at time zone v_tz;
  return jsonb_build_object(
    'date', p_date,
    'appointments', coalesce((select jsonb_agg(jsonb_build_object(
          'id', a.id, 'status', a.status, 'starts_at', a.starts_at, 'ends_at', a.ends_at, 'note', a.note,
          'customer_id', a.customer_id, 'customer', cu.name, 'phone', cu.phone, 'late_cancel', a.late_cancel,
          'allergies', (select n.allergies from sl_client_notes n where n.customer_id = a.customer_id),
          'deposit', _sl_deposit_total(a.id),
          'needs_consent', exists (select 1 from sl_items i join sl_services s on s.product_id = i.product_id where i.appointment_id = a.id and s.consent_required)
                           and not _sl_has_consent(a.customer_id),
          'order_id', a.order_id, 'balance', case when a.order_id is not null then _sl_balance(a.order_id) end,
          'items', (select jsonb_agg(jsonb_build_object('id', i.id, 'product_id', i.product_id, 'service', p.name, 'staff_id', i.staff_id,
                                     'staff', pr.full_name, 'resource', (select r.name from sl_resources r where r.id = i.resource_id),
                                     'starts_at', i.starts_at, 'ends_at', i.ends_at, 'proc_from', i.proc_from, 'proc_to', i.proc_to, 'price', i.price)
                                   order by i.sort, i.starts_at)
                      from sl_items i join products p on p.id = i.product_id join profiles pr on pr.id = i.staff_id where i.appointment_id = a.id))
        order by a.starts_at)
      from sl_appointments a join customers cu on cu.id = a.customer_id
     where a.branch_id = b.id and a.starts_at < v_to and a.ends_at > v_from
       and (v_all or exists (select 1 from sl_items i where i.appointment_id = a.id and i.staff_id = auth.uid()))), '[]'::jsonb),
    'hours', coalesce((select jsonb_agg(jsonb_build_object('user_id', h.user_id, 'start', to_char(h.start_time, 'HH24:MI'), 'end', to_char(h.end_time, 'HH24:MI'))
                                        order by h.user_id, h.start_time)
                         from sl_hours h where h.branch_id = b.id and h.weekday = extract(isodow from p_date)::smallint
                          and (v_all or h.user_id = auth.uid())), '[]'::jsonb),
    'time_off', coalesce((select jsonb_agg(jsonb_build_object('user_id', t.user_id, 'from', t.starts_at, 'to', t.ends_at, 'note', t.note))
                            from sl_time_off t where t.branch_id = b.id and t.starts_at < v_to and t.ends_at > v_from
                             and (v_all or t.user_id = auth.uid())), '[]'::jsonb),
    'waitlist', case when has_perm('salon.waitlist', b.id) then
        coalesce((select jsonb_agg(jsonb_build_object('id', w.id, 'customer_id', w.customer_id, 'customer', cu.name, 'phone', cu.phone,
                                     'service', (select name from products where id = w.product_id), 'product_id', w.product_id,
                                     'staff_id', w.staff_id, 'from', to_char(w.from_time, 'HH24:MI'), 'to', to_char(w.to_time, 'HH24:MI'), 'note', w.note)
                                   order by w.from_time, w.created_at)
                    from sl_waitlist w join customers cu on cu.id = w.customer_id
                   where w.branch_id = b.id and w.wanted_on = p_date and w.status = 'waiting' and (v_all or w.staff_id = auth.uid())), '[]'::jsonb) end);
end $function$;
revoke all on function public.sl_day(uuid, date) from public, anon;
grant execute on function public.sl_day(uuid, date) to authenticated;

-- Horarios libres de un día para un servicio: con un profesional, o con cualquiera que lo haga (el primero libre)
create or replace function public.sl_slots(p_branch uuid, p_product uuid, p_staff uuid, p_date date)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; s sl_services%rowtype; c sl_settings%rowtype; v_tz text; v_all boolean; t timestamptz; v_end timestamptz;
        u uuid; v_res uuid; v_pf timestamptz; v_pt timestamptz; v_out jsonb := '[]'::jsonb; v_staff uuid[];
begin
  b := _sl_need(p_branch, 'salon.book');
  select * into s from sl_services where product_id = p_product and company_id = b.company_id and deleted_at is null;
  if not found then raise exception 'SL_SERVICE_NOT_FOUND'; end if;
  c := _sl_cfg(b.id); v_tz := _sl_tz(b.id); v_all := _sl_all(b.id);
  if p_date is null or p_date < branch_today(b.id) or p_date > branch_today(b.id) + 366 then raise exception 'SL_START'; end if;
  v_staff := array(select m.user_id from (select distinct user_id from memberships where org_id = b.org_id and is_active and deleted_at is null
                                            and (branch_id = b.id or branch_id is null) and role::text in ('professional', 'supervisor', 'manager', 'owner')) m
                    where (p_staff is null or m.user_id = p_staff) and (v_all or m.user_id = auth.uid())
                      and (not exists (select 1 from sl_service_staff ss where ss.product_id = s.product_id and ss.branch_id = b.id)
                           or exists (select 1 from sl_service_staff ss where ss.product_id = s.product_id and ss.branch_id = b.id and ss.user_id = m.user_id))
                      and exists (select 1 from sl_hours h where h.branch_id = b.id and h.user_id = m.user_id));
  t := p_date::timestamp at time zone v_tz;
  v_end := (p_date + 1)::timestamp at time zone v_tz;
  while t < v_end loop
    if t >= now() then
      foreach u in array v_staff loop
        v_pf := case when s.processing_start_min is not null then t + make_interval(mins => s.processing_start_min) end;
        v_pt := case when s.processing_start_min is not null then v_pf + make_interval(mins => s.processing_min) end;
        v_res := case when s.resource_kind is not null then _sl_free_resource(b.id, s.resource_kind, t, t + make_interval(mins => s.duration_min), null) end;
        if (s.resource_kind is null or v_res is not null)
           and _sl_item_problem(b.id, u, v_res, t, t + make_interval(mins => s.duration_min), v_pf, v_pt, null) is null then
          v_out := v_out || jsonb_build_object('starts_at', t, 'time', to_char(t at time zone v_tz, 'HH24:MI'), 'staff_id', u);
          exit;
        end if;
      end loop;
    end if;
    t := t + make_interval(mins => c.slot_minutes);
  end loop;
  return v_out;
end $function$;
revoke all on function public.sl_slots(uuid, uuid, uuid, date) from public, anon;
grant execute on function public.sl_slots(uuid, uuid, uuid, date) to authenticated;

create or replace function public.sl_clients(p_branch uuid, p_q text)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_q text := nullif(trim(coalesce(p_q, '')), ''); v_tz text;
begin
  b := _sl_branch(p_branch);
  if not _sl_see(b.id) then raise exception 'PERM_DENIED'; end if;
  if v_q is null or length(v_q) < 2 then return '[]'::jsonb; end if;
  v_tz := _sl_tz(b.id);
  return coalesce((select jsonb_agg(x order by x->>'name') from (
    select jsonb_build_object('id', c.id, 'name', c.name, 'phone', c.phone,
             'last_visit', (select max((a.starts_at at time zone v_tz)::date) from sl_appointments a where a.customer_id = c.id and a.status = 'done'),
             'next', (select min(a.starts_at) from sl_appointments a where a.customer_id = c.id and a.status = 'booked' and a.starts_at > now())) x
      from customers c
     where c.company_id = b.company_id and c.deleted_at is null and not c.is_walk_in
       and (c.name ilike '%' || v_q || '%' or c.phone ilike '%' || v_q || '%' or phone_key(c.phone) = phone_key(v_q))
     limit 30) s), '[]'::jsonb);
end $function$;
revoke all on function public.sl_clients(uuid, text) from public, anon;
grant execute on function public.sl_clients(uuid, text) to authenticated;

-- Ficha del cliente: historial, preferencias, alergias, fórmulas, fotos, paquetes y consentimiento (cada parte con su permiso)
create or replace function public.sl_client(p_branch uuid, p_customer uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; cu customers%rowtype; v_all boolean;
begin
  b := _sl_branch(p_branch);
  if not _sl_see(b.id) then raise exception 'PERM_DENIED'; end if;
  select * into cu from customers where id = p_customer and company_id = b.company_id and deleted_at is null;
  if not found then raise exception 'Cliente inexistente'; end if;
  v_all := _sl_all(b.id);
  return jsonb_build_object(
    'customer', jsonb_build_object('id', cu.id, 'name', cu.name, 'phone', cu.phone, 'doc', cu.tax_id),
    'notes', case when has_perm('salon.client_notes', b.id) then
               (select jsonb_build_object('preferences', n.preferences, 'allergies', n.allergies, 'updated_at', n.updated_at) from sl_client_notes n where n.customer_id = cu.id) end,
    'history', coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'starts_at', a.starts_at, 'status', a.status, 'late_cancel', a.late_cancel,
                                 'services', (select string_agg(p.name || ' · ' || pr.full_name, ', ' order by i.sort)
                                                from sl_items i join products p on p.id = i.product_id join profiles pr on pr.id = i.staff_id where i.appointment_id = a.id),
                                 'total', (select o.total_amount from orders o where o.id = a.order_id)) order by a.starts_at desc)
                          from (select * from sl_appointments where customer_id = cu.id and company_id = b.company_id
                                  and (v_all or exists (select 1 from sl_items i where i.appointment_id = sl_appointments.id and i.staff_id = auth.uid()))
                                order by starts_at desc limit 50) a), '[]'::jsonb),
    'formulas', case when has_perm('salon.formulas', b.id) then
                  coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'formula', f.formula, 'note', f.note, 'staff', (select full_name from profiles where id = f.staff_id),
                                              'created_at', f.created_at, 'removable', f.created_at > now() - interval '1 day') order by f.created_at desc)
                              from sl_formulas f where f.customer_id = cu.id and f.company_id = b.company_id), '[]'::jsonb) end,
    'photos', case when has_perm('salon.photos', b.id) then
                coalesce((select jsonb_agg(jsonb_build_object('id', ph.id, 'kind', ph.kind, 'path', ph.path, 'appointment_id', ph.appointment_id,
                                            'created_at', ph.created_at) order by ph.created_at desc)
                            from sl_photos ph where ph.customer_id = cu.id and ph.company_id = b.company_id), '[]'::jsonb) end,
    'packages', coalesce((select jsonb_agg(jsonb_build_object('id', k.id, 'name', pk.name, 'product_id', k.product_id, 'service', p.name,
                                  'sessions_left', k.sessions_left, 'sessions_total', k.sessions_total, 'expires_on', k.expires_on,
                                  'order_id', k.order_id, 'balance', _sl_balance(k.order_id)) order by k.expires_on)
                           from sl_client_packages k join sl_packages pk on pk.id = k.package_id join products p on p.id = k.product_id
                          where k.customer_id = cu.id and k.company_id = b.company_id and k.sessions_left > 0 and k.expires_on >= branch_today(b.id)), '[]'::jsonb),
    'consent', (select jsonb_build_object('signed_at', k.signed_at, 'signer', k.signer_name,
                                          'health_flag', case when has_perm('salon.consent', b.id) then k.health_flag end)
                  from sl_consents k where k.customer_id = cu.id and k.company_id = b.company_id order by k.signed_at desc limit 1),
    'org_id', b.org_id,
    'perms', _sl_perms(b.id));
end $function$;
revoke all on function public.sl_client(uuid, uuid) from public, anon;
grant execute on function public.sl_client(uuid, uuid) to authenticated;

create or replace function public.sl_gift_cards_list(p_branch uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _sl_need(p_branch, 'salon.gift_cards');
  return coalesce((select jsonb_agg(jsonb_build_object('id', g.id, 'code', g.code, 'amount', g.amount, 'balance', g.balance, 'to_name', g.to_name,
                                   'buyer', c.name, 'expires_on', g.expires_on, 'order_id', g.order_id, 'balance_due', _sl_balance(g.order_id), 'created_at', g.created_at)
                                 order by g.created_at desc)
                    from (select * from sl_gift_cards where company_id = b.company_id order by created_at desc limit 200) g
                    join customers c on c.id = g.buyer_id), '[]'::jsonb);
end $function$;
revoke all on function public.sl_gift_cards_list(uuid) from public, anon;
grant execute on function public.sl_gift_cards_list(uuid) to authenticated;

-- 13. Informe: citas, ventas, ausencias, clientes que vuelven, servicios más pedidos y ocupación de cada profesional
create or replace function public.sl_report(p_branch uuid, p_from date, p_to date)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_tz text; v_f timestamptz; v_t timestamptz;
begin
  b := _sl_need(p_branch, 'salon.reports');
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'Rango de fechas inválido'; end if;
  v_tz := _sl_tz(b.id);
  v_f := p_from::timestamp at time zone v_tz; v_t := (p_to + 1)::timestamp at time zone v_tz;
  return jsonb_build_object(
    'appointments', (select jsonb_build_object('total', count(*), 'done', count(*) filter (where status = 'done'),
                                               'cancelled', count(*) filter (where status = 'cancelled'),
                                               'late_cancel', count(*) filter (where status = 'cancelled' and late_cancel),
                                               'no_show', count(*) filter (where status = 'no_show'))
                       from sl_appointments where branch_id = b.id and starts_at >= v_f and starts_at < v_t),
    'sales', (select jsonb_build_object('services', coalesce(sum(oi.line_total) filter (where oi.item_kind = 'service'), 0),
                                        'products', coalesce(sum(oi.line_total) filter (where oi.item_kind = 'product'), 0),
                                        'tips', coalesce((select sum(o2.tip_amount) from sl_appointments a2 join orders o2 on o2.id = a2.order_id
                                                           where a2.branch_id = b.id and a2.status = 'done' and a2.starts_at >= v_f and a2.starts_at < v_t), 0),
                                        'tickets', count(distinct a.id))
                from sl_appointments a join orders o on o.id = a.order_id join order_items oi on oi.order_id = o.id
               where a.branch_id = b.id and a.status = 'done' and a.starts_at >= v_f and a.starts_at < v_t),
    'clients', (select jsonb_build_object('total', count(distinct a.customer_id),
                                          'new', count(distinct a.customer_id) filter (where not exists (
                                              select 1 from sl_appointments p where p.customer_id = a.customer_id and p.status = 'done' and p.starts_at < v_f)))
                  from sl_appointments a where a.branch_id = b.id and a.status = 'done' and a.starts_at >= v_f and a.starts_at < v_t),
    -- Volvieron a agendar: de los atendidos en el período, cuántos tienen otra cita después
    'rebooked', (select count(distinct a.customer_id) from sl_appointments a
                  where a.branch_id = b.id and a.status = 'done' and a.starts_at >= v_f and a.starts_at < v_t
                    and exists (select 1 from sl_appointments n where n.customer_id = a.customer_id and n.starts_at > a.starts_at
                                  and n.status in ('booked', 'arrived', 'done'))),
    'services', coalesce((select jsonb_agg(jsonb_build_object('name', x.name, 'count', x.n, 'amount', x.amount) order by x.n desc, x.name)
                            from (select p.name, count(*) n, coalesce(sum(oi.line_total), 0) amount
                                    from sl_items i join sl_appointments a on a.id = i.appointment_id join products p on p.id = i.product_id
                                    left join order_items oi on oi.id = i.order_item_id
                                   where a.branch_id = b.id and a.status = 'done' and a.starts_at >= v_f and a.starts_at < v_t
                                   group by p.name order by count(*) desc limit 15) x), '[]'::jsonb),
    'staff', coalesce((select jsonb_agg(jsonb_build_object('name', pr.full_name, 'services', x.n, 'amount', x.amount, 'booked_min', x.booked,
                              'available_min', (select coalesce(sum(extract(epoch from (h.end_time - h.start_time)) / 60), 0)
                                                  from generate_series(p_from, p_to, interval '1 day') d
                                                  join sl_hours h on h.branch_id = b.id and h.user_id = x.staff_id and h.weekday = extract(isodow from d)::smallint))
                            order by pr.full_name)
                         from (select i.staff_id, count(*) filter (where a.status = 'done') n,
                                      coalesce(sum(oi.line_total) filter (where a.status = 'done'), 0) amount,
                                      coalesce(sum(extract(epoch from (i.ends_at - i.starts_at)) / 60 - coalesce(extract(epoch from (i.proc_to - i.proc_from)) / 60, 0))
                                               filter (where a.status in ('booked', 'arrived', 'done')), 0) booked
                                 from sl_items i join sl_appointments a on a.id = i.appointment_id left join order_items oi on oi.id = i.order_item_id
                                where a.branch_id = b.id and a.starts_at >= v_f and a.starts_at < v_t group by i.staff_id) x
                         join profiles pr on pr.id = x.staff_id), '[]'::jsonb),
    'deposits_kept', (select coalesce(sum(p.amount), 0) from sl_deposits d join payments p on p.id = d.payment_id
                       where d.branch_id = b.id and d.status = 'kept' and d.created_at >= v_f and d.created_at < v_t),
    'packages_sold', (select count(*) from sl_client_packages where branch_id = b.id and created_at >= v_f and created_at < v_t),
    'gift_cards', (select jsonb_build_object('sold', count(*) filter (where created_at >= v_f and created_at < v_t),
                                             'sold_amount', coalesce(sum(amount) filter (where created_at >= v_f and created_at < v_t), 0),
                                             'outstanding', coalesce(sum(balance) filter (where expires_on >= branch_today(b.id)), 0))
                     from sl_gift_cards where branch_id = b.id));
end $function$;
revoke all on function public.sl_report(uuid, date, date) from public, anon;
grant execute on function public.sl_report(uuid, date, date) to authenticated;
