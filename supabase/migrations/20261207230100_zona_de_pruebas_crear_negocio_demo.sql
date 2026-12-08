-- Crea (una sola vez por rubro) el negocio de demostración. Solo el superadmin.
-- Rubros: collections (cobranza en calle), restaurant, clothing (tienda), mechanic (taller).
create or replace function public.admin_demo_create(p_niche text) returns uuid
language plpgsql security definer set search_path to 'public' as $$
declare v_org uuid; v_company uuid; v_branch uuid; v_plan uuid; m text; v_mods text[]; v_type text; v_name text; v_sc int;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  select id into v_org from organizations where is_demo and demo_niche = p_niche and deleted_at is null;
  if v_org is not null then return v_org; end if;

  select case p_niche
      when 'collections' then array['field_collection','finance']
      when 'restaurant'  then array['restaurant','inventory','purchasing','finance']
      when 'clothing'    then array['retail','inventory','purchasing','finance']
      when 'mechanic'    then array['workshop','inventory','purchasing','finance'] end,
    case p_niche when 'clothing' then 'products' else 'services' end,
    case p_niche when 'collections' then 'Demo · Cobranza en calle' when 'restaurant' then 'Demo · Restaurante'
                 when 'clothing' then 'Demo · Tienda' when 'mechanic' then 'Demo · Taller' end
    into v_mods, v_type, v_name;
  if v_mods is null then raise exception 'Rubro de demostración inexistente'; end if;

  select id into v_plan from plans where is_active order by price_usd desc limit 1;
  if p_niche = 'collections' then
    select manager_after_collectors + 1 into v_sc from street_plan where id;   -- sale del plan de calle, no es un número fijo
  end if;

  insert into organizations (name, billing_email, plan_id, subscription_status, is_demo, demo_niche, street_collectors, uses_credit)
  values (v_name, 'demo-' || p_niche || '@veltrix.invalid', v_plan, 'active', true, p_niche, v_sc, p_niche in ('collections','clothing'))
  returning id into v_org;
  insert into companies (org_id, legal_name, country_code, base_currency, business_type, business_categories, business_sector, created_by)
  values (v_org, v_name, 'BO', 'BOB', v_type, array[p_niche], 'standard', auth.uid()) returning id into v_company;
  foreach m in array v_mods loop insert into org_modules (org_id, module) values (v_org, m) on conflict do nothing; end loop;
  insert into branches (org_id, company_id, code, name) values (v_org, v_company, 'PRI', case when p_niche = 'collections' then 'Sucursal Principal' else 'Casa matriz' end) returning id into v_branch;
  insert into cash_registers (org_id, company_id, branch_id, name) values (v_org, v_company, v_branch, 'Caja 01');
  if 'inventory' = any(v_mods) then
    insert into warehouses (org_id, company_id, branch_id, name, is_default) values (v_org, v_company, v_branch, 'Almacén principal', true);
  end if;
  return v_org;
end $$;
revoke all on function public.admin_demo_create(text) from public, anon;
grant execute on function public.admin_demo_create(text) to authenticated, service_role;
