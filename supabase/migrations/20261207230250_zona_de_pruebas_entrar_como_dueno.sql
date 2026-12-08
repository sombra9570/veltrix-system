-- (Corrige la anterior: la membresía de dueño no lleva empresa ni sucursal.)
-- El superadmin entra a un negocio de demostración con el rol elegido. Solo negocios marcados como demo.
-- Mientras está dentro, su cuenta funciona como ese rol (membresía + perfil); al salir se retira todo.
create or replace function public.admin_demo_enter(p_niche text, p_role text) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare v_org uuid; v_company uuid; v_branch uuid; v_uid uuid := auth.uid();
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  select id into v_org from organizations where is_demo and demo_niche = p_niche and deleted_at is null;
  if v_org is null then raise exception 'DEMO_NOT_CREATED'; end if;
  select id into v_company from companies where org_id = v_org and deleted_at is null order by created_at limit 1;
  select id into v_branch from branches where org_id = v_org and deleted_at is null order by created_at limit 1;

  update memberships set is_active = false, deleted_at = now()
   where user_id = v_uid and org_id in (select id from organizations where is_demo) and not (org_id = v_org and role::text = p_role and deleted_at is null);
  insert into profiles (id, org_id, full_name) values (v_uid, v_org, 'Superadmin (prueba)')
  on conflict (id) do update set org_id = excluded.org_id, is_active = true;
  if not exists (select 1 from memberships where user_id = v_uid and org_id = v_org and role::text = p_role and deleted_at is null) then
    insert into memberships (org_id, user_id, company_id, branch_id, role, created_by)
    values (v_org, v_uid, case when p_role = 'owner' then null else v_company end, case when p_role = 'owner' then null else v_branch end, p_role::app_role, v_uid);
  else
    update memberships set is_active = true where user_id = v_uid and org_id = v_org and role::text = p_role and deleted_at is null;
  end if;
  insert into audit_log (org_id, table_name, row_id, action, actor_id, new_data)
  values (v_org, 'organizations', v_org, 'demo_enter', v_uid, jsonb_build_object('niche', p_niche, 'role', p_role));
  return jsonb_build_object('org', v_org, 'role', p_role, 'niche', p_niche);
end $$;
revoke all on function public.admin_demo_enter(text, text) from public, anon;
grant execute on function public.admin_demo_enter(text, text) to authenticated, service_role;
