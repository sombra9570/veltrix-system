create or replace function public.set_owner_roles(p_org uuid, p_roles app_role[])
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare tot int; r app_role[];
begin
  if not is_org_owner(p_org) then raise exception 'PERM_DENIED'; end if;
  select coalesce(array_agg(distinct x), '{}') into r from unnest(coalesce(p_roles,'{}')) x where x <> 'owner';
  if not role_module_ok(p_org, r) then raise exception 'ROLE_NOT_IN_NICHE'; end if;
  select p.max_total_roles into tot from organizations o join plans p on p.id = o.plan_id where o.id = p_org;
  if tot is not null and org_roles_used(p_org, null, '{}', r) + 1 > tot then raise exception 'PLAN_TOTAL_ROLES_LIMIT:%', tot; end if;
  -- Cobranza en calle: no se deja el rol Cobrador mientras haya una ruta a nombre del administrador (se entrega antes a otro cobrador)
  if street_org(p_org) and not ('collector' = any(r))
     and exists (select 1 from collection_routes x where x.org_id = p_org and x.collector_id = auth.uid() and x.deleted_at is null and x.is_active) then
    raise exception 'OWNER_ROUTE_ACTIVE';
  end if;
  -- Cobranza en calle: no se deja el rol Supervisor mientras tenga rutas a su cargo (se pasan antes a otro supervisor)
  if street_org(p_org) and not ('supervisor' = any(r))
     and exists (select 1 from collection_routes x where x.org_id = p_org and x.supervisor_id = auth.uid() and x.deleted_at is null) then
    raise exception 'OWNER_SUPERVISION_ACTIVE';
  end if;
  update memberships set extra_roles = r where org_id = p_org and role = 'owner' and user_id = auth.uid();
  if street_org(p_org) and 'collector' = any(r)
     and not exists (select 1 from collection_routes x where x.org_id = p_org and x.collector_id = auth.uid() and x.deleted_at is null) then
    insert into collection_routes (branch_id, name, collector_id, is_active, created_by)
    values ((select id from branches where org_id = p_org and deleted_at is null order by created_at limit 1),
            'Ruta ' || coalesce((select nullif(trim(full_name), '') from profiles where id = auth.uid()), 'Administrador'), auth.uid(), true, auth.uid());
  end if;
end $function$;
