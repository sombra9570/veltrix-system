-- sup_route_detail: agrega la clave de lectura can_delete_expenses (lo demás queda igual)
do $$ declare d text; begin
  d := pg_get_functiondef('public.sup_route_detail'::regproc);
  if position('can_delete_expenses' in d) = 0 then
    d := replace(d, '''can_loan'', ', '''can_delete_expenses'', has_perm(''collector.delete_expenses'', r.branch_id), ''can_loan'', ');
    assert position('can_delete_expenses' in d) > 0, 'sup_route_detail no cambió';
    execute d;
  end if;
end $$;
