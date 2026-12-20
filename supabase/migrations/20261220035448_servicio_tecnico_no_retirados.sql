-- Servicio técnico, fase 2, punto 5 (aprobado por el usuario, 15 dic): equipos no retirados.
-- Solo el perfil 'devices'. Un equipo "no retirado" es una orden Terminada que el cliente aún no recoge.
--   * Cada empresa fija en el panel de permisos del administrador (set_company_unclaimed):
--       unclaimed_notice_days: cada cuántos días se vuelve a avisar al cliente (vacío = sin recordatorio)
--       unclaimed_limit_days : plazo de retiro en días desde que el equipo quedó listo (vacío = sin plazo)
--     Vienen vacíos: la empresa decide sus números.
--   * Listo desde = la última vez que la orden pasó a Terminado (work_order_events), una sola regla: _wo_ready_at.
--     Plazo de retiro = listo desde + plazo (_wo_pickup_until); sale en el detalle, el enlace del cliente y la orden impresa
--     (_wo_repair_json, que ahora usan wo_detail y wo_public en lugar de armarlo cada uno).
--   * Pestaña "No retirados" (wo_unclaimed) y aviso por WhatsApp registrado (wo_unclaimed_notice: cuántos y cuándo).
-- Permiso nuevo, una sola acción: workshop.unclaimed (ON recepción; se ofrece también al cajero).

alter table public.companies
  add column if not exists unclaimed_notice_days smallint,
  add column if not exists unclaimed_limit_days smallint;
alter table public.companies drop constraint if exists companies_unclaimed_notice_days_check;
alter table public.companies add constraint companies_unclaimed_notice_days_check check (unclaimed_notice_days between 1 and 60);
alter table public.companies drop constraint if exists companies_unclaimed_limit_days_check;
alter table public.companies add constraint companies_unclaimed_limit_days_check check (unclaimed_limit_days between 1 and 365);

alter table public.work_orders
  add column if not exists unclaimed_notices smallint not null default 0,
  add column if not exists unclaimed_notified_at timestamptz;
create index if not exists work_orders_done_idx on public.work_orders (branch_id) where status = 'done';

-- ---------- Reglas únicas ----------
-- Desde cuándo el equipo está listo para retirar
create or replace function public._wo_ready_at(w public.work_orders)
returns timestamptz language sql stable security definer set search_path = public as $$
  select coalesce((select max(e.at) from work_order_events e where e.work_order_id = w.id and e.to_status = 'done'), w.updated_at);
$$;
revoke all on function public._wo_ready_at(public.work_orders) from public, anon, authenticated;

-- Hasta qué día puede retirarlo (solo Terminado, en servicio técnico y con plazo fijado por la empresa)
create or replace function public._wo_pickup_until(w public.work_orders)
returns date language sql stable security definer set search_path = public as $$
  select case when w.status = 'done' and c.unclaimed_limit_days is not null and _workshop_profile(c.id) = 'devices'
              then (_wo_ready_at(w) at time zone b.timezone)::date + c.unclaimed_limit_days end
    from branches b join companies c on c.id = b.company_id
   where b.id = w.branch_id;
$$;
revoke all on function public._wo_pickup_until(public.work_orders) from public, anon, authenticated;

-- Lo propio del servicio técnico en la orden (detalle y enlace del cliente)
create or replace function public._wo_repair_json(w public.work_orders)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('fee', w.diagnostic_fee, 'tests', w.tests, 'declined', w.declined_at is not null,
                            'pickup_until', _wo_pickup_until(w));
$$;
revoke all on function public._wo_repair_json(public.work_orders) from public, anon, authenticated;

-- ---------- wo_detail y wo_public: igual que antes, con 'repair' de _wo_repair_json ----------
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
    -- Servicio técnico: cobro de revisión, prueba de funciones, si el cliente no aprobó y plazo de retiro
    'repair', _wo_repair_json(w),
    'events', (select coalesce(jsonb_agg(jsonb_build_object('from', e.from_status, 'to', e.to_status, 'at', e.at,
                'by', (select full_name from profiles where id = e.actor)) order by e.at), '[]'::jsonb)
                from work_order_events e where e.work_order_id = w.id));
end $function$;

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
    'repair', _wo_repair_json(w),
    'lines', (select coalesce(jsonb_agg(jsonb_build_object('kind', i.item_kind, 'description', i.description, 'qty', i.qty,
                'price', i.unit_price, 'total', i.line_total) order by i.created_at), '[]'::jsonb)
                from order_items i where i.order_id = o.id));
end $function$;

-- ---------- Permiso ----------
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
    'workshop.diag_fee', 'workshop.decline', 'workshop.tests', 'workshop.owner_change',
    'workshop.units_view', 'workshop.units_receive', 'workshop.units_setup', 'workshop.used_buy', 'workshop.unclaimed'];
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
      'workshop.appointments', 'workshop.reminders', 'workshop.diag_fee', 'workshop.decline', 'workshop.tests',
      'workshop.owner_change', 'workshop.units_view', 'workshop.unclaimed')
    when p_role = 'technician' then p_key in ('workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor', 'workshop.progress', 'workshop.tests')
    when p_role = 'cashier' then p_key in ('workshop.invoice', 'workshop.deliver', 'workshop.advance', 'workshop.units_view')
    when p_role = 'storekeeper' then p_key in ('workshop.parts_order', 'workshop.parts_receive', 'workshop.units_view', 'workshop.units_receive')
    else false end;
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
    when p_role = 'cashier' then array['workshop.invoice', 'workshop.deliver', 'workshop.deliver_unpaid', 'workshop.advance', 'workshop.invoice_credit',
      'workshop.units_view', 'workshop.used_buy', 'workshop.unclaimed']
    when p_role = 'storekeeper' then array['workshop.parts_order', 'workshop.parts_receive', 'workshop.units_view', 'workshop.units_receive']
    else '{}'::text[] end;
$function$;

-- ---------- Panel del administrador: aviso y plazo por empresa ----------
create or replace function public.company_unclaimed(p_org uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not is_org_owner(p_org) then raise exception 'Sin permiso'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.legal_name,
            'notice_days', c.unclaimed_notice_days, 'limit_days', c.unclaimed_limit_days) order by c.created_at), '[]'::jsonb)
            from companies c where c.org_id = p_org and c.deleted_at is null and _workshop_profile(c.id) = 'devices');
end $$;
revoke all on function public.company_unclaimed(uuid) from public, anon;
grant execute on function public.company_unclaimed(uuid) to authenticated;

create or replace function public.set_company_unclaimed(p_company uuid, p_notice_days integer, p_limit_days integer)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_org uuid;
begin
  select org_id into v_org from companies where id = p_company and deleted_at is null;
  if v_org is null or not is_org_owner(v_org) then raise exception 'Sin permiso'; end if;
  if _workshop_profile(p_company) <> 'devices' then raise exception 'UNITS_PROFILE'; end if;
  if p_notice_days is not null and (p_notice_days < 1 or p_notice_days > 60) then raise exception 'UNCLAIMED_NOTICE'; end if;
  if p_limit_days is not null and (p_limit_days < 1 or p_limit_days > 365) then raise exception 'UNCLAIMED_LIMIT'; end if;
  update companies set unclaimed_notice_days = p_notice_days, unclaimed_limit_days = p_limit_days, updated_at = now() where id = p_company;
  return company_unclaimed(v_org);
end $$;
revoke all on function public.set_company_unclaimed(uuid, integer, integer) from public, anon;
grant execute on function public.set_company_unclaimed(uuid, integer, integer) to authenticated;

-- ---------- Pestaña No retirados ----------
create or replace function public.wo_unclaimed(p_branch uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare b branches%rowtype; c companies%rowtype; v_now timestamptz := now();
begin
  b := _units_branch(p_branch, 'workshop.unclaimed');
  select * into c from companies where id = b.company_id;
  return jsonb_build_object(
    'notice_days', c.unclaimed_notice_days, 'limit_days', c.unclaimed_limit_days,
    'list', (select coalesce(jsonb_agg(x.j order by x.overdue desc, x.ready_at), '[]'::jsonb) from (
      select r.ready_at, coalesce(r.until < branch_today(b.id), false) as overdue, jsonb_build_object(
          'id', w.id, 'no', upper(left(w.id::text, 8)), 'token', w.public_token,
          'customer', cu.name, 'phone', cu.phone,
          'asset', (select trim(concat_ws(' ', a.brand, a.model)) from assets a where a.id = w.asset_id),
          'identifier', (select a.identifier from assets a where a.id = w.asset_id),
          'ready_at', r.ready_at, 'days', (branch_today(b.id) - (r.ready_at at time zone b.timezone)::date),
          'until', r.until, 'overdue', coalesce(r.until < branch_today(b.id), false),
          -- Toca volver a avisar: nunca se avisó, o pasaron los días que fijó la empresa desde el último aviso
          'notice_due', w.unclaimed_notified_at is null
                        or (c.unclaimed_notice_days is not null and w.unclaimed_notified_at <= v_now - make_interval(days => c.unclaimed_notice_days)),
          'notices', w.unclaimed_notices, 'notified_at', w.unclaimed_notified_at,
          'currency', o.currency, 'invoiced', o.status = 'confirmed',
          'total', case when o.status = 'confirmed' then o.total_amount
                        else coalesce((select sum(line_total) from order_items where order_id = o.id), 0) end,
          'due', case when o.status = 'confirmed'
                      then greatest(o.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0), 0) end) j
        from work_orders w
        join orders o on o.id = w.order_id
        join customers cu on cu.id = o.customer_id
        cross join lateral (select _wo_ready_at(w) as ready_at, _wo_pickup_until(w) as until) r
       where w.branch_id = b.id and w.status = 'done' and wo_visible(w)) x));
end $$;
revoke all on function public.wo_unclaimed(uuid) from public, anon;
grant execute on function public.wo_unclaimed(uuid) to authenticated;

-- Aviso al cliente por WhatsApp: queda anotado cuántas veces y cuándo
create or replace function public.wo_unclaimed_notice(p_wo uuid)
returns void language plpgsql security definer set search_path = public as $$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.unclaimed');
  if _workshop_profile((select company_id from branches where id = w.branch_id)) <> 'devices' then raise exception 'UNITS_PROFILE'; end if;
  if w.status <> 'done' then raise exception 'WO_BAD_STEP'; end if;
  update work_orders set unclaimed_notices = least(unclaimed_notices + 1, 999), unclaimed_notified_at = now() where id = w.id;
end $$;
revoke all on function public.wo_unclaimed_notice(uuid) from public, anon;
grant execute on function public.wo_unclaimed_notice(uuid) to authenticated;
