-- Reportes de restaurante: propinas por mozo, ventas por mesa, comensales y gasto por persona,
-- platos menos vendidos, tiempo de cocina, anulaciones y descuentos.

-- Hora en que cocina marca "listo" (para medir el tiempo de preparación)
alter table order_items add column if not exists ready_at timestamptz;

create or replace function public.set_item_ready_at()
 returns trigger language plpgsql security definer set search_path to 'public'
as $$
begin
  if new.kitchen_status = 'ready' and old.kitchen_status is distinct from 'ready' and new.ready_at is null then
    new.ready_at := now();
  end if;
  return new;
end $$;
drop trigger if exists order_items_ready_at on order_items;
create trigger order_items_ready_at before update of kitchen_status on order_items
  for each row execute function set_item_ready_at();

do $mig$
declare d text; n text;
begin
  -- El cambio de estado de cocina en un pedido cerrado no debe frenarse por la hora de "listo"
  d := pg_get_functiondef('public.guard_draft_children()'::regprocedure);
  n := replace(d, $x$array['kitchen_status', 'line_total']$x$, $x$array['kitchen_status', 'line_total', 'ready_at']$x$);
  assert n <> d, 'guard_draft_children';
  execute n;

  d := pg_get_functiondef('public.report_summary(uuid,uuid,date,date)'::regprocedure);
  -- el pedido trae propina, mesa y comensales
  n := replace(d, $x$select o.id, (o.total_amount - coalesce(l.principal, 0)) as total_amount, o.confirmed_at, o.vendor_id, o.payment_condition, o.order_type$x$,
                  $x$select o.id, (o.total_amount - coalesce(l.principal, 0)) as total_amount, o.confirmed_at, o.vendor_id, o.payment_condition, o.order_type,
             o.tip_amount, o.table_id, o.guests$x$);
  n := replace(n, $x$      'branches', (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name,$x$,
                  $x$      'restaurant', jsonb_build_object(
        'tips', (select coalesce(sum(tip_amount), 0) from ord),
        'covers', (select coalesce(sum(guests), 0) from ord where order_type = 'dine_in'),
        'per_cover', (select case when coalesce(sum(guests), 0) > 0 then round(sum(total_amount - tip_amount) / sum(guests), 2) end
                        from ord where order_type = 'dine_in'),
        'waiters', (select coalesce(jsonb_agg(jsonb_build_object('name', coalesce(pr.full_name, '—'), 'tables', n, 'total', s, 'tips', tp) order by s desc), '[]'::jsonb)
                      from (select vendor_id, count(*) as n, sum(total_amount) as s, sum(tip_amount) as tp from ord where order_type = 'dine_in' group by vendor_id) x
                      left join profiles pr on pr.id = x.vendor_id),
        'tables', (select coalesce(jsonb_agg(jsonb_build_object('name', coalesce(t.name, '—'), 'count', n, 'total', s, 'guests', g) order by s desc), '[]'::jsonb)
                     from (select table_id, count(*) as n, sum(total_amount) as s, coalesce(sum(guests), 0) as g from ord where table_id is not null group by table_id) x
                     left join dining_tables t on t.id = x.table_id),
        'bottom_products', (select coalesce(jsonb_agg(x order by (x->>'qty')::numeric), '[]'::jsonb) from (
                     select jsonb_build_object('name', min(oi.description), 'qty', sum(oi.qty), 'total', sum(oi.line_total)) as x
                       from order_items oi join ord on ord.id = oi.order_id and ord.order_type <> 'loan'
                      where oi.kitchen_status is distinct from 'cancelled'
                      group by coalesce(oi.product_id::text, oi.description)
                      order by sum(oi.qty) asc limit 5) t),
        'prep_minutes', (select round(avg(extract(epoch from oi.ready_at - oi.created_at)) / 60, 1)
                           from order_items oi join orders o on o.id = oi.order_id
                          where o.branch_id = any(v_branches) and oi.ready_at >= v_from and oi.ready_at < v_to and oi.ready_at > oi.created_at),
        'voids', (select jsonb_build_object('count', count(*), 'amount', coalesce(sum(oi.qty * oi.unit_price), 0))
                    from audit_log a left join order_items oi on oi.id = a.row_id
                   where a.action = 'item_void' and a.branch_id = any(v_branches) and a.created_at >= v_from and a.created_at < v_to),
        'discounts', (select coalesce(sum((a.new_data->>'amount')::numeric), 0) from audit_log a
                       where a.action = 'sale_discount' and a.branch_id = any(v_branches) and a.created_at >= v_from and a.created_at < v_to)),
      'branches', (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name,$x$);
  assert n <> d and position('''restaurant''' in n) > 0 and position('o.tip_amount, o.table_id' in n) > 0, 'report_summary';
  execute n;
end $mig$;
