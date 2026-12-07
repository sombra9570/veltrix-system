do $$ declare d text; begin
  d := pg_get_functiondef('public.enforce_plan_limits'::regproc);
  d := replace(d, 'if l.max_users is not null and l.used_users >= l.max_users', 'if l.max_users is not null and l.used_users >= l.max_users and not street_org(new.org_id)');
  assert position('not street_org(new.org_id)
       and not exists' in d) > 0 or position('l.used_users >= l.max_users and not street_org' in d) > 0, 'enforce_plan_limits no cambió';
  execute d;
  d := pg_get_functiondef('public.enforce_worker_slots'::regproc);
  d := replace(d, E'  if not found or l.max_users is null then return new; end if;', E'  if not found or l.max_users is null or street_org(new.org_id) then return new; end if;');
  assert position('street_org(new.org_id)' in d) > 0, 'enforce_worker_slots no cambió';
  execute d;
end $$;
