-- Restaurante: cada acción con su propio permiso por rol, en el panel del administrador.
-- 1) El gerente ve en su panel las acciones de mesas, cocina, avisos e insumos (antes las tenía siempre, sin interruptor).
--    Siguen encendidas por defecto: no cambia nada hasta que el administrador apague alguna.
-- 2) "Atender mesas de otros" se cumple también para el gerente y el supervisor (antes los dejaba pasar sin mirar el permiso).
-- 3) Cocina: "Ver costos" en su panel (apagado por defecto, como hoy): con él, el costo del ingreso de insumos se guarda.
-- 4) Almacenero: "Agregar insumo" en su panel, encendido por defecto (ya veía el botón; sin el permiso le salía "sin permiso").
-- 5) Pedidos del menú QR: "Aceptar" y "Rechazar" con permiso propio cada uno, encendidos por defecto para quien hoy puede hacerlo.
-- 6) El aviso de pedido QR lleva al cajero a Vender, donde están los pedidos.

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
    'tables.remove_item', 'workshop.remove_line', 'workshop.invoice', 'ai.use',
    'payments.record_installment', 'payments.record_partial', 'collector.delete_installments', 'collector.delete_credits', 'collector.delete_customers', 'collector.delete_expenses', 'perms.manage', 'routes.assign', 'reports.supervisors', 'collectors.rate', 'customers.photo_gallery', 'loans.set_cap', 'customers.change_location', 'collectors.lock',
    'tables.void_sent', 'tables.discount', 'tables.transfer', 'tables.others', 'tables.close', 'kitchen.sold_out', 'tables.split', 'tables.reopen', 'tables.reservations', 'tables.release', 'supplies.view', 'supplies.create', 'supplies.receive', 'supplies.waste', 'supplies.delete', 'delivery.view', 'delivery.accept', 'delivery.assign', 'delivery.cash', 'tables.fire', 'tables.customer', 'org.branding', 'tables.qr_alert', 'tables.charge', 'kitchen.alert_new', 'tables.alert_new', 'tables.alert_preparing', 'tables.alert_ready', 'tables.alert_togo', 'kitchen.alert_late', 'kitchen.alert_void', 'tables.merge', 'tables.history',
    'tables.qr_accept', 'tables.qr_reject'];
$function$;

create or replace function public.role_offered_keys_base(p_role text)
 returns text[]
 language sql
 immutable
 set search_path to 'public'
as $function$
  select case p_role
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
    when 'technician' then array['customers.create','customers.edit','customers.view_docs','customers.upload_docs','products.see_code','workshop.remove_line','workshop.invoice']
    when 'delivery' then array['products.see_code']
    when 'reception' then array['customers.create','customers.edit','customers.view_docs','customers.upload_docs','products.see_code','sales.cancel_request','store.orders','cash.expense','cash.withdraw','cash.deposit','cash.change_fund','payments.reverse','workshop.remove_line','workshop.invoice','delivery.view','delivery.accept','delivery.assign','delivery.cash','tables.alert_togo','tables.qr_accept','tables.qr_reject']
    else '{}'::text[] end;
$function$;

create or replace function public.role_default_keys(p_role text)
 returns text[]
 language sql
 immutable
 set search_path to 'public'
as $function$
  select case p_role
    when 'cashier' then array['products.see_code','cash.expense','cash.withdraw','cash.deposit','cash.change_fund','payments.reverse','sales.cancel_request','store.orders','tables.transfer','tables.others','tables.close','tables.split','tables.reservations','tables.release','delivery.view','delivery.accept','delivery.cash','tables.customer','tables.alert_togo','tables.merge','tables.qr_accept','tables.qr_reject']
    when 'storekeeper' then array['products.see_code','products.create','products.edit','products.price','products.delete','inv.receive','inv.purchase','inv.adjust','inv.out_waste','inv.out_damaged','inv.out_expired','inv.out_internal','inv.out_supplier_return','inv.out_other','inv.transfer','inv.see_cost','inv.photo','store.photo','store.publish','store.edit_info','store.orders','supplies.create']
    when 'accountant' then array['reports.export','inv.see_cost','products.see_code','customers.view_docs']
    when 'director' then array['reports.export','inv.see_cost','products.see_code','customers.view_docs']
    when 'secretary' then array['reports.export','products.see_code','customers.view_docs']
    when 'waiter' then array['products.see_code','sales.cancel_request','tables.transfer','tables.others','tables.close','tables.split','tables.release','tables.fire','tables.customer','tables.alert_ready','tables.merge','tables.qr_accept','tables.qr_reject']
    when 'kitchen' then array['products.see_code','kitchen.sold_out','supplies.view','kitchen.alert_new','kitchen.alert_late','kitchen.alert_void']
    when 'technician' then array['customers.create','customers.edit','customers.view_docs','customers.upload_docs','products.see_code']
    when 'delivery' then array['products.see_code']
    when 'reception' then array['customers.create','customers.edit','customers.view_docs','customers.upload_docs','products.see_code','sales.cancel_request','store.orders','delivery.view','delivery.accept','delivery.cash','tables.alert_togo','tables.qr_accept','tables.qr_reject']
    else '{}'::text[] end;
$function$;

-- Mesa de otro mozo: el permiso "Atender mesas de otros" vale para todos los roles (el administrador lo tiene siempre)
create or replace function public.table_check(p_order orders, p_key text default null::text)
 returns void
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
begin
  if not can_serve_tables(p_order.branch_id) then raise exception 'Sin permiso'; end if;
  if p_order.vendor_id is distinct from auth.uid() and not has_perm('tables.others', p_order.branch_id) then
    raise exception 'TABLE_NOT_YOURS';
  end if;
  if p_key is not null and not has_perm(p_key, p_order.branch_id) then raise exception 'PERM_DENIED'; end if;
end $function$;

-- Pedido del menú QR: aceptar y rechazar, cada uno con su permiso
create or replace function public.table_request_resolve(p_request uuid, p_accept boolean, p_pay text, p_reason text default null::text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare r table_requests%rowtype; v_order uuid;
begin
  select * into r from table_requests where id = p_request for update;
  if not found then raise exception 'REQUEST_NOT_FOUND'; end if;
  if not can_serve_tables(r.branch_id) then raise exception 'PERM_DENIED'; end if;
  if not has_perm(case when p_accept then 'tables.qr_accept' else 'tables.qr_reject' end, r.branch_id) then raise exception 'PERM_DENIED'; end if;
  if r.status <> 'pending' then raise exception 'REQUEST_NOT_PENDING'; end if;
  if p_accept then
    v_order := open_table_order(r.table_id, null);
    perform add_table_items(v_order, r.items);
    if r.notes is not null or r.customer_name is not null then
      update orders set notes = concat_ws(' · ', nullif(notes, ''), 'QR' || coalesce(' ' || r.customer_name, ''), r.notes) where id = v_order;
    end if;
    update table_requests set status = 'accepted', order_id = v_order,
           pay_method = case when p_pay = 'qr' then 'qr' else 'cash' end, resolved_by = auth.uid(), resolved_at = now()
     where id = r.id;
    return v_order;
  end if;
  update table_requests set status = 'rejected', reject_reason = nullif(left(trim(coalesce(p_reason, '')), 200), ''),
         resolved_by = auth.uid(), resolved_at = now() where id = r.id;
  return null;
end $function$;

-- Aviso de pedido QR: el cajero llega a Vender, donde están los pedidos por aceptar
create or replace function public.push_claim_table(p_request uuid, p_event text)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare r table_requests%rowtype; v_n int; m record; v_ok boolean; v_subs jsonb := '[]'::jsonb; s record; v_table text; v_url text;
begin
  if p_event <> 'table' then return null; end if;
  select * into r from table_requests where id = p_request;
  if not found or r.status <> 'pending' or r.created_at < now() - interval '10 minutes' then return null; end if;
  insert into push_log (request_id, event, ref) values (r.id, 'table', 'new') on conflict do nothing;
  get diagnostics v_n = row_count;
  if v_n = 0 then return null; end if;
  select name into v_table from dining_tables where id = r.table_id;
  for m in select distinct on (mm.user_id) mm.user_id, mm.role::text as role, mm.branch_id from memberships mm
            where mm.org_id = r.org_id and mm.is_active and mm.deleted_at is null
              and (mm.branch_id = r.branch_id or mm.role in ('owner', 'manager') or mm.branch_id is null)
            order by mm.user_id, (mm.branch_id = r.branch_id) desc, mm.created_at
  loop
    perform set_config('request.jwt.claim.sub', m.user_id::text, true);
    v_ok := is_org_owner(r.org_id) or has_perm('tables.qr_alert', r.branch_id);
    if v_ok then
      v_url := case when is_org_owner(r.org_id) then '/dashboard/owner/mesas'
                    when m.role in ('supervisor', 'manager') then '/dashboard/supervisor/mesas'
                    when m.role = 'cashier' then '/dashboard/cashier/vender'
                    when m.role = 'waiter' then '/dashboard/waiter'
                    else '/dashboard' end;
      for s in select endpoint, p256dh, auth, lang from push_subscriptions where user_id = m.user_id loop
        v_subs := v_subs || jsonb_build_object('endpoint', s.endpoint, 'p256dh', s.p256dh, 'auth', s.auth, 'lang', s.lang, 'role', m.role, 'url', v_url);
      end loop;
    end if;
  end loop;
  perform set_config('request.jwt.claim.sub', '', true);
  return jsonb_build_object('customer', concat_ws(' · ', v_table, nullif(trim(coalesce(r.customer_name, '')), '')), 'kind', 'table', 'subs', v_subs);
end $function$;
