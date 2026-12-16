-- Un pago anulado deja de contar: métricas, MRR, pilotos (último pago), referidos e historial del dueño solo usan pagos válidos.


create or replace function public.platform_metrics() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare
  v jsonb;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;

  with o as (
    select o.*, p.price_usd, p.name as plan_name,
           exists (select 1 from subscription_events e where e.org_id = o.id and e.status = 'paid' and not exists (select 1 from subscription_voids v where v.event_id = e.id)) as ever_paid,
           case
             when o.subscription_status = 'suspended'      then 'suspended'
             when o.subscription_status = 'past_due_grace' then 'grace'
             when o.trial_ends_at > now()
                  and not exists (select 1 from subscription_events e where e.org_id = o.id and e.status = 'paid' and not exists (select 1 from subscription_voids v where v.event_id = e.id))
                                                           then 'trial'
             else 'paying'
           end as stage
      from organizations o join plans p on p.id = o.plan_id
     where o.deleted_at is null
  ),
  months as (
    select generate_series(date_trunc('month', now()) - interval '11 months',
                           date_trunc('month', now()), interval '1 month') as m
  )
  select jsonb_build_object(
    'generated_at', now(),
    'funnel', jsonb_build_object(
      'total',     (select count(*) from o),
      'trial',     (select count(*) from o where stage = 'trial'),
      'paying',    (select count(*) from o where stage = 'paying'),
      'grace',     (select count(*) from o where stage = 'grace'),
      'suspended', (select count(*) from o where stage = 'suspended')
    ),
    'mrr_usd', platform_mrr_usd(),
    'conversion', jsonb_build_object(
      'trials_finished', (select count(*) from o where trial_ends_at <= now()),
      'converted',       (select count(*) from o where trial_ends_at <= now() and ever_paid)
    ),
    'churn_30d', (select count(*) from o where stage = 'suspended' and updated_at > now() - interval '30 days'),
    'trials_expiring', coalesce((
      select jsonb_agg(jsonb_build_object(
               'org_id', id, 'name', name, 'email', billing_email, 'plan', plan_name,
               'trial_ends_at', trial_ends_at,
               'days_left', greatest(0, ceil(extract(epoch from (trial_ends_at - now())) / 86400))::int)
             order by trial_ends_at)
        from o where stage = 'trial'), '[]'::jsonb),
    'organizations', coalesce((
      select jsonb_agg(jsonb_build_object(
               'org_id', id, 'name', name, 'email', billing_email, 'plan', plan_name,
               'price_usd', price_usd, 'stage', stage, 'created_at', created_at,
               'trial_ends_at', trial_ends_at, 'next_billing_date', next_billing_date)
             order by created_at desc)
        from o), '[]'::jsonb),
    'growth', (
      select jsonb_agg(jsonb_build_object(
               'month', to_char(m, 'YYYY-MM'),
               'new_orgs', (select count(*) from organizations x
                             where x.deleted_at is null and date_trunc('month', x.created_at) = m),
               'revenue_usd', (select coalesce(sum(e.amount_usd), 0) from subscription_events e
                                where e.status = 'paid' and not exists (select 1 from subscription_voids v where v.event_id = e.id) and date_trunc('month', e.created_at) = m))
             order by m)
        from months)
  ) into v;
  return v;
end $$;

create or replace function public.platform_mrr_usd() RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(sum(org_price_usd(o.id)), 0) from organizations o
   where o.deleted_at is null and o.subscription_status <> 'suspended'
     and exists (select 1 from subscription_events e where e.org_id = o.id and e.status = 'paid' and not exists (select 1 from subscription_voids v where v.event_id = e.id));
$$;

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
             'pilot_ends', o.trial_ends_at, 'founder_discount_pct', o.founder_discount_pct,
             'founder_until', o.founder_until, 'referral_credit_pct', o.referral_credit_pct, 'next_billing_date', o.next_billing_date,
             'status', o.subscription_status,
             'last_payment', (select max(created_at) from subscription_events e
                               where e.org_id = o.id and e.status = 'paid' and not exists (select 1 from subscription_voids v where v.event_id = e.id)))
           order by o.is_pilot desc, o.created_at desc)
      from organizations o join plans p on p.id = o.plan_id where o.deleted_at is null), '[]'::jsonb);
end $$;

create or replace function public.apply_referral(p_code text) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_org uuid; v_ref uuid; o organizations%rowtype;
begin
  select org_id into v_org from profiles where id = auth.uid();
  if v_org is null or not is_org_owner(v_org) then return false; end if;
  select * into o from organizations where id = v_org;
  if o.referred_by is not null or o.created_at < now() - interval '2 days'
     or exists (select 1 from subscription_events e where e.org_id = v_org and e.status = 'paid' and not exists (select 1 from subscription_voids v where v.event_id = e.id)) then
    return false;
  end if;
  select id into v_ref from organizations
   where referral_code = upper(trim(coalesce(p_code, ''))) and deleted_at is null;
  if v_ref is null or v_ref = v_org then return false; end if;

  perform set_config('veltrix.billing', 'on', true);
  update organizations
     set referred_by = v_ref,
         trial_ends_at = greatest(coalesce(trial_ends_at, now()), created_at + interval '7 days'),
         next_billing_date = greatest(coalesce(next_billing_date, current_date), (created_at + interval '7 days')::date)
   where id = v_org;
  perform set_config('veltrix.billing', 'off', true);
  return true;
end $$;

create or replace function public.my_billing(p_org uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o organizations%rowtype; v_latam boolean;
begin
  if not (is_org_owner(p_org) or is_platform_admin()) then raise exception 'Sin permiso'; end if;
  select * into o from organizations where id = p_org;
  v_latam := org_is_latam(p_org);
  return jsonb_build_object(
    'plan_code', (select code from plans where id = o.plan_id),
    'status', o.subscription_status,
    'region', case when v_latam then 'latam' else 'global' end,
    'price_now', org_price_usd(p_org), 'addons_usd', org_addons_usd(p_org),
    'trial_ends_at', o.trial_ends_at,
    'next_billing_date', o.next_billing_date,
    'grace_ends_at', o.grace_ends_at,
    'is_pilot', o.is_pilot,
    'founder_discount_pct', o.founder_discount_pct,
    'founder_until', o.founder_until, 'referral_credit_pct', o.referral_credit_pct,
    'founder_active', o.founder_until is not null and current_date < o.founder_until,
    'subscribed', o.billing_subscription_id is not null,
    'portal_url', o.billing_portal_url,
    'cancel_at', o.billing_cancel_at,
    'billing_email', o.billing_email,
    'plans', (select coalesce(jsonb_agg(jsonb_build_object(
                'code', p.code, 'name', p.name,
                'price', case when v_latam then p.price_usd else coalesce(p.price_global_usd, p.price_usd) end,
                'max_branches', p.max_branches, 'max_users', p.max_users, 'max_companies', p.max_companies,
                'max_storage_mb', p.max_storage_mb, 'max_store_products', p.max_store_products)
                order by p.price_usd), '[]'::jsonb) from plans p where p.is_active),
    'history', (select coalesce(jsonb_agg(jsonb_build_object(
                  'at', e.created_at, 'amount', e.amount_usd, 'status', e.status, 'gateway', e.gateway,
                  'period_end', e.period_end) order by e.created_at desc), '[]'::jsonb)
                  from (select * from subscription_events e where e.org_id = p_org and not exists (select 1 from subscription_voids v where v.event_id = e.id) order by e.created_at desc limit 24) e)
  );
end $$;

revoke all on function public.platform_metrics() from public, anon;
grant execute on function public.platform_metrics() to authenticated;
revoke all on function public.platform_mrr_usd() from public, anon;
grant execute on function public.platform_mrr_usd() to authenticated;
revoke all on function public.admin_pilots() from public, anon;
grant execute on function public.admin_pilots() to authenticated;
revoke all on function public.apply_referral(text) from public, anon;
grant execute on function public.apply_referral(text) to authenticated;
revoke all on function public.my_billing(uuid) from public, anon;
grant execute on function public.my_billing(uuid) to authenticated;
