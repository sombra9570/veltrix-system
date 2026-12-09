-- Rutas: el administrador que activó el rol Cobrador en "Mis roles" figura entre los cobradores asignables (antes la pantalla pedía crear otra cuenta).
create or replace function public.routes_admin(p_branch uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $function$
begin
  if not (is_branch_manager(p_branch) or exists (select 1 from branches b where b.id = p_branch and street_org(b.org_id) and org_delegate_can(b.org_id, 'routes.assign'))) then raise exception 'Sin permiso'; end if;
  return jsonb_build_object(
    'routes', (select coalesce(jsonb_agg(jsonb_build_object(
                 'id', r.id, 'name', r.name, 'collector_id', r.collector_id, 'active', r.is_active,
                 'collector', (select full_name from profiles where id = r.collector_id),
                 'customers', (select count(*) from customers c where c.route_id = r.id and c.deleted_at is null))
               order by r.name), '[]'::jsonb)
                 from collection_routes r where r.branch_id = p_branch and r.deleted_at is null),
    -- Cobradores de la sucursal, y el administrador que activó el rol Cobrador en "Mis roles"
    'collectors', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.full_name) order by p.full_name), '[]'::jsonb)
                     from profiles p
                    where p.is_active and (
                      exists (select 1 from memberships m
                               where m.user_id = p.id and m.branch_id = p_branch and m.role in ('collector','delivery') and m.is_active and m.deleted_at is null)
                      or exists (select 1 from memberships m join branches b on b.id = p_branch and b.org_id = m.org_id
                                  where m.user_id = p.id and m.role = 'owner' and 'collector' = any(m.extra_roles) and m.is_active and m.deleted_at is null))),
    'customers', (select coalesce(jsonb_agg(jsonb_build_object(
                    'id', c.id, 'name', c.name, 'address', c.address, 'route_id', c.route_id,
                    'balance', customer_open_balance(c.id)) order by c.name), '[]'::jsonb)
                    from customers c where c.branch_id = p_branch and not c.is_walk_in and c.deleted_at is null)
  );
end $function$;
