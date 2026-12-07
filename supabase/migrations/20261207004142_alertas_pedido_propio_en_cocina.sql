do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.my_service_alerts(timestamptz)'::regprocedure);
  n := replace(d, $x$           and o.vendor_id is distinct from auth.uid()
$x$, '');
  assert n <> d, 'propio'; d := n;
  n := replace(d, $x$'opt', v_owner and not (o.order_type = 'dine_in' and a_tn)) e$x$, $x$'opt', v_owner and not (o.order_type = 'dine_in' and a_tn), 'mine', o.vendor_id = auth.uid()) e$x$);
  assert n <> d, 'marca'; execute n;
end $mig$;
