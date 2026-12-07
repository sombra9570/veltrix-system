do $$
declare d text;
begin
  d := pg_get_functiondef('public.route_days(uuid,integer)'::regprocedure);
  d := replace(d, 'limit least(greatest(p_limit, 1), 62)', 'limit 62');
  assert d like '%limit 62%', 'route_days no cambió';
  execute d;
end $$;
