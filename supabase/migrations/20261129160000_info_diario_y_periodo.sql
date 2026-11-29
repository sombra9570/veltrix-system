-- Información de la ruta: "Diario" = movimientos de cobro y préstamos de hoy;
-- "Semanal" = todo el movimiento del periodo, de liquidación a liquidación (sin liquidar)
create or replace function public.route_freq_split(p_route uuid, p_collector uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  with rt as (select r.id, r.branch_id, b.timezone tz from collection_routes r join branches b on b.id = r.branch_id where r.id = p_route),
  tod as (select branch_today(rt.branch_id) d from rt),
  col as (
    select (p.collected_at at time zone rt.tz)::date = tod.d is_today, sum(pa.amount) a
      from payments p join payment_allocations pa on pa.payment_id = p.id, rt, tod
     where p.route_id = p_route and p.collected_by = p_collector and p.settlement_id is null
     group by 1),
  lent as (
    select (cm.created_at at time zone rt.tz)::date = tod.d is_today, sum(cm.amount) a
      from loans l join cash_movements cm on cm.id = l.movement_id, rt, tod
     where l.route_id = p_route and l.collector_id = p_collector and l.cancelled_at is null
       and cm.settlement_id is null and cm.created_by = p_collector
     group by 1)
  select jsonb_build_object(
    'daily',  jsonb_build_object('collected', coalesce((select a from col where is_today), 0),
                                 'lent', coalesce((select a from lent where is_today), 0)),
    'weekly', jsonb_build_object('collected', coalesce((select sum(a) from col), 0),
                                 'lent', coalesce((select sum(a) from lent), 0)));
$$;
