-- Borrar un cliente borra sus créditos y cuotas: dentro de ese borrado no se piden los permisos de borrar crédito/cuota
-- (basta el permiso de borrar cliente). Fuera de ahí, el gerente borra créditos y cuotas con SU permiso.
do $$ declare d text; begin
  d := pg_get_functiondef('public.collector_delete_customer'::regproc);
  d := replace(d, E'  for v_o in select l.order_id from loans l where l.customer_id = c.id and l.cancelled_at is null loop\n    perform collector_delete_credit(v_o);\n  end loop;',
                  E'  perform set_config(''veltrix.cascade_delete'', ''1'', true);\n  for v_o in select l.order_id from loans l where l.customer_id = c.id and l.cancelled_at is null loop\n    perform collector_delete_credit(v_o);\n  end loop;\n  perform set_config(''veltrix.cascade_delete'', '''', true);');
  assert position('cascade_delete' in d) > 0, 'collector_delete_customer';
  execute d;

  d := pg_get_functiondef('public.collector_delete_credit'::regproc);
  d := replace(d, E'  if not found or not (r.collector_id = auth.uid() or is_org_owner(r.org_id) or is_branch_manager(r.branch_id)) then raise exception ''LOAN_NO_PERMISSION''; end if;\n  if not coalesce((r.permissions->>''collector.delete_credits'')::boolean, has_perm(''collector.delete_credits'', r.branch_id)) then raise exception ''LOAN_NO_PERMISSION''; end if;',
  E'  if not found then raise exception ''LOAN_NO_PERMISSION''; end if;\n  if coalesce(current_setting(''veltrix.cascade_delete'', true), '''') <> ''1'' then\n    if r.collector_id = auth.uid() then\n      if not coalesce((r.permissions->>''collector.delete_credits'')::boolean, has_perm(''collector.delete_credits'', r.branch_id)) then raise exception ''LOAN_NO_PERMISSION''; end if;\n    elsif is_org_owner(r.org_id) then null;\n    elsif is_branch_manager(r.branch_id) or is_org_manager(r.org_id) then\n      if not has_perm(''collector.delete_credits'', r.branch_id) then raise exception ''LOAN_NO_PERMISSION''; end if;\n    else raise exception ''LOAN_NO_PERMISSION''; end if;\n  end if;');
  assert position('cascade_delete' in d) > 0, 'collector_delete_credit';
  execute d;

  d := pg_get_functiondef('public.collector_delete_installment'::regproc);
  d := replace(d, E'  if r.collector_id = auth.uid() then\n    allowed := coalesce((r.permissions->>''collector.delete_installments'')::boolean, has_perm(''collector.delete_installments'', r.branch_id));\n  elsif r.supervisor_id = auth.uid() or is_branch_manager(r.branch_id) or is_org_owner(r.org_id) then',
  E'  if coalesce(current_setting(''veltrix.cascade_delete'', true), '''') = ''1'' then\n    allowed := true;\n  elsif r.collector_id = auth.uid() then\n    allowed := coalesce((r.permissions->>''collector.delete_installments'')::boolean, has_perm(''collector.delete_installments'', r.branch_id));\n  elsif r.supervisor_id = auth.uid() or is_branch_manager(r.branch_id) or is_org_owner(r.org_id) or is_org_manager(r.org_id) then');
  assert position('cascade_delete' in d) > 0, 'collector_delete_installment';
  execute d;
end $$;
