-- Pagos por la pasarela: igual que los pagos registrados a mano, no terminan el piloto.
-- El piloto termina en su fecha o cuando el superadmin lo termina.
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.billing_apply'::regproc);
  n := replace(d, $x$           plan_id = coalesce(v_plan, plan_id),
           is_pilot = false,
$x$, $x$           plan_id = coalesce(v_plan, plan_id),
$x$);
  n := replace(n, $x$billing_subscription_id = coalesce(billing_subscription_id, v_sub), is_pilot = false$x$,
                  $x$billing_subscription_id = coalesce(billing_subscription_id, v_sub)$x$);
  assert n <> d and n !~ 'is_pilot', 'pasarela'; execute n;
end $mig$;
