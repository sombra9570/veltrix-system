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
