do $$ declare d text; begin
  d := pg_get_functiondef('public.owner_update_customer'::regproc);
  d := replace(d, 'if not is_org_owner(c.org_id) then raise exception ''PERM_DENIED''; end if;',
                  'if not (is_org_owner(c.org_id) or (street_org(c.org_id) and is_org_manager(c.org_id) and org_delegate_can(c.org_id, ''customers.edit''))) then raise exception ''PERM_DENIED''; end if;');
  assert position('customers.edit' in d) > 0, 'owner_update_customer';
  execute d;
  d := pg_get_functiondef('public.collector_delete_customer'::regproc);
  d := replace(d, 'if not found or not (r.collector_id = auth.uid() or is_org_owner(r.org_id) or is_branch_manager(r.branch_id)) then raise exception ''LOAN_NO_PERMISSION''; end if;
  if not coalesce((r.permissions->>''collector.delete_customers'')::boolean, has_perm(''collector.delete_customers'', r.branch_id)) then raise exception ''LOAN_NO_PERMISSION''; end if;',
  'if not found or not (r.collector_id = auth.uid() or is_org_owner(r.org_id) or is_branch_manager(r.branch_id) or is_org_manager(r.org_id)) then raise exception ''LOAN_NO_PERMISSION''; end if;
  if r.collector_id = auth.uid() then
    if not coalesce((r.permissions->>''collector.delete_customers'')::boolean, has_perm(''collector.delete_customers'', r.branch_id)) then raise exception ''LOAN_NO_PERMISSION''; end if;
  elsif not (is_org_owner(r.org_id) or has_perm(''collector.delete_customers'', r.branch_id)) then raise exception ''LOAN_NO_PERMISSION''; end if;');
  assert position('is_org_manager(r.org_id)' in d) > 0, 'collector_delete_customer';
  execute d;
  d := pg_get_functiondef('public.route_funds_admin'::regproc);
  d := replace(d, 'if not (is_org_owner(p_org)) then', 'if not (is_org_owner(p_org) or (street_org(p_org) and is_org_manager(p_org))) then');
  assert position('is_org_manager(p_org)' in d) > 0, 'route_funds_admin';
  execute d;
  d := pg_get_functiondef('public.route_delete_expense'::regproc);
  d := replace(d, E'  elsif r.supervisor_id = auth.uid() or is_org_manager(r.org_id) then\n    r := _sup_active(p_route);',
                  E'  elsif is_org_manager(r.org_id) then\n    if not has_perm(''collector.delete_expenses'', r.branch_id) then raise exception ''LOAN_NO_PERMISSION''; end if;\n  elsif r.supervisor_id = auth.uid() then\n    r := _sup_active(p_route);');
  assert position('elsif is_org_manager(r.org_id) then' in d) > 0, 'route_delete_expense';
  execute d;
end $$;
