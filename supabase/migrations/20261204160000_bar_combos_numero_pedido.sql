-- Comida rápida y restaurante:
--   * Cocina y bar por separado: cada producto va a 'cocina', a 'bar' o directo (sin preparación).
--   * Combos: producto de tipo 'combo' (precio propio, opciones y receta como cualquier plato).
--   * Número de pedido del día para mostrador, para llevar y delivery; "Listos para entregar" en Vender.

-- 1) Número de pedido (se reinicia cada día por sucursal)
alter table orders add column if not exists ticket_no int;

create or replace function public.set_ticket_no()
 returns trigger language plpgsql security definer set search_path to 'public'
as $$
declare v_tz text; v_day date;
begin
  if old.status = 'draft' and new.status = 'confirmed' and new.order_type <> 'dine_in' and new.ticket_no is null
     and new.order_type::text in ('counter', 'takeaway', 'delivery') then
    perform pg_advisory_xact_lock(hashtextextended('ticket:' || new.branch_id::text, 0));
    select coalesce(timezone, 'UTC') into v_tz from branches where id = new.branch_id;
    v_day := (now() at time zone v_tz)::date;
    new.ticket_no := coalesce((select max(o.ticket_no) from orders o
                                where o.branch_id = new.branch_id and o.ticket_no is not null
                                  and (o.confirmed_at at time zone v_tz)::date = v_day), 0) + 1;
  end if;
  return new;
end $$;
drop trigger if exists orders_ticket on orders;
create trigger orders_ticket before update on orders for each row execute function set_ticket_no();

create or replace function public.order_ticket(p_order uuid)
 returns int language sql stable security definer set search_path to 'public'
as $$ select o.ticket_no from orders o where o.id = p_order and can_sell(o.branch_id); $$;

-- 2) Cocina: el número de pedido cuando no es de mesa
drop function if exists public.get_kitchen_queue(uuid, text);
create function public.get_kitchen_queue(p_branch uuid, p_station text default null)
 returns table(item_id uuid, order_id uuid, order_type order_type, table_name text, description text, qty numeric, notes text,
               modifiers text, station text, kitchen_status kitchen_status, created_at timestamptz, ticket_no int)
 language sql stable security definer set search_path to 'public'
as $function$
  select oi.id, o.id, o.order_type, t.name, oi.description, oi.qty, oi.notes, null::text,
         p.kitchen_station, oi.kitchen_status, oi.created_at, o.ticket_no
    from order_items oi
    join orders o on o.id = oi.order_id
    join products p on p.id = oi.product_id
    left join dining_tables t on t.id = o.table_id
   where o.branch_id = p_branch and o.status <> 'cancelled'
     and oi.kitchen_status in ('pending','preparing','ready')
     and (p_station is null or p.kitchen_station = p_station)
     and (is_branch_manager(p_branch) or has_branch_role(p_branch, '{kitchen,waiter}'))
   order by oi.created_at;
$function$;
revoke all on function public.get_kitchen_queue(uuid, text) from public, anon;
grant execute on function public.get_kitchen_queue(uuid, text) to authenticated;

-- 3) Pedidos de mostrador / para llevar listos para entregar (todo lo de cocina y bar está listo)
create or replace function public.ready_orders(p_branch uuid)
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $$
begin
  if not can_sell(p_branch) then return '[]'::jsonb; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', o.id, 'no', o.ticket_no, 'type', o.order_type) order by o.confirmed_at)
      from orders o
     where o.branch_id = p_branch and o.status = 'confirmed' and o.order_type::text in ('counter', 'takeaway')
       and o.confirmed_at > now() - interval '1 day'
       and exists (select 1 from order_items i where i.order_id = o.id and i.kitchen_status = 'ready')
       and not exists (select 1 from order_items i where i.order_id = o.id and i.kitchen_status in ('pending', 'preparing'))), '[]'::jsonb);
end $$;

create or replace function public.serve_order(p_order uuid)
 returns void language plpgsql security definer set search_path to 'public'
as $$
declare o orders%rowtype;
begin
  select * into o from orders where id = p_order;
  if not found or not can_sell(o.branch_id) then raise exception 'PERM_DENIED'; end if;
  update order_items set kitchen_status = 'served' where order_id = o.id and kitchen_status = 'ready';
end $$;

revoke all on function public.order_ticket(uuid) from public, anon;
revoke all on function public.ready_orders(uuid) from public, anon;
revoke all on function public.serve_order(uuid) from public, anon;
grant execute on function public.order_ticket(uuid) to authenticated;
grant execute on function public.ready_orders(uuid) to authenticated;
grant execute on function public.serve_order(uuid) to authenticated;

-- 4) Catálogo de Vender: a qué estación va cada producto (para saber si hay que mostrar "Listos")
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.pos_catalog(uuid)'::regprocedure);
  n := replace(d, $x$'mods', product_mods_json(p.id),$x$, $x$'mods', product_mods_json(p.id), 'station', p.kitchen_station,$x$);
  assert n <> d, 'pos_catalog';
  execute n;

  -- 5) Combos desde Productos (como un plato: precio propio, opciones y receta)
  d := pg_get_functiondef('public.save_product(uuid,uuid,text,numeric,product_type,boolean,text,text,boolean)'::regprocedure);
  n := replace(d, $x$if p_type not in ('good', 'service', 'ingredient') then$x$, $x$if p_type not in ('good', 'service', 'ingredient', 'combo') then$x$);
  assert n <> d, 'save_product';
  execute n;

  d := pg_get_functiondef('public.products_admin(uuid)'::regprocedure);
  n := replace(d, $x$p.product_type in ('good', 'service', 'ingredient'))$x$, $x$p.product_type in ('good', 'service', 'ingredient', 'combo'))$x$);
  assert n <> d, 'products_admin';
  execute n;

  -- La estación solo acepta cocina, bar o ninguna
  d := pg_get_functiondef('public.set_product_station(uuid,text)'::regprocedure);
  n := replace(d, $x$  update products set kitchen_station = nullif(trim(coalesce(p_station, '')), '') where id = p_product;$x$,
                  $x$  if nullif(trim(coalesce(p_station, '')), '') is not null and trim(p_station) not in ('cocina', 'bar') then raise exception 'Estación inválida'; end if;
  update products set kitchen_station = nullif(trim(coalesce(p_station, '')), '') where id = p_product;$x$);
  assert n <> d, 'set_product_station';
  execute n;
end $mig$;

-- 6) La cocina debe poder avanzar el estado de un plato aunque el pedido ya esté cerrado (mostrador, mesa enviada a caja).
-- La comparación excluía solo kitchen_status; line_total es calculado y en el disparador "antes" llega vacío.
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.guard_draft_children()'::regprocedure);
  n := replace(d, $x$(to_jsonb(new) - 'kitchen_status') = (to_jsonb(old) - 'kitchen_status')$x$,
                  $x$(to_jsonb(new) - array['kitchen_status', 'line_total']) = (to_jsonb(old) - array['kitchen_status', 'line_total'])$x$);
  assert n <> d, 'guard_draft_children';
  execute n;
end $mig$;
