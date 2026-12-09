-- La carga de datos pasa a llamarse ..._datos; la función pública además deja encendidos los servicios del rubro
-- (propinas, reservas, dividir cuenta, modificadores y delivery) para poder probar todos los cargos de la demo.
alter function public.admin_demo_seed_comida(uuid) rename to admin_demo_seed_comida_datos;

create or replace function public.admin_demo_seed_comida(p_org uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare o organizations%rowtype;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  select * into o from organizations where id = p_org and is_demo;
  if not found then raise exception 'Solo los negocios de demostración'; end if;
  if o.demo_niche not in ('restaurant', 'fast_food') then return; end if;
  update organizations
     set services = services || jsonb_build_object('tips', true, 'reservations', true, 'split', true, 'mods', true, 'delivery', true)
   where id = p_org;
  update branches set delivery_enabled = true where org_id = p_org and deleted_at is null and is_active;
  perform admin_demo_seed_comida_datos(p_org);
end $function$;

revoke all on function public.admin_demo_seed_comida(uuid), public.admin_demo_seed_comida_datos(uuid) from public, anon;
grant execute on function public.admin_demo_seed_comida(uuid), public.admin_demo_seed_comida_datos(uuid) to authenticated;
