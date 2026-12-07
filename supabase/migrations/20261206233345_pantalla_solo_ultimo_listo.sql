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
  assert n <> d, 'listo'; execute n;
end $mig$;
