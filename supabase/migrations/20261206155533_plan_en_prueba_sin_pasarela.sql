do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.set_trial_plan(uuid,text)'::regprocedure);
  n := replace(d, $x$  update organizations set plan_id = p.id, updated_at = now() where id = p_org;
$x$, $x$  perform set_config('veltrix.billing', 'on', true);
  update organizations set plan_id = p.id, updated_at = now() where id = p_org;
  perform set_config('veltrix.billing', '', true);
$x$);
  assert n <> d, 'plan en prueba'; execute n;
end $mig$;
