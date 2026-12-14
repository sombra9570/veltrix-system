-- Rubro "Servicio técnico y celulares" (fase 1 aprobada por el usuario, 14 dic).
-- Usa el mismo motor de órdenes del taller (estados, caja, cobros, inventario, enlace del cliente, reportes);
-- lo propio del rubro: perfil 'devices', prueba de funciones antes y después, cobro de revisión y cierre sin reparar.

alter table public.work_orders
  add column if not exists diagnostic_fee numeric(12,2) not null default 0 check (diagnostic_fee >= 0),
  add column if not exists tests jsonb not null default '{}'::jsonb,
  add column if not exists declined_at timestamptz;

-- Perfil del taller según el rubro de la empresa: un solo lugar
create or replace function public._workshop_profile(p_company uuid)
returns text
language sql stable security definer set search_path to 'public'
as $$
  select case
    when 'mechanic' = any(c.business_categories) then 'automotive'
    when 'tech_repair' = any(c.business_categories) then 'devices'
    else 'general' end
    from companies c where c.id = p_company;
$$;
revoke all on function public._workshop_profile(uuid) from public, anon, authenticated;

create or replace function public._workshop_kinds(p_company uuid)
returns text[]
language sql stable security definer set search_path to 'public'
as $$
  select case when _workshop_profile(p_company) = 'automotive'
    then array['vehicle', 'pickup', 'suv', 'motorcycle', 'truck', 'dump_truck', 'bus', 'minibus']
    else array['device', 'equipment', 'other'] end;
$$;
revoke all on function public._workshop_kinds(uuid) from public, anon, authenticated;

-- Lo que la pantalla necesita saber del rubro: perfil y tipos que recibe
create or replace function public.workshop_setup(p_branch uuid)
returns jsonb
language plpgsql stable security definer set search_path to 'public'
as $$
declare v_company uuid;
begin
  if not can_work_shop(p_branch) then raise exception 'Sin permiso'; end if;
  select company_id into v_company from branches where id = p_branch;
  return jsonb_build_object('profile', _workshop_profile(v_company), 'kinds', to_jsonb(_workshop_kinds(v_company)));
end $$;
revoke all on function public.workshop_setup(uuid) from public, anon;
grant execute on function public.workshop_setup(uuid) to authenticated;

-- Permisos nuevos, uno por acción
CREATE OR REPLACE FUNCTION public.workshop_perm_keys()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select array['workshop.create', 'workshop.assign', 'workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor',
    'workshop.price', 'workshop.remove_line', 'workshop.quote', 'workshop.progress', 'workshop.view_all', 'workshop.invoice',
    'workshop.deliver', 'workshop.deliver_unpaid', 'workshop.cancel', 'workshop.advance', 'workshop.parts_order',
    'workshop.warranty', 'workshop.appointments', 'workshop.reminders', 'workshop.reports',
    'workshop.parts_receive', 'workshop.packages', 'workshop.invoice_credit', 'workshop.pay_commission',
    'workshop.diag_fee', 'workshop.decline', 'workshop.tests'];
$function$;

CREATE OR REPLACE FUNCTION public.workshop_offered_keys(p_role text)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
    when p_role in ('supervisor', 'manager') then workshop_perm_keys()
    when p_role = 'reception' then array_remove(array_remove(workshop_perm_keys(), 'workshop.advance'), 'workshop.pay_commission')
    when p_role = 'technician' then array['workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor', 'workshop.progress',
      'workshop.view_all', 'workshop.remove_line', 'workshop.parts_order', 'workshop.tests']
    when p_role = 'cashier' then array['workshop.invoice', 'workshop.deliver', 'workshop.deliver_unpaid', 'workshop.advance', 'workshop.invoice_credit']
    when p_role = 'storekeeper' then array['workshop.parts_order', 'workshop.parts_receive']
    else '{}'::text[] end;
$function$;

CREATE OR REPLACE FUNCTION public.workshop_perm_default(p_role text, p_key text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
    when p_role in ('supervisor', 'manager') then true
    when p_role = 'reception' then p_key in ('workshop.create', 'workshop.assign', 'workshop.diagnose', 'workshop.add_parts',
      'workshop.add_labor', 'workshop.quote', 'workshop.progress', 'workshop.view_all', 'workshop.remove_line',
      'workshop.invoice', 'workshop.deliver', 'workshop.parts_order', 'workshop.warranty',
      'workshop.appointments', 'workshop.reminders', 'workshop.diag_fee', 'workshop.decline', 'workshop.tests')
    when p_role = 'technician' then p_key in ('workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor', 'workshop.progress', 'workshop.tests')
    when p_role = 'cashier' then p_key in ('workshop.invoice', 'workshop.deliver', 'workshop.advance')
    when p_role = 'storekeeper' then p_key in ('workshop.parts_order', 'workshop.parts_receive')
    else false end;
$function$;

-- Cobro de revisión: se cobra solo si el cliente no aprueba la reparación
create or replace function public.wo_set_fee(p_wo uuid, p_fee numeric)
returns void
language plpgsql security definer set search_path to 'public'
as $$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.diag_fee');
  if w.status in ('delivered', 'cancelled') or w.declined_at is not null then raise exception 'WO_CLOSED'; end if;
  if exists (select 1 from orders where id = w.order_id and status <> 'draft') then raise exception 'La orden ya fue facturada'; end if;
  if p_fee is null or p_fee < 0 then raise exception 'Monto inválido'; end if;
  update work_orders set diagnostic_fee = round(p_fee, 2), updated_at = now() where id = w.id;
end $$;
revoke all on function public.wo_set_fee(uuid, numeric) from public, anon;
grant execute on function public.wo_set_fee(uuid, numeric) to authenticated;

-- Prueba de funciones del equipo: antes de reparar (al recibir) y después (al terminar). Cada punto: ok, fail o na
create or replace function public.wo_set_tests(p_wo uuid, p_stage text, p_tests jsonb)
returns void
language plpgsql security definer set search_path to 'public'
as $$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.tests');
  if w.status in ('delivered', 'cancelled') then raise exception 'WO_CLOSED'; end if;
  if p_stage not in ('before', 'after') then raise exception 'WO_BAD_STEP'; end if;
  if p_stage = 'after' and w.status not in ('in_progress', 'done') then raise exception 'WO_BAD_STEP'; end if;
  if jsonb_typeof(coalesce(p_tests, '{}'::jsonb)) <> 'object'
     or exists (select 1 from jsonb_each(coalesce(p_tests, '{}'::jsonb)) e where e.value not in ('"ok"', '"fail"', '"na"')) then
    raise exception 'WO_TESTS';
  end if;
  update work_orders set tests = jsonb_set(coalesce(tests, '{}'::jsonb), array[p_stage], coalesce(p_tests, '{}'::jsonb)), updated_at = now()
   where id = w.id;
end $$;
revoke all on function public.wo_set_tests(uuid, text, jsonb) from public, anon;
grant execute on function public.wo_set_tests(uuid, text, jsonb) to authenticated;

-- Anular la orden (base común): estado, devolución de adelantos y venta en borrador anulada
create or replace function public._wo_cancel(w work_orders)
returns void
language plpgsql security definer set search_path to 'public'
as $$
declare p payments%rowtype; v_late boolean;
begin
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
revoke all on function public._wo_cancel(work_orders) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION public.wo_cancel(p_wo uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform _wo_cancel(_wo_for(p_wo, 'workshop.cancel'));
end $function$;

-- El cliente no aprueba la reparación: se cobra solo la revisión (si tiene) y el equipo se devuelve sin reparar.
-- Sin cobro de revisión, la orden se anula.
create or replace function public.wo_decline(p_wo uuid, p_label text)
returns void
language plpgsql security definer set search_path to 'public'
as $$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.decline');
  if w.status not in ('received', 'diagnosing', 'waiting_approval') or w.declined_at is not null then raise exception 'WO_BAD_STEP'; end if;
  if exists (select 1 from orders where id = w.order_id and status <> 'draft') then raise exception 'La orden ya fue facturada'; end if;
  if wo_advance_total(w.id) > w.diagnostic_fee + 0.004 and w.diagnostic_fee > 0 then raise exception 'WO_ADVANCE_EXCEEDS'; end if;
  update work_orders set declined_at = now(), approval_note = 'No aprobó la reparación', updated_at = now() where id = w.id;
  select * into w from work_orders where id = w.id;
  if w.diagnostic_fee > 0 then
    delete from order_items where order_id = w.order_id;
    perform _wo_insert_line(w, null, coalesce(nullif(trim(coalesce(p_label, '')), ''), 'Revisión'), 1, w.diagnostic_fee);
    perform set_work_order_status(w.id, 'done');
  else
    perform _wo_cancel(w);
  end if;
end $$;
revoke all on function public.wo_decline(uuid, text) from public, anon;
grant execute on function public.wo_decline(uuid, text) to authenticated;

-- Estados: una orden que el cliente no aprobó pasa directo a Terminado (para cobrar la revisión y devolver el equipo)
CREATE OR REPLACE FUNCTION public.set_work_order_status(p_wo uuid, p_status work_order_status)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    or (w.status = 'done' and p_status = 'in_progress' and not v_invoiced and w.declined_at is null)
    or (w.status = 'done' and p_status = 'delivered' and v_invoiced)
    or (w.declined_at is not null and w.status in ('received', 'diagnosing', 'waiting_approval') and p_status = 'done')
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
  -- Reloj: al salir de "En trabajo" se detiene; si el técnico asignado la pone en trabajo, empieza a correr el suyo
  if w.status = 'in_progress' then perform _wo_clock_stop(w.id, null); end if;
  if p_status = 'in_progress' and auth.uid() is not null and auth.uid() = w.technician_id then
    perform _wo_clock_stop(null, auth.uid());
    insert into work_order_time (org_id, branch_id, work_order_id, user_id) values (w.org_id, w.branch_id, w.id, auth.uid());
  end if;
end $function$;

-- Detalle de la orden: datos del servicio técnico (cobro de revisión, prueba de funciones, no aprobó)
CREATE OR REPLACE FUNCTION public.wo_detail(p_wo uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    -- Servicio técnico: cobro de revisión, prueba de funciones y si el cliente no aprobó la reparación
    'repair', jsonb_build_object('fee', w.diagnostic_fee, 'tests', w.tests, 'declined', w.declined_at is not null),
    'events', (select coalesce(jsonb_agg(jsonb_build_object('from', e.from_status, 'to', e.to_status, 'at', e.at,
                'by', (select full_name from profiles where id = e.actor)) order by e.at), '[]'::jsonb)
                from work_order_events e where e.work_order_id = w.id));
end $function$;

-- Enlace del cliente: también ve la prueba de funciones, el cobro de revisión y si no aprobó
CREATE OR REPLACE FUNCTION public.wo_public(p_token uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    'repair', jsonb_build_object('fee', w.diagnostic_fee, 'tests', w.tests, 'declined', w.declined_at is not null),
    'lines', (select coalesce(jsonb_agg(jsonb_build_object('kind', i.item_kind, 'description', i.description, 'qty', i.qty,
                'price', i.unit_price, 'total', i.line_total) order by i.created_at), '[]'::jsonb)
                from order_items i where i.order_id = o.id));
end $function$;

-- Demo "Servicio técnico": accesorios y repuestos para vender y usar en las reparaciones
do $$
declare d text := pg_get_functiondef('public.admin_demo_seed'::regproc);
begin
  if position('tech_repair|Funda de silicona' in d) = 0 then
    execute replace(d, E'tech_repair|Instalación de software|50|0|s\n',
      E'tech_repair|Instalación de software|50|0|s\n'
      || E'tech_repair|Funda de silicona|35|15|g\n'
      || E'tech_repair|Vidrio templado|25|8|g\n'
      || E'tech_repair|Cargador 20 W|80|45|g\n'
      || E'tech_repair|Cable USB-C|30|12|g\n'
      || E'tech_repair|Pantalla Samsung A52 (repuesto)|180|120|g\n'
      || E'tech_repair|Batería iPhone 11 (repuesto)|90|55|g\n');
  end if;
end $$;
