
-- 7. Citas: agendar, mover, cancelar, llegada, no vino y cobro
create or replace function public.cl_book(p_branch uuid, p_customer uuid, p_name text, p_phone text, p_product uuid, p_staff uuid, p_room uuid,
  p_starts timestamptz, p_note text, p_waitlist uuid default null)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; s cl_services%rowtype; v_cust uuid; v_id uuid; v_to timestamptz; v_room uuid := p_room; v_err text; v_price numeric;
begin
  b := _cl_need(p_branch, 'clinic.book');
  if p_starts is null or p_starts < now() - interval '1 hour' or p_starts > now() + interval '366 days' then raise exception 'CL_START'; end if;
  select * into s from cl_services where product_id = p_product and company_id = b.company_id and deleted_at is null;
  if not found then raise exception 'CL_SERVICE_NOT_FOUND'; end if;
  if p_staff is null or not _cl_staff_ok(b.id, p_staff) then raise exception 'CL_STAFF'; end if;
  if not _cl_all(b.id) and p_staff <> auth.uid() then raise exception 'CL_NOT_YOURS'; end if;
  if exists (select 1 from cl_service_staff ss where ss.product_id = s.product_id and ss.branch_id = b.id)
     and not exists (select 1 from cl_service_staff ss where ss.product_id = s.product_id and ss.branch_id = b.id and ss.user_id = p_staff) then
    raise exception 'CL_STAFF_SERVICE';
  end if;
  v_to := p_starts + make_interval(mins => s.duration_min);
  perform pg_advisory_xact_lock(hashtext('clinic:' || b.id::text));
  -- Primero el profesional (horario, ausencia, otra cita); después el consultorio
  v_err := _cl_slot_problem(b.id, p_staff, null, p_starts, v_to, null);
  if v_err is not null then raise exception '%', v_err; end if;
  if s.room_kind is not null then
    if v_room is null then
      v_room := _cl_free_room(b.id, s.room_kind, p_starts, v_to, null);
      if v_room is null then raise exception 'CL_NO_ROOM'; end if;
    elsif not exists (select 1 from cl_rooms r where r.id = v_room and r.branch_id = b.id and r.deleted_at is null
                        and lower(trim(r.kind)) = lower(trim(s.room_kind))) then
      raise exception 'CL_ROOM_KIND';
    end if;
  elsif v_room is not null and not exists (select 1 from cl_rooms r where r.id = v_room and r.branch_id = b.id and r.deleted_at is null) then
    raise exception 'CL_ROOM_NOT_FOUND';
  end if;
  v_err := _cl_slot_problem(b.id, p_staff, v_room, p_starts, v_to, null);
  if v_err is not null then raise exception '%', v_err; end if;
  v_cust := _cl_customer(b, p_customer, p_name, p_phone);
  select unit_price into v_price from products where id = s.product_id;
  insert into cl_appointments (branch_id, customer_id, product_id, staff_id, room_id, starts_at, ends_at, price, note)
  values (b.id, v_cust, s.product_id, p_staff, v_room, p_starts, v_to, v_price, nullif(left(trim(coalesce(p_note, '')), 300), ''))
  returning id into v_id;
  if p_waitlist is not null then
    update cl_waitlist set status = 'booked', appointment_id = v_id, updated_at = now()
     where id = p_waitlist and branch_id = b.id and status = 'waiting' and customer_id = v_cust;
    if not found then raise exception 'CL_WAITLIST_NOT_FOUND'; end if;
  end if;
  return v_id;
end $function$;
revoke all on function public.cl_book(uuid, uuid, text, text, uuid, uuid, uuid, timestamptz, text, uuid) from public, anon;
grant execute on function public.cl_book(uuid, uuid, text, text, uuid, uuid, uuid, timestamptz, text, uuid) to authenticated;

-- Mover una cita a otra hora (conserva su profesional; el consultorio se vuelve a buscar si el de antes está ocupado)
create or replace function public.cl_move(p_appointment uuid, p_starts timestamptz)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare a cl_appointments%rowtype; s cl_services%rowtype; v_to timestamptz; v_room uuid; v_err text;
begin
  a := _cl_appointment(p_appointment, 'clinic.book');
  if a.status <> 'booked' then raise exception 'CL_NOT_BOOKED'; end if;
  if p_starts is null or p_starts < now() - interval '1 hour' or p_starts > now() + interval '366 days' then raise exception 'CL_START'; end if;
  select * into s from cl_services where product_id = a.product_id;
  perform pg_advisory_xact_lock(hashtext('clinic:' || a.branch_id::text));
  v_to := p_starts + (a.ends_at - a.starts_at);
  v_room := a.room_id;
  if v_room is not null and _cl_slot_problem(a.branch_id, a.staff_id, v_room, p_starts, v_to, a.id) = 'CL_ROOM_BUSY' and s.room_kind is not null then
    v_room := coalesce(_cl_free_room(a.branch_id, s.room_kind, p_starts, v_to, a.id), v_room);
  end if;
  v_err := _cl_slot_problem(a.branch_id, a.staff_id, v_room, p_starts, v_to, a.id);
  if v_err is not null then raise exception '%', v_err; end if;
  update cl_appointments set starts_at = p_starts, ends_at = v_to, room_id = v_room where id = a.id;
end $function$;
revoke all on function public.cl_move(uuid, timestamptz) from public, anon;
grant execute on function public.cl_move(uuid, timestamptz) to authenticated;

create or replace function public.cl_cancel(p_appointment uuid, p_reason text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare a cl_appointments%rowtype;
begin
  a := _cl_appointment(p_appointment, 'clinic.cancel');
  if a.status not in ('booked', 'arrived') then raise exception 'CL_NOT_BOOKED'; end if;
  update cl_appointments set status = 'cancelled', cancelled_at = now(), cancelled_by = auth.uid(),
         cancel_reason = nullif(left(trim(coalesce(p_reason, '')), 200), '')
   where id = a.id;
end $function$;
revoke all on function public.cl_cancel(uuid, text) from public, anon;
grant execute on function public.cl_cancel(uuid, text) to authenticated;

create or replace function public.cl_arrive(p_appointment uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare a cl_appointments%rowtype;
begin
  a := _cl_appointment(p_appointment, 'clinic.checkin');
  if a.status <> 'booked' then raise exception 'CL_NOT_BOOKED'; end if;
  if (a.starts_at at time zone _cl_tz(a.branch_id))::date <> branch_today(a.branch_id) then raise exception 'CL_NOT_TODAY'; end if;
  update cl_appointments set status = 'arrived', arrived_at = now() where id = a.id;
end $function$;
revoke all on function public.cl_arrive(uuid) from public, anon;
grant execute on function public.cl_arrive(uuid) to authenticated;

-- No vino: la cita ya empezó y el paciente no llegó
create or replace function public.cl_no_show(p_appointment uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare a cl_appointments%rowtype;
begin
  a := _cl_appointment(p_appointment, 'clinic.no_show');
  if a.status <> 'booked' then raise exception 'CL_NOT_BOOKED'; end if;
  if a.starts_at > now() then raise exception 'CL_NOT_STARTED'; end if;
  update cl_appointments set status = 'no_show' where id = a.id;
end $function$;
revoke all on function public.cl_no_show(uuid) from public, anon;
grant execute on function public.cl_no_show(uuid) to authenticated;

-- Convenio del paciente con su número de afiliado (opcional)
create or replace function public.cl_patient_plan_save(p_branch uuid, p_customer uuid, p_plan uuid, p_member_no text, p_valid_until date)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _cl_need(p_branch, 'clinic.plans');
  if not _cl_patient_ok(b, p_customer) then raise exception 'Cliente inexistente'; end if;
  if not exists (select 1 from cl_plans where id = p_plan and company_id = b.company_id and deleted_at is null) then raise exception 'CL_PLAN_NOT_FOUND'; end if;
  insert into cl_patient_plans (customer_id, plan_id, org_id, member_no, valid_until)
  values (p_customer, p_plan, b.org_id, nullif(left(trim(coalesce(p_member_no, '')), 40), ''), p_valid_until)
  on conflict (customer_id, plan_id) do update set member_no = excluded.member_no, valid_until = excluded.valid_until;
end $function$;
revoke all on function public.cl_patient_plan_save(uuid, uuid, uuid, text, date) from public, anon;
grant execute on function public.cl_patient_plan_save(uuid, uuid, uuid, text, date) to authenticated;

create or replace function public.cl_patient_plan_remove(p_branch uuid, p_customer uuid, p_plan uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _cl_need(p_branch, 'clinic.plans');
  delete from cl_patient_plans pp using cl_plans p
   where pp.customer_id = p_customer and pp.plan_id = p_plan and p.id = pp.plan_id and p.company_id = b.company_id;
end $function$;
revoke all on function public.cl_patient_plan_remove(uuid, uuid, uuid) from public, anon;
grant execute on function public.cl_patient_plan_remove(uuid, uuid, uuid) to authenticated;

-- Cobrar la consulta: arma la cuenta con el servicio (o la sesión del paquete), lo que cubre el convenio y los productos
-- vendidos. Lo del seguro queda pendiente de cobro al seguro. La cuenta se cobra ahí mismo (cl_pay) o en la caja.
--   p_products: [{product_id, qty}]
create or replace function public.cl_checkout(p_appointment uuid, p_price numeric, p_package uuid, p_plan uuid, p_products jsonb)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare a cl_appointments%rowtype; b branches%rowtype; v_today date; v_price numeric; v_name text; v_tax numeric; cp cl_client_packages%rowtype;
        pl cl_plans%rowtype; pp cl_patient_plans%rowtype; v_pct numeric; v_covered numeric := 0; v_lines jsonb := '[]'::jsonb; v_line jsonb;
        x jsonb; pr products%rowtype; v_qty numeric; v_total numeric; v_order uuid;
begin
  a := _cl_appointment(p_appointment, 'clinic.checkout');
  if a.status not in ('booked', 'arrived') then raise exception 'CL_NOT_BOOKED'; end if;
  select * into b from branches where id = a.branch_id;
  v_today := branch_today(b.id);
  if (a.starts_at at time zone _cl_tz(b.id))::date > v_today then raise exception 'CL_NOT_TODAY'; end if;
  if p_products is not null and (jsonb_typeof(p_products) <> 'array' or jsonb_array_length(p_products) > 50) then raise exception 'err.invalidData'; end if;
  if p_package is not null and p_plan is not null then raise exception 'CL_PACKAGE_AND_PLAN'; end if;
  select name, tax_rate into v_name, v_tax from products where id = a.product_id;
  v_price := round(coalesce(p_price, a.price), 2);
  if v_price < 0 then raise exception 'Precio inválido'; end if;
  if v_price <> a.price and not has_perm('clinic.price', b.id) then raise exception 'PERM_DENIED'; end if;

  if p_package is not null then
    -- Sesión de un paquete ya pagado
    select * into cp from cl_client_packages where id = p_package for update;
    if not found or cp.customer_id <> a.customer_id or cp.product_id <> a.product_id or cp.company_id <> a.company_id then raise exception 'CL_PACKAGE'; end if;
    if cp.sessions_left <= 0 or cp.expires_on < v_today then raise exception 'CL_PACKAGE_USED'; end if;
    if _cl_balance(cp.order_id) > 0.004 then raise exception 'CL_PACKAGE_UNPAID'; end if;
    update cl_client_packages set sessions_left = sessions_left - 1 where id = cp.id;
    v_lines := v_lines || jsonb_build_object('product', a.product_id, 'desc', left(v_name, 80) || ' · paquete', 'qty', 1, 'price', 0, 'tax', v_tax, 'kind', 'service');
  elsif p_plan is not null then
    -- Convenio: el seguro cubre su porcentaje; el paciente paga el resto
    if not has_perm('clinic.plans', b.id) then raise exception 'PERM_DENIED'; end if;
    select * into pl from cl_plans where id = p_plan and company_id = a.company_id;
    if not found then raise exception 'CL_PLAN_NOT_FOUND'; end if;
    select * into pp from cl_patient_plans where customer_id = a.customer_id and plan_id = pl.id;
    if not found or (pp.valid_until is not null and pp.valid_until < v_today) then raise exception 'CL_PLAN_PATIENT'; end if;
    v_pct := (select covered_pct from cl_plan_prices where plan_id = pl.id and product_id = a.product_id);
    if v_pct is null then raise exception 'CL_PLAN_SERVICE'; end if;
    v_covered := round(v_price * v_pct / 100, 2);
    v_lines := v_lines || jsonb_build_object('product', a.product_id, 'desc', left(v_name, 80) || ' · ' || left(pl.name, 40), 'qty', 1,
                                             'price', v_price - v_covered, 'tax', v_tax, 'kind', 'service');
  else
    v_lines := v_lines || jsonb_build_object('product', a.product_id, 'desc', left(v_name, 80), 'qty', 1, 'price', v_price, 'tax', v_tax, 'kind', 'service');
  end if;

  -- Productos vendidos en la consulta
  for x in select * from jsonb_array_elements(coalesce(p_products, '[]'::jsonb)) loop
    select * into pr from products where id = (x->>'product_id')::uuid and company_id = b.company_id and is_active and is_sellable
       and deleted_at is null and product_type in ('good', 'combo');
    if not found then raise exception 'Producto no disponible'; end if;
    v_qty := (x->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 or v_qty > 1000 then raise exception 'Cantidad inválida'; end if;
    v_lines := v_lines || jsonb_build_object('product', pr.id, 'desc', left(pr.name, 80), 'qty', v_qty, 'price', pr.unit_price, 'tax', pr.tax_rate, 'kind', 'product');
  end loop;

  v_total := (select coalesce(sum(round((l->>'qty')::numeric * (l->>'price')::numeric, 2)), 0) from jsonb_array_elements(v_lines) l);
  if v_total > 0 then
    insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, notes)
    values (b.id, a.customer_id, auth.uid(), 'cash', (select base_currency from companies where id = b.company_id), 'counter',
            'Consulta · ' || to_char(a.starts_at at time zone _cl_tz(b.id), 'DD/MM/YYYY HH24:MI'))
    returning id into v_order;
    for v_line in select * from jsonb_array_elements(v_lines) loop
      insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate, item_kind, technician_id)
      values (b.org_id, v_order, (v_line->>'product')::uuid, v_line->>'desc', (v_line->>'qty')::numeric, (v_line->>'price')::numeric,
              coalesce((v_line->>'tax')::numeric, 0), v_line->>'kind', case when v_line->>'kind' = 'service' then a.staff_id end);
    end loop;
    update orders set status = 'confirmed' where id = v_order;
  end if;
  if v_covered > 0 then
    insert into cl_claims (branch_id, appointment_id, plan_id, customer_id, member_no, amount)
    values (b.id, a.id, pl.id, a.customer_id, pp.member_no, v_covered);
  end if;
  update cl_appointments set status = 'done', done_at = now(), order_id = v_order, price = v_price, client_package_id = cp.id,
         plan_id = pl.id, covered = v_covered, arrived_at = coalesce(arrived_at, now())
   where id = a.id;
  return jsonb_build_object('order_id', v_order, 'total', v_total, 'covered', v_covered,
                            'balance', case when v_order is not null then _cl_balance(v_order) else 0 end);
end $function$;
revoke all on function public.cl_checkout(uuid, numeric, uuid, uuid, jsonb) from public, anon;
grant execute on function public.cl_checkout(uuid, numeric, uuid, uuid, jsonb) to authenticated;

-- Cobrar en la caja propia, desde la agenda, una cuenta de salud: la de una consulta (permiso "Cobrar la consulta") o la de
-- un paquete (permiso "Vender paquetes"). Lo que no se cobre aquí queda para cobrar en la caja.
create or replace function public.cl_pay(p_order uuid, p_method payment_method, p_amount numeric, p_uuid uuid)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare o orders%rowtype; v_branch uuid; v_perm text; sh register_shifts%rowtype; v_pay uuid;
begin
  if p_uuid is not null then
    select id into v_pay from payments where offline_uuid = p_uuid;
    if v_pay is not null then return v_pay; end if;
  end if;
  select * into o from orders where id = p_order for update;
  if not found or o.status <> 'confirmed' then raise exception 'CL_NOT_FOUND'; end if;
  select branch_id, 'clinic.checkout' into v_branch, v_perm from cl_appointments where order_id = o.id;
  if v_branch is null then select branch_id, 'clinic.packages' into v_branch, v_perm from cl_client_packages where order_id = o.id; end if;
  if v_branch is null then raise exception 'CL_NOT_FOUND'; end if;
  perform _cl_need(v_branch, v_perm);
  if p_amount is null or p_amount <= 0 then raise exception 'Monto inválido'; end if;
  if round(p_amount, 2) > _cl_balance(o.id) + 0.004 then raise exception 'El monto excede la deuda pendiente'; end if;
  sh := my_open_shift();
  if sh.id is null or sh.branch_id <> v_branch then raise exception 'Necesita un turno de caja abierto propio en esta sucursal'; end if;
  insert into payments (branch_id, customer_id, origin_type, shift_id, collected_by, method, amount, currency, custody_status, offline_uuid, collected_at)
  values (v_branch, o.customer_id, 'pos_counter', sh.id, auth.uid(), p_method, round(p_amount, 2), o.currency,
          (case when p_method <> 'cash' then 'direct_to_account' else 'in_register' end)::custody_status, p_uuid, now())
  returning id into v_pay;
  if _cl_allocate(o.id, v_pay, round(p_amount, 2)) > 0.004 then raise exception 'El monto excede la deuda pendiente'; end if;
  return v_pay;
end $function$;
revoke all on function public.cl_pay(uuid, payment_method, numeric, uuid) from public, anon;
grant execute on function public.cl_pay(uuid, payment_method, numeric, uuid) to authenticated;

-- Vender un paquete: queda una cuenta al contado para la caja; las sesiones se usan al cobrar cada consulta, ya pagado
create or replace function public.cl_package_sell(p_package uuid, p_customer uuid, p_name text, p_phone text)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare p cl_packages%rowtype; b branches%rowtype; v_cust uuid; v_order uuid; v_id uuid;
begin
  select * into p from cl_packages where id = p_package and deleted_at is null;
  if not found then raise exception 'CL_PACKAGE_NOT_FOUND'; end if;
  b := _cl_need(p.branch_id, 'clinic.packages');
  v_cust := _cl_customer(b, p_customer, p_name, p_phone);
  v_order := _cl_order(b, v_cust, 'Paquete · ' || p.name, p.price);
  insert into cl_client_packages (branch_id, customer_id, package_id, product_id, sessions_total, sessions_left, unit_value, expires_on, order_id)
  values (b.id, v_cust, p.id, p.product_id, p.sessions, p.sessions, round(p.price / p.sessions, 2), branch_today(b.id) + p.valid_days, v_order)
  returning id into v_id;
  return jsonb_build_object('id', v_id, 'order_id', v_order);
end $function$;
revoke all on function public.cl_package_sell(uuid, uuid, text, text) from public, anon;
grant execute on function public.cl_package_sell(uuid, uuid, text, text) to authenticated;

-- Lo que cubre el seguro: se registra cuando el seguro lo paga o lo rechaza (el cobro entra por banco, fuera de la caja)
create or replace function public.cl_claim_settle(p_claim uuid, p_status text, p_reference text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare c cl_claims%rowtype;
begin
  select * into c from cl_claims where id = p_claim for update;
  if not found then raise exception 'CL_NOT_FOUND'; end if;
  perform _cl_need(c.branch_id, 'clinic.claims');
  if c.status <> 'pending' then raise exception 'CL_CLAIM_SETTLED'; end if;
  if p_status not in ('paid', 'rejected') then raise exception 'err.invalidData'; end if;
  update cl_claims set status = p_status, reference = nullif(left(trim(coalesce(p_reference, '')), 80), ''), settled_at = now(), settled_by = auth.uid()
   where id = c.id;
end $function$;
revoke all on function public.cl_claim_settle(uuid, text, text) from public, anon;
grant execute on function public.cl_claim_settle(uuid, text, text) to authenticated;

-- 8. Datos clínicos del paciente, historia clínica, correcciones, recetas y documentos, archivos y escalas
create or replace function public.cl_patient_save(p_branch uuid, p_customer uuid, p_birth date, p_sex text, p_allergies text, p_alerts text,
  p_background text, p_emergency text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _cl_need(p_branch, 'clinic.patient_info');
  if not _cl_patient_ok(b, p_customer) then raise exception 'Cliente inexistente'; end if;
  if p_sex is not null and p_sex not in ('f', 'm', 'x') then raise exception 'err.invalidData'; end if;
  if p_birth is not null and (p_birth > branch_today(b.id) or p_birth < date '1900-01-01') then raise exception 'CL_BIRTH'; end if;
  insert into cl_patients (customer_id, branch_id, birth_date, sex, allergies, alerts, background, emergency_contact, updated_by, updated_at)
  values (p_customer, b.id, p_birth, p_sex, nullif(left(trim(coalesce(p_allergies, '')), 300), ''), nullif(left(trim(coalesce(p_alerts, '')), 300), ''),
          nullif(left(trim(coalesce(p_background, '')), 2000), ''), nullif(left(trim(coalesce(p_emergency, '')), 120), ''), auth.uid(), now())
  on conflict (customer_id) do update set branch_id = excluded.branch_id, birth_date = excluded.birth_date, sex = excluded.sex,
         allergies = excluded.allergies, alerts = excluded.alerts, background = excluded.background,
         emergency_contact = excluded.emergency_contact, updated_by = auth.uid(), updated_at = now();
end $function$;
revoke all on function public.cl_patient_save(uuid, uuid, date, text, text, text, text, text) from public, anon;
grant execute on function public.cl_patient_save(uuid, uuid, date, text, text, text, text, text) to authenticated;

-- Signos vitales que se guardan: los demás se descartan
create or replace function public._cl_vitals(p jsonb)
 returns jsonb
 language plpgsql
 immutable
 set search_path to 'public'
as $function$
declare k text; v numeric; r jsonb := '{}'::jsonb;
begin
  if p is null or jsonb_typeof(p) <> 'object' then return r; end if;
  foreach k in array array['bp_sys', 'bp_dia', 'pulse', 'resp', 'temp', 'spo2', 'weight', 'height', 'glucose'] loop
    continue when nullif(p->>k, '') is null;
    begin v := (p->>k)::numeric; exception when others then raise exception 'CL_VITALS'; end;
    if v < 0 or v > 1000 then raise exception 'CL_VITALS'; end if;
    r := r || jsonb_build_object(k, v);
  end loop;
  return r;
end $function$;
revoke all on function public._cl_vitals(jsonb) from public, anon, authenticated;

-- Nota de historia clínica (borrador). Se escribe sobre la plantilla del servicio de la cita o la que se elija; guarda una
-- copia de los campos para que cambiar la plantilla después no cambie lo ya escrito.
create or replace function public.cl_note_save(p_id uuid, p_branch uuid, p_customer uuid, p_appointment uuid, p_template uuid, p_reason text,
  p_vitals jsonb, p_data jsonb, p_diagnosis text, p_plan text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; n cl_notes%rowtype; t cl_templates%rowtype; a cl_appointments%rowtype; v_id uuid := p_id; v_fields jsonb;
        v_data jsonb := '{}'::jsonb; f jsonb;
begin
  b := _cl_need(p_branch, 'clinic.records');
  if not _cl_patient_ok(b, p_customer) then raise exception 'Cliente inexistente'; end if;
  if p_data is not null and jsonb_typeof(p_data) <> 'object' then raise exception 'err.invalidData'; end if;
  if v_id is not null then
    select * into n from cl_notes where id = v_id and company_id = b.company_id for update;
    if not found then raise exception 'CL_NOTE_NOT_FOUND'; end if;
    if n.staff_id <> auth.uid() then raise exception 'CL_NOT_YOURS'; end if;
    if n.status = 'closed' then raise exception 'CL_NOTE_CLOSED'; end if;
    v_fields := n.fields;
  else
    if p_appointment is not null then
      select * into a from cl_appointments where id = p_appointment and customer_id = p_customer and company_id = b.company_id;
      if not found then raise exception 'CL_NOT_FOUND'; end if;
      if a.staff_id <> auth.uid() and not has_perm('clinic.records_all', b.id) then raise exception 'CL_NOT_YOURS'; end if;
      if exists (select 1 from cl_notes where appointment_id = a.id) then raise exception 'CL_NOTE_EXISTS'; end if;
    elsif not _cl_record_access(b.id, p_customer) then
      raise exception 'CL_NOT_YOURS';
    end if;
    select * into t from cl_templates where company_id = b.company_id and deleted_at is null
       and id = coalesce(p_template, (select template_id from cl_services where product_id = a.product_id));
    v_fields := coalesce(t.fields, '[]'::jsonb);
  end if;
  -- Solo los campos de la plantilla
  for f in select * from jsonb_array_elements(v_fields) loop
    continue when p_data is null or not (p_data ? (f->>'key')) or jsonb_typeof(p_data->(f->>'key')) = 'null';
    if f->>'type' = 'check' then
      v_data := v_data || jsonb_build_object(f->>'key', coalesce((p_data->>(f->>'key'))::boolean, false));
    elsif f->>'type' = 'number' then
      begin v_data := v_data || jsonb_build_object(f->>'key', (p_data->>(f->>'key'))::numeric);
      exception when others then raise exception 'CL_FIELD:%', f->>'label'; end;
    elsif f->>'type' = 'date' then
      begin v_data := v_data || jsonb_build_object(f->>'key', (p_data->>(f->>'key'))::date);
      exception when others then raise exception 'CL_FIELD:%', f->>'label'; end;
    elsif f->>'type' = 'select' then
      if not (f->'options' ? (p_data->>(f->>'key'))) then raise exception 'CL_FIELD:%', f->>'label'; end if;
      v_data := v_data || jsonb_build_object(f->>'key', p_data->>(f->>'key'));
    else
      v_data := v_data || jsonb_build_object(f->>'key', left(p_data->>(f->>'key'), case when f->>'type' = 'long' then 4000 else 300 end));
    end if;
  end loop;
  if v_id is null then
    insert into cl_notes (branch_id, customer_id, appointment_id, staff_id, template_id, template_name, fields, data, vitals, reason, diagnosis, plan)
    values (b.id, p_customer, a.id, auth.uid(), t.id, t.name, v_fields, v_data, _cl_vitals(p_vitals),
            nullif(left(trim(coalesce(p_reason, '')), 500), ''), nullif(left(trim(coalesce(p_diagnosis, '')), 1000), ''),
            nullif(left(trim(coalesce(p_plan, '')), 2000), ''))
    returning id into v_id;
  else
    update cl_notes set data = v_data, vitals = _cl_vitals(p_vitals), reason = nullif(left(trim(coalesce(p_reason, '')), 500), ''),
           diagnosis = nullif(left(trim(coalesce(p_diagnosis, '')), 1000), ''), plan = nullif(left(trim(coalesce(p_plan, '')), 2000), ''),
           updated_at = now()
     where id = v_id;
  end if;
  return v_id;
end $function$;
revoke all on function public.cl_note_save(uuid, uuid, uuid, uuid, uuid, text, jsonb, jsonb, text, text) from public, anon;
grant execute on function public.cl_note_save(uuid, uuid, uuid, uuid, uuid, text, jsonb, jsonb, text, text) to authenticated;

-- Cerrar la nota: desde aquí no se edita, solo se le agregan correcciones
create or replace function public.cl_note_close(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare n cl_notes%rowtype; f jsonb;
begin
  select * into n from cl_notes where id = p_id for update;
  if not found then raise exception 'CL_NOTE_NOT_FOUND'; end if;
  perform _cl_need(n.branch_id, 'clinic.records');
  if n.staff_id <> auth.uid() then raise exception 'CL_NOT_YOURS'; end if;
  if n.status = 'closed' then raise exception 'CL_NOTE_CLOSED'; end if;
  for f in select * from jsonb_array_elements(n.fields) loop
    if coalesce((f->>'required')::boolean, false) and coalesce(n.data->>(f->>'key'), '') = '' then raise exception 'CL_FIELD_REQUIRED:%', f->>'label'; end if;
  end loop;
  if coalesce(n.reason, '') = '' and coalesce(n.diagnosis, '') = '' and n.data = '{}'::jsonb then raise exception 'CL_NOTE_EMPTY'; end if;
  update cl_notes set status = 'closed', closed_at = now(), updated_at = now() where id = n.id;
end $function$;
revoke all on function public.cl_note_close(uuid) from public, anon;
grant execute on function public.cl_note_close(uuid) to authenticated;

create or replace function public.cl_note_remove(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare n cl_notes%rowtype;
begin
  select * into n from cl_notes where id = p_id for update;
  if not found then raise exception 'CL_NOTE_NOT_FOUND'; end if;
  perform _cl_need(n.branch_id, 'clinic.records');
  if n.staff_id <> auth.uid() then raise exception 'CL_NOT_YOURS'; end if;
  if n.status = 'closed' then raise exception 'CL_NOTE_CLOSED'; end if;   -- lo cerrado es parte de la historia: no se borra
  delete from cl_notes where id = n.id;
end $function$;
revoke all on function public.cl_note_remove(uuid) from public, anon;
grant execute on function public.cl_note_remove(uuid) to authenticated;

create or replace function public.cl_amend_add(p_note uuid, p_text text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare n cl_notes%rowtype; v_id uuid;
begin
  select * into n from cl_notes where id = p_note;
  if not found then raise exception 'CL_NOTE_NOT_FOUND'; end if;
  perform _cl_need(n.branch_id, 'clinic.amend');
  if n.status <> 'closed' then raise exception 'CL_NOTE_OPEN'; end if;
  if n.staff_id <> auth.uid() and not _cl_record_access(n.branch_id, n.customer_id) then raise exception 'CL_NOT_YOURS'; end if;
  if coalesce(trim(p_text), '') = '' then raise exception 'CL_AMEND_TEXT'; end if;
  insert into cl_amendments (branch_id, note_id, staff_id, text) values (n.branch_id, n.id, auth.uid(), left(trim(p_text), 2000))
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.cl_amend_add(uuid, text) from public, anon;
grant execute on function public.cl_amend_add(uuid, text) to authenticated;

-- El permiso de cada tipo de documento
create or replace function public._cl_doc_perm(p_kind text)
 returns text
 language sql
 immutable
 set search_path to 'public'
as $function$
  select case p_kind when 'prescription' then 'clinic.prescriptions' when 'exam_order' then 'clinic.exam_orders'
                     when 'report' then 'clinic.medical_reports' when 'certificate' then 'clinic.medical_reports' end;
$function$;
revoke all on function public._cl_doc_perm(text) from public, anon, authenticated;

-- Receta, orden de exámenes, informe o certificado. Receta: [{drug, dose, frequency, duration, note}]; orden: [{exam, note}]
create or replace function public.cl_document_add(p_branch uuid, p_customer uuid, p_appointment uuid, p_kind text, p_items jsonb, p_body text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_items jsonb := '[]'::jsonb; x jsonb; v_id uuid; v_body text := nullif(left(trim(coalesce(p_body, '')), 6000), '');
begin
  if _cl_doc_perm(p_kind) is null then raise exception 'err.invalidData'; end if;
  b := _cl_need(p_branch, _cl_doc_perm(p_kind));
  if not _cl_patient_ok(b, p_customer) then raise exception 'Cliente inexistente'; end if;
  if p_appointment is not null and not exists (select 1 from cl_appointments where id = p_appointment and customer_id = p_customer and company_id = b.company_id) then
    raise exception 'CL_NOT_FOUND';
  end if;
  if not (_cl_record_access(b.id, p_customer)
          or exists (select 1 from cl_appointments where id = p_appointment and staff_id = auth.uid())) then
    raise exception 'CL_NOT_YOURS';
  end if;
  if p_items is not null and (jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) > 30) then raise exception 'err.invalidData'; end if;
  for x in select * from jsonb_array_elements(coalesce(p_items, '[]'::jsonb)) loop
    if p_kind = 'prescription' then
      continue when coalesce(trim(x->>'drug'), '') = '';
      v_items := v_items || jsonb_build_object('drug', left(trim(x->>'drug'), 120), 'dose', nullif(left(trim(coalesce(x->>'dose', '')), 60), ''),
                                               'frequency', nullif(left(trim(coalesce(x->>'frequency', '')), 60), ''),
                                               'duration', nullif(left(trim(coalesce(x->>'duration', '')), 60), ''),
                                               'note', nullif(left(trim(coalesce(x->>'note', '')), 200), ''));
    elsif p_kind = 'exam_order' then
      continue when coalesce(trim(x->>'exam'), '') = '';
      v_items := v_items || jsonb_build_object('exam', left(trim(x->>'exam'), 120), 'note', nullif(left(trim(coalesce(x->>'note', '')), 200), ''));
    end if;
  end loop;
  if p_kind in ('prescription', 'exam_order') and jsonb_array_length(v_items) = 0 then raise exception 'CL_DOC_EMPTY'; end if;
  if p_kind in ('report', 'certificate') and v_body is null then raise exception 'CL_DOC_EMPTY'; end if;
  insert into cl_documents (branch_id, customer_id, appointment_id, staff_id, kind, items, body)
  values (b.id, p_customer, p_appointment, auth.uid(), p_kind, v_items, v_body)
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.cl_document_add(uuid, uuid, uuid, text, jsonb, text) from public, anon;
grant execute on function public.cl_document_add(uuid, uuid, uuid, text, jsonb, text) to authenticated;

-- Anular: solo quien la hizo y el mismo día (lo anulado sigue en la historia, marcado)
create or replace function public.cl_document_void(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare d cl_documents%rowtype;
begin
  select * into d from cl_documents where id = p_id for update;
  if not found then raise exception 'CL_NOT_FOUND'; end if;
  perform _cl_need(d.branch_id, _cl_doc_perm(d.kind));
  if d.staff_id <> auth.uid() then raise exception 'CL_NOT_YOURS'; end if;
  if d.voided_at is not null then raise exception 'CL_DOC_VOIDED'; end if;
  if (d.created_at at time zone _cl_tz(d.branch_id))::date <> branch_today(d.branch_id) then raise exception 'CL_DOC_LOCKED'; end if;
  update cl_documents set voided_at = now() where id = d.id;
end $function$;
revoke all on function public.cl_document_void(uuid) from public, anon;
grant execute on function public.cl_document_void(uuid) to authenticated;

-- Lo que se imprime: el documento con los datos del profesional, del paciente y de la sucursal
create or replace function public.cl_document_get(p_id uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare d cl_documents%rowtype; v_tz text;
begin
  select * into d from cl_documents where id = p_id;
  if not found then raise exception 'CL_NOT_FOUND'; end if;
  perform _cl_branch(d.branch_id);
  if not (d.staff_id = auth.uid() or _cl_record_access(d.branch_id, d.customer_id)) then raise exception 'PERM_DENIED'; end if;
  v_tz := _cl_tz(d.branch_id);
  return (select jsonb_build_object('id', d.id, 'kind', d.kind, 'items', d.items, 'body', d.body, 'voided', d.voided_at is not null,
            'date', (d.created_at at time zone v_tz)::date,
            'staff', pr.full_name, 'specialty', st.specialty, 'license', st.license_no,
            'patient', c.name, 'doc', c.tax_id, 'birth', p.birth_date,
            'age', case when p.birth_date is not null then extract(year from age((d.created_at at time zone v_tz)::date, p.birth_date))::int end,
            'company', co.legal_name, 'branch', br.name, 'header', (_cl_cfg(d.branch_id)).print_header)
            from profiles pr join customers c on c.id = d.customer_id join companies co on co.id = d.company_id join branches br on br.id = d.branch_id
            left join cl_staff st on st.company_id = d.company_id and st.user_id = d.staff_id
            left join cl_patients p on p.customer_id = d.customer_id
           where pr.id = d.staff_id);
end $function$;
revoke all on function public.cl_document_get(uuid) from public, anon;
grant execute on function public.cl_document_get(uuid) to authenticated;

-- El archivo ya se subió a los archivos del paciente (ruta <org>/<cliente>/clinic-…): aquí queda registrado
create or replace function public.cl_file_add(p_branch uuid, p_customer uuid, p_appointment uuid, p_kind text, p_label text, p_path text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid;
begin
  b := _cl_need(p_branch, 'clinic.files');
  if not _cl_patient_ok(b, p_customer) then raise exception 'Cliente inexistente'; end if;
  if p_kind not in ('exam', 'image', 'document') then raise exception 'err.invalidData'; end if;
  if p_path is null or split_part(p_path, '/', 1) <> b.org_id::text or split_part(p_path, '/', 2) <> p_customer::text
     or split_part(p_path, '/', 3) not like 'clinic-%' or length(p_path) > 300 then
    raise exception 'CL_FILE_PATH';
  end if;
  if p_appointment is not null and not exists (select 1 from cl_appointments where id = p_appointment and customer_id = p_customer and company_id = b.company_id) then
    raise exception 'CL_NOT_FOUND';
  end if;
  insert into cl_files (branch_id, customer_id, appointment_id, kind, label, path)
  values (b.id, p_customer, p_appointment, p_kind, nullif(left(trim(coalesce(p_label, '')), 120), ''), p_path)
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.cl_file_add(uuid, uuid, uuid, text, text, text) from public, anon;
grant execute on function public.cl_file_add(uuid, uuid, uuid, text, text, text) to authenticated;

-- Quita el archivo de la ficha y devuelve su ruta para borrarlo
create or replace function public.cl_file_remove(p_id uuid)
 returns text
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare f cl_files%rowtype;
begin
  select * into f from cl_files where id = p_id for update;
  if not found then raise exception 'CL_NOT_FOUND'; end if;
  perform _cl_need(f.branch_id, 'clinic.files');
  delete from cl_files where id = f.id;
  return f.path;
end $function$;
revoke all on function public.cl_file_remove(uuid) from public, anon;
grant execute on function public.cl_file_remove(uuid) to authenticated;

-- Escala de evolución (opcional): dolor, función u otra, de 0 a 10
create or replace function public.cl_score_add(p_branch uuid, p_customer uuid, p_appointment uuid, p_scale text, p_value numeric)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid;
begin
  b := _cl_need(p_branch, 'clinic.scales');
  if not _cl_patient_ok(b, p_customer) then raise exception 'Cliente inexistente'; end if;
  if coalesce(trim(p_scale), '') = '' or length(trim(p_scale)) > 40 then raise exception 'CL_SCALE'; end if;
  if p_value is null or p_value < 0 or p_value > 10 then raise exception 'CL_SCALE_VALUE'; end if;
  if p_appointment is not null and not exists (select 1 from cl_appointments where id = p_appointment and customer_id = p_customer and company_id = b.company_id) then
    raise exception 'CL_NOT_FOUND';
  end if;
  insert into cl_scores (branch_id, customer_id, appointment_id, scale, value) values (b.id, p_customer, p_appointment, trim(p_scale), round(p_value, 1))
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.cl_score_add(uuid, uuid, uuid, text, numeric) from public, anon;
grant execute on function public.cl_score_add(uuid, uuid, uuid, text, numeric) to authenticated;

-- 9. Ingreso y consentimiento (opcional): el paciente responde las preguntas y firma en recepción
create or replace function public.cl_intake_sign(p_branch uuid, p_customer uuid, p_signer text, p_answers jsonb, p_note text, p_signature text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; c cl_settings%rowtype; v_signer text := nullif(trim(coalesce(p_signer, '')), ''); v_answers jsonb; v_id uuid;
begin
  b := _cl_need(p_branch, 'clinic.intake');
  if not _cl_patient_ok(b, p_customer) then raise exception 'Cliente inexistente'; end if;
  c := _cl_cfg(b.id);
  if c.intake_text is null then raise exception 'CL_INTAKE_TEXT'; end if;
  if v_signer is null or length(v_signer) < 3 then raise exception 'CL_SIGNER'; end if;
  if p_signature is null or p_signature !~ '^data:image/png;base64,[A-Za-z0-9+/=]+$' or length(p_signature) not between 100 and 300000 then
    raise exception 'CL_SIGNATURE';
  end if;
  select coalesce(jsonb_object_agg(q->>'key', coalesce((p_answers->>(q->>'key'))::boolean, false)), '{}'::jsonb) into v_answers
    from jsonb_array_elements(c.intake_questions) q;
  insert into cl_intakes (branch_id, customer_id, signer_name, consent_text, questions, answers, answer_flag, note, signature)
  values (b.id, p_customer, left(v_signer, 120), c.intake_text, c.intake_questions, v_answers,
          exists (select 1 from jsonb_each_text(v_answers) e where e.value = 'true'), nullif(left(trim(coalesce(p_note, '')), 500), ''), p_signature)
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.cl_intake_sign(uuid, uuid, text, jsonb, text, text) from public, anon;
grant execute on function public.cl_intake_sign(uuid, uuid, text, jsonb, text, text) to authenticated;

create or replace function public.cl_intake_get(p_branch uuid, p_customer uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _cl_branch(p_branch);
  if not (has_perm('clinic.intake', b.id) or _cl_record_access(b.id, p_customer)) then raise exception 'PERM_DENIED'; end if;
  return (select jsonb_build_object('id', k.id, 'signer', k.signer_name, 'text', k.consent_text, 'questions', k.questions, 'answers', k.answers,
                                    'flag', k.answer_flag, 'note', k.note, 'signature', k.signature, 'signed_at', k.signed_at,
                                    'customer', c.name, 'doc', c.tax_id, 'company', co.legal_name)
            from cl_intakes k join customers c on c.id = k.customer_id join companies co on co.id = k.company_id
           where k.customer_id = p_customer and k.company_id = b.company_id order by k.signed_at desc limit 1);
end $function$;
revoke all on function public.cl_intake_get(uuid, uuid) from public, anon;
grant execute on function public.cl_intake_get(uuid, uuid) to authenticated;

-- Lista de espera (opcional)
create or replace function public.cl_waitlist_add(p_branch uuid, p_customer uuid, p_name text, p_phone text, p_product uuid, p_staff uuid,
  p_date date, p_from time, p_to time, p_note text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_cust uuid; v_id uuid;
begin
  b := _cl_need(p_branch, 'clinic.waitlist');
  if p_date is null or p_date < branch_today(b.id) or p_date > branch_today(b.id) + 90 then raise exception 'CL_WAITLIST_DATE'; end if;
  if p_from is null or p_to is null or p_to <= p_from then raise exception 'CL_WAITLIST_TIME'; end if;
  if p_product is not null and not exists (select 1 from cl_services where product_id = p_product and company_id = b.company_id and deleted_at is null) then
    raise exception 'CL_SERVICE_NOT_FOUND';
  end if;
  if p_staff is not null and not _cl_staff_ok(b.id, p_staff) then raise exception 'CL_STAFF'; end if;
  v_cust := _cl_customer(b, p_customer, p_name, p_phone);
  insert into cl_waitlist (branch_id, customer_id, product_id, staff_id, wanted_on, from_time, to_time, note)
  values (b.id, v_cust, p_product, p_staff, p_date, p_from, p_to, nullif(left(trim(coalesce(p_note, '')), 200), ''))
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.cl_waitlist_add(uuid, uuid, text, text, uuid, uuid, date, time, time, text) from public, anon;
grant execute on function public.cl_waitlist_add(uuid, uuid, text, text, uuid, uuid, date, time, time, text) to authenticated;

create or replace function public.cl_waitlist_remove(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare w cl_waitlist%rowtype;
begin
  select * into w from cl_waitlist where id = p_id and status = 'waiting' for update;
  if not found then raise exception 'CL_WAITLIST_NOT_FOUND'; end if;
  perform _cl_need(w.branch_id, 'clinic.waitlist');
  update cl_waitlist set status = 'left', updated_at = now() where id = w.id;
end $function$;
revoke all on function public.cl_waitlist_remove(uuid) from public, anon;
grant execute on function public.cl_waitlist_remove(uuid) to authenticated;
