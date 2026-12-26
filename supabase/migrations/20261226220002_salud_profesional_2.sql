
-- 5. Ayudas internas
create or replace function public._cl_branch(p_branch uuid)
 returns public.branches
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not 'clinic' = any(company_modules(b.company_id)) then raise exception 'CLINIC_OFF'; end if;
  return b;
end $function$;
revoke all on function public._cl_branch(uuid) from public, anon, authenticated;

create or replace function public._cl_need(p_branch uuid, p_key text)
 returns public.branches
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _cl_branch(p_branch);
  if not has_perm(p_key, b.id) then raise exception 'PERM_DENIED'; end if;
  return b;
end $function$;
revoke all on function public._cl_need(uuid, text) from public, anon, authenticated;

create or replace function public._cl_see(p_branch uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select exists (select 1 from unnest(clinic_perm_keys()) k where has_perm(k, p_branch));
$function$;
revoke all on function public._cl_see(uuid) from public, anon, authenticated;

create or replace function public._cl_perms(p_branch uuid)
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(jsonb_object_agg(k, has_perm(k, p_branch)), '{}'::jsonb) from unnest(clinic_perm_keys()) k;
$function$;
revoke all on function public._cl_perms(uuid) from public, anon, authenticated;

-- Sin el permiso de ver toda la agenda, cada uno ve y toca solo sus propias citas
create or replace function public._cl_all(p_branch uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select has_perm('clinic.agenda_all', p_branch);
$function$;
revoke all on function public._cl_all(uuid) from public, anon, authenticated;

-- Quien puede atender: el profesional y quien administra (supervisor, gerente o dueño)
create or replace function public._cl_staff_ok(p_branch uuid, p_user uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select exists (select 1 from memberships m join branches b on b.id = p_branch
                  where m.user_id = p_user and m.is_active and m.deleted_at is null and m.org_id = b.org_id
                    and (m.branch_id = b.id or m.branch_id is null)
                    and m.role::text in ('professional', 'supervisor', 'manager', 'owner'));
$function$;
revoke all on function public._cl_staff_ok(uuid, uuid) from public, anon, authenticated;

-- Ajustes de la sucursal (con sus valores de entrada si nadie los cambió)
create or replace function public._cl_cfg(p_branch uuid)
 returns public.cl_settings
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare s cl_settings%rowtype;
begin
  select * into s from cl_settings where branch_id = p_branch;
  if not found then
    s.branch_id := p_branch; s.slot_minutes := 15; s.inactive_days := 180; s.intake_questions := '[]'::jsonb;
  end if;
  return s;
end $function$;
revoke all on function public._cl_cfg(uuid) from public, anon, authenticated;

create or replace function public._cl_tz(p_branch uuid)
 returns text
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce((select timezone from branches where id = p_branch), 'UTC');
$function$;
revoke all on function public._cl_tz(uuid) from public, anon, authenticated;

-- Una cita, con el permiso pedido; sin ver toda la agenda, solo si es del profesional que la toca
create or replace function public._cl_appointment(p_id uuid, p_key text)
 returns public.cl_appointments
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare a cl_appointments%rowtype;
begin
  select * into a from cl_appointments where id = p_id for update;
  if not found then raise exception 'CL_NOT_FOUND'; end if;
  perform _cl_need(a.branch_id, p_key);
  if not _cl_all(a.branch_id) and a.staff_id <> auth.uid() then raise exception 'CL_NOT_YOURS'; end if;
  return a;
end $function$;
revoke all on function public._cl_appointment(uuid, text) from public, anon, authenticated;

-- Por qué no se puede poner una cita en ese horario (o null si se puede)
create or replace function public._cl_slot_problem(p_branch uuid, p_staff uuid, p_room uuid, p_from timestamptz, p_to timestamptz, p_exclude uuid)
 returns text
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare v_tz text := _cl_tz(p_branch); v_ls timestamp := p_from at time zone v_tz; v_le timestamp := p_to at time zone v_tz;
begin
  -- Dentro del horario del profesional (si tiene horario cargado) y en un solo día
  if exists (select 1 from cl_hours h where h.branch_id = p_branch and h.user_id = p_staff) then
    if v_ls::date <> (v_le - interval '1 second')::date
       or not exists (select 1 from cl_hours h where h.branch_id = p_branch and h.user_id = p_staff
                         and h.weekday = extract(isodow from v_ls)::smallint
                         and v_ls::time >= h.start_time and v_le::time <= h.end_time and v_le::date = v_ls::date) then
      return 'CL_STAFF_HOURS';
    end if;
  end if;
  if exists (select 1 from cl_time_off t where t.branch_id = p_branch and t.user_id = p_staff
                and tstzrange(t.starts_at, t.ends_at) && tstzrange(p_from, p_to)) then
    return 'CL_STAFF_OFF';
  end if;
  if exists (select 1 from cl_appointments a where a.staff_id = p_staff and a.status in ('booked', 'arrived') and a.id is distinct from p_exclude
                and tstzrange(a.starts_at, a.ends_at) && tstzrange(p_from, p_to)) then
    return 'CL_STAFF_BUSY';
  end if;
  if p_room is not null and exists (select 1 from cl_appointments a where a.room_id = p_room and a.status in ('booked', 'arrived')
                and a.id is distinct from p_exclude and tstzrange(a.starts_at, a.ends_at) && tstzrange(p_from, p_to)) then
    return 'CL_ROOM_BUSY';
  end if;
  return null;
end $function$;
revoke all on function public._cl_slot_problem(uuid, uuid, uuid, timestamptz, timestamptz, uuid) from public, anon, authenticated;

-- El primer consultorio libre del tipo que pide el servicio
create or replace function public._cl_free_room(p_branch uuid, p_kind text, p_from timestamptz, p_to timestamptz, p_exclude uuid)
 returns uuid
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select r.id from cl_rooms r
   where r.branch_id = p_branch and r.deleted_at is null and lower(trim(r.kind)) = lower(trim(p_kind))
     and not exists (select 1 from cl_appointments a where a.room_id = r.id and a.status in ('booked', 'arrived')
                       and a.id is distinct from p_exclude and tstzrange(a.starts_at, a.ends_at) && tstzrange(p_from, p_to))
   order by r.name limit 1;
$function$;
revoke all on function public._cl_free_room(uuid, text, timestamptz, timestamptz, uuid) from public, anon, authenticated;

-- Paciente de la cita: uno existente de la empresa, o uno nuevo con su nombre y teléfono
create or replace function public._cl_customer(b public.branches, p_customer uuid, p_name text, p_phone text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_cust uuid; v_name text := nullif(left(trim(coalesce(p_name, '')), 120), '');
begin
  if p_customer is not null then
    select id into v_cust from customers where id = p_customer and company_id = b.company_id and deleted_at is null and not is_walk_in;
    if v_cust is null then raise exception 'Cliente inexistente'; end if;
    return v_cust;
  end if;
  if v_name is null then raise exception 'CL_NAME'; end if;
  if length(coalesce(phone_key(p_phone), '')) >= 7 then
    v_cust := customer_by_phone(b.id, v_name, p_phone, null);
  else
    insert into customers (branch_id, name, created_by) values (b.id, v_name, auth.uid()) returning id into v_cust;
  end if;
  return v_cust;
end $function$;
revoke all on function public._cl_customer(public.branches, uuid, text, text) from public, anon, authenticated;

-- Un paciente de la empresa de la sucursal
create or replace function public._cl_patient_ok(b public.branches, p_customer uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select exists (select 1 from customers where id = p_customer and company_id = b.company_id and deleted_at is null and not is_walk_in);
$function$;
revoke all on function public._cl_patient_ok(public.branches, uuid) from public, anon, authenticated;

-- La historia del paciente: la ve quien tiene el permiso de ver todas, o el profesional que lo atiende o lo atendió
create or replace function public._cl_record_access(p_branch uuid, p_customer uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select has_perm('clinic.records_all', p_branch)
      or (has_perm('clinic.records', p_branch)
          and (exists (select 1 from cl_appointments a where a.customer_id = p_customer and a.staff_id = auth.uid()
                         and a.company_id = (select company_id from branches where id = p_branch))
               or exists (select 1 from cl_notes n where n.customer_id = p_customer and n.staff_id = auth.uid())));
$function$;
revoke all on function public._cl_record_access(uuid, uuid) from public, anon, authenticated;

-- Saldo de un pedido al contado (lo que falta cobrar en la caja)
create or replace function public._cl_balance(p_order uuid)
 returns numeric
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(sum(i.amount - installment_paid(i.id)), 0) from installments i join orders o on o.id = i.order_id
   where i.order_id = p_order and o.status = 'confirmed';
$function$;
revoke all on function public._cl_balance(uuid) from public, anon, authenticated;

-- Aplica un cobro ya hecho a las cuotas de un pedido; devuelve lo que no se aplicó
create or replace function public._cl_allocate(p_order uuid, p_payment uuid, p_amount numeric)
 returns numeric
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_left numeric := p_amount; v_take numeric; i record;
begin
  for i in select ins.id, ins.amount - installment_paid(ins.id) as bal from installments ins
            where ins.order_id = p_order order by ins.number for update loop
    exit when v_left <= 0;
    continue when i.bal <= 0;
    v_take := least(v_left, i.bal);
    insert into payment_allocations (payment_id, installment_id, amount) values (p_payment, i.id, v_take);
    v_left := v_left - v_take;
  end loop;
  return v_left;
end $function$;
revoke all on function public._cl_allocate(uuid, uuid, numeric) from public, anon, authenticated;

-- Un pedido al contado de la sucursal para cobrar en la caja (paquete de sesiones)
create or replace function public._cl_order(b public.branches, p_customer uuid, p_label text, p_amount numeric)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_order uuid;
begin
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, notes)
  values (b.id, p_customer, auth.uid(), 'cash', (select base_currency from companies where id = b.company_id), 'counter', left(p_label, 120))
  returning id into v_order;
  insert into order_items (org_id, order_id, description, qty, unit_price, tax_rate, item_kind)
  values (b.org_id, v_order, left(p_label, 120), 1, round(p_amount, 2), 0, 'service');
  update orders set status = 'confirmed' where id = v_order;
  return v_order;
end $function$;
revoke all on function public._cl_order(public.branches, uuid, text, numeric) from public, anon, authenticated;

-- Archivos del paciente en salud: ruta <org>/<cliente>/clinic-…, para quien puede ver su historia y tiene el permiso de archivos
create or replace function public._cl_file_access(p_name text)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select split_part(p_name, '/', 3) like 'clinic-%' and exists (
    select 1 from customers c join branches b on b.company_id = c.company_id and b.deleted_at is null
     where c.id::text = split_part(p_name, '/', 2) and c.org_id::text = split_part(p_name, '/', 1) and c.deleted_at is null
       and 'clinic' = any(company_modules(c.company_id)) and has_perm('clinic.files', b.id));
$function$;
revoke all on function public._cl_file_access(text) from public, anon, authenticated;

create or replace function public.can_access_customer_file(p_name text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from customers c
     where c.id::text = split_part(p_name, '/', 2)
       and c.org_id::text = split_part(p_name, '/', 1)
       and c.deleted_at is null
       and (
         exists (select 1 from branches b where b.company_id = c.company_id and b.deleted_at is null
                   and (is_branch_manager(b.id) or has_branch_role(b.id, '{supervisor,vendor}')) and has_perm('customers.view_docs', b.id))
         or exists (select 1 from collection_routes r where r.id = c.route_id and r.collector_id = auth.uid() and r.is_active and r.deleted_at is null
                      and has_perm('loans.customers', c.branch_id))
       ))
    or _used_doc_access(p_name)
    or _sl_photo_access(p_name)
    or _cl_file_access(p_name);
$function$;

create or replace function public.can_upload_customer_file(p_name text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from customers c
     where c.id::text = split_part(p_name, '/', 2)
       and c.org_id::text = split_part(p_name, '/', 1)
       and c.deleted_at is null
       and (
         exists (select 1 from branches b where b.company_id = c.company_id and b.deleted_at is null
                   and (is_branch_manager(b.id) or has_branch_role(b.id, '{supervisor,vendor}')) and has_perm('customers.upload_docs', b.id))
         or exists (select 1 from collection_routes r where r.id = c.route_id and r.collector_id = auth.uid() and r.is_active and r.deleted_at is null
                      and has_perm('loans.customers', c.branch_id))
       ))
    or _used_doc_access(p_name)
    or _sl_photo_access(p_name)
    or _cl_file_access(p_name);
$function$;

-- 6. Ajustes, profesionales, plantillas, servicios, consultorios, horarios, convenios y paquetes
create or replace function public.cl_setup_save(p_branch uuid, p_slot_minutes integer, p_inactive_days integer, p_print_header text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_header text := nullif(left(trim(coalesce(p_print_header, '')), 400), '');
begin
  b := _cl_need(p_branch, 'clinic.setup');
  if p_slot_minutes is null or p_slot_minutes not in (5, 10, 15, 20, 30, 60) then raise exception 'CL_SLOT'; end if;
  if p_inactive_days is null or p_inactive_days < 30 or p_inactive_days > 730 then raise exception 'CL_INACTIVE_DAYS'; end if;
  insert into cl_settings (branch_id, slot_minutes, inactive_days, print_header, updated_by, updated_at)
  values (b.id, p_slot_minutes, p_inactive_days, v_header, auth.uid(), now())
  on conflict (branch_id) do update set slot_minutes = excluded.slot_minutes, inactive_days = excluded.inactive_days,
         print_header = excluded.print_header, updated_by = auth.uid(), updated_at = now();
end $function$;
revoke all on function public.cl_setup_save(uuid, integer, integer, text) from public, anon;
grant execute on function public.cl_setup_save(uuid, integer, integer, text) to authenticated;

-- Ingreso: el consentimiento que firma el paciente y las preguntas de sí o no. p_questions: [{key, label}]
create or replace function public.cl_intake_setup_save(p_branch uuid, p_text text, p_questions jsonb)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_text text := nullif(trim(coalesce(p_text, '')), ''); x jsonb; v_q jsonb := '[]'::jsonb; v_keys text[] := '{}';
begin
  b := _cl_need(p_branch, 'clinic.intake_setup');
  if v_text is not null and length(v_text) > 6000 then raise exception 'CL_INTAKE_TEXT'; end if;
  if p_questions is null or jsonb_typeof(p_questions) <> 'array' or jsonb_array_length(p_questions) > 20 then raise exception 'err.invalidData'; end if;
  for x in select * from jsonb_array_elements(p_questions) loop
    if coalesce(x->>'key', '') !~ '^[a-z0-9_]{1,30}$' or x->>'key' = any(v_keys)
       or length(trim(coalesce(x->>'label', ''))) not between 1 and 160 then
      raise exception 'CL_INTAKE_QUESTION';
    end if;
    v_keys := v_keys || (x->>'key');
    v_q := v_q || jsonb_build_object('key', x->>'key', 'label', trim(x->>'label'));
  end loop;
  insert into cl_settings (branch_id, intake_text, intake_questions, updated_by, updated_at) values (b.id, v_text, v_q, auth.uid(), now())
  on conflict (branch_id) do update set intake_text = excluded.intake_text, intake_questions = excluded.intake_questions,
         updated_by = auth.uid(), updated_at = now();
end $function$;
revoke all on function public.cl_intake_setup_save(uuid, text, jsonb) from public, anon;
grant execute on function public.cl_intake_setup_save(uuid, text, jsonb) to authenticated;

-- Especialidad y matrícula del profesional (salen en las recetas, órdenes e informes)
create or replace function public.cl_staff_save(p_branch uuid, p_user uuid, p_specialty text, p_license text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _cl_need(p_branch, 'clinic.setup');
  if not _cl_staff_ok(b.id, p_user) then raise exception 'CL_STAFF'; end if;
  insert into cl_staff (company_id, org_id, user_id, specialty, license_no, updated_at)
  values (b.company_id, b.org_id, p_user, nullif(left(trim(coalesce(p_specialty, '')), 80), ''), nullif(left(trim(coalesce(p_license, '')), 40), ''), now())
  on conflict (company_id, user_id) do update set specialty = excluded.specialty, license_no = excluded.license_no, updated_at = now();
end $function$;
revoke all on function public.cl_staff_save(uuid, uuid, text, text) from public, anon;
grant execute on function public.cl_staff_save(uuid, uuid, text, text) to authenticated;

-- Plantilla de historia clínica. p_fields: [{key, label, type, options, required}]
create or replace function public.cl_template_save(p_id uuid, p_branch uuid, p_name text, p_specialty text, p_fields jsonb, p_vitals boolean)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid := p_id; v_name text := nullif(left(trim(coalesce(p_name, '')), 60), ''); x jsonb;
        v_fields jsonb := '[]'::jsonb; v_keys text[] := '{}'; v_type text; v_opts jsonb;
begin
  b := _cl_need(p_branch, 'clinic.templates');
  if v_name is null then raise exception 'CL_TEMPLATE_NAME'; end if;
  if p_fields is null or jsonb_typeof(p_fields) <> 'array' or jsonb_array_length(p_fields) > 40 then raise exception 'err.invalidData'; end if;
  for x in select * from jsonb_array_elements(p_fields) loop
    v_type := x->>'type';
    if coalesce(x->>'key', '') !~ '^[a-z0-9_]{1,30}$' or x->>'key' = any(v_keys)
       or length(trim(coalesce(x->>'label', ''))) not between 1 and 80
       or v_type is null or v_type not in ('text', 'long', 'number', 'select', 'check', 'date') then
      raise exception 'CL_TEMPLATE_FIELD';
    end if;
    v_opts := '[]'::jsonb;
    if v_type = 'select' then
      if jsonb_typeof(x->'options') <> 'array' or jsonb_array_length(x->'options') not between 2 and 20 then raise exception 'CL_TEMPLATE_FIELD'; end if;
      select coalesce(jsonb_agg(left(trim(o), 60)), '[]'::jsonb) into v_opts from jsonb_array_elements_text(x->'options') o where trim(o) <> '';
      if jsonb_array_length(v_opts) < 2 then raise exception 'CL_TEMPLATE_FIELD'; end if;
    end if;
    v_keys := v_keys || (x->>'key');
    v_fields := v_fields || jsonb_build_object('key', x->>'key', 'label', trim(x->>'label'), 'type', v_type, 'options', v_opts,
                                               'required', coalesce((x->>'required')::boolean, false));
  end loop;
  if exists (select 1 from cl_templates where company_id = b.company_id and deleted_at is null and lower(trim(name)) = lower(v_name) and id is distinct from p_id) then
    raise exception 'CL_TEMPLATE_EXISTS';
  end if;
  if v_id is null then
    insert into cl_templates (org_id, company_id, name, specialty, fields, vitals)
    values (b.org_id, b.company_id, v_name, nullif(left(trim(coalesce(p_specialty, '')), 80), ''), v_fields, coalesce(p_vitals, true))
    returning id into v_id;
  else
    -- Las notas ya escritas guardan su propia copia de los campos: cambiar la plantilla no las toca
    update cl_templates set name = v_name, specialty = nullif(left(trim(coalesce(p_specialty, '')), 80), ''), fields = v_fields,
           vitals = coalesce(p_vitals, true)
     where id = v_id and company_id = b.company_id and deleted_at is null;
    if not found then raise exception 'CL_TEMPLATE_NOT_FOUND'; end if;
  end if;
  return v_id;
end $function$;
revoke all on function public.cl_template_save(uuid, uuid, text, text, jsonb, boolean) from public, anon;
grant execute on function public.cl_template_save(uuid, uuid, text, text, jsonb, boolean) to authenticated;

create or replace function public.cl_template_remove(p_id uuid, p_branch uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _cl_need(p_branch, 'clinic.templates');
  update cl_templates set deleted_at = now() where id = p_id and company_id = b.company_id and deleted_at is null;
  if not found then raise exception 'CL_TEMPLATE_NOT_FOUND'; end if;
  update cl_services set template_id = null where template_id = p_id;
end $function$;
revoke all on function public.cl_template_remove(uuid, uuid) from public, anon;
grant execute on function public.cl_template_remove(uuid, uuid) to authenticated;

-- Servicio: nombre y precio en su producto (tipo servicio); duración, consultorio, control y plantilla, y quiénes lo hacen
--   p_staff: [user_id] (vacío: lo hace cualquier profesional)
create or replace function public.cl_service_save(p_product uuid, p_branch uuid, p_name text, p_price numeric, p_duration integer,
  p_room_kind text, p_followup_days integer, p_template uuid, p_staff jsonb)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid := p_product; v_name text := nullif(left(trim(coalesce(p_name, '')), 80), '');
        v_kind text := nullif(left(trim(coalesce(p_room_kind, '')), 40), ''); v_user uuid; v_sku text;
begin
  b := _cl_need(p_branch, 'clinic.services');
  if v_name is null then raise exception 'CL_SERVICE_NAME'; end if;
  if p_price is null or p_price < 0 then raise exception 'Precio inválido'; end if;
  if p_duration is null or p_duration < 5 or p_duration > 480 then raise exception 'CL_DURATION'; end if;
  if p_followup_days is not null and (p_followup_days < 1 or p_followup_days > 730) then raise exception 'CL_FOLLOWUP_DAYS'; end if;
  if p_template is not null and not exists (select 1 from cl_templates where id = p_template and company_id = b.company_id and deleted_at is null) then
    raise exception 'CL_TEMPLATE_NOT_FOUND';
  end if;
  if p_staff is not null and jsonb_typeof(p_staff) <> 'array' then raise exception 'err.invalidData'; end if;
  if exists (select 1 from cl_services x join products p on p.id = x.product_id
              where x.company_id = b.company_id and x.deleted_at is null and lower(trim(p.name)) = lower(v_name) and x.product_id is distinct from p_product) then
    raise exception 'CL_SERVICE_EXISTS';
  end if;
  if v_id is null then
    -- Código del servicio: C y un número
    v_sku := 'C' || lpad((select count(*) + 1 from products where company_id = b.company_id)::text, 5, '0');
    while exists (select 1 from products where company_id = b.company_id and sku = v_sku) loop
      v_sku := 'C' || lpad((floor(random() * 99999) + 1)::int::text, 5, '0');
    end loop;
    insert into products (org_id, company_id, sku, name, unit_price, currency, tax_rate, product_type, track_stock, is_sellable, created_by)
    values (b.org_id, b.company_id, v_sku, v_name, round(p_price, 2), (select base_currency from companies where id = b.company_id), 0, 'service', false, true, auth.uid())
    returning id into v_id;
    insert into cl_services (product_id, org_id, company_id, duration_min, room_kind, followup_days, template_id)
    values (v_id, b.org_id, b.company_id, p_duration, v_kind, p_followup_days, p_template);
  else
    if not exists (select 1 from cl_services where product_id = v_id and company_id = b.company_id and deleted_at is null) then
      raise exception 'CL_SERVICE_NOT_FOUND';
    end if;
    update products set name = v_name, unit_price = round(p_price, 2), is_active = true where id = v_id;
    update cl_services set duration_min = p_duration, room_kind = v_kind, followup_days = p_followup_days, template_id = p_template
     where product_id = v_id;
  end if;
  delete from cl_service_staff where product_id = v_id and branch_id = b.id;
  for v_user in select (e #>> '{}')::uuid from jsonb_array_elements(coalesce(p_staff, '[]'::jsonb)) e loop
    if v_user is null or not _cl_staff_ok(b.id, v_user) then raise exception 'CL_STAFF'; end if;
    insert into cl_service_staff (product_id, branch_id, user_id) values (v_id, b.id, v_user) on conflict do nothing;
  end loop;
  return v_id;
end $function$;
revoke all on function public.cl_service_save(uuid, uuid, text, numeric, integer, text, integer, uuid, jsonb) from public, anon;
grant execute on function public.cl_service_save(uuid, uuid, text, numeric, integer, text, integer, uuid, jsonb) to authenticated;

create or replace function public.cl_service_remove(p_product uuid, p_branch uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _cl_need(p_branch, 'clinic.services');
  if not exists (select 1 from cl_services where product_id = p_product and company_id = b.company_id and deleted_at is null) then raise exception 'CL_SERVICE_NOT_FOUND'; end if;
  if exists (select 1 from cl_appointments where product_id = p_product and status in ('booked', 'arrived')) then raise exception 'CL_SERVICE_IN_USE'; end if;
  if exists (select 1 from cl_packages where product_id = p_product and deleted_at is null) then raise exception 'CL_SERVICE_HAS_PACKAGES'; end if;
  update cl_services set deleted_at = now() where product_id = p_product;
  update products set is_active = false where id = p_product;
  delete from cl_service_staff where product_id = p_product;
end $function$;
revoke all on function public.cl_service_remove(uuid, uuid) from public, anon;
grant execute on function public.cl_service_remove(uuid, uuid) to authenticated;

create or replace function public.cl_room_save(p_id uuid, p_branch uuid, p_name text, p_kind text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid := p_id; v_name text := nullif(left(trim(coalesce(p_name, '')), 40), '');
        v_kind text := nullif(left(trim(coalesce(p_kind, '')), 40), '');
begin
  b := _cl_need(p_branch, 'clinic.rooms');
  if v_name is null or v_kind is null then raise exception 'CL_ROOM_NAME'; end if;
  if exists (select 1 from cl_rooms where branch_id = b.id and deleted_at is null and lower(trim(name)) = lower(v_name) and id is distinct from p_id) then
    raise exception 'CL_ROOM_EXISTS';
  end if;
  if v_id is null then
    insert into cl_rooms (branch_id, name, kind) values (b.id, v_name, v_kind) returning id into v_id;
  else
    update cl_rooms set name = v_name, kind = v_kind where id = v_id and branch_id = b.id and deleted_at is null;
    if not found then raise exception 'CL_ROOM_NOT_FOUND'; end if;
  end if;
  return v_id;
end $function$;
revoke all on function public.cl_room_save(uuid, uuid, text, text) from public, anon;
grant execute on function public.cl_room_save(uuid, uuid, text, text) to authenticated;

create or replace function public.cl_room_remove(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare r cl_rooms%rowtype;
begin
  select * into r from cl_rooms where id = p_id and deleted_at is null for update;
  if not found then raise exception 'CL_ROOM_NOT_FOUND'; end if;
  perform _cl_need(r.branch_id, 'clinic.rooms');
  if exists (select 1 from cl_appointments where room_id = r.id and status in ('booked', 'arrived')) then raise exception 'CL_ROOM_IN_USE'; end if;
  update cl_rooms set deleted_at = now() where id = r.id;
end $function$;
revoke all on function public.cl_room_remove(uuid) from public, anon;
grant execute on function public.cl_room_remove(uuid) to authenticated;

-- Horario semanal de un profesional: reemplaza todo su horario en la sucursal. p_rows: [{weekday, start, end}]
create or replace function public.cl_hours_save(p_branch uuid, p_user uuid, p_rows jsonb)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; x jsonb;
begin
  b := _cl_need(p_branch, 'clinic.hours');
  if not _cl_staff_ok(b.id, p_user) then raise exception 'CL_STAFF'; end if;
  if p_rows is null or jsonb_typeof(p_rows) <> 'array' or jsonb_array_length(p_rows) > 21 then raise exception 'err.invalidData'; end if;
  delete from cl_hours where branch_id = b.id and user_id = p_user;
  for x in select * from jsonb_array_elements(p_rows) loop
    if (x->>'weekday')::int not between 1 and 7 or (x->>'start')::time is null or (x->>'end')::time is null
       or (x->>'end')::time <= (x->>'start')::time then
      raise exception 'CL_HOURS';
    end if;
    if exists (select 1 from cl_hours h where h.branch_id = b.id and h.user_id = p_user and h.weekday = (x->>'weekday')::smallint
                  and h.start_time < (x->>'end')::time and h.end_time > (x->>'start')::time) then
      raise exception 'CL_HOURS_OVERLAP';
    end if;
    insert into cl_hours (branch_id, user_id, weekday, start_time, end_time)
    values (b.id, p_user, (x->>'weekday')::smallint, (x->>'start')::time, (x->>'end')::time);
  end loop;
end $function$;
revoke all on function public.cl_hours_save(uuid, uuid, jsonb) from public, anon;
grant execute on function public.cl_hours_save(uuid, uuid, jsonb) to authenticated;

-- Ausencia: no se puede poner encima de citas ya agendadas (hay que moverlas antes)
create or replace function public.cl_time_off_add(p_branch uuid, p_user uuid, p_from timestamptz, p_to timestamptz, p_note text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid;
begin
  b := _cl_need(p_branch, 'clinic.hours');
  if not _cl_staff_ok(b.id, p_user) then raise exception 'CL_STAFF'; end if;
  if p_from is null or p_to is null or p_to <= p_from or p_to - p_from > interval '120 days' then raise exception 'CL_TIME_OFF_DATES'; end if;
  if exists (select 1 from cl_appointments a where a.staff_id = p_user and a.branch_id = b.id and a.status in ('booked', 'arrived')
                and tstzrange(a.starts_at, a.ends_at) && tstzrange(p_from, p_to)) then
    raise exception 'CL_TIME_OFF_BUSY';
  end if;
  insert into cl_time_off (branch_id, user_id, starts_at, ends_at, note) values (b.id, p_user, p_from, p_to, nullif(left(trim(coalesce(p_note, '')), 120), ''))
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.cl_time_off_add(uuid, uuid, timestamptz, timestamptz, text) from public, anon;
grant execute on function public.cl_time_off_add(uuid, uuid, timestamptz, timestamptz, text) to authenticated;

create or replace function public.cl_time_off_remove(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare t cl_time_off%rowtype;
begin
  select * into t from cl_time_off where id = p_id for update;
  if not found then raise exception 'CL_TIME_OFF_NOT_FOUND'; end if;
  perform _cl_need(t.branch_id, 'clinic.hours');
  delete from cl_time_off where id = t.id;
end $function$;
revoke all on function public.cl_time_off_remove(uuid) from public, anon;
grant execute on function public.cl_time_off_remove(uuid) to authenticated;

-- Convenio o seguro con lo que cubre de cada servicio. p_prices: [{product_id, covered_pct}]
create or replace function public.cl_plan_save(p_id uuid, p_branch uuid, p_name text, p_insurer text, p_prices jsonb)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid := p_id; v_name text := nullif(left(trim(coalesce(p_name, '')), 60), ''); x jsonb; v_pct numeric;
begin
  b := _cl_need(p_branch, 'clinic.plans_setup');
  if v_name is null then raise exception 'CL_PLAN_NAME'; end if;
  if p_prices is null or jsonb_typeof(p_prices) <> 'array' or jsonb_array_length(p_prices) > 200 then raise exception 'err.invalidData'; end if;
  if exists (select 1 from cl_plans where company_id = b.company_id and deleted_at is null and lower(trim(name)) = lower(v_name) and id is distinct from p_id) then
    raise exception 'CL_PLAN_EXISTS';
  end if;
  if v_id is null then
    insert into cl_plans (org_id, company_id, name, insurer) values (b.org_id, b.company_id, v_name, nullif(left(trim(coalesce(p_insurer, '')), 80), ''))
    returning id into v_id;
  else
    update cl_plans set name = v_name, insurer = nullif(left(trim(coalesce(p_insurer, '')), 80), '')
     where id = v_id and company_id = b.company_id and deleted_at is null;
    if not found then raise exception 'CL_PLAN_NOT_FOUND'; end if;
  end if;
  delete from cl_plan_prices where plan_id = v_id;
  for x in select * from jsonb_array_elements(p_prices) loop
    v_pct := (x->>'covered_pct')::numeric;
    if v_pct is null or v_pct < 0 or v_pct > 100 then raise exception 'CL_COVERED_PCT'; end if;
    if not exists (select 1 from cl_services where product_id = (x->>'product_id')::uuid and company_id = b.company_id and deleted_at is null) then
      raise exception 'CL_SERVICE_NOT_FOUND';
    end if;
    insert into cl_plan_prices (plan_id, product_id, org_id, covered_pct) values (v_id, (x->>'product_id')::uuid, b.org_id, round(v_pct, 2))
    on conflict (plan_id, product_id) do update set covered_pct = excluded.covered_pct;
  end loop;
  return v_id;
end $function$;
revoke all on function public.cl_plan_save(uuid, uuid, text, text, jsonb) from public, anon;
grant execute on function public.cl_plan_save(uuid, uuid, text, text, jsonb) to authenticated;

create or replace function public.cl_plan_remove(p_id uuid, p_branch uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _cl_need(p_branch, 'clinic.plans_setup');
  update cl_plans set deleted_at = now() where id = p_id and company_id = b.company_id and deleted_at is null;   -- lo pendiente con el seguro sigue
  if not found then raise exception 'CL_PLAN_NOT_FOUND'; end if;
end $function$;
revoke all on function public.cl_plan_remove(uuid, uuid) from public, anon;
grant execute on function public.cl_plan_remove(uuid, uuid) to authenticated;

create or replace function public.cl_package_save(p_id uuid, p_branch uuid, p_name text, p_product uuid, p_sessions integer, p_price numeric, p_valid_days integer)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid := p_id; v_name text := nullif(left(trim(coalesce(p_name, '')), 60), '');
begin
  b := _cl_need(p_branch, 'clinic.packages_setup');
  if v_name is null then raise exception 'CL_PACKAGE_NAME'; end if;
  if not exists (select 1 from cl_services where product_id = p_product and company_id = b.company_id and deleted_at is null) then raise exception 'CL_SERVICE_NOT_FOUND'; end if;
  if p_sessions is null or p_sessions < 2 or p_sessions > 100 then raise exception 'CL_PACKAGE_SESSIONS'; end if;
  if p_price is null or p_price <= 0 then raise exception 'Precio inválido'; end if;
  if p_valid_days is null or p_valid_days < 7 or p_valid_days > 730 then raise exception 'CL_PACKAGE_DAYS'; end if;
  if exists (select 1 from cl_packages where branch_id = b.id and deleted_at is null and lower(trim(name)) = lower(v_name) and id is distinct from p_id) then
    raise exception 'CL_PACKAGE_EXISTS';
  end if;
  if v_id is null then
    insert into cl_packages (branch_id, name, product_id, sessions, price, valid_days) values (b.id, v_name, p_product, p_sessions, round(p_price, 2), p_valid_days)
    returning id into v_id;
  else
    update cl_packages set name = v_name, product_id = p_product, sessions = p_sessions, price = round(p_price, 2), valid_days = p_valid_days
     where id = v_id and branch_id = b.id and deleted_at is null;
    if not found then raise exception 'CL_PACKAGE_NOT_FOUND'; end if;
  end if;
  return v_id;
end $function$;
revoke all on function public.cl_package_save(uuid, uuid, text, uuid, integer, numeric, integer) from public, anon;
grant execute on function public.cl_package_save(uuid, uuid, text, uuid, integer, numeric, integer) to authenticated;

create or replace function public.cl_package_remove(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare p cl_packages%rowtype;
begin
  select * into p from cl_packages where id = p_id and deleted_at is null for update;
  if not found then raise exception 'CL_PACKAGE_NOT_FOUND'; end if;
  perform _cl_need(p.branch_id, 'clinic.packages_setup');
  update cl_packages set deleted_at = now() where id = p.id;   -- los paquetes vendidos siguen valiendo
end $function$;
revoke all on function public.cl_package_remove(uuid) from public, anon;
grant execute on function public.cl_package_remove(uuid) to authenticated;
