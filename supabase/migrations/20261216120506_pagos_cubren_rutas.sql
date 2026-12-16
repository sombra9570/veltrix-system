-- Cada pago guarda cuántas rutas de cobranza cubre, y el monto en dólares se calcula solo
-- cuando el pago es en otra moneda (al cambio del día).

alter table public.subscription_events add column if not exists routes integer;
alter table public.subscription_events drop constraint if exists subscription_events_routes_check;
alter table public.subscription_events add constraint subscription_events_routes_check check (routes is null or routes > 0);
comment on column public.subscription_events.routes is 'Rutas de cobranza que cubre el pago (null en los demás rubros)';

create or replace function public.admin_record_payment(p_org uuid, p_amount numeric, p_months integer DEFAULT 1, p_ref text DEFAULT NULL::text, p_method text DEFAULT NULL::text, p_currency text DEFAULT NULL::text, p_amount_paid numeric DEFAULT NULL::numeric, p_note text DEFAULT NULL::text)
 RETURNS date
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare o organizations%rowtype; v_start date; v_end date; v_usd numeric; v_rate numeric;
        v_cur text := upper(coalesce(nullif(trim(p_currency), ''), 'USD'));
        v_method text := nullif(trim(coalesce(p_method, '')), '');
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  if p_months is null or p_months < 1 or p_months > 24 then raise exception 'PAYMENT_MONTHS_INVALID'; end if;
  if v_cur !~ '^[A-Z]{3}$' then raise exception 'PAYMENT_CURRENCY_INVALID'; end if;
  if p_amount_paid is not null and p_amount_paid <= 0 then raise exception 'PAYMENT_AMOUNT_INVALID'; end if;
  if v_method is not null and length(v_method) > 40 then raise exception 'PAYMENT_METHOD_INVALID'; end if;
  -- Monto en dólares: el indicado, o el pagado en su moneda al cambio del día
  v_usd := p_amount;
  if v_usd is null and p_amount_paid is not null then
    v_rate := usd_rate(v_cur);
    if v_rate is null then raise exception 'PAYMENT_RATE_MISSING'; end if;
    v_usd := p_amount_paid / v_rate;
  end if;
  if v_usd is null or v_usd <= 0 then raise exception 'PAYMENT_AMOUNT_INVALID'; end if;
  select * into o from organizations where id = p_org and deleted_at is null for update;
  if not found then raise exception 'Organización inexistente'; end if;
  v_start := greatest(coalesce(o.next_billing_date, current_date), current_date);
  v_end := (v_start + make_interval(months => p_months))::date;
  insert into subscription_events (org_id, gateway, gateway_ref, amount_usd, status, period_start, period_end,
                                   method, currency, amount_paid, months, recorded_by, note, prev_state, routes)
  values (p_org, 'manual', coalesce(nullif(trim(p_ref), ''), gen_random_uuid()::text), round(v_usd, 2), 'paid', v_start, v_end,
          v_method, v_cur, round(coalesce(p_amount_paid, case when v_cur = 'USD' then v_usd end), 2), p_months, auth.uid(),
          nullif(trim(coalesce(p_note, '')), ''),
          jsonb_build_object('is_pilot', o.is_pilot, 'next_billing_date', o.next_billing_date,
                             'status', o.subscription_status, 'grace_ends_at', o.grace_ends_at,
                             'street_collectors', o.street_collectors),
          o.street_collectors);
  update organizations set is_pilot = false where id = p_org;
  return v_end;
end $function$;
revoke all on function public.admin_record_payment(uuid, numeric, integer, text, text, text, numeric, text) from public, anon;
grant execute on function public.admin_record_payment(uuid, numeric, integer, text, text, text, numeric, text) to authenticated;
