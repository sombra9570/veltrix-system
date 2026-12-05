-- Restaurante: lo que faltaba frente a los sistemas profesionales.
-- 1) Tiempos del pedido (entrada, fondo, postre): servicio "courses" que enciende el administrador.
--    El fondo y el postre esperan hasta que el mesero los "marcha" (permiso tables.fire).
-- 2) Pantalla de pedidos listos para una TV (enlace por sucursal, sin cuenta), con los números de pedido.
-- 3) Clientes frecuentes: la mesa puede llevar el cliente (permiso tables.customer) y Reportes muestra los que más vuelven.
-- 4) El mesero no cobra ni gestiona el delivery: se le quitan los permisos de Delivery que había recibido por error.

alter table public.order_items add column if not exists course smallint check (course between 1 and 3);
alter table public.order_items add column if not exists held boolean not null default false;
alter table public.order_items add column if not exists fired_at timestamptz;
alter table public.branches add column if not exists screen_token text unique;

do $mig$
declare d text; n text;
begin
  -- Permisos nuevos
  d := pg_get_functiondef('public.perm_catalog()'::regprocedure);
  n := replace(d, $x$'delivery.assign', 'delivery.cash']$x$, $x$'delivery.assign', 'delivery.cash', 'tables.fire', 'tables.customer']$x$);
  assert n <> d, 'catálogo'; execute n;

  d := pg_get_functiondef('public.role_offered_keys_base(text)'::regprocedure);
  -- Mesero: sin Delivery (no cobra ni despacha); con marchar tiempos y cliente de la mesa
  n := replace(d, $x$when 'waiter' then array['products.see_code','sales.cancel_request','tables.remove_item','tables.void_sent','tables.discount','tables.transfer','tables.others','tables.close','tables.split','tables.reopen','tables.reservations','tables.release','delivery.view','delivery.accept','delivery.assign','delivery.cash']$x$,
                  $x$when 'waiter' then array['products.see_code','sales.cancel_request','tables.remove_item','tables.void_sent','tables.discount','tables.transfer','tables.others','tables.close','tables.split','tables.reopen','tables.reservations','tables.release','tables.fire','tables.customer']$x$);
  assert n <> d, 'ofrecidos mesero'; d := n;
  -- Cajero y encargado
  n := replace(d, $x$'tables.release','delivery.view','delivery.accept','delivery.assign','delivery.cash']$x$, $x$'tables.release','delivery.view','delivery.accept','delivery.assign','delivery.cash','tables.fire','tables.customer']$x$);
  assert n <> d, 'ofrecidos cajero'; execute n;

  d := pg_get_functiondef('public.role_default_keys(text)'::regprocedure);
  n := replace(d, $x$when 'waiter' then array['products.see_code','sales.cancel_request','tables.transfer','tables.others','tables.close','tables.split','tables.release']$x$,
                  $x$when 'waiter' then array['products.see_code','sales.cancel_request','tables.transfer','tables.others','tables.close','tables.split','tables.release','tables.fire','tables.customer']$x$);
  assert n <> d, 'defecto mesero'; d := n;
  n := replace(d, $x$'tables.release','delivery.view','delivery.accept','delivery.cash']$x$, $x$'tables.release','delivery.view','delivery.accept','delivery.cash','tables.customer']$x$);
  assert n <> d, 'defecto cajero'; execute n;

  -- Servicio "Tiempos del pedido" (apagado por defecto)
  d := pg_get_functiondef('public.my_org_services()'::regprocedure);
  n := replace(d, $x$'tickets', 'delivery']$x$, $x$'tickets', 'delivery', 'courses']$x$);
  assert n <> d, 'servicios'; execute n;
  d := pg_get_functiondef('public.set_org_service(uuid,text,boolean)'::regprocedure);
  n := replace(d, $x$('tips', 'reservations', 'split', 'qr_menu', 'mods', 'tickets', 'delivery')$x$, $x$('tips', 'reservations', 'split', 'qr_menu', 'mods', 'tickets', 'delivery', 'courses')$x$);
  assert n <> d, 'servicio claves'; d := n;
  n := replace(d, $x$'tickets', 'delivery']) k);$x$, $x$'tickets', 'delivery', 'courses']) k);$x$);
  assert n <> d, 'servicio respuesta'; execute n;

  -- Pedir en la mesa con tiempo: fondo y postre esperan hasta marcharlos (si ese tiempo ya salió, van directo)
  d := pg_get_functiondef('public.add_table_items(uuid,jsonb,uuid)'::regprocedure);
  n := replace(d, $x$declare o orders%rowtype; it jsonb; pr products%rowtype; v_qty numeric; v_new int; v_opt jsonb; v_item uuid;$x$,
                  $x$declare o orders%rowtype; it jsonb; pr products%rowtype; v_qty numeric; v_new int; v_opt jsonb; v_item uuid; v_course smallint; v_courses boolean;$x$);
  assert n <> d, 'add declare'; d := n;
  n := replace(d, $x$  for it in select * from jsonb_array_elements(p_items) loop
    v_qty := (it->>'qty')::numeric;$x$, $x$  v_courses := org_service(o.org_id, 'courses');
  for it in select * from jsonb_array_elements(p_items) loop
    v_qty := (it->>'qty')::numeric;
    v_course := case when v_courses and it->>'course' in ('1', '2', '3') then (it->>'course')::smallint end;$x$);
  assert n <> d, 'add course'; d := n;
  n := replace(d, $x$    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate, notes)
    values (o.org_id, o.id, pr.id, pr.name || coalesce(' · ' || (v_opt->>'label'), ''), v_qty,
            pr.unit_price + (v_opt->>'delta')::numeric, pr.tax_rate,
            nullif(left(trim(coalesce(it->>'notes', '')), 200), ''))$x$,
                  $x$    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate, notes, course, held)
    values (o.org_id, o.id, pr.id, pr.name || coalesce(' · ' || (v_opt->>'label'), ''), v_qty,
            pr.unit_price + (v_opt->>'delta')::numeric, pr.tax_rate,
            nullif(left(trim(coalesce(it->>'notes', '')), 200), ''), v_course,
            coalesce(v_course, 1) > 1 and not exists (select 1 from order_items x where x.order_id = o.id and x.course = v_course and x.fired_at is not null))$x$);
  assert n <> d, 'add insert'; execute n;

  -- La cuenta de la mesa muestra el tiempo de cada plato, si espera, y el cliente
  d := pg_get_functiondef('public.table_order(uuid)'::regprocedure);
  n := replace(d, $x$'notes', i.notes, 'kitchen', i.kitchen_status)$x$, $x$'notes', i.notes, 'kitchen', i.kitchen_status, 'course', i.course, 'held', i.held)$x$);
  assert n <> d, 'table_order items'; d := n;
  n := replace(d, $x$    'table', (select name from dining_tables where id = o.table_id),$x$,
                  $x$    'table', (select name from dining_tables where id = o.table_id),
    'courses', org_service(o.org_id, 'courses'),
    'customer', (select jsonb_build_object('id', c.id, 'name', c.name, 'phone', c.phone,
                   'visits', (select count(*) from orders x where x.customer_id = c.id and x.status = 'confirmed'))
                   from customers c where c.id = o.customer_id and not c.is_walk_in),$x$);
  assert n <> d, 'table_order cliente'; execute n;

  -- Reportes: clientes frecuentes
  d := pg_get_functiondef('public.report_summary(uuid,uuid,date,date)'::regprocedure);
  n := replace(d, $x$o.tip_amount, o.table_id, o.guests
        from orders o left join loans$x$, $x$o.tip_amount, o.table_id, o.guests, o.customer_id
        from orders o left join loans$x$);
  assert n <> d, 'reporte ord'; d := n;
  n := replace(d, $x$      'restaurant', jsonb_build_object(
        'tips', (select coalesce(sum(tip_amount), 0) from ord),$x$, $x$      'restaurant', jsonb_build_object(
        'tips', (select coalesce(sum(tip_amount), 0) from ord),
        'customers', (select coalesce(jsonb_agg(jsonb_build_object('name', c.name, 'phone', c.phone, 'visits', x.n, 'total', x.s) order by x.n desc, x.s desc), '[]'::jsonb)
                        from (select customer_id, count(*) as n, sum(total_amount) as s from ord where customer_id is not null group by customer_id
                               order by count(*) desc, sum(total_amount) desc limit 10) x
                        join customers c on c.id = x.customer_id and not c.is_walk_in),$x$);
  assert n <> d, 'reporte clientes'; execute n;
end $mig$;

-- Cocina: los platos que esperan su tiempo no aparecen hasta marcharlos; se ve el tiempo de cada uno
drop function if exists public.get_kitchen_queue(uuid, text);
create function public.get_kitchen_queue(p_branch uuid, p_station text default null)
 returns table(item_id uuid, order_id uuid, order_type order_type, table_name text, description text, qty numeric, notes text,
               modifiers text, station text, kitchen_status kitchen_status, created_at timestamptz, ticket_no integer, course smallint)
 language sql stable security definer set search_path to 'public'
as $function$
  select oi.id, o.id, o.order_type, t.name, oi.description, oi.qty, oi.notes, null::text,
         p.kitchen_station, oi.kitchen_status, coalesce(oi.fired_at, oi.created_at), o.ticket_no, oi.course
    from order_items oi
    join orders o on o.id = oi.order_id
    join products p on p.id = oi.product_id
    left join dining_tables t on t.id = o.table_id
   where o.branch_id = p_branch and o.status <> 'cancelled'
     and oi.kitchen_status in ('pending','preparing','ready') and not oi.held
     and (p_station is null or p.kitchen_station = p_station)
     and (is_branch_manager(p_branch) or has_branch_role(p_branch, '{kitchen,waiter}'))
   order by coalesce(oi.fired_at, oi.created_at);
$function$;
revoke all on function public.get_kitchen_queue(uuid, text) from public, anon;
grant execute on function public.get_kitchen_queue(uuid, text) to authenticated;

-- Marchar un tiempo: la cocina lo recibe en ese momento
create or replace function public.fire_course(p_order uuid, p_course int)
 returns int language plpgsql security definer set search_path to 'public'
as $function$
declare o orders%rowtype; v_n int;
begin
  select * into o from orders where id = p_order for update;
  if not found or o.status <> 'draft' then raise exception 'La cuenta ya está cerrada'; end if;
  perform table_check(o, 'tables.fire');
  if p_course not in (2, 3) then raise exception 'COURSE_INVALID'; end if;
  update order_items set held = false, fired_at = now() where order_id = o.id and course = p_course and held;
  get diagnostics v_n = row_count;
  return v_n;
end $function$;

-- Cliente de la mesa: elegir uno existente o anotar nombre y teléfono (si el teléfono ya existe, se usa ese cliente)
create or replace function public.set_table_customer(p_order uuid, p_customer uuid, p_name text, p_phone text)
 returns jsonb language plpgsql security definer set search_path to 'public'
as $function$
declare o orders%rowtype; v_id uuid; v_phone text := nullif(regexp_replace(coalesce(p_phone, ''), '[^0-9+]', '', 'g'), '');
begin
  select * into o from orders where id = p_order for update;
  if not found or o.status <> 'draft' then raise exception 'La cuenta ya está cerrada'; end if;
  perform table_check(o, 'tables.customer');
  if p_customer is not null then
    select id into v_id from customers where id = p_customer and company_id = o.company_id and deleted_at is null and not is_walk_in;
    if v_id is null then raise exception 'CUSTOMER_INVALID'; end if;
  elsif coalesce(trim(p_name), '') = '' and v_phone is null then
    v_id := walk_in_customer(o.branch_id);  -- quitar el cliente
  else
    if length(trim(coalesce(p_name, ''))) < 2 then raise exception 'CUSTOMER_INVALID'; end if;
    if v_phone is not null then
      select id into v_id from customers where company_id = o.company_id and deleted_at is null and not is_walk_in
        and regexp_replace(coalesce(phone, ''), '[^0-9+]', '', 'g') = v_phone limit 1;
    end if;
    if v_id is null then
      insert into customers (org_id, company_id, branch_id, name, phone, created_by)
      values (o.org_id, o.company_id, o.branch_id, left(trim(p_name), 120), v_phone, auth.uid())
      returning id into v_id;
    end if;
  end if;
  update orders set customer_id = v_id where id = o.id;
  return (select jsonb_build_object('id', c.id, 'name', c.name, 'phone', c.phone,
            'visits', (select count(*) from orders x where x.customer_id = c.id and x.status = 'confirmed'))
          from customers c where c.id = v_id and not c.is_walk_in);
end $function$;

-- Buscar clientes por nombre o teléfono para la mesa
create or replace function public.table_customer_search(p_order uuid, p_q text)
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $function$
declare o orders%rowtype; v_q text := lower(trim(coalesce(p_q, '')));
begin
  select * into o from orders where id = p_order;
  if not found then raise exception 'PERM_DENIED'; end if;
  perform table_check(o, 'tables.customer');
  if length(v_q) < 2 then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'phone', c.phone) order by c.name)
    from (select * from customers c where c.company_id = o.company_id and c.deleted_at is null and not c.is_walk_in
            and (lower(c.name) like '%' || v_q || '%' or coalesce(c.phone, '') like '%' || v_q || '%') order by c.name limit 8) c), '[]'::jsonb);
end $function$;

-- Pantalla de pedidos listos (TV): enlace por sucursal que no pide cuenta
create or replace function public.ready_screen_info(p_branch uuid, p_regenerate boolean default false)
 returns text language plpgsql security definer set search_path to 'public'
as $function$
declare v_tok text;
begin
  if not is_branch_manager(p_branch) then raise exception 'PERM_DENIED'; end if;
  select screen_token into v_tok from branches where id = p_branch;
  if v_tok is null or p_regenerate then
    v_tok := replace(gen_random_uuid()::text, '-', '');
    update branches set screen_token = v_tok where id = p_branch;
  end if;
  return v_tok;
end $function$;

create or replace function public.public_ready_screen(p_token text)
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  if coalesce(length(p_token), 0) < 20 then return null; end if;
  select * into b from branches where screen_token = p_token and deleted_at is null;
  if not found or not org_writable(b.org_id) or not org_service(b.org_id, 'tickets') then return null; end if;
  return jsonb_build_object(
    'name', coalesce((select name from stores where branch_id = b.id order by is_published desc limit 1), (select legal_name from companies where id = b.company_id)),
    'preparing', coalesce((select jsonb_agg(o.ticket_no order by o.ticket_no) from orders o
        where o.branch_id = b.id and o.status = 'confirmed' and o.ticket_no is not null and o.confirmed_at > now() - interval '12 hours'
          and exists (select 1 from order_items i where i.order_id = o.id and i.kitchen_status in ('pending', 'preparing'))), '[]'::jsonb),
    'ready', coalesce((select jsonb_agg(o.ticket_no order by o.confirmed_at) from orders o
        where o.branch_id = b.id and o.status = 'confirmed' and o.ticket_no is not null and o.confirmed_at > now() - interval '12 hours'
          and exists (select 1 from order_items i where i.order_id = o.id and i.kitchen_status = 'ready')
          and not exists (select 1 from order_items i where i.order_id = o.id and i.kitchen_status in ('pending', 'preparing'))), '[]'::jsonb));
end $function$;

revoke all on function public.fire_course(uuid, int) from public, anon;
revoke all on function public.set_table_customer(uuid, uuid, text, text) from public, anon;
revoke all on function public.table_customer_search(uuid, text) from public, anon;
revoke all on function public.ready_screen_info(uuid, boolean) from public, anon;
grant execute on function public.fire_course(uuid, int) to authenticated;
grant execute on function public.set_table_customer(uuid, uuid, text, text) to authenticated;
grant execute on function public.table_customer_search(uuid, text) to authenticated;
grant execute on function public.ready_screen_info(uuid, boolean) to authenticated;
grant execute on function public.public_ready_screen(text) to anon, authenticated;
