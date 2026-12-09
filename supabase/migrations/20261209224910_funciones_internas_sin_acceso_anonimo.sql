-- Regla de la base (docs/CAMBIOS-BASE-DE-DATOS.md, punto 5): cada función termina con
-- "revoke all … from public, anon" y se da solo a quien la usa. Estas funciones internas
-- o del panel quedaron abiertas a visitantes sin sesión. Las de la tienda, la mesa,
-- la pantalla de pedidos listos y el registro (public_*, referral_valid) siguen abiertas.
do $$
declare f record;
begin
  for f in
    select p.oid::regprocedure as sig, p.prorettype = 'trigger'::regtype as es_trigger
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.prosecdef
       and has_function_privilege('anon', p.oid, 'execute')
       and p.proname !~ '^public_' and p.proname <> 'referral_valid'
  loop
    execute format('revoke all on function %s from public, anon', f.sig);
    if f.es_trigger then
      execute format('grant execute on function %s to service_role', f.sig);
    else
      execute format('grant execute on function %s to authenticated, service_role', f.sig);
    end if;
  end loop;
end $$;
