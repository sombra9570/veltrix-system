-- Comanda de cocina: suma quién tomó el pedido (mesero/cajero), cuántas personas y la nota del pedido
drop function if exists public.get_kitchen_queue(uuid, text);
create function public.get_kitchen_queue(p_branch uuid, p_station text default null)
 returns table(item_id uuid, order_id uuid, order_type order_type, table_name text, description text, qty numeric, notes text, modifiers text,
   station text, kitchen_status kitchen_status, created_at timestamptz, ticket_no integer, course smallint,
   waiter text, guests integer, order_notes text, order_at timestamptz)
 language sql stable security definer set search_path to 'public'
as $function$
  select oi.id, o.id, o.order_type, t.name, oi.description, oi.qty, oi.notes, null::text,
         p.kitchen_station, oi.kitchen_status, coalesce(oi.fired_at, oi.created_at), o.ticket_no, oi.course,
         nullif(trim(pr.full_name), ''), o.guests, nullif(trim(o.notes), ''), o.created_at
    from order_items oi
    join orders o on o.id = oi.order_id
    join products p on p.id = oi.product_id
    left join dining_tables t on t.id = o.table_id
    left join profiles pr on pr.id = o.vendor_id
   where o.branch_id = p_branch and o.status <> 'cancelled'
     and oi.kitchen_status in ('pending','preparing','ready') and not oi.held
     and (p_station is null or p.kitchen_station = p_station)
     and (is_branch_manager(p_branch) or has_branch_role(p_branch, '{kitchen,waiter}'))
   order by coalesce(oi.fired_at, oi.created_at);
$function$;
revoke all on function public.get_kitchen_queue(uuid, text) from public, anon;
grant execute on function public.get_kitchen_queue(uuid, text) to authenticated;
grant execute on function public.get_kitchen_queue(uuid, text) to service_role;
