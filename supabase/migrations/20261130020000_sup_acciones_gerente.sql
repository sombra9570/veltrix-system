-- El gerente (y el dueño) usan el mismo panel del supervisor: las acciones nuevas no deben exigir ser el supervisor asignado.
-- Quien pasa _sup_route (supervisor asignado, gerente o dueño) y tiene supervisión activa propia puede actuar si su permiso está activo.
do $$ declare d text; begin
  d := pg_get_functiondef('public._sup_active'::regproc);
  d := replace(d, E'  if r.supervisor_id is distinct from auth.uid() then raise exception ''PERM_DENIED''; end if;\n', '');
  assert position('PERM_DENIED' in d) = 0 or position('supervisor_id is distinct' in d) = 0, '_sup_active no cambió';
  execute d;

  d := pg_get_functiondef('public.sup_register_payment'::regproc);
  d := replace(d, E'  if r.supervisor_id is distinct from auth.uid() then raise exception ''PERM_DENIED''; end if;\n', '');
  assert position('supervisor_id is distinct' in d) = 0, 'sup_register_payment no cambió';
  execute d;

  -- Lo cobrado/prestado por quien supervisó la ruta (supervisor, gerente o dueño) cuenta en la Información de la ruta
  d := pg_get_functiondef('public.route_freq_split'::regproc);
  d := replace(d, '= (select r.supervisor_id from collection_routes r where r.id = p_route)',
    'in (select s.supervisor_id from route_supervisions s where s.route_id = p_route union select r.supervisor_id from collection_routes r where r.id = p_route)');
  assert position('route_supervisions' in d) > 0, 'route_freq_split no cambió';
  execute d;
end $$;
