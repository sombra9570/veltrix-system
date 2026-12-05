-- Cuántas sucursales activas tiene la organización de quien mira (con una sola, la sucursal no se nombra en pantalla)
create or replace function public.my_org_branch_count()
 returns int language sql stable security definer set search_path to 'public'
as $$
  select count(*)::int from branches b
   where b.org_id = (select org_id from profiles where id = auth.uid()) and b.deleted_at is null and b.is_active;
$$;
revoke all on function public.my_org_branch_count() from public, anon;
grant execute on function public.my_org_branch_count() to authenticated;
