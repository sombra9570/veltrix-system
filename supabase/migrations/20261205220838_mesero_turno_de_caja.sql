do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.validate_shift_staff()'::regprocedure);
  n := replace(d, $x$    perform assert_staff(new.cashier_id, new.branch_id, 'cashier');$x$,
                  $x$    if not (new.cashier_id = auth.uid() and can_charge_tables(new.branch_id)) then
      perform assert_staff(new.cashier_id, new.branch_id, 'cashier');
    end if;$x$);
  assert n <> d, 'turno'; execute n;
end $mig$;
