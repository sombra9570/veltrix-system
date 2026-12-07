create or replace function public.manager_street_default(p_key text)
returns boolean language sql immutable set search_path = public as $$
  select p_key = any(array['perms.manage','routes.assign','reports.supervisors','loans.set_cap','customers.edit',
    'collector.delete_customers','collector.delete_credits','collector.delete_installments','collector.delete_expenses',
    'collector.expenses','routes.liquidate','routes.invest','ai.use']);
$$;

do $$ declare d text; begin
  d := pg_get_functiondef('public.has_perm'::regproc);
  d := replace(d, E'and m.role = ''manager'' and m.is_active and m.deleted_at is null and o.street_collectors is not null)\n      then false',
                  E'and m.role = ''manager'' and m.is_active and m.deleted_at is null and o.street_collectors is not null)\n      then manager_street_default(p_key)');
  assert position('manager_street_default(p_key)' in d) > 0, 'has_perm';
  execute d;
  d := pg_get_functiondef('public.org_delegate_can'::regproc);
  d := replace(d, 'coalesce((m.permissions->>p_key)::boolean, (o.role_permissions->''manager''->>p_key)::boolean, false)',
                  'coalesce((m.permissions->>p_key)::boolean, (o.role_permissions->''manager''->>p_key)::boolean, o.street_collectors is not null and manager_street_default(p_key))');
  assert position('manager_street_default' in d) > 0, 'org_delegate_can';
  execute d;
  d := pg_get_functiondef('public.permissions_admin'::regproc);
  d := replace(d, 'coalesce((o.role_permissions->r->>k)::boolean, perm_default(r, k))',
                  'coalesce((o.role_permissions->r->>k)::boolean, case when r = ''manager'' and o.street_collectors is not null then manager_street_default(k) else perm_default(r, k) end)');
  assert position('manager_street_default' in d) > 0, 'permissions_admin';
  execute d;
end $$;
