-- El supervisor puede actuar en la ruta desde el primer movimiento del día: si no hay supervisión abierta se abre sola
-- (solo se bloquea si ya envió el informe de hoy, hasta las 00:00 de la sucursal).
create or replace function public._sup_active(p_route uuid)
returns collection_routes language plpgsql security definer set search_path = public as $$
declare r collection_routes; v uuid;
begin
  r := _sup_route(p_route);
  v := _sup_open(p_route);
  return r;
end $$;
