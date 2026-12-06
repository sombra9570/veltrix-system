-- Delivery: el cliente elige la zona que configuró el administrador (costo, gratis desde un monto, tiempo estimado)
-- y el envío se suma al pedido. Si el negocio no configuró zonas, el envío sigue en 0.
-- Además: aviso al celular del repartidor cuando le asignan un pedido.
do $mig$
declare d text; n text;
begin
  -- La tienda publica sus zonas activas
  d := pg_get_functiondef('public.public_store(text)'::regprocedure);
  n := replace(d, $x$'delivery', coalesce((select delivery_enabled from branches where id = s.branch_id), false),$x$,
                  $x$'delivery', coalesce((select delivery_enabled from branches where id = s.branch_id), false),
    'zones', case when coalesce((select delivery_enabled from branches where id = s.branch_id), false) then
               (select coalesce(jsonb_agg(jsonb_build_object('id', z.id, 'name', z.name, 'fee', z.fee, 'free_over', z.free_over, 'eta_min', z.eta_min) order by z.fee, z.name), '[]'::jsonb)
                  from delivery_zones z where z.branch_id = s.branch_id and z.is_active) else '[]'::jsonb end,$x$);
  assert n <> d, 'zonas en tienda'; execute n;

  -- El pedido lleva la zona elegida
  d := pg_get_functiondef('public.public_store_pickup(text,jsonb,text,text,text,text,text,numeric,numeric,text,text)'::regprocedure);
  n := replace(d, $x$p_reference text DEFAULT NULL::text)$x$, $x$p_reference text DEFAULT NULL::text, p_zone uuid DEFAULT NULL::uuid)$x$);
  n := replace(n, $x$AS $function$
declare s stores%rowtype;$x$, $x$AS $function$
declare z delivery_zones%rowtype; v_fee numeric := 0; s stores%rowtype;$x$);
  n := replace(n, $x$  select id into v_id from delivery_requests where branch_id = s.branch_id and phone = v_phone$x$,
                  $x$  -- Zona de entrega: obligatoria si el negocio tiene zonas activas
  if v_kind = 'delivery' and exists (select 1 from delivery_zones where branch_id = s.branch_id and is_active) then
    select * into z from delivery_zones where id = p_zone and branch_id = s.branch_id and is_active;
    if not found then raise exception 'ZONE_REQUIRED'; end if;
    v_fee := case when z.free_over is not null and v_sub >= z.free_over then 0 else coalesce(z.fee, 0) end;
  end if;
  select id into v_id from delivery_requests where branch_id = s.branch_id and phone = v_phone$x$);
  n := replace(n, $x$notes, pay_pref, subtotal, fee)$x$, $x$notes, pay_pref, subtotal, fee, eta_min)$x$);
  n := replace(n, $x$values (s.org_id, s.branch_id, v_kind, null, case when v_kind = 'pickup' then 'Recojo en tienda' else 'Delivery' end, v_clean,$x$,
                  $x$values (s.org_id, s.branch_id, v_kind, z.id, case when v_kind = 'pickup' then 'Recojo en tienda' else coalesce(z.name, 'Delivery') end, v_clean,$x$);
  n := replace(n, $x$case when p_pay = 'qr' then 'qr' else 'cash' end, round(v_sub, 2), 0)$x$, $x$case when p_pay = 'qr' then 'qr' else 'cash' end, round(v_sub, 2), round(v_fee, 2), z.eta_min)$x$);
  assert n ~ 'p_zone uuid' and n ~ 'ZONE_REQUIRED' and n ~ 'round\(v_fee, 2\), z.eta_min\)' and n ~ 'z.id, case when v_kind' and n ~ 'declare z delivery_zones', 'pedido con zona';
  drop function public.public_store_pickup(text,jsonb,text,text,text,text,text,numeric,numeric,text,text);
  execute n;

end $mig$;

grant execute on function public.public_store_pickup(text,jsonb,text,text,text,text,text,numeric,numeric,text,text,uuid) to anon, authenticated;

create or replace function public.push_claim_driver(p_order uuid)
 returns jsonb language plpgsql security definer set search_path to 'public'
as $function$
declare a delivery_assignments%rowtype; v_n int; v_subs jsonb := '[]'::jsonb; s record; v_cust text;
begin
  select * into a from delivery_assignments where order_id = p_order;
  if not found or a.taken_at < now() - interval '5 minutes' then return null; end if;
  insert into push_log (request_id, event, ref) values (p_order, 'driver', a.driver_id::text || ':' || a.taken_at::text) on conflict do nothing;
  get diagnostics v_n = row_count;
  if v_n = 0 then return null; end if;
  select concat_ws(' · ', r.customer_name, nullif(r.address, '')) into v_cust from delivery_requests r where r.order_id = p_order;
  for s in select endpoint, p256dh, auth, lang from push_subscriptions where user_id = a.driver_id loop
    v_subs := v_subs || jsonb_build_object('endpoint', s.endpoint, 'p256dh', s.p256dh, 'auth', s.auth, 'lang', s.lang, 'role', 'delivery', 'url', '/dashboard/collector/entregas');
  end loop;
  return jsonb_build_object('customer', coalesce(v_cust, ''), 'kind', 'delivery', 'subs', v_subs);
end $function$;
revoke all on function public.push_claim_driver(uuid) from public, anon, authenticated;

do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.push_claim(uuid,text)'::regprocedure);
  n := replace(d, $x$  select * into r from delivery_requests where id = p_request;
  if not found then return push_claim_table(p_request, p_event); end if;$x$,
                  $x$  if p_event = 'driver' then return push_claim_driver(p_request); end if;
  select * into r from delivery_requests where id = p_request;
  if not found then return push_claim_table(p_request, p_event); end if;$x$);
  assert n <> d, 'push'; execute n;
end $mig$;
