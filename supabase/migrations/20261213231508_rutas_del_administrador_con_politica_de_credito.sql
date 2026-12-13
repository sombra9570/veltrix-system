-- La pantalla de ruta del administrador recibe la política de crédito de la empresa, como ya la reciben el cobrador
-- (collector_day) y el supervisor (sup_route_detail). Así las tres pantallas marcan en rojo a un cliente atrasado con
-- el mismo número de cuotas vencidas que configuró la empresa, y no con números fijos.

create or replace function public.owner_routes(p_org uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case when is_org_owner(p_org) or (is_org_manager(p_org) and street_org(p_org)) then coalesce((
    select jsonb_agg(jsonb_build_object('id', r.id, 'name', r.name, 'permissions', r.permissions,
      'collector', p.full_name, 'currency', (select base_currency from companies where id = r.company_id),
      'policy', loan_policy(r.org_id)) order by r.name)
      from collection_routes r left join profiles p on p.id = r.collector_id
     where r.org_id = p_org and r.is_active and r.deleted_at is null), '[]'::jsonb) else '[]'::jsonb end;
$$;

revoke all on function public.owner_routes(uuid) from public, anon;
grant execute on function public.owner_routes(uuid) to authenticated;
