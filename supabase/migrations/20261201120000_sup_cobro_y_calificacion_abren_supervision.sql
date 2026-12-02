-- Cobro de cuotas/abonos y calificación del cobrador ya no exigen una supervisión abierta: la abren solas (como las demás acciones).
do $$ declare d text; begin
  d := pg_get_functiondef('public.sup_register_payment'::regproc);
  d := replace(d, E'  select s.id into v_sup from route_supervisions s where s.route_id = r.id and s.supervisor_id = auth.uid() and s.ended_at is null limit 1;\n  if v_sup is null then raise exception ''SUPERVISION_NOT_STARTED''; end if;',
                  E'  v_sup := _sup_open(p_route);');
  execute d;
  d := pg_get_functiondef('public.sup_rate_collector'::regproc);
  d := replace(d, E'  if not exists (select 1 from route_supervisions s where s.route_id = r.id and s.supervisor_id = auth.uid() and s.ended_at is null) then\n    raise exception ''RATING_NEEDS_SUPERVISION'';\n  end if;',
                  E'  perform _sup_open(p_route);');
  execute d;
end $$;
