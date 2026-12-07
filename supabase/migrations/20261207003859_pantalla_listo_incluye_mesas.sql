do $mig$
declare d text; i int; j int; n text;
begin
  d := pg_get_functiondef('public.public_ready_screen(text)'::regprocedure);
  i := position($x$    'ready', coalesce($x$ in d);
  j := position($x$    'products',$x$ in d);
  assert i > 0 and j > i, 'bloque listo';
  n := substr(d, 1, i - 1) || $x$    -- El último pedido terminado por cocina (mesa o con número): queda en pantalla hasta que se termina el siguiente
    'ready', coalesce((select jsonb_agg(x.label) from (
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
