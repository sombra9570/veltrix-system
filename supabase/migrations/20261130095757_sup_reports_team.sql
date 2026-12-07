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
