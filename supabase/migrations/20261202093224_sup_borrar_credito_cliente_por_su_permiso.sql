do $$ declare d text; begin
  d := pg_get_functiondef('public.sup_route_detail'::regproc);
  d := replace(d, '''can_delete_credits'', coalesce((r.permissions->>''collector.delete_credits'')::boolean, has_perm(''collector.delete_credits'', r.branch_id))', '''can_delete_credits'', has_perm(''collector.delete_credits'', r.branch_id)');
  d := replace(d, '''can_delete_customers'', coalesce((r.permissions->>''collector.delete_customers'')::boolean, has_perm(''collector.delete_customers'', r.branch_id))', '''can_delete_customers'', has_perm(''collector.delete_customers'', r.branch_id)');
  assert position('r.permissions->>''collector.delete_credits''' in d) = 0 and position('r.permissions->>''collector.delete_customers''' in d) = 0, 'sup_route_detail';
  execute d;
  d := pg_get_functiondef('public.sup_delete_credit'::regproc);
  d := replace(d, E'  r := _sup_active(p_route);\n', E'  r := _sup_active(p_route);\n  if not is_org_owner(r.org_id) and not has_perm(''collector.delete_credits'', r.branch_id) then raise exception ''LOAN_NO_PERMISSION''; end if;\n');
  assert position('collector.delete_credits' in d) > 0, 'sup_delete_credit';
  execute d;
  d := pg_get_functiondef('public.sup_delete_customer'::regproc);
  d := replace(d, E'  r := _sup_active(p_route);\n', E'  r := _sup_active(p_route);\n  if not is_org_owner(r.org_id) and not has_perm(''collector.delete_customers'', r.branch_id) then raise exception ''LOAN_NO_PERMISSION''; end if;\n');
  assert position('collector.delete_customers' in d) > 0, 'sup_delete_customer';
  execute d;
end $$;
