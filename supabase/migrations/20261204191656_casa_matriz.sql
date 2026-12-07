-- La primera sucursal de cada empresa se llama "Casa matriz"; las demás llevan el nombre que les pone el administrador.
-- Cobranza en calle no cambia (sigue "Sucursal Principal"). Las sucursales ya creadas no se renombran.
do $mig$
declare d text; n text; v_expr text := $x$case when exists (select 1 from org_modules om where om.org_id = c.org_id and om.module = 'field_collection') then 'Sucursal Principal' else 'Casa matriz' end$x$;
begin
  d := pg_get_functiondef('public.bootstrap_company(uuid)'::regprocedure);
  n := replace(d, $x$values (c.org_id, c.id, 'PRI', 'Sucursal Principal')$x$, $x$values (c.org_id, c.id, 'PRI', $x$ || v_expr || ')');
  assert n <> d, 'bootstrap_company(uuid)';
  execute n;

  d := pg_get_functiondef('public.bootstrap_company(uuid,text[])'::regprocedure);
  n := replace(d, $x$values (c.org_id, c.id, 'PRI', 'Sucursal Principal')$x$, $x$values (c.org_id, c.id, 'PRI', $x$ || v_expr || ')');
  assert n <> d, 'bootstrap_company(uuid,text[])';
  execute n;

  d := pg_get_functiondef('public.create_company(text,character,character,text,numeric,text)'::regprocedure);
  n := replace(d, $x$perform create_branch(v_company, 'Sucursal Principal', p_timezone, null);$x$,
                  $x$perform create_branch(v_company, case when exists (select 1 from org_modules om where om.org_id = v_org and om.module = 'field_collection') then 'Sucursal Principal' else 'Casa matriz' end, p_timezone, null);$x$);
  assert n <> d, 'create_company';
  execute n;
end $mig$;
