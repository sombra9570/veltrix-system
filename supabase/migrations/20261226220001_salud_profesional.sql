-- Salud profesional (consultorio, clínica, fisioterapia, psicología): cada regla nueva es un permiso del rol, de una sola acción.
-- Se armó después de revisar Cliniko, Jane, Medesk y AgendaPro.
--   1. Agenda por profesional y consultorio: cada cita es un servicio con su profesional y, si el servicio lo pide, su
--      consultorio o box. Las citas no se cruzan: ni el profesional ni el consultorio atienden dos a la vez. Cada
--      profesional tiene su horario por día y sus ausencias; sin el permiso de ver toda la agenda, ve solo la suya.
--      Llegó, no vino y cobrar la consulta; la cuenta se cobra ahí mismo en la caja propia o queda para la caja.
--   2. Historia clínica con plantillas por especialidad: motivo, signos vitales, los campos de la plantilla, diagnóstico
--      y plan. La nota se guarda como borrador y se cierra; una nota cerrada no se edita, solo se le agrega una corrección
--      con fecha y autor. Cada profesional ve la historia de sus pacientes; ver la de todos es un permiso aparte.
--   3. Recetas, órdenes de exámenes e informes o certificados para imprimir, con los datos del profesional (especialidad
--      y matrícula). No se editan; quien la hizo puede anularla el mismo día.
--   4. Alergias, alertas médicas y antecedentes a la vista en la agenda y la ficha; exámenes, imágenes y documentos del
--      paciente en el almacenamiento privado de archivos de clientes, con enlace temporal.
--   5. Avisos con WhatsApp: citas de mañana, quienes no vinieron, controles que ya tocan según el servicio y pacientes
--      que dejaron de venir; quien ya fue contactado sale de la lista.
-- Opcionales (vienen apagados para todos los roles; el administrador los activa en Permisos):
--   6. Paquetes de sesiones (fisioterapia): el paquete se paga en la caja y cada consulta usa una sesión.
--   7. Ingreso y consentimiento: el paciente responde las preguntas de ingreso y firma el consentimiento en recepción.
--   8. Lista de espera: el paciente pide un día y un rango de horas; cuando se libera un horario que le sirve, sale en avisos.
--   9. Seguros y convenios: cada convenio cubre un porcentaje de cada servicio; el paciente paga su parte y lo del seguro
--      queda pendiente de cobro al seguro hasta que se registra su pago.
--  10. Escalas de evolución: dolor, función o la escala que se quiera, de 0 a 10, en cada consulta, con su gráfico.
-- Rol: Profesional (médico, fisioterapeuta, psicólogo…), en lugar del Técnico que este rubro no usaba.

-- 1. Módulo propio de salud (las órdenes de taller no le servían: no tienen agenda, historia clínica ni recetas)
alter table public.org_modules drop constraint org_modules_module_check;
alter table public.org_modules add constraint org_modules_module_check
  check (module = any (array['inventory','purchasing','finance','retail','restaurant','workshop','field_collection','distribution','transport','lodging','membership','salon','clinic','hr']));

delete from public.niche_modules where category = 'health' and module = 'workshop';
insert into public.niche_modules (category, module)
select 'health', 'clinic' where not exists (select 1 from public.niche_modules n where n.category = 'health' and n.module = 'clinic');

-- 2. Rol Profesional en salud (el Técnico no tenía nada que hacer aquí)
delete from public.rubro_roles where category = 'health' and role = 'technician';
insert into public.rubro_roles (category, role)
select 'health', 'professional' where not exists (select 1 from public.rubro_roles x where x.category = 'health' and x.role = 'professional');

-- 3. Permisos de salud (cada uno, una sola acción)
create or replace function public.clinic_perm_keys()
 returns text[]
 language sql
 immutable
 set search_path to 'public'
as $function$
  select array['clinic.setup', 'clinic.services', 'clinic.rooms', 'clinic.hours', 'clinic.templates', 'clinic.book', 'clinic.cancel',
               'clinic.agenda_all', 'clinic.checkin', 'clinic.no_show', 'clinic.checkout', 'clinic.price', 'clinic.patient_info',
               'clinic.records', 'clinic.records_all', 'clinic.amend', 'clinic.prescriptions', 'clinic.exam_orders',
               'clinic.medical_reports', 'clinic.files', 'clinic.alerts', 'clinic.reports',
               'clinic.packages_setup', 'clinic.packages', 'clinic.intake_setup', 'clinic.intake', 'clinic.waitlist',
               'clinic.plans_setup', 'clinic.plans', 'clinic.claims', 'clinic.scales'];
$function$;
revoke all on function public.clinic_perm_keys() from public, anon, authenticated;

-- Los opcionales: vienen apagados para todos los roles hasta que el administrador los activa
create or replace function public.clinic_optional_keys()
 returns text[]
 language sql
 immutable
 set search_path to 'public'
as $function$
  select array['clinic.packages_setup', 'clinic.packages', 'clinic.intake_setup', 'clinic.intake', 'clinic.waitlist',
               'clinic.plans_setup', 'clinic.plans', 'clinic.claims', 'clinic.scales'];
$function$;
revoke all on function public.clinic_optional_keys() from public, anon, authenticated;

create or replace function public.clinic_offered_keys(p_role text)
 returns text[]
 language sql
 immutable
 set search_path to 'public'
as $function$
  select case p_role
    when 'supervisor' then clinic_perm_keys()
    when 'manager' then clinic_perm_keys()
    when 'reception' then array['clinic.book', 'clinic.cancel', 'clinic.agenda_all', 'clinic.checkin', 'clinic.no_show', 'clinic.checkout',
                                'clinic.price', 'clinic.hours', 'clinic.patient_info', 'clinic.files', 'clinic.alerts', 'clinic.reports',
                                'clinic.packages', 'clinic.intake', 'clinic.waitlist', 'clinic.plans', 'clinic.claims']
    when 'cashier' then array['clinic.book', 'clinic.cancel', 'clinic.agenda_all', 'clinic.checkin', 'clinic.checkout', 'clinic.price',
                              'clinic.packages', 'clinic.plans', 'clinic.claims']
    when 'professional' then array['clinic.book', 'clinic.cancel', 'clinic.agenda_all', 'clinic.checkin', 'clinic.no_show', 'clinic.checkout',
                                   'clinic.patient_info', 'clinic.records', 'clinic.records_all', 'clinic.amend', 'clinic.prescriptions',
                                   'clinic.exam_orders', 'clinic.medical_reports', 'clinic.files', 'clinic.alerts', 'clinic.templates',
                                   'clinic.packages', 'clinic.intake', 'clinic.waitlist', 'clinic.scales']
    when 'accountant' then array['clinic.reports', 'clinic.claims']
    when 'director' then array['clinic.reports', 'clinic.alerts']
    when 'secretary' then array['clinic.book', 'clinic.cancel', 'clinic.agenda_all', 'clinic.reports', 'clinic.alerts', 'clinic.waitlist']
    else '{}'::text[] end;
$function$;
revoke all on function public.clinic_offered_keys(text) from public, anon, authenticated;

-- Lo que trae cada rol de entrada (el administrador lo cambia en Permisos)
create or replace function public.clinic_perm_default(p_role text, p_key text)
 returns boolean
 language sql
 immutable
 set search_path to 'public'
as $function$
  select case
    when p_key = any(clinic_optional_keys()) then false
    else case p_role
    when 'supervisor' then true
    when 'manager' then true
    when 'reception' then p_key in ('clinic.book', 'clinic.cancel', 'clinic.agenda_all', 'clinic.checkin', 'clinic.no_show', 'clinic.checkout',
                                    'clinic.alerts')
    when 'cashier' then p_key in ('clinic.agenda_all', 'clinic.checkout')
    when 'professional' then p_key in ('clinic.book', 'clinic.checkin', 'clinic.no_show', 'clinic.patient_info', 'clinic.records',
                                       'clinic.amend', 'clinic.prescriptions', 'clinic.exam_orders', 'clinic.medical_reports', 'clinic.files')
    when 'accountant' then p_key = 'clinic.reports'
    when 'director' then p_key = 'clinic.reports'
    when 'secretary' then p_key in ('clinic.agenda_all', 'clinic.reports')
    else false end end;
$function$;
revoke all on function public.clinic_perm_default(text, text) from public, anon, authenticated;

-- 3b. Funciones compartidas que suman salud (las mismas de hoy, con salud agregada)
create or replace function public.category_modules(p_cat text)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
    when p_cat in ('grocery','hardware','pharmacy','clothing','tech','auto_parts','bakery','stationery','agro') then array['retail','inventory','purchasing']
    when p_cat = 'wholesale' then array['distribution','inventory','purchasing','field_collection']
    when p_cat = 'credit_sales' then array['retail','inventory','field_collection']
    when p_cat in ('restaurant','fast_food') then array['restaurant','inventory','purchasing']
    when p_cat = 'mechanic' then array['workshop','inventory','purchasing']
    when p_cat = 'tech_repair' then array['workshop','inventory']
    when p_cat = 'beauty' then array['salon','retail','inventory']
    when p_cat = 'health' then array['clinic','retail']
    when p_cat = 'laundry' then array['workshop','retail']
    when p_cat in ('gym','education') then array['membership','retail','field_collection']
    when p_cat = 'lodging' then array['lodging','retail','restaurant']
    when p_cat = 'transport' then array['transport','field_collection']
    when p_cat in ('microfinance','collections') then array['field_collection','finance']
    else array[]::text[] end
$function$;

create or replace function public.bootstrap_company(p_company uuid, p_modules text[] DEFAULT NULL::text[])
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c companies%rowtype; v_branch uuid; m text;
begin
  select * into c from companies where id = p_company;
  if not found or not is_org_owner(c.org_id) then raise exception 'Sin permiso'; end if;

  for m in select unnest(array['inventory','purchasing','finance','retail','restaurant',
                               'workshop','field_collection','distribution','transport','lodging','membership','salon','clinic','hr']) loop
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
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
                   where x in ('retail','inventory','purchasing','finance','restaurant','workshop','field_collection','distribution','transport','lodging','membership','salon','clinic','hr'));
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

create or replace function public.perm_catalog()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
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
    || salon_perm_keys() || clinic_perm_keys();
$function$;

create or replace function public.perm_default(p_role text, p_key text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
    when p_key = 'ai.use' then false
    when p_key = 'tables.setup' then false
    when p_key = any(distribution_perm_keys()) then true
    when p_key = any(transport_perm_keys()) then true
    when p_key = any(hotel_perm_keys()) then hotel_perm_default(p_role, p_key)
    when p_key = any(members_perm_keys()) then members_perm_default(p_role, p_key)
    when p_key = any(salon_perm_keys()) then salon_perm_default(p_role, p_key)
    when p_key = any(clinic_perm_keys()) then clinic_perm_default(p_role, p_key)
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

create or replace function public.role_offered_keys_base(p_role text)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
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
    else '{}'::text[] end) || workshop_offered_keys(p_role) || distribution_offered_keys(p_role) || transport_offered_keys(p_role) || retail_offered_keys(p_role) || pharmacy_offered_keys(p_role) || hotel_offered_keys(p_role) || members_offered_keys(p_role) || salon_offered_keys(p_role) || clinic_offered_keys(p_role);
$function$;

-- Las cuentas que ya son de salud reciben su módulo (hoy no hay ninguna)
insert into public.org_modules (org_id, module)
select distinct c.org_id, 'clinic' from public.companies c
 where c.business_categories && array['health'] and c.deleted_at is null
on conflict do nothing;

-- 4. Ajustes, profesionales, servicios, consultorios, horarios, citas, historia clínica, documentos, archivos y avisos
-- Ajustes de la sucursal (el texto de ingreso y sus preguntas son del opcional de ingreso)
create table public.cl_settings (
  branch_id uuid primary key references public.branches(id),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  slot_minutes integer not null default 15 check (slot_minutes in (5, 10, 15, 20, 30, 60)),   -- intervalo de la agenda
  inactive_days integer not null default 180 check (inactive_days between 30 and 730),        -- paciente que dejó de venir
  print_header text check (print_header is null or length(print_header) <= 400),               -- dirección y teléfono en lo impreso
  intake_text text check (intake_text is null or length(intake_text) <= 6000),                 -- consentimiento que firma el paciente
  intake_questions jsonb not null default '[]'::jsonb check (jsonb_typeof(intake_questions) = 'array'),
  updated_by uuid default auth.uid(),
  updated_at timestamptz not null default now()
);

-- Datos del profesional para lo que se imprime (especialidad y matrícula), por empresa
create table public.cl_staff (
  company_id uuid not null references public.companies(id) on delete cascade,
  org_id uuid not null references public.organizations(id) on delete cascade,
  user_id uuid not null references public.profiles(id),
  specialty text check (specialty is null or length(specialty) <= 80),
  license_no text check (license_no is null or length(license_no) <= 40),
  updated_at timestamptz not null default now(),
  primary key (company_id, user_id)
);

-- Plantillas de historia clínica por especialidad: [{key, label, type (text, long, number, select, check, date), options, required}]
create table public.cl_templates (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  name text not null check (length(trim(name)) between 1 and 60),
  specialty text check (specialty is null or length(specialty) <= 80),
  fields jsonb not null default '[]'::jsonb check (jsonb_typeof(fields) = 'array'),
  vitals boolean not null default true,                 -- pide signos vitales
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  deleted_at timestamptz
);
create unique index cl_templates_name_uq on public.cl_templates (company_id, lower(trim(name))) where deleted_at is null;

-- Un servicio es un producto de tipo servicio de la empresa: el nombre y el precio están en el producto
create table public.cl_services (
  product_id uuid primary key references public.products(id),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  duration_min integer not null check (duration_min between 5 and 480),
  room_kind text check (room_kind is null or length(room_kind) between 1 and 40),     -- consultorio, box, gimnasio de rehabilitación…
  followup_days integer check (followup_days between 1 and 730),                       -- control: aviso para volver
  template_id uuid references public.cl_templates(id),                                 -- plantilla que abre la nota
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  deleted_at timestamptz
);

-- Quiénes hacen cada servicio en la sucursal (sin nadie: lo hace cualquier profesional)
create table public.cl_service_staff (
  product_id uuid not null references public.cl_services(product_id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  user_id uuid not null references public.profiles(id),
  primary key (product_id, branch_id, user_id)
);

create table public.cl_rooms (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  name text not null check (length(trim(name)) between 1 and 40),
  kind text not null check (length(trim(kind)) between 1 and 40),
  created_at timestamptz not null default now(),
  deleted_at timestamptz
);
create unique index cl_rooms_name_uq on public.cl_rooms (branch_id, lower(trim(name))) where deleted_at is null;

create table public.cl_hours (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  user_id uuid not null references public.profiles(id),
  weekday smallint not null check (weekday between 1 and 7),     -- 1 lunes … 7 domingo
  start_time time not null,
  end_time time not null,
  check (end_time > start_time)
);
create index cl_hours_user_idx on public.cl_hours (branch_id, user_id, weekday);

create table public.cl_time_off (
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
create index cl_time_off_user_idx on public.cl_time_off (branch_id, user_id, starts_at);

-- Convenios y seguros (opcional): cada convenio cubre un porcentaje de cada servicio
create table public.cl_plans (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  name text not null check (length(trim(name)) between 1 and 60),
  insurer text check (insurer is null or length(insurer) <= 80),
  created_at timestamptz not null default now(),
  deleted_at timestamptz
);
create unique index cl_plans_name_uq on public.cl_plans (company_id, lower(trim(name))) where deleted_at is null;

create table public.cl_plan_prices (
  plan_id uuid not null references public.cl_plans(id) on delete cascade,
  product_id uuid not null references public.cl_services(product_id) on delete cascade,
  org_id uuid not null references public.organizations(id) on delete cascade,
  covered_pct numeric(5,2) not null check (covered_pct between 0 and 100),
  primary key (plan_id, product_id)
);

-- Convenio del paciente con su número de afiliado
create table public.cl_patient_plans (
  customer_id uuid not null references public.customers(id),
  plan_id uuid not null references public.cl_plans(id) on delete cascade,
  org_id uuid not null references public.organizations(id) on delete cascade,
  member_no text check (member_no is null or length(member_no) <= 40),
  valid_until date,
  created_at timestamptz not null default now(),
  primary key (customer_id, plan_id)
);

-- Paquetes de sesiones (opcional)
create table public.cl_packages (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  name text not null check (length(trim(name)) between 1 and 60),
  product_id uuid not null references public.cl_services(product_id),
  sessions integer not null check (sessions between 2 and 100),
  price numeric(14,2) not null check (price > 0),
  valid_days integer not null check (valid_days between 7 and 730),
  created_at timestamptz not null default now(),
  deleted_at timestamptz
);
create unique index cl_packages_name_uq on public.cl_packages (branch_id, lower(trim(name))) where deleted_at is null;

create table public.cl_client_packages (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  customer_id uuid not null references public.customers(id),
  package_id uuid not null references public.cl_packages(id),
  product_id uuid not null references public.cl_services(product_id),
  sessions_total integer not null,
  sessions_left integer not null check (sessions_left >= 0),
  unit_value numeric(14,2) not null,
  expires_on date not null,
  order_id uuid not null references public.orders(id),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create index cl_client_packages_customer_idx on public.cl_client_packages (customer_id, product_id);

create table public.cl_appointments (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  customer_id uuid not null references public.customers(id),
  product_id uuid not null references public.cl_services(product_id),
  staff_id uuid not null references public.profiles(id),
  room_id uuid references public.cl_rooms(id),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  price numeric(14,2) not null default 0,
  status text not null default 'booked' check (status in ('booked', 'arrived', 'done', 'cancelled', 'no_show')),
  note text check (note is null or length(note) <= 300),
  order_id uuid references public.orders(id),
  client_package_id uuid references public.cl_client_packages(id),
  plan_id uuid references public.cl_plans(id),
  covered numeric(14,2) not null default 0,
  arrived_at timestamptz,
  done_at timestamptz,
  cancelled_at timestamptz,
  cancelled_by uuid,
  cancel_reason text,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  check (ends_at > starts_at)
);
create index cl_appointments_day_idx on public.cl_appointments (branch_id, starts_at);
create index cl_appointments_customer_idx on public.cl_appointments (customer_id, starts_at);
create index cl_appointments_staff_idx on public.cl_appointments (staff_id, starts_at);
create index cl_appointments_room_idx on public.cl_appointments (room_id, starts_at) where room_id is not null;

-- Lo que cubre el seguro en cada consulta, pendiente de cobro al seguro hasta que se registra su pago
create table public.cl_claims (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  appointment_id uuid not null references public.cl_appointments(id),
  plan_id uuid not null references public.cl_plans(id),
  customer_id uuid not null references public.customers(id),
  member_no text,
  amount numeric(14,2) not null check (amount > 0),
  status text not null default 'pending' check (status in ('pending', 'paid', 'rejected')),
  reference text check (reference is null or length(reference) <= 80),
  settled_at timestamptz,
  settled_by uuid,
  created_at timestamptz not null default now()
);
create index cl_claims_status_idx on public.cl_claims (branch_id, status, created_at);

-- Datos clínicos del paciente: alergias, alertas médicas y antecedentes, en la empresa
create table public.cl_patients (
  customer_id uuid primary key references public.customers(id),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  birth_date date,
  sex text check (sex is null or sex in ('f', 'm', 'x')),
  allergies text check (allergies is null or length(allergies) <= 300),
  alerts text check (alerts is null or length(alerts) <= 300),
  background text check (background is null or length(background) <= 2000),
  emergency_contact text check (emergency_contact is null or length(emergency_contact) <= 120),
  updated_by uuid default auth.uid(),
  updated_at timestamptz not null default now()
);

-- Nota de historia clínica: borrador que se cierra; cerrada no se edita (solo correcciones aparte)
create table public.cl_notes (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  customer_id uuid not null references public.customers(id),
  appointment_id uuid references public.cl_appointments(id),
  staff_id uuid not null references public.profiles(id),
  template_id uuid references public.cl_templates(id),
  template_name text,
  fields jsonb not null default '[]'::jsonb,            -- los campos de la plantilla tal como estaban al escribir la nota
  data jsonb not null default '{}'::jsonb,
  vitals jsonb not null default '{}'::jsonb,            -- presión, pulso, temperatura, saturación, peso, talla
  reason text check (reason is null or length(reason) <= 500),
  diagnosis text check (diagnosis is null or length(diagnosis) <= 1000),
  plan text check (plan is null or length(plan) <= 2000),
  status text not null default 'draft' check (status in ('draft', 'closed')),
  closed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index cl_notes_customer_idx on public.cl_notes (customer_id, created_at desc);
create unique index cl_notes_appointment_uq on public.cl_notes (appointment_id) where appointment_id is not null;

create table public.cl_amendments (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  note_id uuid not null references public.cl_notes(id),
  staff_id uuid not null references public.profiles(id),
  text text not null check (length(trim(text)) between 1 and 2000),
  created_at timestamptz not null default now()
);
create index cl_amendments_note_idx on public.cl_amendments (note_id, created_at);

-- Recetas, órdenes de exámenes, informes y certificados (no se editan; quien la hizo la anula el mismo día)
create table public.cl_documents (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  customer_id uuid not null references public.customers(id),
  appointment_id uuid references public.cl_appointments(id),
  staff_id uuid not null references public.profiles(id),
  kind text not null check (kind in ('prescription', 'exam_order', 'report', 'certificate')),
  items jsonb not null default '[]'::jsonb check (jsonb_typeof(items) = 'array'),   -- receta: [{drug, dose, frequency, duration, note}]; orden: [{exam, note}]
  body text check (body is null or length(body) <= 6000),
  voided_at timestamptz,
  created_at timestamptz not null default now()
);
create index cl_documents_customer_idx on public.cl_documents (customer_id, created_at desc);

-- Exámenes, imágenes y documentos subidos a los archivos del paciente (ruta <org>/<cliente>/clinic-…)
create table public.cl_files (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  customer_id uuid not null references public.customers(id),
  appointment_id uuid references public.cl_appointments(id),
  kind text not null check (kind in ('exam', 'image', 'document')),
  label text check (label is null or length(label) <= 120),
  path text not null,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create index cl_files_customer_idx on public.cl_files (customer_id, created_at desc);

-- Escalas de evolución (opcional): dolor, función u otra, de 0 a 10
create table public.cl_scores (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  customer_id uuid not null references public.customers(id),
  appointment_id uuid references public.cl_appointments(id),
  scale text not null check (length(trim(scale)) between 1 and 40),
  value numeric(4,1) not null check (value between 0 and 10),
  recorded_by uuid default auth.uid(),
  recorded_at timestamptz not null default now()
);
create index cl_scores_customer_idx on public.cl_scores (customer_id, scale, recorded_at);

-- Ingreso y consentimiento firmado (opcional)
create table public.cl_intakes (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  customer_id uuid not null references public.customers(id),
  signer_name text not null,
  consent_text text not null,
  questions jsonb not null default '[]'::jsonb,
  answers jsonb not null default '{}'::jsonb,
  answer_flag boolean not null default false,          -- respondió que sí a alguna pregunta
  note text check (note is null or length(note) <= 500),
  signature text not null,
  signed_at timestamptz not null default now()
);
create index cl_intakes_customer_idx on public.cl_intakes (customer_id, signed_at desc);

create table public.cl_waitlist (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  customer_id uuid not null references public.customers(id),
  product_id uuid references public.cl_services(product_id),
  staff_id uuid references public.profiles(id),
  wanted_on date not null,
  from_time time not null,
  to_time time not null,
  note text check (note is null or length(note) <= 200),
  status text not null default 'waiting' check (status in ('waiting', 'booked', 'left')),
  appointment_id uuid references public.cl_appointments(id),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (to_time > from_time)
);
create index cl_waitlist_day_idx on public.cl_waitlist (branch_id, wanted_on) where status = 'waiting';

create table public.cl_contacts (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  customer_id uuid not null references public.customers(id),
  appointment_id uuid references public.cl_appointments(id),
  kind text not null check (kind in ('tomorrow', 'no_show', 'followup', 'inactive', 'waitlist')),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create index cl_contacts_customer_idx on public.cl_contacts (customer_id, kind, created_at);

do $t$
declare t text;
begin
  -- Con sucursal: la organización y la empresa salen de la sucursal
  foreach t in array array['cl_settings', 'cl_service_staff', 'cl_rooms', 'cl_hours', 'cl_time_off', 'cl_packages', 'cl_client_packages',
                           'cl_appointments', 'cl_claims', 'cl_patients', 'cl_notes', 'cl_amendments', 'cl_documents', 'cl_files',
                           'cl_scores', 'cl_intakes', 'cl_waitlist', 'cl_contacts'] loop
    execute format('create trigger %I before insert or update of branch_id on public.%I for each row execute function public.fill_scope_from_branch()', t || '_scope', t);
  end loop;
  foreach t in array array['cl_settings', 'cl_staff', 'cl_templates', 'cl_services', 'cl_service_staff', 'cl_rooms', 'cl_hours', 'cl_time_off',
                           'cl_plans', 'cl_plan_prices', 'cl_patient_plans', 'cl_packages', 'cl_client_packages', 'cl_appointments',
                           'cl_claims', 'cl_patients', 'cl_notes', 'cl_amendments', 'cl_documents', 'cl_files', 'cl_scores', 'cl_intakes',
                           'cl_waitlist', 'cl_contacts'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create trigger cuenta_solo_lectura after insert or delete or update on public.%I for each row execute function public.org_solo_lectura()', t);
  end loop;
  foreach t in array array['cl_staff', 'cl_templates', 'cl_services', 'cl_rooms', 'cl_plans', 'cl_plan_prices', 'cl_packages',
                           'cl_client_packages', 'cl_appointments', 'cl_claims', 'cl_patients', 'cl_notes', 'cl_amendments',
                           'cl_documents', 'cl_files', 'cl_waitlist'] loop
    execute format('create trigger %I after insert or delete or update on public.%I for each row execute function public.audit_row()', t || '_audit', t);
  end loop;
end $t$;
