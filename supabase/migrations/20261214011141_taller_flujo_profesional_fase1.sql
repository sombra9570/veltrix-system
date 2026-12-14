-- ============================================================================
-- Taller, fase 1: flujo profesional de la orden de trabajo
--   Recibido → Diagnóstico → Proforma enviada → (aprobación del cliente) → Esperando repuestos / En reparación
--   → Terminado → facturada (por cobrar en caja) → Entregado. Cancelar solo antes de facturar.
-- Cada acción tiene su propio permiso (workshop.*). Cliente y vehículo se reutilizan (búsqueda por placa,
-- teléfono o nombre) y cada vehículo guarda su historial. El técnico sin "ver todas" solo ve sus órdenes.
-- ============================================================================

-- ---------- Datos nuevos de la orden ----------
alter table public.work_orders
  add column if not exists quote_sent_at timestamptz,
  add column if not exists approved_at timestamptz,
  add column if not exists approved_by uuid references public.profiles(id),
  add column if not exists approval_note text,
  add column if not exists odometer_out integer,
  add column if not exists cancelled_at timestamptz;

alter table public.work_orders drop constraint if exists work_orders_odometer_check;
alter table public.work_orders add constraint work_orders_odometer_check
  check ((odometer is null or odometer >= 0) and (odometer_out is null or odometer_out >= 0));

-- Fotos de salida (estado en que se entrega) además de las de entrada
alter table public.work_order_files drop constraint if exists work_order_files_kind_check;
alter table public.work_order_files add constraint work_order_files_kind_check
  check (kind = any (array['photo', 'photo_out', 'signature']));

create index if not exists assets_identifier_idx on public.assets (company_id, upper(identifier)) where deleted_at is null and identifier is not null;

-- ---------- Permisos por defecto de Taller (uno por acción) ----------
-- Asesor (recepción): opera toda la orden, salvo cambiar precios, entregar con saldo y cancelar.
-- Técnico: diagnóstico, repuestos, mano de obra y avance de la reparación de sus propias órdenes.
-- Cajero: facturar y entregar. Supervisor y gerente: todo. El administrador siempre puede todo.
create or replace function public.workshop_perm_default(p_role text, p_key text) returns boolean
  language sql immutable set search_path to 'public' as $$
  select case
    when p_role in ('supervisor', 'manager') then true
    when p_role = 'reception' then p_key in ('workshop.create', 'workshop.assign', 'workshop.diagnose', 'workshop.add_parts',
      'workshop.add_labor', 'workshop.quote', 'workshop.progress', 'workshop.view_all', 'workshop.remove_line',
      'workshop.invoice', 'workshop.deliver')
    when p_role = 'technician' then p_key in ('workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor', 'workshop.progress')
    when p_role = 'cashier' then p_key in ('workshop.invoice', 'workshop.deliver')
    else false end;
$$;
revoke all on function public.workshop_perm_default(text, text) from public, anon, authenticated;

-- ---------- Quién entra al taller ----------
-- El cajero entra para facturar, cobrar y entregar (solo ve las órdenes terminadas)
create or replace function public.can_work_shop(p_branch uuid) returns boolean
  language sql stable security definer set search_path to 'public' as $$
  select is_branch_manager(p_branch) or has_branch_role(p_branch, '{technician}')
      or (has_branch_role(p_branch, '{reception,cashier}')
          and 'workshop' = any(company_modules((select b.company_id from branches b where b.id = p_branch))));
$$;

-- Qué órdenes ve la persona: todas (permiso), las asignadas a él, o el cajero las terminadas
create or replace function public.wo_visible(w public.work_orders) returns boolean
  language sql stable security definer set search_path to 'public' as $$
  select has_perm('workshop.view_all', w.branch_id)
      or w.technician_id = auth.uid()
      or (has_branch_role(w.branch_id, '{cashier}') and w.status in ('done', 'delivered'));
$$;
revoke all on function public.wo_visible(public.work_orders) from public, anon, authenticated;

-- Abre la orden para una acción: existe, la persona trabaja en el taller, la ve y tiene el permiso
create or replace function public._wo_for(p_wo uuid, p_perm text) returns public.work_orders
  language plpgsql stable security definer set search_path to 'public' as $$
declare w work_orders%rowtype;
begin
  select * into w from work_orders where id = p_wo;
  if not found then raise exception 'Orden inexistente'; end if;
  if not can_work_shop(w.branch_id) or not wo_visible(w) then raise exception 'Sin permiso'; end if;
  if p_perm is not null and not has_perm(p_perm, w.branch_id) then raise exception 'PERM_DENIED'; end if;
  return w;
end $$;
revoke all on function public._wo_for(uuid, text) from public, anon, authenticated;

-- ---------- Cambio de estado (único lugar con las reglas del flujo) ----------
drop function if exists public.wo_update(uuid, public.work_order_status, text, uuid);
drop function if exists public.set_work_order_status(uuid, public.work_order_status, text);
create function public.set_work_order_status(p_wo uuid, p_status public.work_order_status) returns void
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
end $$;
revoke all on function public.set_work_order_status(uuid, public.work_order_status) from public, anon, authenticated;

-- Avance del trabajo: diagnóstico, esperando repuestos, en reparación, terminado
create or replace function public.wo_set_status(p_wo uuid, p_status public.work_order_status) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype;
begin
  if p_status not in ('diagnosing', 'waiting_parts', 'in_progress', 'done') then raise exception 'WO_BAD_STEP'; end if;
  w := _wo_for(p_wo, 'workshop.progress');
  perform set_work_order_status(w.id, p_status);
end $$;

-- ---------- Búsqueda de cliente y vehículo (recepción) ----------
create or replace function public.wo_lookup(p_branch uuid, p_q text) returns jsonb
  language plpgsql stable security definer set search_path to 'public' as $$
declare b branches%rowtype; q text := nullif(lower(trim(coalesce(p_q, ''))), ''); qd text;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_work_shop(b.id) then raise exception 'Sin permiso'; end if;
  if not has_perm('workshop.create', b.id) then raise exception 'PERM_DENIED'; end if;
  if q is null or length(q) < 2 then return '[]'::jsonb; end if;
  qd := nullif(regexp_replace(q, '\D', '', 'g'), '');
  return (select coalesce(jsonb_agg(x order by x->>'name'), '[]'::jsonb) from (
    select jsonb_build_object('id', c.id, 'name', c.name, 'phone', c.phone,
      'assets', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'kind', a.kind, 'brand', a.brand, 'model', a.model,
                   'identifier', a.identifier, 'year', a.year, 'color', a.color,
                   'visits', (select count(*) from work_orders w where w.asset_id = a.id and w.status <> 'cancelled'),
                   'last_odometer', (select coalesce(w.odometer_out, w.odometer) from work_orders w where w.asset_id = a.id
                                      and coalesce(w.odometer_out, w.odometer) is not null order by w.received_at desc limit 1))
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

-- Historial de servicios de un vehículo o equipo
create or replace function public.wo_asset_history(p_asset uuid) returns jsonb
  language plpgsql stable security definer set search_path to 'public' as $$
declare a assets%rowtype;
begin
  select * into a from assets where id = p_asset and deleted_at is null;
  if not found or not can_work_shop(a.branch_id) then raise exception 'Sin permiso'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', w.id, 'status', w.status, 'received_at', w.received_at,
            'problem', w.problem_reported, 'diagnosis', w.diagnosis, 'odometer', w.odometer,
            'total', case when o.status = 'confirmed' then o.total_amount end) order by w.received_at desc), '[]'::jsonb)
            from work_orders w join orders o on o.id = w.order_id
           where w.asset_id = a.id and w.status <> 'cancelled');
end $$;

-- ---------- Crear la orden (recepción) ----------
drop function if exists public.wo_create(uuid, uuid, text, text, public.asset_kind, text, text, text, text, uuid, timestamptz);
drop function if exists public.create_work_order(uuid, uuid, text, uuid, timestamptz);
create function public.wo_create(p_branch uuid, p_customer uuid, p_customer_name text, p_customer_phone text,
    p_asset uuid, p_kind public.asset_kind, p_brand text, p_model text, p_identifier text, p_year integer, p_color text,
    p_odometer integer, p_problem text, p_technician uuid default null, p_promised_at timestamptz default null) returns uuid
  language plpgsql security definer set search_path to 'public' as $$
declare b branches%rowtype; v_cust uuid; v_asset uuid; v_order uuid; v_wo uuid; v_cur char(3); v_ident text;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_work_shop(b.id) then raise exception 'Sin permiso'; end if;
  if not has_perm('workshop.create', b.id) then raise exception 'PERM_DENIED'; end if;
  if coalesce(trim(p_problem), '') = '' then raise exception 'Describa el problema'; end if;
  if p_odometer is not null and p_odometer < 0 then raise exception 'Kilometraje inválido'; end if;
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

  select base_currency into v_cur from companies where id = b.company_id;
  perform ensure_default_warehouse(b.id);
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type)
  values (b.id, v_cust, auth.uid(), 'cash', v_cur, 'work_order') returning id into v_order;
  insert into work_orders (branch_id, order_id, asset_id, technician_id, problem_reported, promised_at, odometer)
  values (b.id, v_order, v_asset, p_technician, trim(p_problem), p_promised_at, p_odometer) returning id into v_wo;
  return v_wo;
end $$;

-- ---------- Acciones sobre la orden (una por permiso) ----------
create or replace function public.wo_set_technician(p_wo uuid, p_technician uuid) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.assign');
  if w.status in ('delivered', 'cancelled') then raise exception 'WO_CLOSED'; end if;
  if p_technician is not null then perform assert_staff(p_technician, w.branch_id, 'technician'); end if;
  update work_orders set technician_id = p_technician, updated_at = now() where id = w.id;
end $$;

create or replace function public.wo_set_diagnosis(p_wo uuid, p_diagnosis text) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.diagnose');
  if w.status in ('delivered', 'cancelled') then raise exception 'WO_CLOSED'; end if;
  update work_orders set diagnosis = nullif(left(trim(coalesce(p_diagnosis, '')), 4000), ''), updated_at = now() where id = w.id;
  -- Al anotar el diagnóstico de una orden recién recibida, pasa a "Diagnóstico"
  if w.status = 'received' and nullif(trim(coalesce(p_diagnosis, '')), '') is not null then
    perform set_work_order_status(w.id, 'diagnosing');
  end if;
end $$;

-- Repuesto del catálogo (precio de lista; otro precio solo con permiso) o mano de obra
create or replace function public.wo_add_line(p_wo uuid, p_product uuid, p_description text, p_qty numeric, p_price numeric) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype; o orders%rowtype; pr products%rowtype;
begin
  w := _wo_for(p_wo, case when p_product is null then 'workshop.add_labor' else 'workshop.add_parts' end);
  if w.status in ('delivered', 'cancelled') then raise exception 'WO_CLOSED'; end if;
  select * into o from orders where id = w.order_id;
  if o.status <> 'draft' then raise exception 'La orden ya fue facturada'; end if;
  if p_qty is null or p_qty <= 0 or p_qty > 10000 then raise exception 'Cantidad inválida'; end if;
  if p_product is not null then
    select * into pr from products where id = p_product and company_id = o.company_id and is_active and deleted_at is null;
    if not found then raise exception 'Producto no disponible'; end if;
    if p_price is not null and round(p_price, 2) <> pr.unit_price and not has_perm('workshop.price', w.branch_id) then raise exception 'PERM_DENIED'; end if;
    if p_price is not null and p_price < 0 then raise exception 'Precio inválido'; end if;
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate, item_kind)
    values (o.org_id, o.id, pr.id, pr.name, p_qty, coalesce(round(p_price, 2), pr.unit_price), pr.tax_rate,
            case when pr.product_type = 'service' then 'service' else 'product' end);
  else
    if coalesce(trim(p_description), '') = '' then raise exception 'Describa el trabajo'; end if;
    if p_price is null or p_price < 0 then raise exception 'Precio inválido'; end if;
    insert into order_items (org_id, order_id, description, qty, unit_price, tax_rate, item_kind, technician_id)
    values (o.org_id, o.id, left(trim(p_description), 200), p_qty, round(p_price, 2), 0, 'labor', w.technician_id);
  end if;
end $$;

-- Cambiar el precio de una línea (permiso propio)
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
end $$;

-- Proforma enviada al cliente: queda esperando su aprobación
create or replace function public.wo_quote_sent(p_wo uuid) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.quote');
  if not exists (select 1 from order_items where order_id = w.order_id) then raise exception 'WO_NO_LINES'; end if;
  if w.status = 'waiting_approval' then
    update work_orders set quote_sent_at = now(), updated_at = now() where id = w.id;
  else
    perform set_work_order_status(w.id, 'waiting_approval');
  end if;
end $$;

-- El cliente aprobó: se quitan las líneas que no aceptó y se anota quién y cuándo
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
  update work_orders set approved_at = now(), approved_by = auth.uid(),
         approval_note = nullif(concat_ws(' · ', nullif(trim(coalesce(p_note, '')), ''),
                                          case when v_declined is not null then 'No aprobó: ' || v_declined end), ''),
         updated_at = now()
   where id = w.id;
  perform set_work_order_status(w.id, case when p_waiting_parts then 'waiting_parts' else 'in_progress' end::work_order_status);
end $$;

-- Facturar y enviar a caja: solo con el trabajo terminado
create or replace function public.wo_invoice(p_wo uuid) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.invoice');
  if w.status <> 'done' then raise exception 'WO_NOT_DONE'; end if;
  if not exists (select 1 from order_items where order_id = w.order_id) then raise exception 'WO_NO_LINES'; end if;
  update orders set status = 'confirmed' where id = w.order_id and status = 'draft';
  if not found then raise exception 'La orden ya fue facturada'; end if;
end $$;

-- Entregar: facturada y pagada (o con permiso de entregar con saldo); kilometraje de salida y garantía
create or replace function public.wo_deliver(p_wo uuid, p_odometer_out integer, p_warranty_days integer) returns void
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
  update work_orders set odometer_out = p_odometer_out, warranty_days = coalesce(p_warranty_days, warranty_days), updated_at = now() where id = w.id;
  perform set_work_order_status(w.id, 'delivered');
end $$;

-- Cancelar: solo antes de facturar; la venta en borrador se anula
create or replace function public.wo_cancel(p_wo uuid) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.cancel');
  perform set_work_order_status(w.id, 'cancelled');
  update orders set status = 'cancelled' where id = w.order_id and status = 'draft';
end $$;

-- ---------- Lectura ----------
-- Lo que la persona puede hacer en el taller (la pantalla muestra solo esos botones)
create or replace function public.wo_my_perms(p_branch uuid) returns jsonb
  language sql stable security definer set search_path to 'public' as $$
  select jsonb_object_agg(replace(k, 'workshop.', ''), has_perm(k, p_branch))
    from unnest(array['workshop.create', 'workshop.assign', 'workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor',
                      'workshop.price', 'workshop.remove_line', 'workshop.quote', 'workshop.progress', 'workshop.view_all',
                      'workshop.invoice', 'workshop.deliver', 'workshop.deliver_unpaid', 'workshop.cancel']) k;
$$;
revoke all on function public.wo_my_perms(uuid) from public, anon, authenticated;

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
declare w work_orders%rowtype; o orders%rowtype; v_paid numeric;
begin
  w := _wo_for(p_wo, null);
  select * into o from orders where id = w.order_id;
  v_paid := coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0);
  return jsonb_build_object(
    'id', w.id, 'branch_id', w.branch_id, 'status', w.status, 'problem', w.problem_reported, 'diagnosis', w.diagnosis,
    'received_at', w.received_at, 'promised_at', w.promised_at, 'delivered_at', w.delivered_at,
    'odometer', w.odometer, 'odometer_out', w.odometer_out, 'warranty_days', w.warranty_days,
    'quote_sent_at', w.quote_sent_at, 'approved_at', w.approved_at, 'approval_note', w.approval_note,
    'approved_by', (select full_name from profiles where id = w.approved_by),
    'technician_id', w.technician_id, 'currency', o.currency, 'invoiced', o.status = 'confirmed',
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
                from order_items i where i.order_id = o.id));
end $$;

-- Fotos: de entrada, de salida y firma
create or replace function public.wo_file_add(p_wo uuid, p_kind text, p_path text) returns uuid
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype; v_id uuid; n int;
begin
  w := _wo_resolve(p_wo);
  if w.id is null then raise exception 'Orden inexistente'; end if;
  if not can_work_shop(w.branch_id) or not wo_visible(w) then raise exception 'PERM_DENIED'; end if;
  if w.status = 'cancelled' then raise exception 'WO_CLOSED'; end if;
  if p_kind not in ('photo', 'photo_out', 'signature') then raise exception 'Tipo inválido'; end if;
  if split_part(p_path, '/', 1) <> w.org_id::text or split_part(p_path, '/', 2) <> w.branch_id::text then raise exception 'Ruta inválida'; end if;
  select count(*) into n from work_order_files where work_order_id = w.id and kind = p_kind;
  if p_kind in ('photo', 'photo_out') and n >= 8 then raise exception 'WO_PHOTO_LIMIT'; end if;
  if p_kind = 'signature' then delete from work_order_files where work_order_id = w.id and kind = 'signature'; end if;
  insert into work_order_files (org_id, branch_id, work_order_id, kind, path, created_by)
  values (w.org_id, w.branch_id, w.id, p_kind, p_path, auth.uid()) returning id into v_id;
  return v_id;
end $$;

-- ---------- Accesos ----------
revoke all on function public.wo_set_status(uuid, public.work_order_status) from public, anon;
revoke all on function public.wo_lookup(uuid, text) from public, anon;
revoke all on function public.wo_asset_history(uuid) from public, anon;
revoke all on function public.wo_create(uuid, uuid, text, text, uuid, public.asset_kind, text, text, text, integer, text, integer, text, uuid, timestamptz) from public, anon;
revoke all on function public.wo_set_technician(uuid, uuid) from public, anon;
revoke all on function public.wo_set_diagnosis(uuid, text) from public, anon;
revoke all on function public.wo_set_line_price(uuid, numeric) from public, anon;
revoke all on function public.wo_quote_sent(uuid) from public, anon;
revoke all on function public.wo_approve(uuid, uuid[], text, boolean) from public, anon;
revoke all on function public.wo_deliver(uuid, integer, integer) from public, anon;
revoke all on function public.wo_cancel(uuid) from public, anon;
grant execute on function public.wo_set_status(uuid, public.work_order_status), public.wo_lookup(uuid, text), public.wo_asset_history(uuid),
  public.wo_create(uuid, uuid, text, text, uuid, public.asset_kind, text, text, text, integer, text, integer, text, uuid, timestamptz),
  public.wo_set_technician(uuid, uuid), public.wo_set_diagnosis(uuid, text), public.wo_set_line_price(uuid, numeric),
  public.wo_quote_sent(uuid), public.wo_approve(uuid, uuid[], text, boolean), public.wo_deliver(uuid, integer, integer), public.wo_cancel(uuid)
  to authenticated;

-- ---------- Catálogo de permisos y quién los puede recibir ----------
create or replace function public.perm_catalog() RETURNS text[]
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select array['cash.see_expected', 'cash.expense', 'cash.withdraw', 'cash.deposit', 'cash.change_fund',
    'sales.credit', 'customers.create', 'customers.edit', 'customers.view_docs', 'customers.upload_docs', 'collector.expenses', 'collector.pay_out',
    'loans.create', 'loans.customers', 'loans.interest', 'loans.cancel', 'loans.reschedule',
    'routes.liquidate', 'routes.invest', 'routes.approve_loans',
    'payments.reverse', 'products.create', 'products.edit', 'products.price', 'products.delete', 'products.see_code',
    'inv.receive', 'inv.purchase', 'inv.adjust',
    'inv.out_waste', 'inv.out_damaged', 'inv.out_expired', 'inv.out_internal', 'inv.out_supplier_return', 'inv.out_other',
    'inv.transfer', 'reports.export', 'sales.cancel_request', 'inv.see_cost', 'inv.photo',
    'store.photo', 'store.publish', 'store.edit_info', 'store.orders', 'store.assign', 'store.portions',
    'tables.remove_item', 'workshop.remove_line', 'workshop.invoice', 'workshop.create', 'workshop.assign', 'workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor', 'workshop.price', 'workshop.quote', 'workshop.progress', 'workshop.view_all', 'workshop.deliver', 'workshop.deliver_unpaid', 'workshop.cancel', 'ai.use',
    'payments.record_installment', 'payments.record_partial', 'collector.delete_installments', 'collector.delete_credits', 'collector.delete_customers', 'collector.delete_expenses', 'perms.manage', 'routes.assign', 'reports.supervisors', 'collectors.rate', 'customers.photo_gallery', 'loans.set_cap', 'customers.change_location', 'collectors.lock',
    'tables.void_sent', 'tables.discount', 'tables.transfer', 'tables.others', 'tables.close', 'kitchen.sold_out', 'tables.split', 'tables.reopen', 'tables.reservations', 'tables.release', 'supplies.view', 'supplies.create', 'supplies.receive', 'supplies.waste', 'supplies.delete', 'delivery.view', 'delivery.accept', 'delivery.assign', 'delivery.cash', 'tables.fire', 'tables.customer', 'org.branding', 'tables.qr_alert', 'tables.charge', 'kitchen.alert_new', 'tables.alert_new', 'tables.alert_preparing', 'tables.alert_ready', 'tables.alert_togo', 'kitchen.alert_late', 'kitchen.alert_void', 'tables.merge', 'tables.history'];
$$;

create or replace function public.perm_default(p_role text, p_key text) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case
    when p_key = 'ai.use' then false
    when p_role = 'manager' then perm_default_base('supervisor', p_key)
    when p_key like 'workshop.%' then workshop_perm_default(p_role, p_key)
    when p_key = 'tables.remove_item' then p_role = 'supervisor' or p_key = any(role_offered_keys(p_role))
    when p_role in ('cashier','storekeeper','accountant','director','secretary','waiter','kitchen','technician','delivery','reception')
         and p_key = any(perm_catalog()) then p_key = any(role_default_keys(p_role))
    else perm_default_base(p_role, p_key) end;
$$;

create or replace function public.role_offered_keys_base(p_role text) RETURNS text[]
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case p_role
    when 'supervisor' then array['cash.see_expected','cash.expense','cash.withdraw','cash.deposit','cash.change_fund','payments.reverse','sales.credit','inv.see_cost','inv.adjust','products.price','products.delete','customers.edit','reports.export','store.publish','loans.create','loans.interest','loans.cancel','loans.reschedule','routes.invest','routes.liquidate','routes.approve_loans','loans.customers','payments.record_installment','payments.record_partial','collector.expenses','collector.pay_out','collector.delete_installments','collector.delete_credits','collector.delete_customers','collector.delete_expenses','collectors.rate','collectors.lock','tables.remove_item','tables.void_sent','tables.discount','tables.transfer','tables.others','tables.close','kitchen.sold_out','tables.split','tables.reopen','tables.reservations','tables.release','delivery.view','delivery.accept','delivery.assign','delivery.cash','tables.fire','tables.customer','tables.qr_alert','kitchen.alert_new','tables.alert_new','tables.alert_preparing','tables.alert_ready','tables.alert_togo','kitchen.alert_late','kitchen.alert_void','tables.merge','tables.history','workshop.create','workshop.assign','workshop.diagnose','workshop.add_parts','workshop.add_labor','workshop.price','workshop.quote','workshop.progress','workshop.view_all','workshop.deliver','workshop.deliver_unpaid','workshop.cancel','workshop.remove_line','workshop.invoice']
    when 'manager' then array['cash.see_expected','cash.expense','cash.withdraw','cash.deposit','cash.change_fund','payments.reverse','sales.credit','inv.see_cost','inv.adjust','products.price','products.delete','customers.edit','reports.export','store.publish','loans.create','loans.interest','loans.cancel','loans.reschedule','routes.invest','routes.liquidate','routes.approve_loans','loans.customers','payments.record_installment','payments.record_partial','collector.expenses','collector.pay_out','collector.delete_installments','collector.delete_credits','collector.delete_customers','collector.delete_expenses','perms.manage','routes.assign','reports.supervisors','loans.set_cap','collectors.lock','org.branding','tables.qr_alert','products.create','products.edit','products.delete','inv.receive','inv.purchase','inv.transfer','inv.photo','inv.out_waste','inv.out_damaged','inv.out_expired','inv.out_internal','inv.out_supplier_return','inv.out_other','store.photo','store.edit_info','store.orders','store.assign','delivery.view','delivery.accept','delivery.assign','delivery.cash','workshop.create','workshop.assign','workshop.diagnose','workshop.add_parts','workshop.add_labor','workshop.price','workshop.quote','workshop.progress','workshop.view_all','workshop.deliver','workshop.deliver_unpaid','workshop.cancel','workshop.remove_line','workshop.invoice']
    when 'cashier' then array['products.see_code','cash.see_expected','cash.expense','cash.withdraw','cash.deposit','cash.change_fund','payments.reverse','sales.cancel_request','store.photo','store.publish','store.edit_info','store.orders','store.assign','store.portions','tables.remove_item','tables.void_sent','tables.discount','tables.transfer','tables.others','tables.close','tables.split','tables.reopen','tables.reservations','tables.release','delivery.view','delivery.accept','delivery.assign','delivery.cash','tables.fire','tables.customer','tables.qr_alert','tables.alert_new','tables.alert_ready','tables.alert_togo','kitchen.alert_late','tables.merge','tables.history','workshop.invoice','workshop.deliver','workshop.deliver_unpaid']
    when 'vendor' then array['products.see_code','sales.credit','inv.see_cost','customers.create','customers.edit','customers.view_docs','customers.upload_docs','payments.reverse','sales.cancel_request','store.photo','store.publish','store.edit_info','store.orders','store.assign','tables.alert_togo']
    when 'collector' then array['collector.expenses','collector.pay_out','collector.portfolio','loans.create','loans.customers','loans.interest','loans.cancel','loans.reschedule','payments.reverse','routes.liquidate','routes.invest','customers.photo_gallery','customers.change_location']
    when 'storekeeper' then array['products.see_code','products.create','products.edit','products.price','products.delete','inv.receive','inv.purchase','inv.adjust','inv.out_waste','inv.out_damaged','inv.out_expired','inv.out_internal','inv.out_supplier_return','inv.out_other','inv.transfer','inv.see_cost','inv.photo','store.photo','store.publish','store.edit_info','store.orders','store.assign']
    when 'accountant' then array['reports.export','inv.see_cost','products.see_code','customers.view_docs']
    when 'director' then array['reports.export','inv.see_cost','products.see_code','customers.view_docs']
    when 'secretary' then array['reports.export','products.see_code','customers.view_docs']
    when 'waiter' then array['products.see_code','sales.cancel_request','tables.remove_item','tables.void_sent','tables.discount','tables.transfer','tables.others','tables.close','tables.split','tables.reopen','tables.reservations','tables.release','tables.fire','tables.customer','tables.qr_alert','tables.charge','tables.alert_new','tables.alert_preparing','tables.alert_ready','tables.merge','tables.history']
    when 'kitchen' then array['products.see_code','kitchen.sold_out','supplies.view','supplies.create','supplies.receive','supplies.waste','supplies.delete','kitchen.alert_new','kitchen.alert_late','kitchen.alert_void']
    when 'technician' then array['customers.create','customers.edit','customers.view_docs','customers.upload_docs','products.see_code','workshop.diagnose','workshop.add_parts','workshop.add_labor','workshop.progress','workshop.view_all','workshop.remove_line']
    when 'delivery' then array['products.see_code']
    when 'reception' then array['customers.create','customers.edit','customers.view_docs','customers.upload_docs','products.see_code','sales.cancel_request','store.orders','cash.expense','cash.withdraw','cash.deposit','cash.change_fund','payments.reverse','delivery.view','delivery.accept','delivery.assign','delivery.cash','tables.alert_togo','workshop.create','workshop.assign','workshop.diagnose','workshop.add_parts','workshop.add_labor','workshop.price','workshop.quote','workshop.progress','workshop.view_all','workshop.deliver','workshop.deliver_unpaid','workshop.cancel','workshop.remove_line','workshop.invoice']
    else '{}'::text[] end;
$$;

-- ---------- Caja: las órdenes de taller facturadas llegan a la cola de cobro con su vehículo o equipo ----------
drop function if exists public.get_cashier_queue();
create function public.get_cashier_queue() returns table(order_id uuid, customer_id uuid, customer_name text, vendor_name text,
    total numeric, balance numeric, created_at timestamptz, detail text)
  language sql stable security definer set search_path to 'public' as $$
  select o.id, c.id, coalesce((select dt.name from dining_tables dt where dt.id = o.table_id), c.name), pv.full_name, o.total_amount,
         o.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0),
         o.created_at,
         (select nullif(trim(concat_ws(' ', a.brand, a.model, a.identifier)), '')
            from work_orders w join assets a on a.id = w.asset_id where w.order_id = o.id)
    from orders o
    join customers c on c.id = o.customer_id
    join profiles pv on pv.id = o.vendor_id
   where o.status = 'confirmed' and o.payment_condition = 'cash'
     and o.approval_status in ('auto_approved','approved')
     and o.branch_id in (select branch_id from register_shifts where cashier_id = auth.uid() and status = 'open')
     and o.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0) > 0
     and (has_branch_role(o.branch_id, '{cashier}') or owner_of_branch(o.branch_id) or is_branch_manager(o.branch_id)
          or (o.table_id is not null and can_charge_tables(o.branch_id)
              and (o.vendor_id = auth.uid() or has_perm('tables.others', o.branch_id))))
   order by o.created_at;
$$;
revoke all on function public.get_cashier_queue() from public, anon;
grant execute on function public.get_cashier_queue() to authenticated;
