-- Cobranza en calle: la ruta viene con el cobrador. Al dar de alta (o reactivar) un cobrador se crea su ruta;
-- una ruta no se crea suelta ni se pasa a otro cobrador (los clientes ya no se mueven de ruta: ROUTE_LOCKED).
create or replace function public.street_route_for_collector()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_branch uuid; v_name text;
begin
  if new.role <> 'collector' or not new.is_active or new.deleted_at is not null or not street_org(new.org_id) then return new; end if;
  if exists (select 1 from collection_routes r where r.org_id = new.org_id and r.collector_id = new.user_id and r.deleted_at is null) then return new; end if;
  v_branch := coalesce(new.branch_id, (select id from branches where org_id = new.org_id and deleted_at is null order by created_at limit 1));
  if v_branch is null then return new; end if;
  select coalesce(nullif(trim(full_name), ''), 'Cobrador') into v_name from profiles where id = new.user_id;
  insert into collection_routes (branch_id, name, collector_id, is_active, created_by)
  values (v_branch, 'Ruta ' || coalesce(v_name, 'Cobrador'), new.user_id, true, auth.uid());
  return new;
end $$;
revoke execute on function public.street_route_for_collector() from public, anon, authenticated;
drop trigger if exists street_route_for_collector on public.memberships;
create trigger street_route_for_collector after insert or update of role, is_active, deleted_at on public.memberships
  for each row execute function public.street_route_for_collector();

create or replace function public.save_route(p_id uuid, p_branch uuid, p_name text, p_collector uuid, p_active boolean default true)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid; b branches%rowtype; v_street boolean;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not (is_org_owner(b.org_id) or org_delegate_can(b.org_id, 'routes.assign') or (is_branch_manager(b.id) and not street_org(b.org_id))) then raise exception 'Sin permiso'; end if;
  if not org_writable(b.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'Indique el nombre'; end if;
  v_street := street_org(b.org_id);
  if p_id is null then
    if v_street then raise exception 'STREET_ROUTE_WITH_COLLECTOR'; end if;
    insert into collection_routes (branch_id, name, collector_id, is_active, created_by)
    values (b.id, trim(p_name), p_collector, p_active, auth.uid()) returning id into v_id;
  else
    -- En cobranza en calle solo se cambia el nombre: el cobrador de la ruta no se cambia
    update collection_routes set name = trim(p_name),
           collector_id = case when v_street and collector_id is not null then collector_id else p_collector end,
           is_active = p_active
     where id = p_id and branch_id = b.id and deleted_at is null returning id into v_id;
    if v_id is null then raise exception 'Ruta inexistente'; end if;
  end if;
  return v_id;
end $$;

-- Cobradores de calle que ya existían sin ruta
insert into collection_routes (branch_id, name, collector_id, is_active)
select coalesce(m.branch_id, (select id from branches b where b.org_id = m.org_id and b.deleted_at is null order by created_at limit 1)),
       'Ruta ' || coalesce(nullif(trim(p.full_name), ''), 'Cobrador'), m.user_id, true
  from memberships m join organizations o on o.id = m.org_id left join profiles p on p.id = m.user_id
 where o.street_collectors is not null and m.role = 'collector' and m.is_active and m.deleted_at is null
   and not exists (select 1 from collection_routes r where r.collector_id = m.user_id and r.org_id = m.org_id and r.deleted_at is null);
