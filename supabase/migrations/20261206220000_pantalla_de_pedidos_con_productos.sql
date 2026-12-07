-- Pantalla de pedidos (TV): arriba los productos disponibles de la tienda con su precio (pasando en horizontal),
-- abajo la franja con los números de pedido. Servicio nuevo 'screen_brand' (encendido por defecto):
-- mostrar abajo el nombre de la app y la hora local.
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.org_service(uuid,text)'::regprocedure);
  n := replace(d, $x$else p_key in ('qr_menu', 'tickets') end)$x$, $x$else p_key in ('qr_menu', 'tickets', 'screen_brand') end)$x$);
  assert n <> d, 'por defecto'; execute n;

  d := pg_get_functiondef('public.my_org_services()'::regprocedure);
  n := replace(d, $x$'delivery', 'courses', 'card']$x$, $x$'delivery', 'courses', 'card', 'screen_brand']$x$);
  assert n <> d, 'servicios'; execute n;

  d := pg_get_functiondef('public.set_org_service(uuid,text,boolean)'::regprocedure);
  n := replace(d, $x$'delivery', 'courses', 'card')$x$, $x$'delivery', 'courses', 'card', 'screen_brand')$x$);
  assert n <> d, 'set 1'; d := n;
  n := replace(d, $x$'delivery', 'courses', 'card']$x$, $x$'delivery', 'courses', 'card', 'screen_brand']$x$);
  assert n <> d, 'set 2'; execute n;
end $mig$;

create or replace function public.public_ready_screen(p_token text)
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $function$
declare b branches%rowtype; v_company uuid;
begin
  if coalesce(length(p_token), 0) < 20 then return null; end if;
  select * into b from branches where screen_token = p_token and deleted_at is null;
  if not found or not org_writable(b.org_id) or not org_service(b.org_id, 'tickets') then return null; end if;
  v_company := b.company_id;
  return jsonb_build_object(
    'name', coalesce((select name from stores where branch_id = b.id order by is_published desc limit 1), (select legal_name from companies where id = b.company_id)),
    'currency', (select base_currency from companies where id = v_company),
    'brand', org_service(b.org_id, 'screen_brand'),
    'preparing', coalesce((select jsonb_agg(o.ticket_no order by o.ticket_no) from orders o
        where o.branch_id = b.id and o.status = 'confirmed' and o.ticket_no is not null and o.confirmed_at > now() - interval '12 hours'
          and exists (select 1 from order_items i where i.order_id = o.id and i.kitchen_status in ('pending', 'preparing'))), '[]'::jsonb),
    'ready', coalesce((select jsonb_agg(o.ticket_no order by o.confirmed_at) from orders o
        where o.branch_id = b.id and o.status = 'confirmed' and o.ticket_no is not null and o.confirmed_at > now() - interval '12 hours'
          and exists (select 1 from order_items i where i.order_id = o.id and i.kitchen_status = 'ready')
          and not exists (select 1 from order_items i where i.order_id = o.id and i.kitchen_status in ('pending', 'preparing'))), '[]'::jsonb),
    -- Lo que hoy se puede pedir: productos de la tienda con foto, sin agotar y con existencias
    'products', coalesce((select jsonb_agg(jsonb_build_object('name', x.name, 'price', x.unit_price, 'photo', x.photo_path) order by x.name)
        from (select p.name, p.unit_price, p.photo_path from products p
               where p.company_id = v_company and p.in_store and p.is_active and p.is_sellable and p.deleted_at is null
                 and p.photo_path is not null and not p.sold_out
                 and coalesce(portions_left(p.id, b.id), 1) > 0
                 and (not p.track_stock or exists (select 1 from stock_levels sl join warehouses w on w.id = sl.warehouse_id
                                                    where w.branch_id = b.id and sl.product_id = p.id and sl.qty > 0))
               order by p.name limit 60) x), '[]'::jsonb));
end $function$;

-- La franja muestra solo el último pedido listo: cuando cocina termina el siguiente, el anterior sale de la pantalla
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.public_ready_screen(text)'::regprocedure);
  n := replace(d, $x$    'ready', coalesce((select jsonb_agg(o.ticket_no order by o.confirmed_at) from orders o
        where o.branch_id = b.id and o.status = 'confirmed' and o.ticket_no is not null and o.confirmed_at > now() - interval '12 hours'
          and exists (select 1 from order_items i where i.order_id = o.id and i.kitchen_status = 'ready')
          and not exists (select 1 from order_items i where i.order_id = o.id and i.kitchen_status in ('pending', 'preparing'))), '[]'::jsonb),$x$,
  $x$    'ready', coalesce((select jsonb_agg(x.ticket_no) from (
        select o.ticket_no from orders o
         where o.branch_id = b.id and o.status = 'confirmed' and o.ticket_no is not null and o.confirmed_at > now() - interval '12 hours'
           and exists (select 1 from order_items i where i.order_id = o.id and i.kitchen_status = 'ready')
           and not exists (select 1 from order_items i where i.order_id = o.id and i.kitchen_status in ('pending', 'preparing'))
         order by (select max(i.ready_at) from order_items i where i.order_id = o.id) desc nulls last, o.confirmed_at desc
         limit 1) x), '[]'::jsonb),$x$);
  if n <> d then execute n; end if;
end $mig$;

-- La franja muestra el último pedido terminado por cocina, también de mesas ("Mesa 1"),
-- y queda en pantalla hasta que cocina termina el siguiente (aunque ya se haya servido)
do $mig$
declare d text; i int; j int; n text;
begin
  d := pg_get_functiondef('public.public_ready_screen(text)'::regprocedure);
  i := position($x$    'ready', coalesce($x$ in d);
  j := position($x$    'products',$x$ in d);
  if i = 0 or j <= i then return; end if;
  n := substr(d, 1, i - 1) || $x$    'ready', coalesce((select jsonb_agg(x.label) from (
        select case when o.order_type = 'dine_in' then coalesce(t.name, '—') else o.ticket_no::text end as label
          from orders o left join dining_tables t on t.id = o.table_id
         where o.branch_id = b.id and o.status <> 'cancelled' and o.created_at > now() - interval '12 hours'
           and (o.order_type = 'dine_in' or o.ticket_no is not null)
           and exists (select 1 from order_items i where i.order_id = o.id and i.kitchen_status in ('ready', 'served') and i.ready_at is not null)
           and not exists (select 1 from order_items i where i.order_id = o.id and i.kitchen_status in ('pending', 'preparing') and not i.held)
         order by (select max(i.ready_at) from order_items i where i.order_id = o.id) desc nulls last
         limit 1) x), '[]'::jsonb),
$x$ || substr(d, j);
  execute n;
end $mig$;
