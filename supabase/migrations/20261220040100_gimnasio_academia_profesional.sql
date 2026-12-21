-- Gimnasio y academia profesional: cada regla nueva es un permiso del rol, de una sola acción.
--   1. Planes y membresías: planes por período (mensual, trimestral…) o por paquete de sesiones; en academia, el curso
--      con su matrícula y su mensualidad (y la cantidad de meses). Cada membresía tiene su vencimiento y se cobra en caja.
--   2. Control de ingreso: recepción registra cada entrada; no deja pasar si la membresía está vencida, congelada,
--      sin sesiones o con una mensualidad impaga. Pantalla de ingreso por cédula: el cliente registrado escribe su
--      número y pasa solo si tiene un plan activo y pagado. Congelar es un permiso aparte (corre el vencimiento).
--   3. Clases y grupos con horario y cupo: en gimnasio se reservan clases abiertas; en academia el alumno se inscribe
--      en el grupo de su curso. Ninguno pasa su cupo.
--   4. Asistencia: el instructor o el docente toma lista en su clase; en academia también carga notas y emite el
--      certificado de aprobación.
--   5. Mensualidades e informes: cada período es una cuota (un pedido al contado) que se cobra en la caja o con el
--      cobrador de la ruta del cliente; lista de quienes deben e informe de activos, vencidos, bajas y asistencia.
--   6. Lista de espera: con la clase llena, el socio queda en espera y entra solo, por orden, apenas se libera un cupo.
--   7. Clase de prueba o pase gratis: un plan marcado de prueba se da una sola vez a quien todavía no fue socio, con
--      su propio permiso; el informe cuenta cuántas pruebas terminaron en una venta. El pase de un día es un plan
--      de 1 sesión que vale 1 día.
--   8. Entrenamiento personal: un paquete de sesiones con su entrenador; cada sesión la registra el entrenador y le
--      deja su comisión (el porcentaje del plan sobre el valor de la sesión). Ver comisiones es un permiso aparte.
--   9. Avisos: por vencer, vencidos sin renovar, quienes dejaron de venir, quienes entraron de la lista de espera y las
--      pruebas que no compraron, con su teléfono para escribirles por WhatsApp; quien ya fue contactado sale de la lista.
--  10. Ficha de progreso: peso, grasa, músculo, cintura, objetivo y notas por fecha; solo la ve quien tiene el permiso.
--  11. Cancelar tarde o no venir: cada clase abierta puede tener su plazo para cancelar; quien cancela después o no viene
--      pierde la sesión (en los paquetes) y no reserva por los días que diga la clase. Perdonar es un permiso aparte.
--  12. Plan familiar y convenios de empresa: el plan familiar lo paga un titular y suma beneficiarios hasta sus cupos
--      (entran mientras el titular esté vigente y al día); el convenio de empresa da su descuento al vender.
--  13. Consentimiento y ficha de salud: el cliente los firma en el equipo de recepción, con su firma, la fecha y el texto
--      de la empresa; la sucursal decide si sin consentimiento no entra.
--  14. Cambio de plan: el nuevo plan corre desde hoy hasta el mismo vencimiento; se cobra la diferencia de los días que
--      quedan o, si el nuevo es más barato, se suman días.
--  15. Pago al instructor por clase dictada: cada clase con lista tomada le suma el pago de la clase, en el informe de comisiones.
--  16. Carnet con código QR (entra por la pantalla de ingreso sin escribir la cédula), avisos de cumpleaños, de visitas
--      cumplidas y de quienes vienen menos, e informe de bajas y permanencia.
-- Roles nuevos: Instructor (gimnasio) y Docente (academia), en lugar del Técnico que estos rubros no usaban.

-- 1. Módulo propio de membresías
alter table public.org_modules drop constraint org_modules_module_check;
alter table public.org_modules add constraint org_modules_module_check
  check (module = any (array['inventory','purchasing','finance','retail','restaurant','workshop','field_collection','distribution','transport','lodging','membership','hr']));

insert into public.niche_modules (category, module)
select c, 'membership' from unnest(array['gym', 'education']) c
 where not exists (select 1 from public.niche_modules n where n.category = c and n.module = 'membership');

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

  -- Solo los módulos del nicho del negocio (y que permita el plan); sin lista: todos los que permita el plan
  for m in select unnest(array['inventory','purchasing','finance','retail','restaurant',
                               'workshop','field_collection','distribution','transport','lodging','membership','hr']) loop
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
                   where x in ('retail','inventory','purchasing','finance','restaurant','workshop','field_collection','distribution','transport','lodging','membership','hr'));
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

-- Las cuentas que ya son gimnasio o academia reciben su módulo
insert into public.org_modules (org_id, module)
select distinct c.org_id, 'membership' from public.companies c
 where c.business_categories && array['gym', 'education'] and c.deleted_at is null
on conflict do nothing;

-- 2. Roles: Instructor en gimnasio y Docente en academia (el Técnico no tenía módulo en estos rubros)
delete from public.rubro_roles where category in ('gym', 'education') and role = 'technician';
insert into public.rubro_roles (category, role)
select v.c, v.r from (values ('gym', 'instructor'), ('education', 'teacher')) v(c, r)
 where not exists (select 1 from public.rubro_roles x where x.category = v.c and x.role = v.r);

create or replace function public.role_module_ok(p_org uuid, p_roles app_role[])
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select not exists (
    select 1 from unnest(coalesce(p_roles,'{}')) r
    where r::text in ('cashier','vendor','waiter','kitchen','technician','storekeeper','reception','delivery','collector','supervisor','housekeeping','instructor','teacher')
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
  if p_role not in ('supervisor','manager','cashier','vendor','collector','waiter','kitchen','technician','storekeeper','accountant','reception','delivery','housekeeping','instructor','teacher') then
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

-- 3. Permisos de membresías y clases (cada uno, una sola acción)
create or replace function public.members_perm_keys()
 returns text[]
 language sql
 immutable
 set search_path to 'public'
as $function$
  select array['members.plans', 'members.groups', 'members.sell', 'members.price', 'members.renew', 'members.dues',
               'members.freeze', 'members.cancel', 'members.checkin', 'members.kiosk', 'members.book', 'members.attendance',
               'members.grades', 'members.certificate', 'members.reports', 'members.waitlist', 'members.trial', 'members.trainer',
               'members.training', 'members.commissions', 'members.alerts', 'members.progress', 'members.penalty_waive', 'members.family',
               'members.agreements', 'members.consent', 'members.consent_setup', 'members.change_plan', 'members.card'];
$function$;
revoke all on function public.members_perm_keys() from public, anon, authenticated;

create or replace function public.members_offered_keys(p_role text)
 returns text[]
 language sql
 immutable
 set search_path to 'public'
as $function$
  select case p_role
    when 'supervisor' then members_perm_keys()
    when 'manager' then members_perm_keys()
    when 'reception' then array['members.sell', 'members.price', 'members.renew', 'members.dues', 'members.freeze', 'members.cancel',
                                'members.checkin', 'members.kiosk', 'members.book', 'members.attendance', 'members.certificate', 'members.reports',
                                'members.waitlist', 'members.trial', 'members.trainer', 'members.alerts', 'members.progress',
                                'members.penalty_waive', 'members.family', 'members.consent', 'members.change_plan', 'members.card']
    when 'cashier' then array['members.sell', 'members.renew', 'members.dues', 'members.checkin', 'members.kiosk', 'members.book',
                              'members.waitlist', 'members.trial', 'members.family', 'members.consent', 'members.change_plan', 'members.card']
    when 'instructor' then array['members.checkin', 'members.kiosk', 'members.book', 'members.attendance', 'members.reports',
                                 'members.waitlist', 'members.training', 'members.commissions', 'members.alerts', 'members.progress',
                                 'members.consent']
    when 'teacher' then array['members.attendance', 'members.grades', 'members.certificate', 'members.reports', 'members.alerts']
    when 'accountant' then array['members.reports', 'members.commissions']
    when 'director' then array['members.reports', 'members.commissions', 'members.alerts']
    when 'secretary' then array['members.reports', 'members.sell', 'members.dues', 'members.alerts', 'members.consent', 'members.family',
                                'members.change_plan']
    else '{}'::text[] end;
$function$;
revoke all on function public.members_offered_keys(text) from public, anon, authenticated;

-- Lo que trae cada rol de entrada (el administrador lo cambia en Permisos)
create or replace function public.members_perm_default(p_role text, p_key text)
 returns boolean
 language sql
 immutable
 set search_path to 'public'
as $function$
  -- Opcionales: penalidades, plan familiar, convenios, consentimiento, cambio de plan y carnet vienen apagados para todos los
  -- roles; el administrador los enciende en Permisos para los roles que quiera
  select case
    when p_key in ('members.penalty_waive', 'members.family', 'members.agreements', 'members.consent', 'members.consent_setup',
                   'members.change_plan', 'members.card') then false
    else case p_role
    when 'supervisor' then true
    when 'manager' then true
    when 'reception' then p_key in ('members.sell', 'members.renew', 'members.dues', 'members.checkin', 'members.kiosk', 'members.book',
                                    'members.waitlist', 'members.trial', 'members.alerts')
    when 'cashier' then p_key in ('members.sell', 'members.renew', 'members.checkin', 'members.waitlist')
    -- El instructor ve solo sus propias comisiones y registra solo las sesiones de sus clientes
    when 'instructor' then p_key in ('members.checkin', 'members.book', 'members.attendance', 'members.waitlist', 'members.training',
                                     'members.commissions', 'members.progress')
    when 'teacher' then p_key in ('members.attendance', 'members.grades')
    when 'accountant' then p_key in ('members.reports', 'members.commissions')
    when 'director' then p_key = 'members.reports'
    when 'secretary' then p_key = 'members.reports'
    else false end end;
$function$;
revoke all on function public.members_perm_default(text, text) from public, anon, authenticated;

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
    || workshop_perm_keys() || distribution_perm_keys() || transport_perm_keys() || retail_perm_keys() || pharmacy_perm_keys() || hotel_perm_keys() || members_perm_keys();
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
    else '{}'::text[] end) || workshop_offered_keys(p_role) || distribution_offered_keys(p_role) || transport_offered_keys(p_role) || retail_offered_keys(p_role) || pharmacy_offered_keys(p_role) || hotel_offered_keys(p_role) || members_offered_keys(p_role);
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
    when p_key = 'sales.quote' then true
    when p_key = 'sales.wholesale_price' then p_role in ('supervisor', 'manager')
    when p_key in ('sales.controlled', 'inv.controlled_book') then p_role in ('supervisor', 'manager')
    when p_key = 'inv.lot_block' then p_role in ('storekeeper', 'supervisor', 'manager')
    when p_role = 'manager' then perm_default_base('supervisor', p_key)
    when p_key like 'workshop.%' then workshop_perm_default(p_role, p_key)
    when p_key = 'tables.remove_item' then p_role = 'supervisor' or p_key = any(role_offered_keys(p_role))
    when p_role in ('cashier','storekeeper','accountant','director','secretary','waiter','kitchen','technician','delivery','reception','housekeeping','instructor','teacher')
         and p_key = any(perm_catalog()) then p_key = any(role_default_keys(p_role))
    else perm_default_base(p_role, p_key) end;
$function$;

create or replace function public.permissions_admin(p_org uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare v_roles text[] := array['manager','supervisor','cashier','vendor','collector','waiter','kitchen','technician','storekeeper','accountant','director','secretary','reception','delivery','housekeeping','instructor','teacher'];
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

-- 4. Planes, clases y grupos, membresías, cuotas, ingresos, reservas, asistencia y notas
create table public.mb_plans (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  name text not null check (length(trim(name)) between 1 and 60),
  -- period: dura period_days y se renueva (mensual, trimestral…); sessions: paquete de sesiones válido period_days
  kind text not null check (kind in ('period', 'sessions')),
  period_days integer not null check (period_days between 1 and 366),
  sessions integer check (sessions between 1 and 500),
  price numeric(12,2) not null check (price >= 0),
  enrollment_fee numeric(12,2) not null default 0 check (enrollment_fee >= 0),
  periods integer check (periods between 1 and 60),   -- curso: cantidad de mensualidades; sin dato: sin fin
  requires_group boolean not null default false,       -- curso: el alumno se inscribe en un grupo
  trial boolean not null default false,                -- clase de prueba o pase gratis: una sola vez, a quien todavía no fue socio
  personal boolean not null default false,             -- entrenamiento personal: paquete de sesiones con su entrenador
  commission_pct numeric(5,2) not null default 0 check (commission_pct between 0 and 100),  -- del entrenador, por sesión dada
  seats integer not null default 1 check (seats between 1 and 10),   -- plan familiar: titular más beneficiarios
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  deleted_at timestamptz,
  check ((kind = 'sessions') = (sessions is not null)),
  check (kind = 'period' or periods is null),
  check (not personal or kind = 'sessions'),
  check (not (trial and personal)),
  check (not (requires_group and (trial or personal))),
  check (personal or commission_pct = 0),
  check (seats = 1 or (kind = 'period' and not trial and not personal and not requires_group))
);
create unique index mb_plans_name_uq on public.mb_plans (branch_id, lower(trim(name))) where deleted_at is null;

create table public.mb_groups (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  name text not null check (length(trim(name)) between 1 and 60),
  plan_id uuid references public.mb_plans(id),         -- grupo de un curso; sin plan: clase abierta que se reserva
  staff_id uuid references public.profiles(id),         -- instructor o docente a cargo
  capacity integer not null check (capacity between 1 and 500),
  weekdays smallint[] not null check (array_length(weekdays, 1) between 1 and 7 and weekdays <@ array[1,2,3,4,5,6,7]::smallint[]),
  start_time time not null,
  end_time time not null,
  starts_on date not null,
  ends_on date,
  -- Clase abierta: plazo para cancelar sin penalidad (horas antes; sin dato, sin penalidad) y días sin reservar
  cancel_hours integer check (cancel_hours between 1 and 72),
  penalty_days integer not null default 0 check (penalty_days between 0 and 30),
  pay_per_class numeric(12,2) not null default 0 check (pay_per_class >= 0),   -- al instructor, por clase dictada
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  deleted_at timestamptz,
  check (end_time > start_time),
  check (ends_on is null or ends_on >= starts_on)
);
create unique index mb_groups_name_uq on public.mb_groups (branch_id, lower(trim(name))) where deleted_at is null;

-- Convenios de empresa: el descuento que se aplica al vender a sus empleados
create table public.mb_agreements (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  name text not null check (length(trim(name)) between 1 and 80),
  discount_pct numeric(5,2) not null check (discount_pct > 0 and discount_pct <= 90),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  deleted_at timestamptz
);
create unique index mb_agreements_name_uq on public.mb_agreements (branch_id, lower(trim(name))) where deleted_at is null;

create table public.mb_memberships (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  customer_id uuid not null references public.customers(id),
  plan_id uuid not null references public.mb_plans(id),
  group_id uuid references public.mb_groups(id),
  trainer_id uuid references public.profiles(id),      -- entrenador del paquete personal
  parent_id uuid references public.mb_memberships(id), -- beneficiario de un plan familiar: entra con la vigencia y la deuda del titular
  agreement_id uuid references public.mb_agreements(id),  -- vendida con el descuento de un convenio de empresa
  status text not null default 'active' check (status in ('active', 'cancelled')),
  starts_on date not null,
  ends_on date not null,                                 -- vence: corre con cada cuota emitida y con el congelamiento
  sessions_left integer check (sessions_left >= 0),
  price numeric(12,2) not null check (price >= 0),       -- precio por período acordado al vender
  periods_issued integer not null default 0,
  frozen_from date,
  frozen_until date,
  freeze_note text check (freeze_note is null or length(freeze_note) <= 200),
  cancelled_at timestamptz, cancelled_by uuid,
  cancel_reason text check (cancel_reason is null or length(cancel_reason) <= 200),
  final_score numeric(6,2),
  certificate_no integer,
  certified_at timestamptz, certified_by uuid,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  check (ends_on >= starts_on),
  check (frozen_until is null or frozen_until >= frozen_from)
);
create index mb_memberships_branch_idx on public.mb_memberships (branch_id, status, ends_on);
create index mb_memberships_customer_idx on public.mb_memberships (customer_id);
create index mb_memberships_group_idx on public.mb_memberships (group_id) where group_id is not null;
create index mb_memberships_trainer_idx on public.mb_memberships (trainer_id) where trainer_id is not null;
create index mb_memberships_parent_idx on public.mb_memberships (parent_id) where parent_id is not null;
create unique index mb_memberships_cert_uq on public.mb_memberships (company_id, certificate_no) where certificate_no is not null;

-- Cada período cobrado (la primera con la matrícula): un pedido al contado que cobra la caja o el cobrador
create table public.mb_dues (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  membership_id uuid not null references public.mb_memberships(id) on delete cascade,
  number integer not null,
  period_from date not null,
  period_to date not null,
  order_id uuid not null unique references public.orders(id),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  unique (membership_id, number)
);

create table public.mb_checkins (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  membership_id uuid not null references public.mb_memberships(id) on delete cascade,
  customer_id uuid not null references public.customers(id),
  checked_in_on date not null,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create index mb_checkins_branch_idx on public.mb_checkins (branch_id, checked_in_on);
create unique index mb_checkins_day_uq on public.mb_checkins (membership_id, checked_in_on);

create table public.mb_bookings (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  group_id uuid not null references public.mb_groups(id),
  session_date date not null,
  membership_id uuid not null references public.mb_memberships(id) on delete cascade,
  status text not null default 'booked' check (status in ('booked', 'cancelled')),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create unique index mb_bookings_uq on public.mb_bookings (group_id, session_date, membership_id) where status = 'booked';
create index mb_bookings_session_idx on public.mb_bookings (group_id, session_date) where status = 'booked';

create table public.mb_attendance (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  group_id uuid not null references public.mb_groups(id),
  session_date date not null,
  membership_id uuid not null references public.mb_memberships(id) on delete cascade,
  present boolean not null,
  created_by uuid default auth.uid(),
  updated_at timestamptz not null default now(),
  unique (group_id, session_date, membership_id)
);

create table public.mb_grades (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  membership_id uuid not null references public.mb_memberships(id) on delete cascade,
  label text not null check (length(trim(label)) between 1 and 60),
  score numeric(7,2) not null,
  max_score numeric(7,2) not null check (max_score > 0 and max_score <= 1000),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  check (score >= 0 and score <= max_score)
);
create index mb_grades_membership_idx on public.mb_grades (membership_id);

-- Lista de espera de una clase abierta llena: entra por orden de llegada cuando se libera un cupo
create table public.mb_waitlist (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  group_id uuid not null references public.mb_groups(id),
  session_date date not null,
  membership_id uuid not null references public.mb_memberships(id) on delete cascade,
  -- waiting: en espera; booked: entró a la clase; left: salió de la lista; expired: ya no podía entrar (vencida, congelada, de baja)
  status text not null default 'waiting' check (status in ('waiting', 'booked', 'left', 'expired')),
  booking_id uuid references public.mb_bookings(id),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index mb_waitlist_uq on public.mb_waitlist (group_id, session_date, membership_id) where status = 'waiting';
create index mb_waitlist_queue_idx on public.mb_waitlist (group_id, session_date, created_at) where status = 'waiting';
create index mb_waitlist_membership_idx on public.mb_waitlist (membership_id);

-- Sesiones de entrenamiento personal: cada una con el valor de la sesión y la comisión del entrenador en ese momento
create table public.mb_training (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  membership_id uuid not null references public.mb_memberships(id) on delete cascade,
  trainer_id uuid not null references public.profiles(id),
  session_on date not null,
  unit_price numeric(12,2) not null check (unit_price >= 0),
  commission numeric(12,2) not null check (commission >= 0),
  note text check (note is null or length(note) <= 200),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create index mb_training_branch_idx on public.mb_training (branch_id, session_on);
create index mb_training_trainer_idx on public.mb_training (trainer_id, session_on);
create index mb_training_membership_idx on public.mb_training (membership_id);

-- Ficha de progreso del cliente: una medición por día y sucursal
create table public.mb_progress (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  customer_id uuid not null references public.customers(id),
  measured_on date not null,
  weight_kg numeric(5,1) check (weight_kg between 1 and 500),
  body_fat_pct numeric(4,1) check (body_fat_pct between 1 and 80),
  muscle_kg numeric(5,1) check (muscle_kg between 1 and 300),
  waist_cm numeric(5,1) check (waist_cm between 20 and 300),
  goal text check (goal is null or length(goal) <= 120),
  note text check (note is null or length(note) <= 300),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (customer_id, branch_id, measured_on),
  check (coalesce(weight_kg, body_fat_pct, muscle_kg, waist_cm) is not null or goal is not null or note is not null)
);
create index mb_progress_customer_idx on public.mb_progress (customer_id, measured_on);

-- Avisos ya atendidos: a quién se le escribió y por qué (sale de la lista de avisos por 7 días)
create table public.mb_contacts (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  membership_id uuid not null references public.mb_memberships(id) on delete cascade,
  kind text not null check (kind in ('expiring', 'expired', 'inactive', 'booked', 'trial', 'birthday', 'milestone', 'dropping')),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create index mb_contacts_membership_idx on public.mb_contacts (membership_id, kind, created_at);

-- Penalidades de clase: cancelar después del plazo o no venir a una clase reservada
create table public.mb_penalties (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  membership_id uuid not null references public.mb_memberships(id) on delete cascade,
  group_id uuid not null references public.mb_groups(id),
  session_date date not null,
  kind text not null check (kind in ('late_cancel', 'no_show')),
  block_until date,                                    -- no reserva hasta ese día inclusive
  session_taken boolean not null default false,       -- en un paquete, la sesión se descontó
  waived_at timestamptz, waived_by uuid,
  waive_note text check (waive_note is null or length(waive_note) <= 200),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  unique (membership_id, group_id, session_date)
);
create index mb_penalties_membership_idx on public.mb_penalties (membership_id, block_until) where waived_at is null;

-- Ajustes de la sucursal: el texto del consentimiento y si sin consentimiento firmado no entra
create table public.mb_settings (
  branch_id uuid primary key references public.branches(id),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  consent_text text check (consent_text is null or length(consent_text) <= 6000),
  consent_required boolean not null default false,
  updated_by uuid default auth.uid(),
  updated_at timestamptz not null default now()
);

-- Consentimiento y ficha de salud firmados por el cliente (cada firma queda con el texto que aceptó)
create table public.mb_consents (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  customer_id uuid not null references public.customers(id),
  signer_name text not null check (length(trim(signer_name)) between 3 and 120),
  consent_text text not null,
  health jsonb not null default '{}'::jsonb,           -- respuestas sí/no del cuestionario de salud
  health_flag boolean not null default false,          -- respondió que sí a alguna: pedir apto médico
  health_note text check (health_note is null or length(health_note) <= 500),
  signature text not null check (length(signature) between 100 and 300000),  -- imagen de la firma (PNG en base64)
  signed_at timestamptz not null default now(),
  created_by uuid default auth.uid()
);
create index mb_consents_customer_idx on public.mb_consents (customer_id, signed_at desc);

-- Datos del cliente propios del gimnasio: fecha de nacimiento (avisos de cumpleaños) y código del carnet
create table public.mb_people (
  customer_id uuid primary key references public.customers(id),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  birth_date date check (birth_date between date '1900-01-01' and date '2100-01-01'),
  card_code text unique check (card_code ~ '^VX[0-9A-Z]{10}$'),
  card_issued_at timestamptz,
  updated_at timestamptz not null default now()
);

-- Cambios de plan a mitad de período: lo que quedaba, lo que se cobró y los días que se sumaron
create table public.mb_plan_changes (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  membership_id uuid not null references public.mb_memberships(id) on delete cascade,
  from_plan uuid not null references public.mb_plans(id),
  to_plan uuid not null references public.mb_plans(id),
  days_left integer not null,
  credit numeric(12,2) not null,
  charge numeric(12,2) not null,
  days_added integer not null default 0,
  order_id uuid references public.orders(id),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);

do $t$
declare t text;
begin
  foreach t in array array['mb_plans', 'mb_groups', 'mb_memberships', 'mb_dues', 'mb_checkins', 'mb_bookings', 'mb_attendance', 'mb_grades',
                           'mb_waitlist', 'mb_training', 'mb_progress', 'mb_contacts', 'mb_agreements', 'mb_penalties', 'mb_settings',
                           'mb_consents', 'mb_people', 'mb_plan_changes'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create trigger %I before insert or update of branch_id on public.%I for each row execute function public.fill_scope_from_branch()', t || '_scope', t);
    execute format('create trigger cuenta_solo_lectura after insert or delete or update on public.%I for each row execute function public.org_solo_lectura()', t);
  end loop;
  foreach t in array array['mb_plans', 'mb_groups', 'mb_memberships', 'mb_grades', 'mb_training', 'mb_progress', 'mb_agreements',
                           'mb_penalties', 'mb_plan_changes'] loop
    execute format('create trigger %I after insert or delete or update on public.%I for each row execute function public.audit_row()', t || '_audit', t);
  end loop;
end $t$;

-- 5. Reglas comunes
create or replace function public._mb_branch(p_branch uuid)
 returns public.branches
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not 'membership' = any(company_modules(b.company_id)) then raise exception 'MEMBERS_OFF'; end if;
  return b;
end $function$;
revoke all on function public._mb_branch(uuid) from public, anon, authenticated;

create or replace function public._mb_need(p_branch uuid, p_key text)
 returns public.branches
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _mb_branch(p_branch);
  if not has_perm(p_key, b.id) then raise exception 'PERM_DENIED'; end if;
  return b;
end $function$;
revoke all on function public._mb_need(uuid, text) from public, anon, authenticated;

-- Ve membresías y clases de la sucursal quien tiene al menos un permiso de este módulo ahí
create or replace function public._mb_see(p_branch uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select exists (select 1 from unnest(members_perm_keys()) k where has_perm(k, p_branch));
$function$;
revoke all on function public._mb_see(uuid) from public, anon, authenticated;

create or replace function public._mb_perms(p_branch uuid)
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(jsonb_object_agg(k, has_perm(k, p_branch)), '{}'::jsonb) from unnest(members_perm_keys()) k;
$function$;
revoke all on function public._mb_perms(uuid) from public, anon, authenticated;

create or replace function public._mb_membership(p_id uuid, p_key text)
 returns public.mb_memberships
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype;
begin
  select * into m from mb_memberships where id = p_id for update;
  if not found then raise exception 'MB_NOT_FOUND'; end if;
  perform _mb_need(m.branch_id, p_key);
  return m;
end $function$;
revoke all on function public._mb_membership(uuid, text) from public, anon, authenticated;

-- Quien entra a la sucursal como instructor o docente (y no la administra) trabaja solo con lo suyo: sus grupos,
-- sus clientes de entrenamiento personal y sus comisiones; recepción, supervisión y el administrador, con todo
create or replace function public._mb_staff_only(p_branch uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select not (is_platform_admin() or owner_of_branch(p_branch) or is_branch_manager(p_branch))
     and exists (select 1 from memberships m join branches b on b.id = p_branch
                  where m.user_id = auth.uid() and m.is_active and m.deleted_at is null and m.org_id = b.org_id
                    and m.role::text in ('instructor', 'teacher')
                    and (m.branch_id = b.id or (m.branch_id is null and (m.company_id is null or m.company_id = b.company_id))));
$function$;
revoke all on function public._mb_staff_only(uuid) from public, anon, authenticated;

create or replace function public._mb_own_group(p_group public.mb_groups)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select p_group.staff_id = auth.uid() or not _mb_staff_only(p_group.branch_id);
$function$;
revoke all on function public._mb_own_group(public.mb_groups) from public, anon, authenticated;

create or replace function public._mb_own_client(m public.mb_memberships)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select m.trainer_id = auth.uid() or not _mb_staff_only(m.branch_id);
$function$;
revoke all on function public._mb_own_client(public.mb_memberships) from public, anon, authenticated;

-- Entrenador de un paquete personal: instructor, supervisor o administrador activo en la sucursal
create or replace function public._mb_trainer_ok(p_branch uuid, p_user uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select exists (select 1 from memberships m join branches b on b.id = p_branch
                  where m.user_id = p_user and m.is_active and m.deleted_at is null and m.org_id = b.org_id
                    and (m.branch_id = b.id or m.branch_id is null)
                    and m.role::text in ('instructor', 'supervisor', 'manager', 'owner'));
$function$;
revoke all on function public._mb_trainer_ok(uuid, uuid) from public, anon, authenticated;

-- Saldo de las cuotas que ya empezaron (lo que el socio o alumno debe hoy)
create or replace function public._mb_due_balance(p_order uuid)
 returns numeric
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(sum(i.amount - installment_paid(i.id)), 0) from installments i join orders o on o.id = i.order_id
   where i.order_id = p_order and o.status = 'confirmed';
$function$;
revoke all on function public._mb_due_balance(uuid) from public, anon, authenticated;

create or replace function public.mb_debt(p_membership uuid)
 returns numeric
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  -- El beneficiario de un plan familiar debe lo que debe el titular
  select coalesce(sum(_mb_due_balance(d.order_id)), 0) from mb_dues d join mb_memberships m on m.id = d.membership_id
   where d.membership_id = (select coalesce(x.parent_id, x.id) from mb_memberships x where x.id = p_membership)
     and d.period_from <= branch_today(m.branch_id);
$function$;
revoke all on function public.mb_debt(uuid) from public, anon, authenticated;

-- Estado de una membresía en una fecha: active, cancelled, frozen, pending (todavía no empieza), expired, no_sessions
-- El beneficiario de un plan familiar sigue el estado del titular (si no está dado de baja él mismo)
create or replace function public.mb_state(m public.mb_memberships, p_day date)
 returns text
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare p mb_memberships%rowtype;
begin
  if m.status = 'cancelled' then return 'cancelled'; end if;
  if m.parent_id is not null then
    select * into p from mb_memberships where id = m.parent_id;
    return mb_state(p, p_day);
  end if;
  return case
    when m.frozen_from is not null and p_day between m.frozen_from and m.frozen_until then 'frozen'
    when p_day < m.starts_on then 'pending'
    when p_day > m.ends_on then 'expired'
    when m.sessions_left is not null and m.sessions_left <= 0 then 'no_sessions'
    else 'active' end;
end $function$;
revoke all on function public.mb_state(public.mb_memberships, date) from public, anon, authenticated;

create or replace function public._mb_state_error(p_state text)
 returns text
 language sql
 immutable
 set search_path to 'public'
as $function$
  select case p_state when 'cancelled' then 'MB_CANCELLED' when 'frozen' then 'MB_FROZEN' when 'pending' then 'MB_NOT_STARTED'
                      when 'expired' then 'MB_EXPIRED' when 'no_sessions' then 'MB_NO_SESSIONS' else 'MB_INVALID' end;
$function$;
revoke all on function public._mb_state_error(text) from public, anon, authenticated;

-- Número de cédula sin espacios, puntos ni guiones (así se compara al vender y en la pantalla de ingreso)
create or replace function public._mb_doc(p_doc text)
 returns text
 language sql
 immutable
 set search_path to 'public'
as $function$
  select nullif(upper(regexp_replace(coalesce(p_doc, ''), '[^0-9A-Za-z]', '', 'g')), '');
$function$;
revoke all on function public._mb_doc(text) from public, anon, authenticated;

-- Inscritos de un grupo de curso (cuentan para el cupo)
create or replace function public._mb_group_enrolled(p_group uuid, p_day date)
 returns integer
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select count(*)::int from mb_memberships m where m.group_id = p_group and m.status = 'active' and m.ends_on >= p_day;
$function$;
revoke all on function public._mb_group_enrolled(uuid, date) from public, anon, authenticated;

-- La clase se dicta ese día: está en sus días de la semana y en sus fechas
create or replace function public._mb_group_meets(g public.mb_groups, p_day date)
 returns boolean
 language sql
 immutable
 set search_path to 'public'
as $function$
  select extract(isodow from p_day)::smallint = any(g.weekdays) and p_day >= g.starts_on and (g.ends_on is null or p_day <= g.ends_on);
$function$;
revoke all on function public._mb_group_meets(public.mb_groups, date) from public, anon, authenticated;

-- Emite una cuota: un pedido al contado confirmado (la caja o el cobrador lo cobra) y su período
-- p_label: el concepto de la cuota cuando no es el período del plan (p. ej., la diferencia de un cambio de plan)
create or replace function public._mb_issue(p_m public.mb_memberships, p_from date, p_to date, p_fee numeric, p_label text default null)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare pl mb_plans%rowtype; v_cur char(3); v_order uuid; v_no int;
begin
  select * into pl from mb_plans where id = p_m.plan_id;
  select base_currency into v_cur from companies where id = p_m.company_id;
  v_no := coalesce((select max(number) from mb_dues where membership_id = p_m.id), 0) + 1;
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, notes)
  values (p_m.branch_id, p_m.customer_id, auth.uid(), 'cash', v_cur, 'counter', left(pl.name, 60) || ' · ' || to_char(p_from, 'DD/MM/YYYY'))
  returning id into v_order;
  if coalesce(p_fee, 0) > 0 then
    insert into order_items (org_id, order_id, description, qty, unit_price, tax_rate, item_kind)
    values (p_m.org_id, v_order, 'Matrícula · ' || left(pl.name, 60), 1, p_fee, 0, 'service');
  end if;
  if p_m.price > 0 then
    insert into order_items (org_id, order_id, description, qty, unit_price, tax_rate, item_kind)
    values (p_m.org_id, v_order, coalesce(p_label, left(pl.name, 60)) || ' · ' || to_char(p_from, 'DD/MM') || '–' || to_char(p_to, 'DD/MM/YYYY'), 1, p_m.price, 0, 'service');
  end if;
  if coalesce(p_fee, 0) > 0 or p_m.price > 0 then
    update orders set status = 'confirmed' where id = v_order;
  else
    update orders set status = 'cancelled' where id = v_order;   -- plan sin costo: no queda nada que cobrar
  end if;
  insert into mb_dues (branch_id, membership_id, number, period_from, period_to, order_id)
  values (p_m.branch_id, p_m.id, v_no, p_from, p_to, v_order);
  return v_order;
end $function$;
revoke all on function public._mb_issue(public.mb_memberships, date, date, numeric, text) from public, anon, authenticated;

-- Siguiente período de una membresía (renovación o mensualidad); en un plan por sesiones, un paquete nuevo
create or replace function public._mb_next_period(p_id uuid)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; pl mb_plans%rowtype; v_today date; v_from date; v_to date;
begin
  select * into m from mb_memberships where id = p_id for update;
  select * into pl from mb_plans where id = m.plan_id;
  if m.status <> 'active' then raise exception 'MB_CANCELLED'; end if;
  if m.parent_id is not null then raise exception 'MB_FAMILY_MEMBER'; end if;
  if pl.trial then raise exception 'MB_TRIAL_RENEW'; end if;
  if pl.periods is not null and m.periods_issued >= pl.periods then raise exception 'MB_COURSE_DONE'; end if;
  v_today := branch_today(m.branch_id);
  if pl.kind = 'sessions' then
    v_from := v_today; v_to := v_today + pl.period_days - 1;
    update mb_memberships set ends_on = greatest(ends_on, v_to), sessions_left = coalesce(sessions_left, 0) + pl.sessions,
           periods_issued = periods_issued + 1 where id = m.id returning * into m;
  else
    v_from := greatest(m.ends_on + 1, v_today); v_to := v_from + pl.period_days - 1;
    update mb_memberships set ends_on = v_to, periods_issued = periods_issued + 1 where id = m.id returning * into m;
    perform _mb_family_sync(m.id);
  end if;
  perform _mb_issue(m, v_from, v_to, 0);
  return m.id;
end $function$;
revoke all on function public._mb_next_period(uuid) from public, anon, authenticated;

-- Plan familiar: los beneficiarios muestran el mismo vencimiento y congelamiento que el titular
create or replace function public._mb_family_sync(p_id uuid)
 returns void
 language sql
 security definer
 set search_path to 'public'
as $function$
  update mb_memberships c set ends_on = p.ends_on, frozen_from = p.frozen_from, frozen_until = p.frozen_until, freeze_note = p.freeze_note
    from mb_memberships p where p.id = p_id and c.parent_id = p.id and c.status = 'active';
$function$;
revoke all on function public._mb_family_sync(uuid) from public, anon, authenticated;

-- El cliente por su cédula (o el registrado que se indica); si no está, se registra con su nombre y teléfono.
-- La cédula queda en su ficha: con ella entra por la pantalla de ingreso; una sola ficha por cédula en la empresa.
create or replace function public._mb_customer(b public.branches, p_customer uuid, p_name text, p_phone text, p_doc text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_doc text := _mb_doc(p_doc); v_cust uuid; c customers%rowtype;
begin
  if v_doc is not null and length(v_doc) not between 4 and 20 then raise exception 'MB_DOC'; end if;
  if p_customer is not null then
    select id into v_cust from customers where id = p_customer and company_id = b.company_id and deleted_at is null and not is_walk_in;
    if v_cust is null then raise exception 'Cliente inexistente'; end if;
  elsif v_doc is not null then
    select id into v_cust from customers where company_id = b.company_id and deleted_at is null and not is_walk_in and _mb_doc(tax_id) = v_doc
     order by created_at limit 1;
  end if;
  if v_cust is null then
    if v_doc is null then raise exception 'MB_DOC'; end if;
    if coalesce(trim(p_name), '') = '' then raise exception 'MB_NAME'; end if;
    if length(coalesce(phone_key(p_phone), '')) >= 7 then
      v_cust := customer_by_phone(b.id, p_name, p_phone, null);
    else
      insert into customers (branch_id, name, tax_id, created_by) values (b.id, left(trim(p_name), 120), v_doc, auth.uid()) returning id into v_cust;
    end if;
  end if;
  select * into c from customers where id = v_cust for update;
  if c.is_walk_in then raise exception 'MB_NAME'; end if;
  if v_doc is not null then
    if _mb_doc(c.tax_id) is not null and _mb_doc(c.tax_id) <> v_doc then raise exception 'MB_DOC_MISMATCH'; end if;
    if exists (select 1 from customers x where x.company_id = b.company_id and x.id <> c.id and x.deleted_at is null and _mb_doc(x.tax_id) = v_doc) then
      raise exception 'MB_DOC_TAKEN';
    end if;
    if c.tax_id is null then update customers set tax_id = v_doc where id = c.id; end if;
  elsif _mb_doc(c.tax_id) is null then
    raise exception 'MB_DOC';
  end if;
  return v_cust;
end $function$;
revoke all on function public._mb_customer(public.branches, uuid, text, text, text) from public, anon, authenticated;

-- Fecha de nacimiento del cliente (para los avisos de cumpleaños)
create or replace function public._mb_birth(b public.branches, p_customer uuid, p_birth date)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  if p_birth is null then return; end if;
  if p_birth < date '1900-01-01' or p_birth > branch_today(b.id) then raise exception 'MB_BIRTH'; end if;
  insert into mb_people (customer_id, branch_id, birth_date) values (p_customer, b.id, p_birth)
  on conflict (customer_id) do update set birth_date = excluded.birth_date, updated_at = now();
end $function$;
revoke all on function public._mb_birth(public.branches, uuid, date) from public, anon, authenticated;

-- Penalidad vigente de un socio: no puede reservar clases mientras dure
create or replace function public._mb_penalized(p_membership uuid, p_day date)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select exists (select 1 from mb_penalties where membership_id = p_membership and waived_at is null and block_until >= p_day);
$function$;
revoke all on function public._mb_penalized(uuid, date) from public, anon, authenticated;

-- Penalidad de clase: en un paquete de sesiones se descuenta la sesión; en todos, no reserva por los días de la clase
create or replace function public._mb_penalize(g public.mb_groups, p_membership uuid, p_date date, p_kind text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; v_take boolean := false;
begin
  if g.cancel_hours is null or exists (select 1 from mb_penalties where membership_id = p_membership and group_id = g.id and session_date = p_date) then
    return;
  end if;
  select * into m from mb_memberships where id = p_membership for update;
  if m.sessions_left is not null and m.sessions_left > 0 and not (select personal from mb_plans where id = m.plan_id) then
    update mb_memberships set sessions_left = sessions_left - 1 where id = m.id;
    v_take := true;
  end if;
  insert into mb_penalties (branch_id, membership_id, group_id, session_date, kind, block_until, session_taken)
  values (g.branch_id, m.id, g.id, p_date, p_kind,
          case when g.penalty_days > 0 then branch_today(g.branch_id) + g.penalty_days - 1 end, v_take);
end $function$;
revoke all on function public._mb_penalize(public.mb_groups, uuid, date, text) from public, anon, authenticated;

-- Lista de espera: mientras la clase tenga cupo, entra el primero que espera y todavía puede ir ese día
create or replace function public._mb_promote(p_group uuid, p_date date)
 returns integer
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare g mb_groups%rowtype; w mb_waitlist%rowtype; m mb_memberships%rowtype; v_booking uuid; n int := 0;
begin
  select * into g from mb_groups where id = p_group and deleted_at is null for update;
  if not found or g.plan_id is not null or p_date < branch_today(g.branch_id) then return 0; end if;
  for w in select * from mb_waitlist where group_id = g.id and session_date = p_date and status = 'waiting' order by created_at for update loop
    exit when (select count(*) from mb_bookings where group_id = g.id and session_date = p_date and status = 'booked') >= g.capacity;
    select * into m from mb_memberships where id = w.membership_id;
    if mb_state(m, p_date) <> 'active' or _mb_penalized(m.id, branch_today(g.branch_id))
       or exists (select 1 from mb_bookings where group_id = g.id and session_date = p_date and membership_id = m.id and status = 'booked') then
      update mb_waitlist set status = 'expired', updated_at = now() where id = w.id;
      continue;
    end if;
    insert into mb_bookings (branch_id, group_id, session_date, membership_id, created_by)
    values (g.branch_id, g.id, p_date, m.id, w.created_by) returning id into v_booking;
    update mb_waitlist set status = 'booked', booking_id = v_booking, updated_at = now() where id = w.id;
    n := n + 1;
  end loop;
  return n;
end $function$;
revoke all on function public._mb_promote(uuid, date) from public, anon, authenticated;

-- 6. Planes (permiso "Configurar planes y precios")
create or replace function public.mb_plan_save(p_id uuid, p_branch uuid, p_name text, p_kind text, p_period_days integer,
  p_sessions integer, p_price numeric, p_enrollment_fee numeric, p_periods integer, p_requires_group boolean,
  p_trial boolean default false, p_personal boolean default false, p_commission_pct numeric default 0, p_seats integer default 1)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid := p_id; v_name text := nullif(trim(coalesce(p_name, '')), '');
begin
  b := _mb_need(p_branch, 'members.plans');
  if v_name is null then raise exception 'MB_PLAN_NAME'; end if;
  if p_kind not in ('period', 'sessions') then raise exception 'MB_PLAN_KIND'; end if;
  if p_period_days is null or p_period_days < 1 or p_period_days > 366 then raise exception 'MB_PLAN_DAYS'; end if;
  if p_kind = 'sessions' and (p_sessions is null or p_sessions < 1 or p_sessions > 500) then raise exception 'MB_PLAN_SESSIONS'; end if;
  if p_periods is not null and (p_kind <> 'period' or p_periods < 1 or p_periods > 60) then raise exception 'MB_PLAN_PERIODS'; end if;
  if p_price is null or p_price < 0 or coalesce(p_enrollment_fee, 0) < 0 then raise exception 'Precio inválido'; end if;
  -- Prueba, entrenamiento personal y curso con grupo son tipos de plan distintos; la comisión es del entrenamiento personal
  if coalesce(p_personal, false) and p_kind <> 'sessions' then raise exception 'MB_PLAN_PERSONAL'; end if;
  if (coalesce(p_trial, false) and coalesce(p_personal, false))
     or (coalesce(p_requires_group, false) and (coalesce(p_trial, false) or coalesce(p_personal, false))) then
    raise exception 'MB_PLAN_FLAGS';
  end if;
  -- Plan familiar: por período, sin grupo, ni prueba ni entrenamiento personal
  if coalesce(p_seats, 1) < 1 or coalesce(p_seats, 1) > 10
     or (coalesce(p_seats, 1) > 1 and (p_kind <> 'period' or coalesce(p_trial, false) or coalesce(p_personal, false) or coalesce(p_requires_group, false))) then
    raise exception 'MB_PLAN_SEATS';
  end if;
  if coalesce(p_commission_pct, 0) < 0 or coalesce(p_commission_pct, 0) > 100 or (coalesce(p_commission_pct, 0) > 0 and not coalesce(p_personal, false)) then
    raise exception 'MB_PLAN_COMMISSION';
  end if;
  if exists (select 1 from mb_plans where branch_id = b.id and deleted_at is null and lower(trim(name)) = lower(v_name) and id is distinct from p_id) then
    raise exception 'MB_PLAN_EXISTS';
  end if;
  if v_id is null then
    insert into mb_plans (branch_id, name, kind, period_days, sessions, price, enrollment_fee, periods, requires_group, trial, personal, commission_pct, seats)
    values (b.id, left(v_name, 60), p_kind, p_period_days, case when p_kind = 'sessions' then p_sessions end, round(p_price, 2),
            round(coalesce(p_enrollment_fee, 0), 2), p_periods, coalesce(p_requires_group, false), coalesce(p_trial, false),
            coalesce(p_personal, false), round(coalesce(p_commission_pct, 0), 2), coalesce(p_seats, 1))
    returning id into v_id;
  else
    -- El tipo de plan no cambia si ya tiene membresías (cambiaría cómo se cuentan sus sesiones, vencimientos y comisiones)
    if exists (select 1 from mb_memberships where plan_id = v_id)
       and exists (select 1 from mb_plans where id = v_id and (kind <> p_kind or trial <> coalesce(p_trial, false) or personal <> coalesce(p_personal, false)
                                                         or (seats > 1) <> (coalesce(p_seats, 1) > 1))) then
      raise exception 'MB_PLAN_IN_USE';
    end if;
    update mb_plans set name = left(v_name, 60), kind = p_kind, period_days = p_period_days,
           sessions = case when p_kind = 'sessions' then p_sessions end, price = round(p_price, 2),
           enrollment_fee = round(coalesce(p_enrollment_fee, 0), 2), periods = p_periods, requires_group = coalesce(p_requires_group, false),
           trial = coalesce(p_trial, false), personal = coalesce(p_personal, false), commission_pct = round(coalesce(p_commission_pct, 0), 2),
           seats = coalesce(p_seats, 1)
     where id = v_id and branch_id = b.id and deleted_at is null;
    if not found then raise exception 'MB_PLAN_NOT_FOUND'; end if;
  end if;
  return v_id;
end $function$;
revoke all on function public.mb_plan_save(uuid, uuid, text, text, integer, integer, numeric, numeric, integer, boolean, boolean, boolean, numeric, integer) from public, anon;
grant execute on function public.mb_plan_save(uuid, uuid, text, text, integer, integer, numeric, numeric, integer, boolean, boolean, boolean, numeric, integer) to authenticated;

create or replace function public.mb_plan_remove(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare pl mb_plans%rowtype;
begin
  select * into pl from mb_plans where id = p_id and deleted_at is null for update;
  if not found then raise exception 'MB_PLAN_NOT_FOUND'; end if;
  perform _mb_need(pl.branch_id, 'members.plans');
  if exists (select 1 from mb_memberships where plan_id = pl.id and status = 'active' and ends_on >= branch_today(pl.branch_id)) then
    raise exception 'MB_PLAN_IN_USE';
  end if;
  if exists (select 1 from mb_groups where plan_id = pl.id and deleted_at is null) then raise exception 'MB_PLAN_HAS_GROUPS'; end if;
  update mb_plans set deleted_at = now() where id = pl.id;
end $function$;
revoke all on function public.mb_plan_remove(uuid) from public, anon;
grant execute on function public.mb_plan_remove(uuid) to authenticated;

-- 7. Clases y grupos (permiso "Configurar clases y grupos")
create or replace function public.mb_group_save(p_id uuid, p_branch uuid, p_name text, p_plan uuid, p_staff uuid, p_capacity integer,
  p_weekdays smallint[], p_start time, p_end time, p_starts_on date, p_ends_on date,
  p_cancel_hours integer default null, p_penalty_days integer default 0, p_pay_per_class numeric default 0)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid := p_id; v_name text := nullif(trim(coalesce(p_name, '')), ''); v_wd smallint[];
begin
  b := _mb_need(p_branch, 'members.groups');
  if v_name is null then raise exception 'MB_GROUP_NAME'; end if;
  if p_plan is not null and not exists (select 1 from mb_plans where id = p_plan and branch_id = b.id and deleted_at is null) then raise exception 'MB_PLAN_NOT_FOUND'; end if;
  if p_staff is not null and not exists (select 1 from memberships m where m.user_id = p_staff and m.is_active and m.deleted_at is null
                                            and m.org_id = b.org_id and (m.branch_id = b.id or m.branch_id is null)) then
    raise exception 'MB_STAFF';
  end if;
  if p_capacity is null or p_capacity < 1 or p_capacity > 500 then raise exception 'MB_GROUP_CAPACITY'; end if;
  v_wd := array(select distinct d from unnest(coalesce(p_weekdays, '{}')) d order by d);
  if coalesce(array_length(v_wd, 1), 0) = 0 or not (v_wd <@ array[1,2,3,4,5,6,7]::smallint[]) then raise exception 'MB_GROUP_DAYS'; end if;
  if p_start is null or p_end is null or p_end <= p_start then raise exception 'MB_GROUP_TIME'; end if;
  if p_starts_on is null or (p_ends_on is not null and p_ends_on < p_starts_on) then raise exception 'MB_GROUP_DATES'; end if;
  -- La penalidad por cancelar tarde o no venir es de las clases abiertas que se reservan
  if (p_cancel_hours is not null and (p_plan is not null or p_cancel_hours < 1 or p_cancel_hours > 72))
     or coalesce(p_penalty_days, 0) < 0 or coalesce(p_penalty_days, 0) > 30 or (coalesce(p_penalty_days, 0) > 0 and p_cancel_hours is null) then
    raise exception 'MB_GROUP_PENALTY';
  end if;
  if coalesce(p_pay_per_class, 0) < 0 then raise exception 'Precio inválido'; end if;
  if exists (select 1 from mb_groups where branch_id = b.id and deleted_at is null and lower(trim(name)) = lower(v_name) and id is distinct from p_id) then
    raise exception 'MB_GROUP_EXISTS';
  end if;
  if v_id is null then
    insert into mb_groups (branch_id, name, plan_id, staff_id, capacity, weekdays, start_time, end_time, starts_on, ends_on,
                           cancel_hours, penalty_days, pay_per_class)
    values (b.id, left(v_name, 60), p_plan, p_staff, p_capacity, v_wd, p_start, p_end, p_starts_on, p_ends_on,
            p_cancel_hours, coalesce(p_penalty_days, 0), round(coalesce(p_pay_per_class, 0), 2))
    returning id into v_id;
  else
    -- El cupo no baja de los inscritos que ya tiene
    if p_capacity < _mb_group_enrolled(v_id, branch_today(b.id)) then raise exception 'MB_GROUP_CAPACITY'; end if;
    update mb_groups set name = left(v_name, 60), plan_id = p_plan, staff_id = p_staff, capacity = p_capacity, weekdays = v_wd,
           start_time = p_start, end_time = p_end, starts_on = p_starts_on, ends_on = p_ends_on,
           cancel_hours = p_cancel_hours, penalty_days = coalesce(p_penalty_days, 0), pay_per_class = round(coalesce(p_pay_per_class, 0), 2)
     where id = v_id and branch_id = b.id and deleted_at is null;
    if not found then raise exception 'MB_GROUP_NOT_FOUND'; end if;
    -- Con más cupo, entran los que esperaban
    perform _mb_promote(v_id, w.session_date)
       from (select distinct session_date from mb_waitlist where group_id = v_id and status = 'waiting' and session_date >= branch_today(b.id)) w;
  end if;
  return v_id;
end $function$;
revoke all on function public.mb_group_save(uuid, uuid, text, uuid, uuid, integer, smallint[], time, time, date, date, integer, integer, numeric) from public, anon;
grant execute on function public.mb_group_save(uuid, uuid, text, uuid, uuid, integer, smallint[], time, time, date, date, integer, integer, numeric) to authenticated;

create or replace function public.mb_group_remove(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare g mb_groups%rowtype;
begin
  select * into g from mb_groups where id = p_id and deleted_at is null for update;
  if not found then raise exception 'MB_GROUP_NOT_FOUND'; end if;
  perform _mb_need(g.branch_id, 'members.groups');
  if _mb_group_enrolled(g.id, branch_today(g.branch_id)) > 0 then raise exception 'MB_GROUP_IN_USE'; end if;
  update mb_bookings set status = 'cancelled' where group_id = g.id and status = 'booked' and session_date >= branch_today(g.branch_id);
  update mb_waitlist set status = 'expired', updated_at = now() where group_id = g.id and status = 'waiting';
  update mb_groups set deleted_at = now() where id = g.id;
end $function$;
revoke all on function public.mb_group_remove(uuid) from public, anon;
grant execute on function public.mb_group_remove(uuid) to authenticated;

-- 8. Vender una membresía o inscribir en un curso (permiso "Vender membresías"; la clase de prueba, "Dar clase de prueba").
--    p_price: precio por período; distinto al del plan pide "Cambiar el precio". p_agreement: convenio de empresa, que
--    aplica su descuento. p_customer: un cliente ya registrado; si no, se busca por su cédula, luego por su teléfono, y si
--    no está se registra. La primera cuota (con la matrícula) queda para cobrar en caja.
create or replace function public.mb_sell(p_branch uuid, p_plan uuid, p_group uuid, p_starts date, p_name text, p_phone text,
  p_doc text, p_customer uuid default null, p_price numeric default null, p_trainer uuid default null,
  p_agreement uuid default null, p_birth date default null)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; pl mb_plans%rowtype; g mb_groups%rowtype; a mb_agreements%rowtype; v_today date; v_cust uuid; v_base numeric;
        v_price numeric; m mb_memberships%rowtype; v_to date;
begin
  b := _mb_branch(p_branch);
  select * into pl from mb_plans where id = p_plan and branch_id = b.id and deleted_at is null;
  if not found then raise exception 'MB_PLAN_NOT_FOUND'; end if;
  -- La clase de prueba se da con su propio permiso; lo demás se vende con "Vender membresías"
  if not has_perm(case when pl.trial then 'members.trial' else 'members.sell' end, b.id) then raise exception 'PERM_DENIED'; end if;
  -- El paquete personal va con su entrenador; los demás planes no llevan entrenador
  if pl.personal then
    if p_trainer is null or not _mb_trainer_ok(b.id, p_trainer) then raise exception 'MB_TRAINER'; end if;
  elsif p_trainer is not null then
    raise exception 'MB_TRAINER';
  end if;
  v_today := branch_today(b.id);
  if p_starts is null or p_starts < v_today or p_starts > v_today + 90 then raise exception 'MB_START'; end if;
  if p_group is not null then
    select * into g from mb_groups where id = p_group and branch_id = b.id and deleted_at is null for update;
    if not found then raise exception 'MB_GROUP_NOT_FOUND'; end if;
    if g.plan_id is distinct from pl.id then raise exception 'MB_GROUP_PLAN'; end if;
    if g.ends_on is not null and g.ends_on < p_starts then raise exception 'MB_GROUP_DATES'; end if;
    if _mb_group_enrolled(g.id, v_today) >= g.capacity then raise exception 'MB_FULL'; end if;
  elsif pl.requires_group then
    raise exception 'MB_GROUP_REQUIRED';
  end if;
  -- Precio: el del plan, con el descuento del convenio de empresa si lo hay
  v_base := pl.price;
  if p_agreement is not null then
    if pl.trial then raise exception 'MB_AGREEMENT'; end if;
    select * into a from mb_agreements where id = p_agreement and branch_id = b.id and deleted_at is null;
    if not found then raise exception 'MB_AGREEMENT'; end if;
    v_base := round(pl.price * (1 - a.discount_pct / 100), 2);
  end if;
  v_price := round(coalesce(p_price, v_base), 2);
  if v_price < 0 then raise exception 'Precio inválido'; end if;
  if v_price <> v_base and not has_perm('members.price', b.id) then raise exception 'PERM_DENIED'; end if;
  v_cust := _mb_customer(b, p_customer, p_name, p_phone, p_doc);
  if exists (select 1 from mb_memberships x where x.customer_id = v_cust and x.plan_id = pl.id and x.status = 'active' and x.ends_on >= v_today) then
    raise exception 'MB_DUPLICATE';
  end if;
  -- La prueba es para quien todavía no fue socio ni alumno de la empresa, y una sola vez
  if pl.trial and exists (select 1 from mb_memberships x where x.customer_id = v_cust and x.company_id = b.company_id) then
    raise exception 'MB_TRIAL_USED';
  end if;
  perform _mb_birth(b, v_cust, p_birth);
  v_to := p_starts + pl.period_days - 1;
  insert into mb_memberships (branch_id, customer_id, plan_id, group_id, trainer_id, agreement_id, starts_on, ends_on, sessions_left, price, periods_issued)
  values (b.id, v_cust, pl.id, p_group, p_trainer, a.id, p_starts, v_to, pl.sessions, v_price, 1)
  returning * into m;
  perform _mb_issue(m, p_starts, v_to, pl.enrollment_fee);
  return m.id;
end $function$;
revoke all on function public.mb_sell(uuid, uuid, uuid, date, text, text, text, uuid, numeric, uuid, uuid, date) from public, anon;
grant execute on function public.mb_sell(uuid, uuid, uuid, date, text, text, text, uuid, numeric, uuid, uuid, date) to authenticated;

-- Plan familiar (permiso "Agregar beneficiarios"): el titular suma beneficiarios hasta los cupos del plan. Entran con la
-- vigencia del titular y solo si el titular está al día; no pagan cuotas propias.
create or replace function public.mb_family_add(p_membership uuid, p_name text, p_phone text, p_doc text, p_birth date default null)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; pl mb_plans%rowtype; b branches%rowtype; v_cust uuid; v_id uuid;
begin
  m := _mb_membership(p_membership, 'members.family');
  select * into pl from mb_plans where id = m.plan_id;
  if pl.seats < 2 or m.parent_id is not null then raise exception 'MB_NOT_FAMILY'; end if;
  if m.status <> 'active' or mb_state(m, branch_today(m.branch_id)) in ('expired', 'cancelled') then raise exception '%', _mb_state_error(mb_state(m, branch_today(m.branch_id))); end if;
  if 1 + (select count(*) from mb_memberships where parent_id = m.id and status = 'active') >= pl.seats then raise exception 'MB_FAMILY_FULL'; end if;
  select * into b from branches where id = m.branch_id;
  v_cust := _mb_customer(b, null, p_name, p_phone, p_doc);
  if v_cust = m.customer_id or exists (select 1 from mb_memberships where parent_id = m.id and customer_id = v_cust and status = 'active') then
    raise exception 'MB_DUPLICATE';
  end if;
  perform _mb_birth(b, v_cust, p_birth);
  insert into mb_memberships (branch_id, customer_id, plan_id, parent_id, starts_on, ends_on, price, periods_issued, frozen_from, frozen_until, freeze_note)
  values (m.branch_id, v_cust, m.plan_id, m.id, m.starts_on, m.ends_on, 0, 0, m.frozen_from, m.frozen_until, m.freeze_note)
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.mb_family_add(uuid, text, text, text, date) from public, anon;
grant execute on function public.mb_family_add(uuid, text, text, text, date) to authenticated;

-- Quitar un beneficiario del plan familiar (libera su cupo)
create or replace function public.mb_family_remove(p_membership uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype;
begin
  m := _mb_membership(p_membership, 'members.family');
  if m.parent_id is null then raise exception 'MB_NOT_FAMILY'; end if;
  if m.status = 'cancelled' then raise exception 'MB_CANCELLED'; end if;
  update mb_memberships set status = 'cancelled', cancelled_at = now(), cancelled_by = auth.uid() where id = m.id;
  update mb_bookings set status = 'cancelled' where membership_id = m.id and status = 'booked' and session_date >= branch_today(m.branch_id);
  update mb_waitlist set status = 'left', updated_at = now() where membership_id = m.id and status = 'waiting';
end $function$;
revoke all on function public.mb_family_remove(uuid) from public, anon;
grant execute on function public.mb_family_remove(uuid) to authenticated;

-- Convenios de empresa (permiso "Configurar convenios de empresa")
create or replace function public.mb_agreement_save(p_id uuid, p_branch uuid, p_name text, p_discount numeric)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid := p_id; v_name text := nullif(trim(coalesce(p_name, '')), '');
begin
  b := _mb_need(p_branch, 'members.agreements');
  if v_name is null then raise exception 'MB_AGREEMENT_NAME'; end if;
  if p_discount is null or p_discount <= 0 or p_discount > 90 then raise exception 'MB_AGREEMENT_DISCOUNT'; end if;
  if exists (select 1 from mb_agreements where branch_id = b.id and deleted_at is null and lower(trim(name)) = lower(v_name) and id is distinct from p_id) then
    raise exception 'MB_AGREEMENT_EXISTS';
  end if;
  if v_id is null then
    insert into mb_agreements (branch_id, name, discount_pct) values (b.id, left(v_name, 80), round(p_discount, 2)) returning id into v_id;
  else
    update mb_agreements set name = left(v_name, 80), discount_pct = round(p_discount, 2) where id = v_id and branch_id = b.id and deleted_at is null;
    if not found then raise exception 'MB_AGREEMENT'; end if;
  end if;
  return v_id;
end $function$;
revoke all on function public.mb_agreement_save(uuid, uuid, text, numeric) from public, anon;
grant execute on function public.mb_agreement_save(uuid, uuid, text, numeric) to authenticated;

create or replace function public.mb_agreement_remove(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare a mb_agreements%rowtype;
begin
  select * into a from mb_agreements where id = p_id and deleted_at is null for update;
  if not found then raise exception 'MB_AGREEMENT'; end if;
  perform _mb_need(a.branch_id, 'members.agreements');
  update mb_agreements set deleted_at = now() where id = a.id;   -- las membresías vendidas conservan su precio
end $function$;
revoke all on function public.mb_agreement_remove(uuid) from public, anon;
grant execute on function public.mb_agreement_remove(uuid) to authenticated;

-- Cambio de plan (permiso "Cambiar de plan"): el nuevo plan corre desde hoy hasta el mismo vencimiento. Se acredita lo que
-- quedaba del plan anterior y se cobra lo del nuevo por esos días: si da más, la diferencia queda como cuota para cobrar en
-- caja; si da menos, se suman días al vencimiento. Solo entre planes por período (no cursos, prueba, personal ni familiar).
create or replace function public.mb_change_plan(p_membership uuid, p_plan uuid)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; old_pl mb_plans%rowtype; pl mb_plans%rowtype; v_today date; v_days int; v_credit numeric; v_charge numeric;
        v_diff numeric; v_add int := 0; v_order uuid; x mb_memberships%rowtype; v_price numeric;
begin
  m := _mb_membership(p_membership, 'members.change_plan');
  v_today := branch_today(m.branch_id);
  select * into old_pl from mb_plans where id = m.plan_id;
  select * into pl from mb_plans where id = p_plan and branch_id = m.branch_id and deleted_at is null;
  if not found then raise exception 'MB_PLAN_NOT_FOUND'; end if;
  if pl.id = old_pl.id then raise exception 'MB_CHANGE_PLAN'; end if;
  if m.parent_id is not null or m.group_id is not null
     or old_pl.kind <> 'period' or pl.kind <> 'period'
     or old_pl.trial or pl.trial or old_pl.periods is not null or pl.periods is not null or pl.requires_group
     or old_pl.seats > 1 or pl.seats > 1 then
    raise exception 'MB_CHANGE_PLAN';
  end if;
  if mb_state(m, v_today) not in ('active', 'pending') then raise exception '%', _mb_state_error(mb_state(m, v_today)); end if;
  if mb_debt(m.id) > 0.004 then raise exception 'MB_DEBT'; end if;
  -- El convenio de empresa sigue dando su descuento en el nuevo plan
  v_price := round(pl.price * (1 - coalesce((select discount_pct from mb_agreements where id = m.agreement_id), 0) / 100), 2);
  v_days := m.ends_on - greatest(v_today, m.starts_on) + 1;
  v_credit := round(m.price * v_days / old_pl.period_days, 2);
  v_charge := round(v_price * v_days / pl.period_days, 2);
  v_diff := v_charge - v_credit;
  update mb_memberships set plan_id = pl.id, price = v_price where id = m.id returning * into m;
  if v_diff > 0.004 then
    x := m; x.price := v_diff;
    v_order := _mb_issue(x, greatest(v_today, m.starts_on), m.ends_on, 0, left('Cambio de plan · ' || pl.name, 60));
  elsif v_diff < -0.004 and v_price > 0 then
    -- El saldo a favor se convierte en días del nuevo plan
    v_add := floor(-v_diff / (v_price / pl.period_days));
    update mb_memberships set ends_on = ends_on + v_add where id = m.id;
  end if;
  insert into mb_plan_changes (branch_id, membership_id, from_plan, to_plan, days_left, credit, charge, days_added, order_id)
  values (m.branch_id, m.id, old_pl.id, pl.id, v_days, v_credit, v_charge, v_add, v_order);
  return jsonb_build_object('days_left', v_days, 'credit', v_credit, 'charge', v_charge, 'difference', greatest(v_diff, 0), 'days_added', v_add);
end $function$;
revoke all on function public.mb_change_plan(uuid, uuid) from public, anon;
grant execute on function public.mb_change_plan(uuid, uuid) to authenticated;

-- Cambiar el entrenador de un paquete personal (permiso aparte): las sesiones que quedan las da el nuevo
create or replace function public.mb_trainer_set(p_membership uuid, p_trainer uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype;
begin
  m := _mb_membership(p_membership, 'members.trainer');
  if not (select personal from mb_plans where id = m.plan_id) then raise exception 'MB_NOT_PERSONAL'; end if;
  if m.status <> 'active' then raise exception 'MB_CANCELLED'; end if;
  if p_trainer is null or not _mb_trainer_ok(m.branch_id, p_trainer) then raise exception 'MB_TRAINER'; end if;
  update mb_memberships set trainer_id = p_trainer where id = m.id;
end $function$;
revoke all on function public.mb_trainer_set(uuid, uuid) from public, anon;
grant execute on function public.mb_trainer_set(uuid, uuid) to authenticated;

-- Renovar una membresía: el siguiente período (o un paquete nuevo de sesiones) y su cuota
create or replace function public.mb_renew(p_membership uuid)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype;
begin
  m := _mb_membership(p_membership, 'members.renew');
  return _mb_next_period(m.id);
end $function$;
revoke all on function public.mb_renew(uuid) from public, anon;
grant execute on function public.mb_renew(uuid) to authenticated;

-- Emitir las mensualidades: el siguiente período de cada membresía por período que vence antes de p_until
create or replace function public.mb_issue_dues(p_branch uuid, p_until date)
 returns integer
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_today date; r record; n int := 0;
begin
  b := _mb_need(p_branch, 'members.dues');
  v_today := branch_today(b.id);
  if p_until is null or p_until < v_today or p_until > v_today + 31 then raise exception 'MB_DUES_DATE'; end if;
  for r in select m.id from mb_memberships m join mb_plans pl on pl.id = m.plan_id
            where m.branch_id = b.id and m.status = 'active' and pl.kind = 'period' and not pl.trial and m.parent_id is null
              and m.ends_on < p_until and m.ends_on >= v_today - 31
              and (pl.periods is null or m.periods_issued < pl.periods)
            order by m.ends_on loop
    -- Puede hacer falta más de un período para llegar a la fecha (p. ej., un plan semanal)
    loop
      perform _mb_next_period(r.id);
      n := n + 1;
      exit when (select m.ends_on >= p_until or (pl.periods is not null and m.periods_issued >= pl.periods)
                   from mb_memberships m join mb_plans pl on pl.id = m.plan_id where m.id = r.id);
    end loop;
  end loop;
  return n;
end $function$;
revoke all on function public.mb_issue_dues(uuid, date) from public, anon;
grant execute on function public.mb_issue_dues(uuid, date) to authenticated;

-- Congelar: no deja pasar mientras dura y corre el vencimiento esos días (permiso aparte)
create or replace function public.mb_freeze(p_membership uuid, p_until date, p_note text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; v_today date; v_from date; r record;
begin
  m := _mb_membership(p_membership, 'members.freeze');
  if m.parent_id is not null then raise exception 'MB_FAMILY_MEMBER'; end if;
  v_today := branch_today(m.branch_id);
  if mb_state(m, v_today) not in ('active', 'pending') then raise exception '%', _mb_state_error(mb_state(m, v_today)); end if;
  if m.frozen_until is not null and m.frozen_until >= v_today then raise exception 'MB_FROZEN'; end if;
  v_from := greatest(v_today, m.starts_on);
  if p_until is null or p_until < v_from or p_until - v_from > 120 then raise exception 'MB_FREEZE_DATES'; end if;
  update mb_memberships set frozen_from = v_from, frozen_until = p_until, ends_on = ends_on + (p_until - v_from + 1),
         freeze_note = nullif(left(trim(coalesce(p_note, '')), 200), '')
   where id = m.id;
  perform _mb_family_sync(m.id);
  -- Las reservas de esos días se liberan (entra el primero de la lista de espera) y sale de las listas de espera de esos días
  update mb_waitlist set status = 'expired', updated_at = now()
   where membership_id = m.id and status = 'waiting' and session_date between v_from and p_until;
  for r in update mb_bookings set status = 'cancelled' where membership_id = m.id and status = 'booked' and session_date between v_from and p_until
           returning group_id, session_date loop
    perform _mb_promote(r.group_id, r.session_date);
  end loop;
end $function$;
revoke all on function public.mb_freeze(uuid, date, text) from public, anon;
grant execute on function public.mb_freeze(uuid, date, text) to authenticated;

-- Descongelar antes de tiempo: devuelve al vencimiento los días que no se usaron
create or replace function public.mb_unfreeze(p_membership uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; v_today date;
begin
  m := _mb_membership(p_membership, 'members.freeze');
  if m.parent_id is not null then raise exception 'MB_FAMILY_MEMBER'; end if;
  v_today := branch_today(m.branch_id);
  if m.frozen_until is null or m.frozen_until < v_today then raise exception 'MB_NOT_FROZEN'; end if;
  if m.frozen_from >= v_today then
    update mb_memberships set ends_on = ends_on - (frozen_until - frozen_from + 1), frozen_from = null, frozen_until = null, freeze_note = null where id = m.id;
  else
    update mb_memberships set ends_on = ends_on - (frozen_until - v_today + 1), frozen_until = v_today - 1 where id = m.id;
  end if;
  perform _mb_family_sync(m.id);
end $function$;
revoke all on function public.mb_unfreeze(uuid) from public, anon;
grant execute on function public.mb_unfreeze(uuid) to authenticated;

-- Dar de baja: no deja pasar ni reservar; lo ya emitido queda como deuda
create or replace function public.mb_cancel(p_membership uuid, p_reason text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; r record;
begin
  m := _mb_membership(p_membership, 'members.cancel');
  if m.status = 'cancelled' then raise exception 'MB_CANCELLED'; end if;
  -- Con el titular de un plan familiar se dan de baja sus beneficiarios
  update mb_memberships set status = 'cancelled', cancelled_at = now(), cancelled_by = auth.uid(),
         cancel_reason = nullif(left(trim(coalesce(p_reason, '')), 200), '')
   where (id = m.id or parent_id = m.id) and status = 'active';
  update mb_waitlist set status = 'left', updated_at = now()
   where membership_id in (select id from mb_memberships where id = m.id or parent_id = m.id) and status = 'waiting';
  for r in update mb_bookings set status = 'cancelled'
            where membership_id in (select id from mb_memberships where id = m.id or parent_id = m.id)
              and status = 'booked' and session_date >= branch_today(m.branch_id)
           returning group_id, session_date loop
    perform _mb_promote(r.group_id, r.session_date);
  end loop;
end $function$;
revoke all on function public.mb_cancel(uuid, text) from public, anon;
grant execute on function public.mb_cancel(uuid, text) to authenticated;

-- 9. Control de ingreso: una entrada por día; descuenta una sesión en los paquetes.
--    Solo pasa con la membresía vigente (no vencida, congelada, sin sesiones ni de baja) y sin cuotas impagas.
--    Devuelve null si puede pasar y, si no, el motivo.
create or replace function public._mb_entry_block(m public.mb_memberships)
 returns text
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select case when mb_state(m, branch_today(m.branch_id)) <> 'active' then _mb_state_error(mb_state(m, branch_today(m.branch_id)))
              when mb_debt(m.id) > 0.004 then 'MB_DEBT'
              -- La sucursal puede pedir el consentimiento firmado para entrar
              when coalesce((select s.consent_required from mb_settings s where s.branch_id = m.branch_id), false)
                   and not exists (select 1 from mb_consents k where k.customer_id = m.customer_id and k.company_id = m.company_id) then 'MB_CONSENT' end;
$function$;
revoke all on function public._mb_entry_block(public.mb_memberships) from public, anon, authenticated;

create or replace function public._mb_enter(p_id uuid)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; v_today date;
begin
  select * into m from mb_memberships where id = p_id for update;
  v_today := branch_today(m.branch_id);
  insert into mb_checkins (branch_id, membership_id, customer_id, checked_in_on) values (m.branch_id, m.id, m.customer_id, v_today);
  -- En el entrenamiento personal la sesión la descuenta el entrenador al registrarla, no la entrada
  if m.sessions_left is not null and not (select personal from mb_plans where id = m.plan_id) then
    update mb_memberships set sessions_left = sessions_left - 1 where id = m.id returning * into m;
  end if;
  return jsonb_build_object('name', (select name from customers where id = m.customer_id),
                            'plan', (select name from mb_plans where id = m.plan_id),
                            'ends_on', m.ends_on, 'sessions_left', m.sessions_left);
end $function$;
revoke all on function public._mb_enter(uuid) from public, anon, authenticated;

create or replace function public.mb_checkin(p_membership uuid)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; v_block text;
begin
  m := _mb_membership(p_membership, 'members.checkin');
  v_block := _mb_entry_block(m);
  if v_block is not null then raise exception '%', v_block; end if;
  if exists (select 1 from mb_checkins where membership_id = m.id and checked_in_on = branch_today(m.branch_id)) then raise exception 'MB_ALREADY_IN'; end if;
  return _mb_enter(m.id);
end $function$;
revoke all on function public.mb_checkin(uuid) from public, anon;
grant execute on function public.mb_checkin(uuid) to authenticated;

-- Pantalla de ingreso por cédula (permiso "Pantalla de ingreso por cédula"): el cliente escribe su número en el
-- equipo de la entrada. Pasa solo si está registrado y tiene un plan activo y pagado; si ya entró hoy, vuelve a pasar
-- sin descontar otra sesión. A quien no pasa no se le muestra ningún dato del cliente, solo el motivo.
create or replace function public.mb_kiosk(p_branch uuid, p_doc text)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_doc text := _mb_doc(p_doc); v_cust uuid; m mb_memberships%rowtype; v_block text; v_first text; r jsonb;
begin
  b := _mb_need(p_branch, 'members.kiosk');
  if v_doc is null or length(v_doc) not between 4 and 20 then return jsonb_build_object('ok', false, 'reason', 'MB_DOC'); end if;
  -- El código del carnet (lo lee el lector de QR o se escribe) o la cédula
  select customer_id into v_cust from mb_people where card_code = v_doc and company_id = b.company_id;
  if v_cust is null then
    select id into v_cust from customers where company_id = b.company_id and deleted_at is null and not is_walk_in and _mb_doc(tax_id) = v_doc
     order by created_at limit 1;
  end if;
  if v_cust is null then return jsonb_build_object('ok', false, 'reason', 'MB_KIOSK_UNKNOWN'); end if;
  -- La membresía de esta sucursal que deja pasar; si ninguna, la más reciente para decir el motivo
  select * into m from mb_memberships x where x.customer_id = v_cust and x.branch_id = b.id and _mb_entry_block(x) is null
   order by (select p.personal from mb_plans p where p.id = x.plan_id), x.ends_on desc limit 1 for update;
  if not found then
    select * into m from mb_memberships x where x.customer_id = v_cust and x.branch_id = b.id order by x.status = 'active' desc, x.ends_on desc limit 1;
    if not found then return jsonb_build_object('ok', false, 'reason', 'MB_KIOSK_NO_PLAN'); end if;
    v_block := _mb_entry_block(m);
    return jsonb_build_object('ok', false, 'reason', case when v_block in ('MB_CANCELLED', 'MB_NOT_STARTED') then 'MB_KIOSK_NO_PLAN' else v_block end);
  end if;
  v_first := split_part(trim((select name from customers where id = v_cust)), ' ', 1);
  if exists (select 1 from mb_checkins where membership_id = m.id and checked_in_on = branch_today(b.id)) then
    return jsonb_build_object('ok', true, 'again', true, 'first_name', v_first, 'plan', (select name from mb_plans where id = m.plan_id),
                              'ends_on', m.ends_on, 'sessions_left', m.sessions_left);
  end if;
  r := _mb_enter(m.id);
  return jsonb_build_object('ok', true, 'again', false, 'first_name', v_first, 'plan', r->>'plan', 'ends_on', r->'ends_on', 'sessions_left', r->'sessions_left');
end $function$;
revoke all on function public.mb_kiosk(uuid, text) from public, anon;
grant execute on function public.mb_kiosk(uuid, text) to authenticated;

-- 10. Reservar una clase abierta (gimnasio): el día que se dicta, sin pasar el cupo
create or replace function public.mb_book(p_group uuid, p_date date, p_membership uuid)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare g mb_groups%rowtype; m mb_memberships%rowtype; v_today date; v_state text; v_id uuid;
begin
  select * into g from mb_groups where id = p_group and deleted_at is null for update;
  if not found then raise exception 'MB_GROUP_NOT_FOUND'; end if;
  perform _mb_need(g.branch_id, 'members.book');
  if g.plan_id is not null then raise exception 'MB_GROUP_COURSE'; end if;
  v_today := branch_today(g.branch_id);
  if p_date is null or p_date < v_today or p_date > v_today + 30 or not _mb_group_meets(g, p_date) then raise exception 'MB_NO_CLASS'; end if;
  select * into m from mb_memberships where id = p_membership and branch_id = g.branch_id;
  if not found then raise exception 'MB_NOT_FOUND'; end if;
  v_state := mb_state(m, p_date);
  if v_state <> 'active' then raise exception '%', _mb_state_error(v_state); end if;
  if _mb_penalized(m.id, v_today) then raise exception 'MB_PENALTY'; end if;
  if exists (select 1 from mb_bookings where group_id = g.id and session_date = p_date and membership_id = m.id and status = 'booked') then
    raise exception 'MB_ALREADY_BOOKED';
  end if;
  if (select count(*) from mb_bookings where group_id = g.id and session_date = p_date and status = 'booked') >= g.capacity then raise exception 'MB_FULL'; end if;
  insert into mb_bookings (branch_id, group_id, session_date, membership_id) values (g.branch_id, g.id, p_date, m.id) returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.mb_book(uuid, date, uuid) from public, anon;
grant execute on function public.mb_book(uuid, date, uuid) to authenticated;

create or replace function public.mb_book_cancel(p_booking uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare k mb_bookings%rowtype; g mb_groups%rowtype; v_late boolean := false;
begin
  select * into k from mb_bookings where id = p_booking and status = 'booked' for update;
  if not found then raise exception 'MB_BOOKING_NOT_FOUND'; end if;
  perform _mb_need(k.branch_id, 'members.book');
  if k.session_date < branch_today(k.branch_id) then raise exception 'MB_NO_CLASS'; end if;
  select * into g from mb_groups where id = k.group_id;
  -- Cancelar después del plazo de la clase deja la penalidad (perdonarla es un permiso aparte)
  if g.cancel_hours is not null then
    v_late := now() > ((k.session_date + g.start_time) at time zone (select timezone from branches where id = k.branch_id))
                      - make_interval(hours => g.cancel_hours);
  end if;
  update mb_bookings set status = 'cancelled' where id = k.id;
  if v_late then perform _mb_penalize(g, k.membership_id, k.session_date, 'late_cancel'); end if;
  perform _mb_promote(k.group_id, k.session_date);
end $function$;
revoke all on function public.mb_book_cancel(uuid) from public, anon;
grant execute on function public.mb_book_cancel(uuid) to authenticated;

-- Lista de espera (permiso "Anotar en lista de espera"): solo con la clase llena; al liberarse un cupo entra el primero
create or replace function public.mb_waitlist_join(p_group uuid, p_date date, p_membership uuid)
 returns integer
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare g mb_groups%rowtype; m mb_memberships%rowtype; v_today date; v_state text;
begin
  select * into g from mb_groups where id = p_group and deleted_at is null for update;
  if not found then raise exception 'MB_GROUP_NOT_FOUND'; end if;
  perform _mb_need(g.branch_id, 'members.waitlist');
  if g.plan_id is not null then raise exception 'MB_GROUP_COURSE'; end if;
  v_today := branch_today(g.branch_id);
  if p_date is null or p_date < v_today or p_date > v_today + 30 or not _mb_group_meets(g, p_date) then raise exception 'MB_NO_CLASS'; end if;
  select * into m from mb_memberships where id = p_membership and branch_id = g.branch_id;
  if not found then raise exception 'MB_NOT_FOUND'; end if;
  v_state := mb_state(m, p_date);
  if v_state <> 'active' then raise exception '%', _mb_state_error(v_state); end if;
  if _mb_penalized(m.id, v_today) then raise exception 'MB_PENALTY'; end if;
  if exists (select 1 from mb_bookings where group_id = g.id and session_date = p_date and membership_id = m.id and status = 'booked') then
    raise exception 'MB_ALREADY_BOOKED';
  end if;
  if exists (select 1 from mb_waitlist where group_id = g.id and session_date = p_date and membership_id = m.id and status = 'waiting') then
    raise exception 'MB_ALREADY_WAITING';
  end if;
  if (select count(*) from mb_bookings where group_id = g.id and session_date = p_date and status = 'booked') < g.capacity then
    raise exception 'MB_NOT_FULL';
  end if;
  insert into mb_waitlist (branch_id, group_id, session_date, membership_id) values (g.branch_id, g.id, p_date, m.id);
  return (select count(*) from mb_waitlist where group_id = g.id and session_date = p_date and status = 'waiting');
end $function$;
revoke all on function public.mb_waitlist_join(uuid, date, uuid) from public, anon;
grant execute on function public.mb_waitlist_join(uuid, date, uuid) to authenticated;

create or replace function public.mb_waitlist_leave(p_entry uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare w mb_waitlist%rowtype;
begin
  select * into w from mb_waitlist where id = p_entry and status = 'waiting' for update;
  if not found then raise exception 'MB_WAITLIST_NOT_FOUND'; end if;
  perform _mb_need(w.branch_id, 'members.waitlist');
  update mb_waitlist set status = 'left', updated_at = now() where id = w.id;
end $function$;
revoke all on function public.mb_waitlist_leave(uuid) from public, anon;
grant execute on function public.mb_waitlist_leave(uuid) to authenticated;

-- 11. Lista de una clase: en un grupo de curso, sus inscritos; en una clase abierta, quienes reservaron ese día
create or replace function public.mb_roster(p_group uuid, p_date date)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare g mb_groups%rowtype;
begin
  select * into g from mb_groups where id = p_group and deleted_at is null;
  if not found then raise exception 'MB_GROUP_NOT_FOUND'; end if;
  perform _mb_branch(g.branch_id);
  if not _mb_see(g.branch_id) then raise exception 'PERM_DENIED'; end if;
  -- Al final, en una clase abierta, los que están en lista de espera por orden (waitlist_id; no toman asistencia)
  return coalesce((select jsonb_agg(jsonb_build_object(
           'membership_id', m.id, 'name', c.name, 'phone', c.phone, 'state', mb_state(m, p_date),
           'booking_id', k.id,
           'present', (select a.present from mb_attendance a where a.group_id = g.id and a.session_date = p_date and a.membership_id = m.id))
         order by c.name)
    from mb_memberships m join customers c on c.id = m.customer_id
    left join mb_bookings k on k.group_id = g.id and k.session_date = p_date and k.membership_id = m.id and k.status = 'booked'
   where (g.plan_id is not null and m.group_id = g.id and m.status = 'active' and m.starts_on <= p_date and m.ends_on >= p_date)
      or (g.plan_id is null and k.id is not null)), '[]'::jsonb)
      || coalesce((select jsonb_agg(jsonb_build_object('membership_id', m.id, 'name', c.name, 'phone', c.phone, 'state', mb_state(m, p_date),
                                     'waitlist_id', w.id, 'position', w.pos) order by w.pos)
                     from (select x.*, row_number() over (order by x.created_at) pos from mb_waitlist x
                            where x.group_id = g.id and x.session_date = p_date and x.status = 'waiting') w
                     join mb_memberships m on m.id = w.membership_id join customers c on c.id = m.customer_id), '[]'::jsonb);
end $function$;
revoke all on function public.mb_roster(uuid, date) from public, anon;
grant execute on function public.mb_roster(uuid, date) to authenticated;

-- Tomar asistencia de una clase (hoy o hasta 7 días atrás); el instructor o docente, solo en sus grupos.
-- p_marks: [{membership_id, present}]
create or replace function public.mb_attendance_save(p_group uuid, p_date date, p_marks jsonb)
 returns integer
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare g mb_groups%rowtype; v_today date; x jsonb; v_m uuid; n int := 0;
begin
  select * into g from mb_groups where id = p_group and deleted_at is null;
  if not found then raise exception 'MB_GROUP_NOT_FOUND'; end if;
  perform _mb_need(g.branch_id, 'members.attendance');
  if not _mb_own_group(g) then raise exception 'MB_GROUP_NOT_YOURS'; end if;
  v_today := branch_today(g.branch_id);
  if p_date is null or p_date > v_today or p_date < v_today - 7 or not _mb_group_meets(g, p_date) then raise exception 'MB_NO_CLASS'; end if;
  if jsonb_typeof(p_marks) <> 'array' then raise exception 'err.invalidData'; end if;
  for x in select * from jsonb_array_elements(p_marks) loop
    v_m := (x->>'membership_id')::uuid;
    if not exists (select 1 from mb_memberships m
                    where m.id = v_m and m.branch_id = g.branch_id
                      and ((g.plan_id is not null and m.group_id = g.id)
                        or (g.plan_id is null and exists (select 1 from mb_bookings k where k.group_id = g.id and k.session_date = p_date
                                                            and k.membership_id = m.id and k.status = 'booked')))) then
      raise exception 'MB_NOT_IN_CLASS';
    end if;
    insert into mb_attendance (branch_id, group_id, session_date, membership_id, present, created_by)
    values (g.branch_id, g.id, p_date, v_m, coalesce((x->>'present')::boolean, false), auth.uid())
    on conflict (group_id, session_date, membership_id) do update set present = excluded.present, created_by = auth.uid(), updated_at = now();
    -- Clase abierta con plazo: quien reservó y no vino queda con la penalidad; si se corrige a presente, se quita
    if g.plan_id is null and g.cancel_hours is not null then
      if coalesce((x->>'present')::boolean, false) then
        update mb_memberships set sessions_left = sessions_left + 1
         where id = v_m and exists (select 1 from mb_penalties p where p.membership_id = v_m and p.group_id = g.id and p.session_date = p_date
                                       and p.kind = 'no_show' and p.waived_at is null and p.session_taken);
        delete from mb_penalties where membership_id = v_m and group_id = g.id and session_date = p_date and kind = 'no_show' and waived_at is null;
      else
        perform _mb_penalize(g, v_m, p_date, 'no_show');
      end if;
    end if;
    n := n + 1;
  end loop;
  return n;
end $function$;
revoke all on function public.mb_attendance_save(uuid, date, jsonb) from public, anon;
grant execute on function public.mb_attendance_save(uuid, date, jsonb) to authenticated;

-- Perdonar una penalidad (permiso aparte): vuelve a poder reservar y, si se descontó, recupera la sesión
create or replace function public.mb_penalty_waive(p_penalty uuid, p_note text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare p mb_penalties%rowtype;
begin
  select * into p from mb_penalties where id = p_penalty and waived_at is null for update;
  if not found then raise exception 'MB_PENALTY_NOT_FOUND'; end if;
  perform _mb_need(p.branch_id, 'members.penalty_waive');
  update mb_penalties set waived_at = now(), waived_by = auth.uid(), waive_note = nullif(left(trim(coalesce(p_note, '')), 200), '') where id = p.id;
  if p.session_taken then update mb_memberships set sessions_left = sessions_left + 1 where id = p.membership_id; end if;
end $function$;
revoke all on function public.mb_penalty_waive(uuid, text) from public, anon;
grant execute on function public.mb_penalty_waive(uuid, text) to authenticated;

-- 12. Notas y certificado (academia): de un alumno inscrito en un grupo; el docente, solo en sus grupos
create or replace function public.mb_grade_save(p_membership uuid, p_label text, p_score numeric, p_max numeric)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; g mb_groups%rowtype; v_id uuid;
begin
  m := _mb_membership(p_membership, 'members.grades');
  select * into g from mb_groups where id = m.group_id;
  if not found then raise exception 'MB_NO_GROUP'; end if;
  if not _mb_own_group(g) then raise exception 'MB_GROUP_NOT_YOURS'; end if;
  if m.certificate_no is not null then raise exception 'MB_CERTIFIED'; end if;
  if coalesce(trim(p_label), '') = '' then raise exception 'MB_GRADE_LABEL'; end if;
  if p_max is null or p_max <= 0 or p_max > 1000 or p_score is null or p_score < 0 or p_score > p_max then raise exception 'MB_GRADE_SCORE'; end if;
  insert into mb_grades (branch_id, membership_id, label, score, max_score) values (m.branch_id, m.id, left(trim(p_label), 60), p_score, p_max)
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.mb_grade_save(uuid, text, numeric, numeric) from public, anon;
grant execute on function public.mb_grade_save(uuid, text, numeric, numeric) to authenticated;

create or replace function public.mb_grade_remove(p_grade uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_m uuid; m mb_memberships%rowtype; g mb_groups%rowtype;
begin
  select membership_id into v_m from mb_grades where id = p_grade;
  if v_m is null then raise exception 'MB_GRADE_NOT_FOUND'; end if;
  m := _mb_membership(v_m, 'members.grades');
  select * into g from mb_groups where id = m.group_id;
  if not _mb_own_group(g) then raise exception 'MB_GROUP_NOT_YOURS'; end if;
  if m.certificate_no is not null then raise exception 'MB_CERTIFIED'; end if;
  delete from mb_grades where id = p_grade;
end $function$;
revoke all on function public.mb_grade_remove(uuid) from public, anon;
grant execute on function public.mb_grade_remove(uuid) to authenticated;

-- Certificado de aprobación: número correlativo por empresa; con la nota final, al alumno de un grupo
create or replace function public.mb_certify(p_membership uuid, p_final numeric)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; v_no int;
begin
  m := _mb_membership(p_membership, 'members.certificate');
  if m.group_id is null then raise exception 'MB_NO_GROUP'; end if;
  if m.status <> 'active' then raise exception 'MB_CANCELLED'; end if;
  if m.certificate_no is not null then raise exception 'MB_CERTIFIED'; end if;
  if p_final is null or p_final < 0 or p_final > 1000 then raise exception 'MB_GRADE_SCORE'; end if;
  perform pg_advisory_xact_lock(hashtext('mb_cert:' || m.company_id::text));
  v_no := coalesce((select max(certificate_no) from mb_memberships where company_id = m.company_id), 0) + 1;
  update mb_memberships set certificate_no = v_no, final_score = round(p_final, 2), certified_at = now(), certified_by = auth.uid()
   where id = m.id;
  return mb_certificate(m.id);
end $function$;
revoke all on function public.mb_certify(uuid, numeric) from public, anon;
grant execute on function public.mb_certify(uuid, numeric) to authenticated;

-- Datos para imprimir el certificado
create or replace function public.mb_certificate(p_membership uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype;
begin
  select * into m from mb_memberships where id = p_membership;
  if not found or m.certificate_no is null then raise exception 'MB_NOT_CERTIFIED'; end if;
  if not _mb_see(m.branch_id) then raise exception 'PERM_DENIED'; end if;
  return jsonb_build_object(
    'certificate_no', m.certificate_no, 'final_score', m.final_score, 'certified_at', m.certified_at,
    'student', (select name from customers where id = m.customer_id),
    'course', (select name from mb_plans where id = m.plan_id),
    'group', (select name from mb_groups where id = m.group_id),
    'teacher', (select p.full_name from mb_groups g join profiles p on p.id = g.staff_id where g.id = m.group_id),
    'starts_on', m.starts_on, 'ends_on', m.ends_on,
    'company', (select legal_name from companies where id = m.company_id),
    'attendance', (select jsonb_build_object('present', count(*) filter (where present), 'total', count(*))
                     from mb_attendance where membership_id = m.id));
end $function$;
revoke all on function public.mb_certificate(uuid) from public, anon;
grant execute on function public.mb_certificate(uuid) to authenticated;

-- 12a. Consentimiento y ficha de salud. El texto lo pone la sucursal (permiso "Configurar el consentimiento") y decide si
--      sin consentimiento firmado no se entra. El cliente lo firma en el equipo de recepción (permiso "Registrar
--      consentimiento y ficha de salud"): su nombre, sus respuestas de salud y su firma dibujada, con la fecha.
create or replace function public.mb_settings_save(p_branch uuid, p_consent_text text, p_consent_required boolean)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_text text := nullif(trim(coalesce(p_consent_text, '')), '');
begin
  b := _mb_need(p_branch, 'members.consent_setup');
  if v_text is not null and length(v_text) > 6000 then raise exception 'MB_CONSENT_TEXT'; end if;
  if coalesce(p_consent_required, false) and v_text is null then raise exception 'MB_CONSENT_TEXT'; end if;
  insert into mb_settings (branch_id, consent_text, consent_required, updated_by, updated_at)
  values (b.id, v_text, coalesce(p_consent_required, false), auth.uid(), now())
  on conflict (branch_id) do update set consent_text = excluded.consent_text, consent_required = excluded.consent_required,
                                         updated_by = auth.uid(), updated_at = now();
end $function$;
revoke all on function public.mb_settings_save(uuid, text, boolean) from public, anon;
grant execute on function public.mb_settings_save(uuid, text, boolean) to authenticated;

-- p_health: {"q1": true|false, … "q7": …} del cuestionario de salud; p_signature: la firma como imagen PNG en base64
create or replace function public.mb_consent_sign(p_membership uuid, p_signer text, p_health jsonb, p_health_note text, p_signature text,
  p_birth date default null)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; b branches%rowtype; v_text text; v_signer text := nullif(trim(coalesce(p_signer, '')), ''); v_id uuid;
        v_health jsonb;
begin
  m := _mb_membership(p_membership, 'members.consent');
  select * into b from branches where id = m.branch_id;
  select consent_text into v_text from mb_settings where branch_id = m.branch_id;
  if v_text is null then raise exception 'MB_CONSENT_TEXT'; end if;
  if v_signer is null or length(v_signer) < 3 then raise exception 'MB_SIGNER'; end if;
  if p_signature is null or p_signature !~ '^data:image/png;base64,[A-Za-z0-9+/=]+$' or length(p_signature) not between 100 and 300000 then
    raise exception 'MB_SIGNATURE';
  end if;
  -- Solo las respuestas sí/no de las 7 preguntas
  select coalesce(jsonb_object_agg(k, coalesce((p_health->>k)::boolean, false)), '{}'::jsonb) into v_health
    from unnest(array['q1', 'q2', 'q3', 'q4', 'q5', 'q6', 'q7']) k;
  perform _mb_birth(b, m.customer_id, p_birth);
  insert into mb_consents (branch_id, customer_id, signer_name, consent_text, health, health_flag, health_note, signature)
  values (m.branch_id, m.customer_id, left(v_signer, 120), v_text, v_health,
          exists (select 1 from jsonb_each_text(v_health) e where e.value = 'true'),
          nullif(left(trim(coalesce(p_health_note, '')), 500), ''), p_signature)
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.mb_consent_sign(uuid, text, jsonb, text, text, date) from public, anon;
grant execute on function public.mb_consent_sign(uuid, text, jsonb, text, text, date) to authenticated;

-- El último consentimiento firmado, completo (para verlo o imprimirlo): solo con el permiso
create or replace function public.mb_consent_get(p_membership uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype;
begin
  select * into m from mb_memberships where id = p_membership;
  if not found then raise exception 'MB_NOT_FOUND'; end if;
  perform _mb_need(m.branch_id, 'members.consent');
  return (select jsonb_build_object('id', k.id, 'signer', k.signer_name, 'text', k.consent_text, 'health', k.health, 'health_flag', k.health_flag,
                                    'health_note', k.health_note, 'signature', k.signature, 'signed_at', k.signed_at,
                                    'customer', c.name, 'doc', c.tax_id, 'company', co.legal_name)
            from mb_consents k join customers c on c.id = k.customer_id join companies co on co.id = k.company_id
           where k.customer_id = m.customer_id and k.company_id = m.company_id order by k.signed_at desc limit 1);
end $function$;
revoke all on function public.mb_consent_get(uuid) from public, anon;
grant execute on function public.mb_consent_get(uuid) to authenticated;

-- Carnet (permiso "Imprimir carnet"): un código propio del cliente que la pantalla de ingreso acepta en lugar de la
-- cédula (lo lee el lector de QR). Volver a emitirlo anula el anterior (carnet perdido).
create or replace function public.mb_card_issue(p_membership uuid, p_new boolean)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; p mb_people%rowtype; v_code text;
begin
  m := _mb_membership(p_membership, 'members.card');
  select * into p from mb_people where customer_id = m.customer_id;
  v_code := p.card_code;
  if v_code is null or coalesce(p_new, false) then
    loop
      v_code := 'VX' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 10));
      exit when not exists (select 1 from mb_people where card_code = v_code);
    end loop;
    insert into mb_people (customer_id, branch_id, card_code, card_issued_at) values (m.customer_id, m.branch_id, v_code, now())
    on conflict (customer_id) do update set card_code = excluded.card_code, card_issued_at = now(), updated_at = now();
  end if;
  return (select jsonb_build_object('code', v_code, 'name', c.name, 'doc', c.tax_id, 'company', co.legal_name,
                                    'plan', (select name from mb_plans where id = m.plan_id), 'ends_on', m.ends_on)
            from customers c join companies co on co.id = c.company_id where c.id = m.customer_id);
end $function$;
revoke all on function public.mb_card_issue(uuid, boolean) from public, anon;
grant execute on function public.mb_card_issue(uuid, boolean) to authenticated;

-- 12b. Entrenamiento personal: el entrenador registra cada sesión que da (permiso "Registrar sesión de entrenamiento
--      personal"); descuenta una sesión del paquete y le deja la comisión del plan sobre el valor de la sesión.
--      El instructor registra solo las de sus clientes.
create or replace function public.mb_training_log(p_membership uuid, p_note text)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; pl mb_plans%rowtype; v_block text; v_unit numeric; v_comm numeric;
begin
  m := _mb_membership(p_membership, 'members.training');
  select * into pl from mb_plans where id = m.plan_id;
  if not pl.personal then raise exception 'MB_NOT_PERSONAL'; end if;
  if not _mb_own_client(m) then raise exception 'MB_NOT_YOUR_CLIENT'; end if;
  v_block := _mb_entry_block(m);
  if v_block is not null then raise exception '%', v_block; end if;
  v_unit := round(m.price / pl.sessions, 2);
  v_comm := round(v_unit * pl.commission_pct / 100, 2);
  insert into mb_training (branch_id, membership_id, trainer_id, session_on, unit_price, commission, note)
  values (m.branch_id, m.id, m.trainer_id, branch_today(m.branch_id), v_unit, v_comm, nullif(left(trim(coalesce(p_note, '')), 200), ''));
  update mb_memberships set sessions_left = sessions_left - 1 where id = m.id returning * into m;
  return jsonb_build_object('sessions_left', m.sessions_left, 'unit_price', v_unit, 'commission', v_comm);
end $function$;
revoke all on function public.mb_training_log(uuid, text) from public, anon;
grant execute on function public.mb_training_log(uuid, text) to authenticated;

-- Deshacer una sesión registrada por error (solo el mismo día): devuelve la sesión al paquete
create or replace function public.mb_training_undo(p_training uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare t mb_training%rowtype; m mb_memberships%rowtype;
begin
  select * into t from mb_training where id = p_training for update;
  if not found then raise exception 'MB_TRAINING_NOT_FOUND'; end if;
  m := _mb_membership(t.membership_id, 'members.training');
  if not _mb_own_client(m) then raise exception 'MB_NOT_YOUR_CLIENT'; end if;
  if t.session_on <> branch_today(t.branch_id) then raise exception 'MB_TRAINING_LOCKED'; end if;
  delete from mb_training where id = t.id;
  update mb_memberships set sessions_left = sessions_left + 1 where id = m.id;
end $function$;
revoke all on function public.mb_training_undo(uuid) from public, anon;
grant execute on function public.mb_training_undo(uuid) to authenticated;

-- Comisiones de entrenamiento personal en un rango (permiso "Ver comisiones"); el instructor ve solo las suyas
create or replace function public.mb_commissions(p_branch uuid, p_from date, p_to date)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_mine boolean;
begin
  b := _mb_need(p_branch, 'members.commissions');
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'Rango de fechas inválido'; end if;
  v_mine := _mb_staff_only(b.id);
  return jsonb_build_object(
    'trainers', coalesce((select jsonb_agg(jsonb_build_object('trainer_id', x.trainer_id, 'name', p.full_name, 'sessions', x.n,
                                     'value', x.v, 'commission', x.c) order by p.full_name)
                            from (select trainer_id, count(*) n, sum(unit_price) v, sum(commission) c from mb_training
                                   where branch_id = b.id and session_on between p_from and p_to and (not v_mine or trainer_id = auth.uid())
                                   group by trainer_id) x
                            join profiles p on p.id = x.trainer_id), '[]'::jsonb),
    'sessions', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'date', t.session_on, 'client', c.name, 'plan', pl.name,
                                     'trainer', p.full_name, 'value', t.unit_price, 'commission', t.commission)
                                   order by t.session_on desc, t.created_at desc)
                            from (select * from mb_training where branch_id = b.id and session_on between p_from and p_to
                                     and (not v_mine or trainer_id = auth.uid()) order by session_on desc, created_at desc limit 500) t
                            join mb_memberships m on m.id = t.membership_id join customers c on c.id = m.customer_id
                            join mb_plans pl on pl.id = m.plan_id join profiles p on p.id = t.trainer_id), '[]'::jsonb),
    -- Pago por clase dictada: cada clase con lista tomada, a su instructor
    'classes', coalesce((select jsonb_agg(jsonb_build_object('staff_id', x.staff_id, 'name', p.full_name, 'classes', x.n, 'pay', x.pay) order by p.full_name)
                           from (select g.staff_id, count(*) n, sum(g.pay_per_class) pay
                                   from (select distinct a.group_id, a.session_date from mb_attendance a
                                          where a.branch_id = b.id and a.session_date between p_from and p_to) h
                                   join mb_groups g on g.id = h.group_id
                                  where g.staff_id is not null and g.pay_per_class > 0 and (not v_mine or g.staff_id = auth.uid())
                                  group by g.staff_id) x
                           join profiles p on p.id = x.staff_id), '[]'::jsonb));
end $function$;
revoke all on function public.mb_commissions(uuid, date, date) from public, anon;
grant execute on function public.mb_commissions(uuid, date, date) to authenticated;

-- 12c. Avisos (permiso "Ver avisos"): a quién escribirle hoy, con su teléfono.
--      expiring: vence en p_expiring días o le quedan 2 sesiones o menos; expired: venció hace 30 días o menos y no
--      renovó; inactive: vigente y sin venir hace p_inactive días; booked: entró a una clase desde la lista de espera;
--      trial: terminó su prueba hace 14 días o menos y no compró. Quien ya fue contactado por ese motivo sale por 7 días.
create or replace function public.mb_alerts(p_branch uuid, p_expiring integer, p_inactive integer)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_today date; v_exp int := least(greatest(coalesce(p_expiring, 7), 1), 60);
        v_ina int := least(greatest(coalesce(p_inactive, 14), 3), 90);
begin
  b := _mb_need(p_branch, 'members.alerts');
  v_today := branch_today(b.id);
  return coalesce((select jsonb_agg(a order by a->>'sort', a->>'date', a->>'name') from (
    -- Por vencer
    select jsonb_build_object('kind', 'expiring', 'sort', '1', 'membership_id', m.id, 'name', c.name, 'phone', c.phone, 'plan', pl.name,
                              'date', m.ends_on, 'sessions_left', m.sessions_left) a
      from mb_memberships m join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
     where m.branch_id = b.id and m.parent_id is null and mb_state(m, v_today) = 'active' and not pl.trial
       and (m.ends_on <= v_today + v_exp or (m.sessions_left is not null and m.sessions_left <= 2))
       and (pl.periods is null or m.periods_issued >= pl.periods)
       and not exists (select 1 from mb_memberships x where x.customer_id = m.customer_id and x.branch_id = b.id and x.id <> m.id
                          and x.status = 'active' and x.plan_id = m.plan_id and x.ends_on > m.ends_on)
       and not exists (select 1 from mb_contacts k where k.membership_id = m.id and k.kind = 'expiring' and k.created_at > now() - interval '7 days')
    union all
    -- Vencidos que no renovaron
    select jsonb_build_object('kind', 'expired', 'sort', '2', 'membership_id', m.id, 'name', c.name, 'phone', c.phone, 'plan', pl.name,
                              'date', m.ends_on, 'sessions_left', m.sessions_left)
      from mb_memberships m join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
     where m.branch_id = b.id and m.parent_id is null and m.status = 'active' and not pl.trial and mb_state(m, v_today) in ('expired', 'no_sessions')
       and m.ends_on >= v_today - 30
       and not exists (select 1 from mb_memberships x where x.customer_id = m.customer_id and x.branch_id = b.id and x.id <> m.id
                          and mb_state(x, v_today) in ('active', 'frozen', 'pending'))
       and not exists (select 1 from mb_contacts k where k.membership_id = m.id and k.kind = 'expired' and k.created_at > now() - interval '7 days')
    union all
    -- Dejaron de venir (última entrada, asistencia o sesión de entrenamiento)
    select jsonb_build_object('kind', 'inactive', 'sort', '3', 'membership_id', s.id, 'name', s.name, 'phone', s.phone, 'plan', s.plan,
                              'date', s.last_visit, 'sessions_left', s.sessions_left)
      from (select m.id, c.name, c.phone, pl.name plan, m.sessions_left, m.starts_on,
                   greatest((select max(checked_in_on) from mb_checkins where membership_id = m.id),
                            (select max(session_date) from mb_attendance where membership_id = m.id and present),
                            (select max(session_on) from mb_training where membership_id = m.id)) last_visit
              from mb_memberships m join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
             where m.branch_id = b.id and mb_state(m, v_today) = 'active' and not pl.trial and m.starts_on <= v_today - v_ina
               and not exists (select 1 from mb_contacts k where k.membership_id = m.id and k.kind = 'inactive' and k.created_at > now() - interval '7 days')) s
     where s.last_visit is null or s.last_visit <= v_today - v_ina
    union all
    -- Entraron a la clase desde la lista de espera
    select jsonb_build_object('kind', 'booked', 'sort', '0', 'membership_id', m.id, 'name', c.name, 'phone', c.phone, 'plan', pl.name,
                              'date', w.session_date, 'group', g.name, 'start_time', to_char(g.start_time, 'HH24:MI'))
      from mb_waitlist w join mb_memberships m on m.id = w.membership_id join customers c on c.id = m.customer_id
      join mb_plans pl on pl.id = m.plan_id join mb_groups g on g.id = w.group_id
      join mb_bookings k on k.id = w.booking_id and k.status = 'booked'
     where w.branch_id = b.id and w.status = 'booked' and w.session_date >= v_today
       and not exists (select 1 from mb_contacts x where x.membership_id = m.id and x.kind = 'booked' and x.created_at >= w.updated_at)
    union all
    -- Pruebas que terminaron sin compra
    select jsonb_build_object('kind', 'trial', 'sort', '4', 'membership_id', m.id, 'name', c.name, 'phone', c.phone, 'plan', pl.name,
                              'date', m.ends_on)
      from mb_memberships m join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
     where m.branch_id = b.id and pl.trial and m.status = 'active'
       and (m.ends_on < v_today or m.sessions_left = 0) and m.ends_on >= v_today - 14
       and not exists (select 1 from mb_memberships x join mb_plans p2 on p2.id = x.plan_id
                        where x.customer_id = m.customer_id and x.company_id = m.company_id and not p2.trial)
       and not exists (select 1 from mb_contacts k where k.membership_id = m.id and k.kind = 'trial' and k.created_at > now() - interval '7 days')
    union all
    -- Cumpleaños de hoy (socios o alumnos vigentes)
    select jsonb_build_object('kind', 'birthday', 'sort', '5', 'membership_id', m.id, 'name', c.name, 'phone', c.phone, 'plan', pl.name,
                              'date', pe.birth_date)
      from mb_memberships m join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
      join mb_people pe on pe.customer_id = m.customer_id
     where m.branch_id = b.id and mb_state(m, v_today) in ('active', 'frozen')
       and to_char(pe.birth_date, 'MM-DD') = to_char(v_today, 'MM-DD')
       and not exists (select 1 from mb_contacts k where k.membership_id = m.id and k.kind = 'birthday' and k.created_at > now() - interval '7 days')
    union all
    -- Visitas cumplidas (10, 25, 50, 100, 200, 300, 500) en la última semana
    select jsonb_build_object('kind', 'milestone', 'sort', '6', 'membership_id', v.id, 'name', v.name, 'phone', v.phone, 'plan', v.plan,
                              'date', v.last_visit, 'visits', v.visits)
      from (select m.id, c.name, c.phone, pl.name plan, max(ci.checked_in_on) last_visit,
                   (select count(*) from mb_checkins x where x.customer_id = m.customer_id and x.company_id = m.company_id) visits
              from mb_memberships m join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
              join mb_checkins ci on ci.membership_id = m.id
             where m.branch_id = b.id and mb_state(m, v_today) = 'active'
             group by m.id, c.name, c.phone, pl.name, m.customer_id, m.company_id) v
     where v.visits in (10, 25, 50, 100, 200, 300, 500) and v.last_visit >= v_today - 6
       and not exists (select 1 from mb_contacts k where k.membership_id = v.id and k.kind = 'milestone' and k.created_at > now() - interval '7 days')
    union all
    -- Vienen menos: en los últimos 30 días, menos de la mitad de las visitas de los 30 anteriores (que fueron 4 o más)
    select jsonb_build_object('kind', 'dropping', 'sort', '3', 'membership_id', v.id, 'name', v.name, 'phone', v.phone, 'plan', v.plan,
                              'date', v.last_visit, 'visits', v.recent, 'before', v.before)
      from (select m.id, c.name, c.phone, pl.name plan,
                   (select max(checked_in_on) from mb_checkins where membership_id = m.id) last_visit,
                   (select count(*) from mb_checkins x where x.membership_id = m.id and x.checked_in_on > v_today - 30) recent,
                   (select count(*) from mb_checkins x where x.membership_id = m.id and x.checked_in_on between v_today - 59 and v_today - 30) before
              from mb_memberships m join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
             where m.branch_id = b.id and mb_state(m, v_today) = 'active' and not pl.trial
               and not exists (select 1 from mb_contacts k where k.membership_id = m.id and k.kind = 'dropping' and k.created_at > now() - interval '7 days')) v
     where v.before >= 4 and v.recent > 0 and v.recent * 2 < v.before
    limit 500) t), '[]'::jsonb);
end $function$;
revoke all on function public.mb_alerts(uuid, integer, integer) from public, anon;
grant execute on function public.mb_alerts(uuid, integer, integer) to authenticated;

-- Marcar un aviso como atendido (al escribirle por WhatsApp o al llamarlo)
create or replace function public.mb_alert_done(p_membership uuid, p_kind text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype;
begin
  select * into m from mb_memberships where id = p_membership;
  if not found then raise exception 'MB_NOT_FOUND'; end if;
  perform _mb_need(m.branch_id, 'members.alerts');
  if p_kind not in ('expiring', 'expired', 'inactive', 'booked', 'trial', 'birthday', 'milestone', 'dropping') then raise exception 'err.invalidData'; end if;
  insert into mb_contacts (branch_id, membership_id, kind) values (m.branch_id, m.id, p_kind);
end $function$;
revoke all on function public.mb_alert_done(uuid, text) from public, anon;
grant execute on function public.mb_alert_done(uuid, text) to authenticated;

-- 12d. Ficha de progreso (permiso "Cargar ficha de progreso"): una medición por día; solo la ve quien tiene el permiso
create or replace function public.mb_progress_save(p_membership uuid, p_weight numeric, p_body_fat numeric, p_muscle numeric,
  p_waist numeric, p_goal text, p_note text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; v_id uuid; v_goal text := nullif(left(trim(coalesce(p_goal, '')), 120), '');
        v_note text := nullif(left(trim(coalesce(p_note, '')), 300), '');
begin
  m := _mb_membership(p_membership, 'members.progress');
  if (p_weight is not null and (p_weight < 1 or p_weight > 500)) or (p_body_fat is not null and (p_body_fat < 1 or p_body_fat > 80))
     or (p_muscle is not null and (p_muscle < 1 or p_muscle > 300)) or (p_waist is not null and (p_waist < 20 or p_waist > 300)) then
    raise exception 'MB_PROGRESS_VALUE';
  end if;
  if coalesce(p_weight, p_body_fat, p_muscle, p_waist) is null and v_goal is null and v_note is null then raise exception 'MB_PROGRESS_EMPTY'; end if;
  insert into mb_progress (branch_id, customer_id, measured_on, weight_kg, body_fat_pct, muscle_kg, waist_cm, goal, note)
  values (m.branch_id, m.customer_id, branch_today(m.branch_id), round(p_weight, 1), round(p_body_fat, 1), round(p_muscle, 1), round(p_waist, 1), v_goal, v_note)
  on conflict (customer_id, branch_id, measured_on) do update
     set weight_kg = excluded.weight_kg, body_fat_pct = excluded.body_fat_pct, muscle_kg = excluded.muscle_kg, waist_cm = excluded.waist_cm,
         goal = excluded.goal, note = excluded.note, created_by = auth.uid(), updated_at = now()
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.mb_progress_save(uuid, numeric, numeric, numeric, numeric, text, text) from public, anon;
grant execute on function public.mb_progress_save(uuid, numeric, numeric, numeric, numeric, text, text) to authenticated;

create or replace function public.mb_progress_remove(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare p mb_progress%rowtype;
begin
  select * into p from mb_progress where id = p_id for update;
  if not found then raise exception 'MB_PROGRESS_NOT_FOUND'; end if;
  perform _mb_need(p.branch_id, 'members.progress');
  delete from mb_progress where id = p.id;
end $function$;
revoke all on function public.mb_progress_remove(uuid) from public, anon;
grant execute on function public.mb_progress_remove(uuid) to authenticated;

-- 13. Lecturas para la pantalla
create or replace function public.mb_branches()
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'company', c.legal_name, 'today', branch_today(b.id),
                                               'currency', c.base_currency,
                                               'kind', case when 'education' = any(c.business_categories) and not ('gym' = any(c.business_categories)) then 'education' else 'gym' end,
                                               'me', auth.uid(),
                                               'staff_only', _mb_staff_only(b.id),
                                               'perms', _mb_perms(b.id)) order by c.legal_name, b.code), '[]'::jsonb)
    from branches b join companies c on c.id = b.company_id
   where b.deleted_at is null and b.is_active and c.deleted_at is null
     and 'membership' = any(company_modules(b.company_id))
     and _mb_see(b.id);
$function$;
revoke all on function public.mb_branches() from public, anon;
grant execute on function public.mb_branches() to authenticated;

create or replace function public.mb_setup(p_branch uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_today date;
begin
  b := _mb_branch(p_branch);
  if not _mb_see(b.id) then raise exception 'PERM_DENIED'; end if;
  v_today := branch_today(b.id);
  return jsonb_build_object(
    'plans', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'kind', p.kind, 'period_days', p.period_days,
                                  'sessions', p.sessions, 'price', p.price, 'enrollment_fee', p.enrollment_fee, 'periods', p.periods,
                                  'requires_group', p.requires_group, 'trial', p.trial, 'personal', p.personal, 'commission_pct', p.commission_pct,
                                  'seats', p.seats,
                                  'active', (select count(*) from mb_memberships m where m.plan_id = p.id and m.status = 'active' and m.ends_on >= v_today))
                                order by p.name)
                         from mb_plans p where p.branch_id = b.id and p.deleted_at is null), '[]'::jsonb),
    'groups', coalesce((select jsonb_agg(jsonb_build_object('id', g.id, 'name', g.name, 'plan_id', g.plan_id, 'staff_id', g.staff_id,
                                  'staff', (select full_name from profiles where id = g.staff_id), 'capacity', g.capacity,
                                  'weekdays', g.weekdays, 'start_time', to_char(g.start_time, 'HH24:MI'), 'end_time', to_char(g.end_time, 'HH24:MI'),
                                  'starts_on', g.starts_on, 'ends_on', g.ends_on,
                                  'cancel_hours', g.cancel_hours, 'penalty_days', g.penalty_days, 'pay_per_class', g.pay_per_class,
                                  'enrolled', case when g.plan_id is not null then _mb_group_enrolled(g.id, v_today) end)
                                order by g.start_time, g.name)
                          from mb_groups g where g.branch_id = b.id and g.deleted_at is null), '[]'::jsonb),
    'staff', coalesce((select jsonb_agg(distinct jsonb_build_object('id', p.id, 'name', p.full_name, 'role', m.role))
                         from memberships m join profiles p on p.id = m.user_id
                        where m.org_id = b.org_id and m.is_active and m.deleted_at is null and (m.branch_id = b.id or m.branch_id is null)
                          and m.role::text in ('instructor', 'teacher', 'supervisor', 'manager', 'owner')), '[]'::jsonb),
    'agreements', coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'name', a.name, 'discount_pct', a.discount_pct) order by a.name)
                              from mb_agreements a where a.branch_id = b.id and a.deleted_at is null), '[]'::jsonb),
    'settings', (select jsonb_build_object('consent_text', s.consent_text, 'consent_required', s.consent_required) from mb_settings s where s.branch_id = b.id),
    'perms', _mb_perms(b.id));
end $function$;
revoke all on function public.mb_setup(uuid) from public, anon;
grant execute on function public.mb_setup(uuid) to authenticated;

-- Socios o alumnos: búsqueda por nombre o teléfono y filtro por estado (los vigentes primero)
create or replace function public.mb_members(p_branch uuid, p_q text, p_state text)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_today date; v_q text := nullif(trim(coalesce(p_q, '')), '');
begin
  b := _mb_branch(p_branch);
  if not _mb_see(b.id) then raise exception 'PERM_DENIED'; end if;
  v_today := branch_today(b.id);
  return coalesce((select jsonb_agg(x order by x->>'sort', x->>'name') from (
    select jsonb_build_object('id', m.id, 'name', c.name, 'phone', c.phone, 'doc', c.tax_id, 'plan', pl.name, 'plan_kind', pl.kind,
             'personal', pl.personal, 'trial', pl.trial, 'trainer', (select full_name from profiles where id = m.trainer_id),
             'titular', (select cc.name from mb_memberships t join customers cc on cc.id = t.customer_id where t.id = m.parent_id),
             'group', (select name from mb_groups where id = m.group_id), 'state', mb_state(m, v_today),
             'starts_on', m.starts_on, 'ends_on', m.ends_on, 'sessions_left', m.sessions_left, 'debt', mb_debt(m.id),
             'sort', case mb_state(m, v_today) when 'active' then '1' when 'frozen' then '2' when 'pending' then '3' else '9' end) x
      from mb_memberships m join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
     where m.branch_id = b.id
       and (v_q is null or c.name ilike '%' || v_q || '%' or c.phone ilike '%' || v_q || '%' or _mb_doc(c.tax_id) = _mb_doc(v_q))
       and (p_state is null or p_state = '' or mb_state(m, v_today) = p_state
            or (p_state = 'debt' and mb_debt(m.id) > 0.004))
       and (m.status = 'active' or m.cancelled_at > now() - interval '90 days' or v_q is not null)
     limit 300) s), '[]'::jsonb);
end $function$;
revoke all on function public.mb_members(uuid, text, text) from public, anon;
grant execute on function public.mb_members(uuid, text, text) to authenticated;

create or replace function public.mb_member_detail(p_membership uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; v_today date;
begin
  select * into m from mb_memberships where id = p_membership;
  if not found then raise exception 'MB_NOT_FOUND'; end if;
  perform _mb_branch(m.branch_id);
  if not _mb_see(m.branch_id) then raise exception 'PERM_DENIED'; end if;
  v_today := branch_today(m.branch_id);
  return jsonb_build_object(
    'membership', to_jsonb(m) - 'org_id' - 'company_id',
    'state', mb_state(m, v_today),
    'debt', mb_debt(m.id),
    'customer', (select jsonb_build_object('id', c.id, 'name', c.name, 'phone', c.phone, 'doc', c.tax_id) from customers c where c.id = m.customer_id),
    'plan', (select jsonb_build_object('id', p.id, 'name', p.name, 'kind', p.kind, 'period_days', p.period_days, 'sessions', p.sessions,
                                       'periods', p.periods, 'price', p.price, 'trial', p.trial, 'personal', p.personal)
               from mb_plans p where p.id = m.plan_id),
    'trainer', (select jsonb_build_object('id', pr.id, 'name', pr.full_name, 'mine', _mb_own_client(m)) from profiles pr where pr.id = m.trainer_id),
    'seats', (select seats from mb_plans where id = m.plan_id),
    -- Plan familiar: el titular (si es beneficiario) y los beneficiarios (si es titular)
    'titular', (select jsonb_build_object('id', t.id, 'name', cc.name) from mb_memberships t join customers cc on cc.id = t.customer_id where t.id = m.parent_id),
    'family', coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'name', cc.name, 'doc', cc.tax_id) order by cc.name)
                          from mb_memberships f join customers cc on cc.id = f.customer_id where f.parent_id = m.id and f.status = 'active'), '[]'::jsonb),
    'agreement', (select jsonb_build_object('name', a.name, 'discount_pct', a.discount_pct) from mb_agreements a where a.id = m.agreement_id),
    'penalties', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'kind', p.kind, 'date', p.session_date, 'group', g.name,
                                     'block_until', p.block_until, 'session_taken', p.session_taken, 'waived', p.waived_at is not null,
                                     'active', p.waived_at is null and p.block_until >= v_today)
                                   order by p.session_date desc)
                            from mb_penalties p join mb_groups g on g.id = p.group_id
                           where p.membership_id = m.id and p.session_date >= v_today - 90), '[]'::jsonb),
    -- Del consentimiento todos ven si está firmado; las respuestas de salud, solo quien tiene el permiso
    'consent', (select jsonb_build_object('signed_at', k.signed_at, 'signer', k.signer_name,
                                          'health_flag', case when has_perm('members.consent', m.branch_id) then k.health_flag end)
                  from mb_consents k where k.customer_id = m.customer_id and k.company_id = m.company_id order by k.signed_at desc limit 1),
    'consent_required', coalesce((select consent_required from mb_settings where branch_id = m.branch_id), false),
    'birth_date', (select birth_date from mb_people where customer_id = m.customer_id),
    'card', case when has_perm('members.card', m.branch_id) then (select card_code from mb_people where customer_id = m.customer_id) end,
    'plan_changes', coalesce((select jsonb_agg(jsonb_build_object('at', pc.created_at, 'from', p1.name, 'to', p2.name, 'charge', pc.charge - pc.credit,
                                       'days_added', pc.days_added) order by pc.created_at desc)
                                from mb_plan_changes pc join mb_plans p1 on p1.id = pc.from_plan join mb_plans p2 on p2.id = pc.to_plan
                               where pc.membership_id = m.id), '[]'::jsonb),
    'training', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'date', t.session_on, 'trainer', pr.full_name, 'note', t.note,
                                     'today', t.session_on = v_today) order by t.session_on desc, t.created_at desc)
                            from (select * from mb_training where membership_id = m.id order by session_on desc, created_at desc limit 30) t
                            join profiles pr on pr.id = t.trainer_id), '[]'::jsonb),
    'waitlist', coalesce((select jsonb_agg(jsonb_build_object('id', w.id, 'date', w.session_date, 'group', g.name, 'start_time', to_char(g.start_time, 'HH24:MI'),
                                     'position', (select count(*) from mb_waitlist x where x.group_id = w.group_id and x.session_date = w.session_date
                                                     and x.status = 'waiting' and x.created_at <= w.created_at))
                                   order by w.session_date, g.start_time)
                            from mb_waitlist w join mb_groups g on g.id = w.group_id
                           where w.membership_id = m.id and w.status = 'waiting' and w.session_date >= v_today), '[]'::jsonb),
    -- La ficha de progreso es del cliente (en todas sus membresías de la empresa) y solo la ve quien tiene el permiso
    'progress', case when has_perm('members.progress', m.branch_id) then
                  coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'date', p.measured_on, 'weight_kg', p.weight_kg, 'body_fat_pct', p.body_fat_pct,
                                    'muscle_kg', p.muscle_kg, 'waist_cm', p.waist_cm, 'goal', p.goal, 'note', p.note) order by p.measured_on desc)
                              from (select * from mb_progress where customer_id = m.customer_id and company_id = m.company_id
                                     order by measured_on desc limit 50) p), '[]'::jsonb) end,
    'group', (select jsonb_build_object('id', g.id, 'name', g.name, 'staff', (select full_name from profiles where id = g.staff_id),
                                        'mine', _mb_own_group(g)) from mb_groups g where g.id = m.group_id),
    'dues', coalesce((select jsonb_agg(jsonb_build_object('id', d.id, 'number', d.number, 'period_from', d.period_from, 'period_to', d.period_to,
                                 'total', o.total_amount, 'balance', _mb_due_balance(o.id), 'status', o.status, 'receipt_no', o.receipt_no,
                                 'order_id', o.id) order by d.number desc)
                        from mb_dues d join orders o on o.id = d.order_id where d.membership_id = m.id), '[]'::jsonb),
    'checkins', coalesce((select jsonb_agg(ci.checked_in_on order by ci.checked_in_on desc)
                            from (select checked_in_on from mb_checkins where membership_id = m.id order by checked_in_on desc limit 30) ci), '[]'::jsonb),
    'bookings', coalesce((select jsonb_agg(jsonb_build_object('id', k.id, 'date', k.session_date, 'group', g.name,
                                     'start_time', to_char(g.start_time, 'HH24:MI')) order by k.session_date, g.start_time)
                            from mb_bookings k join mb_groups g on g.id = k.group_id
                           where k.membership_id = m.id and k.status = 'booked' and k.session_date >= v_today), '[]'::jsonb),
    'grades', coalesce((select jsonb_agg(jsonb_build_object('id', gr.id, 'label', gr.label, 'score', gr.score, 'max_score', gr.max_score,
                                   'at', gr.created_at) order by gr.created_at)
                          from mb_grades gr where gr.membership_id = m.id), '[]'::jsonb),
    'attendance', (select jsonb_build_object('present', count(*) filter (where present), 'total', count(*)) from mb_attendance where membership_id = m.id),
    'perms', _mb_perms(m.branch_id));
end $function$;
revoke all on function public.mb_member_detail(uuid) from public, anon;
grant execute on function public.mb_member_detail(uuid) to authenticated;

-- Horario: las clases de cada día del rango con sus reservas o inscritos (el instructor o docente ve solo las suyas)
create or replace function public.mb_schedule(p_branch uuid, p_from date, p_days integer)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_days int;
begin
  b := _mb_branch(p_branch);
  if not _mb_see(b.id) then raise exception 'PERM_DENIED'; end if;
  v_days := least(greatest(coalesce(p_days, 7), 1), 31);
  return coalesce((select jsonb_agg(jsonb_build_object(
           'date', d::date, 'group_id', g.id, 'name', g.name, 'course', g.plan_id is not null,
           'start_time', to_char(g.start_time, 'HH24:MI'), 'end_time', to_char(g.end_time, 'HH24:MI'),
           'staff', (select full_name from profiles where id = g.staff_id), 'capacity', g.capacity,
           'taken', case when g.plan_id is not null then _mb_group_enrolled(g.id, d::date)
                         else (select count(*) from mb_bookings k where k.group_id = g.id and k.session_date = d::date and k.status = 'booked') end,
           'waiting', case when g.plan_id is null then (select count(*) from mb_waitlist w where w.group_id = g.id and w.session_date = d::date and w.status = 'waiting') end,
           'marked', exists (select 1 from mb_attendance a where a.group_id = g.id and a.session_date = d::date),
           'mine', g.staff_id = auth.uid())
         order by d, g.start_time, g.name)
    from generate_series(p_from, p_from + v_days - 1, interval '1 day') d
    join mb_groups g on g.branch_id = b.id and g.deleted_at is null and _mb_group_meets(g, d::date)
   where _mb_own_group(g)), '[]'::jsonb);
end $function$;
revoke all on function public.mb_schedule(uuid, date, integer) from public, anon;
grant execute on function public.mb_schedule(uuid, date, integer) to authenticated;

-- Quienes deben: cuotas ya empezadas con saldo
create or replace function public.mb_debtors(p_branch uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_today date;
begin
  b := _mb_branch(p_branch);
  if not (has_perm('members.dues', b.id) or has_perm('members.reports', b.id) or has_perm('members.renew', b.id)) then raise exception 'PERM_DENIED'; end if;
  v_today := branch_today(b.id);
  return coalesce((select jsonb_agg(jsonb_build_object('membership_id', m.id, 'name', c.name, 'phone', c.phone, 'plan', pl.name,
                                   'number', d.number, 'period_from', d.period_from, 'balance', _mb_due_balance(d.order_id),
                                   'days', v_today - d.period_from) order by d.period_from, c.name)
    from mb_dues d join mb_memberships m on m.id = d.membership_id join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
   where d.branch_id = b.id and d.period_from <= v_today and _mb_due_balance(d.order_id) > 0.004), '[]'::jsonb);
end $function$;
revoke all on function public.mb_debtors(uuid) from public, anon;
grant execute on function public.mb_debtors(uuid) to authenticated;

-- 14. Informe: activos, congelados, vencidos, bajas, altas, ingresos, asistencia y deuda
create or replace function public.mb_report(p_branch uuid, p_from date, p_to date)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_today date;
begin
  b := _mb_need(p_branch, 'members.reports');
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'Rango de fechas inválido'; end if;
  v_today := branch_today(b.id);
  return jsonb_build_object(
    'active', (select count(*) from mb_memberships m where m.branch_id = b.id and mb_state(m, v_today) = 'active'),
    'frozen', (select count(*) from mb_memberships m where m.branch_id = b.id and mb_state(m, v_today) = 'frozen'),
    'expired', (select count(*) from mb_memberships m where m.branch_id = b.id and mb_state(m, v_today) in ('expired', 'no_sessions')
                  and m.ends_on >= v_today - 60),
    'new', (select count(*) from mb_memberships m where m.branch_id = b.id and m.created_at::date between p_from and p_to),
    'cancelled', (select count(*) from mb_memberships m where m.branch_id = b.id and m.status = 'cancelled' and m.cancelled_at::date between p_from and p_to),
    'renewed', (select count(*) from mb_dues d where d.branch_id = b.id and d.number > 1 and d.created_at::date between p_from and p_to
                  and not exists (select 1 from mb_plan_changes c where c.order_id = d.order_id)),
    'checkins', (select count(*) from mb_checkins ci where ci.branch_id = b.id and ci.checked_in_on between p_from and p_to),
    'attendance', (select jsonb_build_object('present', count(*) filter (where present), 'total', count(*))
                     from mb_attendance a where a.branch_id = b.id and a.session_date between p_from and p_to),
    'billed', (select coalesce(sum(o.total_amount), 0) from mb_dues d join orders o on o.id = d.order_id
                where d.branch_id = b.id and o.status = 'confirmed' and d.created_at::date between p_from and p_to),
    'debt', (select coalesce(sum(_mb_due_balance(d.order_id)), 0) from mb_dues d where d.branch_id = b.id and d.period_from <= v_today),
    'debtors', (select count(distinct d.membership_id) from mb_dues d where d.branch_id = b.id and d.period_from <= v_today and _mb_due_balance(d.order_id) > 0.004),
    -- Pruebas dadas en el rango y cuántas terminaron en una compra
    'trials', (select count(*) from mb_memberships m join mb_plans pl on pl.id = m.plan_id
                where m.branch_id = b.id and pl.trial and m.created_at::date between p_from and p_to),
    'trials_converted', (select count(*) from mb_memberships m join mb_plans pl on pl.id = m.plan_id
                          where m.branch_id = b.id and pl.trial and m.created_at::date between p_from and p_to
                            and exists (select 1 from mb_memberships x join mb_plans p2 on p2.id = x.plan_id
                                         where x.customer_id = m.customer_id and x.company_id = m.company_id and not p2.trial and x.created_at >= m.created_at)),
    'training', (select count(*) from mb_training t where t.branch_id = b.id and t.session_on between p_from and p_to),
    -- Bajas: de los vigentes al empezar el rango, cuántos se dieron de baja o vencieron sin renovar al terminarlo
    'churn', (select jsonb_build_object('base', count(*),
                       'lost', count(*) filter (where m.status = 'cancelled' and m.cancelled_at::date <= p_to
                                                   or (m.status = 'active' and m.ends_on < least(p_to, v_today)
                                                       and not exists (select 1 from mb_memberships x where x.customer_id = m.customer_id
                                                                          and x.branch_id = b.id and x.id <> m.id and x.created_at::date <= p_to
                                                                          and x.ends_on >= least(p_to, v_today)))))
                from mb_memberships m join mb_plans pl on pl.id = m.plan_id
               where m.branch_id = b.id and m.parent_id is null and not pl.trial
                 and m.starts_on <= p_from and m.ends_on >= p_from and (m.status = 'active' or m.cancelled_at::date >= p_from)),
    -- Permanencia: días promedio desde la primera membresía de cada cliente vigente
    'tenure_days', (select coalesce(round(avg(v_today - f.first_day)), 0)
                      from (select m.customer_id, min(m.starts_on) first_day from mb_memberships m
                             where m.branch_id = b.id and m.customer_id in (select x.customer_id from mb_memberships x
                                                                            where x.branch_id = b.id and mb_state(x, v_today) = 'active')
                             group by m.customer_id) f),
    'family', (select count(*) from mb_memberships m where m.branch_id = b.id and m.parent_id is not null and mb_state(m, v_today) = 'active'),
    'agreements', coalesce((select jsonb_agg(jsonb_build_object('name', a.name,
                                     'active', (select count(*) from mb_memberships m where m.agreement_id = a.id and mb_state(m, v_today) = 'active'))
                                   order by a.name)
                              from mb_agreements a where a.branch_id = b.id and a.deleted_at is null), '[]'::jsonb),
    'penalties', (select count(*) from mb_penalties p where p.branch_id = b.id and p.session_date between p_from and p_to and p.waived_at is null),
    'waitlisted', (select count(*) from mb_waitlist w where w.branch_id = b.id and w.session_date between p_from and p_to),
    'waitlist_booked', (select count(*) from mb_waitlist w where w.branch_id = b.id and w.status = 'booked' and w.session_date between p_from and p_to),
    'plans', coalesce((select jsonb_agg(jsonb_build_object('name', pl.name,
                                  'active', (select count(*) from mb_memberships m where m.plan_id = pl.id and mb_state(m, v_today) = 'active')) order by pl.name)
                         from mb_plans pl where pl.branch_id = b.id and pl.deleted_at is null), '[]'::jsonb),
    'groups', coalesce((select jsonb_agg(jsonb_build_object('name', g.name, 'capacity', g.capacity,
                                  'present', (select count(*) filter (where present) from mb_attendance a where a.group_id = g.id and a.session_date between p_from and p_to),
                                  'total', (select count(*) from mb_attendance a where a.group_id = g.id and a.session_date between p_from and p_to)) order by g.name)
                          from mb_groups g where g.branch_id = b.id and g.deleted_at is null), '[]'::jsonb));
end $function$;
revoke all on function public.mb_report(uuid, date, date) from public, anon;
grant execute on function public.mb_report(uuid, date, date) to authenticated;
