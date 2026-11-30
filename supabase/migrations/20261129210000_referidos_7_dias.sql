do $$ declare d text; begin
  d := pg_get_functiondef('public.apply_referral'::regproc);
  d := replace(d, 'interval ''30 days''', 'interval ''7 days''');
  assert d like '%created_at + interval ''7 days''%', 'apply_referral no cambió';
  execute d; end $$;
