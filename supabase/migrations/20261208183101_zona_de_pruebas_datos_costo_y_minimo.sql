do $m$ declare d text;
begin
  select pg_get_functiondef('public.admin_demo_seed(uuid)'::regprocedure) into d;
  d := replace(d, E'''unidad'' end, nullif(r.cost, 0),', E'''unidad'' end, r.cost,');
  d := replace(d, 'true, case when r.kind = ''g'' then 5 end)', 'true, case when r.kind = ''g'' then 5 else 0 end)');
  if d !~ 'r\.cost,' or d !~ 'else 0 end\)' then raise exception 'No se pudo ajustar la función'; end if;
  execute d;
end $m$;
