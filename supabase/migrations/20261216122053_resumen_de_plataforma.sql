-- Resumen del superadmin: ingreso mensual (MRR) y sus movimientos, cobrado contra esperado del mes,
-- cartera vencida por antigüedad, conversión, bajas reales y ARPU. Las demos van aparte y no cuentan.
-- El estado de cada cuenta sale de org_account_state, el mismo de la lista de Clientes.
-- Bajas: cuentas que ya habían pagado y pasaron a suspendidas (según la auditoría), ya no updated_at.
create or replace function public.platform_metrics() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare
  v jsonb;
  v_m0 timestamptz := date_trunc('month', now());
  v_m1 timestamptz := date_trunc('month', now()) + interval '1 month';
  v_mrr numeric := platform_mrr_usd();
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;

  with pay as (
    -- Pagos válidos: los anulados no cuentan
    select e.org_id, e.amount_usd, e.created_at from subscription_events e
     where e.status = 'paid' and not exists (select 1 from subscription_voids x where x.event_id = e.id)
  ),
  o as (
    select o.id, o.name, o.street_collectors, org_billing_currency(o.id) as cur, o.billing_email, o.created_at, o.trial_ends_at, o.next_billing_date, o.is_demo,
           p.name as plan_name, p.price_usd, s.st, s.st->>'state' as state, (s.st->>'days')::int as days,
           coalesce((s.st->>'debt_usd')::numeric, 0) as debt, org_price_usd(o.id) as price_now,
           (select min(pay.created_at) from pay where pay.org_id = o.id) as first_paid,
           -- Descuento vigente de la cuenta (fundador y referidos), para valorar los cambios de plan y de rutas
           coalesce(org_discount_factor(o.id), 1) as factor
      from organizations o join plans p on p.id = o.plan_id
      cross join lateral (select org_account_state(o.id) as st) s
     where o.deleted_at is null
  ),
  c as (select * from o where not is_demo),
  -- Pasos a suspendida de cuentas que ya habían pagado: bajas reales
  churn as (
    select a.row_id as org_id, a.created_at, c.price_now
      from audit_log a join c on c.id = a.row_id
     where a.table_name = 'organizations' and a.old_data is not null
       and a.new_data->>'subscription_status' = 'suspended'
       and a.old_data->>'subscription_status' is distinct from 'suspended'
       and exists (select 1 from pay where pay.org_id = a.row_id and pay.created_at <= a.created_at)
  ),
  -- Pagos que vuelven a activar una cuenta que se había dado de baja
  react as (
    select pay.org_id, pay.created_at, c.price_now
      from pay join c on c.id = pay.org_id
     where exists (select 1 from churn ch where ch.org_id = pay.org_id and ch.created_at < pay.created_at
                     and not exists (select 1 from pay p2 where p2.org_id = pay.org_id
                                       and p2.created_at > ch.created_at and p2.created_at < pay.created_at))
  ),
  -- Cambios de plan (rubros con plan) y de rutas contratadas (cobranza) de cuentas que ya pagaban, a precios actuales
  plan_chg as (
    select a.row_id as org_id, a.created_at,
           round((plan_price_for((a.new_data->>'plan_id')::uuid, a.row_id) - plan_price_for((a.old_data->>'plan_id')::uuid, a.row_id)) * c.factor, 2) as delta
      from audit_log a join c on c.id = a.row_id
     where a.table_name = 'organizations' and a.old_data is not null and c.street_collectors is null
       and a.old_data->>'plan_id' is not null and a.new_data->>'plan_id' is not null
       and a.old_data->>'plan_id' <> a.new_data->>'plan_id'
       and exists (select 1 from pay where pay.org_id = a.row_id and pay.created_at < a.created_at)
    union all
    select a.row_id, a.created_at,
           round(((a.new_data->>'street_collectors')::int - (a.old_data->>'street_collectors')::int)
                 * (select case when c.cur = 'BOB' then sp.collector_bs else sp.collector_usd end from street_plan sp where sp.id)
                 * c.factor / usd_rate(c.cur), 2)
      from audit_log a join c on c.id = a.row_id
     where a.table_name = 'organizations' and a.old_data is not null and c.street_collectors is not null
       and a.old_data->>'street_collectors' is not null and a.new_data->>'street_collectors' is not null
       and a.old_data->>'street_collectors' <> a.new_data->>'street_collectors'
       and exists (select 1 from pay where pay.org_id = a.row_id and pay.created_at < a.created_at)
  ),
  mov_months as (
    select generate_series(date_trunc('month', now()) - interval '5 months', date_trunc('month', now()), interval '1 month') as m
  ),
  months as (
    select generate_series(date_trunc('month', now()) - interval '11 months', date_trunc('month', now()), interval '1 month') as m
  ),
  paying as (select * from c where state in ('current', 'prepaid', 'due_soon', 'grace')),
  debt as (select * from c where state in ('overdue', 'grace')),
  -- Cartera vencida: deuda con días de atraso, por antigüedad
  overdue as (select * from debt where days >= 1)
  select jsonb_build_object(
    'generated_at', now(),
    'funnel', jsonb_build_object(
      'total',   (select count(*) from c),
      'trial',   (select count(*) from c where state = 'trial'),
      'pilot',   (select count(*) from c where state = 'pilot'),
      'paid',    (select count(*) from c where state in ('current', 'prepaid', 'due_soon')),
      'debt',    (select count(*) from debt),
      'expired', (select count(*) from c where state = 'expired_trial'),
      'demo',    (select count(*) from o where is_demo)
    ),
    'mrr_usd', v_mrr,
    'arpu_usd', case when (select count(*) from paying) > 0 then round(v_mrr / (select count(*) from paying), 2) end,
    'paying_accounts', (select count(*) from paying),
    'mrr_movements', (
      select jsonb_agg(jsonb_build_object(
               'month', to_char(m, 'YYYY-MM'),
               -- Valor al primer pago: el precio de hoy menos los cambios de plan posteriores
               'new_usd',          (select coalesce(sum(price_now - coalesce((select sum(pc.delta) from plan_chg pc where pc.org_id = c.id), 0)), 0)
                                      from c where first_paid >= m and first_paid < m + interval '1 month'),
               'new_count',        (select count(*) from c where first_paid >= m and first_paid < m + interval '1 month'),
               'reactivation_usd', (select coalesce(sum(price_now), 0) from react where created_at >= m and created_at < m + interval '1 month'),
               'expansion_usd',    (select coalesce(sum(delta), 0) from plan_chg where delta > 0 and created_at >= m and created_at < m + interval '1 month'),
               'contraction_usd',  (select coalesce(-sum(delta), 0) from plan_chg where delta < 0 and created_at >= m and created_at < m + interval '1 month'),
               'churn_usd',        (select coalesce(sum(price_now), 0) from churn where created_at >= m and created_at < m + interval '1 month'),
               'churn_count',      (select count(distinct org_id) from churn where created_at >= m and created_at < m + interval '1 month'))
             order by m)
        from mov_months),
    'month_billing', jsonb_build_object(
      'collected_usd', (select coalesce(sum(amount_usd), 0) from pay where created_at >= v_m0 and created_at < v_m1),
      'payments',      (select count(*) from pay where created_at >= v_m0 and created_at < v_m1),
      'pending_usd',   (select coalesce(sum(price_now), 0) from c
                         where first_paid is not null and state in ('current', 'due_soon', 'prepaid')
                           and next_billing_date >= v_m0::date and next_billing_date < v_m1::date),
      'pending_count', (select count(*) from c
                         where first_paid is not null and state in ('current', 'due_soon', 'prepaid')
                           and next_billing_date >= v_m0::date and next_billing_date < v_m1::date)
    ),
    'receivables', jsonb_build_object(
      'total_usd', (select coalesce(sum(debt), 0) from overdue),
      'buckets', jsonb_build_array(
        jsonb_build_object('label', '1-30',  'count', (select count(*) from overdue where days between 1 and 30),  'usd', (select coalesce(sum(debt), 0) from overdue where days between 1 and 30)),
        jsonb_build_object('label', '31-60', 'count', (select count(*) from overdue where days between 31 and 60), 'usd', (select coalesce(sum(debt), 0) from overdue where days between 31 and 60)),
        jsonb_build_object('label', '61+',   'count', (select count(*) from overdue where days > 60),             'usd', (select coalesce(sum(debt), 0) from overdue where days > 60))
      ),
      'accounts', coalesce((
        select jsonb_agg(jsonb_build_object('org_id', id, 'name', name, 'email', billing_email, 'days', days, 'debt_usd', debt) order by days desc)
          from overdue), '[]'::jsonb)
    ),
    'conversion', jsonb_build_object(
      'trials_finished', (select count(*) from c where trial_ends_at <= now()),
      'converted',       (select count(*) from c where trial_ends_at <= now() and first_paid is not null)
    ),
    'churn_30d',          (select count(distinct org_id) from churn where created_at > now() - interval '30 days'),
    'churn_30d_usd',      (select coalesce(sum(price_now), 0) from (select distinct on (org_id) org_id, price_now from churn where created_at > now() - interval '30 days') x),
    'churn_rate_30d', (
      select case when start_n > 0 then round(100.0 * churned / start_n, 1) end
        from (select (select count(distinct org_id) from churn where created_at > now() - interval '30 days') as churned,
                     (select count(*) from paying)
                     + (select count(distinct org_id) from churn where created_at > now() - interval '30 days')
                     - (select count(*) from c where first_paid > now() - interval '30 days') as start_n) r),
    'expired_trials_30d', (select count(*) from c where first_paid is null and trial_ends_at > now() - interval '30 days' and trial_ends_at <= now()),
    'trials_expiring', coalesce((
      select jsonb_agg(jsonb_build_object(
               'org_id', id, 'name', name, 'email', billing_email, 'plan', plan_name,
               'trial_ends_at', trial_ends_at, 'days_left', greatest(0, days))
             order by days)
        from c where state = 'trial'), '[]'::jsonb),
    'organizations', coalesce((
      select jsonb_agg(jsonb_build_object(
               'org_id', id, 'name', name, 'email', billing_email, 'plan', plan_name,
               'price_usd', price_usd, 'state', state, 'created_at', created_at,
               'trial_ends_at', trial_ends_at, 'next_billing_date', next_billing_date)
             order by created_at desc)
        from o), '[]'::jsonb),
    'growth', (
      select jsonb_agg(jsonb_build_object(
               'month', to_char(m, 'YYYY-MM'),
               'new_orgs', (select count(*) from organizations x
                             where x.deleted_at is null and not x.is_demo and date_trunc('month', x.created_at) = m),
               'revenue_usd', (select coalesce(sum(amount_usd), 0) from pay where date_trunc('month', created_at) = m))
             order by m)
        from months)
  ) into v;
  return v;
end $$;

revoke all on function public.platform_metrics() from public, anon;
grant execute on function public.platform_metrics() to authenticated;
