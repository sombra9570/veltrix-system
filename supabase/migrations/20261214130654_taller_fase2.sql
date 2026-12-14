-- ============================================================================
-- Taller, fase 2: checklist de recepción, enlace del cliente (seguimiento, proforma, aprobación en línea e impresión),
-- adelanto, pedido de repuestos, historial de estados, productividad y comisión por técnico, reportes,
-- retornos en garantía, citas y recordatorios de mantenimiento.
-- ============================================================================

-- ---------- Datos nuevos ----------
alter table public.work_orders
  add column if not exists public_token uuid not null default gen_random_uuid(),
  add column if not exists checklist jsonb not null default '{}'::jsonb,
  add column if not exists accessories text,
  add column if not exists unlock_code text,
  add column if not exists warranty_of uuid references public.work_orders(id),
  add column if not exists next_service_date date,
  add column if not exists next_service_km integer,
  add column if not exists next_service_note text,
  add column if not exists reminder_sent_at timestamptz;
create unique index if not exists work_orders_public_token_key on public.work_orders (public_token);
create index if not exists work_orders_next_service_idx on public.work_orders (branch_id, next_service_date) where next_service_date is not null;

-- Historial de estados: quién movió la orden y cuándo (también da las horas en reparación)
create table if not exists public.work_order_events (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null, branch_id uuid not null,
  work_order_id uuid not null references public.work_orders(id) on delete cascade,
  from_status public.work_order_status, to_status public.work_order_status not null,
  actor uuid references public.profiles(id), at timestamptz not null default now());
create index if not exists work_order_events_wo_idx on public.work_order_events (work_order_id, at);
alter table public.work_order_events enable row level security;

-- Adelantos: cobro en caja antes de facturar; al facturar se aplica a la orden
create table if not exists public.work_order_advances (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null, branch_id uuid not null,
  work_order_id uuid not null references public.work_orders(id) on delete cascade,
  payment_id uuid not null unique references public.payments(id),
  created_by uuid references public.profiles(id), created_at timestamptz not null default now());
create index if not exists work_order_advances_wo_idx on public.work_order_advances (work_order_id);
alter table public.work_order_advances enable row level security;

-- Repuestos pedidos al proveedor desde la orden
create table if not exists public.work_order_part_requests (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null, branch_id uuid not null,
  work_order_id uuid not null references public.work_orders(id) on delete cascade,
  product_id uuid references public.products(id), description text not null,
  qty numeric(14,3) not null check (qty > 0),
  supplier_id uuid references public.suppliers(id),
  status text not null default 'requested' check (status in ('requested', 'ordered', 'received', 'cancelled')),
  created_by uuid references public.profiles(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create index if not exists work_order_part_requests_wo_idx on public.work_order_part_requests (work_order_id);
alter table public.work_order_part_requests enable row level security;

-- Citas del taller
create table if not exists public.workshop_appointments (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null, company_id uuid not null, branch_id uuid not null,
  customer_id uuid references public.customers(id), asset_id uuid references public.assets(id),
  customer_name text not null, phone text, vehicle text, reason text,
  scheduled_at timestamptz not null,
  status text not null default 'scheduled' check (status in ('scheduled', 'arrived', 'cancelled', 'no_show')),
  work_order_id uuid references public.work_orders(id),
  created_by uuid references public.profiles(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create index if not exists workshop_appointments_day_idx on public.workshop_appointments (branch_id, scheduled_at);
alter table public.workshop_appointments enable row level security;

-- Comisión de mano de obra por técnico (la fija el administrador)
create table if not exists public.workshop_tech_rates (
  branch_id uuid not null references public.branches(id), user_id uuid not null references public.profiles(id),
  commission_pct numeric(5,2) not null default 0 check (commission_pct between 0 and 100),
  updated_at timestamptz not null default now(), primary key (branch_id, user_id));
alter table public.workshop_tech_rates enable row level security;

-- ---------- Reglas del flujo: ahora dejan historial ----------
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
end $$;
revoke all on function public.set_work_order_status(uuid, public.work_order_status) from public, anon, authenticated;

-- Adelantos de la orden y lo que queda por pagar
create or replace function public.wo_advance_total(p_wo uuid) returns numeric
  language sql stable security definer set search_path to 'public' as $$
  select coalesce(sum(p.amount), 0) from work_order_advances a join payments p on p.id = a.payment_id
   where a.work_order_id = p_wo and not exists (select 1 from payments r where r.reverses_payment_id = p.id);
$$;
revoke all on function public.wo_advance_total(uuid) from public, anon, authenticated;

-- El total de la orden no puede quedar por debajo de lo que el cliente ya adelantó
create or replace function public._wo_check_advance(p_wo uuid) returns void
  language plpgsql stable security definer set search_path to 'public' as $$
begin
  if wo_advance_total(p_wo) > coalesce((select sum(i.line_total) from order_items i join work_orders w on w.order_id = i.order_id where w.id = p_wo), 0) + 0.004 then
    raise exception 'WO_ADVANCE_EXCEEDS';
  end if;
end $$;
revoke all on function public._wo_check_advance(uuid) from public, anon, authenticated;

-- ---------- Crear la orden: checklist, accesorios, clave del equipo, garantía y cita ----------
drop function if exists public.wo_create(uuid, uuid, text, text, uuid, public.asset_kind, text, text, text, integer, text, integer, text, uuid, timestamptz);
create function public.wo_create(p_branch uuid, p_customer uuid, p_customer_name text, p_customer_phone text,
    p_asset uuid, p_kind public.asset_kind, p_brand text, p_model text, p_identifier text, p_year integer, p_color text,
    p_odometer integer, p_problem text, p_technician uuid default null, p_promised_at timestamptz default null,
    p_checklist jsonb default '{}'::jsonb, p_accessories text default null, p_unlock_code text default null,
    p_warranty_of uuid default null, p_appointment uuid default null) returns uuid
  language plpgsql security definer set search_path to 'public' as $$
declare b branches%rowtype; v_cust uuid; v_asset uuid; v_order uuid; v_wo uuid; v_cur char(3); v_ident text; prev work_orders%rowtype;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_work_shop(b.id) then raise exception 'Sin permiso'; end if;
  if not has_perm('workshop.create', b.id) then raise exception 'PERM_DENIED'; end if;
  if coalesce(trim(p_problem), '') = '' then raise exception 'Describa el problema'; end if;
  if p_odometer is not null and p_odometer < 0 then raise exception 'Kilometraje inválido'; end if;
  if jsonb_typeof(coalesce(p_checklist, '{}'::jsonb)) <> 'object' then raise exception 'Checklist inválido'; end if;
  if p_technician is not null then
    if not has_perm('workshop.assign', b.id) then raise exception 'PERM_DENIED'; end if;
    perform assert_staff(p_technician, b.id, 'technician');
  end if;

  -- Cliente: el elegido de la lista o uno nuevo
  if p_customer is not null then
    select id into v_cust from customers where id = p_customer and company_id = b.company_id and not is_walk_in and route_id is null and deleted_at is null;
    if v_cust is null then raise exception 'Cliente inexistente'; end if;
  else
    if coalesce(trim(p_customer_name), '') = '' then raise exception 'Indique el cliente'; end if;
    insert into customers (branch_id, name, phone, created_by)
    values (b.id, trim(p_customer_name), nullif(trim(coalesce(p_customer_phone, '')), ''), auth.uid())
    returning id into v_cust;
  end if;

  -- Vehículo: el elegido, el que ya tiene esa placa en la empresa (cambia de dueño si hace falta) o uno nuevo
  v_ident := nullif(upper(regexp_replace(trim(coalesce(p_identifier, '')), '\s+', '', 'g')), '');
  if p_asset is not null then
    select id into v_asset from assets where id = p_asset and company_id = b.company_id and deleted_at is null;
    if v_asset is null then raise exception 'Vehículo inexistente'; end if;
  elsif v_ident is not null then
    select id into v_asset from assets where company_id = b.company_id and deleted_at is null and upper(identifier) = v_ident
     order by created_at desc limit 1;
  end if;
  if v_asset is not null then
    update assets set customer_id = v_cust,
           year = coalesce(p_year, year), color = coalesce(nullif(trim(coalesce(p_color, '')), ''), color)
     where id = v_asset;
  elsif v_ident is not null or coalesce(trim(p_brand), '') <> '' or coalesce(trim(p_model), '') <> '' then
    insert into assets (org_id, company_id, branch_id, customer_id, kind, brand, model, identifier, year, color)
    values (b.org_id, b.company_id, b.id, v_cust, coalesce(p_kind, 'other'),
            nullif(trim(coalesce(p_brand, '')), ''), nullif(trim(coalesce(p_model, '')), ''), v_ident,
            p_year, nullif(trim(coalesce(p_color, '')), ''))
    returning id into v_asset;
  end if;

  -- Retorno en garantía: el mismo vehículo, entregado y dentro de los días de garantía
  if p_warranty_of is not null then
    if not has_perm('workshop.warranty', b.id) then raise exception 'PERM_DENIED'; end if;
    select * into prev from work_orders where id = p_warranty_of and branch_id = b.id;
    if not found or prev.asset_id is distinct from v_asset or prev.status <> 'delivered'
       or prev.delivered_at + make_interval(days => prev.warranty_days) < now() then
      raise exception 'WO_NO_WARRANTY';
    end if;
  end if;

  select base_currency into v_cur from companies where id = b.company_id;
  perform ensure_default_warehouse(b.id);
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type)
  values (b.id, v_cust, auth.uid(), 'cash', v_cur, 'work_order') returning id into v_order;
  insert into work_orders (branch_id, order_id, asset_id, technician_id, problem_reported, promised_at, odometer,
                           checklist, accessories, unlock_code, warranty_of)
  values (b.id, v_order, v_asset, p_technician, trim(p_problem), p_promised_at, p_odometer,
          coalesce(p_checklist, '{}'::jsonb), nullif(left(trim(coalesce(p_accessories, '')), 500), ''),
          nullif(left(trim(coalesce(p_unlock_code, '')), 100), ''), p_warranty_of)
  returning id into v_wo;
  insert into work_order_events (org_id, branch_id, work_order_id, from_status, to_status, actor)
  values (b.org_id, b.id, v_wo, null, 'received', auth.uid());

  -- Vino por una cita: queda marcada como llegada
  if p_appointment is not null then
    update workshop_appointments set status = 'arrived', work_order_id = v_wo, updated_at = now()
     where id = p_appointment and branch_id = b.id and status = 'scheduled';
  end if;
  return v_wo;
end $$;

-- Corregir el checklist de recepción
create or replace function public.wo_set_checklist(p_wo uuid, p_checklist jsonb, p_accessories text, p_unlock_code text) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.create');
  if w.status in ('delivered', 'cancelled') then raise exception 'WO_CLOSED'; end if;
  if jsonb_typeof(coalesce(p_checklist, '{}'::jsonb)) <> 'object' then raise exception 'Checklist inválido'; end if;
  update work_orders set checklist = coalesce(p_checklist, '{}'::jsonb),
         accessories = nullif(left(trim(coalesce(p_accessories, '')), 500), ''),
         unlock_code = nullif(left(trim(coalesce(p_unlock_code, '')), 100), ''), updated_at = now()
   where id = w.id;
end $$;

-- ---------- Líneas: en garantía el repuesto va sin cobro; nunca por debajo del adelanto ----------
create or replace function public.wo_add_line(p_wo uuid, p_product uuid, p_description text, p_qty numeric, p_price numeric) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype; o orders%rowtype; pr products%rowtype; v_price numeric;
begin
  w := _wo_for(p_wo, case when p_product is null then 'workshop.add_labor' else 'workshop.add_parts' end);
  if w.status in ('delivered', 'cancelled') then raise exception 'WO_CLOSED'; end if;
  select * into o from orders where id = w.order_id;
  if o.status <> 'draft' then raise exception 'La orden ya fue facturada'; end if;
  if p_qty is null or p_qty <= 0 or p_qty > 10000 then raise exception 'Cantidad inválida'; end if;
  if p_product is not null then
    select * into pr from products where id = p_product and company_id = o.company_id and is_active and deleted_at is null;
    if not found then raise exception 'Producto no disponible'; end if;
    v_price := coalesce(round(p_price, 2), case when w.warranty_of is not null then 0 else pr.unit_price end);
    if v_price < 0 then raise exception 'Precio inválido'; end if;
    if v_price <> pr.unit_price and not (w.warranty_of is not null and v_price = 0) and not has_perm('workshop.price', w.branch_id) then
      raise exception 'PERM_DENIED';
    end if;
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate, item_kind)
    values (o.org_id, o.id, pr.id, pr.name, p_qty, v_price, pr.tax_rate,
            case when pr.product_type = 'service' then 'service' else 'product' end);
  else
    if coalesce(trim(p_description), '') = '' then raise exception 'Describa el trabajo'; end if;
    if p_price is null or p_price < 0 then raise exception 'Precio inválido'; end if;
    insert into order_items (org_id, order_id, description, qty, unit_price, tax_rate, item_kind, technician_id)
    values (o.org_id, o.id, left(trim(p_description), 200), p_qty, round(p_price, 2), 0, 'labor', w.technician_id);
  end if;
end $$;

create or replace function public.wo_set_line_price(p_item uuid, p_price numeric) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare i order_items%rowtype; w work_orders%rowtype; v_status order_status;
begin
  select * into i from order_items where id = p_item;
  if not found then raise exception 'Ítem inexistente'; end if;
  w := _wo_for((select x.id from work_orders x where x.order_id = i.order_id), 'workshop.price');
  select status into v_status from orders where id = i.order_id;
  if v_status <> 'draft' then raise exception 'La orden ya fue facturada'; end if;
  if p_price is null or p_price < 0 then raise exception 'Precio inválido'; end if;
  update order_items set unit_price = round(p_price, 2) where id = i.id;
  perform _wo_check_advance(w.id);
end $$;

create or replace function public.wo_remove_line(p_item uuid) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare i order_items%rowtype; w work_orders%rowtype; v_status order_status;
begin
  select * into i from order_items where id = p_item;
  if not found then raise exception 'Ítem inexistente'; end if;
  w := _wo_for((select x.id from work_orders x where x.order_id = i.order_id), 'workshop.remove_line');
  select status into v_status from orders where id = i.order_id;
  if v_status <> 'draft' then raise exception 'La orden ya fue facturada'; end if;
  delete from order_items where id = i.id;
  perform _wo_check_advance(w.id);
end $$;

create or replace function public.wo_approve(p_wo uuid, p_declined uuid[], p_note text, p_waiting_parts boolean) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype; v_status order_status; v_declined text;
begin
  w := _wo_for(p_wo, 'workshop.quote');
  if w.status not in ('received', 'diagnosing', 'waiting_approval') then raise exception 'WO_BAD_STEP'; end if;
  select status into v_status from orders where id = w.order_id;
  if v_status <> 'draft' then raise exception 'La orden ya fue facturada'; end if;
  select string_agg(description, ', ') into v_declined from order_items where order_id = w.order_id and id = any(coalesce(p_declined, '{}'));
  delete from order_items where order_id = w.order_id and id = any(coalesce(p_declined, '{}'));
  if not exists (select 1 from order_items where order_id = w.order_id) then raise exception 'WO_NO_LINES'; end if;
  perform _wo_check_advance(w.id);
  update work_orders set approved_at = now(), approved_by = auth.uid(),
         approval_note = nullif(concat_ws(' · ', nullif(trim(coalesce(p_note, '')), ''),
                                          case when v_declined is not null then 'No aprobó: ' || v_declined end), ''),
         updated_at = now()
   where id = w.id;
  perform set_work_order_status(w.id, case when p_waiting_parts then 'waiting_parts' else 'in_progress' end::work_order_status);
end $$;

-- ---------- Adelanto en caja ----------
create or replace function public.wo_take_advance(p_wo uuid, p_method public.payment_method, p_amount numeric) returns uuid
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype; o orders%rowtype; v_shift uuid; v_pay uuid; v_total numeric;
begin
  w := _wo_for(p_wo, 'workshop.advance');
  if w.status in ('delivered', 'cancelled') then raise exception 'WO_CLOSED'; end if;
  select * into o from orders where id = w.order_id;
  if o.status <> 'draft' then raise exception 'La orden ya fue facturada'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Monto inválido'; end if;
  v_total := coalesce((select sum(line_total) from order_items where order_id = o.id), 0);
  if v_total <= 0 then raise exception 'WO_NO_LINES'; end if;
  if wo_advance_total(w.id) + p_amount > v_total + 0.004 then raise exception 'WO_ADVANCE_EXCEEDS'; end if;
  select id into v_shift from register_shifts where cashier_id = auth.uid() and status = 'open' and branch_id = w.branch_id limit 1;
  if v_shift is null then raise exception 'Necesita un turno de caja abierto propio en esta sucursal'; end if;
  insert into payments (branch_id, customer_id, origin_type, shift_id, collected_by, method, amount, currency, custody_status, collected_at)
  values (w.branch_id, o.customer_id, 'pos_counter', v_shift, auth.uid(), p_method, round(p_amount, 2), o.currency,
          case when p_method <> 'cash' then 'direct_to_account' else 'in_register' end, now())
  returning id into v_pay;
  insert into work_order_advances (org_id, branch_id, work_order_id, payment_id, created_by)
  values (w.org_id, w.branch_id, w.id, v_pay, auth.uid());
  return v_pay;
end $$;

-- Facturar: el adelanto se aplica a la orden
create or replace function public.wo_invoice(p_wo uuid) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype; a record; i record; v_left numeric; v_take numeric;
begin
  w := _wo_for(p_wo, 'workshop.invoice');
  if w.status <> 'done' then raise exception 'WO_NOT_DONE'; end if;
  if not exists (select 1 from order_items where order_id = w.order_id) then raise exception 'WO_NO_LINES'; end if;
  perform _wo_check_advance(w.id);
  update orders set status = 'confirmed' where id = w.order_id and status = 'draft';
  if not found then raise exception 'La orden ya fue facturada'; end if;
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

-- Cancelar: devuelve los adelantos (reverso en la caja donde se cobraron) y anula la venta en borrador
create or replace function public.wo_cancel(p_wo uuid) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype; p payments%rowtype; v_late boolean;
begin
  w := _wo_for(p_wo, 'workshop.cancel');
  perform set_work_order_status(w.id, 'cancelled');
  for p in select py.* from work_order_advances a join payments py on py.id = a.payment_id
            where a.work_order_id = w.id and not exists (select 1 from payments r where r.reverses_payment_id = py.id) loop
    v_late := exists (select 1 from register_shifts where id = p.shift_id and status <> 'open');
    insert into payments (branch_id, customer_id, origin_type, shift_id, collected_by, method, amount, currency,
                          custody_status, reverses_payment_id, needs_review, review_note, collected_at)
    values (p.branch_id, p.customer_id, p.origin_type, p.shift_id, auth.uid(), p.method, -p.amount, p.currency,
            p.custody_status, p.id, v_late,
            case when v_late then 'Devolución de adelanto de taller después del cierre de caja' end, now());
  end loop;
  update orders set status = 'cancelled' where id = w.order_id and status = 'draft';
end $$;

-- Entregar: kilometraje de salida, garantía y próximo servicio (recordatorio)
drop function if exists public.wo_deliver(uuid, integer, integer);
create function public.wo_deliver(p_wo uuid, p_odometer_out integer, p_warranty_days integer,
    p_next_date date default null, p_next_km integer default null, p_next_note text default null) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype; o orders%rowtype; v_due numeric;
begin
  w := _wo_for(p_wo, 'workshop.deliver');
  select * into o from orders where id = w.order_id;
  if o.status <> 'confirmed' then raise exception 'Primero se factura (confirma) la orden'; end if;
  v_due := o.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0);
  if v_due > 0.004 and not has_perm('workshop.deliver_unpaid', w.branch_id) then raise exception 'WO_UNPAID'; end if;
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

-- ---------- Repuestos pedidos al proveedor ----------
create or replace function public.wo_part_request(p_wo uuid, p_product uuid, p_description text, p_qty numeric, p_supplier uuid) returns uuid
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype; v_desc text; v_id uuid; v_company uuid;
begin
  w := _wo_for(p_wo, 'workshop.parts_order');
  if w.status in ('delivered', 'cancelled') then raise exception 'WO_CLOSED'; end if;
  if p_qty is null or p_qty <= 0 or p_qty > 10000 then raise exception 'Cantidad inválida'; end if;
  select company_id into v_company from branches where id = w.branch_id;
  if p_product is not null then
    select name into v_desc from products where id = p_product and company_id = v_company and deleted_at is null;
    if v_desc is null then raise exception 'Producto no disponible'; end if;
  else
    v_desc := nullif(left(trim(coalesce(p_description, '')), 200), '');
    if v_desc is null then raise exception 'Describa el repuesto'; end if;
  end if;
  if p_supplier is not null and not exists (select 1 from suppliers where id = p_supplier and company_id = v_company and deleted_at is null) then
    raise exception 'Proveedor inexistente';
  end if;
  insert into work_order_part_requests (org_id, branch_id, work_order_id, product_id, description, qty, supplier_id, created_by)
  values (w.org_id, w.branch_id, w.id, p_product, v_desc, p_qty, p_supplier, auth.uid()) returning id into v_id;
  return v_id;
end $$;

create or replace function public.wo_part_request_set(p_request uuid, p_status text) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare r work_order_part_requests%rowtype; w work_orders%rowtype;
begin
  select * into r from work_order_part_requests where id = p_request;
  if not found then raise exception 'Pedido inexistente'; end if;
  w := _wo_for(r.work_order_id, 'workshop.parts_order');
  if p_status not in ('ordered', 'received', 'cancelled') then raise exception 'WO_BAD_STEP'; end if;
  update work_order_part_requests set status = p_status, updated_at = now() where id = r.id;
end $$;

-- Proveedores de la empresa (para pedir repuestos)
create or replace function public.wo_suppliers(p_branch uuid) returns jsonb
  language sql stable security definer set search_path to 'public' as $$
  select case when can_work_shop(p_branch) and has_perm('workshop.parts_order', p_branch) then
    (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'name', s.name, 'phone', s.phone) order by s.name), '[]'::jsonb)
       from suppliers s where s.company_id = (select company_id from branches where id = p_branch) and s.deleted_at is null)
  else '[]'::jsonb end;
$$;

-- ---------- Lectura ----------
create or replace function public.workshop_board(p_branch uuid) returns jsonb
  language plpgsql stable security definer set search_path to 'public' as $$
begin
  if not can_work_shop(p_branch) then raise exception 'Sin permiso'; end if;
  return jsonb_build_object(
    'perms', wo_my_perms(p_branch),
    'technicians', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.full_name) order by p.full_name), '[]'::jsonb)
                      from memberships m join profiles p on p.id = m.user_id
                     where m.branch_id = p_branch and m.role = 'technician' and m.is_active and m.deleted_at is null),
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
declare w work_orders%rowtype; o orders%rowtype; v_paid numeric; v_adv numeric;
begin
  w := _wo_for(p_wo, null);
  select * into o from orders where id = w.order_id;
  v_paid := coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0);
  v_adv := wo_advance_total(w.id);
  return jsonb_build_object(
    'id', w.id, 'branch_id', w.branch_id, 'status', w.status, 'problem', w.problem_reported, 'diagnosis', w.diagnosis,
    'received_at', w.received_at, 'promised_at', w.promised_at, 'delivered_at', w.delivered_at,
    'odometer', w.odometer, 'odometer_out', w.odometer_out, 'warranty_days', w.warranty_days,
    'quote_sent_at', w.quote_sent_at, 'approved_at', w.approved_at, 'approval_note', w.approval_note,
    'approved_by', (select full_name from profiles where id = w.approved_by),
    'technician_id', w.technician_id, 'currency', o.currency, 'invoiced', o.status = 'confirmed',
    'public_token', w.public_token, 'checklist', w.checklist, 'accessories', w.accessories, 'unlock_code', w.unlock_code,
    'warranty_of', w.warranty_of,
    'warranty_of_at', (select received_at from work_orders where id = w.warranty_of),
    'next_service_date', w.next_service_date, 'next_service_km', w.next_service_km, 'next_service_note', w.next_service_note,
    'advance', v_adv,
    'total', case when o.status = 'confirmed' then o.total_amount
                  else coalesce((select sum(line_total) from order_items where order_id = o.id), 0) end,
    'due', case when o.status = 'confirmed' then greatest(o.total_amount - v_paid, 0) end,
    'paid', o.status = 'confirmed' and o.total_amount - v_paid <= 0.004,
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
                'supplier', (select jsonb_build_object('name', s.name, 'phone', s.phone) from suppliers s where s.id = r.supplier_id),
                'at', r.created_at) order by r.created_at), '[]'::jsonb)
                from work_order_part_requests r where r.work_order_id = w.id and r.status <> 'cancelled'),
    'events', (select coalesce(jsonb_agg(jsonb_build_object('from', e.from_status, 'to', e.to_status, 'at', e.at,
                'by', (select full_name from profiles where id = e.actor)) order by e.at), '[]'::jsonb)
                from work_order_events e where e.work_order_id = w.id));
end $$;

-- Búsqueda al recibir o agendar: incluye las órdenes entregadas aún en garantía de cada vehículo
create or replace function public.wo_lookup(p_branch uuid, p_q text) returns jsonb
  language plpgsql stable security definer set search_path to 'public' as $$
declare b branches%rowtype; q text := nullif(lower(trim(coalesce(p_q, ''))), ''); qd text;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_work_shop(b.id) then raise exception 'Sin permiso'; end if;
  if not (has_perm('workshop.create', b.id) or has_perm('workshop.appointments', b.id)) then raise exception 'PERM_DENIED'; end if;
  if q is null or length(q) < 2 then return '[]'::jsonb; end if;
  qd := nullif(regexp_replace(q, '\D', '', 'g'), '');
  return (select coalesce(jsonb_agg(x order by x->>'name'), '[]'::jsonb) from (
    select jsonb_build_object('id', c.id, 'name', c.name, 'phone', c.phone,
      'assets', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'kind', a.kind, 'brand', a.brand, 'model', a.model,
                   'identifier', a.identifier, 'year', a.year, 'color', a.color,
                   'visits', (select count(*) from work_orders w where w.asset_id = a.id and w.status <> 'cancelled'),
                   'last_odometer', (select coalesce(w.odometer_out, w.odometer) from work_orders w where w.asset_id = a.id
                                      and coalesce(w.odometer_out, w.odometer) is not null order by w.received_at desc limit 1),
                   'in_warranty', (select coalesce(jsonb_agg(jsonb_build_object('id', w.id, 'delivered_at', w.delivered_at, 'problem', w.problem_reported)
                                     order by w.delivered_at desc), '[]'::jsonb)
                                     from work_orders w where w.asset_id = a.id and w.status = 'delivered' and w.branch_id = b.id
                                      and w.delivered_at + make_interval(days => w.warranty_days) >= now()))
                   order by a.created_at desc), '[]'::jsonb)
                   from assets a where a.customer_id = c.id and a.deleted_at is null)) as x
      from customers c
     where c.company_id = b.company_id and c.deleted_at is null and not c.is_walk_in and c.route_id is null
       and (lower(c.name) like '%' || q || '%'
            or (qd is not null and length(qd) >= 4 and regexp_replace(coalesce(c.phone, ''), '\D', '', 'g') like '%' || qd || '%')
            or exists (select 1 from assets a where a.customer_id = c.id and a.deleted_at is null
                        and (lower(coalesce(a.identifier, '')) like '%' || replace(q, ' ', '') || '%'
                             or lower(concat_ws(' ', a.brand, a.model)) like '%' || q || '%')))
     order by c.name limit 15) t);
end $$;

-- ---------- Citas ----------
create or replace function public.wo_appointments(p_branch uuid, p_from date, p_to date) returns jsonb
  language plpgsql stable security definer set search_path to 'public' as $$
declare v_tz text;
begin
  if not can_work_shop(p_branch) or not has_perm('workshop.appointments', p_branch) then raise exception 'PERM_DENIED'; end if;
  select coalesce(timezone, 'UTC') into v_tz from branches where id = p_branch;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'customer_id', a.customer_id, 'asset_id', a.asset_id,
            'customer', a.customer_name, 'phone', a.phone, 'vehicle', a.vehicle, 'reason', a.reason, 'at', a.scheduled_at,
            'status', a.status, 'work_order_id', a.work_order_id) order by a.scheduled_at), '[]'::jsonb)
            from workshop_appointments a
           where a.branch_id = p_branch and (a.scheduled_at at time zone v_tz)::date between p_from and p_to);
end $$;

create or replace function public.wo_appointment_save(p_id uuid, p_branch uuid, p_customer uuid, p_asset uuid,
    p_name text, p_phone text, p_vehicle text, p_at timestamptz, p_reason text) returns uuid
  language plpgsql security definer set search_path to 'public' as $$
declare b branches%rowtype; v_id uuid;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_work_shop(b.id) or not has_perm('workshop.appointments', b.id) then raise exception 'PERM_DENIED'; end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'Indique el cliente'; end if;
  if p_at is null then raise exception 'WO_BAD_DATE'; end if;
  if p_customer is not null and not exists (select 1 from customers where id = p_customer and company_id = b.company_id) then raise exception 'Cliente inexistente'; end if;
  if p_asset is not null and not exists (select 1 from assets where id = p_asset and company_id = b.company_id) then raise exception 'Vehículo inexistente'; end if;
  if p_id is null then
    insert into workshop_appointments (org_id, company_id, branch_id, customer_id, asset_id, customer_name, phone, vehicle, reason, scheduled_at, created_by)
    values (b.org_id, b.company_id, b.id, p_customer, p_asset, trim(p_name), nullif(trim(coalesce(p_phone, '')), ''),
            nullif(trim(coalesce(p_vehicle, '')), ''), nullif(trim(coalesce(p_reason, '')), ''), p_at, auth.uid())
    returning id into v_id;
  else
    update workshop_appointments set customer_id = p_customer, asset_id = p_asset, customer_name = trim(p_name),
           phone = nullif(trim(coalesce(p_phone, '')), ''), vehicle = nullif(trim(coalesce(p_vehicle, '')), ''),
           reason = nullif(trim(coalesce(p_reason, '')), ''), scheduled_at = p_at, updated_at = now()
     where id = p_id and branch_id = b.id and status = 'scheduled'
    returning id into v_id;
    if v_id is null then raise exception 'WO_BAD_STEP'; end if;
  end if;
  return v_id;
end $$;

create or replace function public.wo_appointment_set(p_id uuid, p_status text) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare a workshop_appointments%rowtype;
begin
  select * into a from workshop_appointments where id = p_id;
  if not found or not can_work_shop(a.branch_id) or not has_perm('workshop.appointments', a.branch_id) then raise exception 'PERM_DENIED'; end if;
  if a.status <> 'scheduled' or p_status not in ('cancelled', 'no_show') then raise exception 'WO_BAD_STEP'; end if;
  update workshop_appointments set status = p_status, updated_at = now() where id = a.id;
end $$;

-- ---------- Recordatorios de mantenimiento ----------
create or replace function public.wo_reminders(p_branch uuid) returns jsonb
  language plpgsql stable security definer set search_path to 'public' as $$
begin
  if not can_work_shop(p_branch) or not has_perm('workshop.reminders', p_branch) then raise exception 'PERM_DENIED'; end if;
  -- Vencidos o que vencen en los próximos 15 días, del último servicio de cada vehículo
  return (select coalesce(jsonb_agg(jsonb_build_object('id', w.id, 'due', w.next_service_date, 'km', w.next_service_km,
            'note', w.next_service_note, 'sent_at', w.reminder_sent_at, 'customer', c.name, 'phone', c.phone,
            'asset', trim(concat_ws(' ', a.brand, a.model, a.identifier))) order by w.next_service_date), '[]'::jsonb)
            from work_orders w join orders o on o.id = w.order_id join customers c on c.id = o.customer_id
            left join assets a on a.id = w.asset_id
           where w.branch_id = p_branch and w.status = 'delivered' and w.next_service_date is not null
             and w.next_service_date <= current_date + 15
             and not exists (select 1 from work_orders n where n.asset_id = w.asset_id and n.received_at > w.received_at and n.status <> 'cancelled'));
end $$;

create or replace function public.wo_reminder_sent(p_wo uuid) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype;
begin
  select * into w from work_orders where id = p_wo;
  if not found or not can_work_shop(w.branch_id) or not has_perm('workshop.reminders', w.branch_id) then raise exception 'PERM_DENIED'; end if;
  update work_orders set reminder_sent_at = now() where id = w.id;
end $$;

-- ---------- Productividad, comisión y reportes ----------
-- Horas en reparación: suma de los tramos "en trabajo" de la orden
create or replace function public.wo_repair_hours(p_wo uuid) returns numeric
  language sql stable security definer set search_path to 'public' as $$
  select coalesce(round(sum(extract(epoch from (coalesce(nxt, now()) - at)) / 3600)::numeric, 2), 0) from (
    select e.to_status, e.at, lead(e.at) over (order by e.at) as nxt from work_order_events e where e.work_order_id = p_wo) t
   where t.to_status = 'in_progress';
$$;
revoke all on function public.wo_repair_hours(uuid) from public, anon, authenticated;

create or replace function public.workshop_report(p_branch uuid, p_from date, p_to date) returns jsonb
  language plpgsql stable security definer set search_path to 'public' as $$
declare v_tz text;
begin
  if not can_work_shop(p_branch) or not has_perm('workshop.reports', p_branch) then raise exception 'PERM_DENIED'; end if;
  select coalesce(timezone, 'UTC') into v_tz from branches where id = p_branch;
  return (with
    inv as (  -- órdenes facturadas en el periodo
      select w.id, w.technician_id, w.warranty_of, w.received_at, o.total_amount
        from work_orders w join orders o on o.id = w.order_id
       where w.branch_id = p_branch and o.status = 'confirmed'
         and (coalesce(o.confirmed_at, o.updated_at) at time zone v_tz)::date between p_from and p_to),
    lines as (select i.*, inv.technician_id as wo_tech from inv join work_orders w on w.id = inv.id join order_items i on i.order_id = w.order_id),
    done as (  -- tiempo de reparación de las órdenes terminadas en el periodo
      select e.work_order_id, max(e.at) as done_at from work_order_events e join work_orders w on w.id = e.work_order_id
       where w.branch_id = p_branch and e.to_status = 'done' and (e.at at time zone v_tz)::date between p_from and p_to
       group by e.work_order_id)
    select jsonb_build_object(
      'received', (select count(*) from work_orders w where w.branch_id = p_branch and (w.received_at at time zone v_tz)::date between p_from and p_to),
      'delivered', (select count(*) from work_orders w where w.branch_id = p_branch and w.status = 'delivered' and (w.delivered_at at time zone v_tz)::date between p_from and p_to),
      'invoiced', (select count(*) from inv),
      'revenue', (select coalesce(sum(total_amount), 0) from inv),
      'labor', (select coalesce(sum(line_total), 0) from lines where item_kind = 'labor'),
      'parts', (select coalesce(sum(line_total), 0) from lines where item_kind <> 'labor'),
      'warranty_returns', (select count(*) from work_orders w where w.branch_id = p_branch and w.warranty_of is not null and (w.received_at at time zone v_tz)::date between p_from and p_to),
      'avg_days', (select round(avg(extract(epoch from (d.done_at - w.received_at)) / 86400)::numeric, 1) from done d join work_orders w on w.id = d.work_order_id),
      'open', (select jsonb_object_agg(s, n) from (select w.status::text s, count(*) n from work_orders w where w.branch_id = p_branch and w.status not in ('delivered', 'cancelled') group by 1) x),
      'technicians', (select coalesce(jsonb_agg(t order by t->>'name'), '[]'::jsonb) from (
        select jsonb_build_object('id', p.id, 'name', p.full_name,
          'orders', (select count(*) from done d join work_orders w on w.id = d.work_order_id where w.technician_id = p.id),
          'hours', (select coalesce(sum(wo_repair_hours(d.work_order_id)), 0) from done d join work_orders w on w.id = d.work_order_id where w.technician_id = p.id),
          'labor', (select coalesce(sum(l.line_total), 0) from lines l where l.item_kind = 'labor' and coalesce(l.technician_id, l.wo_tech) = p.id),
          'returns', (select count(*) from work_orders r join work_orders orig on orig.id = r.warranty_of
                       where r.branch_id = p_branch and orig.technician_id = p.id and (r.received_at at time zone v_tz)::date between p_from and p_to),
          'pct', coalesce((select commission_pct from workshop_tech_rates where branch_id = p_branch and user_id = p.id), 0)) as t
          from memberships m join profiles p on p.id = m.user_id
         where m.branch_id = p_branch and m.role = 'technician' and m.deleted_at is null) z),
      'can_set_commission', is_branch_manager(p_branch)));
end $$;

-- La comisión la fija el administrador (o gerente)
create or replace function public.wo_set_commission(p_branch uuid, p_user uuid, p_pct numeric) returns void
  language plpgsql security definer set search_path to 'public' as $$
begin
  if not is_branch_manager(p_branch) then raise exception 'PERM_DENIED'; end if;
  if p_pct is null or p_pct < 0 or p_pct > 100 then raise exception 'Porcentaje inválido'; end if;
  perform assert_staff(p_user, p_branch, 'technician');
  insert into workshop_tech_rates (branch_id, user_id, commission_pct) values (p_branch, p_user, round(p_pct, 2))
  on conflict (branch_id, user_id) do update set commission_pct = excluded.commission_pct, updated_at = now();
end $$;

-- ---------- Enlace del cliente: seguimiento, proforma, aprobación en línea e impresión ----------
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
    'business', (select jsonb_build_object('name', coalesce(nullif(org.name, ''), co.legal_name), 'logo', org.logo_path,
                   'address', b.address)
                   from organizations org join companies co on co.org_id = org.id join branches b on b.company_id = co.id
                  where b.id = w.branch_id),
    'customer', (select c.name from customers c where c.id = o.customer_id),
    'asset', (select jsonb_build_object('kind', a.kind, 'brand', a.brand, 'model', a.model, 'identifier', a.identifier, 'year', a.year, 'color', a.color)
                from assets a where a.id = w.asset_id),
    'lines', (select coalesce(jsonb_agg(jsonb_build_object('kind', i.item_kind, 'description', i.description, 'qty', i.qty,
                'price', i.unit_price, 'total', i.line_total) order by i.created_at), '[]'::jsonb)
                from order_items i where i.order_id = o.id));
end $$;

-- El cliente aprueba la proforma completa desde su enlace
create or replace function public.wo_public_approve(p_token uuid) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype; v_status order_status;
begin
  select * into w from work_orders where public_token = p_token for update;
  if not found then raise exception 'Orden inexistente'; end if;
  select status into v_status from orders where id = w.order_id;
  if w.status <> 'waiting_approval' or v_status <> 'draft' or not exists (select 1 from order_items where order_id = w.order_id) then
    raise exception 'WO_BAD_STEP';
  end if;
  update work_orders set approved_at = now(), approved_by = null, approval_note = 'Aprobado por el cliente en línea', updated_at = now()
   where id = w.id;
  perform set_work_order_status(w.id, 'in_progress');
end $$;

-- ---------- Accesos ----------
revoke all on function public.wo_create(uuid, uuid, text, text, uuid, public.asset_kind, text, text, text, integer, text, integer, text, uuid, timestamptz, jsonb, text, text, uuid, uuid) from public, anon;
revoke all on function public.wo_set_checklist(uuid, jsonb, text, text) from public, anon;
revoke all on function public.wo_take_advance(uuid, public.payment_method, numeric) from public, anon;
revoke all on function public.wo_deliver(uuid, integer, integer, date, integer, text) from public, anon;
revoke all on function public.wo_part_request(uuid, uuid, text, numeric, uuid) from public, anon;
revoke all on function public.wo_part_request_set(uuid, text) from public, anon;
revoke all on function public.wo_suppliers(uuid) from public, anon;
revoke all on function public.wo_appointments(uuid, date, date) from public, anon;
revoke all on function public.wo_appointment_save(uuid, uuid, uuid, uuid, text, text, text, timestamptz, text) from public, anon;
revoke all on function public.wo_appointment_set(uuid, text) from public, anon;
revoke all on function public.wo_reminders(uuid) from public, anon;
revoke all on function public.wo_reminder_sent(uuid) from public, anon;
revoke all on function public.workshop_report(uuid, date, date) from public, anon;
revoke all on function public.wo_set_commission(uuid, uuid, numeric) from public, anon;
revoke all on function public.wo_public(uuid) from public;
revoke all on function public.wo_public_approve(uuid) from public;
grant execute on function
  public.wo_create(uuid, uuid, text, text, uuid, public.asset_kind, text, text, text, integer, text, integer, text, uuid, timestamptz, jsonb, text, text, uuid, uuid),
  public.wo_set_checklist(uuid, jsonb, text, text), public.wo_take_advance(uuid, public.payment_method, numeric),
  public.wo_deliver(uuid, integer, integer, date, integer, text), public.wo_part_request(uuid, uuid, text, numeric, uuid),
  public.wo_part_request_set(uuid, text), public.wo_suppliers(uuid), public.wo_appointments(uuid, date, date),
  public.wo_appointment_save(uuid, uuid, uuid, uuid, text, text, text, timestamptz, text), public.wo_appointment_set(uuid, text),
  public.wo_reminders(uuid), public.wo_reminder_sent(uuid), public.workshop_report(uuid, date, date),
  public.wo_set_commission(uuid, uuid, numeric)
  to authenticated;
grant execute on function public.wo_public(uuid), public.wo_public_approve(uuid) to anon, authenticated;
