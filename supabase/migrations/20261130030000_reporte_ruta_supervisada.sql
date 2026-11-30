-- Reporte de "Ruta supervisada": agrega cuotas cobradas, clientes puestos al día y montos verificados,
-- y solo se puede enviar un reporte por ruta cada día (hasta el día siguiente queda en rojo).
do $$ declare d text; begin
  d := pg_get_functiondef('public.sup_finish'::regproc);
  d := replace(d, E'  select full_name into who from profiles where id = auth.uid();',
E'  if exists (select 1 from route_notices n where n.route_id = r.id and n.kind = ''report''\n               and (n.created_at at time zone coalesce(tz, ''UTC''))::date = (now() at time zone coalesce(tz, ''UTC''))::date) then\n    raise exception ''REPORT_ALREADY_SENT'';\n  end if;\n  select full_name into who from profiles where id = auth.uid();');
  d := replace(d, E'  if exists (select 1 from customer_sup_ratings where supervision_id = s.id) then',
E'  body := body || E''\\n\\nResumen de la supervisión:'' ||\n    E''\\n- Cuotas cobradas: '' || coalesce((select count(distinct pa.installment_id) from payments p join payment_allocations pa on pa.payment_id = p.id where p.route_id = r.id and p.collected_at >= s.started_at), 0)\n      || '' por '' || coalesce((select round(sum(pa.amount), 2) from payments p join payment_allocations pa on pa.payment_id = p.id where p.route_id = r.id and p.collected_at >= s.started_at), 0) ||\n    E''\\n- Montos verificados: '' || (select count(*) from route_supervision_log x where x.supervision_id = s.id and x.action = ''verify_credit'') ||\n    E''\\n- Clientes verificados: '' || (select count(*) from route_supervision_log x where x.supervision_id = s.id and x.action = ''verify_customer'') ||\n    E''\\n- Clientes calificados: '' || (select count(distinct x.customer_id) from customer_sup_ratings x where x.supervision_id = s.id) ||\n    E''\\n- Clientes puestos al día: '' || coalesce((\n      select count(*) || case when count(*) > 0 then '' (''|| string_agg(nm, '', '') || '')'' else '''' end from (\n        select c.name nm from customers c\n         where c.route_id = r.id and c.deleted_at is null\n           and exists (select 1 from payments p where p.customer_id = c.id and p.route_id = r.id and p.collected_at >= s.started_at)\n           and not exists (select 1 from installments i join orders o on o.id = i.order_id\n                            where o.customer_id = c.id and o.status = ''confirmed'' and i.due_date <= branch_today(r.branch_id)\n                              and i.amount - installment_paid(i.id) > 0.004)\n         order by c.name limit 40) q), ''0'');\n  if exists (select 1 from customer_sup_ratings where supervision_id = s.id) then');
  d := replace(d, 'left(body, 2000)', 'left(body, 8000)');
  assert position('REPORT_ALREADY_SENT' in d) > 0 and position('Resumen de la supervisión' in d) > 0 and position('8000' in d) > 0, 'sup_finish no cambió';
  execute d;
end $$;

-- Rutas (que el usuario supervisa o administra) que ya enviaron su reporte hoy
create or replace function public.sup_reports_sent_today()
returns uuid[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(r.id), '{}') from collection_routes r
   where r.deleted_at is null and r.is_active
     and (r.supervisor_id = auth.uid() or is_org_manager(r.org_id) or is_org_owner(r.org_id))
     and exists (select 1 from route_notices n where n.route_id = r.id and n.kind = 'report'
                  and n.created_at >= (branch_today(r.branch_id)::timestamp at time zone coalesce((select timezone from branches where id = r.branch_id), 'UTC')));
$$;
revoke execute on function public.sup_reports_sent_today() from public, anon;
grant execute on function public.sup_reports_sent_today() to authenticated;

-- Reportes de supervisión de toda la organización para el gerente (si el administrador le activó "reports.supervisors")
create or replace function public.sup_reports_team()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', n.id, 'at', n.created_at, 'route', r.name, 'body', n.body,
           'author', (select full_name from profiles where id = n.created_by)) order by n.created_at desc), '[]'::jsonb)
    from (select x.* from route_notices x where x.kind = 'report' and org_delegate_can(x.org_id, 'reports.supervisors')
           order by x.created_at desc limit 100) n
    join collection_routes r on r.id = n.route_id;
$$;
revoke execute on function public.sup_reports_team() from public, anon;
grant execute on function public.sup_reports_team() to authenticated;
