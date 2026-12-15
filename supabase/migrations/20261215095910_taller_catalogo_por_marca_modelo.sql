-- Catálogo de trabajos: los paquetes de servicio pueden ser para una marca o un modelo (p. ej. "Cambio de pantalla · Samsung · Galaxy A52").
-- Sin marca = sirve para todos. La regla de cuál sirve para cada equipo vive SOLO aquí (_wo_package_fit).
alter table public.workshop_packages add column if not exists brand text, add column if not exists model text;
alter table public.workshop_packages drop constraint if exists workshop_packages_model_needs_brand;
alter table public.workshop_packages add constraint workshop_packages_model_needs_brand check (model is null or brand is not null);

create or replace function public._norm_label(p text) returns text
language sql immutable set search_path to 'public' as $$
  select nullif(lower(regexp_replace(trim(coalesce(p, '')), '\s+', ' ', 'g')), '')
$$;

-- 0 = no sirve, 1 = general, 2 = de la marca, 3 = del modelo
create or replace function public._wo_package_fit(k workshop_packages, a assets) returns int
language sql stable set search_path to 'public' as $$
  select case
    when k.brand is null then 1
    when a.id is null or _norm_label(a.brand) is null then 0
    when _norm_label(k.brand) <> _norm_label(a.brand) then 0
    when k.model is null then 2
    when _norm_label(k.model) = _norm_label(a.model) then 3
    else 0 end
$$;

create or replace function public._wo_package_json(k workshop_packages) returns jsonb
language sql stable set search_path to 'public' as $$
  select jsonb_build_object('id', k.id, 'name', k.name, 'brand', k.brand, 'model', k.model,
    'labor_desc', k.labor_desc, 'labor_price', k.labor_price, 'std_hours', k.std_hours,
    'items', (select coalesce(jsonb_agg(jsonb_build_object('product_id', p.id, 'name', p.name, 'qty', (x->>'qty')::numeric,
                'price', p.unit_price)), '[]'::jsonb)
                from jsonb_array_elements(k.items) x join products p on p.id = (x->>'product_id')::uuid and p.deleted_at is null),
    'total', k.labor_price + coalesce((select sum(p.unit_price * (x->>'qty')::numeric) from jsonb_array_elements(k.items) x
                                         join products p on p.id = (x->>'product_id')::uuid and p.deleted_at is null), 0))
$$;

-- Lista completa (pestaña del catálogo)
create or replace function public.wo_packages(p_branch uuid) returns jsonb
language sql stable security definer set search_path to 'public' as $$
  select case when can_work_shop(p_branch) then
    (select coalesce(jsonb_agg(_wo_package_json(k) order by k.brand nulls first, k.model nulls first, k.name), '[]'::jsonb)
       from workshop_packages k where k.company_id = (select company_id from branches where id = p_branch) and k.is_active)
  else '[]'::jsonb end;
$$;

-- En la orden: solo los que sirven para su equipo; primero los del modelo, luego los de la marca, luego los generales
create or replace function public.wo_packages_for(p_wo uuid) returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
declare w work_orders%rowtype; a assets%rowtype;
begin
  select * into w from work_orders where id = p_wo;
  if not found or not can_work_shop(w.branch_id) then return '[]'::jsonb; end if;
  select * into a from assets where id = w.asset_id;
  return (select coalesce(jsonb_agg(_wo_package_json(k) || jsonb_build_object('fit', z.f) order by z.f desc, k.name), '[]'::jsonb)
            from workshop_packages k cross join lateral (select _wo_package_fit(k, a) f) z
           where k.company_id = w.company_id and k.is_active and z.f > 0);
end $$;

drop function if exists public.wo_package_save(uuid, uuid, text, text, numeric, numeric, jsonb);
create or replace function public.wo_package_save(p_id uuid, p_branch uuid, p_name text, p_brand text, p_model text, p_labor_desc text,
  p_labor_price numeric, p_std_hours numeric, p_items jsonb) returns uuid
language plpgsql security definer set search_path to 'public' as $$
declare b branches%rowtype; v_id uuid; it jsonb; v_brand text := nullif(left(trim(coalesce(p_brand, '')), 60), '');
        v_model text := nullif(left(trim(coalesce(p_model, '')), 80), '');
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_work_shop(b.id) or not has_perm('workshop.packages', b.id) then raise exception 'PERM_DENIED'; end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'Indique el nombre'; end if;
  if v_model is not null and v_brand is null then raise exception 'WO_PKG_BRAND'; end if;
  if p_labor_price is null or p_labor_price < 0 or (p_std_hours is not null and p_std_hours < 0) then raise exception 'Precio inválido'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' then raise exception 'Agregue productos'; end if;
  for it in select * from jsonb_array_elements(p_items) loop
    if coalesce((it->>'qty')::numeric, 0) <= 0 or not exists (select 1 from products where id = (it->>'product_id')::uuid and company_id = b.company_id and deleted_at is null) then
      raise exception 'Producto inválido';
    end if;
  end loop;
  if jsonb_array_length(p_items) = 0 and p_labor_price = 0 and coalesce(trim(p_labor_desc), '') = '' then raise exception 'WO_NO_LINES'; end if;
  if exists (select 1 from workshop_packages k where k.company_id = b.company_id and k.is_active and k.id is distinct from p_id
               and _norm_label(k.name) = _norm_label(p_name)
               and _norm_label(k.brand) is not distinct from _norm_label(v_brand)
               and _norm_label(k.model) is not distinct from _norm_label(v_model)) then
    raise exception 'WO_PKG_DUP';
  end if;
  if p_id is null then
    insert into workshop_packages (org_id, company_id, name, brand, model, labor_desc, labor_price, std_hours, items, created_by)
    values (b.org_id, b.company_id, left(trim(p_name), 120), v_brand, v_model, nullif(left(trim(coalesce(p_labor_desc, '')), 200), ''),
            round(p_labor_price, 2), p_std_hours, p_items, auth.uid()) returning id into v_id;
  else
    update workshop_packages set name = left(trim(p_name), 120), brand = v_brand, model = v_model,
           labor_desc = nullif(left(trim(coalesce(p_labor_desc, '')), 200), ''),
           labor_price = round(p_labor_price, 2), std_hours = p_std_hours, items = p_items, updated_at = now()
     where id = p_id and company_id = b.company_id and is_active returning id into v_id;
    if v_id is null then raise exception 'Paquete inexistente'; end if;
  end if;
  return v_id;
end $$;

-- Agregar a la orden: solo si sirve para el equipo de la orden
create or replace function public.wo_add_package(p_wo uuid, p_package uuid) returns void
language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype; k workshop_packages%rowtype; a assets%rowtype; it jsonb;
begin
  w := _wo_for(p_wo, 'workshop.add_parts');
  if not has_perm('workshop.add_labor', w.branch_id) then raise exception 'PERM_DENIED'; end if;
  select * into k from workshop_packages where id = p_package and is_active
     and company_id = (select company_id from branches where id = w.branch_id);
  if not found then raise exception 'Paquete inexistente'; end if;
  select * into a from assets where id = w.asset_id;
  if _wo_package_fit(k, a) = 0 then raise exception 'WO_PKG_FIT'; end if;
  for it in select * from jsonb_array_elements(k.items) loop
    perform _wo_insert_line(w, (it->>'product_id')::uuid, null, (it->>'qty')::numeric, null);
  end loop;
  if k.labor_price > 0 or k.labor_desc is not null then
    perform _wo_insert_line(w, null, coalesce(k.labor_desc, k.name), 1,
                            case when w.warranty_of is not null then 0 else k.labor_price end, k.std_hours);
  end if;
end $$;

revoke all on function public._norm_label(text), public._wo_package_fit(workshop_packages, assets), public._wo_package_json(workshop_packages) from public, anon, authenticated;
revoke all on function public.wo_packages_for(uuid), public.wo_package_save(uuid, uuid, text, text, text, text, numeric, numeric, jsonb) from public, anon;
grant execute on function public.wo_packages_for(uuid), public.wo_package_save(uuid, uuid, text, text, text, text, numeric, numeric, jsonb) to authenticated;
