-- Supervisor y gerente: borrar crédito / borrar cliente depende de SU permiso (no del permiso del cobrador de la ruta).
do $$ declare d text; begin
  d := pg_get_functiondef('public.sup_route_detail'::regproc);
  d := replace(d, '''can_delete_credits'', coalesce((r.permissions->>''collector.delete_credits'')::boolean, has_perm(''collector.delete_credits'', r.branch_id))', '''can_delete_credits'', has_perm(''collector.delete_credits'', r.branch_id)');
  d := replace(d, '''can_delete_customers'', coalesce((r.permissions->>''collector.delete_customers'')::boolean, has_perm(''collector.delete_customers'', r.branch_id))', '''can_delete_customers'', has_perm(''collector.delete_customers'', r.branch_id)');
  execute d;
  d := pg_get_functiondef('public.sup_delete_credit'::regproc);
  d := replace(d, E'  r := _sup_active(p_route);\n', E'  r := _sup_active(p_route);\n  if not is_org_owner(r.org_id) and not has_perm(''collector.delete_credits'', r.branch_id) then raise exception ''LOAN_NO_PERMISSION''; end if;\n');
  execute d;
  d := pg_get_functiondef('public.sup_delete_customer'::regproc);
  d := replace(d, E'  r := _sup_active(p_route);\n', E'  r := _sup_active(p_route);\n  if not is_org_owner(r.org_id) and not has_perm(''collector.delete_customers'', r.branch_id) then raise exception ''LOAN_NO_PERMISSION''; end if;\n');
  execute d;
end $$;
