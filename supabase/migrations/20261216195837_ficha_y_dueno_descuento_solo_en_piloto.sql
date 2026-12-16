-- Ficha del superadmin y facturación del dueño: el descuento del piloto se muestra solo mientras la cuenta es piloto.
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.admin_account'::regproc);
  n := replace(d, $x$'founder_pct', case when o.founder_until is not null and current_date < o.founder_until then o.founder_discount_pct else 0 end,$x$,
                  $x$'founder_pct', case when o.is_pilot and o.founder_until is not null and current_date < o.founder_until then o.founder_discount_pct else 0 end,$x$);
  assert n <> d, 'ficha'; execute n;

  d := pg_get_functiondef('public.my_billing'::regproc);
  n := replace(d, $x$'founder_active', o.founder_until is not null and current_date < o.founder_until,$x$,
                  $x$'founder_active', o.is_pilot and o.founder_until is not null and current_date < o.founder_until,$x$);
  assert n <> d, 'facturación del dueño'; execute n;
end $mig$;
