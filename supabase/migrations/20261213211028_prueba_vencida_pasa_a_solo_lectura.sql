-- Prueba gratis de 7 días y, si no se paga, solo lectura de inmediato (sin días extra para seguir anotando).
-- Lo mismo cuando el pago de un plan contratado falla o vence en la pasarela.
-- Las cuentas que ya estaban en past_due_grace terminan su plazo como antes. Permisos sin cambios.

create or replace function public.process_subscriptions() RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  -- Vence la prueba gratis o el periodo pagado sin pago: pasa directo a solo lectura.
  -- grace_ends_at guarda desde cuándo está en solo lectura (desde ahí corre el plazo de borrado definitivo).
  update organizations set subscription_status = 'suspended', grace_ends_at = now()
   where subscription_status = 'active' and next_billing_date < current_date and deleted_at is null;
  update organizations set subscription_status = 'suspended'
   where subscription_status = 'past_due_grace' and grace_ends_at < now();
end $$;

create or replace function public.billing_apply(p_provider text, p_event text, p_org uuid, p_plan_code text, p_data jsonb) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_org uuid := p_org; v_status text := p_data->>'status'; v_plan uuid;
        v_renews date := nullif(p_data->>'renews_at', '')::timestamptz::date;
        v_ends timestamptz := nullif(p_data->>'ends_at', '')::timestamptz;
        v_sub text := nullif(p_data->>'subscription_id', '');
begin
  if v_org is null and v_sub is not null then
    select id into v_org from organizations where billing_subscription_id = v_sub;
  end if;
  if v_org is null or not exists (select 1 from organizations where id = v_org) then
    raise exception 'BILLING_ORG_NOT_FOUND';
  end if;
  if p_plan_code is not null then select id into v_plan from plans where code = p_plan_code; end if;

  if p_event like 'subscription\_%' and p_event not like 'subscription\_payment\_%' then
    update organizations
       set billing_provider = p_provider,
           billing_subscription_id = coalesce(v_sub, billing_subscription_id),
           billing_customer_id = coalesce(nullif(p_data->>'customer_id', ''), billing_customer_id),
           billing_portal_url = coalesce(nullif(p_data->>'portal_url', ''), billing_portal_url),
           plan_id = coalesce(v_plan, plan_id),
           is_pilot = false,
           billing_cancel_at = case when v_status = 'cancelled' then v_ends else null end
     where id = v_org;

    if v_status in ('active', 'on_trial') then
      update organizations set subscription_status = 'active', grace_ends_at = null,
             next_billing_date = coalesce(v_renews, next_billing_date)
       where id = v_org;
    elsif v_status = 'past_due' then
      update organizations set subscription_status = 'suspended', grace_ends_at = now()
       where id = v_org and subscription_status <> 'suspended';
    elsif v_status = 'cancelled' then
      update organizations set next_billing_date = coalesce(v_ends::date, next_billing_date) where id = v_org;
    elsif v_status in ('expired', 'unpaid', 'paused') then
      update organizations set subscription_status = 'suspended', grace_ends_at = coalesce(grace_ends_at, now())
       where id = v_org and subscription_status <> 'suspended';
    end if;

  elsif p_event in ('subscription_payment_success', 'subscription_payment_recovered') then
    -- vincula suscripción
    update organizations set billing_provider = p_provider,
           billing_subscription_id = coalesce(billing_subscription_id, v_sub), is_pilot = false
     where id = v_org;
    insert into subscription_events (org_id, gateway, gateway_ref, amount_usd, status, period_start, period_end)
    values (v_org, p_provider, p_data->>'invoice_id', coalesce((p_data->>'amount_usd')::numeric, 0), 'paid',
            current_date,
            coalesce(v_renews, (select case when next_billing_date > current_date then next_billing_date
                                            else (current_date + interval '1 month')::date end
                                  from organizations where id = v_org)))
    on conflict (gateway, gateway_ref) do nothing;

  elsif p_event = 'subscription_payment_failed' then
    insert into subscription_events (org_id, gateway, gateway_ref, amount_usd, status)
    values (v_org, p_provider, p_data->>'invoice_id', coalesce((p_data->>'amount_usd')::numeric, 0), 'failed')
    on conflict (gateway, gateway_ref) do nothing;
    update organizations set subscription_status = 'suspended', grace_ends_at = now()
     where id = v_org and subscription_status = 'active';

  elsif p_event = 'subscription_payment_refunded' then
    insert into subscription_events (org_id, gateway, gateway_ref, amount_usd, status)
    values (v_org, p_provider, coalesce(p_data->>'invoice_id', '') || ':refund',
            coalesce((p_data->>'amount_usd')::numeric, 0), 'refunded')
    on conflict (gateway, gateway_ref) do nothing;
  end if;
  return v_org;
end $$;
