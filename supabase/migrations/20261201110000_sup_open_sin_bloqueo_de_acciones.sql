-- El informe del día solo impide enviar otro informe ese día (sup_finish). El supervisor puede seguir haciendo todas sus acciones.
create or replace function public._sup_open(p_route uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare r collection_routes; v uuid;
begin
  r := _sup_route(p_route);
  select id into v from route_supervisions where route_id = p_route and supervisor_id = auth.uid() and ended_at is null order by started_at desc limit 1;
  if v is null then
    insert into route_supervisions (org_id, route_id, supervisor_id) values (r.org_id, r.id, auth.uid()) returning id into v;
    insert into route_supervision_log (supervision_id, org_id, route_id, supervisor_id, action) values (v, r.org_id, r.id, auth.uid(), 'start');
  end if;
  return v;
end $$;
