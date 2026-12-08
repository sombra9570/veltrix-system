-- El perfil del superadmin puede salir de un negocio demo (o pasar a otro demo). Para cualquier otro caso la regla no cambia:
-- un usuario no cambia de organización.
create or replace function public.guard_profile_update() returns trigger
language plpgsql security definer set search_path to 'public' as $$
begin
  if old.org_id is not null and new.org_id is distinct from old.org_id
     and not (old.id = auth.uid() and is_platform_admin()
              and exists (select 1 from organizations o where o.id = old.org_id and o.is_demo)
              and (new.org_id is null or exists (select 1 from organizations o where o.id = new.org_id and o.is_demo))) then
    raise exception 'Un usuario no puede cambiar de organización';
  end if;
  if new.is_active is distinct from old.is_active and auth.uid() is not null
     and not is_org_owner(old.org_id) then
    raise exception 'Solo el Owner puede activar o desactivar usuarios';
  end if;
  return new;
end $$;
