-- Gerente (cobranza en calle): valores por defecto de sus permisos. Un solo lugar, usado por el servidor y por la tarjeta de Permisos.
-- Encendidos: gestión (editar, borrar, corregir, liquidar, invertir, gastos, tope, asignar, permisos, reportes).
-- Apagados: trabajo de calle (registrar clientes, cobrar, prestar, interés, pagos a terceros).
create or replace function public.manager_street_default(p_key text)
returns boolean language sql immutable set search_path = public as $$
  select p_key = any(array['perms.manage','routes.assign','reports.supervisors','loans.set_cap','customers.edit',
    'collector.delete_customers','collector.delete_credits','collector.delete_installments','collector.delete_expenses',
    'collector.expenses','routes.liquidate','routes.invest','ai.use']);
$$;

do $$ declare d text; begin
  -- Servidor (has_perm): el gerente de calle sin decisión del administrador toma el valor por defecto de arriba
  d := pg_get_functiondef('public.has_perm'::regproc);
  d := replace(d, E'and m.role = ''manager'' and m.is_active and m.deleted_at is null and o.street_collectors is not null)\n      then false',
                  E'and m.role = ''manager'' and m.is_active and m.deleted_at is null and o.street_collectors is not null)\n      then manager_street_default(p_key)');
  assert position('manager_street_default(p_key)' in d) > 0, 'has_perm';
  execute d;
  -- Permisos propios del gerente (cambiar permisos, asignar rutas, reportes, tope, editar clientes)
  d := pg_get_functiondef('public.org_delegate_can'::regproc);
  d := replace(d, 'coalesce((m.permissions->>p_key)::boolean, (o.role_permissions->''manager''->>p_key)::boolean, false)',
                  'coalesce((m.permissions->>p_key)::boolean, (o.role_permissions->''manager''->>p_key)::boolean, o.street_collectors is not null and manager_street_default(p_key))');
  assert position('manager_street_default' in d) > 0, 'org_delegate_can';
  execute d;
  -- Tarjeta de Permisos: muestra los mismos valores por defecto que usa el servidor
  d := pg_get_functiondef('public.permissions_admin'::regproc);
  d := replace(d, 'coalesce((o.role_permissions->r->>k)::boolean, perm_default(r, k))',
                  'coalesce((o.role_permissions->r->>k)::boolean, case when r = ''manager'' and o.street_collectors is not null then manager_street_default(k) else perm_default(r, k) end)');
  assert position('manager_street_default' in d) > 0, 'permissions_admin';
  execute d;
end $$;

-- Supervisor de calle: "Borrar gastos" viene apagado (como los demás de borrar); la tarjeta lo muestra igual que el servidor
do $$ declare d text; begin
  d := pg_get_functiondef('public.permissions_admin'::regproc);
  d := replace(d, 'case when r = ''manager'' and o.street_collectors is not null then manager_street_default(k) else perm_default(r, k) end',
                  'case when r = ''manager'' and o.street_collectors is not null then manager_street_default(k) when r = ''supervisor'' and o.street_collectors is not null and k = ''collector.delete_expenses'' then false else perm_default(r, k) end');
  execute d;
end $$;
