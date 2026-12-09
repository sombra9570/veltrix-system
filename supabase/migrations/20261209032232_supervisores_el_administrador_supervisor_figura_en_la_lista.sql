-- Supervisores: el administrador que activó el rol Supervisor en "Mis roles" figura en la lista (marcado is_owner; no lleva permisos porque el administrador ya los tiene todos).
create or replace function public.owner_supervisors(p_org uuid)
returns jsonb language sql stable security definer set search_path = public as $function$
  select case when is_org_owner(p_org) or (is_org_manager(p_org) and street_org(p_org)) then coalesce((
    select jsonb_agg(jsonb_build_object('membership_id', m.id, 'user_id', m.user_id, 'name', coalesce(p.full_name, '—'),
      'branch_id', m.branch_id, 'permissions', m.permissions, 'is_owner', m.role = 'owner',
      'routes', coalesce((select jsonb_agg(r.id) from collection_routes r where r.supervisor_id = m.user_id and r.org_id = p_org and r.deleted_at is null), '[]'::jsonb))
      order by p.full_name)
      from memberships m left join profiles p on p.id = m.user_id
     -- Supervisores del equipo y el administrador que activó el rol Supervisor en "Mis roles"
     where m.org_id = p_org and m.is_active and m.deleted_at is null
       and (m.role = 'supervisor' or (m.role = 'owner' and 'supervisor' = any(m.extra_roles)))), '[]'::jsonb) else '[]'::jsonb end;
$function$;
