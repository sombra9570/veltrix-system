-- Taller: los tipos de lo que entra al taller salen del rubro de la empresa (decisión del usuario, 14 dic).
-- Taller mecánico: solo automotores. Reparación técnica y los demás rubros con taller: celular, equipo, otro.
-- Una sola lista (_workshop_kinds); la pantalla la pide con workshop_kinds y wo_create la hace cumplir.

create or replace function public._workshop_kinds(p_company uuid)
returns text[]
language sql stable security definer set search_path to 'public'
as $$
  select case
    when (select 'mechanic' = any(business_categories) from companies where id = p_company)
      then array['vehicle', 'pickup', 'suv', 'motorcycle', 'truck', 'dump_truck', 'bus', 'minibus']
    else array['device', 'equipment', 'other'] end;
$$;
revoke all on function public._workshop_kinds(uuid) from public, anon, authenticated;

create or replace function public.workshop_kinds(p_branch uuid)
returns text[]
language plpgsql stable security definer set search_path to 'public'
as $$
declare v_company uuid;
begin
  if not can_work_shop(p_branch) then raise exception 'Sin permiso'; end if;
  select company_id into v_company from branches where id = p_branch;
  return _workshop_kinds(v_company);
end $$;
revoke all on function public.workshop_kinds(uuid) from public, anon;
grant execute on function public.workshop_kinds(uuid) to authenticated;

CREATE OR REPLACE FUNCTION public.wo_create(p_branch uuid, p_customer uuid, p_customer_name text, p_customer_phone text, p_asset uuid, p_kind asset_kind, p_brand text, p_model text, p_identifier text, p_year integer, p_color text, p_odometer integer, p_problem text, p_technician uuid DEFAULT NULL::uuid, p_promised_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_checklist jsonb DEFAULT '{}'::jsonb, p_accessories text DEFAULT NULL::text, p_unlock_code text DEFAULT NULL::text, p_warranty_of uuid DEFAULT NULL::uuid, p_appointment uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
