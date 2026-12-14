-- Las claves de permisos del taller viven en workshop_perm_keys() / workshop_offered_keys() / workshop_perm_default().
-- Las listas compartidas (perm_catalog, role_offered_keys_base) solo las suman: el taller no vuelve a tocarlas.
-- Suma los permisos nuevos de la fase 2: adelanto, pedir repuestos, garantía, citas, recordatorios y reportes.

create or replace function public.workshop_perm_keys() returns text[]
  language sql immutable set search_path to 'public' as $$
  select array['workshop.create', 'workshop.assign', 'workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor',
    'workshop.price', 'workshop.remove_line', 'workshop.quote', 'workshop.progress', 'workshop.view_all', 'workshop.invoice',
    'workshop.deliver', 'workshop.deliver_unpaid', 'workshop.cancel', 'workshop.advance', 'workshop.parts_order',
    'workshop.warranty', 'workshop.appointments', 'workshop.reminders', 'workshop.reports'];
$$;

-- Qué permisos del taller se le pueden dar a cada rol
create or replace function public.workshop_offered_keys(p_role text) returns text[]
  language sql immutable set search_path to 'public' as $$
  select case
    when p_role in ('supervisor', 'manager', 'reception') then workshop_perm_keys()
    when p_role = 'technician' then array['workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor', 'workshop.progress',
      'workshop.view_all', 'workshop.remove_line', 'workshop.parts_order']
    when p_role = 'cashier' then array['workshop.invoice', 'workshop.deliver', 'workshop.deliver_unpaid', 'workshop.advance']
    else '{}'::text[] end;
$$;

-- Encendidos por defecto
create or replace function public.workshop_perm_default(p_role text, p_key text) returns boolean
  language sql immutable set search_path to 'public' as $$
  select case
    when p_role in ('supervisor', 'manager') then true
    when p_role = 'reception' then p_key in ('workshop.create', 'workshop.assign', 'workshop.diagnose', 'workshop.add_parts',
      'workshop.add_labor', 'workshop.quote', 'workshop.progress', 'workshop.view_all', 'workshop.remove_line',
      'workshop.invoice', 'workshop.deliver', 'workshop.advance', 'workshop.parts_order', 'workshop.warranty',
      'workshop.appointments', 'workshop.reminders')
    when p_role = 'technician' then p_key in ('workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor', 'workshop.progress')
    when p_role = 'cashier' then p_key in ('workshop.invoice', 'workshop.deliver', 'workshop.advance')
    else false end;
$$;
revoke all on function public.workshop_perm_keys() from public, anon, authenticated;
revoke all on function public.workshop_offered_keys(text) from public, anon, authenticated;
revoke all on function public.workshop_perm_default(text, text) from public, anon, authenticated;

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
    || workshop_perm_keys();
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
    else '{}'::text[] end) || workshop_offered_keys(p_role);
$function$;

create or replace function public.wo_my_perms(p_branch uuid) returns jsonb
  language sql stable security definer set search_path to 'public' as $$
  select jsonb_object_agg(replace(k, 'workshop.', ''), has_perm(k, p_branch)) from unnest(workshop_perm_keys()) k;
$$;
revoke all on function public.wo_my_perms(uuid) from public, anon, authenticated;
