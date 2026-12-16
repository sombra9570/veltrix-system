-- Lista de pilotos del superadmin: fecha de fin, descuento y precios en la moneda de la cuenta.
create or replace function public.admin_pilots() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'org_id', o.id, 'name', o.name, 'plan', p.name, 'price_usd', p.price_usd,
             'price_now', org_price_usd(o.id), 'is_pilot', o.is_pilot,
             'pilot_ends', case when o.is_pilot then o.founder_until end,
             'founder_discount_pct', o.founder_discount_pct,
             'founder_until', o.founder_until, 'referral_credit_pct', o.referral_credit_pct, 'next_billing_date', o.next_billing_date,
             'currency', org_billing_currency(o.id), 'price_local', org_price_local(o.id),
             'list_local', round(org_base_price(o.id) + org_addons_usd(o.id) * usd_rate(org_billing_currency(o.id)), 2),
             'status', o.subscription_status,
             'last_payment', (select max(created_at) from subscription_events e
                               where e.org_id = o.id and e.status = 'paid' and not exists (select 1 from subscription_voids v where v.event_id = e.id)))
           order by o.is_pilot desc, o.created_at desc)
      from organizations o join plans p on p.id = o.plan_id where o.deleted_at is null), '[]'::jsonb);
end $$;

revoke all on function public.admin_pilots() from public, anon;
grant execute on function public.admin_pilots() to authenticated;
