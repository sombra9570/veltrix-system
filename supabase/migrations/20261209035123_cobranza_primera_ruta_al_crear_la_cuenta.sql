-- Cuenta nueva de cobranza en calle: nace con su primera ruta (sin clientes) a nombre del administrador, que ya viene con el perfil de Cobrador habilitado.
-- Solo cuentas recién creadas y sin rutas; nunca debe impedir crear la cuenta.
create or replace function public.street_first_route(p_org uuid)
returns void language plpgsql security definer set search_path = public as $f$
declare v_owner uuid; v_branch uuid; v_name text;
begin
  begin
    if not street_org(p_org) then return; end if;
    if not exists (select 1 from organizations where id = p_org and created_at > now() - interval '1 day') then return; end if;
    if exists (select 1 from collection_routes where org_id = p_org and deleted_at is null) then return; end if;
    select user_id into v_owner from memberships where org_id = p_org and role = 'owner' and is_active and deleted_at is null order by created_at limit 1;
    select id into v_branch from branches where org_id = p_org and deleted_at is null order by created_at limit 1;
    if v_owner is null or v_branch is null then return; end if;
    update memberships set extra_roles = array(select distinct unnest(coalesce(extra_roles, '{}') || '{collector}'::app_role[]))
     where org_id = p_org and role = 'owner' and user_id = v_owner;
    select coalesce(nullif(trim(full_name), ''), 'Administrador') into v_name from profiles where id = v_owner;
    insert into collection_routes (branch_id, name, collector_id, is_active, created_by)
    values (v_branch, 'Ruta ' || v_name, v_owner, true, v_owner);
  exception when others then
    null;
  end;
end $f$;
revoke execute on function public.street_first_route(uuid) from public, anon, authenticated;

create or replace function public.street_first_route_trg()
returns trigger language plpgsql security definer set search_path = public as $f$
begin
  if tg_table_name = 'memberships' and new.role <> 'owner' then return new; end if;
  perform street_first_route(new.org_id);
  return new;
end $f$;
revoke execute on function public.street_first_route_trg() from public, anon, authenticated;

drop trigger if exists street_first_route_membership on public.memberships;
create trigger street_first_route_membership after insert on public.memberships
  for each row execute function public.street_first_route_trg();
drop trigger if exists street_first_route_branch on public.branches;
create trigger street_first_route_branch after insert on public.branches
  for each row execute function public.street_first_route_trg();
