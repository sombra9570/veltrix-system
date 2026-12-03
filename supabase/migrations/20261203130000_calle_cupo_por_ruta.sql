-- Cobranza en calle: se paga por RUTA. Cada ruta activa ocupa un cupo contratado (la de un cobrador, la segunda ruta
-- de un mismo cobrador o la ruta propia del administrador). Las rutas son independientes entre sí.

-- Rutas activas que ocupan cupo
create or replace function public.street_routes_used(p_org uuid, p_except uuid default null)
returns int language sql stable security definer set search_path = public as $$
  select count(*)::int from collection_routes r
   where r.org_id = p_org and r.deleted_at is null and r.is_active and r.id is distinct from p_except;
$$;

-- Al crear o reactivar una ruta: no puede pasar el cupo contratado
create or replace function public.street_route_limit()
returns trigger language plpgsql security definer set search_path = public as $$
declare sc int; v_org uuid;
begin
  if new.deleted_at is not null or not new.is_active then return new; end if;
  if tg_op = 'UPDATE' and old.deleted_at is null and old.is_active then return new; end if;
  v_org := coalesce(new.org_id, (select org_id from branches where id = new.branch_id));
  select street_collectors into sc from organizations where id = v_org;
  if sc is null then return new; end if;
  if street_routes_used(v_org, new.id) + 1 > sc then raise exception 'STREET_COLLECTORS_LIMIT:%', sc; end if;
  return new;
end $$;
revoke execute on function public.street_route_limit() from public, anon, authenticated;
drop trigger if exists street_route_limit on public.collection_routes;
create trigger street_route_limit before insert or update of is_active, deleted_at on public.collection_routes
  for each row execute function public.street_route_limit();

-- Alta de cobrador: su ruta nueva ocupa un cupo (si ya tiene ruta, no suma)
do $$ declare d text; begin
  d := pg_get_functiondef('public.enforce_street_limits'::regproc);
  d := replace(d, E'    select count(*) into used from memberships where org_id = new.org_id and role = ''collector'' and is_active and deleted_at is null and id <> new.id;\n    if used + 1 > sc then raise exception ''STREET_COLLECTORS_LIMIT:%'', sc; end if;',
                  E'    used := street_routes_used(new.org_id);\n    if not exists (select 1 from collection_routes r where r.org_id = new.org_id and r.collector_id = new.user_id and r.deleted_at is null and r.is_active)\n       and used + 1 > sc then raise exception ''STREET_COLLECTORS_LIMIT:%'', sc; end if;');
  assert position('street_routes_used' in d) > 0, 'enforce_street_limits'; execute d;
  -- "En uso" = rutas activas
  d := pg_get_functiondef('public.my_street_state'::regproc);
  d := replace(d, '''collectors_used'', used_c,', '''collectors_used'', street_routes_used(p_org),');
  assert position('street_routes_used(p_org)' in d) > 0, 'my_street_state'; execute d;
end $$;

-- Ruta propia del administrador: al activar "Cobrador" en sus roles se crea su ruta y ocupa un cupo
do $$ declare d text; begin
  d := pg_get_functiondef('public.set_owner_roles'::regproc);
  d := replace(d, E'  update memberships set extra_roles = r where org_id = p_org and role = ''owner'' and user_id = auth.uid();\n',
                  E'  update memberships set extra_roles = r where org_id = p_org and role = ''owner'' and user_id = auth.uid();\n  if street_org(p_org) and ''collector'' = any(r)\n     and not exists (select 1 from collection_routes x where x.org_id = p_org and x.collector_id = auth.uid() and x.deleted_at is null) then\n    insert into collection_routes (branch_id, name, collector_id, is_active, created_by)\n    values ((select id from branches where org_id = p_org and deleted_at is null order by created_at limit 1),\n            ''Ruta '' || coalesce((select nullif(trim(full_name), '''') from profiles where id = auth.uid()), ''Administrador''), auth.uid(), true, auth.uid());\n  end if;\n');
  assert position('Administrador' in d) > 0, 'set_owner_roles'; execute d;
end $$;

-- El administrador que activó un rol en "Mis roles" (p. ej. Cobrador) cuenta como ese rol en las sucursales de su empresa
create or replace function public.assert_staff(p_user uuid, p_branch uuid, p_role app_role)
returns void language plpgsql set search_path = public as $$
begin
  if p_user is not null and not exists (
      select 1 from memberships where user_id = p_user and branch_id = p_branch
        and (role = p_role or (p_role = 'cashier' and role = 'reception') or (p_role = 'collector' and role = 'delivery'))
        and is_active and deleted_at is null)
     and not exists (
      select 1 from memberships m join branches b on b.id = p_branch and b.org_id = m.org_id
       where m.user_id = p_user and m.role = 'owner' and p_role = any(m.extra_roles) and m.is_active and m.deleted_at is null) then
    raise exception 'El usuario no tiene el rol % en esta sucursal', p_role;
  end if;
end $$;
