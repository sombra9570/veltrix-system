do $$ declare d text; a text; bl text; begin
  d := pg_get_functiondef('public.sup_finish'::regproc);
  a := E'  select * into s from route_supervisions where route_id = p_route and supervisor_id = auth.uid() and ended_at is null order by started_at desc limit 1;\n  if not found then raise exception ''SUPERVISION_NOT_STARTED''; end if;\n';
  bl := E'  select timezone into tz from branches where id = r.branch_id;\n  if exists (select 1 from route_notices n where n.route_id = r.id and n.kind = ''report''\n               and (n.created_at at time zone coalesce(tz, ''UTC''))::date = (now() at time zone coalesce(tz, ''UTC''))::date) then\n    raise exception ''REPORT_ALREADY_SENT'';\n  end if;\n';
  assert position(a || bl in d) > 0, 'sup_finish: bloque no encontrado';
  d := replace(d, a || bl, bl || a);
  execute d;
end $$;
