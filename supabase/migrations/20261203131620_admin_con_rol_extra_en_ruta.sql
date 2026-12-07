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
