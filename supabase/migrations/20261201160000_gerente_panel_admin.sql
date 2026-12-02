-- Gerente (cobranza en calle) dentro del panel del administrador, solo con lo que sus permisos permiten.
-- Qué puede ver/hacer el gerente en el panel del administrador
create or replace function public.manager_access(p_org uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select case when is_org_manager(p_org) and street_org(p_org) then jsonb_build_object(
    'perms.manage', org_delegate_can(p_org, 'perms.manage'),
    'routes.assign', org_delegate_can(p_org, 'routes.assign'),
    'reports.supervisors', org_delegate_can(p_org, 'reports.supervisors'),
    'loans.set_cap', org_delegate_can(p_org, 'loans.set_cap')) else null end;
$$;
revoke execute on function public.manager_access(uuid) from public, anon;
grant execute on function public.manager_access(uuid) to authenticated;

do $$ declare d text; begin
  -- Listas de rutas y supervisores: también para el gerente (solo lectura)
  d := pg_get_functiondef('public.owner_routes'::regproc);
  d := replace(d, 'select case when is_org_owner(p_org) then', 'select case when is_org_owner(p_org) or (is_org_manager(p_org) and street_org(p_org)) then');
  assert position('is_org_manager(p_org)' in d) > 0, 'owner_routes';
  execute d;
  d := pg_get_functiondef('public.owner_supervisors'::regproc);
  d := replace(d, 'select case when is_org_owner(p_org) then', 'select case when is_org_owner(p_org) or (is_org_manager(p_org) and street_org(p_org)) then');
  assert position('is_org_manager(p_org)' in d) > 0, 'owner_supervisors';
  execute d;
  -- Permisos: el gerente con "Cambiar permisos" los ve (cambiar ya estaba limitado a cobradores y supervisores)
  d := pg_get_functiondef('public.permissions_admin'::regproc);
  d := replace(d, 'if not (is_org_owner(p_org) or is_platform_admin()) then', 'if not (is_org_owner(p_org) or is_platform_admin() or (street_org(p_org) and org_delegate_can(p_org, ''perms.manage''))) then');
  assert position('perms.manage' in d) > 0, 'permissions_admin';
  execute d;
  -- Rutas: el gerente con "Asignar rutas"
  d := pg_get_functiondef('public.routes_admin'::regproc);
  d := replace(d, 'if not is_branch_manager(p_branch) then', 'if not (is_branch_manager(p_branch) or exists (select 1 from branches b where b.id = p_branch and street_org(b.org_id) and org_delegate_can(b.org_id, ''routes.assign''))) then');
  assert position('routes.assign' in d) > 0, 'routes_admin';
  execute d;
  -- Clientes de la ruta: el gerente los ve (el tope solo lo cambia con su permiso)
  d := pg_get_functiondef('public.route_customers_admin'::regproc);
  d := replace(d, 'not (org_delegate_can(r.org_id, ''loans.set_cap'') or is_org_owner(r.org_id))', 'not (org_delegate_can(r.org_id, ''loans.set_cap'') or is_org_owner(r.org_id) or is_org_manager(r.org_id))');
  assert position('is_org_manager(r.org_id)' in d) > 0, 'route_customers_admin';
  execute d;
end $$;
