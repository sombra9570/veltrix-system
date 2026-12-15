-- Servicio técnico, fase 2, punto 2 (aprobado por el usuario, 15 dic):
-- validación del IMEI (dígito verificador) y aviso de IMEI ya registrado, con orden abierta o a nombre de otro cliente.
-- Solo el perfil 'devices' (servicio técnico): el taller mecánico sigue igual.
--   * _imei_valid: 15 dígitos y el último cuadra (algoritmo de Luhn).
--   * _wo_identifier: regla única para limpiar el IMEI / serie (y la placa) y rechazar un IMEI mal escrito (WO_IMEI).
--   * wo_identifier_check: lo que la recepción ve mientras escribe (IMEI válido, ya registrado, de quién, orden abierta).
--   * wo_create: un equipo de otro dueño solo se recibe si se confirma el cambio (WO_OTHER_OWNER)
--     y la persona tiene el permiso nuevo 'workshop.owner_change'.

-- IMEI: 15 dígitos con dígito verificador (Luhn)
create or replace function public._imei_valid(p text)
returns boolean
language sql immutable set search_path to 'public'
as $$
  select coalesce(p ~ '^\d{15}$', false) and (
    select sum(case when i % 2 = 1 then (d * 2) / 10 + (d * 2) % 10 else d end) % 10 = 0
      from (select substr(reverse(p), i + 1, 1)::int as d, i from generate_series(0, 14) i) x);
$$;
revoke all on function public._imei_valid(text) from public, anon, authenticated;

-- Identificador limpio: sin espacios y en mayúsculas. En celulares (servicio técnico, tipo 'device'),
-- si es solo números (con o sin guiones o puntos) es un IMEI y debe ser válido; si lleva letras es un número de serie.
create or replace function public._wo_identifier(p_ident text, p_company uuid, p_kind text)
returns text
language plpgsql stable security definer set search_path to 'public'
as $$
declare v text := upper(regexp_replace(trim(coalesce(p_ident, '')), '\s+', '', 'g')); n text;
begin
  if v = '' then return null; end if;
  if p_kind = 'device' and _workshop_profile(p_company) = 'devices' then
    n := regexp_replace(v, '[-./]', '', 'g');
    if n ~ '^\d+$' then
      if not _imei_valid(n) then raise exception 'WO_IMEI'; end if;
      return n;
    end if;
  end if;
  return v;
end $$;
revoke all on function public._wo_identifier(text, uuid, text) from public, anon, authenticated;

-- Permiso nuevo: recibir un equipo que figura a nombre de otro cliente (cambio de dueño)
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
    'workshop.diag_fee', 'workshop.decline', 'workshop.tests', 'workshop.owner_change'];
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
      'workshop.owner_change')
    when p_role = 'technician' then p_key in ('workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor', 'workshop.progress', 'workshop.tests')
    when p_role = 'cashier' then p_key in ('workshop.invoice', 'workshop.deliver', 'workshop.advance')
    when p_role = 'storekeeper' then p_key in ('workshop.parts_order', 'workshop.parts_receive')
    else false end;
$function$;

-- Lo que la recepción ve mientras escribe el IMEI / serie
create or replace function public.wo_identifier_check(p_branch uuid, p_identifier text, p_kind text, p_customer uuid)
returns jsonb
language plpgsql stable security definer set search_path to 'public'
as $$
declare b branches%rowtype; v text; a assets%rowtype; w work_orders%rowtype;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_work_shop(b.id) then raise exception 'Sin permiso'; end if;
  if not has_perm('workshop.create', b.id) then raise exception 'PERM_DENIED'; end if;
  begin
    v := _wo_identifier(p_identifier, b.company_id, p_kind);
  exception when raise_exception then
    if sqlerrm = 'WO_IMEI' then return jsonb_build_object('imei', 'bad'); end if;
    raise;
  end;
  if v is null then return jsonb_build_object('imei', null); end if;
  select * into a from assets where company_id = b.company_id and deleted_at is null and upper(identifier) = v
   order by created_at desc limit 1;
  if found then
    select * into w from work_orders where asset_id = a.id and status not in ('delivered', 'cancelled')
     order by received_at desc limit 1;
  end if;
  return jsonb_build_object(
    'identifier', v,
    'imei', case when _imei_valid(v) then 'ok' end,
    'asset', case when a.id is not null then jsonb_build_object('id', a.id, 'kind', a.kind, 'brand', a.brand, 'model', a.model,
      'owner', (select name from customers where id = a.customer_id),
      'same_owner', p_customer is not null and a.customer_id = p_customer) end,
    'open', case when w.id is not null then jsonb_build_object('id', w.id, 'status', w.status, 'received_at', w.received_at) end);
end $$;
revoke all on function public.wo_identifier_check(uuid, text, text, uuid) from public, anon;
grant execute on function public.wo_identifier_check(uuid, text, text, uuid) to authenticated;

-- Recepción: mismo flujo, con el identificador por la regla única y el cambio de dueño confirmado
drop function if exists public.wo_create(uuid, uuid, text, text, uuid, public.asset_kind, text, text, text, integer, text, integer, text, uuid,
  timestamptz, jsonb, text, text, uuid, uuid);

CREATE OR REPLACE FUNCTION public.wo_create(p_branch uuid, p_customer uuid, p_customer_name text, p_customer_phone text, p_asset uuid, p_kind asset_kind, p_brand text, p_model text, p_identifier text, p_year integer, p_color text, p_odometer integer, p_problem text, p_technician uuid DEFAULT NULL::uuid, p_promised_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_checklist jsonb DEFAULT '{}'::jsonb, p_accessories text DEFAULT NULL::text, p_unlock_code text DEFAULT NULL::text, p_warranty_of uuid DEFAULT NULL::uuid, p_appointment uuid DEFAULT NULL::uuid, p_owner_change boolean DEFAULT false)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare b branches%rowtype; v_cust uuid; v_asset uuid; v_owner uuid; v_order uuid; v_wo uuid; v_cur char(3); v_ident text; prev work_orders%rowtype;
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
  end if;

  -- Vehículo o equipo: el elegido, el que ya tiene esa placa / IMEI en la empresa o uno nuevo
  if p_asset is not null then
    select id, customer_id into v_asset, v_owner from assets where id = p_asset and company_id = b.company_id and deleted_at is null;
    if v_asset is null then raise exception 'Vehículo inexistente'; end if;
  else
    v_ident := _wo_identifier(p_identifier, b.company_id, coalesce(p_kind, 'other')::text);
    if v_ident is not null then
      select id, customer_id into v_asset, v_owner from assets where company_id = b.company_id and deleted_at is null and upper(identifier) = v_ident
       order by created_at desc limit 1;
    end if;
  end if;

  -- Servicio técnico: un equipo a nombre de otro cliente solo se recibe confirmando el cambio de dueño
  if v_asset is not null and v_owner is not null and v_owner is distinct from v_cust and _workshop_profile(b.company_id) = 'devices' then
    if not coalesce(p_owner_change, false) then raise exception 'WO_OTHER_OWNER'; end if;
    if not has_perm('workshop.owner_change', b.id) then raise exception 'PERM_DENIED'; end if;
  end if;

  if v_cust is null then
    insert into customers (branch_id, name, phone, created_by)
    values (b.id, trim(p_customer_name), nullif(trim(coalesce(p_customer_phone, '')), ''), auth.uid())
    returning id into v_cust;
  end if;

  if v_asset is not null then
    update assets set customer_id = v_cust,
           year = coalesce(p_year, year), color = coalesce(nullif(trim(coalesce(p_color, '')), ''), color)
     where id = v_asset;
  elsif v_ident is not null or coalesce(trim(p_brand), '') <> '' or coalesce(trim(p_model), '') <> '' then
    -- El tipo debe ser de los del rubro de la empresa
    if not (coalesce(p_kind, 'other')::text = any(_workshop_kinds(b.company_id))) then raise exception 'WO_KIND'; end if;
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
end $function$;
revoke all on function public.wo_create(uuid, uuid, text, text, uuid, public.asset_kind, text, text, text, integer, text, integer, text, uuid,
  timestamptz, jsonb, text, text, uuid, uuid, boolean) from public, anon;
grant execute on function public.wo_create(uuid, uuid, text, text, uuid, public.asset_kind, text, text, text, integer, text, integer, text, uuid,
  timestamptz, jsonb, text, text, uuid, uuid, boolean) to authenticated;
