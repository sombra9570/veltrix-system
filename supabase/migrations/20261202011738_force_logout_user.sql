-- Al cambiar correo o contraseña de un trabajador: se cierran sus sesiones y se liberan sus dispositivos
create or replace function public.force_logout_user(p_user uuid)
returns void language plpgsql security definer set search_path = public, auth as $$
begin
  update public.user_devices set released_at = now() where user_id = p_user and released_at is null;
  delete from auth.refresh_tokens where user_id = p_user::text;
  delete from auth.sessions where user_id = p_user;
end $$;
revoke execute on function public.force_logout_user(uuid) from public, anon, authenticated;
grant execute on function public.force_logout_user(uuid) to service_role;
