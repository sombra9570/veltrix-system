-- Lo que cobra el supervisor en la ruta también cuenta en Información de la ruta del cobrador
do $$ declare d text; begin
  d := pg_get_functiondef('public.route_freq_split'::regproc);
  d := replace(d, 'p.collected_by = p_collector and', '(p.collected_by = p_collector or p.collected_by = (select r.supervisor_id from collection_routes r where r.id = p_route)) and');
  d := replace(d, 'cm.created_by = p_collector', '(cm.created_by = p_collector or cm.created_by = (select r.supervisor_id from collection_routes r where r.id = p_route))');
  assert position('r.supervisor_id' in d) > 0, 'route_freq_split no cambió';
  execute d;
end $$;
