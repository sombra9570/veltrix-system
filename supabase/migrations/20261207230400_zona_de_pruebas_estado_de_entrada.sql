-- Dice si el superadmin está dentro de un negocio demo (y con qué rol).
create or replace function public.admin_demo_state() returns jsonb
language sql stable security definer set search_path to 'public' as $$
  select case when not is_platform_admin() then null else (
    select jsonb_build_object('org', m.org_id, 'role', m.role, 'niche', o.demo_niche, 'name', o.name)
      from memberships m join organizations o on o.id = m.org_id and o.is_demo
     where m.user_id = auth.uid() and m.is_active and m.deleted_at is null
     order by m.created_at desc limit 1) end;
$$;
revoke all on function public.admin_demo_state() from public, anon;
grant execute on function public.admin_demo_state() to authenticated, service_role;
