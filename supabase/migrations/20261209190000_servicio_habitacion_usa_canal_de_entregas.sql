-- Servicios del negocio (Permisos → Servicios).
-- Hotel: "Servicio a la habitación" es su forma de entregar pedidos y usa el mismo canal que el delivery,
-- así que encenderlo o apagarlo enciende o apaga también ese canal (antes lo hacía la pantalla con una segunda llamada).
create or replace function public.set_org_service(p_org uuid, p_key text, p_on boolean)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_keys constant text[] := array['tips', 'reservations', 'split', 'qr_menu', 'mods', 'tickets', 'delivery', 'courses', 'card', 'screen_brand', 'room_service'];
  v_on boolean := coalesce(p_on, false);
  v_canal boolean;  -- este cambio toca el canal de entregas
begin
  if not is_org_owner(p_org) then raise exception 'PERM_DENIED'; end if;
  if p_key <> all (v_keys) then raise exception 'PERM_DENIED'; end if;

  update organizations
     set services = services || jsonb_build_object(p_key, v_on)
                             || case when p_key = 'room_service' then jsonb_build_object('delivery', v_on) else '{}'::jsonb end,
         updated_at = now()
   where id = p_org;

  v_canal := p_key in ('delivery', 'room_service');
  -- Una sola sucursal: encender el canal lo enciende en esa sucursal
  if v_canal and v_on and (select count(*) from branches where org_id = p_org and deleted_at is null and is_active) = 1 then
    update branches set delivery_enabled = true where org_id = p_org and deleted_at is null and is_active;
  end if;
  -- Apagarlo lo apaga en todas
  if v_canal and not v_on then
    update branches set delivery_enabled = false where org_id = p_org and delivery_enabled;
  end if;

  return (select jsonb_object_agg(k, org_service(p_org, k)) from unnest(v_keys) k);
end $function$;
