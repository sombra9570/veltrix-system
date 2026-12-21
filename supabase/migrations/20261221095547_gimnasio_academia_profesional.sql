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

