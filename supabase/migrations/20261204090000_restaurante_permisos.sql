-- Restaurante: permisos propios del rubro (una acción por permiso) y plato agotado.
--   tables.remove_item  quitar un plato que aún no empezó la cocina (ya existía)
--   tables.void_sent    anular un plato ya enviado a cocina (como en Toast/Square: por defecto solo el encargado)
--   tables.discount     descuento al cerrar la cuenta (por defecto solo el encargado; sigue el tope de % por rol)
--   tables.transfer     pasar la cuenta a otra mesa libre
--   tables.others       atender mesas abiertas por otro mozo
--   tables.close        cerrar la cuenta y enviarla a caja
--   kitchen.sold_out    marcar un plato como agotado (no se puede pedir hasta volver a activarlo)

-- 1) Plato agotado
alter table products add column if not exists sold_out boolean not null default false;

-- 2) Catálogo de permisos
create or replace function public.perm_catalog()
 returns text[] language sql immutable set search_path to 'public'
as $function$
  select array['cash.see_expected', 'cash.expense', 'cash.withdraw', 'cash.deposit', 'cash.change_fund',
    'sales.credit', 'customers.create', 'customers.edit', 'customers.view_docs', 'customers.upload_docs', 'collector.expenses', 'collector.pay_out',
    'loans.create', 'loans.customers', 'loans.interest', 'loans.cancel', 'loans.reschedule',
    'routes.liquidate', 'routes.invest', 'routes.approve_loans',
    'payments.reverse', 'products.create', 'products.edit', 'products.price', 'products.delete', 'products.see_code',
    'inv.receive', 'inv.purchase', 'inv.adjust',
    'inv.out_waste', 'inv.out_damaged', 'inv.out_expired', 'inv.out_internal', 'inv.out_supplier_return', 'inv.out_other',
    'inv.transfer', 'reports.export', 'sales.cancel_request', 'inv.see_cost', 'inv.photo',
    'store.photo', 'store.publish', 'store.edit_info', 'store.orders', 'store.assign',
    'tables.remove_item', 'workshop.remove_line', 'workshop.invoice', 'ai.use',
    'payments.record_installment', 'payments.record_partial', 'collector.delete_installments', 'collector.delete_credits', 'collector.delete_customers', 'collector.delete_expenses', 'perms.manage', 'routes.assign', 'reports.supervisors', 'collectors.rate', 'customers.photo_gallery', 'loans.set_cap', 'customers.change_location', 'collectors.lock',
    'tables.void_sent', 'tables.discount', 'tables.transfer', 'tables.others', 'tables.close', 'kitchen.sold_out'];
$function$;

-- 3) Qué permisos se ofrecen a cada rol (el panel solo los muestra si el negocio tiene restaurante)
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.role_offered_keys_base(text)'::regprocedure);
  n := replace(d, $x$when 'waiter' then array['products.see_code','sales.cancel_request','tables.remove_item']$x$,
                  $x$when 'waiter' then array['products.see_code','sales.cancel_request','tables.remove_item','tables.void_sent','tables.discount','tables.transfer','tables.others','tables.close']$x$);
  assert n <> d, 'mozo';
  d := n;
  n := replace(d, $x$when 'kitchen' then array['products.see_code']$x$,
                  $x$when 'kitchen' then array['products.see_code','kitchen.sold_out']$x$);
  assert n <> d, 'cocina';
  d := n;
  n := replace(d, $x$'sales.cancel_request','store.photo','store.publish','store.edit_info','store.orders','store.assign']
    when 'vendor'$x$,
                  $x$'sales.cancel_request','store.photo','store.publish','store.edit_info','store.orders','store.assign','tables.remove_item','tables.void_sent','tables.discount','tables.transfer','tables.others','tables.close']
    when 'vendor'$x$);
  assert n <> d, 'cajero';
  d := n;
  n := replace(d, $x$'collectors.rate','collectors.lock']$x$,
                  $x$'collectors.rate','collectors.lock','tables.remove_item','tables.void_sent','tables.discount','tables.transfer','tables.others','tables.close','kitchen.sold_out']$x$);
  assert n <> d, 'supervisor';
  execute n;

  -- Valores por defecto: el mozo y el cajero pasan la cuenta a otra mesa, atienden mesas de otros y cierran;
  -- anular lo enviado y los descuentos quedan para el encargado (como en las plataformas profesionales)
  d := pg_get_functiondef('public.role_default_keys(text)'::regprocedure);
  n := replace(d, $x$when 'waiter' then array['products.see_code','sales.cancel_request']$x$,
                  $x$when 'waiter' then array['products.see_code','sales.cancel_request','tables.transfer','tables.others','tables.close']$x$);
  assert n <> d, 'mozo por defecto';
  d := n;
  n := replace(d, $x$when 'kitchen' then array['products.see_code']$x$,
                  $x$when 'kitchen' then array['products.see_code','kitchen.sold_out']$x$);
  assert n <> d, 'cocina por defecto';
  d := n;
  n := replace(d, $x$'payments.reverse','sales.cancel_request','store.orders']
    when 'storekeeper'$x$,
                  $x$'payments.reverse','sales.cancel_request','store.orders','tables.transfer','tables.others','tables.close']
    when 'storekeeper'$x$);
  assert n <> d, 'cajero por defecto';
  execute n;
end $mig$;

-- 4) Revisión común de cada acción sobre una cuenta de mesa
create or replace function public.table_check(p_order orders, p_key text default null)
 returns void language plpgsql stable security definer set search_path to 'public'
as $function$
begin
  if not can_serve_tables(p_order.branch_id) then raise exception 'Sin permiso'; end if;
  -- Mesa abierta por otro mozo: hace falta el permiso de atender mesas de otros
  if p_order.vendor_id is distinct from auth.uid() and not is_branch_manager(p_order.branch_id)
     and not has_perm('tables.others', p_order.branch_id) then
    raise exception 'TABLE_NOT_YOURS';
  end if;
  if p_key is not null and not has_perm(p_key, p_order.branch_id) then raise exception 'PERM_DENIED'; end if;
end $function$;
revoke all on function public.table_check(orders, text) from public, anon;

-- 5) Agregar platos: mesa de otro según permiso y sin platos agotados
create or replace function public.add_table_items(p_order uuid, p_items jsonb, p_client uuid default null::uuid)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare o orders%rowtype; it jsonb; pr products%rowtype; v_qty numeric; v_new int;
begin
  select * into o from orders where id = p_order for update;
  if not found or o.status <> 'draft' or o.order_type <> 'dine_in' then raise exception 'La cuenta ya está cerrada'; end if;
  perform table_check(o);
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'El pedido no tiene ítems';
  end if;
  -- Idempotencia: si este mismo envío ya llegó (reintento tras un corte de señal), no se repite
  if p_client is not null then
    insert into table_send_batches (client_id, order_id) values (p_client, o.id) on conflict (client_id) do nothing;
    get diagnostics v_new = row_count;
    if v_new = 0 then return; end if;
  end if;
  for it in select * from jsonb_array_elements(p_items) loop
    v_qty := (it->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 or v_qty > 1000 then raise exception 'Cantidad inválida'; end if;
    select * into pr from products
     where id = (it->>'product_id')::uuid and company_id = o.company_id and is_active and is_sellable and deleted_at is null;
    if not found then raise exception 'Producto no disponible'; end if;
    if pr.sold_out then raise exception 'SOLD_OUT:%', pr.name; end if;
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate, notes)
    values (o.org_id, o.id, pr.id, pr.name, v_qty, pr.unit_price, pr.tax_rate,
            nullif(left(trim(coalesce(it->>'notes', '')), 200), ''));
  end loop;
end $function$;

-- 6) Quitar un plato: antes de cocina (quitar) o ya enviado (anular), cada uno con su permiso
create or replace function public.remove_table_item(p_item uuid)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare i order_items%rowtype; o orders%rowtype;
begin
  select * into i from order_items where id = p_item;
  if not found then raise exception 'Ítem inexistente'; end if;
  select * into o from orders where id = i.order_id for update;
  if o.status <> 'draft' then raise exception 'La cuenta ya está cerrada'; end if;
  if i.kitchen_status = 'cancelled' then return; end if;
  if i.kitchen_status is null or i.kitchen_status = 'pending' then
    perform table_check(o, 'tables.remove_item');
    delete from order_items where id = i.id;
  else
    perform table_check(o, 'tables.void_sent');
    update order_items set kitchen_status = 'cancelled' where id = i.id;
    insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
    values (o.org_id, o.branch_id, 'order_items', i.id, 'item_void', auth.uid(),
            jsonb_build_object('order', o.id, 'description', i.description, 'qty', i.qty, 'status', i.kitchen_status));
  end if;
end $function$;

-- 7) Estados de cocina: anular desde la cocina sigue el mismo permiso que anular en la mesa
create or replace function public.set_kitchen_item_status(p_item uuid, p_status kitchen_status)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare o orders%rowtype; v_cur kitchen_status;
begin
  select oi.kitchen_status into v_cur from order_items oi where oi.id = p_item;
  select o2.* into o from order_items oi join orders o2 on o2.id = oi.order_id where oi.id = p_item;
  if v_cur is null then raise exception 'Este ítem no pasa por cocina'; end if;
  if p_status = 'cancelled' then
    if o.status <> 'draft' then raise exception 'La cuenta ya se cerró: anule con un reverso'; end if;
    perform table_check(o, 'tables.void_sent');
  elsif p_status = 'served' then
    if not (is_branch_manager(o.branch_id) or has_branch_role(o.branch_id, '{waiter,kitchen,cashier}')) then
      raise exception 'Sin permiso';
    end if;
  elsif not (is_branch_manager(o.branch_id) or has_branch_role(o.branch_id, '{kitchen}')) then
    raise exception 'Solo cocina cambia este estado';
  end if;
  update order_items set kitchen_status = p_status where id = p_item;
end $function$;

-- 8) Cerrar la cuenta (con su permiso) y descuento solo con permiso de descuento
create or replace function public.close_table(p_order uuid, p_tip numeric, p_discount numeric default 0)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare o orders%rowtype; v_pct numeric := coalesce(p_discount, 0); v_cap numeric; v_full numeric;
begin
  select * into o from orders where id = p_order for update;
  if not found or o.status <> 'draft' then raise exception 'La cuenta ya está cerrada'; end if;
  perform table_check(o, 'tables.close');
  if coalesce(p_tip, 0) < 0 then raise exception 'Propina inválida'; end if;
  if v_pct < 0 or v_pct >= 100 then raise exception 'Descuento inválido'; end if;
  if v_pct > 0 then
    if not has_perm('tables.discount', o.branch_id) then raise exception 'PERM_DENIED'; end if;
    v_cap := my_limit('discount_pct', o.branch_id);
    if v_cap is not null and v_pct > v_cap then raise exception 'DISCOUNT_OVER_LIMIT:%', v_cap; end if;
    select coalesce(sum(line_total), 0) into v_full from order_items where order_id = o.id and kitchen_status is distinct from 'cancelled';
    update order_items set unit_price = round(unit_price * (1 - v_pct / 100), 2) where order_id = o.id;
    update orders set notes = concat_ws(' · ', nullif(notes, ''), 'Descuento ' || v_pct || '%') where id = o.id;
    insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
    values (o.org_id, o.branch_id, 'orders', o.id, 'sale_discount', auth.uid(),
            jsonb_build_object('pct', v_pct, 'amount', round(v_full - (select coalesce(sum(line_total), 0) from order_items where order_id = o.id and kitchen_status is distinct from 'cancelled'), 2)));
  end if;
  update orders set tip_amount = round(coalesce(p_tip, 0), 2), status = 'confirmed' where id = o.id;
end $function$;

-- 9) Pasar la cuenta a otra mesa libre de la misma sucursal
create or replace function public.transfer_table(p_order uuid, p_table uuid)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare o orders%rowtype; t dining_tables%rowtype;
begin
  select * into o from orders where id = p_order for update;
  if not found or o.status <> 'draft' or o.order_type <> 'dine_in' then raise exception 'La cuenta ya está cerrada'; end if;
  perform table_check(o, 'tables.transfer');
  select * into t from dining_tables where id = p_table and is_active;
  if not found or t.branch_id <> o.branch_id then raise exception 'Mesa inexistente'; end if;
  if t.id = o.table_id then return; end if;
  if exists (select 1 from orders where table_id = t.id and status = 'draft') then raise exception 'TABLE_BUSY'; end if;
  insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
  values (o.org_id, o.branch_id, 'orders', o.id, 'table_transfer', auth.uid(), jsonb_build_object('from', o.table_id, 'to', t.id));
  update orders set table_id = t.id where id = o.id;
end $function$;
revoke all on function public.transfer_table(uuid, uuid) from public, anon;
grant execute on function public.transfer_table(uuid, uuid) to authenticated;

-- 10) Plato agotado: lo marca la cocina (o el encargado) con su permiso
create or replace function public.set_product_sold_out(p_product uuid, p_value boolean)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare pr products%rowtype;
begin
  select * into pr from products where id = p_product and deleted_at is null;
  if not found then raise exception 'Producto no disponible'; end if;
  if not (is_org_owner(pr.org_id) or exists (
      select 1 from branches b where b.company_id = pr.company_id and b.deleted_at is null
         and (is_branch_manager(b.id) or has_branch_role(b.id, '{kitchen,supervisor}'))
         and has_perm('kitchen.sold_out', b.id))) then
    raise exception 'PERM_DENIED';
  end if;
  update products set sold_out = coalesce(p_value, false) where id = pr.id;
end $function$;
revoke all on function public.set_product_sold_out(uuid, boolean) from public, anon;
grant execute on function public.set_product_sold_out(uuid, boolean) to authenticated;

-- Platos de la carta para la pantalla de cocina (marcar agotado)
create or replace function public.kitchen_menu(p_branch uuid)
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $function$
declare v_company uuid;
begin
  if not (is_branch_manager(p_branch) or has_branch_role(p_branch, '{kitchen,supervisor}')) then raise exception 'Sin permiso'; end if;
  select company_id into v_company from branches where id = p_branch;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'sold_out', p.sold_out, 'station', p.kitchen_station)
                                    order by p.kitchen_station is null, p.name), '[]'::jsonb)
            from products p
           where p.company_id = v_company and p.is_active and p.is_sellable and p.deleted_at is null
             and p.product_type in ('good', 'combo'));
end $function$;
revoke all on function public.kitchen_menu(uuid) from public, anon;
grant execute on function public.kitchen_menu(uuid) to authenticated;

-- 11) Catálogos: el plato agotado se ve pero no se puede pedir
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.pos_catalog(uuid)'::regprocedure);
  n := replace(d, $x$'unit', p.unit,$x$, $x$'unit', p.unit, 'sold_out', p.sold_out,$x$);
  assert n <> d, 'pos_catalog';
  execute n;

  d := pg_get_functiondef('public.public_table_menu(text)'::regprocedure);
  n := replace(d, $x$'available', not p.track_stock$x$, $x$'available', not p.sold_out and (not p.track_stock$x$);
  n := replace(n, $x$product_id = p.id), 0) > 0)$x$, $x$product_id = p.id), 0) > 0))$x$);
  assert n <> d, 'public_table_menu';
  execute n;

  d := pg_get_functiondef('public.public_table_order(text,jsonb,text,text,text)'::regprocedure);
  n := replace(d, $x$    if not found then raise exception 'PRODUCT_UNAVAILABLE'; end if;$x$,
                  $x$    if not found or pr.sold_out then raise exception 'PRODUCT_UNAVAILABLE'; end if;$x$);
  assert n <> d, 'public_table_order';
  execute n;

  -- Tablero de mesas: indica si la mesa es del mozo que mira
  d := pg_get_functiondef('public.tables_board(uuid)'::regprocedure);
  n := replace(d, $x$'waiter', (select full_name$x$, $x$'mine', o.vendor_id = auth.uid(), 'waiter', (select full_name$x$);
  assert n <> d, 'tables_board';
  execute n;

  -- Caja: una cuenta de mesa se ve con el nombre de la mesa
  d := pg_get_functiondef('public.get_cashier_queue()'::regprocedure);
  n := replace(d, $x$select o.id, c.id, c.name, pv.full_name$x$,
                  $x$select o.id, c.id, coalesce((select dt.name from dining_tables dt where dt.id = o.table_id), c.name), pv.full_name$x$);
  assert n <> d, 'get_cashier_queue';
  execute n;
end $mig$;
