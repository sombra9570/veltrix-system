do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.my_service_alerts(timestamptz)'::regprocedure);
  n := replace(d, $x$select jsonb_build_object('k', case when o.order_type = 'dine_in' and a_tn and not a_kn then 'table_new' else 'kitchen_new' end,
                 'id', o.id, 'title', coalesce(t.name, '#' || o.ticket_no::text), 'type', o.order_type, 'n', sum(oi.qty),
                 'opt', v_owner) e$x$, $x$select jsonb_build_object('k', case when o.order_type = 'dine_in' and a_tn and (not a_kn or v_owner) then 'table_new' else 'kitchen_new' end,
                 'id', o.id, 'title', coalesce(t.name, '#' || o.ticket_no::text), 'type', o.order_type, 'n', sum(oi.qty),
                 'opt', v_owner and not (o.order_type = 'dine_in' and a_tn)) e$x$);
  assert n <> d, 'nuevo'; execute n;
end $mig$;
