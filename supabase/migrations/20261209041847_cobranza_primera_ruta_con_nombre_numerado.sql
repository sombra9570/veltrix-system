-- La primera ruta automática se llama "Ruta 1": por número, no por el nombre de quien la tiene
create or replace function public.street_first_route(p_org uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_owner uuid; v_branch uuid;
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
    insert into collection_routes (branch_id, name, collector_id, is_active, created_by)
    values (v_branch, 'Ruta 1', v_owner, true, v_owner);
  exception when others then
    null;
  end;
end $function$;
