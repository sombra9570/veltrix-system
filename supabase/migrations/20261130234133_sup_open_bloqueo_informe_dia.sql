create or replace function public._sup_open(p_route uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare r collection_routes; v uuid;
begin
  r := _sup_route(p_route);
  select id into v from route_supervisions where route_id = p_route and supervisor_id = auth.uid() and ended_at is null order by started_at desc limit 1;
  if v is null then
    -- Con el informe del día enviado, la ruta queda bloqueada para supervisar hasta las 00:00 de la sucursal
    if exists (select 1 from route_notices n where n.route_id = r.id and n.kind = 'report'
                and n.created_at >= (branch_today(r.branch_id)::timestamp at time zone coalesce((select timezone from branches where id = r.branch_id), 'UTC'))) then
      raise exception 'REPORT_ALREADY_SENT';
    end if;
    insert into route_supervisions (org_id, route_id, supervisor_id) values (r.org_id, r.id, auth.uid()) returning id into v;
    insert into route_supervision_log (supervision_id, org_id, route_id, supervisor_id, action) values (v, r.org_id, r.id, auth.uid(), 'start');
  end if;
  return v;
end $$;
