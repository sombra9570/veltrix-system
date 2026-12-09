-- Asignar rutas a un supervisor del equipo o al administrador con el rol Supervisor activado.
create or replace function public.supervisor_set_routes(p_membership uuid, p_routes uuid[])
returns void language plpgsql security definer set search_path = public as $function$
declare m memberships%rowtype;
begin
  -- Un supervisor del equipo o el administrador con el rol Supervisor activado
  select * into m from memberships
   where id = p_membership and deleted_at is null
     and (role = 'supervisor' or (role = 'owner' and 'supervisor' = any(extra_roles)));
  if not found or not org_delegate_can(m.org_id, 'routes.assign') then raise exception 'PERM_DENIED'; end if;
  update collection_routes set supervisor_id = null, updated_at = now()
   where org_id = m.org_id and supervisor_id = m.user_id and not (id = any(coalesce(p_routes, '{}')));
  update collection_routes set supervisor_id = m.user_id, updated_at = now()
   where org_id = m.org_id and id = any(coalesce(p_routes, '{}')) and deleted_at is null;
end $function$;
