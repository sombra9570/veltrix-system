-- Perfil del taller de la empresa activa (para el menú: "Taller" o "Servicio técnico"). Sale de _workshop_profile.
create or replace function public.my_workshop_profile()
returns text
language sql stable security definer set search_path to 'public'
as $$
  select _workshop_profile(c.id) from companies c
   where c.org_id = (select org_id from profiles where id = auth.uid()) and c.deleted_at is null
   order by c.created_at limit 1;
$$;
revoke all on function public.my_workshop_profile() from public, anon;
grant execute on function public.my_workshop_profile() to authenticated;
