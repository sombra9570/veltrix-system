-- Un pago confirmado activa la suscripción: es un cobro, así que lo marca como tal para guard_org_update
-- (igual que reward_referrer), sin depender de que quien registra el pago sea el superadmin.
do $$
declare d text; n text;
begin
  d := pg_get_functiondef('public.on_subscription_paid()'::regprocedure);
  n := replace(d, E'    update organizations', E'    perform set_config(''veltrix.billing'', ''on'', true);\r\n    update organizations');
  n := replace(n, E'where id = new.org_id;', E'where id = new.org_id;\r\n    perform set_config(''veltrix.billing'', ''off'', true);');
  assert n like '%''on'', true);%' and n like '%''off'', true);%', 'on_subscription_paid sin cambios';
  execute n;
end $$;
