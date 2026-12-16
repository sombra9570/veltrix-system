-- Comprobantes por revisar: traen el nombre del método de pago configurado, para no pedir la configuración aparte
do $$
declare d text; n text;
begin
  d := pg_get_functiondef('public.admin_payment_proofs(text)'::regprocedure);
  n := replace(d, '''method'', pp.method)',
    '''method'', pp.method, ''method_name'', (select o->>''name'' from platform_settings ps, jsonb_array_elements(coalesce(ps.value->''others'', ''[]''::jsonb)) o where ps.key = ''payment_methods'' and o->>''id'' = pp.method limit 1))');
  assert n <> d, 'admin_payment_proofs sin cambios';
  execute n;
end $$;
