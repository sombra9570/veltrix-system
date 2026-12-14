-- ============================================================================
-- Taller, fase 3: repuestos conectados a compras e inventario (costo y margen), firma obligatoria al recibir,
-- diagrama de daños, inspección por semáforo con trabajos recomendados, paquetes de servicio con tiempo estándar,
-- reloj del técnico, venta a crédito a empresas, pago de comisiones, tablero en vivo y pantalla de TV, encuesta.
-- Base común: una sola forma de recibir mercadería (_stock_receive / _receive_purchase) y una sola forma de
-- agregar una línea a la orden (_wo_insert_line); las funciones públicas solo revisan permisos y las llaman.
-- ============================================================================

-- ---------- Permisos nuevos del taller ----------
create or replace function public.workshop_perm_keys() returns text[]
  language sql immutable set search_path to 'public' as $$
  select array['workshop.create', 'workshop.assign', 'workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor',
    'workshop.price', 'workshop.remove_line', 'workshop.quote', 'workshop.progress', 'workshop.view_all', 'workshop.invoice',
    'workshop.deliver', 'workshop.deliver_unpaid', 'workshop.cancel', 'workshop.advance', 'workshop.parts_order',
    'workshop.warranty', 'workshop.appointments', 'workshop.reminders', 'workshop.reports',
    'workshop.parts_receive', 'workshop.skip_signature', 'workshop.packages', 'workshop.invoice_credit', 'workshop.pay_commission'];
$$;

create or replace function public.workshop_offered_keys(p_role text) returns text[]
  language sql immutable set search_path to 'public' as $$
  select case
    when p_role in ('supervisor', 'manager') then workshop_perm_keys()
    when p_role = 'reception' then array_remove(array_remove(workshop_perm_keys(), 'workshop.advance'), 'workshop.pay_commission')
    when p_role = 'technician' then array['workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor', 'workshop.progress',
      'workshop.view_all', 'workshop.remove_line', 'workshop.parts_order']
    when p_role = 'cashier' then array['workshop.invoice', 'workshop.deliver', 'workshop.deliver_unpaid', 'workshop.advance', 'workshop.invoice_credit']
    when p_role = 'storekeeper' then array['workshop.parts_order', 'workshop.parts_receive']
    else '{}'::text[] end;
$$;

create or replace function public.workshop_perm_default(p_role text, p_key text) returns boolean
  language sql immutable set search_path to 'public' as $$
  select case
    when p_role in ('supervisor', 'manager') then true
    when p_role = 'reception' then p_key in ('workshop.create', 'workshop.assign', 'workshop.diagnose', 'workshop.add_parts',
      'workshop.add_labor', 'workshop.quote', 'workshop.progress', 'workshop.view_all', 'workshop.remove_line',
      'workshop.invoice', 'workshop.deliver', 'workshop.parts_order', 'workshop.warranty',
      'workshop.appointments', 'workshop.reminders')
    when p_role = 'technician' then p_key in ('workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor', 'workshop.progress')
    when p_role = 'cashier' then p_key in ('workshop.invoice', 'workshop.deliver', 'workshop.advance')
    when p_role = 'storekeeper' then p_key in ('workshop.parts_order', 'workshop.parts_receive')
    else false end;
$$;
revoke all on function public.workshop_perm_keys() from public, anon, authenticated;
revoke all on function public.workshop_offered_keys(text) from public, anon, authenticated;
revoke all on function public.workshop_perm_default(text, text) from public, anon, authenticated;

-- El almacén también trabaja en el taller (recibe los repuestos pedidos)
create or replace function public.can_work_shop(p_branch uuid) returns boolean
  language sql stable security definer set search_path to 'public' as $$
  select is_branch_manager(p_branch) or has_branch_role(p_branch, '{technician}')
      or (has_branch_role(p_branch, '{reception,cashier,storekeeper}')
          and 'workshop' = any(company_modules((select b.company_id from branches b where b.id = p_branch))));
$$;

-- ---------- Inventario: una sola forma de recibir mercadería ----------
-- Recepción de una compra ya cargada (costo promedio, stock y vencimiento a pagar). Sin revisar permisos: lo hace quien llama.
create or replace function public._receive_purchase(p_purchase uuid) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare pu purchases%rowtype; it record; v_total numeric; v_onhand numeric; v_cost numeric; v_terms int;
begin
  select * into pu from purchases where id = p_purchase for update;
  if not found or pu.status <> 'draft' then raise exception 'Compra inexistente o ya recibida'; end if;
  select coalesce(sum(line_total), 0) into v_total from purchase_items where purchase_id = pu.id;
  if v_total <= 0 then raise exception 'La compra no tiene ítems'; end if;
  for it in select product_id, qty, unit_cost from purchase_items where purchase_id = pu.id loop
    -- Costo promedio ponderado de la empresa
    select coalesce(sum(sl.qty), 0) into v_onhand
      from stock_levels sl join warehouses w on w.id = sl.warehouse_id
     where sl.product_id = it.product_id and w.company_id = pu.company_id and sl.qty > 0;
    select cost into v_cost from products where id = it.product_id;
    update products set cost = round((v_onhand * v_cost + it.qty * it.unit_cost) / (v_onhand + it.qty), 4), track_stock = true
     where id = it.product_id;
    perform post_stock(pu.branch_id, pu.warehouse_id, it.product_id, it.qty, 'purchase', it.unit_cost, 'purchases', pu.id);
  end loop;
  select payment_terms_days into v_terms from suppliers where id = pu.supplier_id;
  update purchases set status = 'received', received_at = now(), total_amount = v_total,
         due_date = coalesce(due_date, current_date + v_terms), updated_at = now()
   where id = pu.id;
end $$;

create or replace function public.receive_purchase(p_purchase uuid) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare v_branch uuid;
begin
  select branch_id into v_branch from purchases where id = p_purchase;
  if v_branch is null then raise exception 'Compra inexistente o ya recibida'; end if;
  if not (is_branch_manager(v_branch) or has_branch_role(v_branch, '{storekeeper}')) then
    raise exception 'Sin permiso para recibir mercadería';
  end if;
  perform _receive_purchase(p_purchase);
end $$;

-- Entrada de mercadería: con proveedor queda como compra recibida; sin proveedor, entrada manual. Sin revisar permisos.
create or replace function public._stock_receive(p_branch uuid, p_supplier uuid, p_items jsonb, p_doc_ref text, p_due_days integer) returns numeric
  language plpgsql security definer set search_path to 'public' as $$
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
    -- El vencimiento de cada producto viaja a los lotes que crea la recepción
    perform set_config('veltrix.lot_expiries',
      coalesce((select jsonb_object_agg(x->>'product_id', x->>'expires')::text
                  from jsonb_array_elements(p_items) x
                 where nullif(trim(coalesce(x->>'expires', '')), '') is not null), ''), true);
    perform _receive_purchase(v_purchase);
    perform set_config('veltrix.lot_expiries', '', true);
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
    perform post_stock(b.id, v_wh, v_pid, v_qty, 'purchase', v_cost, 'manual_entry', v_ref,
                       nullif(left(trim(coalesce(p_doc_ref, '')), 120), ''));
    perform set_config('veltrix.lot_expiry', '', true);
    v_total := v_total + round(v_qty * v_cost, 2);
  end loop;
  return v_total;
end $$;

create or replace function public.inv_receive(p_branch uuid, p_supplier uuid, p_items jsonb, p_doc_ref text default null, p_due_days integer default null) returns numeric
  language plpgsql security definer set search_path to 'public' as $$
begin
  if not exists (select 1 from branches where id = p_branch and deleted_at is null) or not can_stock(p_branch) then raise exception 'Sin permiso'; end if;
  if not has_perm(case when p_supplier is null then 'inv.receive' else 'inv.purchase' end, p_branch) then raise exception 'PERM_DENIED'; end if;
  return _stock_receive(p_branch, p_supplier, p_items, p_doc_ref, p_due_days);
end $$;
revoke all on function public._receive_purchase(uuid) from public, anon, authenticated;
revoke all on function public._stock_receive(uuid, uuid, jsonb, text, integer) from public, anon, authenticated;

-- ---------- Datos nuevos ----------
alter table public.order_items add column if not exists std_hours numeric(6,2);
alter table public.work_orders
  add column if not exists survey_rating smallint check (survey_rating between 1 and 5),
  add column if not exists survey_comment text,
  add column if not exists survey_at timestamptz;
alter table public.work_order_part_requests
  add column if not exists unit_cost numeric(14,4),
  add column if not exists received_by uuid references public.profiles(id),
  add column if not exists received_at timestamptz;

-- Inspección por semáforo: un punto por ítem revisado; lo no aprobado queda como trabajo recomendado
create table if not exists public.work_order_inspections (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null, branch_id uuid not null,
  work_order_id uuid not null references public.work_orders(id) on delete cascade,
  item text not null, status text not null check (status in ('green', 'yellow', 'red')),
  note text, estimate numeric(14,2) check (estimate >= 0), photo_path text,
  decision text check (decision in ('approved', 'declined')), decided_at timestamptz, decided_by uuid references public.profiles(id),
  line_id uuid,
  created_by uuid references public.profiles(id), updated_at timestamptz not null default now(),
  unique (work_order_id, item));
alter table public.work_order_inspections enable row level security;

-- Paquetes de servicio: repuestos + mano de obra + tiempo estándar
create table if not exists public.workshop_packages (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null, company_id uuid not null references public.companies(id),
  name text not null, labor_desc text, labor_price numeric(14,2) not null default 0 check (labor_price >= 0),
  std_hours numeric(6,2) check (std_hours >= 0), items jsonb not null default '[]'::jsonb,
  is_active boolean not null default true, created_by uuid references public.profiles(id),
  created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create index if not exists workshop_packages_company_idx on public.workshop_packages (company_id) where is_active;
alter table public.workshop_packages enable row level security;

-- Reloj del técnico: tramos de trabajo por persona
create table if not exists public.work_order_time (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null, branch_id uuid not null,
  work_order_id uuid not null references public.work_orders(id) on delete cascade,
  user_id uuid not null references public.profiles(id),
  started_at timestamptz not null default now(), ended_at timestamptz,
  check (ended_at is null or ended_at >= started_at));
create index if not exists work_order_time_user_idx on public.work_order_time (user_id) where ended_at is null;
create index if not exists work_order_time_wo_idx on public.work_order_time (work_order_id);
alter table public.work_order_time enable row level security;

-- Pagos de comisión a técnicos
create table if not exists public.workshop_commission_payouts (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null, branch_id uuid not null references public.branches(id), user_id uuid not null references public.profiles(id),
  period_from date not null, period_to date not null, amount numeric(14,2) not null check (amount > 0),
  cash_movement_id uuid references public.cash_movements(id),
  paid_by uuid references public.profiles(id), paid_at timestamptz not null default now(),
  check (period_to >= period_from));
create index if not exists workshop_commission_payouts_idx on public.workshop_commission_payouts (branch_id, user_id, period_from);
alter table public.workshop_commission_payouts enable row level security;

-- Avisos en vivo del taller (lista y tablero se actualizan solos)
drop trigger if exists live_work_orders on public.work_orders;
create trigger live_work_orders after insert or update on public.work_orders for each row execute function live_ping('workshop');
drop trigger if exists live_work_order_parts on public.work_order_part_requests;
create trigger live_work_order_parts after insert or update on public.work_order_part_requests for each row execute function live_ping('workshop');

-- ---------- Líneas de la orden: una sola forma de agregarlas ----------
-- p_price null: precio de lista (o 0 en un retorno en garantía). Sin revisar permisos: lo hace quien llama.
create or replace function public._wo_insert_line(w work_orders, p_product uuid, p_description text, p_qty numeric, p_price numeric,
    p_std_hours numeric default null) returns uuid
  language plpgsql security definer set search_path to 'public' as $$
declare o orders%rowtype; pr products%rowtype; v_price numeric; v_id uuid;
begin
  if w.status in ('delivered', 'cancelled') then raise exception 'WO_CLOSED'; end if;
  select * into o from orders where id = w.order_id;
  if o.status <> 'draft' then raise exception 'La orden ya fue facturada'; end if;
  if p_qty is null or p_qty <= 0 or p_qty > 10000 then raise exception 'Cantidad inválida'; end if;
  if p_product is not null then
    select * into pr from products where id = p_product and company_id = o.company_id and is_active and deleted_at is null;
    if not found then raise exception 'Producto no disponible'; end if;
    v_price := coalesce(round(p_price, 2), case when w.warranty_of is not null then 0 else pr.unit_price end);
    if v_price < 0 then raise exception 'Precio inválido'; end if;
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate, item_kind)
    values (o.org_id, o.id, pr.id, pr.name, p_qty, v_price, pr.tax_rate,
            case when pr.product_type = 'service' then 'service' else 'product' end)
    returning id into v_id;
  else
    if coalesce(trim(p_description), '') = '' then raise exception 'Describa el trabajo'; end if;
    v_price := coalesce(round(p_price, 2), 0);
    if v_price < 0 then raise exception 'Precio inválido'; end if;
    -- La mano de obra va sin impuesto (la factura fiscal lo define después)
    insert into order_items (org_id, order_id, description, qty, unit_price, tax_rate, item_kind, technician_id, std_hours)
    values (o.org_id, o.id, left(trim(p_description), 200), p_qty, v_price, 0, 'labor', w.technician_id, p_std_hours)
    returning id into v_id;
  end if;
  return v_id;
end $$;
revoke all on function public._wo_insert_line(work_orders, uuid, text, numeric, numeric, numeric) from public, anon, authenticated;

create or replace function public.wo_add_line(p_wo uuid, p_product uuid, p_description text, p_qty numeric, p_price numeric) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype; v_list numeric;
begin
  w := _wo_for(p_wo, case when p_product is null then 'workshop.add_labor' else 'workshop.add_parts' end);
  if p_product is null and p_price is null then raise exception 'Precio inválido'; end if;
  -- Un repuesto a otro precio que el de lista necesita permiso (salvo sin cobro en garantía)
  if p_product is not null and p_price is not null then
    select unit_price into v_list from products where id = p_product;
    if round(p_price, 2) <> v_list and not (w.warranty_of is not null and p_price = 0) and not has_perm('workshop.price', w.branch_id) then
      raise exception 'PERM_DENIED';
    end if;
  end if;
  perform _wo_insert_line(w, p_product, p_description, p_qty, p_price);
end $$;

-- ---------- Paquetes de servicio ----------
create or replace function public.wo_packages(p_branch uuid) returns jsonb
  language sql stable security definer set search_path to 'public' as $$
  select case when can_work_shop(p_branch) then
    (select coalesce(jsonb_agg(jsonb_build_object('id', k.id, 'name', k.name, 'labor_desc', k.labor_desc, 'labor_price', k.labor_price,
       'std_hours', k.std_hours,
       'items', (select coalesce(jsonb_agg(jsonb_build_object('product_id', p.id, 'name', p.name, 'qty', (x->>'qty')::numeric, 'price', p.unit_price)), '[]'::jsonb)
                   from jsonb_array_elements(k.items) x join products p on p.id = (x->>'product_id')::uuid and p.deleted_at is null),
       'total', k.labor_price + coalesce((select sum(p.unit_price * (x->>'qty')::numeric) from jsonb_array_elements(k.items) x
                                            join products p on p.id = (x->>'product_id')::uuid and p.deleted_at is null), 0))
       order by k.name), '[]'::jsonb)
       from workshop_packages k where k.company_id = (select company_id from branches where id = p_branch) and k.is_active)
  else '[]'::jsonb end;
$$;

create or replace function public.wo_package_save(p_id uuid, p_branch uuid, p_name text, p_labor_desc text, p_labor_price numeric,
    p_std_hours numeric, p_items jsonb) returns uuid
  language plpgsql security definer set search_path to 'public' as $$
declare b branches%rowtype; v_id uuid; it jsonb;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_work_shop(b.id) or not has_perm('workshop.packages', b.id) then raise exception 'PERM_DENIED'; end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'Indique el nombre'; end if;
  if p_labor_price is null or p_labor_price < 0 or (p_std_hours is not null and p_std_hours < 0) then raise exception 'Precio inválido'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' then raise exception 'Agregue productos'; end if;
  for it in select * from jsonb_array_elements(p_items) loop
    if coalesce((it->>'qty')::numeric, 0) <= 0 or not exists (select 1 from products where id = (it->>'product_id')::uuid and company_id = b.company_id and deleted_at is null) then
      raise exception 'Producto inválido';
    end if;
  end loop;
  if jsonb_array_length(p_items) = 0 and p_labor_price = 0 and coalesce(trim(p_labor_desc), '') = '' then raise exception 'WO_NO_LINES'; end if;
  if p_id is null then
    insert into workshop_packages (org_id, company_id, name, labor_desc, labor_price, std_hours, items, created_by)
    values (b.org_id, b.company_id, left(trim(p_name), 120), nullif(left(trim(coalesce(p_labor_desc, '')), 200), ''), round(p_labor_price, 2),
            p_std_hours, p_items, auth.uid()) returning id into v_id;
  else
    update workshop_packages set name = left(trim(p_name), 120), labor_desc = nullif(left(trim(coalesce(p_labor_desc, '')), 200), ''),
           labor_price = round(p_labor_price, 2), std_hours = p_std_hours, items = p_items, updated_at = now()
     where id = p_id and company_id = b.company_id and is_active returning id into v_id;
    if v_id is null then raise exception 'Paquete inexistente'; end if;
  end if;
  return v_id;
end $$;

create or replace function public.wo_package_remove(p_id uuid, p_branch uuid) returns void
  language plpgsql security definer set search_path to 'public' as $$
begin
  if not can_work_shop(p_branch) or not has_perm('workshop.packages', p_branch) then raise exception 'PERM_DENIED'; end if;
  update workshop_packages set is_active = false, updated_at = now()
   where id = p_id and company_id = (select company_id from branches where id = p_branch);
end $$;

-- Aplicar un paquete: sus repuestos a precio de lista y la mano de obra con su tiempo estándar (en garantía, todo en cero)
create or replace function public.wo_add_package(p_wo uuid, p_package uuid) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype; k workshop_packages%rowtype; it jsonb;
begin
  w := _wo_for(p_wo, 'workshop.add_parts');
  if not has_perm('workshop.add_labor', w.branch_id) then raise exception 'PERM_DENIED'; end if;
  select * into k from workshop_packages where id = p_package and is_active
     and company_id = (select company_id from branches where id = w.branch_id);
  if not found then raise exception 'Paquete inexistente'; end if;
  for it in select * from jsonb_array_elements(k.items) loop
    perform _wo_insert_line(w, (it->>'product_id')::uuid, null, (it->>'qty')::numeric, null);
  end loop;
  if k.labor_price > 0 or k.labor_desc is not null then
    perform _wo_insert_line(w, null, coalesce(k.labor_desc, k.name), 1,
                            case when w.warranty_of is not null then 0 else k.labor_price end, k.std_hours);
  end if;
end $$;

-- ---------- Repuestos: pedidos, llegada al inventario y a la orden ----------
create or replace function public.wo_part_request_set(p_request uuid, p_status text) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare r work_order_part_requests%rowtype; w work_orders%rowtype;
begin
  select * into r from work_order_part_requests where id = p_request;
  if not found then raise exception 'Pedido inexistente'; end if;
  select * into w from work_orders where id = r.work_order_id;
  if not can_work_shop(w.branch_id) or not has_perm('workshop.parts_order', w.branch_id) then raise exception 'PERM_DENIED'; end if;
  -- "Llegó" es la entrada al inventario: se hace con wo_part_receive
  if p_status not in ('ordered', 'cancelled') or r.status not in ('requested', 'ordered') then raise exception 'WO_BAD_STEP'; end if;
  update work_order_part_requests set status = p_status, updated_at = now() where id = r.id;
end $$;

-- Llegó el repuesto: entra al inventario (como compra al proveedor si lo hay) y se agrega a la orden si sigue abierta
create or replace function public.wo_part_receive(p_request uuid, p_product uuid, p_cost numeric, p_doc_ref text) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare r work_order_part_requests%rowtype; w work_orders%rowtype; v_product uuid; v_sup uuid;
begin
  select * into r from work_order_part_requests where id = p_request for update;
  if not found then raise exception 'Pedido inexistente'; end if;
  select * into w from work_orders where id = r.work_order_id;
  if not can_work_shop(w.branch_id) or not has_perm('workshop.parts_receive', w.branch_id) then raise exception 'PERM_DENIED'; end if;
  if r.status not in ('requested', 'ordered') then raise exception 'WO_BAD_STEP'; end if;
  if p_cost is null or p_cost < 0 then raise exception 'Cantidad o costo inválido'; end if;
  v_product := coalesce(p_product, r.product_id);
  if v_product is null then raise exception 'WO_PART_PRODUCT'; end if;
  -- Con proveedor (y módulo de compras) queda como compra recibida; si no, entrada manual
  v_sup := case when r.supplier_id is not null and org_has_module(w.org_id, 'purchasing') then r.supplier_id end;
  perform _stock_receive(w.branch_id, v_sup, jsonb_build_array(jsonb_build_object('product_id', v_product, 'qty', r.qty, 'cost', p_cost)),
                         coalesce(nullif(trim(coalesce(p_doc_ref, '')), ''), 'OT ' || upper(left(w.id::text, 8))), null);
  update work_order_part_requests set status = 'received', product_id = v_product, unit_cost = p_cost,
         received_by = auth.uid(), received_at = now(), updated_at = now()
   where id = r.id;
  if w.status not in ('delivered', 'cancelled') and (select status from orders where id = w.order_id) = 'draft' then
    perform _wo_insert_line(w, v_product, null, r.qty, null);
  end if;
end $$;

-- Repuestos por llegar de todas las órdenes abiertas (para quien pide o recibe)
create or replace function public.wo_parts_pending(p_branch uuid) returns jsonb
  language plpgsql stable security definer set search_path to 'public' as $$
begin
  if not can_work_shop(p_branch) or not (has_perm('workshop.parts_order', p_branch) or has_perm('workshop.parts_receive', p_branch)) then
    raise exception 'PERM_DENIED';
  end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'work_order_id', r.work_order_id, 'description', r.description, 'qty', r.qty,
            'status', r.status, 'product_id', r.product_id, 'at', r.created_at,
            'supplier', (select jsonb_build_object('name', s.name, 'phone', s.phone) from suppliers s where s.id = r.supplier_id),
            'asset', (select trim(concat_ws(' ', a.brand, a.model, a.identifier)) from assets a where a.id = w.asset_id),
            'no', upper(left(w.id::text, 8))) order by r.created_at), '[]'::jsonb)
            from work_order_part_requests r join work_orders w on w.id = r.work_order_id
           where w.branch_id = p_branch and r.status in ('requested', 'ordered') and w.status not in ('delivered', 'cancelled'));
end $$;

-- ---------- Reloj del técnico ----------
-- Cierra los tramos abiertos (de una persona o de una orden)
create or replace function public._wo_clock_stop(p_wo uuid, p_user uuid) returns void
  language sql security definer set search_path to 'public' as $$
  update work_order_time set ended_at = now()
   where ended_at is null and (p_wo is null or work_order_id = p_wo) and (p_user is null or user_id = p_user);
$$;
revoke all on function public._wo_clock_stop(uuid, uuid) from public, anon, authenticated;

create or replace function public.wo_clock(p_wo uuid, p_on boolean) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.progress');
  if p_on then
    if w.status <> 'in_progress' then raise exception 'WO_BAD_STEP'; end if;
    perform _wo_clock_stop(null, auth.uid());   -- una persona trabaja en una orden a la vez
    insert into work_order_time (org_id, branch_id, work_order_id, user_id) values (w.org_id, w.branch_id, w.id, auth.uid());
  else
    perform _wo_clock_stop(w.id, auth.uid());
  end if;
end $$;

-- Horas trabajadas (tramos del reloj) de una orden, opcionalmente de una persona
create or replace function public.wo_hours(p_wo uuid, p_user uuid default null) returns numeric
  language sql stable security definer set search_path to 'public' as $$
  select coalesce(round(sum(extract(epoch from (coalesce(ended_at, now()) - started_at)) / 3600)::numeric, 2), 0)
    from work_order_time where work_order_id = p_wo and (p_user is null or user_id = p_user);
$$;
revoke all on function public.wo_hours(uuid, uuid) from public, anon, authenticated;
drop function if exists public.wo_repair_hours(uuid);

-- ---------- Reglas del flujo: firma al recibir y reloj del técnico ----------
create or replace function public.set_work_order_status(p_wo uuid, p_status public.work_order_status) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype; v_invoiced boolean;
begin
  select * into w from work_orders where id = p_wo for update;
  if not found then raise exception 'Orden inexistente'; end if;
  if w.status = p_status then return; end if;
  select status = 'confirmed' into v_invoiced from orders where id = w.order_id;
  if not (
       (w.status = 'received' and p_status in ('diagnosing', 'waiting_approval', 'waiting_parts', 'in_progress', 'cancelled'))
    or (w.status = 'diagnosing' and p_status in ('waiting_approval', 'waiting_parts', 'in_progress', 'cancelled'))
    or (w.status = 'waiting_approval' and p_status in ('diagnosing', 'waiting_parts', 'in_progress', 'cancelled'))
    or (w.status = 'waiting_parts' and p_status in ('in_progress', 'cancelled'))
    or (w.status = 'in_progress' and p_status in ('waiting_parts', 'done', 'cancelled'))
    or (w.status = 'done' and p_status = 'in_progress' and not v_invoiced)
    or (w.status = 'done' and p_status = 'delivered' and v_invoiced)
  ) then raise exception 'WO_BAD_STEP'; end if;
  -- El vehículo o equipo se trabaja solo con la firma del cliente en la recepción (salvo permiso)
  if w.status = 'received' and p_status <> 'cancelled'
     and not exists (select 1 from work_order_files where work_order_id = w.id and kind = 'signature')
     and not has_perm('workshop.skip_signature', w.branch_id) then
    raise exception 'WO_NO_SIGNATURE';
  end if;
  -- Reparar exige la aprobación del cliente anotada
  if p_status in ('waiting_parts', 'in_progress') and w.approved_at is null then raise exception 'WO_NOT_APPROVED'; end if;
  if p_status = 'cancelled' and v_invoiced then raise exception 'La orden ya fue facturada'; end if;
  update work_orders set status = p_status,
         delivered_at = case when p_status = 'delivered' then now() else delivered_at end,
         cancelled_at = case when p_status = 'cancelled' then now() else cancelled_at end,
         quote_sent_at = case when p_status = 'waiting_approval' then now() else quote_sent_at end,
         updated_at = now()
   where id = w.id;
  insert into work_order_events (org_id, branch_id, work_order_id, from_status, to_status, actor)
  values (w.org_id, w.branch_id, w.id, w.status, p_status, auth.uid());
  -- Reloj: al salir de "En trabajo" se detiene; si el técnico asignado la pone en trabajo, empieza a correr el suyo
  if w.status = 'in_progress' then perform _wo_clock_stop(w.id, null); end if;
  if p_status = 'in_progress' and auth.uid() is not null and auth.uid() = w.technician_id then
    perform _wo_clock_stop(null, auth.uid());
    insert into work_order_time (org_id, branch_id, work_order_id, user_id) values (w.org_id, w.branch_id, w.id, auth.uid());
  end if;
end $$;
revoke all on function public.set_work_order_status(uuid, public.work_order_status) from public, anon, authenticated;

-- ---------- Inspección por semáforo ----------
create or replace function public.wo_inspection_set(p_wo uuid, p_item text, p_status text, p_note text, p_estimate numeric, p_photo text) returns uuid
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype; v_id uuid;
begin
  w := _wo_for(p_wo, 'workshop.diagnose');
  if w.status in ('delivered', 'cancelled') then raise exception 'WO_CLOSED'; end if;
  if coalesce(trim(p_item), '') = '' or length(p_item) > 60 then raise exception 'Ítem inválido'; end if;
  if p_status not in ('green', 'yellow', 'red') then raise exception 'Estado inválido'; end if;
  if p_estimate is not null and p_estimate < 0 then raise exception 'Precio inválido'; end if;
  if p_photo is not null and (split_part(p_photo, '/', 1) <> w.org_id::text or split_part(p_photo, '/', 2) <> w.branch_id::text) then raise exception 'Ruta inválida'; end if;
  insert into work_order_inspections (org_id, branch_id, work_order_id, item, status, note, estimate, photo_path, created_by)
  values (w.org_id, w.branch_id, w.id, trim(p_item), p_status, nullif(left(trim(coalesce(p_note, '')), 300), ''),
          case when p_status = 'green' then null else round(p_estimate, 2) end, p_photo, auth.uid())
  on conflict (work_order_id, item) do update
     set status = excluded.status, note = excluded.note, estimate = excluded.estimate,
         photo_path = coalesce(excluded.photo_path, work_order_inspections.photo_path), updated_at = now()
   where work_order_inspections.decision is null
  returning id into v_id;
  if v_id is null then raise exception 'WO_DECIDED'; end if;
  return v_id;
end $$;

-- Decisión del cliente sobre un punto: aprobado pasa a la orden como trabajo con su precio; rechazado queda como recomendado
create or replace function public._wo_inspection_decide(p_id uuid, p_approve boolean) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare i work_order_inspections%rowtype; w work_orders%rowtype; v_line uuid;
begin
  select * into i from work_order_inspections where id = p_id for update;
  if not found or i.status = 'green' or i.decision is not null then raise exception 'WO_BAD_STEP'; end if;
  select * into w from work_orders where id = i.work_order_id;
  if p_approve and coalesce(i.estimate, 0) > 0 then
    v_line := _wo_insert_line(w, null, concat_ws(': ', i.item, i.note), 1, i.estimate);
  end if;
  update work_order_inspections set decision = case when p_approve then 'approved' else 'declined' end,
         decided_at = now(), decided_by = auth.uid(), line_id = v_line, updated_at = now()
   where id = i.id;
end $$;
revoke all on function public._wo_inspection_decide(uuid, boolean) from public, anon, authenticated;

create or replace function public.wo_inspection_decide(p_id uuid, p_approve boolean) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare v_wo uuid;
begin
  select work_order_id into v_wo from work_order_inspections where id = p_id;
  perform _wo_for(v_wo, 'workshop.quote');
  perform _wo_inspection_decide(p_id, p_approve);
end $$;

-- ---------- Facturar: al contado o a crédito (empresas y flotas) ----------
drop function if exists public.wo_invoice(uuid);
create function public.wo_invoice(p_wo uuid, p_credit_days integer default null) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype; o orders%rowtype; a record; i record; v_left numeric; v_take numeric;
begin
  w := _wo_for(p_wo, 'workshop.invoice');
  if w.status <> 'done' then raise exception 'WO_NOT_DONE'; end if;
  if not exists (select 1 from order_items where order_id = w.order_id) then raise exception 'WO_NO_LINES'; end if;
  perform _wo_check_advance(w.id);
  select * into o from orders where id = w.order_id for update;
  if o.status <> 'draft' then raise exception 'La orden ya fue facturada'; end if;
  if p_credit_days is not null then
    -- A crédito: cliente con cuenta (no consumidor final), empresa con ventas a crédito y permiso propio.
    -- Si pasa su límite, queda para aprobación del supervisor (order_lifecycle).
    if not has_perm('workshop.invoice_credit', w.branch_id) then raise exception 'PERM_DENIED'; end if;
    if not org_uses_credit(w.org_id) then raise exception 'CREDIT_OFF'; end if;
    if p_credit_days < 1 or p_credit_days > 120 then raise exception 'Frecuencia inválida'; end if;
    if (select is_walk_in from customers where id = o.customer_id) then raise exception 'Consumidor final no puede comprar a crédito'; end if;
    update orders set payment_condition = 'credit' where id = o.id;
    perform generate_installments(o.id, 1, p_credit_days, branch_today(w.branch_id) + p_credit_days, false);
  end if;
  update orders set status = 'confirmed' where id = o.id;
  for a in select p.id, p.amount - coalesce((select sum(x.amount) from payment_allocations x where x.payment_id = p.id), 0) as free
             from work_order_advances wa join payments p on p.id = wa.payment_id
            where wa.work_order_id = w.id and not exists (select 1 from payments r where r.reverses_payment_id = p.id)
            order by p.collected_at loop
    v_left := a.free;
    for i in select ins.id, ins.amount - installment_paid(ins.id) as bal from installments ins
              where ins.order_id = w.order_id order by ins.number loop
      exit when v_left <= 0;
      continue when i.bal <= 0;
      v_take := least(v_left, i.bal);
      insert into payment_allocations (payment_id, installment_id, amount) values (a.id, i.id, v_take);
      v_left := v_left - v_take;
    end loop;
  end loop;
end $$;

-- Entregar: pagado, a crédito aprobado, o con permiso de entregar con saldo
create or replace function public.wo_deliver(p_wo uuid, p_odometer_out integer, p_warranty_days integer,
    p_next_date date default null, p_next_km integer default null, p_next_note text default null) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype; o orders%rowtype; v_due numeric;
begin
  w := _wo_for(p_wo, 'workshop.deliver');
  select * into o from orders where id = w.order_id;
  if o.status <> 'confirmed' then raise exception 'Primero se factura (confirma) la orden'; end if;
  if o.payment_condition = 'credit' then
    if o.approval_status not in ('auto_approved', 'approved') then raise exception 'WO_CREDIT_PENDING'; end if;
  else
    v_due := o.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0);
    if v_due > 0.004 and not has_perm('workshop.deliver_unpaid', w.branch_id) then raise exception 'WO_UNPAID'; end if;
  end if;
  if p_odometer_out is not null and (p_odometer_out < 0 or (w.odometer is not null and p_odometer_out < w.odometer)) then raise exception 'Kilometraje inválido'; end if;
  if p_warranty_days is not null and (p_warranty_days < 0 or p_warranty_days > 3650) then raise exception 'Garantía inválida'; end if;
  if p_next_km is not null and (p_next_km < 0 or (coalesce(p_odometer_out, w.odometer) is not null and p_next_km <= coalesce(p_odometer_out, w.odometer))) then raise exception 'Kilometraje inválido'; end if;
  if p_next_date is not null and p_next_date <= current_date then raise exception 'WO_BAD_DATE'; end if;
  update work_orders set odometer_out = p_odometer_out, warranty_days = coalesce(p_warranty_days, warranty_days),
         next_service_date = p_next_date, next_service_km = p_next_km,
         next_service_note = nullif(left(trim(coalesce(p_next_note, '')), 200), ''), updated_at = now()
   where id = w.id;
  perform set_work_order_status(w.id, 'delivered');
end $$;

-- ---------- Pago de comisiones ----------
create or replace function public.wo_pay_commission(p_branch uuid, p_user uuid, p_from date, p_to date, p_amount numeric, p_from_cash boolean) returns uuid
  language plpgsql security definer set search_path to 'public' as $$
declare v_id uuid; v_mov uuid; v_name text;
begin
  if not can_work_shop(p_branch) or not has_perm('workshop.pay_commission', p_branch) then raise exception 'PERM_DENIED'; end if;
  perform assert_staff(p_user, p_branch, 'technician');
  if p_amount is null or p_amount <= 0 then raise exception 'Monto inválido'; end if;
  if p_from is null or p_to is null or p_to < p_from then raise exception 'WO_BAD_DATE'; end if;
  select full_name into v_name from profiles where id = p_user;
  -- Desde la caja: es un gasto del turno abierto de quien paga (misma regla que cualquier gasto de caja)
  if p_from_cash then
    v_mov := add_cash_movement('expense', p_amount, format('Comisión de taller · %s · %s a %s', v_name, p_from, p_to));
  end if;
  insert into workshop_commission_payouts (org_id, branch_id, user_id, period_from, period_to, amount, cash_movement_id, paid_by)
  values ((select org_id from branches where id = p_branch), p_branch, p_user, p_from, p_to, round(p_amount, 2), v_mov, auth.uid())
  returning id into v_id;
  return v_id;
end $$;

-- ---------- Encuesta del cliente (desde su enlace, una vez entregado) ----------
create or replace function public.wo_public_survey(p_token uuid, p_rating integer, p_comment text) returns void
  language plpgsql security definer set search_path to 'public' as $$
begin
  if p_rating is null or p_rating < 1 or p_rating > 5 then raise exception 'WO_BAD_STEP'; end if;
  update work_orders set survey_rating = p_rating, survey_comment = nullif(left(trim(coalesce(p_comment, '')), 500), ''), survey_at = now()
   where public_token = p_token and status = 'delivered' and survey_at is null;
  if not found then raise exception 'WO_BAD_STEP'; end if;
end $$;

-- El cliente decide cada punto de la inspección desde su enlace
create or replace function public.wo_public_inspection_decide(p_token uuid, p_id uuid, p_approve boolean) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype;
begin
  select * into w from work_orders where public_token = p_token;
  if not found or w.status in ('delivered', 'cancelled', 'done')
     or not exists (select 1 from work_order_inspections where id = p_id and work_order_id = w.id) then
    raise exception 'WO_BAD_STEP';
  end if;
  perform _wo_inspection_decide(p_id, p_approve);
end $$;

-- Archivos privados del enlace del cliente (firma o foto de la inspección): los firma el servidor
drop function if exists public.wo_public_signature(uuid);
create or replace function public.wo_public_file(p_token uuid, p_inspection uuid) returns text
  language sql stable security definer set search_path to 'public' as $$
  select case when p_inspection is null then
           (select f.path from work_orders w join work_order_files f on f.work_order_id = w.id and f.kind = 'signature'
             where w.public_token = p_token order by f.created_at desc limit 1)
         else (select i.photo_path from work_orders w join work_order_inspections i on i.work_order_id = w.id
                where w.public_token = p_token and i.id = p_inspection) end;
$$;
revoke all on function public.wo_public_file(uuid, uuid) from public, anon, authenticated;
grant execute on function public.wo_public_file(uuid, uuid) to service_role;

-- ---------- Pantalla del taller para la TV (enlace de la sucursal, como la de pedidos listos) ----------
create or replace function public.public_workshop_screen(p_token text) returns jsonb
  language sql stable security definer set search_path to 'public' as $$
  select (select jsonb_build_object('name', b.name,
    'orders', (select coalesce(jsonb_agg(jsonb_build_object('no', upper(left(w.id::text, 8)), 'status', w.status,
                 'asset', trim(concat_ws(' ', a.brand, a.model)), 'plate', a.identifier,
                 'technician', (select split_part(full_name, ' ', 1) from profiles where id = w.technician_id),
                 'promised_at', w.promised_at) order by w.received_at), '[]'::jsonb)
                 from work_orders w left join assets a on a.id = w.asset_id
                where w.branch_id = b.id and w.status not in ('delivered', 'cancelled')))
    from branches b where b.screen_token = p_token and b.deleted_at is null and length(p_token) >= 20);
$$;

-- ---------- Lectura: la orden ----------
create or replace function public.workshop_board(p_branch uuid) returns jsonb
  language plpgsql stable security definer set search_path to 'public' as $$
begin
  if not can_work_shop(p_branch) then raise exception 'Sin permiso'; end if;
  return jsonb_build_object(
    'perms', wo_my_perms(p_branch),
    'manager', is_branch_manager(p_branch),
    'technicians', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.full_name) order by p.full_name), '[]'::jsonb)
                      from memberships m join profiles p on p.id = m.user_id
                     where m.branch_id = p_branch and m.role = 'technician' and m.is_active and m.deleted_at is null),
    'clock', (select jsonb_build_object('work_order_id', t.work_order_id, 'since', t.started_at) from work_order_time t
               where t.user_id = auth.uid() and t.ended_at is null limit 1),
    'orders', (select coalesce(jsonb_agg(jsonb_build_object(
                 'id', w.id, 'status', w.status, 'problem', w.problem_reported, 'received_at', w.received_at,
                 'promised_at', w.promised_at, 'customer', c.name, 'phone', c.phone,
                 'asset', trim(concat_ws(' ', a.brand, a.model)), 'plate', a.identifier, 'kind', a.kind,
                 'technician', (select full_name from profiles where id = w.technician_id),
                 'warranty', w.warranty_of is not null,
                 'total', coalesce((select sum(line_total) from order_items where order_id = o.id), 0),
                 'invoiced', o.status = 'confirmed',
                 'paid', o.status = 'confirmed' and o.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0) <= 0.004)
               order by w.received_at desc), '[]'::jsonb)
                 from work_orders w
                 join orders o on o.id = w.order_id
                 join customers c on c.id = o.customer_id
                 left join assets a on a.id = w.asset_id
                where w.branch_id = p_branch and wo_visible(w)
                  and (w.status not in ('delivered', 'cancelled') or w.updated_at > now() - interval '7 days'))
  );
end $$;

create or replace function public.wo_detail(p_wo uuid) returns jsonb
  language plpgsql stable security definer set search_path to 'public' as $$
declare w work_orders%rowtype; o orders%rowtype; v_paid numeric; v_cost boolean;
begin
  w := _wo_for(p_wo, null);
  select * into o from orders where id = w.order_id;
  v_paid := coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0);
  v_cost := has_perm('inv.see_cost', w.branch_id) or is_branch_manager(w.branch_id);
  return jsonb_build_object(
    'id', w.id, 'branch_id', w.branch_id, 'status', w.status, 'problem', w.problem_reported, 'diagnosis', w.diagnosis,
    'received_at', w.received_at, 'promised_at', w.promised_at, 'delivered_at', w.delivered_at,
    'odometer', w.odometer, 'odometer_out', w.odometer_out, 'warranty_days', w.warranty_days,
    'quote_sent_at', w.quote_sent_at, 'approved_at', w.approved_at, 'approval_note', w.approval_note,
    'approved_by', (select full_name from profiles where id = w.approved_by),
    'technician_id', w.technician_id, 'currency', o.currency, 'invoiced', o.status = 'confirmed',
    'credit', o.payment_condition = 'credit', 'credit_pending', o.payment_condition = 'credit' and o.approval_status = 'pending_supervisor',
    'customer_credit', (select c.credit_status = 'approved' and not c.is_walk_in from customers c where c.id = o.customer_id),
    'public_token', w.public_token, 'checklist', w.checklist, 'accessories', w.accessories, 'unlock_code', w.unlock_code,
    'signed', exists (select 1 from work_order_files f where f.work_order_id = w.id and f.kind = 'signature'),
    'warranty_of', w.warranty_of,
    'warranty_of_at', (select received_at from work_orders where id = w.warranty_of),
    'next_service_date', w.next_service_date, 'next_service_km', w.next_service_km, 'next_service_note', w.next_service_note,
    'survey', case when w.survey_at is not null then jsonb_build_object('rating', w.survey_rating, 'comment', w.survey_comment) end,
    'advance', wo_advance_total(w.id),
    'total', case when o.status = 'confirmed' then o.total_amount
                  else coalesce((select sum(line_total) from order_items where order_id = o.id), 0) end,
    'due', case when o.status = 'confirmed' then greatest(o.total_amount - v_paid, 0) end,
    'paid', o.status = 'confirmed' and o.total_amount - v_paid <= 0.004,
    -- Costo de los repuestos (al costo promedio) y margen: solo para quien ve costos
    'cost', case when v_cost then (select coalesce(round(sum(i.qty * coalesce(p.cost, 0)), 2), 0) from order_items i join products p on p.id = i.product_id where i.order_id = o.id) end,
    'hours', wo_hours(w.id),
    'std_hours', (select sum(std_hours * qty) from order_items where order_id = o.id),
    'clock', (select coalesce(jsonb_agg(jsonb_build_object('user', p.full_name, 'running', t.ended_at is null, 'mine', t.user_id = auth.uid(),
                'hours', round(extract(epoch from (coalesce(t.ended_at, now()) - t.started_at)) / 3600, 2), 'since', t.started_at) order by t.started_at), '[]'::jsonb)
                from work_order_time t join profiles p on p.id = t.user_id where t.work_order_id = w.id),
    'customer', (select jsonb_build_object('name', c.name, 'phone', c.phone) from customers c where c.id = o.customer_id),
    'asset', (select jsonb_build_object('id', a.id, 'kind', a.kind, 'brand', a.brand, 'model', a.model, 'identifier', a.identifier,
                       'year', a.year, 'color', a.color,
                       'visits', (select count(*) from work_orders x where x.asset_id = a.id and x.id <> w.id and x.status <> 'cancelled'))
                from assets a where a.id = w.asset_id),
    'lines', (select coalesce(jsonb_agg(jsonb_build_object(
                'id', i.id, 'kind', i.item_kind, 'description', i.description, 'qty', i.qty,
                'price', i.unit_price, 'total', i.line_total) order by i.created_at), '[]'::jsonb)
                from order_items i where i.order_id = o.id),
    'parts', (select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'description', r.description, 'qty', r.qty, 'status', r.status,
                'product_id', r.product_id,
                'supplier', (select jsonb_build_object('name', s.name, 'phone', s.phone) from suppliers s where s.id = r.supplier_id),
                'at', r.created_at) order by r.created_at), '[]'::jsonb)
                from work_order_part_requests r where r.work_order_id = w.id and r.status <> 'cancelled'),
    'inspection', (select coalesce(jsonb_agg(jsonb_build_object('id', i.id, 'item', i.item, 'status', i.status, 'note', i.note,
                'estimate', i.estimate, 'photo', i.photo_path, 'decision', i.decision) order by i.item), '[]'::jsonb)
                from work_order_inspections i where i.work_order_id = w.id),
    -- Trabajos recomendados que el cliente no aprobó en visitas anteriores de este vehículo
    'recommended', (select coalesce(jsonb_agg(jsonb_build_object('item', i.item, 'status', i.status, 'note', i.note, 'estimate', i.estimate,
                'at', x.received_at) order by x.received_at desc), '[]'::jsonb)
                from work_order_inspections i join work_orders x on x.id = i.work_order_id
               where x.asset_id = w.asset_id and x.id <> w.id and x.status = 'delivered'
                 and i.status in ('yellow', 'red') and coalesce(i.decision, 'declined') = 'declined'),
    'events', (select coalesce(jsonb_agg(jsonb_build_object('from', e.from_status, 'to', e.to_status, 'at', e.at,
                'by', (select full_name from profiles where id = e.actor)) order by e.at), '[]'::jsonb)
                from work_order_events e where e.work_order_id = w.id));
end $$;

-- ---------- Enlace del cliente ----------
create or replace function public.wo_public(p_token uuid) returns jsonb
  language plpgsql stable security definer set search_path to 'public' as $$
declare w work_orders%rowtype; o orders%rowtype; v_paid numeric;
begin
  select * into w from work_orders where public_token = p_token;
  if not found then return null; end if;
  select * into o from orders where id = w.order_id;
  v_paid := coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0);
  return jsonb_build_object(
    'no', upper(left(w.id::text, 8)), 'status', w.status, 'problem', w.problem_reported, 'diagnosis', w.diagnosis,
    'received_at', w.received_at, 'promised_at', w.promised_at, 'delivered_at', w.delivered_at,
    'odometer', w.odometer, 'odometer_out', w.odometer_out, 'warranty_days', w.warranty_days,
    'quote_sent_at', w.quote_sent_at, 'approved_at', w.approved_at, 'checklist', w.checklist, 'accessories', w.accessories,
    'warranty', w.warranty_of is not null,
    'next_service_date', w.next_service_date, 'next_service_km', w.next_service_km, 'next_service_note', w.next_service_note,
    'currency', o.currency, 'invoiced', o.status = 'confirmed',
    'total', case when o.status = 'confirmed' then o.total_amount else coalesce((select sum(line_total) from order_items where order_id = o.id), 0) end,
    'advance', wo_advance_total(w.id),
    'due', case when o.status = 'confirmed' then greatest(o.total_amount - v_paid, 0) end,
    'can_approve', w.status = 'waiting_approval' and o.status = 'draft' and exists (select 1 from order_items where order_id = o.id),
    'can_decide', w.status not in ('delivered', 'cancelled', 'done') and o.status = 'draft',
    'signed', exists (select 1 from work_order_files f where f.work_order_id = w.id and f.kind = 'signature'),
    'survey', case when w.survey_at is not null then w.survey_rating end,
    'business', (select jsonb_build_object('name', coalesce(nullif(org.name, ''), co.legal_name), 'logo', org.logo_path, 'address', b.address)
                   from organizations org join companies co on co.org_id = org.id join branches b on b.company_id = co.id
                  where b.id = w.branch_id),
    'customer', (select c.name from customers c where c.id = o.customer_id),
    'asset', (select jsonb_build_object('kind', a.kind, 'brand', a.brand, 'model', a.model, 'identifier', a.identifier, 'year', a.year, 'color', a.color)
                from assets a where a.id = w.asset_id),
    'inspection', (select coalesce(jsonb_agg(jsonb_build_object('id', i.id, 'item', i.item, 'status', i.status, 'note', i.note,
                'estimate', i.estimate, 'photo', i.photo_path is not null, 'decision', i.decision) order by i.item), '[]'::jsonb)
                from work_order_inspections i where i.work_order_id = w.id),
    'lines', (select coalesce(jsonb_agg(jsonb_build_object('kind', i.item_kind, 'description', i.description, 'qty', i.qty,
                'price', i.unit_price, 'total', i.line_total) order by i.created_at), '[]'::jsonb)
                from order_items i where i.order_id = o.id));
end $$;

-- ---------- Reportes ----------
create or replace function public.workshop_report(p_branch uuid, p_from date, p_to date) returns jsonb
  language plpgsql stable security definer set search_path to 'public' as $$
declare v_tz text; v_cost boolean;
begin
  if not can_work_shop(p_branch) or not has_perm('workshop.reports', p_branch) then raise exception 'PERM_DENIED'; end if;
  select coalesce(timezone, 'UTC') into v_tz from branches where id = p_branch;
  v_cost := has_perm('inv.see_cost', p_branch) or is_branch_manager(p_branch);
  return (with
    inv as (  -- órdenes facturadas en el periodo
      select w.id, w.order_id, w.technician_id, o.total_amount
        from work_orders w join orders o on o.id = w.order_id
       where w.branch_id = p_branch and o.status = 'confirmed'
         and (coalesce(o.confirmed_at, o.updated_at) at time zone v_tz)::date between p_from and p_to),
    lines as (select i.*, inv.technician_id as wo_tech from inv join order_items i on i.order_id = inv.order_id),
    done as (  -- órdenes terminadas en el periodo
      select e.work_order_id, max(e.at) as done_at from work_order_events e join work_orders w on w.id = e.work_order_id
       where w.branch_id = p_branch and e.to_status = 'done' and (e.at at time zone v_tz)::date between p_from and p_to
       group by e.work_order_id),
    clock as (  -- horas del reloj de cada persona dentro del periodo
      select t.user_id, sum(extract(epoch from (coalesce(t.ended_at, now()) - t.started_at)) / 3600) as h
        from work_order_time t
       where t.branch_id = p_branch and (t.started_at at time zone v_tz)::date between p_from and p_to
       group by t.user_id),
    surveys as (select survey_rating from work_orders where branch_id = p_branch and survey_at is not null
                   and (survey_at at time zone v_tz)::date between p_from and p_to)
    select jsonb_build_object(
      'received', (select count(*) from work_orders w where w.branch_id = p_branch and (w.received_at at time zone v_tz)::date between p_from and p_to),
      'delivered', (select count(*) from work_orders w where w.branch_id = p_branch and w.status = 'delivered' and (w.delivered_at at time zone v_tz)::date between p_from and p_to),
      'invoiced', (select count(*) from inv),
      'revenue', (select coalesce(sum(total_amount), 0) from inv),
      'labor', (select coalesce(sum(line_total), 0) from lines where item_kind = 'labor'),
      'parts', (select coalesce(sum(line_total), 0) from lines where item_kind <> 'labor'),
      'parts_cost', case when v_cost then (select coalesce(round(sum(l.qty * coalesce(p.cost, 0)), 2), 0) from lines l join products p on p.id = l.product_id) end,
      'warranty_returns', (select count(*) from work_orders w where w.branch_id = p_branch and w.warranty_of is not null and (w.received_at at time zone v_tz)::date between p_from and p_to),
      'avg_days', (select round(avg(extract(epoch from (d.done_at - w.received_at)) / 86400)::numeric, 1) from done d join work_orders w on w.id = d.work_order_id),
      'rating', (select round(avg(survey_rating)::numeric, 1) from surveys),
      'ratings', (select count(*) from surveys),
      'open', (select jsonb_object_agg(s, n) from (select w.status::text s, count(*) n from work_orders w where w.branch_id = p_branch and w.status not in ('delivered', 'cancelled') group by 1) x),
      'technicians', (select coalesce(jsonb_agg(t order by t->>'name'), '[]'::jsonb) from (
        select jsonb_build_object('id', p.id, 'name', p.full_name,
          'orders', (select count(*) from done d join work_orders w on w.id = d.work_order_id where w.technician_id = p.id),
          'hours', coalesce((select round(h::numeric, 2) from clock where user_id = p.id), 0),
          'std_hours', (select coalesce(sum(l.std_hours * l.qty), 0) from lines l where l.item_kind = 'labor' and coalesce(l.technician_id, l.wo_tech) = p.id),
          'labor', x.labor,
          'returns', (select count(*) from work_orders r join work_orders orig on orig.id = r.warranty_of
                       where r.branch_id = p_branch and orig.technician_id = p.id and (r.received_at at time zone v_tz)::date between p_from and p_to),
          'pct', x.pct,
          'commission', round(x.labor * x.pct / 100, 2),
          'paid', (select coalesce(sum(amount), 0) from workshop_commission_payouts c
                    where c.branch_id = p_branch and c.user_id = p.id and c.period_from >= p_from and c.period_to <= p_to)) as t
          from memberships m join profiles p on p.id = m.user_id
          cross join lateral (select
              (select coalesce(sum(l.line_total), 0) from lines l where l.item_kind = 'labor' and coalesce(l.technician_id, l.wo_tech) = p.id) as labor,
              coalesce((select commission_pct from workshop_tech_rates where branch_id = p_branch and user_id = p.id), 0) as pct) x
         where m.branch_id = p_branch and m.role = 'technician' and m.deleted_at is null) z),
      'can_set_commission', is_branch_manager(p_branch),
      'can_pay', has_perm('workshop.pay_commission', p_branch)));
end $$;

-- ---------- Accesos ----------
revoke all on function public.wo_packages(uuid) from public, anon;
revoke all on function public.wo_package_save(uuid, uuid, text, text, numeric, numeric, jsonb) from public, anon;
revoke all on function public.wo_package_remove(uuid, uuid) from public, anon;
revoke all on function public.wo_add_package(uuid, uuid) from public, anon;
revoke all on function public.wo_part_receive(uuid, uuid, numeric, text) from public, anon;
revoke all on function public.wo_parts_pending(uuid) from public, anon;
revoke all on function public.wo_clock(uuid, boolean) from public, anon;
revoke all on function public.wo_inspection_set(uuid, text, text, text, numeric, text) from public, anon;
revoke all on function public.wo_inspection_decide(uuid, boolean) from public, anon;
revoke all on function public.wo_invoice(uuid, integer) from public, anon;
revoke all on function public.wo_pay_commission(uuid, uuid, date, date, numeric, boolean) from public, anon;
revoke all on function public.wo_public_survey(uuid, integer, text) from public;
revoke all on function public.wo_public_inspection_decide(uuid, uuid, boolean) from public;
revoke all on function public.public_workshop_screen(text) from public;
grant execute on function public.wo_packages(uuid), public.wo_package_save(uuid, uuid, text, text, numeric, numeric, jsonb),
  public.wo_package_remove(uuid, uuid), public.wo_add_package(uuid, uuid), public.wo_part_receive(uuid, uuid, numeric, text),
  public.wo_parts_pending(uuid), public.wo_clock(uuid, boolean), public.wo_inspection_set(uuid, text, text, text, numeric, text),
  public.wo_inspection_decide(uuid, boolean), public.wo_invoice(uuid, integer), public.wo_pay_commission(uuid, uuid, date, date, numeric, boolean)
  to authenticated;
grant execute on function public.wo_public_survey(uuid, integer, text), public.wo_public_inspection_decide(uuid, uuid, boolean),
  public.public_workshop_screen(text) to anon, authenticated;
