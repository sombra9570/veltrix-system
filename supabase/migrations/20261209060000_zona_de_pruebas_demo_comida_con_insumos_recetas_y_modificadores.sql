-- Demos de Restaurante y Comida rápida: insumos con existencia, recetas y modificadores de ejemplo,
-- para poder probar el flujo completo (mesa → cocina → cobro → descuento de insumos).
create or replace function public.admin_demo_seed_comida(p_org uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare o organizations%rowtype; v_company uuid; v_branch uuid; v_wh uuid; v_cat uuid; r record; v_pid uuid; v_g uuid; v_n int := 0; blob text; rec text;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  select * into o from organizations where id = p_org and is_demo;
  if not found then raise exception 'Solo los negocios de demostración'; end if;
  if o.demo_niche not in ('restaurant', 'fast_food') then return; end if;
  if exists (select 1 from products where org_id = p_org and product_type = 'ingredient' and deleted_at is null) then return; end if;
  select id into v_company from companies where org_id = p_org and deleted_at is null order by created_at limit 1;
  select id into v_branch from branches where org_id = p_org and deleted_at is null order by created_at limit 1;
  select id into v_wh from warehouses where branch_id = v_branch and deleted_at is null order by is_default desc limit 1;
  select id into v_cat from product_categories where org_id = p_org and company_id = v_company order by position limit 1;

  blob := case o.demo_niche
    when 'restaurant' then $b$Carne de res|kg|55
Arroz|kg|9
Papa|kg|5
Huevo|unidad|1.2
Maní molido|kg|30
Fruta para jugo|kg|12
Café molido|kg|90
Harina de trigo|kg|7$b$
    else $b$Carne molida|kg|45
Pan de hamburguesa|unidad|1.5
Queso laminado|kg|40
Papa|kg|5
Pollo|kg|22
Aceite|l|16
Gaseosa botella|unidad|6$b$ end;

  for r in select split_part(l, '|', 1) nm, split_part(l, '|', 2) un, split_part(l, '|', 3)::numeric cost
             from regexp_split_to_table(blob, E'\n') l loop
    v_n := v_n + 1;
    insert into products (org_id, company_id, sku, name, unit_price, currency, category_id, product_type, track_stock, unit, cost, is_sellable, min_stock)
    values (p_org, v_company, 'DEMO-I' || lpad(v_n::text, 2, '0'), r.nm, 0, 'BOB', v_cat, 'ingredient', v_wh is not null, r.un, r.cost, false, 5)
    returning id into v_pid;
    if v_wh is not null then
      insert into stock_movements (org_id, company_id, branch_id, warehouse_id, product_id, movement_type, qty, unit_cost, note)
      values (p_org, v_company, v_branch, v_wh, v_pid, 'initial', 30, r.cost, 'Existencia inicial de demostración');
    end if;
  end loop;

  -- Receta: plato|insumo|cantidad por porción
  rec := case o.demo_niche
    when 'restaurant' then $b$Silpancho|Carne de res|0.15
Silpancho|Arroz|0.12
Silpancho|Papa|0.2
Silpancho|Huevo|1
Pique macho|Carne de res|0.25
Pique macho|Papa|0.25
Pique macho|Huevo|1
Sopa de maní|Maní molido|0.06
Sopa de maní|Papa|0.15
Milanesa|Carne de res|0.18
Milanesa|Harina de trigo|0.03
Milanesa|Arroz|0.12
Jugo natural|Fruta para jugo|0.25
Café|Café molido|0.02$b$
    else $b$Hamburguesa clásica|Carne molida|0.12
Hamburguesa clásica|Pan de hamburguesa|1
Hamburguesa clásica|Queso laminado|0.02
Hamburguesa doble|Carne molida|0.24
Hamburguesa doble|Pan de hamburguesa|1
Hamburguesa doble|Queso laminado|0.04
Salchipapa|Papa|0.3
Salchipapa|Aceite|0.05
Pollo broaster|Pollo|0.35
Pollo broaster|Aceite|0.05
Papas fritas|Papa|0.25
Papas fritas|Aceite|0.04
Gaseosa|Gaseosa botella|1$b$ end;
  insert into recipes (org_id, product_id, ingredient_id, qty)
  select p_org, d.id, i.id, split_part(l, '|', 3)::numeric
    from regexp_split_to_table(rec, E'\n') l
    join products d on d.org_id = p_org and d.deleted_at is null and d.product_type <> 'ingredient' and d.name = split_part(l, '|', 1)
    join products i on i.org_id = p_org and i.deleted_at is null and i.product_type = 'ingredient' and i.name = split_part(l, '|', 2)
  on conflict (product_id, ingredient_id) do nothing;

  -- Modificadores
  if o.demo_niche = 'restaurant' then
    insert into modifier_groups (org_id, company_id, name, min_select, max_select, sort) values (p_org, v_company, 'Extras', 0, 0, 1) returning id into v_g;
    insert into modifier_options (org_id, group_id, name, price_delta, sort) values
      (p_org, v_g, 'Sin cebolla', 0, 1), (p_org, v_g, 'Huevo extra', 4, 2), (p_org, v_g, 'Porción de arroz extra', 5, 3);
    insert into product_modifier_groups (org_id, product_id, group_id)
    select p_org, id, v_g from products where org_id = p_org and deleted_at is null and name in ('Silpancho', 'Pique macho', 'Milanesa');
  else
    insert into modifier_groups (org_id, company_id, name, min_select, max_select, sort) values (p_org, v_company, 'Extras', 0, 0, 1) returning id into v_g;
    insert into modifier_options (org_id, group_id, name, price_delta, sort) values
      (p_org, v_g, 'Sin cebolla', 0, 1), (p_org, v_g, 'Queso extra', 3, 2), (p_org, v_g, 'Salsa picante', 0, 3);
    insert into product_modifier_groups (org_id, product_id, group_id)
    select p_org, id, v_g from products where org_id = p_org and deleted_at is null and name in ('Hamburguesa clásica', 'Hamburguesa doble', 'Salchipapa');
  end if;
end $function$;
revoke all on function public.admin_demo_seed_comida(uuid) from public, anon;
grant execute on function public.admin_demo_seed_comida(uuid) to authenticated;

create or replace function public.admin_demo_create(p_niche text, p_label text, p_kind text, p_modules text[])
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_org uuid; v_company uuid; v_branch uuid; v_plan uuid; m text; v_mods text[]; v_sc int;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  select id into v_org from organizations where is_demo and demo_niche = p_niche and deleted_at is null;
  if v_org is not null then
    if not exists (select 1 from customers where org_id = v_org) then perform admin_demo_seed(v_org); end if;
    perform admin_demo_seed_comida(v_org);
    return v_org;
  end if;

  if p_kind not in ('products', 'services') or coalesce(trim(p_label), '') = '' then raise exception 'Rubro de demostración inválido'; end if;
  v_mods := array(select distinct x from unnest(p_modules || array['finance']) x
                   where x in ('retail','inventory','purchasing','finance','restaurant','workshop','field_collection','distribution','hr'));
  if array_length(v_mods, 1) is null then raise exception 'Rubro de demostración inválido'; end if;

  select id into v_plan from plans where is_active order by price_usd desc limit 1;
  if 'field_collection' = any(v_mods) and p_niche in ('collections', 'microfinance') then
    select manager_after_collectors + 1 into v_sc from street_plan where id;
  end if;

  insert into organizations (name, billing_email, plan_id, subscription_status, is_demo, demo_niche, street_collectors, uses_credit, onboarding)
  values ('Demo · ' || p_label, 'demo-' || p_niche || '@veltrix.invalid', v_plan, 'active', true, p_niche, v_sc, 'field_collection' = any(v_mods) or p_niche = 'credit_sales',
          jsonb_build_object('categories', jsonb_build_array(p_niche), 'sells', p_kind))
  returning id into v_org;
  insert into companies (org_id, legal_name, country_code, base_currency, business_type, business_categories, business_sector, created_by)
  values (v_org, 'Demo · ' || p_label, 'BO', 'BOB', p_kind, array[p_niche], 'standard', auth.uid()) returning id into v_company;
  foreach m in array v_mods loop insert into org_modules (org_id, module) values (v_org, m) on conflict do nothing; end loop;
  insert into branches (org_id, company_id, code, name) values (v_org, v_company, 'PRI', case when v_sc is not null then 'Sucursal Principal' else 'Casa matriz' end) returning id into v_branch;
  insert into cash_registers (org_id, company_id, branch_id, name) values (v_org, v_company, v_branch, 'Caja 01');
  if 'inventory' = any(v_mods) then
    insert into warehouses (org_id, company_id, branch_id, name, is_default) values (v_org, v_company, v_branch, 'Almacén principal', true);
  end if;
  perform admin_demo_seed(v_org);
  perform admin_demo_seed_comida(v_org);
  return v_org;
end $function$;
