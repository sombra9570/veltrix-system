do $$ declare d text; begin
  d := pg_get_functiondef('public.permissions_admin'::regproc);
  d := replace(d, 'case when r = ''manager'' and o.street_collectors is not null then manager_street_default(k) else perm_default(r, k) end',
                  'case when r = ''manager'' and o.street_collectors is not null then manager_street_default(k) when r = ''supervisor'' and o.street_collectors is not null and k = ''collector.delete_expenses'' then false else perm_default(r, k) end');
  assert position('collector.delete_expenses' in d) > 0, 'permissions_admin';
  execute d;
end $$;
