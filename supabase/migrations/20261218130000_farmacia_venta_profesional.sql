-- Farmacia (y todo negocio que vende con lotes y vencimientos): lo que usa una farmacia profesional.
--   1. Vencidos bloqueados: la venta no saca stock de lotes vencidos ni retirados; si solo queda eso, avisa.
--   2. Lote del proveedor y retiro: al recibir se guarda el número de lote; "Retirar lote" lo bloquea para la venta.
--   3. Principio activo y laboratorio: el punto de venta busca por principio activo y ofrece sustitutos.
--   4. Receta: el producto marcado pide número de receta y médico; queda en la venta y en el recibo.
--      Los controlados además piden el paciente y van al libro de controlados.
--   5. Unidad suelta: el producto se vende por unidad o por caja (con su precio); el stock se cuenta en unidades.
-- Permisos nuevos (cada uno una sola acción, por rol o por persona desde el panel de permisos):
--   sales.controlled     : Dispensar controlados
--   inv.controlled_book  : Ver libro de controlados
--   inv.lot_block        : Retirar lote

-- 1. Producto: principio activo, laboratorio, receta, controlado y caja
alter table public.products
  add column if not exists active_ingredient text check (active_ingredient is null or length(active_ingredient) <= 120),
  add column if not exists laboratory text check (laboratory is null or length(laboratory) <= 80),
  add column if not exists rx_required boolean not null default false,
  add column if not exists controlled boolean not null default false,
  add column if not exists pack_units integer check (pack_units is null or pack_units between 2 and 10000),
  add column if not exists pack_price numeric(14,2) check (pack_price is null or pack_price >= 0);
create index if not exists products_ingredient_idx on public.products (company_id, lower(active_ingredient)) where active_ingredient is not null;

-- Lote: número del proveedor y retiro
alter table public.stock_lots
  add column if not exists lot_code text check (lot_code is null or length(lot_code) <= 40),
  add column if not exists blocked_at timestamptz,
  add column if not exists blocked_by uuid,
  add column if not exists blocked_note text check (blocked_note is null or length(blocked_note) <= 200);

-- Ítem vendido por caja: cuántas unidades trae cada caja (sin valor = por unidad)
alter table public.order_items
  add column if not exists pack_units integer check (pack_units is null or pack_units >= 2);

-- Dispensación con receta (y libro de controlados)
create table public.dispensations (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade,
  branch_id uuid not null references public.branches(id),
  order_id uuid not null references public.orders(id) on delete cascade,
  order_item_id uuid not null references public.order_items(id) on delete cascade,
  product_id uuid not null references public.products(id),
  qty numeric(12,3) not null check (qty > 0),
  controlled boolean not null default false,
  rx_number text not null check (length(rx_number) between 1 and 60),
  doctor text not null check (length(doctor) between 1 and 120),
  patient text check (patient is null or length(patient) <= 120),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
alter table public.dispensations enable row level security;
create index dispensations_item_idx on public.dispensations (order_item_id);
create index dispensations_book_idx on public.dispensations (branch_id, created_at desc) where controlled;
create trigger cuenta_solo_lectura after insert or delete or update on public.dispensations
  for each row execute function public.org_solo_lectura();

-- 2. Permisos de farmacia
create or replace function public.pharmacy_perm_keys()
 returns text[]
 language sql
 immutable
 set search_path to 'public'
as $function$
  select array['sales.controlled', 'inv.controlled_book', 'inv.lot_block'];
$function$;
revoke all on function public.pharmacy_perm_keys() from public, anon, authenticated;

create or replace function public.pharmacy_offered_keys(p_role text)
 returns text[]
 language sql
 immutable
 set search_path to 'public'
as $function$
  select (case when p_role in ('vendor', 'cashier', 'supervisor', 'manager') then array['sales.controlled'] else '{}'::text[] end)
      || (case when p_role in ('supervisor', 'manager', 'accountant', 'director', 'storekeeper') then array['inv.controlled_book'] else '{}'::text[] end)
      || (case when p_role in ('storekeeper', 'supervisor', 'manager') then array['inv.lot_block'] else '{}'::text[] end);
$function$;
revoke all on function public.pharmacy_offered_keys(text) from public, anon, authenticated;

-- Dispensar controlados y Ver libro de controlados: supervisor y administrador; al vendedor y al cajero
-- se lo da el dueño desde el panel de permisos. Retirar lote: almacenero, supervisor y administrador.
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
    || workshop_perm_keys() || distribution_perm_keys() || transport_perm_keys() || retail_perm_keys() || pharmacy_perm_keys();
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
    else '{}'::text[] end) || workshop_offered_keys(p_role) || distribution_offered_keys(p_role) || transport_offered_keys(p_role) || retail_offered_keys(p_role) || pharmacy_offered_keys(p_role);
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
    when p_key = 'sales.quote' then true
    when p_key = 'sales.wholesale_price' then p_role in ('supervisor', 'manager')
    when p_key in ('sales.controlled', 'inv.controlled_book') then p_role in ('supervisor', 'manager')
    when p_key = 'inv.lot_block' then p_role in ('storekeeper', 'supervisor', 'manager')
    when p_role = 'manager' then perm_default_base('supervisor', p_key)
    when p_key like 'workshop.%' then workshop_perm_default(p_role, p_key)
    when p_key = 'tables.remove_item' then p_role = 'supervisor' or p_key = any(role_offered_keys(p_role))
    when p_role in ('cashier','storekeeper','accountant','director','secretary','waiter','kitchen','technician','delivery','reception')
         and p_key = any(perm_catalog()) then p_key = any(role_default_keys(p_role))
    else perm_default_base(p_role, p_key) end;
$function$;

-- 3. Lotes que no se venden: retirados, o vencidos cuando la empresa lleva vencimientos
create or replace function public._lots_unsellable(p_wh uuid, p_product uuid, p_today date)
 returns numeric
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(sum(qty_left), 0) from stock_lots
   where warehouse_id = p_wh and product_id = p_product and qty_left > 0
     and (blocked_at is not null or (p_today is not null and expires_on < p_today));
$function$;
revoke all on function public._lots_unsellable(uuid, uuid, date) from public, anon, authenticated;

-- Lotes al mover stock:
--   entrada → vencimiento y número de lote (de la entrada manual o, en compras, el de cada producto);
--   venta → nunca de un lote retirado ni vencido; si lo que pide la venta solo está en esos lotes, avisa;
--   salida por vencido o devolución al proveedor → primero los lotes retirados o vencidos;
--   traspaso → el lote llega con su vencimiento, su número y su retiro.
create or replace function public.stock_lots_apply()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare c record; v_use boolean; v_left numeric; l record; v_take numeric; v_cost numeric := 0; v_took numeric := 0;
        v_exp date; v_code text; v_next numeric; v_xfer jsonb; v_el jsonb; v_trail jsonb := '[]'::jsonb; v_q numeric;
        v_today date; v_sale boolean; v_bad_first boolean; v_blk numeric; v_expd numeric; v_level numeric;
begin
  select inv_costing, inv_lots into c from companies where id = new.company_id;
  if not found then return new; end if;
  if c.inv_costing = 'last' and new.qty > 0 and new.unit_cost > 0 and new.movement_type = 'purchase' then
    update products set cost = new.unit_cost where id = new.product_id;
  end if;
  v_use := c.inv_costing = 'fifo' or c.inv_lots;
  if not v_use then return new; end if;

  if new.qty > 0 then
    -- Vencimiento y número de lote: los de la entrada manual o, en compras a proveedor, los de cada producto
    v_exp := coalesce(nullif(current_setting('veltrix.lot_expiry', true), '')::date,
                      nullif((nullif(current_setting('veltrix.lot_expiries', true), '')::jsonb) ->> new.product_id::text, '')::date);
    v_code := left(coalesce(nullif(current_setting('veltrix.lot_code', true), ''),
                            nullif((nullif(current_setting('veltrix.lot_codes', true), '')::jsonb) ->> new.product_id::text, '')), 40);
    v_left := new.qty;
    if new.movement_type = 'transfer_in' then
      v_xfer := nullif(current_setting('veltrix.xfer', true), '')::jsonb;
      if v_xfer is not null then
        for v_el in select * from jsonb_array_elements(v_xfer) loop
          exit when v_left <= 0;
          v_q := least((v_el->>'q')::numeric, v_left);
          insert into stock_lots (org_id, company_id, branch_id, warehouse_id, product_id, qty_in, qty_left, unit_cost, expires_on, received_at,
                                  lot_code, blocked_at, blocked_by, blocked_note)
          values (new.org_id, new.company_id, new.branch_id, new.warehouse_id, new.product_id, v_q, v_q, (v_el->>'c')::numeric,
                  nullif(v_el->>'e', '')::date, coalesce(nullif(v_el->>'r', '')::timestamptz, now()),
                  nullif(v_el->>'l', ''), nullif(v_el->>'k', '')::timestamptz, nullif(v_el->>'kb', '')::uuid, nullif(v_el->>'kn', ''));
          v_left := v_left - v_q;
        end loop;
        perform set_config('veltrix.xfer', '', true);
      end if;
    end if;
    if v_left > 0 then
      insert into stock_lots (org_id, company_id, branch_id, warehouse_id, product_id, qty_in, qty_left, unit_cost, expires_on, lot_code)
      values (new.org_id, new.company_id, new.branch_id, new.warehouse_id, new.product_id, v_left, v_left, new.unit_cost, v_exp, v_code);
    end if;
  else
    v_left := -new.qty;
    v_sale := new.movement_type = 'sale';
    v_bad_first := current_setting('veltrix.lot_bad_first', true) = '1';
    if c.inv_lots then v_today := branch_today(new.branch_id); end if;
    if v_sale then
      select coalesce(sum(qty_left) filter (where blocked_at is not null), 0),
             coalesce(sum(qty_left) filter (where blocked_at is null and expires_on < v_today), 0)
        into v_blk, v_expd
        from stock_lots where warehouse_id = new.warehouse_id and product_id = new.product_id and qty_left > 0;
      if v_blk + v_expd > 0 then
        -- El stock de la sucursal todavía no tiene esta venta: lo que se puede vender es el stock sin esos lotes
        select coalesce((select qty from stock_levels where warehouse_id = new.warehouse_id and product_id = new.product_id), 0) into v_level;
        if v_left > v_level - v_blk - v_expd then
          raise exception '%:%', case when v_expd > 0 then 'LOT_EXPIRED' else 'LOT_BLOCKED' end,
            (select name from products where id = new.product_id);
        end if;
      end if;
    end if;
    for l in select id, qty_left, unit_cost, expires_on, received_at, lot_code, blocked_at, blocked_by, blocked_note from stock_lots
              where warehouse_id = new.warehouse_id and product_id = new.product_id and qty_left > 0
                and (not v_sale or (blocked_at is null and (v_today is null or expires_on is null or expires_on >= v_today)))
              order by (case when v_bad_first and (blocked_at is not null or expires_on < v_today) then 0 else 1 end),
                       (case when c.inv_lots then expires_on end) nulls last, received_at, id for update loop
      exit when v_left <= 0;
      v_take := least(l.qty_left, v_left);
      update stock_lots set qty_left = qty_left - v_take where id = l.id;
      v_cost := v_cost + v_take * l.unit_cost; v_took := v_took + v_take; v_left := v_left - v_take;
      v_trail := v_trail || jsonb_build_object('q', v_take, 'c', l.unit_cost, 'e', l.expires_on, 'r', l.received_at,
                                               'l', l.lot_code, 'k', l.blocked_at, 'kb', l.blocked_by, 'kn', l.blocked_note);
    end loop;
    if new.movement_type = 'transfer_out' then
      perform set_config('veltrix.xfer', v_trail::text, true);
    end if;
    if c.inv_costing = 'fifo' and v_took > 0 then
      new.unit_cost := round((v_cost + v_left * new.unit_cost) / (v_took + v_left), 4);
    end if;
  end if;

  if c.inv_costing = 'fifo' then
    select unit_cost into v_next from stock_lots
     where company_id = new.company_id and product_id = new.product_id and qty_left > 0
     order by received_at, id limit 1;
    if found then update products set cost = v_next where id = new.product_id; end if;
  end if;
  return new;
end $function$;

-- Recibir mercadería: el número de lote viaja como el vencimiento
create or replace function public._stock_receive(p_branch uuid, p_supplier uuid, p_items jsonb, p_doc_ref text, p_due_days integer)
 returns numeric
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_wh uuid; v_cur char(3); it jsonb; v_pid uuid; v_qty numeric; v_cost numeric;
        v_total numeric := 0; v_purchase uuid; v_onhand numeric; v_old numeric; v_ref uuid := gen_random_uuid();
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found then raise exception 'Sucursal inexistente'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'Agregue productos';
  end if;
  if jsonb_array_length(p_items) > 200 then raise exception 'Demasiados ítems'; end if;
  select base_currency into v_cur from companies where id = b.company_id;
  v_wh := ensure_default_warehouse(b.id);

  for it in select * from jsonb_array_elements(p_items) loop
    v_pid := (it->>'product_id')::uuid; v_qty := (it->>'qty')::numeric; v_cost := coalesce((it->>'cost')::numeric, 0);
    if v_qty is null or v_qty <= 0 or v_cost < 0 then raise exception 'Cantidad o costo inválido'; end if;
    if not exists (select 1 from products where id = v_pid and company_id = b.company_id and deleted_at is null
                     and product_type in ('good', 'ingredient')) then
      raise exception 'Producto inválido';
    end if;
    if length(trim(coalesce(it->>'lot', ''))) > 40 then raise exception 'LOT_CODE_LONG'; end if;
  end loop;

  if p_supplier is not null then
    if not org_has_module(b.org_id, 'purchasing') then raise exception 'MODULE_PURCHASING'; end if;
    if not exists (select 1 from suppliers where id = p_supplier and company_id = b.company_id and deleted_at is null) then
      raise exception 'Proveedor inválido';
    end if;
    insert into purchases (org_id, company_id, branch_id, supplier_id, warehouse_id, currency, supplier_doc_ref, due_date, created_by)
    values (b.org_id, b.company_id, b.id, p_supplier, v_wh, v_cur, nullif(trim(coalesce(p_doc_ref, '')), ''),
            case when p_due_days is not null then current_date + greatest(p_due_days, 0) end, auth.uid())
    returning id into v_purchase;
    insert into purchase_items (org_id, purchase_id, product_id, qty, unit_cost)
    select b.org_id, v_purchase, (x->>'product_id')::uuid, (x->>'qty')::numeric, coalesce((x->>'cost')::numeric, 0)
      from jsonb_array_elements(p_items) x;
    -- El vencimiento y el número de lote de cada producto viajan a los lotes que crea la recepción
    perform set_config('veltrix.lot_expiries',
      coalesce((select jsonb_object_agg(x->>'product_id', x->>'expires')::text
                  from jsonb_array_elements(p_items) x
                 where nullif(trim(coalesce(x->>'expires', '')), '') is not null), ''), true);
    perform set_config('veltrix.lot_codes',
      coalesce((select jsonb_object_agg(x->>'product_id', trim(x->>'lot'))::text
                  from jsonb_array_elements(p_items) x
                 where nullif(trim(coalesce(x->>'lot', '')), '') is not null), ''), true);
    perform _receive_purchase(v_purchase);
    perform set_config('veltrix.lot_expiries', '', true);
    perform set_config('veltrix.lot_codes', '', true);
    select total_amount into v_total from purchases where id = v_purchase;
    return v_total;
  end if;

  for it in select * from jsonb_array_elements(p_items) loop
    v_pid := (it->>'product_id')::uuid; v_qty := (it->>'qty')::numeric; v_cost := coalesce((it->>'cost')::numeric, 0);
    select coalesce(sum(sl.qty), 0) into v_onhand
      from stock_levels sl join warehouses w on w.id = sl.warehouse_id
     where sl.product_id = v_pid and w.company_id = b.company_id and sl.qty > 0;
    select cost into v_old from products where id = v_pid;
    update products
       set cost = case when v_cost > 0 then round((v_onhand * v_old + v_qty * v_cost) / (v_onhand + v_qty), 4) else cost end,
           track_stock = true, updated_at = now()
     where id = v_pid;
    perform set_config('veltrix.lot_expiry', coalesce(nullif(trim(it->>'expires'), ''), ''), true);
    perform set_config('veltrix.lot_code', coalesce(nullif(trim(it->>'lot'), ''), ''), true);
    perform post_stock(b.id, v_wh, v_pid, v_qty, 'purchase', v_cost, 'manual_entry', v_ref,
                       nullif(left(trim(coalesce(p_doc_ref, '')), 120), ''));
    perform set_config('veltrix.lot_expiry', '', true);
    perform set_config('veltrix.lot_code', '', true);
    v_total := v_total + round(v_qty * v_cost, 2);
  end loop;
  return v_total;
end $function$;

-- Salida por vencido o devolución al proveedor: salen primero los lotes retirados o vencidos
create or replace function public.inv_out(p_branch uuid, p_product uuid, p_qty numeric, p_reason text, p_kind text default 'other'::text)
 returns numeric
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_wh uuid; v_have numeric; v_cost numeric;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_stock(b.id) then raise exception 'Sin permiso'; end if; if not has_perm('inv.out_' || case when p_kind in ('waste','damaged','expired','internal','supplier_return') then p_kind else 'other' end, b.id) then raise exception 'PERM_DENIED'; end if;
  if p_qty is null or p_qty <= 0 then raise exception 'Cantidad inválida'; end if;
  if coalesce(trim(p_reason), '') = '' then raise exception 'Indique el motivo de la salida'; end if;
  v_wh := ensure_default_warehouse(b.id);
  select coalesce((select qty from stock_levels where warehouse_id = v_wh and product_id = p_product), 0) into v_have;
  if p_qty > v_have then raise exception 'No hay suficiente stock'; end if;
  select cost into v_cost from products where id = p_product and company_id = b.company_id and deleted_at is null;
  if not found then raise exception 'Producto inválido'; end if;
  perform set_config('veltrix.lot_bad_first', case when p_kind in ('expired', 'supplier_return') then '1' else '' end, true);
  perform post_stock(b.id, v_wh, p_product, -p_qty, 'adjustment', v_cost, 'stock_out', null, left(trim(p_reason), 200));
  perform set_config('veltrix.lot_bad_first', '', true);
  return v_have - p_qty;
end $function$;

-- Lotes de la sucursal: con su número y si está retirado
create or replace function public.inv_lots_list(p_branch uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_cost boolean;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_stock(b.id) then raise exception 'Sin permiso'; end if;
  v_cost := has_perm('inv.see_cost', b.id);
  return coalesce((
    select jsonb_agg(x order by (x->>'expires_on') nulls last, x->>'received_at')
      from (
        select jsonb_build_object('id', l.id, 'product', p.name, 'unit', p.unit, 'qty', l.qty_left,
                 'cost', case when v_cost then l.unit_cost end, 'expires_on', l.expires_on, 'received_at', l.received_at,
                 'lot', l.lot_code, 'blocked', l.blocked_at is not null, 'blocked_note', l.blocked_note) x
          from stock_lots l join products p on p.id = l.product_id
         where l.branch_id = b.id and l.qty_left > 0
         limit 500
      ) s
  ), '[]'::jsonb);
end $function$;

-- Retirar un lote (alerta sanitaria, devolución, sospecha) o volver a habilitarlo; queda en la auditoría
create or replace function public.inv_lot_block(p_lot uuid, p_block boolean, p_note text default null)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare l stock_lots%rowtype; v_note text := nullif(left(trim(coalesce(p_note, '')), 200), '');
begin
  select * into l from stock_lots where id = p_lot for update;
  if not found then raise exception 'Lote inexistente'; end if;
  if not can_stock(l.branch_id) or not has_perm('inv.lot_block', l.branch_id) then raise exception 'PERM_DENIED'; end if;
  if p_block and v_note is null then raise exception 'LOT_BLOCK_REASON'; end if;
  if p_block then
    update stock_lots set blocked_at = now(), blocked_by = auth.uid(), blocked_note = v_note where id = l.id;
  else
    update stock_lots set blocked_at = null, blocked_by = null, blocked_note = null where id = l.id;
  end if;
  insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, old_data, new_data)
  values (l.org_id, l.branch_id, 'stock_lots', l.id, case when p_block then 'lot_block' else 'lot_release' end, auth.uid(),
          jsonb_build_object('blocked', l.blocked_at is not null, 'note', l.blocked_note),
          jsonb_build_object('blocked', p_block, 'note', v_note, 'lot', l.lot_code, 'qty', l.qty_left));
end $function$;
revoke all on function public.inv_lot_block(uuid, boolean, text) from public, anon;
grant execute on function public.inv_lot_block(uuid, boolean, text) to authenticated;

-- Venta: el stock que sale es en unidades (un ítem por caja saca sus unidades)
create or replace function public.apply_order_stock(p_order uuid, p_branch uuid, p_warehouse uuid, p_type text, p_sign integer)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_wh uuid := coalesce(p_warehouse, default_warehouse(p_branch)); it record; rc record;
        v_type stock_movement_type;
begin
  v_type := case when p_sign < 0 then 'sale_return'
                 when p_type = 'work_order' then 'work_order' else 'sale' end;
  -- Venta anulada o devuelta: sus equipos (IMEI) vuelven al inventario
  if p_sign < 0 then
    update stock_units u set status = 'in_stock', updated_at = now()
      from sale_units s where s.unit_id = u.id and s.order_id = p_order and s.returned_at is null and u.status = 'sold';
    update sale_units set returned_at = now() where order_id = p_order and returned_at is null;
  end if;
  for it in
    select oi.product_id, oi.qty * coalesce(oi.pack_units, 1) as qty, p.track_stock, p.cost
      from order_items oi join products p on p.id = oi.product_id
     where oi.order_id = p_order and oi.kitchen_status is distinct from 'cancelled'
  loop
    if it.track_stock then
      if v_wh is null then raise exception 'La sucursal no tiene almacén por defecto'; end if;
      perform post_stock(p_branch, v_wh, it.product_id, -it.qty * p_sign, v_type, it.cost, 'orders', p_order);
    end if;
    for rc in
      select r.ingredient_id, r.qty, p2.track_stock, p2.cost
        from recipes r join products p2 on p2.id = r.ingredient_id
       where r.product_id = it.product_id
    loop
      if rc.track_stock then
        if v_wh is null then raise exception 'La sucursal no tiene almacén por defecto'; end if;
        perform post_stock(p_branch, v_wh, rc.ingredient_id, -it.qty * rc.qty * p_sign,
                           case when p_sign < 0 then 'sale_return' else 'recipe_consumption' end::stock_movement_type,
                           rc.cost, 'orders', p_order);
      end if;
    end loop;
  end loop;
end $function$;

-- 4. Precio de un ítem: además de cotizado, por mayor y normal, el precio por caja
create or replace function public._sale_item_price(p_branch uuid, pr public.products, p_item jsonb, p_since timestamptz, p_seen boolean)
 returns numeric
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_seen numeric; q record;
begin
  if nullif(p_item->>'quote_line', '') is not null then
    select qi.unit_price, qi.product_id, qu.status, qu.valid_until, qu.branch_id, qu.company_id into q
      from quote_items qi join quotes qu on qu.id = qi.quote_id
     where qi.id = (p_item->>'quote_line')::uuid
       for update of qu;
    if not found or q.company_id <> pr.company_id or q.product_id <> pr.id then raise exception 'QUOTE_GONE'; end if;
    if q.status <> 'open' then raise exception 'QUOTE_CLOSED'; end if;
    if q.valid_until < branch_today(q.branch_id) then raise exception 'QUOTE_EXPIRED'; end if;
    return q.unit_price;
  end if;
  if p_item ? 'tier' and p_item->>'tier' not in ('wholesale', 'pack') then raise exception 'Precio inválido'; end if;
  -- Por caja: el precio de la caja que vio el cajero (si fue real), o el actual
  if p_item->>'tier' = 'pack' then
    if pr.pack_units is null or pr.pack_price is null then raise exception 'PACK_NONE:%', pr.name; end if;
    if p_seen and jsonb_typeof(p_item->'price') = 'number' then
      v_seen := (p_item->>'price')::numeric;
      if v_seen = any(price_seen_values(pr.org_id, 'products', pr.id, 'pack_price', pr.pack_price, p_since)) then return v_seen; end if;
    end if;
    return pr.pack_price;
  end if;
  if p_item->>'tier' = 'wholesale' then
    if not has_perm('sales.wholesale_price', p_branch) then raise exception 'WHOLESALE_OFF'; end if;
    if pr.wholesale_price is null then raise exception 'WHOLESALE_NONE:%', pr.name; end if;
    if jsonb_typeof(p_item->'price') = 'number' then
      v_seen := (p_item->>'price')::numeric;
      if v_seen = any(price_seen_values(pr.org_id, 'products', pr.id, 'wholesale_price', pr.wholesale_price, p_since)) then return v_seen; end if;
    end if;
    return pr.wholesale_price;
  end if;
  if p_seen and jsonb_typeof(p_item->'price') = 'number' then
    v_seen := (p_item->>'price')::numeric;
    if v_seen = any(price_seen_values(pr.org_id, 'products', pr.id, 'unit_price', pr.unit_price, p_since)) then return v_seen; end if;
  end if;
  return pr.unit_price;
end $function$;
revoke all on function public._sale_item_price(uuid, public.products, jsonb, timestamptz, boolean) from public, anon, authenticated;

-- Unidades de la caja del ítem (sin valor = por unidad); por caja la cantidad es entera
create or replace function public._sale_pack(pr public.products, p_item jsonb, p_qty numeric)
 returns integer
 language plpgsql
 set search_path to 'public'
as $function$
begin
  if p_item->>'tier' is distinct from 'pack' then
    perform _sale_qty_check(pr, p_qty);
    return null;
  end if;
  if pr.pack_units is null or pr.pack_price is null then raise exception 'PACK_NONE:%', pr.name; end if;
  if p_qty <> trunc(p_qty) then raise exception 'QTY_WHOLE:%', pr.name; end if;
  return pr.pack_units;
end $function$;
revoke all on function public._sale_pack(public.products, jsonb, numeric) from public, anon, authenticated;

-- Receta del ítem: el producto con receta pide número y médico; el controlado además el paciente y el permiso
create or replace function public._rx_record(b public.branches, pr public.products, p_item jsonb, p_order uuid, p_order_item uuid, p_units numeric)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_no text := left(trim(coalesce(p_item->'rx'->>'no', '')), 60); v_doc text := left(trim(coalesce(p_item->'rx'->>'doctor', '')), 120);
        v_pat text := left(trim(coalesce(p_item->'rx'->>'patient', '')), 120);
begin
  if not (pr.rx_required or pr.controlled) then return; end if;
  if pr.controlled and not has_perm('sales.controlled', b.id) then raise exception 'CONTROLLED_OFF'; end if;
  if v_no = '' or v_doc = '' then raise exception 'RX_NEEDED:%', pr.name; end if;
  if pr.controlled and v_pat = '' then raise exception 'RX_PATIENT:%', pr.name; end if;
  insert into dispensations (org_id, company_id, branch_id, order_id, order_item_id, product_id, qty, controlled, rx_number, doctor, patient)
  values (b.org_id, b.company_id, b.id, p_order, p_order_item, pr.id, p_units, pr.controlled, v_no, v_doc, nullif(v_pat, ''));
end $function$;
revoke all on function public._rx_record(public.branches, public.products, jsonb, uuid, uuid, numeric) from public, anon, authenticated;

-- 5. Vender al contado: por unidad o por caja, y con receta cuando el producto la pide
create or replace function public.create_sale(p_branch uuid, p_items jsonb, p_notes text, p_discount numeric default 0, p_at timestamp with time zone default null::timestamp with time zone, p_customer uuid default null::uuid, p_type order_type default 'counter'::order_type)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_cur char(3); v_order uuid; v_customer uuid; it jsonb; pr products%rowtype; v_qty numeric;
  v_pct numeric := coalesce(p_discount, 0); v_cap numeric; v_full numeric := 0; v_net numeric := 0; v_price numeric;
  v_opt jsonb; v_base numeric; v_item uuid; v_pack integer;
  -- Desde cuándo un precio cuenta como visto: una semana antes de la venta
  v_since timestamptz := least(coalesce(p_at, now()), now()) - interval '7 days';
  v_unit numeric; v_delta numeric; v_seen numeric; v_lo numeric; v_hi numeric;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found then raise exception 'Sucursal inexistente'; end if;
  if not can_sell(b.id) then raise exception 'Sin permiso para vender en esta sucursal'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'El pedido no tiene ítems'; end if;
  if jsonb_array_length(p_items) > 200 then raise exception 'Demasiados ítems en un solo pedido'; end if;
  if v_pct < 0 or v_pct >= 100 then raise exception 'Descuento inválido'; end if;
  if v_pct > 0 then
    v_cap := my_limit('discount_pct', b.id);
    if v_cap is not null and v_pct > v_cap then raise exception 'DISCOUNT_OVER_LIMIT:%', v_cap; end if;
  end if;
  select base_currency into v_cur from companies where id = b.company_id;
  -- Cliente elegido en caja (de la empresa); sin cliente, Consumidor final
  if p_customer is not null then
    select id into v_customer from customers
     where id = p_customer and company_id = b.company_id and (not is_walk_in or branch_id = b.id) and deleted_at is null;
    if v_customer is null then raise exception 'Cliente inexistente'; end if;
  end if;
  -- Preventa o venta en el momento: según los permisos de quien vende
  perform check_sale_type(b.id, coalesce(p_type, 'counter'), v_customer);
  if v_customer is null then v_customer := walk_in_customer(b.id); end if;
  perform ensure_default_warehouse(b.id);
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, notes)
  values (b.id, v_customer, auth.uid(), 'cash', v_cur, coalesce(p_type, 'counter'),
          nullif(concat_ws(' · ', nullif(trim(coalesce(p_notes, '')), ''), case when v_pct > 0 then 'Descuento ' || v_pct || '%' end), ''))
  returning id into v_order;
  for it in select * from jsonb_array_elements(p_items) loop
    v_qty := (it->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 or v_qty > 100000 then raise exception 'Cantidad inválida'; end if;
    select * into pr from products where id = (it->>'product_id')::uuid and company_id = b.company_id and is_active and is_sellable and deleted_at is null;
    if not found then raise exception 'Producto no disponible'; end if;
    v_pack := _sale_pack(pr, it, v_qty);
    v_opt := item_options_check(pr.id, it->'options');
    -- Precio del producto: cotizado, por mayor o el que vio el cajero (si fue real); si no, el actual
    v_unit := _sale_item_price(b.id, pr, it, v_since, true);
    -- Opciones: lo que sumaron al verlas, si está entre lo mínimo y lo máximo que pudieron sumar; si no, lo actual
    v_delta := (v_opt->>'delta')::numeric;
    if jsonb_typeof(it->'delta') = 'number' and jsonb_array_length(v_opt->'ids') > 0 then
      v_seen := (it->>'delta')::numeric;
      select coalesce(sum((select min(x) from unnest(s.vals) x)), 0), coalesce(sum((select max(x) from unnest(s.vals) x)), 0)
        into v_lo, v_hi
        from (select price_seen_values(mo.org_id, 'modifier_options', mo.id, 'price_delta', mo.price_delta, v_since) vals
                from modifier_options mo where mo.id in (select x::uuid from jsonb_array_elements_text(v_opt->'ids') x)) s;
      if v_seen between v_lo and v_hi then v_delta := v_seen; end if;
    end if;
    v_base := v_unit + v_delta;
    v_price := round(v_base * (1 - v_pct / 100), 2);
    v_full := v_full + v_qty * v_base; v_net := v_net + v_qty * v_price;
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate, pack_units)
    values (b.org_id, v_order, pr.id, pr.name || coalesce(' (x' || v_pack || ')', '') || coalesce(' · ' || (v_opt->>'label'), ''), v_qty, v_price, pr.tax_rate, v_pack)
    returning id into v_item;
    -- Receta: número, médico y (controlado) paciente; las unidades que salen
    perform _rx_record(b, pr, it, v_order, v_item, v_qty * coalesce(v_pack, 1));
    insert into order_item_modifiers (org_id, order_item_id, option_id, name, price_delta)
    select b.org_id, v_item, mo.id, mo.name, mo.price_delta from modifier_options mo
     where mo.id in (select x::uuid from jsonb_array_elements_text(v_opt->'ids') x);
    -- Producto controlado por IMEI: los equipos elegidos salen vendidos, con su garantía
    perform _units_sell(v_item, it->'units');
  end loop;
  perform _quotes_convert(v_order, p_items);
  update orders set status = 'confirmed' where id = v_order;
  if v_pct > 0 then
    insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
    values (b.org_id, b.id, 'orders', v_order, 'sale_discount', auth.uid(),
            jsonb_build_object('pct', v_pct, 'amount', round(v_full - v_net, 2)));
  end if;
  return v_order;
end $function$;

-- Vender a crédito: la misma regla de caja y receta
create or replace function public.create_credit_sale(p_branch uuid, p_customer uuid, p_items jsonb, p_count integer, p_every_days integer, p_first_due date, p_notes text default null::text, p_type order_type default 'counter'::order_type)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; c customers%rowtype; v_cur char(3); v_order uuid; it jsonb; pr products%rowtype;
        v_qty numeric; v_status approval_status; v_item uuid; v_pack integer;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found then raise exception 'Sucursal inexistente'; end if;
  if not can_sell(b.id) or not can_handle_customers(b.id) then raise exception 'Sin permiso para vender a crédito'; end if;
  if not has_perm('sales.credit', b.id) then raise exception 'Tu usuario no tiene permiso para vender a crédito'; end if;
  if not org_uses_credit(b.org_id) then raise exception 'CREDIT_OFF'; end if;
  select * into c from customers where id = p_customer and company_id = b.company_id and deleted_at is null;
  if not found or c.is_walk_in then raise exception 'Elija un cliente registrado'; end if;
  -- Preventa o venta en el momento: según los permisos de quien vende
  perform check_sale_type(b.id, coalesce(p_type, 'counter'), c.id);
  if p_count is null or p_count < 1 or p_count > 120 then raise exception 'Número de cuotas inválido'; end if;
  if p_every_days is null or p_every_days < 1 or p_every_days > 92 then raise exception 'Frecuencia inválida'; end if;
  if p_first_due is null or p_first_due < branch_today(b.id) then raise exception 'Fecha de primera cuota inválida'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'El pedido no tiene ítems';
  end if;

  select base_currency into v_cur from companies where id = b.company_id;
  perform ensure_default_warehouse(b.id);

  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, notes)
  values (b.id, c.id, auth.uid(), 'credit', v_cur, coalesce(p_type, 'counter'), nullif(trim(coalesce(p_notes, '')), ''))
  returning id into v_order;

  for it in select * from jsonb_array_elements(p_items) loop
    v_qty := (it->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 or v_qty > 100000 then raise exception 'Cantidad inválida'; end if;
    select * into pr from products
     where id = (it->>'product_id')::uuid and company_id = b.company_id and is_active and is_sellable and deleted_at is null;
    if not found then raise exception 'Producto no disponible'; end if;
    v_pack := _sale_pack(pr, it, v_qty);
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate, pack_units)
    values (b.org_id, v_order, pr.id, pr.name || coalesce(' (x' || v_pack || ')', ''), v_qty, _sale_item_price(b.id, pr, it, now() - interval '7 days', false), pr.tax_rate, v_pack)
    returning id into v_item;
    perform _rx_record(b, pr, it, v_order, v_item, v_qty * coalesce(v_pack, 1));
  end loop;

  perform _quotes_convert(v_order, p_items);
  perform generate_installments(v_order, p_count, p_every_days, p_first_due, false);
  update orders set status = 'confirmed' where id = v_order;
  select approval_status into v_status from orders where id = v_order;
  return jsonb_build_object('order_id', v_order, 'approval', v_status);
end $function$;

-- La cotización es por unidad (la caja se elige al vender)
create or replace function public.save_quote(p_branch uuid, p_items jsonb, p_customer uuid default null, p_valid_days integer default 15, p_notes text default null)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_cur char(3); v_id uuid; v_no integer; it jsonb; pr products%rowtype; v_qty numeric; v_price numeric;
        v_total numeric := 0; v_pos integer := 0;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found then raise exception 'Sucursal inexistente'; end if;
  if not can_sell(b.id) then raise exception 'Sin permiso para vender en esta sucursal'; end if;
  if not has_perm('sales.quote', b.id) then raise exception 'QUOTE_OFF'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'El pedido no tiene ítems'; end if;
  if jsonb_array_length(p_items) > 200 then raise exception 'Demasiados ítems en un solo pedido'; end if;
  if p_valid_days is null or p_valid_days < 1 or p_valid_days > 90 then raise exception 'QUOTE_DAYS'; end if;
  if p_customer is not null and not exists (select 1 from customers where id = p_customer and company_id = b.company_id and not is_walk_in and deleted_at is null) then
    raise exception 'Cliente inexistente';
  end if;
  select base_currency into v_cur from companies where id = b.company_id;
  -- Número correlativo por empresa
  perform pg_advisory_xact_lock(hashtext('quote:' || b.company_id::text));
  select coalesce(max(number), 0) + 1 into v_no from quotes where company_id = b.company_id;
  insert into quotes (org_id, company_id, branch_id, number, customer_id, currency, valid_until, notes)
  values (b.org_id, b.company_id, b.id, v_no, p_customer, v_cur, branch_today(b.id) + p_valid_days, nullif(trim(coalesce(p_notes, '')), ''))
  returning id into v_id;
  for it in select * from jsonb_array_elements(p_items) loop
    if it ? 'quote_line' or it->>'tier' = 'pack' or jsonb_array_length(coalesce(it->'options', '[]'::jsonb)) > 0 or jsonb_array_length(coalesce(it->'units', '[]'::jsonb)) > 0 then
      raise exception 'QUOTE_ITEM';
    end if;
    v_qty := (it->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 or v_qty > 100000 then raise exception 'Cantidad inválida'; end if;
    select * into pr from products where id = (it->>'product_id')::uuid and company_id = b.company_id and is_active and is_sellable and deleted_at is null;
    if not found then raise exception 'Producto no disponible'; end if;
    perform _sale_qty_check(pr, v_qty);
    v_price := _sale_item_price(b.id, pr, it, now() - interval '7 days', true);
    v_pos := v_pos + 1;
    insert into quote_items (org_id, quote_id, product_id, description, qty, unit_price, tier, position)
    values (b.org_id, v_id, pr.id, pr.name, v_qty, v_price, case when it->>'tier' = 'wholesale' then 'wholesale' end, v_pos);
    v_total := v_total + round(v_qty * v_price, 2);
  end loop;
  update quotes set total = v_total where id = v_id;
  return jsonb_build_object('id', v_id, 'number', v_no, 'total', v_total);
end $function$;

-- 8. Catálogo del punto de venta y de Productos: principio activo, laboratorio, receta, controlado y caja
create or replace function public.pos_catalog(p_branch uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare v_company uuid; v_wh uuid; v_whole boolean; v_today date;
begin
  if not can_sell(p_branch) then raise exception 'Sin permiso para vender en esta sucursal'; end if;
  select company_id into v_company from branches where id = p_branch;
  v_wh := default_warehouse(p_branch);
  -- El precio por mayor solo lo recibe quien puede venderlo
  v_whole := has_perm('sales.wholesale_price', p_branch);
  -- Con vencimientos: el stock que se ofrece no cuenta los lotes vencidos ni retirados
  if (select c.inv_lots from companies c where c.id = v_company) then v_today := branch_today(p_branch); end if;
  return (
    select coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'sku', p.sku, 'name', p.name, 'price', p.unit_price, 'type', p.product_type,
             'unit', p.unit, 'sold_out', p.sold_out or coalesce(portions_left(p.id, p_branch), 1) <= 0, 'left', portions_left(p.id, p_branch), 'mods', product_mods_json(p.id), 'station', p.kitchen_station, 'category', p.category_id, 'photo', p.photo_path,
             'stock', case when p.track_stock
                           then coalesce((select qty from stock_levels where warehouse_id = v_wh and product_id = p.id), 0) - _lots_unsellable(v_wh, p.id, v_today)
                      end,
             'units', case when p.serialized then
                        (select coalesce(jsonb_agg(jsonb_build_object('id', u.id, 'identifier', u.identifier) order by u.received_at), '[]'::jsonb)
                           from stock_units u where u.warehouse_id = v_wh and u.product_id = p.id and u.status = 'in_stock')
                      end,
             'warranty_days', case when p.serialized then p.warranty_days end,
             'barcode', p.barcode, 'fractional', p.fractional,
             'wholesale', case when v_whole then p.wholesale_price end,
             'ingredient', p.active_ingredient, 'lab', p.laboratory, 'rx', p.rx_required, 'controlled', p.controlled,
             'pack', case when p.pack_units is not null and p.pack_price is not null then jsonb_build_object('units', p.pack_units, 'price', p.pack_price) end)
           order by p.name), '[]'::jsonb)
      from products p
     where p.company_id = v_company and p.is_active and p.is_sellable and p.deleted_at is null
       and p.product_type in ('good', 'service', 'combo'));
end $function$;

create or replace function public.products_admin(p_company uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
begin
  if not can_manage_catalog(p_company) then raise exception 'Sin permiso'; end if;
  return jsonb_build_object(
    'branches', (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name) order by b.code), '[]'::jsonb)
                   from branches b where b.company_id = p_company and b.deleted_at is null and b.is_active),
    'products', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'id', p.id, 'sku', p.sku, 'name', p.name, 'price', p.unit_price, 'currency', p.currency,
               'model', p.model, 'size', p.size, 'color', p.color, 'type', p.product_type, 'track', p.track_stock, 'unit', p.unit, 'active', p.is_active,
               'cost', p.cost, 'category', p.category_id, 'photo', p.photo_path,
               'barcode', p.barcode, 'fractional', p.fractional, 'wholesale', p.wholesale_price,
               'ingredient', p.active_ingredient, 'lab', p.laboratory, 'rx', p.rx_required, 'controlled', p.controlled,
               'pack_units', p.pack_units, 'pack_price', p.pack_price,
               'recipe_n', (select count(*) from recipes r where r.product_id = p.id),
               'recipe_cost', (select round(sum(r.qty * coalesce(i.cost, 0)), 2) from recipes r join products i on i.id = r.ingredient_id where r.product_id = p.id),
               'stock', (select coalesce(jsonb_object_agg(w.branch_id, s.qty), '{}'::jsonb)
                           from stock_levels s join warehouses w on w.id = s.warehouse_id
                          where s.product_id = p.id and w.is_default))
             order by p.is_active desc, p.name), '[]'::jsonb)
        from products p
       where p.company_id = p_company and p.deleted_at is null and p.product_type in ('good', 'service', 'ingredient', 'combo'))
  );
end $function$;

-- 6. Producto de farmacia: principio activo, laboratorio, receta, controlado y caja.
--    Se guardan aparte, como los datos de venta (save_product queda igual); cambiar el precio de la caja
--    pide el mismo permiso que cambiar el precio.
create or replace function public.set_product_pharma_info(p_product uuid, p_ingredient text, p_lab text, p_rx boolean, p_controlled boolean,
                                                         p_pack_units integer, p_pack_price numeric)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare pr products%rowtype; v_ing text := nullif(trim(coalesce(p_ingredient, '')), ''); v_lab text := nullif(trim(coalesce(p_lab, '')), '');
        v_units integer := p_pack_units; v_price numeric := round(p_pack_price, 2); v_ctrl boolean := coalesce(p_controlled, false);
begin
  select * into pr from products where id = p_product and deleted_at is null;
  if not found then raise exception 'Producto inexistente'; end if;
  if not can_manage_catalog(pr.company_id) or not has_perm_company('products.edit', pr.company_id) then raise exception 'PERM_DENIED'; end if;
  if v_ing is not null and length(v_ing) > 120 or v_lab is not null and length(v_lab) > 80 then raise exception 'Texto demasiado largo'; end if;
  -- Caja: solo productos (no servicios, combos, insumos ni equipos con IMEI), con unidades y precio
  if pr.product_type <> 'good' or pr.serialized then v_units := null; v_price := null; end if;
  if (v_units is null) <> (v_price is null) then raise exception 'PACK_INCOMPLETE'; end if;
  if v_units is not null and (v_units < 2 or v_units > 10000) then raise exception 'PACK_UNITS'; end if;
  if v_price is not null and v_price < 0 then raise exception 'Precio inválido'; end if;
  if pr.pack_price is distinct from v_price and not (pr.created_at > now() - interval '10 minutes' and pr.created_by = auth.uid())
     and not has_perm_company('products.price', pr.company_id) then raise exception 'PERM_DENIED'; end if;
  update products
     set active_ingredient = v_ing, laboratory = v_lab,
         -- El controlado siempre pide receta
         rx_required = coalesce(p_rx, false) or v_ctrl, controlled = v_ctrl,
         pack_units = v_units, pack_price = v_price
   where id = pr.id;
end $function$;
revoke all on function public.set_product_pharma_info(uuid, text, text, boolean, boolean, integer, numeric) from public, anon;
grant execute on function public.set_product_pharma_info(uuid, text, text, boolean, boolean, integer, numeric) to authenticated;

-- 7. Recibo: cada ítem con receta lleva su número y su médico
create or replace function public.receipt_data(p_order uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare o orders%rowtype;
begin
  select * into o from orders where id = p_order and deleted_at is null;
  if not found or not (o.vendor_id = auth.uid() or branch_reader(o.branch_id) or has_branch_role(o.branch_id, '{cashier,waiter}')) then
    raise exception 'Sin permiso';
  end if;
  return jsonb_build_object(
    'id', o.id, 'receipt_no', o.receipt_no, 'at', coalesce(o.confirmed_at, o.created_at), 'status', o.status, 'condition', o.payment_condition,
    'currency', o.currency, 'total', o.total_amount, 'tip', o.tip_amount, 'notes', o.notes,
    'paid', _order_paid(o.id),
    'invoice', case when o.invoice_no is not null then jsonb_build_object('no', o.invoice_no, 'code', o.invoice_code, 'at', o.invoiced_at) end,
    'company', (select jsonb_build_object('name', c.legal_name, 'tax_id', c.tax_id) from companies c where c.id = o.company_id),
    'branch', (select jsonb_build_object('name', b.name, 'address', b.address, 'timezone', b.timezone) from branches b where b.id = o.branch_id),
    'customer', (select case when c.is_walk_in then null else c.name end from customers c where c.id = o.customer_id),
    'vendor', (select full_name from profiles where id = o.vendor_id),
    'items', (select coalesce(jsonb_agg(jsonb_build_object('description', i.description, 'qty', i.qty, 'price', i.unit_price, 'total', i.line_total,
                'warranty', _item_warranty(i.id),
                'rx', (select jsonb_build_object('no', d.rx_number, 'doctor', d.doctor) from dispensations d where d.order_item_id = i.id limit 1))
                order by i.created_at), '[]'::jsonb) from order_items i where i.order_id = o.id),
    'installments', (select coalesce(jsonb_agg(jsonb_build_object('number', i.number, 'due', i.due_date, 'amount', i.amount) order by i.number), '[]'::jsonb) from installments i where i.order_id = o.id));
end $function$;

-- 9. Libro de controlados de la sucursal: cada dispensación con su receta, paciente y venta
create or replace function public.controlled_book(p_branch uuid, p_from date, p_to date)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_tz text;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not has_perm('inv.controlled_book', b.id) then raise exception 'PERM_DENIED'; end if;
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'Rango de fechas inválido'; end if;
  v_tz := coalesce(b.timezone, 'UTC');
  return coalesce((
    select jsonb_agg(jsonb_build_object('at', d.created_at, 'product', p.name, 'ingredient', p.active_ingredient, 'unit', p.unit,
             'qty', d.qty, 'rx', d.rx_number, 'doctor', d.doctor, 'patient', d.patient,
             'by', pf.full_name, 'receipt_no', o.receipt_no, 'order_id', o.id, 'status', o.status)
             order by d.created_at desc)
      from dispensations d
      join products p on p.id = d.product_id
      join orders o on o.id = d.order_id
      left join profiles pf on pf.id = d.created_by
     where d.branch_id = b.id and d.controlled
       and (d.created_at at time zone v_tz)::date between p_from and p_to
  ), '[]'::jsonb);
end $function$;
revoke all on function public.controlled_book(uuid, date, date) from public, anon;
grant execute on function public.controlled_book(uuid, date, date) to authenticated;
