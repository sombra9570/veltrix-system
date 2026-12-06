-- Restaurante: formas de cobro Efectivo, QR y Tarjeta (Tarjeta solo si el negocio la habilitó en "Servicios del restaurante").
-- Servicio nuevo 'card' (apagado por defecto). Otros rubros siguen como estaban.
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.my_org_services()'::regprocedure);
  n := replace(d, $x$array['tips', 'reservations', 'split', 'qr_menu', 'mods', 'tickets', 'delivery', 'courses']$x$, $x$array['tips', 'reservations', 'split', 'qr_menu', 'mods', 'tickets', 'delivery', 'courses', 'card']$x$);
  assert n <> d, 'servicios'; execute n;

  d := pg_get_functiondef('public.set_org_service(uuid,text,boolean)'::regprocedure);
  n := replace(d, $x$('tips', 'reservations', 'split', 'qr_menu', 'mods', 'tickets', 'delivery', 'courses')$x$, $x$('tips', 'reservations', 'split', 'qr_menu', 'mods', 'tickets', 'delivery', 'courses', 'card')$x$);
  assert n <> d, 'set 1'; d := n;
  n := replace(d, $x$array['tips', 'reservations', 'split', 'qr_menu', 'mods', 'tickets', 'delivery', 'courses']$x$, $x$array['tips', 'reservations', 'split', 'qr_menu', 'mods', 'tickets', 'delivery', 'courses', 'card']$x$);
  assert n <> d, 'set 2'; execute n;

  -- El servidor tampoco acepta cobros con tarjeta en un restaurante que no la habilitó
  d := pg_get_functiondef('public.register_payment(uuid,payment_origin,payment_method,numeric,uuid,uuid,uuid[],uuid,timestamptz,uuid)'::regprocedure);
  n := replace(d, $x$  if not org_writable(c.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;$x$,
                  $x$  if not org_writable(c.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if p_method = 'card' and not org_service(c.org_id, 'card')
     and exists (select 1 from branches b join companies co on co.id = b.company_id
                  where b.id = c.branch_id and 'restaurant' = any(co.business_categories)) then
    raise exception 'CARD_OFF';
  end if;$x$);
  assert n <> d, 'cobro'; execute n;
end $mig$;
