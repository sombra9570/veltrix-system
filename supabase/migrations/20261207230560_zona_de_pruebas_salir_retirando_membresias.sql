-- (Corrige la anterior: retira la membresía de prueba del todo.)
-- Salir del negocio demo: retira la membresía y el perfil de prueba.
create or replace function public.admin_demo_exit() returns void
language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := auth.uid(); v_org uuid;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  select org_id into v_org from profiles where id = v_uid;
  delete from memberships where user_id = v_uid and org_id in (select id from organizations where is_demo);
  update profiles set org_id = null where id = v_uid and org_id in (select id from organizations where is_demo);
  if v_org is not null then
    insert into audit_log (org_id, table_name, row_id, action, actor_id, new_data)
    select v_org, 'organizations', v_org, 'demo_exit', v_uid, '{}'::jsonb where exists (select 1 from organizations where id = v_org and is_demo);
  end if;
end $$;
revoke all on function public.admin_demo_exit() from public, anon;
grant execute on function public.admin_demo_exit() to authenticated, service_role;
