-- Hotel con servicio a la habitación: el pedido se nombra así (no "Delivery") en la lista y en la nota de entrega
do $mig$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p where p.proname = 'public_store_pickup' and p.pronamespace = 'public'::regnamespace;
  if position($x$coalesce(z.name, 'Delivery')$x$ in d) = 0 then raise exception 'patrón no encontrado'; end if;
  d := replace(d, $x$coalesce(z.name, 'Delivery')$x$,
                  $x$coalesce(z.name, case when org_service(s.org_id, 'room_service') then 'Servicio a la habitación' else 'Delivery' end)$x$);
  execute d;
end $mig$;
