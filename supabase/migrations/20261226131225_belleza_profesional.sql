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
