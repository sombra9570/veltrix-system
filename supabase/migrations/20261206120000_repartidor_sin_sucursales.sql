-- Repartidor: basta con el servicio Delivery encendido (Permisos → Servicios); ya no exige activarlo en una sucursal.
-- Un negocio sin sucursales (una sola) queda con el delivery encendido al prender el servicio.
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.org_add_team_role(uuid,text)'::regprocedure);
  n := replace(d, $x$and not exists (select 1 from branches b where b.org_id = p_org and b.delivery_enabled and b.deleted_at is null) then$x$,
                  $x$and not org_delivery_on(p_org) then$x$);
  assert n <> d, 'activar rol'; execute n;

  d := pg_get_functiondef('public.role_allowed_in_company(uuid,text)'::regprocedure);
  n := replace(d, $x$and exists (select 1 from branches b where b.company_id = p_company and b.delivery_enabled and b.deleted_at is null)$x$,
                  $x$and org_delivery_on((select org_id from companies where id = p_company))$x$);
  assert n <> d, 'rol en empresa'; execute n;

  d := pg_get_functiondef('public.set_org_service(uuid,text,boolean)'::regprocedure);
  n := replace(d, $x$  if p_key = 'delivery' and not coalesce(p_on, false) then$x$,
                  $x$  -- Sin sucursales (una sola): encender el servicio enciende el delivery de esa sucursal
  if p_key = 'delivery' and coalesce(p_on, false)
     and (select count(*) from branches where org_id = p_org and deleted_at is null and is_active) = 1 then
    update branches set delivery_enabled = true where org_id = p_org and deleted_at is null and is_active;
  end if;
  if p_key = 'delivery' and not coalesce(p_on, false) then$x$);
  assert n <> d, 'servicio'; execute n;
end $mig$;
