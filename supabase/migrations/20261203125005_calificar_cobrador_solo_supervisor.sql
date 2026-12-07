do $$ declare d text; begin
  d := pg_get_functiondef('public.sup_rate_collector'::regproc);
  d := replace(d, E'  if r.collector_id is null then raise exception ''ROUTE_NO_COLLECTOR''; end if;\n',
                  E'  if r.collector_id is null then raise exception ''ROUTE_NO_COLLECTOR''; end if;\n  if r.supervisor_id is distinct from auth.uid() then raise exception ''PERM_DENIED''; end if;\n');
  assert position('r.supervisor_id is distinct from auth.uid()' in d) > 0, 'sup_rate_collector'; execute d;
end $$;
