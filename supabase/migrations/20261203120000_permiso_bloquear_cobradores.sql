-- Cobranza en calle:
-- 1) "Bloquear cobradores" es un permiso propio de supervisor y de gerente (encendido por defecto en ambos; se apaga por rol o por persona).
-- 2) El informe "Ruta supervisada" es solo del supervisor: el gerente no lo envía.
do $$ declare d text; begin
  d := pg_get_functiondef('public.perm_catalog'::regproc);
  d := replace(d, '''customers.change_location''];', '''customers.change_location'', ''collectors.lock''];');
  assert position('collectors.lock' in d) > 0, 'perm_catalog'; execute d;

  d := pg_get_functiondef('public.role_offered_keys_base'::regproc);
  d := replace(d, '''collector.delete_expenses'',''collectors.rate'']', '''collector.delete_expenses'',''collectors.rate'',''collectors.lock'']');
  d := replace(d, '''reports.supervisors'',''loans.set_cap'']', '''reports.supervisors'',''loans.set_cap'',''collectors.lock'']');
  assert (length(d) - length(replace(d, 'collectors.lock', ''))) / length('collectors.lock') = 2, 'role_offered_keys_base'; execute d;

  d := pg_get_functiondef('public.manager_street_default'::regproc);
  d := replace(d, '''routes.invest'',''ai.use'']', '''routes.invest'',''ai.use'',''collectors.lock'']');
  assert position('collectors.lock' in d) > 0, 'manager_street_default'; execute d;

  d := pg_get_functiondef('public.supervisor_set_permission'::regproc);
  d := replace(d, '''collector.delete_expenses'',''routes.invest'']', '''collector.delete_expenses'',''routes.invest'',''collectors.lock'']');
  assert position('collectors.lock' in d) > 0, 'supervisor_set_permission'; execute d;

  -- Detalle de la ruta: si puede bloquear y si puede enviar el informe
  d := pg_get_functiondef('public.sup_route_detail'::regproc);
  d := replace(d, '''can_liquidate'', has_perm(''routes.liquidate'', r.branch_id),',
                  '''can_liquidate'', has_perm(''routes.liquidate'', r.branch_id), ''can_lock'', has_perm(''collectors.lock'', r.branch_id), ''can_report'', r.supervisor_id = auth.uid(),');
  assert position('can_lock' in d) > 0, 'sup_route_detail'; execute d;
end $$;

-- Bloquear/desbloquear: con permiso. El gerente no abre una supervisión al hacerlo.
create or replace function public.sup_set_lock(p_route uuid, p_lock boolean)
returns void language plpgsql security definer set search_path = public as $$
declare r collection_routes; v uuid; who text;
begin
  r := _sup_route(p_route);
  if not is_org_owner(r.org_id) and not has_perm('collectors.lock', r.branch_id) then raise exception 'LOAN_NO_PERMISSION'; end if;
  update collection_routes set locked_by = case when p_lock then auth.uid() else null end,
         locked_at = case when p_lock then now() else null end where id = r.id;
  if r.supervisor_id = auth.uid() then
    v := _sup_open(p_route);
    insert into route_supervision_log (supervision_id, org_id, route_id, supervisor_id, action)
    values (v, r.org_id, r.id, auth.uid(), case when p_lock then 'lock' else 'unlock' end);
    who := 'el supervisor';
  elsif is_org_manager(r.org_id) then who := 'el gerente';
  else who := 'el administrador'; end if;
  insert into route_notices (org_id, route_id, kind, body, created_by)
  values (r.org_id, r.id, case when p_lock then 'lock' else 'unlock' end,
          case when p_lock then 'Su ruta fue bloqueada por ' || who || ': solo puede consultar hasta que la desbloquee.' else 'Su ruta fue desbloqueada: ya puede trabajar con normalidad.' end, auth.uid());
end $$;

-- Informe "Ruta supervisada": solo el supervisor asignado a la ruta
do $$ declare d text; begin
  d := pg_get_functiondef('public.sup_finish'::regproc);
  d := replace(d, E'  r := _sup_route(p_route);\n', E'  r := _sup_route(p_route);\n  if r.supervisor_id is distinct from auth.uid() then raise exception ''PERM_DENIED''; end if;\n');
  assert position('r.supervisor_id is distinct from auth.uid()' in d) > 0, 'sup_finish'; execute d;
end $$;

-- Calificar al cobrador: solo el supervisor de la ruta (no el gerente)
do $$ declare d text; begin
  d := pg_get_functiondef('public.sup_rate_collector'::regproc);
  d := replace(d, E'  if r.collector_id is null then raise exception ''ROUTE_NO_COLLECTOR''; end if;\n',
                  E'  if r.collector_id is null then raise exception ''ROUTE_NO_COLLECTOR''; end if;\n  if r.supervisor_id is distinct from auth.uid() then raise exception ''PERM_DENIED''; end if;\n');
  execute d;
end $$;

-- Informe de ruta supervisada: si ya se envió hoy, se avisa "Informe enviado" antes que cualquier otro motivo
do $$ declare d text; a text; bl text; begin
  d := pg_get_functiondef('public.sup_finish'::regproc);
  a := E'  select * into s from route_supervisions where route_id = p_route and supervisor_id = auth.uid() and ended_at is null order by started_at desc limit 1;\n  if not found then raise exception ''SUPERVISION_NOT_STARTED''; end if;\n';
  bl := E'  select timezone into tz from branches where id = r.branch_id;\n  if exists (select 1 from route_notices n where n.route_id = r.id and n.kind = ''report''\n               and (n.created_at at time zone coalesce(tz, ''UTC''))::date = (now() at time zone coalesce(tz, ''UTC''))::date) then\n    raise exception ''REPORT_ALREADY_SENT'';\n  end if;\n';
  if position(a || bl in d) > 0 then execute replace(d, a || bl, bl || a); end if;
end $$;
