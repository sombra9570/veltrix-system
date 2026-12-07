do $$ declare d text; begin
  d := pg_get_functiondef('public.manager_access'::regproc);
  d := replace(d, '''routes.invest'', has_perm(''routes.invest'', b));',
    '''routes.invest'', has_perm(''routes.invest'', b),
    ''payments.record_installment'', has_perm(''payments.record_installment'', b),
    ''payments.record_partial'', has_perm(''payments.record_partial'', b),
    ''collector.delete_installments'', has_perm(''collector.delete_installments'', b),
    ''collector.delete_credits'', has_perm(''collector.delete_credits'', b));');
  assert position('collector.delete_credits' in d) > 0, 'manager_access'; execute d;
end $$;
