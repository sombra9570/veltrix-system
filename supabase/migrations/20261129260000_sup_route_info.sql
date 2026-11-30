-- Información de la ruta para el supervisor: mismo reparto Diario/Semanal que ve el cobrador (función nueva, no altera las existentes)
create or replace function public.sup_route_info(p_route uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare r collection_routes;
begin
  r := _sup_route(p_route);
  return jsonb_build_object(
    'split', route_freq_split(r.id, r.collector_id),
    'today', branch_today(r.branch_id),
    'commission_pct', coalesce((r.permissions->>'commission_pct')::numeric, 3));
end $$;
grant execute on function public.sup_route_info(uuid) to authenticated;
