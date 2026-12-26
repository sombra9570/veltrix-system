
-- 5. Ayudas internas
create or replace function public._sl_branch(p_branch uuid)
 returns public.branches
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not 'salon' = any(company_modules(b.company_id)) then raise exception 'SALON_OFF'; end if;
  return b;
end $function$;
revoke all on function public._sl_branch(uuid) from public, anon, authenticated;

create or replace function public._sl_need(p_branch uuid, p_key text)
 returns public.branches
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _sl_branch(p_branch);
  if not has_perm(p_key, b.id) then raise exception 'PERM_DENIED'; end if;
  return b;
end $function$;
revoke all on function public._sl_need(uuid, text) from public, anon, authenticated;

create or replace function public._sl_see(p_branch uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select exists (select 1 from unnest(salon_perm_keys()) k where has_perm(k, p_branch));
$function$;
revoke all on function public._sl_see(uuid) from public, anon, authenticated;

create or replace function public._sl_perms(p_branch uuid)
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(jsonb_object_agg(k, has_perm(k, p_branch)), '{}'::jsonb) from unnest(salon_perm_keys()) k;
$function$;
revoke all on function public._sl_perms(uuid) from public, anon, authenticated;

-- Sin el permiso de ver toda la agenda, cada uno ve y toca solo sus propias citas
create or replace function public._sl_all(p_branch uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select has_perm('salon.agenda_all', p_branch);
$function$;
revoke all on function public._sl_all(uuid) from public, anon, authenticated;

-- El profesional (que no administra la sucursal) ve solo sus comisiones
create or replace function public._sl_staff_only(p_branch uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select not (is_platform_admin() or owner_of_branch(p_branch) or is_branch_manager(p_branch))
     and exists (select 1 from memberships m join branches b on b.id = p_branch
                  where m.user_id = auth.uid() and m.is_active and m.deleted_at is null and m.org_id = b.org_id
                    and m.role::text = 'professional'
                    and (m.branch_id = b.id or (m.branch_id is null and (m.company_id is null or m.company_id = b.company_id))));
$function$;
revoke all on function public._sl_staff_only(uuid) from public, anon, authenticated;

-- Quien puede atender: el profesional y quien administra (supervisor, gerente o dueño)
create or replace function public._sl_staff_ok(p_branch uuid, p_user uuid)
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
revoke all on function public._sl_staff_ok(uuid, uuid) from public, anon, authenticated;

-- Ajustes de la sucursal (con sus valores de entrada si nadie los cambió)
create or replace function public._sl_cfg(p_branch uuid)
 returns public.sl_settings
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare s sl_settings%rowtype;
begin
  select * into s from sl_settings where branch_id = p_branch;
  if not found then
    s.branch_id := p_branch; s.slot_minutes := 15; s.product_commission_pct := 0; s.inactive_days := 60; s.deposit_pct := 0;
  end if;
  return s;
end $function$;
revoke all on function public._sl_cfg(uuid) from public, anon, authenticated;

create or replace function public._sl_tz(p_branch uuid)
 returns text
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce((select timezone from branches where id = p_branch), 'UTC');
$function$;
revoke all on function public._sl_tz(uuid) from public, anon, authenticated;

-- Una cita, con el permiso pedido; sin ver toda la agenda, solo si uno de sus servicios es del que la toca
create or replace function public._sl_appointment(p_id uuid, p_key text)
 returns public.sl_appointments
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare a sl_appointments%rowtype;
begin
  select * into a from sl_appointments where id = p_id for update;
  if not found then raise exception 'SL_NOT_FOUND'; end if;
  perform _sl_need(a.branch_id, p_key);
  if not _sl_all(a.branch_id) and not exists (select 1 from sl_items i where i.appointment_id = a.id and i.staff_id = auth.uid()) then
    raise exception 'SL_NOT_YOURS';
  end if;
  return a;
end $function$;
revoke all on function public._sl_appointment(uuid, text) from public, anon, authenticated;

-- Lo que ocupa a un profesional en un servicio: todo el servicio menos su pausa
create or replace function public._sl_ranges(p_from timestamptz, p_to timestamptz, p_pfrom timestamptz, p_pto timestamptz)
 returns setof tstzrange
 language sql
 immutable
 set search_path to 'public'
as $function$
  select tstzrange(p_from, coalesce(p_pfrom, p_to))
  union all
  select tstzrange(p_pto, p_to) where p_pto is not null and p_pto < p_to;
$function$;
revoke all on function public._sl_ranges(timestamptz, timestamptz, timestamptz, timestamptz) from public, anon, authenticated;

-- Por qué no se puede poner un servicio en ese horario (o null si se puede)
create or replace function public._sl_item_problem(p_branch uuid, p_staff uuid, p_resource uuid, p_from timestamptz, p_to timestamptz,
  p_pfrom timestamptz, p_pto timestamptz, p_exclude uuid)
 returns text
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare v_tz text := _sl_tz(p_branch); v_ls timestamp := p_from at time zone v_tz; v_le timestamp := p_to at time zone v_tz;
begin
  -- Dentro del horario del profesional (si tiene horario cargado) y en un solo día
  if exists (select 1 from sl_hours h where h.branch_id = p_branch and h.user_id = p_staff) then
    if v_ls::date <> (v_le - interval '1 second')::date
       or not exists (select 1 from sl_hours h where h.branch_id = p_branch and h.user_id = p_staff
                         and h.weekday = extract(isodow from v_ls)::smallint
                         and v_ls::time >= h.start_time and v_le::time <= h.end_time and v_le::date = v_ls::date) then
      return 'SL_STAFF_HOURS';
    end if;
  end if;
  if exists (select 1 from sl_time_off t where t.branch_id = p_branch and t.user_id = p_staff
                and tstzrange(t.starts_at, t.ends_at) && tstzrange(p_from, p_to)) then
    return 'SL_STAFF_OFF';
  end if;
  if exists (select 1 from sl_items i join sl_appointments a on a.id = i.appointment_id
              where i.staff_id = p_staff and a.status in ('booked', 'arrived') and a.id is distinct from p_exclude
                and i.starts_at < p_to and i.ends_at > p_from
                and exists (select 1 from _sl_ranges(i.starts_at, i.ends_at, i.proc_from, i.proc_to) x,
                                          _sl_ranges(p_from, p_to, p_pfrom, p_pto) y where x && y)) then
    return 'SL_STAFF_BUSY';
  end if;
  if p_resource is not null and exists (select 1 from sl_items i join sl_appointments a on a.id = i.appointment_id
              where i.resource_id = p_resource and a.status in ('booked', 'arrived') and a.id is distinct from p_exclude
                and tstzrange(i.starts_at, i.ends_at) && tstzrange(p_from, p_to)) then
    return 'SL_RESOURCE_BUSY';
  end if;
  return null;
end $function$;
revoke all on function public._sl_item_problem(uuid, uuid, uuid, timestamptz, timestamptz, timestamptz, timestamptz, uuid) from public, anon, authenticated;

-- El primer sillón o cabina libre del tipo que pide el servicio
create or replace function public._sl_free_resource(p_branch uuid, p_kind text, p_from timestamptz, p_to timestamptz, p_exclude uuid)
 returns uuid
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select r.id from sl_resources r
   where r.branch_id = p_branch and r.deleted_at is null and lower(trim(r.kind)) = lower(trim(p_kind))
     and not exists (select 1 from sl_items i join sl_appointments a on a.id = i.appointment_id
                      where i.resource_id = r.id and a.status in ('booked', 'arrived') and a.id is distinct from p_exclude
                        and tstzrange(i.starts_at, i.ends_at) && tstzrange(p_from, p_to))
   order by r.name limit 1;
$function$;
revoke all on function public._sl_free_resource(uuid, text, timestamptz, timestamptz, uuid) from public, anon, authenticated;

-- Cliente de la cita: uno existente de la empresa, o uno nuevo con su nombre y teléfono
create or replace function public._sl_customer(b public.branches, p_customer uuid, p_name text, p_phone text)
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
  if v_name is null then raise exception 'SL_NAME'; end if;
  if length(coalesce(phone_key(p_phone), '')) >= 7 then
    v_cust := customer_by_phone(b.id, v_name, p_phone, null);
  else
    insert into customers (branch_id, name, created_by) values (b.id, v_name, auth.uid()) returning id into v_cust;
  end if;
  return v_cust;
end $function$;
revoke all on function public._sl_customer(public.branches, uuid, text, text) from public, anon, authenticated;

-- Saldo de un pedido al contado (lo que falta cobrar en la caja)
create or replace function public._sl_balance(p_order uuid)
 returns numeric
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(sum(i.amount - installment_paid(i.id)), 0) from installments i join orders o on o.id = i.order_id
   where i.order_id = p_order and o.status = 'confirmed';
$function$;
revoke all on function public._sl_balance(uuid) from public, anon, authenticated;

-- Señas vigentes de una cita (sin las devueltas ni las ya usadas)
create or replace function public._sl_deposit_total(p_appointment uuid)
 returns numeric
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(sum(p.amount), 0) from sl_deposits d join payments p on p.id = d.payment_id
   where d.appointment_id = p_appointment and d.status = 'held';
$function$;
revoke all on function public._sl_deposit_total(uuid) from public, anon, authenticated;

-- Aplica un cobro ya hecho (la seña) a las cuotas de un pedido; devuelve lo que no se aplicó
create or replace function public._sl_allocate(p_order uuid, p_payment uuid, p_amount numeric)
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
revoke all on function public._sl_allocate(uuid, uuid, numeric) from public, anon, authenticated;

-- Un pedido al contado de la sucursal para cobrar en la caja (paquete, tarjeta de regalo, seña retenida)
create or replace function public._sl_order(b public.branches, p_customer uuid, p_label text, p_amount numeric)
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
revoke all on function public._sl_order(public.branches, uuid, text, numeric) from public, anon, authenticated;

-- Consentimiento firmado por el cliente en la empresa
create or replace function public._sl_has_consent(p_customer uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select exists (select 1 from sl_consents k join customers c on c.id = p_customer where k.customer_id = p_customer and k.company_id = c.company_id);
$function$;
revoke all on function public._sl_has_consent(uuid) from public, anon, authenticated;

-- Fotos de antes y después en los archivos del cliente: ruta <org>/<cliente>/salon-…
create or replace function public._sl_photo_access(p_name text)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select split_part(p_name, '/', 3) like 'salon-%' and exists (
    select 1 from customers c join branches b on b.company_id = c.company_id and b.deleted_at is null
     where c.id::text = split_part(p_name, '/', 2) and c.org_id::text = split_part(p_name, '/', 1) and c.deleted_at is null
       and 'salon' = any(company_modules(c.company_id)) and has_perm('salon.photos', b.id));
$function$;
revoke all on function public._sl_photo_access(text) from public, anon, authenticated;

create or replace function public.can_access_customer_file(p_name text)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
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
    or _sl_photo_access(p_name);
$function$;

create or replace function public.can_upload_customer_file(p_name text)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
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
    or _sl_photo_access(p_name);
$function$;

-- 6. Ajustes, servicios, consumo, sillones y cabinas, horarios y días libres
create or replace function public.sl_setup_save(p_branch uuid, p_slot_minutes integer, p_product_commission numeric, p_inactive_days integer)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _sl_need(p_branch, 'salon.setup');
  if p_slot_minutes is null or p_slot_minutes not in (5, 10, 15, 20, 30, 60) then raise exception 'SL_SLOT'; end if;
  if p_product_commission is null or p_product_commission < 0 or p_product_commission > 100 then raise exception 'SL_COMMISSION'; end if;
  if p_inactive_days is null or p_inactive_days < 15 or p_inactive_days > 365 then raise exception 'SL_INACTIVE_DAYS'; end if;
  insert into sl_settings (branch_id, slot_minutes, product_commission_pct, inactive_days, updated_by, updated_at)
  values (b.id, p_slot_minutes, round(p_product_commission, 2), p_inactive_days, auth.uid(), now())
  on conflict (branch_id) do update set slot_minutes = excluded.slot_minutes, product_commission_pct = excluded.product_commission_pct,
         inactive_days = excluded.inactive_days, updated_by = auth.uid(), updated_at = now();
end $function$;
revoke all on function public.sl_setup_save(uuid, integer, numeric, integer) from public, anon;
grant execute on function public.sl_setup_save(uuid, integer, numeric, integer) to authenticated;

-- Regla de la seña: el porcentaje que se pide al agendar y el plazo para cancelar sin perderla
create or replace function public.sl_deposit_rules_save(p_branch uuid, p_deposit_pct numeric, p_cancel_hours integer)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _sl_need(p_branch, 'salon.deposit_setup');
  if p_deposit_pct is null or p_deposit_pct < 0 or p_deposit_pct > 100 then raise exception 'SL_DEPOSIT_PCT'; end if;
  if p_cancel_hours is not null and (p_cancel_hours < 1 or p_cancel_hours > 168) then raise exception 'SL_CANCEL_HOURS'; end if;
  insert into sl_settings (branch_id, deposit_pct, cancel_hours, updated_by, updated_at)
  values (b.id, round(p_deposit_pct, 2), p_cancel_hours, auth.uid(), now())
  on conflict (branch_id) do update set deposit_pct = excluded.deposit_pct, cancel_hours = excluded.cancel_hours, updated_by = auth.uid(), updated_at = now();
end $function$;
revoke all on function public.sl_deposit_rules_save(uuid, numeric, integer) from public, anon;
grant execute on function public.sl_deposit_rules_save(uuid, numeric, integer) to authenticated;

create or replace function public.sl_consent_text_save(p_branch uuid, p_text text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_text text := nullif(trim(coalesce(p_text, '')), '');
begin
  b := _sl_need(p_branch, 'salon.consent_setup');
  if v_text is not null and length(v_text) > 6000 then raise exception 'SL_CONSENT_TEXT'; end if;
  insert into sl_settings (branch_id, consent_text, updated_by, updated_at) values (b.id, v_text, auth.uid(), now())
  on conflict (branch_id) do update set consent_text = excluded.consent_text, updated_by = auth.uid(), updated_at = now();
end $function$;
revoke all on function public.sl_consent_text_save(uuid, text) from public, anon;
grant execute on function public.sl_consent_text_save(uuid, text) to authenticated;

-- Servicio: nombre y precio en su producto (tipo servicio); duración, pausa, comisión, aviso para volver, sillón o cabina
-- y quiénes lo hacen en la sucursal. Pedir seña y pedir consentimiento son de sus propios permisos.
--   p_staff: [{user_id, commission_pct}] (vacío: lo hace cualquier profesional)
create or replace function public.sl_service_save(p_product uuid, p_branch uuid, p_name text, p_price numeric, p_duration integer,
  p_processing_start integer, p_processing integer, p_commission numeric, p_rebook_days integer, p_resource_kind text, p_staff jsonb,
  p_deposit boolean default null, p_consent boolean default null)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; s sl_services%rowtype; v_id uuid := p_product; v_name text := nullif(left(trim(coalesce(p_name, '')), 80), '');
        v_kind text := nullif(left(trim(coalesce(p_resource_kind, '')), 40), ''); x jsonb; v_user uuid; v_pct numeric; v_sku text;
begin
  b := _sl_need(p_branch, 'salon.services');
  if v_name is null then raise exception 'SL_SERVICE_NAME'; end if;
  if p_price is null or p_price < 0 then raise exception 'Precio inválido'; end if;
  if p_duration is null or p_duration < 5 or p_duration > 600 then raise exception 'SL_DURATION'; end if;
  if (p_processing_start is null) <> (p_processing is null)
     or (p_processing_start is not null and (p_processing_start < 5 or p_processing < 5 or p_processing_start + p_processing >= p_duration)) then
    raise exception 'SL_PROCESSING';
  end if;
  if p_commission is null or p_commission < 0 or p_commission > 100 then raise exception 'SL_COMMISSION'; end if;
  if p_rebook_days is not null and (p_rebook_days < 1 or p_rebook_days > 365) then raise exception 'SL_REBOOK_DAYS'; end if;
  if p_staff is not null and jsonb_typeof(p_staff) <> 'array' then raise exception 'err.invalidData'; end if;
  if exists (select 1 from sl_services x join products p on p.id = x.product_id
              where x.company_id = b.company_id and x.deleted_at is null and lower(trim(p.name)) = lower(v_name) and x.product_id is distinct from p_product) then
    raise exception 'SL_SERVICE_EXISTS';
  end if;
  if v_id is not null then
    select * into s from sl_services where product_id = v_id and company_id = b.company_id and deleted_at is null for update;
    if not found then raise exception 'SL_SERVICE_NOT_FOUND'; end if;
  end if;
  -- Pedir seña y pedir consentimiento: solo con su permiso (sin él, queda como estaba)
  if p_deposit is not null and p_deposit is distinct from coalesce(s.deposit, false) and not has_perm('salon.deposit_setup', b.id) then raise exception 'PERM_DENIED'; end if;
  if p_consent is not null and p_consent is distinct from coalesce(s.consent_required, false) and not has_perm('salon.consent_setup', b.id) then raise exception 'PERM_DENIED'; end if;
  if v_id is null then
    -- Código del servicio: S y un número, como los insumos (I)
    v_sku := 'S' || lpad((select count(*) + 1 from products where company_id = b.company_id)::text, 5, '0');
    while exists (select 1 from products where company_id = b.company_id and sku = v_sku) loop
      v_sku := 'S' || lpad((floor(random() * 99999) + 1)::int::text, 5, '0');
    end loop;
    insert into products (org_id, company_id, sku, name, unit_price, currency, tax_rate, product_type, track_stock, is_sellable, created_by)
    values (b.org_id, b.company_id, v_sku, v_name, round(p_price, 2), (select base_currency from companies where id = b.company_id), 0, 'service', false, true, auth.uid())
    returning id into v_id;
    insert into sl_services (product_id, org_id, company_id, duration_min, processing_start_min, processing_min, commission_pct, rebook_days,
                             resource_kind, deposit, consent_required)
    values (v_id, b.org_id, b.company_id, p_duration, p_processing_start, p_processing, round(p_commission, 2), p_rebook_days, v_kind,
            coalesce(p_deposit, false), coalesce(p_consent, false));
  else
    update products set name = v_name, unit_price = round(p_price, 2), is_active = true where id = v_id;
    update sl_services set duration_min = p_duration, processing_start_min = p_processing_start, processing_min = p_processing,
           commission_pct = round(p_commission, 2), rebook_days = p_rebook_days, resource_kind = v_kind,
           deposit = coalesce(p_deposit, deposit), consent_required = coalesce(p_consent, consent_required)
     where product_id = v_id;
  end if;
  delete from sl_service_staff where product_id = v_id and branch_id = b.id;
  for x in select * from jsonb_array_elements(coalesce(p_staff, '[]'::jsonb)) loop
    v_user := (x->>'user_id')::uuid;
    v_pct := nullif(x->>'commission_pct', '')::numeric;
    if v_user is null or not _sl_staff_ok(b.id, v_user) then raise exception 'SL_STAFF'; end if;
    if v_pct is not null and (v_pct < 0 or v_pct > 100) then raise exception 'SL_COMMISSION'; end if;
    insert into sl_service_staff (product_id, branch_id, user_id, commission_pct) values (v_id, b.id, v_user, round(v_pct, 2))
    on conflict do nothing;
  end loop;
  return v_id;
end $function$;
revoke all on function public.sl_service_save(uuid, uuid, text, numeric, integer, integer, integer, numeric, integer, text, jsonb, boolean, boolean) from public, anon;
grant execute on function public.sl_service_save(uuid, uuid, text, numeric, integer, integer, integer, numeric, integer, text, jsonb, boolean, boolean) to authenticated;

create or replace function public.sl_service_remove(p_product uuid, p_branch uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _sl_need(p_branch, 'salon.services');
  if not exists (select 1 from sl_services where product_id = p_product and company_id = b.company_id and deleted_at is null) then raise exception 'SL_SERVICE_NOT_FOUND'; end if;
  if exists (select 1 from sl_items i join sl_appointments a on a.id = i.appointment_id
              where i.product_id = p_product and a.status in ('booked', 'arrived')) then
    raise exception 'SL_SERVICE_IN_USE';
  end if;
  if exists (select 1 from sl_packages where product_id = p_product and deleted_at is null) then raise exception 'SL_SERVICE_HAS_PACKAGES'; end if;
  update sl_services set deleted_at = now() where product_id = p_product;
  update products set is_active = false where id = p_product;
  delete from sl_service_staff where product_id = p_product;
end $function$;
revoke all on function public.sl_service_remove(uuid, uuid) from public, anon;
grant execute on function public.sl_service_remove(uuid, uuid) to authenticated;

-- Consumo por servicio: lo que se descuenta del inventario cada vez que se cobra (la receta del producto del servicio)
--   p_items: [{product_id, qty}]
create or replace function public.sl_consumption_save(p_product uuid, p_branch uuid, p_items jsonb)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; x jsonb; v_ing uuid; v_qty numeric;
begin
  b := _sl_need(p_branch, 'salon.consumption');
  if not exists (select 1 from sl_services where product_id = p_product and company_id = b.company_id and deleted_at is null) then raise exception 'SL_SERVICE_NOT_FOUND'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) > 30 then raise exception 'err.invalidData'; end if;
  delete from recipes where product_id = p_product;
  for x in select * from jsonb_array_elements(p_items) loop
    v_ing := (x->>'product_id')::uuid;
    v_qty := (x->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 or v_qty > 100000 then raise exception 'Cantidad inválida'; end if;
    if not exists (select 1 from products p where p.id = v_ing and p.company_id = b.company_id and p.deleted_at is null
                     and p.product_type in ('good', 'ingredient') and p.id <> p_product) then
      raise exception 'SL_CONSUMPTION_PRODUCT';
    end if;
    insert into recipes (org_id, product_id, ingredient_id, qty) values (b.org_id, p_product, v_ing, v_qty);
  end loop;
end $function$;
revoke all on function public.sl_consumption_save(uuid, uuid, jsonb) from public, anon;
grant execute on function public.sl_consumption_save(uuid, uuid, jsonb) to authenticated;

create or replace function public.sl_resource_save(p_id uuid, p_branch uuid, p_name text, p_kind text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid := p_id; v_name text := nullif(left(trim(coalesce(p_name, '')), 40), '');
        v_kind text := nullif(left(trim(coalesce(p_kind, '')), 40), '');
begin
  b := _sl_need(p_branch, 'salon.resources');
  if v_name is null or v_kind is null then raise exception 'SL_RESOURCE_NAME'; end if;
  if exists (select 1 from sl_resources where branch_id = b.id and deleted_at is null and lower(trim(name)) = lower(v_name) and id is distinct from p_id) then
    raise exception 'SL_RESOURCE_EXISTS';
  end if;
  if v_id is null then
    insert into sl_resources (branch_id, name, kind) values (b.id, v_name, v_kind) returning id into v_id;
  else
    update sl_resources set name = v_name, kind = v_kind where id = v_id and branch_id = b.id and deleted_at is null;
    if not found then raise exception 'SL_RESOURCE_NOT_FOUND'; end if;
  end if;
  return v_id;
end $function$;
revoke all on function public.sl_resource_save(uuid, uuid, text, text) from public, anon;
grant execute on function public.sl_resource_save(uuid, uuid, text, text) to authenticated;

create or replace function public.sl_resource_remove(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare r sl_resources%rowtype;
begin
  select * into r from sl_resources where id = p_id and deleted_at is null for update;
  if not found then raise exception 'SL_RESOURCE_NOT_FOUND'; end if;
  perform _sl_need(r.branch_id, 'salon.resources');
  if exists (select 1 from sl_items i join sl_appointments a on a.id = i.appointment_id
              where i.resource_id = r.id and a.status in ('booked', 'arrived')) then
    raise exception 'SL_RESOURCE_IN_USE';
  end if;
  update sl_resources set deleted_at = now() where id = r.id;
end $function$;
revoke all on function public.sl_resource_remove(uuid) from public, anon;
grant execute on function public.sl_resource_remove(uuid) to authenticated;

-- Horario semanal de un profesional: reemplaza todo su horario en la sucursal. p_rows: [{weekday, start, end}]
create or replace function public.sl_hours_save(p_branch uuid, p_user uuid, p_rows jsonb)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; x jsonb;
begin
  b := _sl_need(p_branch, 'salon.hours');
  if not _sl_staff_ok(b.id, p_user) then raise exception 'SL_STAFF'; end if;
  if p_rows is null or jsonb_typeof(p_rows) <> 'array' or jsonb_array_length(p_rows) > 21 then raise exception 'err.invalidData'; end if;
  delete from sl_hours where branch_id = b.id and user_id = p_user;
  for x in select * from jsonb_array_elements(p_rows) loop
    if (x->>'weekday')::int not between 1 and 7 or (x->>'start')::time is null or (x->>'end')::time is null
       or (x->>'end')::time <= (x->>'start')::time then
      raise exception 'SL_HOURS';
    end if;
    if exists (select 1 from sl_hours h where h.branch_id = b.id and h.user_id = p_user and h.weekday = (x->>'weekday')::smallint
                  and h.start_time < (x->>'end')::time and h.end_time > (x->>'start')::time) then
      raise exception 'SL_HOURS_OVERLAP';
    end if;
    insert into sl_hours (branch_id, user_id, weekday, start_time, end_time)
    values (b.id, p_user, (x->>'weekday')::smallint, (x->>'start')::time, (x->>'end')::time);
  end loop;
end $function$;
revoke all on function public.sl_hours_save(uuid, uuid, jsonb) from public, anon;
grant execute on function public.sl_hours_save(uuid, uuid, jsonb) to authenticated;

-- Día libre o ausencia: no se puede poner encima de citas ya agendadas (hay que moverlas antes)
create or replace function public.sl_time_off_add(p_branch uuid, p_user uuid, p_from timestamptz, p_to timestamptz, p_note text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid;
begin
  b := _sl_need(p_branch, 'salon.hours');
  if not _sl_staff_ok(b.id, p_user) then raise exception 'SL_STAFF'; end if;
  if p_from is null or p_to is null or p_to <= p_from or p_to - p_from > interval '120 days' then raise exception 'SL_TIME_OFF_DATES'; end if;
  if exists (select 1 from sl_items i join sl_appointments a on a.id = i.appointment_id
              where i.staff_id = p_user and i.branch_id = b.id and a.status in ('booked', 'arrived')
                and tstzrange(i.starts_at, i.ends_at) && tstzrange(p_from, p_to)) then
    raise exception 'SL_TIME_OFF_BUSY';
  end if;
  insert into sl_time_off (branch_id, user_id, starts_at, ends_at, note) values (b.id, p_user, p_from, p_to, nullif(left(trim(coalesce(p_note, '')), 120), ''))
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.sl_time_off_add(uuid, uuid, timestamptz, timestamptz, text) from public, anon;
grant execute on function public.sl_time_off_add(uuid, uuid, timestamptz, timestamptz, text) to authenticated;

create or replace function public.sl_time_off_remove(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare t sl_time_off%rowtype;
begin
  select * into t from sl_time_off where id = p_id for update;
  if not found then raise exception 'SL_TIME_OFF_NOT_FOUND'; end if;
  perform _sl_need(t.branch_id, 'salon.hours');
  delete from sl_time_off where id = t.id;
end $function$;
revoke all on function public.sl_time_off_remove(uuid) from public, anon;
grant execute on function public.sl_time_off_remove(uuid) to authenticated;

-- 7. Citas: agendar, mover, cancelar, llegada, no vino, seña y cobro
-- p_items: [{product_id, staff_id, resource_id, starts_at}] en orden; sin starts_at, cada servicio empieza cuando termina el anterior.
create or replace function public.sl_book(p_branch uuid, p_customer uuid, p_name text, p_phone text, p_starts timestamptz, p_items jsonb,
  p_note text, p_waitlist uuid default null)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_cust uuid; v_id uuid; x jsonb; s sl_services%rowtype; pr products%rowtype; v_staff uuid; v_res uuid;
        v_from timestamptz; v_to timestamptz; v_pf timestamptz; v_pt timestamptz; v_cursor timestamptz := p_starts; v_err text; n int := 0;
        v_all boolean;
begin
  b := _sl_need(p_branch, 'salon.book');
  v_all := _sl_all(b.id);
  if p_starts is null or p_starts < now() - interval '1 hour' or p_starts > now() + interval '366 days' then raise exception 'SL_START'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 or jsonb_array_length(p_items) > 8 then
    raise exception 'SL_NO_SERVICES';
  end if;
  perform pg_advisory_xact_lock(hashtext('salon:' || b.id::text));
  v_cust := _sl_customer(b, p_customer, p_name, p_phone);
  insert into sl_appointments (branch_id, customer_id, starts_at, ends_at, note)
  values (b.id, v_cust, p_starts, p_starts + interval '5 minutes', nullif(left(trim(coalesce(p_note, '')), 300), ''))
  returning id into v_id;
  for x in select * from jsonb_array_elements(p_items) loop
    select * into s from sl_services where product_id = (x->>'product_id')::uuid and company_id = b.company_id and deleted_at is null;
    if not found then raise exception 'SL_SERVICE_NOT_FOUND'; end if;
    select * into pr from products where id = s.product_id;
    v_staff := (x->>'staff_id')::uuid;
    if v_staff is null or not _sl_staff_ok(b.id, v_staff) then raise exception 'SL_STAFF'; end if;
    if not v_all and v_staff <> auth.uid() then raise exception 'SL_NOT_YOURS'; end if;
    if exists (select 1 from sl_service_staff ss where ss.product_id = s.product_id and ss.branch_id = b.id)
       and not exists (select 1 from sl_service_staff ss where ss.product_id = s.product_id and ss.branch_id = b.id and ss.user_id = v_staff) then
      raise exception 'SL_STAFF_SERVICE';
    end if;
    v_from := coalesce((x->>'starts_at')::timestamptz, v_cursor);
    v_to := v_from + make_interval(mins => s.duration_min);
    v_pf := case when s.processing_start_min is not null then v_from + make_interval(mins => s.processing_start_min) end;
    v_pt := case when s.processing_start_min is not null then v_pf + make_interval(mins => s.processing_min) end;
    v_res := nullif(x->>'resource_id', '')::uuid;
    if s.resource_kind is not null then
      if v_res is null then
        v_res := _sl_free_resource(b.id, s.resource_kind, v_from, v_to, null);
        if v_res is null then raise exception 'SL_NO_RESOURCE'; end if;
      elsif not exists (select 1 from sl_resources r where r.id = v_res and r.branch_id = b.id and r.deleted_at is null
                          and lower(trim(r.kind)) = lower(trim(s.resource_kind))) then
        raise exception 'SL_RESOURCE_KIND';
      end if;
    elsif v_res is not null and not exists (select 1 from sl_resources r where r.id = v_res and r.branch_id = b.id and r.deleted_at is null) then
      raise exception 'SL_RESOURCE_NOT_FOUND';
    end if;
    v_err := _sl_item_problem(b.id, v_staff, v_res, v_from, v_to, v_pf, v_pt, null);
    if v_err is not null then raise exception '%', v_err; end if;
    insert into sl_items (branch_id, appointment_id, product_id, staff_id, resource_id, starts_at, ends_at, proc_from, proc_to, price, sort)
    values (b.id, v_id, s.product_id, v_staff, v_res, v_from, v_to, v_pf, v_pt, pr.unit_price, n);
    v_cursor := v_to;
    n := n + 1;
  end loop;
  update sl_appointments set starts_at = (select min(starts_at) from sl_items where appointment_id = v_id),
         ends_at = (select max(ends_at) from sl_items where appointment_id = v_id)
   where id = v_id;
  if p_waitlist is not null then
    update sl_waitlist set status = 'booked', appointment_id = v_id, updated_at = now()
     where id = p_waitlist and branch_id = b.id and status = 'waiting' and customer_id = v_cust;
    if not found then raise exception 'SL_WAITLIST_NOT_FOUND'; end if;
  end if;
  return v_id;
end $function$;
revoke all on function public.sl_book(uuid, uuid, text, text, timestamptz, jsonb, text, uuid) from public, anon;
grant execute on function public.sl_book(uuid, uuid, text, text, timestamptz, jsonb, text, uuid) to authenticated;

-- Mover una cita a otra hora (los servicios conservan su orden y su profesional)
create or replace function public.sl_move(p_appointment uuid, p_starts timestamptz)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare a sl_appointments%rowtype; v_delta interval; i record; v_err text;
begin
  a := _sl_appointment(p_appointment, 'salon.book');
  if a.status <> 'booked' then raise exception 'SL_NOT_BOOKED'; end if;
  if p_starts is null or p_starts < now() - interval '1 hour' or p_starts > now() + interval '366 days' then raise exception 'SL_START'; end if;
  perform pg_advisory_xact_lock(hashtext('salon:' || a.branch_id::text));
  v_delta := p_starts - a.starts_at;
  update sl_items set starts_at = starts_at + v_delta, ends_at = ends_at + v_delta, proc_from = proc_from + v_delta, proc_to = proc_to + v_delta
   where appointment_id = a.id;
  for i in select * from sl_items where appointment_id = a.id loop
    v_err := _sl_item_problem(a.branch_id, i.staff_id, i.resource_id, i.starts_at, i.ends_at, i.proc_from, i.proc_to, a.id);
    if v_err is not null then raise exception '%', v_err; end if;
  end loop;
  update sl_appointments set starts_at = starts_at + v_delta, ends_at = ends_at + v_delta where id = a.id;
end $function$;
revoke all on function public.sl_move(uuid, timestamptz) from public, anon;
grant execute on function public.sl_move(uuid, timestamptz) to authenticated;

-- Seña de la cita retenida (cancelación tarde o no vino): se cierra un pedido por la seña y se le aplica
create or replace function public._sl_keep_deposits(a public.sl_appointments, p_label text)
 returns numeric
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_dep numeric := _sl_deposit_total(a.id); v_order uuid; d record;
begin
  if v_dep <= 0 then return 0; end if;
  select * into b from branches where id = a.branch_id;
  v_order := _sl_order(b, a.customer_id, p_label || ' · ' || to_char(a.starts_at at time zone _sl_tz(a.branch_id), 'DD/MM/YYYY HH24:MI'), v_dep);
  for d in select sd.id, p.id as payment_id, p.amount from sl_deposits sd join payments p on p.id = sd.payment_id
            where sd.appointment_id = a.id and sd.status = 'held' loop
    perform _sl_allocate(v_order, d.payment_id, d.amount);
    update sl_deposits set status = 'kept' where id = d.id;
  end loop;
  return v_dep;
end $function$;
revoke all on function public._sl_keep_deposits(public.sl_appointments, text) from public, anon, authenticated;

-- Devuelve las señas de la cita (reverso del cobro en la caja donde se cobró)
create or replace function public._sl_refund_deposits(p_appointment uuid)
 returns numeric
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare p payments%rowtype; sd record; v_late boolean; v_total numeric := 0;
begin
  for sd in select d.id, d.payment_id from sl_deposits d where d.appointment_id = p_appointment and d.status = 'held' loop
    select * into p from payments where id = sd.payment_id;
    v_late := exists (select 1 from register_shifts where id = p.shift_id and status <> 'open');
    insert into payments (branch_id, customer_id, origin_type, shift_id, collected_by, method, amount, currency,
                          custody_status, reverses_payment_id, needs_review, review_note, collected_at)
    values (p.branch_id, p.customer_id, p.origin_type, p.shift_id, auth.uid(), p.method, -p.amount, p.currency,
            p.custody_status, p.id, v_late, case when v_late then 'Devolución de seña del salón después del cierre de caja' end, now());
    update sl_deposits set status = 'refunded' where id = sd.id;
    v_total := v_total + p.amount;
  end loop;
  return v_total;
end $function$;
revoke all on function public._sl_refund_deposits(uuid) from public, anon, authenticated;

-- Cancelar: dentro del plazo de la sucursal es cancelación tarde y la seña queda retenida; si no, se devuelve
create or replace function public.sl_cancel(p_appointment uuid, p_reason text)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare a sl_appointments%rowtype; c sl_settings%rowtype; v_late boolean; v_kept numeric := 0; v_refund numeric := 0;
begin
  a := _sl_appointment(p_appointment, 'salon.cancel');
  if a.status not in ('booked', 'arrived') then raise exception 'SL_NOT_BOOKED'; end if;
  c := _sl_cfg(a.branch_id);
  v_late := c.cancel_hours is not null and now() > a.starts_at - make_interval(hours => c.cancel_hours);
  if v_late then v_kept := _sl_keep_deposits(a, 'Seña retenida por cancelación tarde');
  else v_refund := _sl_refund_deposits(a.id); end if;
  update sl_appointments set status = 'cancelled', cancelled_at = now(), cancelled_by = auth.uid(), late_cancel = v_late,
         cancel_reason = nullif(left(trim(coalesce(p_reason, '')), 200), '')
   where id = a.id;
  return jsonb_build_object('late', v_late, 'deposit_kept', v_kept, 'deposit_refunded', v_refund);
end $function$;
revoke all on function public.sl_cancel(uuid, text) from public, anon;
grant execute on function public.sl_cancel(uuid, text) to authenticated;

-- Llegó el cliente: los servicios que piden consentimiento no se empiezan sin él
create or replace function public.sl_arrive(p_appointment uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare a sl_appointments%rowtype;
begin
  a := _sl_appointment(p_appointment, 'salon.checkin');
  if a.status <> 'booked' then raise exception 'SL_NOT_BOOKED'; end if;
  if (a.starts_at at time zone _sl_tz(a.branch_id))::date <> branch_today(a.branch_id) then raise exception 'SL_NOT_TODAY'; end if;
  if exists (select 1 from sl_items i join sl_services s on s.product_id = i.product_id where i.appointment_id = a.id and s.consent_required)
     and not _sl_has_consent(a.customer_id) then
    raise exception 'SL_CONSENT';
  end if;
  update sl_appointments set status = 'arrived', arrived_at = now() where id = a.id;
end $function$;
revoke all on function public.sl_arrive(uuid) from public, anon;
grant execute on function public.sl_arrive(uuid) to authenticated;

-- No vino: la cita ya empezó y el cliente no llegó; la seña queda retenida
create or replace function public.sl_no_show(p_appointment uuid)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare a sl_appointments%rowtype; v_kept numeric;
begin
  a := _sl_appointment(p_appointment, 'salon.no_show');
  if a.status <> 'booked' then raise exception 'SL_NOT_BOOKED'; end if;
  if a.starts_at > now() then raise exception 'SL_NOT_STARTED'; end if;
  v_kept := _sl_keep_deposits(a, 'Seña retenida por no presentarse');
  update sl_appointments set status = 'no_show' where id = a.id;
  return jsonb_build_object('deposit_kept', v_kept);
end $function$;
revoke all on function public.sl_no_show(uuid) from public, anon;
grant execute on function public.sl_no_show(uuid) to authenticated;

-- Seña: se cobra en la caja abierta de quien la recibe; p_uuid evita cobrarla dos veces
create or replace function public.sl_deposit_pay(p_appointment uuid, p_method payment_method, p_amount numeric, p_uuid uuid)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare a sl_appointments%rowtype; sh register_shifts%rowtype; v_pay uuid; v_total numeric;
begin
  if p_uuid is not null then
    select id into v_pay from payments where offline_uuid = p_uuid;
    if v_pay is not null then return v_pay; end if;
  end if;
  a := _sl_appointment(p_appointment, 'salon.deposit');
  if a.status not in ('booked', 'arrived') then raise exception 'SL_NOT_BOOKED'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Monto inválido'; end if;
  v_total := (select coalesce(sum(price), 0) from sl_items where appointment_id = a.id);
  if _sl_deposit_total(a.id) + p_amount > v_total + 0.004 then raise exception 'SL_DEPOSIT_EXCEEDS'; end if;
  sh := my_open_shift();
  if sh.id is null or sh.branch_id <> a.branch_id then raise exception 'Necesita un turno de caja abierto propio en esta sucursal'; end if;
  insert into payments (branch_id, customer_id, origin_type, shift_id, collected_by, method, amount, currency, custody_status, offline_uuid, collected_at)
  values (a.branch_id, a.customer_id, 'pos_counter', sh.id, auth.uid(), p_method, round(p_amount, 2),
          (select base_currency from companies where id = a.company_id),
          (case when p_method <> 'cash' then 'direct_to_account' else 'in_register' end)::custody_status, p_uuid, now())
  returning id into v_pay;
  insert into sl_deposits (branch_id, appointment_id, payment_id) values (a.branch_id, a.id, v_pay);
  return v_pay;
end $function$;
revoke all on function public.sl_deposit_pay(uuid, payment_method, numeric, uuid) from public, anon;
grant execute on function public.sl_deposit_pay(uuid, payment_method, numeric, uuid) to authenticated;

-- Descuenta del inventario lo que se usó cuando la cita no deja nada por cobrar (todo pagado con paquete o tarjeta)
create or replace function public._sl_consume(p_branch uuid, p_product uuid, p_qty numeric, p_appointment uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_wh uuid := default_warehouse(p_branch); pr products%rowtype; rc record;
begin
  select * into pr from products where id = p_product;
  if pr.track_stock then
    if v_wh is null then raise exception 'La sucursal no tiene almacén por defecto'; end if;
    perform post_stock(p_branch, v_wh, pr.id, -p_qty, 'sale', pr.cost, 'sl_appointments', p_appointment);
  end if;
  for rc in select r.ingredient_id, r.qty, p2.track_stock, p2.cost from recipes r join products p2 on p2.id = r.ingredient_id where r.product_id = p_product loop
    if rc.track_stock then
      if v_wh is null then raise exception 'La sucursal no tiene almacén por defecto'; end if;
      perform post_stock(p_branch, v_wh, rc.ingredient_id, -p_qty * rc.qty, 'recipe_consumption', rc.cost, 'sl_appointments', p_appointment);
    end if;
  end loop;
end $function$;
revoke all on function public._sl_consume(uuid, uuid, numeric, uuid) from public, anon, authenticated;

-- Cobrar la cita: arma la cuenta con sus servicios, los productos vendidos y la propina; descuenta la sesión del paquete,
-- el saldo de la tarjeta de regalo y la seña; deja las comisiones de cada profesional. La cuenta se cobra ahí mismo (sl_pay)
-- o en la caja.
--   p_items: [{id, price, client_package_id}] (sin precio: el de la cita; cambiarlo es un permiso aparte)
--   p_products: [{product_id, qty, staff_id}]
create or replace function public.sl_checkout(p_appointment uuid, p_items jsonb, p_products jsonb, p_tip numeric, p_tip_staff uuid,
  p_gift_code text, p_gift_amount numeric)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare a sl_appointments%rowtype; b branches%rowtype; c sl_settings%rowtype; v_today date; i record; x jsonb; v_price numeric;
        cp sl_client_packages%rowtype; g sl_gift_cards%rowtype; pr products%rowtype; v_lines jsonb := '[]'::jsonb; v_line jsonb;
        v_total numeric := 0; v_gift numeric := 0; v_left numeric; v_cut numeric; k int; v_order uuid; v_item uuid; v_pct numeric;
        v_tip numeric := round(coalesce(p_tip, 0), 2); v_tip_staff uuid; v_staff uuid; d record; v_dep numeric := 0; v_qty numeric;
begin
  a := _sl_appointment(p_appointment, 'salon.checkout');
  if a.status not in ('booked', 'arrived') then raise exception 'SL_NOT_BOOKED'; end if;
  select * into b from branches where id = a.branch_id;
  c := _sl_cfg(b.id);
  v_today := branch_today(b.id);
  if (a.starts_at at time zone _sl_tz(b.id))::date > v_today then raise exception 'SL_NOT_TODAY'; end if;
  if exists (select 1 from sl_items it join sl_services s on s.product_id = it.product_id where it.appointment_id = a.id and s.consent_required)
     and not _sl_has_consent(a.customer_id) then
    raise exception 'SL_CONSENT';
  end if;
  if p_items is not null and jsonb_typeof(p_items) <> 'array' then raise exception 'err.invalidData'; end if;
  if p_products is not null and (jsonb_typeof(p_products) <> 'array' or jsonb_array_length(p_products) > 50) then raise exception 'err.invalidData'; end if;

  -- Servicios de la cita
  for i in select it.*, pd.name, pd.tax_rate, s.commission_pct as service_pct,
                  (select ss.commission_pct from sl_service_staff ss where ss.product_id = it.product_id and ss.branch_id = it.branch_id and ss.user_id = it.staff_id) as staff_pct
             from sl_items it join products pd on pd.id = it.product_id join sl_services s on s.product_id = it.product_id
            where it.appointment_id = a.id order by it.sort, it.starts_at loop
    x := (select e from jsonb_array_elements(coalesce(p_items, '[]'::jsonb)) e where (e->>'id')::uuid = i.id);
    v_price := round(coalesce((x->>'price')::numeric, i.price), 2);
    if v_price < 0 then raise exception 'Precio inválido'; end if;
    if v_price <> i.price and not has_perm('salon.price', b.id) then raise exception 'PERM_DENIED'; end if;
    v_pct := coalesce(i.staff_pct, i.service_pct);
    if nullif(x->>'client_package_id', '') is not null then
      select * into cp from sl_client_packages where id = (x->>'client_package_id')::uuid for update;
      if not found or cp.customer_id <> a.customer_id or cp.product_id <> i.product_id or cp.company_id <> a.company_id then raise exception 'SL_PACKAGE'; end if;
      if cp.sessions_left <= 0 or cp.expires_on < v_today then raise exception 'SL_PACKAGE_USED'; end if;
      if _sl_balance(cp.order_id) > 0.004 then raise exception 'SL_PACKAGE_UNPAID'; end if;
      update sl_client_packages set sessions_left = sessions_left - 1 where id = cp.id;
      update sl_items set client_package_id = cp.id where id = i.id;
      v_lines := v_lines || jsonb_build_object('item', i.id, 'product', i.product_id, 'desc', left(i.name, 80) || ' · paquete', 'qty', 1,
                                               'price', 0, 'tax', i.tax_rate, 'kind', 'service', 'staff', i.staff_id,
                                               'base', cp.unit_value, 'pct', v_pct, 'service', true);
    else
      v_lines := v_lines || jsonb_build_object('item', i.id, 'product', i.product_id, 'desc', left(i.name, 80), 'qty', 1,
                                               'price', v_price, 'tax', i.tax_rate, 'kind', 'service', 'staff', i.staff_id,
                                               'base', v_price, 'pct', v_pct, 'service', true);
    end if;
    update sl_items set price = v_price where id = i.id;
  end loop;

  -- Productos vendidos en la cita, con el profesional que los vendió
  for x in select * from jsonb_array_elements(coalesce(p_products, '[]'::jsonb)) loop
    select * into pr from products where id = (x->>'product_id')::uuid and company_id = b.company_id and is_active and is_sellable
       and deleted_at is null and product_type in ('good', 'combo');
    if not found then raise exception 'Producto no disponible'; end if;
    v_qty := (x->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 or v_qty > 1000 then raise exception 'Cantidad inválida'; end if;
    v_staff := nullif(x->>'staff_id', '')::uuid;
    if v_staff is not null and not _sl_staff_ok(b.id, v_staff) then raise exception 'SL_STAFF'; end if;
    v_lines := v_lines || jsonb_build_object('product', pr.id, 'desc', left(pr.name, 80), 'qty', v_qty, 'price', pr.unit_price, 'tax', pr.tax_rate,
                                             'kind', 'product', 'staff', v_staff, 'base', round(v_qty * pr.unit_price, 2),
                                             'pct', c.product_commission_pct, 'service', false);
  end loop;

  -- Tarjeta de regalo: su saldo se descuenta de los servicios
  if nullif(trim(coalesce(p_gift_code, '')), '') is not null then
    select * into g from sl_gift_cards where code = upper(trim(p_gift_code)) and company_id = a.company_id for update;
    if not found then raise exception 'SL_GIFT_NOT_FOUND'; end if;
    if g.balance <= 0 or g.expires_on < v_today then raise exception 'SL_GIFT_EMPTY'; end if;
    if _sl_balance(g.order_id) > 0.004 then raise exception 'SL_GIFT_UNPAID'; end if;
    v_left := least(g.balance, coalesce(nullif(p_gift_amount, 0), g.balance),
                    (select coalesce(sum((l->>'price')::numeric), 0) from jsonb_array_elements(v_lines) l where (l->>'service')::boolean));
    if v_left <= 0 then raise exception 'SL_GIFT_NOTHING'; end if;
    v_gift := v_left;
    for k in 0 .. jsonb_array_length(v_lines) - 1 loop
      exit when v_left <= 0;
      v_line := v_lines->k;
      continue when not (v_line->>'service')::boolean or (v_line->>'price')::numeric <= 0;
      v_cut := least(v_left, (v_line->>'price')::numeric);
      v_lines := jsonb_set(v_lines, array[k::text], v_line || jsonb_build_object('price', (v_line->>'price')::numeric - v_cut,
                                                                              'desc', (v_line->>'desc') || ' · tarjeta de regalo'));
      v_left := v_left - v_cut;
    end loop;
    update sl_gift_cards set balance = balance - v_gift where id = g.id;
  end if;

  -- Propina: para el profesional que se indique (o el del primer servicio)
  if v_tip < 0 then raise exception 'Monto inválido'; end if;
  if v_tip > 0 then
    if not has_perm('salon.tips', b.id) then raise exception 'PERM_DENIED'; end if;
    v_tip_staff := coalesce(p_tip_staff, (select staff_id from sl_items where appointment_id = a.id order by sort, starts_at limit 1));
    if not exists (select 1 from sl_items where appointment_id = a.id and staff_id = v_tip_staff) then raise exception 'SL_STAFF'; end if;
  end if;

  v_total := (select coalesce(sum(round((l->>'qty')::numeric * (l->>'price')::numeric, 2)), 0) from jsonb_array_elements(v_lines) l) + v_tip;
  v_dep := _sl_deposit_total(a.id);
  if v_dep > v_total + 0.004 then raise exception 'SL_DEPOSIT_EXCEEDS'; end if;

  if v_total > 0 then
    insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, notes, tip_amount)
    values (b.id, a.customer_id, auth.uid(), 'cash', (select base_currency from companies where id = b.company_id), 'counter',
            'Cita · ' || to_char(a.starts_at at time zone _sl_tz(b.id), 'DD/MM/YYYY HH24:MI'), v_tip)
    returning id into v_order;
    for v_line in select * from jsonb_array_elements(v_lines) loop
      insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate, item_kind, technician_id)
      values (b.org_id, v_order, (v_line->>'product')::uuid, v_line->>'desc', (v_line->>'qty')::numeric, (v_line->>'price')::numeric,
              coalesce((v_line->>'tax')::numeric, 0), v_line->>'kind', nullif(v_line->>'staff', '')::uuid)
      returning id into v_item;
      if v_line ? 'item' then update sl_items set order_item_id = v_item where id = (v_line->>'item')::uuid; end if;
    end loop;
    update orders set status = 'confirmed' where id = v_order;
    for d in select sd.id, p.id as payment_id, p.amount from sl_deposits sd join payments p on p.id = sd.payment_id
              where sd.appointment_id = a.id and sd.status = 'held' loop
      if _sl_allocate(v_order, d.payment_id, d.amount) > 0.004 then raise exception 'SL_DEPOSIT_EXCEEDS'; end if;
      update sl_deposits set status = 'applied' where id = d.id;
    end loop;
  else
    -- Nada por cobrar: igual se descuenta del inventario lo que se usó
    for v_line in select * from jsonb_array_elements(v_lines) loop
      perform _sl_consume(b.id, (v_line->>'product')::uuid, (v_line->>'qty')::numeric, a.id);
    end loop;
  end if;
  if g.id is not null then
    insert into sl_gift_uses (branch_id, gift_card_id, appointment_id, order_id, amount) values (b.id, g.id, a.id, v_order, v_gift);
  end if;

  -- Comisiones de cada profesional
  insert into sl_commissions (branch_id, appointment_id, order_id, staff_id, kind, description, base, pct, amount, earned_on)
  select b.id, a.id, v_order, (l->>'staff')::uuid, l->>'kind', l->>'desc', (l->>'base')::numeric, (l->>'pct')::numeric,
         round((l->>'base')::numeric * (l->>'pct')::numeric / 100, 2), v_today
    from jsonb_array_elements(v_lines) l
   where nullif(l->>'staff', '') is not null and (l->>'pct')::numeric > 0 and (l->>'base')::numeric > 0;
  if v_tip > 0 then
    insert into sl_commissions (branch_id, appointment_id, order_id, staff_id, kind, description, base, pct, amount, earned_on)
    values (b.id, a.id, v_order, v_tip_staff, 'tip', 'Propina', v_tip, 100, v_tip, v_today);
  end if;
  update sl_appointments set status = 'done', done_at = now(), order_id = v_order, arrived_at = coalesce(arrived_at, now()) where id = a.id;
  return jsonb_build_object('order_id', v_order, 'total', v_total, 'deposit', v_dep, 'gift', v_gift,
                            'balance', case when v_order is not null then _sl_balance(v_order) else 0 end);
end $function$;
revoke all on function public.sl_checkout(uuid, jsonb, jsonb, numeric, uuid, text, numeric) from public, anon;
grant execute on function public.sl_checkout(uuid, jsonb, jsonb, numeric, uuid, text, numeric) to authenticated;

-- Cobrar en la caja propia, desde la agenda, una cuenta de belleza: la de una cita (permiso "Cobrar la cita"), la de un
-- paquete (permiso "Vender paquetes") o la de una tarjeta de regalo (permiso "Vender tarjetas de regalo"). Lo que no se
-- cobre aquí queda para cobrar en la caja.
create or replace function public.sl_pay(p_order uuid, p_method payment_method, p_amount numeric, p_uuid uuid)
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
  if not found or o.status <> 'confirmed' then raise exception 'SL_NOT_FOUND'; end if;
  select branch_id, 'salon.checkout' into v_branch, v_perm from sl_appointments where order_id = o.id;
  if v_branch is null then select branch_id, 'salon.packages' into v_branch, v_perm from sl_client_packages where order_id = o.id; end if;
  if v_branch is null then select branch_id, 'salon.gift_cards' into v_branch, v_perm from sl_gift_cards where order_id = o.id; end if;
  if v_branch is null then raise exception 'SL_NOT_FOUND'; end if;
  perform _sl_need(v_branch, v_perm);
  if p_amount is null or p_amount <= 0 then raise exception 'Monto inválido'; end if;
  if round(p_amount, 2) > _sl_balance(o.id) + 0.004 then raise exception 'El monto excede la deuda pendiente'; end if;
  sh := my_open_shift();
  if sh.id is null or sh.branch_id <> v_branch then raise exception 'Necesita un turno de caja abierto propio en esta sucursal'; end if;
  insert into payments (branch_id, customer_id, origin_type, shift_id, collected_by, method, amount, currency, custody_status, offline_uuid, collected_at)
  values (v_branch, o.customer_id, 'pos_counter', sh.id, auth.uid(), p_method, round(p_amount, 2), o.currency,
          (case when p_method <> 'cash' then 'direct_to_account' else 'in_register' end)::custody_status, p_uuid, now())
  returning id into v_pay;
  if _sl_allocate(o.id, v_pay, round(p_amount, 2)) > 0.004 then raise exception 'El monto excede la deuda pendiente'; end if;
  return v_pay;
end $function$;
revoke all on function public.sl_pay(uuid, payment_method, numeric, uuid) from public, anon;
grant execute on function public.sl_pay(uuid, payment_method, numeric, uuid) to authenticated;
