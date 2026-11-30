-- Lista unificada de reportes: liquidaciones (nombre del cobrador) y supervisiones (nombre del supervisor).
-- p_route: una ruta (supervisor asignado, gerente o dueño) · p_org: toda la organización (dueño o gerente con "reports.supervisors")
-- sin parámetros: las rutas que supervisa quien consulta (y, si es gerente con el permiso, las de su organización).
create or replace function public.reports_feed(p_route uuid default null, p_org uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_routes uuid[];
begin
  if p_route is not null then
    perform _sup_route(p_route);
    v_routes := array[p_route];
  elsif p_org is not null then
    if not (is_org_owner(p_org) or is_platform_admin() or org_delegate_can(p_org, 'reports.supervisors')) then return '[]'::jsonb; end if;
    select coalesce(array_agg(id), '{}') into v_routes from collection_routes where org_id = p_org and deleted_at is null;
  else
    select coalesce(array_agg(r.id), '{}') into v_routes from collection_routes r
     where r.deleted_at is null
       and (r.supervisor_id = auth.uid() or (is_org_manager(r.org_id) and org_delegate_can(r.org_id, 'reports.supervisors')));
  end if;
  return coalesce((
    select jsonb_agg(q.x order by q.at desc) from (
      (select l.created_at at, jsonb_build_object('id', l.id, 'kind', 'liquidation', 'route_id', r.id, 'route', r.name, 'at', l.created_at,
         'who', (select full_name from profiles where id = coalesce(l.collector_id, r.collector_id)),
         'currency', (select base_currency from companies where id = r.company_id),
         'data', jsonb_build_object('opening', l.opening, 'collected', l.collected_cash + l.collected_digital, 'lent', l.lent,
                                    'expenses', l.collector_expenses + l.op_expenses, 'expected', l.expected, 'counted', l.counted,
                                    'difference', l.difference, 'closing', l.closing, 'notes', l.notes)) x
         from route_liquidations l join collection_routes r on r.id = l.route_id
        where l.route_id = any(v_routes) order by l.created_at desc limit 150)
      union all
      (select n.created_at, jsonb_build_object('id', n.id, 'kind', 'supervision', 'route_id', r.id, 'route', r.name, 'at', n.created_at,
         'who', (select full_name from profiles where id = n.created_by), 'currency', null,
         'data', jsonb_build_object('body', n.body))
         from route_notices n join collection_routes r on r.id = n.route_id
        where n.kind = 'report' and n.route_id = any(v_routes) order by n.created_at desc limit 150)
    ) q), '[]'::jsonb);
end $$;
revoke execute on function public.reports_feed(uuid, uuid) from public, anon;
grant execute on function public.reports_feed(uuid, uuid) to authenticated;
