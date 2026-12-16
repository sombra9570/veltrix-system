-- Precio de cada cuenta en la moneda en que se le cobra.
-- Cobranza en calle de Bolivia: bolivianos fijos del plan de cobranza (base + cada ruta extra).
-- Cobranza fuera de Bolivia: dólares del plan de cobranza. Los demás rubros: precio del plan en dólares.
-- org_price_usd sigue siendo el equivalente en dólares (al cambio del día) para sumar ingresos de todas las cuentas.

create or replace function public.usd_rate(p_currency text)
returns numeric
language sql
stable security definer
set search_path = public
as $$
  -- Unidades de la moneda por 1 dólar, el último cambio guardado
  select case when upper(coalesce(p_currency, 'USD')) = 'USD' then 1::numeric
              else (select f.rate from fx_rates f where f.currency = upper(p_currency) order by f.day desc limit 1) end;
$$;
revoke all on function public.usd_rate(text) from public, anon;
grant execute on function public.usd_rate(text) to authenticated;

create or replace function public.org_billing_currency(p_org uuid)
returns text
language sql
stable security definer
set search_path = public
as $$
  select case when o.street_collectors is not null
               and (select c.country_code from companies c where c.org_id = o.id and c.deleted_at is null
                     order by c.created_at limit 1) = 'BO'
               and usd_rate('BOB') is not null
              then 'BOB' else 'USD' end
    from organizations o where o.id = p_org;
$$;
revoke all on function public.org_billing_currency(uuid) from public, anon;
grant execute on function public.org_billing_currency(uuid) to authenticated;

create or replace function public.org_base_price(p_org uuid)
returns numeric
language sql
stable security definer
set search_path = public
as $$
  -- Precio de lista en la moneda de la cuenta, sin descuentos ni adicionales
  select case when o.street_collectors is null then plan_price_for(o.plan_id, o.id)
              when org_billing_currency(o.id) = 'BOB' then sp.base_bs + sp.collector_bs * (greatest(o.street_collectors, 1) - 1)
              else sp.base_usd + sp.collector_usd * (greatest(o.street_collectors, 1) - 1) end
    from organizations o cross join street_plan sp
   where o.id = p_org and sp.id;
$$;
revoke all on function public.org_base_price(uuid) from public, anon;
grant execute on function public.org_base_price(uuid) to authenticated;

create or replace function public.org_discount_factor(p_org uuid)
returns numeric
language sql
stable security definer
set search_path = public
as $$
  -- Descuento de fundador (mientras dure) y por invitar, como factor sobre el precio de lista
  select case when o.founder_until is not null and current_date < o.founder_until
              then (100 - o.founder_discount_pct) / 100.0 else 1 end
         * (100 - o.referral_credit_pct) / 100.0
    from organizations o where o.id = p_org;
$$;
revoke all on function public.org_discount_factor(uuid) from public, anon;
grant execute on function public.org_discount_factor(uuid) to authenticated;

create or replace function public.org_price_local(p_org uuid)
returns numeric
language sql
stable security definer
set search_path = public
as $$
  -- Mensualidad de hoy en la moneda de la cuenta
  select round(org_base_price(p_org) * org_discount_factor(p_org)
               + org_addons_usd(p_org) * usd_rate(org_billing_currency(p_org)), 2);
$$;
revoke all on function public.org_price_local(uuid) from public, anon;
grant execute on function public.org_price_local(uuid) to authenticated;

create or replace function public.org_price_usd(p_org uuid)
returns numeric
language sql
stable security definer
set search_path = public
as $$
  -- Mensualidad de hoy en dólares: la de la moneda de la cuenta al cambio del día
  select round(org_price_local(p_org) / usd_rate(org_billing_currency(p_org)), 2);
$$;
revoke all on function public.org_price_usd(uuid) from public, anon;
grant execute on function public.org_price_usd(uuid) to authenticated;
