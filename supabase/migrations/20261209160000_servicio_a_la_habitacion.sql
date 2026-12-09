-- Servicio a la habitación (Hotel): lo enciende el administrador en Permisos → Servicios.
-- Usa el mismo camino del delivery (cocina → entrega → caja); el pedido lleva el número de habitación en lugar de la dirección.
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.my_org_services()'::regprocedure);
  n := replace(d, $x$'card', 'screen_brand'])$x$, $x$'card', 'screen_brand', 'room_service'])$x$);
  assert n <> d, 'servicios'; execute n;

  d := pg_get_functiondef('public.set_org_service(uuid,text,boolean)'::regprocedure);
  n := replace(d, $x$'card', 'screen_brand')$x$, $x$'card', 'screen_brand', 'room_service')$x$);
  assert n <> d, 'set 1'; d := n;
  n := replace(d, $x$'card', 'screen_brand'])$x$, $x$'card', 'screen_brand', 'room_service'])$x$);
  assert n <> d, 'set 2'; execute n;

  d := pg_get_functiondef('public.public_store(text)'::regprocedure);
  n := replace(d, $x$'delivery', coalesce((select delivery_enabled from branches where id = s.branch_id), false),$x$,
                  $x$'delivery', coalesce((select delivery_enabled from branches where id = s.branch_id), false),
    'room_service', coalesce(org_service(s.org_id, 'room_service'), false),$x$);
  assert n <> d, 'tienda'; execute n;
end $mig$;
