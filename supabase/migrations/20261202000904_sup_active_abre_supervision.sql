create or replace function public._sup_active(p_route uuid)
returns collection_routes language plpgsql security definer set search_path = public as $$
declare r collection_routes; v uuid;
begin
  r := _sup_route(p_route);
  -- Si no hay supervisión abierta (p. ej. otro día), se abre sola; _sup_open bloquea solo si ya envió el informe de hoy
  v := _sup_open(p_route);
  return r;
end $$;
