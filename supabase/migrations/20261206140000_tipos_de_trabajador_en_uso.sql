-- Tipos de trabajador del plan: cuentan los que están en uso (asignados a alguien o como cargo del administrador),
-- igual que al crear o cambiar un trabajador. Los elegidos en el registro que nadie usa no ocupan cupo.
-- El aviso devuelve los tipos en uso para explicar por qué no se puede.
create or replace function public.org_roles_in_use(p_org uuid)
 returns text[] language sql stable security definer set search_path to 'public'
as $function$
  select coalesce(array_agg(r order by r), '{}') from (
    select m.role::text r from memberships m where m.org_id = p_org and m.deleted_at is null and m.is_active and m.role <> 'owner'
    union select unnest(cr.also_roles)::text from memberships m join custom_roles cr on cr.id = m.custom_role_id and cr.deleted_at is null
      where m.org_id = p_org and m.deleted_at is null and m.is_active
    union select unnest(coalesce((select m.extra_roles from memberships m where m.org_id = p_org and m.role = 'owner' and m.deleted_at is null limit 1), '{}'))::text
  ) u;
$function$;
revoke all on function public.org_roles_in_use(uuid) from public, anon;

do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.org_add_team_role(uuid,text)'::regprocedure);
  n := replace(d, $x$  if lim is not null and cardinality(cur) + 1 > lim then raise exception 'PLAN_ROLES_LIMIT:%', lim; end if;$x$,
                  $x$  if lim is not null and org_roles_used(p_org, null, array[p_role::app_role]) > lim then
    raise exception 'PLAN_ROLES_LIMIT:%:%', lim, array_to_string(org_roles_in_use(p_org), ',');
  end if;$x$);
  assert n <> d, 'activar rol'; execute n;
end $mig$;
