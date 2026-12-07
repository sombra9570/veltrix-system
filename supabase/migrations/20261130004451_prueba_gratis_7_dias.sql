do $$
declare d text;
begin
  d := pg_get_functiondef('public.create_organization'::regproc);
  d := replace(d, 'now() + interval ''14 days'', (current_date + 14)', 'now() + interval ''7 days'', (current_date + 7)');
  assert d like '%interval ''7 days''%', 'create_organization no cambió';
  execute d;
end $$;
update organizations
   set trial_ends_at = created_at + interval '7 days',
       next_billing_date = (created_at + interval '7 days')::date
 where id in ('f12fba9d-2e78-4e69-9a2e-814f732eb15c', 'bb6604fe-3bba-4e48-a73b-308951792e92');
