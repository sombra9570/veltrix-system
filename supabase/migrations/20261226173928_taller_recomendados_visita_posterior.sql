-- Visita posterior del mismo vehículo: otra orden recibida en el mismo momento o después (no la misma orden)
create or replace function public._wo_reco_pending(i work_order_inspections)
returns boolean language sql stable set search_path to 'public' as $$
  select i.status in ('yellow', 'red') and coalesce(i.decision, 'declined') = 'declined' and i.dismissed_at is null
     and exists (select 1 from work_orders x where x.id = i.work_order_id and x.status = 'delivered' and x.asset_id is not null
                 and not exists (select 1 from work_orders y join work_order_inspections j on j.work_order_id = y.id
                                  where y.asset_id = x.asset_id and y.id <> x.id and y.received_at >= x.received_at and y.status <> 'cancelled'
                                    and j.item = i.item and (j.decision = 'approved' or j.status = 'green')));
$$;
revoke all on function public._wo_reco_pending(work_order_inspections) from public, anon, authenticated;
