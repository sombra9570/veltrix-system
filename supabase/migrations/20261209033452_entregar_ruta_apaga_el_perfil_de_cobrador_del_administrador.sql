-- Al entregar su única ruta a otro cobrador, el perfil de Cobrador del administrador queda apagado.
create or replace function public.save_route(p_id uuid, p_branch uuid, p_name text, p_collector uuid, p_active boolean default true)
returns uuid language plpgsql security definer set search_path = public as $function$
declare v_id uuid; b branches%rowtype; v_old uuid;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not (is_org_owner(b.org_id) or org_delegate_can(b.org_id, 'routes.assign') or (is_branch_manager(b.id) and not street_org(b.org_id))) then raise exception 'Sin permiso'; end if;
  if not org_writable(b.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'Indique el nombre'; end if;
  if p_id is null then
    -- Cobranza en calle: la ruta viene con el cobrador (se crea al darlo de alta)
    if street_org(b.org_id) then raise exception 'STREET_ROUTE_WITH_COLLECTOR'; end if;
    insert into collection_routes (branch_id, name, collector_id, is_active, created_by)
    values (b.id, trim(p_name), p_collector, p_active, auth.uid()) returning id into v_id;
  else
    -- La ruta (con sus clientes) se puede entregar a otro cobrador
    select collector_id into v_old from collection_routes where id = p_id and branch_id = b.id and deleted_at is null;
    update collection_routes set name = trim(p_name), collector_id = p_collector, is_active = p_active
     where id = p_id and branch_id = b.id and deleted_at is null returning id into v_id;
    if v_id is null then raise exception 'Ruta inexistente'; end if;
    -- Si el administrador entregó su única ruta, su perfil de Cobrador queda apagado
    if street_org(b.org_id) and v_old is not null and v_old is distinct from p_collector
       and not exists (select 1 from collection_routes x where x.org_id = b.org_id and x.collector_id = v_old and x.deleted_at is null) then
      update memberships set extra_roles = array_remove(extra_roles, 'collector')
       where org_id = b.org_id and role = 'owner' and user_id = v_old;
    end if;
  end if;
  return v_id;
end $function$;
