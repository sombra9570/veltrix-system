-- Gerente (cobranza en calle): gestión desde el panel del administrador, cada acción según SU permiso.
do $$ declare d text; begin
  -- Editar clientes: el gerente con "Editar clientes"
  d := pg_get_functiondef('public.owner_update_customer'::regproc);
  d := replace(d, 'if not is_org_owner(c.org_id) then raise exception ''PERM_DENIED''; end if;',
                  'if not (is_org_owner(c.org_id) or (street_org(c.org_id) and is_org_manager(c.org_id) and org_delegate_can(c.org_id, ''customers.edit''))) then raise exception ''PERM_DENIED''; end if;');
  assert position('customers.edit' in d) > 0, 'owner_update_customer';
  execute d;
  -- Borrar cliente: el cobrador con el permiso de su ruta; administrador; supervisor/gerente con SU permiso
  d := pg_get_functiondef('public.collector_delete_customer'::regproc);
  d := replace(d, 'if not found or not (r.collector_id = auth.uid() or is_org_owner(r.org_id) or is_branch_manager(r.branch_id)) then raise exception ''LOAN_NO_PERMISSION''; end if;
  if not coalesce((r.permissions->>''collector.delete_customers'')::boolean, has_perm(''collector.delete_customers'', r.branch_id)) then raise exception ''LOAN_NO_PERMISSION''; end if;',
  'if not found or not (r.collector_id = auth.uid() or is_org_owner(r.org_id) or is_branch_manager(r.branch_id) or is_org_manager(r.org_id)) then raise exception ''LOAN_NO_PERMISSION''; end if;
  if r.collector_id = auth.uid() then
    if not coalesce((r.permissions->>''collector.delete_customers'')::boolean, has_perm(''collector.delete_customers'', r.branch_id)) then raise exception ''LOAN_NO_PERMISSION''; end if;
  elsif not (is_org_owner(r.org_id) or has_perm(''collector.delete_customers'', r.branch_id)) then raise exception ''LOAN_NO_PERMISSION''; end if;');
  assert position('is_org_manager(r.org_id)' in d) > 0, 'collector_delete_customer';
  execute d;
  -- Caja de cada ruta: el gerente la ve
  d := pg_get_functiondef('public.route_funds_admin'::regproc);
  d := replace(d, 'if not (is_org_owner(p_org)) then', 'if not (is_org_owner(p_org) or (street_org(p_org) and is_org_manager(p_org))) then');
  assert position('is_org_manager(p_org)' in d) > 0, 'route_funds_admin';
  execute d;
  -- Borrar gastos: el gerente con su permiso, sin abrir una supervisión
  d := pg_get_functiondef('public.route_delete_expense'::regproc);
  d := replace(d, E'  elsif r.supervisor_id = auth.uid() or is_org_manager(r.org_id) then\n    r := _sup_active(p_route);',
                  E'  elsif is_org_manager(r.org_id) then\n    if not has_perm(''collector.delete_expenses'', r.branch_id) then raise exception ''LOAN_NO_PERMISSION''; end if;\n  elsif r.supervisor_id = auth.uid() then\n    r := _sup_active(p_route);');
  assert position('elsif is_org_manager(r.org_id) then' in d) > 0, 'route_delete_expense';
  execute d;
end $$;

-- Qué ve el gerente en el panel de gestión (cada botón según su permiso)
create or replace function public.manager_access(p_org uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare b uuid;
begin
  if not (is_org_manager(p_org) and street_org(p_org)) then return null; end if;
  select m.branch_id into b from memberships m where m.org_id = p_org and m.user_id = auth.uid() and m.role = 'manager' and m.is_active and m.deleted_at is null limit 1;
  return jsonb_build_object(
    'perms.manage', org_delegate_can(p_org, 'perms.manage'),
    'routes.assign', org_delegate_can(p_org, 'routes.assign'),
    'reports.supervisors', org_delegate_can(p_org, 'reports.supervisors'),
    'loans.set_cap', org_delegate_can(p_org, 'loans.set_cap'),
    'customers.edit', org_delegate_can(p_org, 'customers.edit'),
    'collector.delete_customers', has_perm('collector.delete_customers', b),
    'collector.delete_expenses', has_perm('collector.delete_expenses', b),
    'routes.liquidate', has_perm('routes.liquidate', b),
    'routes.invest', has_perm('routes.invest', b));
end $$;
revoke execute on function public.manager_access(uuid) from public, anon;
grant execute on function public.manager_access(uuid) to authenticated;
