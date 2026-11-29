-- Los días de una ruta se toman desde la última liquidación (o desde que se abrió la ruta) sin recortar a 14:
-- el periodo de cobro es el que transcurre de una liquidación a otra (máx. 62 días)
do $$
declare d text;
begin
  d := pg_get_functiondef('public.route_days(uuid,integer)'::regprocedure);
  d := replace(d, 'limit least(greatest(p_limit, 1), 62)', 'limit 62');
  assert d like '%limit 62%', 'route_days no cambió';
  execute d;
end $$;
