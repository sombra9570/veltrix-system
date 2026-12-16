-- Ruta extra en un piloto que paga (menos de 100 %): se cobra proporcional al precio con su descuento.
-- Al 100 % la ruta no tiene precio y no se cobra.
create or replace function public.street_prorate(p_org uuid, p_extra integer) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  -- Precio de la ruta con el descuento vigente del piloto; el descuento por invitar es del próximo pago de meses
  select jsonb_build_object(
    'charge', y.charge,
    'currency', y.cur,
    'days', case when y.charge then y.days end,
    'until', case when y.charge then y.until end,
    'route_price', y.route_price,
    'amount', case when y.charge then round(y.route_price * p_extra * y.days / 30.0, 2) end,
    'amount_usd', case when y.charge then round(y.route_price * p_extra * y.days / 30.0 / usd_rate(y.cur), 2) end)
  from (
    select x.paying and x.route_price > 0 as charge, x.cur, x.days, x.until, x.route_price
      from (
        select o.street_collectors is not null and o.subscription_status = 'active'
                 and o.next_billing_date > current_date
                 and exists (select 1 from subscription_events e where e.org_id = o.id and e.status = 'paid'
                               and not exists (select 1 from subscription_voids v where v.event_id = e.id)) as paying,
               org_billing_currency(o.id) as cur,
               o.next_billing_date - current_date as days,
               o.next_billing_date as until,
               round(case when org_billing_currency(o.id) = 'BOB' then sp.collector_bs else sp.collector_usd end
                     * case when o.founder_until is not null and current_date < o.founder_until
                            then (100 - o.founder_discount_pct) / 100.0 else 1 end, 2) as route_price
          from organizations o cross join street_plan sp
         where o.id = p_org and sp.id and p_extra > 0
      ) x
  ) y;
$$;

revoke all on function public.street_prorate(uuid, integer) from public, anon;
grant execute on function public.street_prorate(uuid, integer) to authenticated;
