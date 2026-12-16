-- Ruta extra en una cuenta de cobranza que ya pagó su periodo: se cobra la parte proporcional
-- (días que faltan hasta su próximo cobro) al aprobarla, en la moneda de la cuenta.
-- La ruta se habilita solo con ese cobro registrado, así ninguna ruta trabaja sin estar pagada.
-- En prueba, piloto o cuenta vencida no hay cobro proporcional: el próximo pago ya incluye todas las rutas.

alter table public.subscription_events add column if not exists kind text not null default 'period';
alter table public.subscription_events drop constraint if exists subscription_events_kind_check;
alter table public.subscription_events add constraint subscription_events_kind_check check (kind in ('period', 'extra_routes'));
comment on column public.subscription_events.kind is 'period: pago de meses; extra_routes: cobro proporcional de rutas agregadas';

create or replace function public.street_prorate(p_org uuid, p_extra integer)
returns jsonb
language sql
stable security definer
set search_path = public
as $$
  -- Precio de la ruta con el descuento de fundador vigente; el descuento por invitar es del próximo pago de meses
  select jsonb_build_object(
    'charge', x.charge,
    'currency', x.cur,
    'days', case when x.charge then x.days end,
    'until', case when x.charge then x.until end,
    'route_price', x.route_price,
    'amount', case when x.charge then round(x.route_price * p_extra * x.days / 30.0, 2) end,
    'amount_usd', case when x.charge then round(x.route_price * p_extra * x.days / 30.0 / usd_rate(x.cur), 2) end)
  from (
    select o.street_collectors is not null and not o.is_pilot and o.subscription_status = 'active'
             and o.next_billing_date > current_date
             and exists (select 1 from subscription_events e where e.org_id = o.id and e.status = 'paid'
                           and not exists (select 1 from subscription_voids v where v.event_id = e.id)) as charge,
           org_billing_currency(o.id) as cur,
           o.next_billing_date - current_date as days,
           o.next_billing_date as until,
           round(case when org_billing_currency(o.id) = 'BOB' then sp.collector_bs else sp.collector_usd end
                 * case when o.founder_until is not null and current_date < o.founder_until
                        then (100 - o.founder_discount_pct) / 100.0 else 1 end, 2) as route_price
      from organizations o cross join street_plan sp
     where o.id = p_org and sp.id and p_extra > 0
  ) x;
$$;
revoke all on function public.street_prorate(uuid, integer) from public, anon;
grant execute on function public.street_prorate(uuid, integer) to authenticated;

drop function if exists public.street_decide_request(uuid, boolean, text);
create or replace function public.street_decide_request(p_id uuid, p_approve boolean, p_note text DEFAULT NULL::text,
                                                        p_method text DEFAULT NULL::text, p_ref text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r record; o organizations%rowtype; pr jsonb; v_method text := nullif(trim(coalesce(p_method, '')), '');
begin
  if not staff_can('street') then raise exception 'PERM_DENIED'; end if;
  select * into r from street_requests where id = p_id and status = 'pending' for update;
  if not found then raise exception 'STREET_NOT_FOUND'; end if;
  if p_approve then
    select * into o from organizations where id = r.org_id and deleted_at is null for update;
    if not found then raise exception 'Organización inexistente'; end if;
    pr := street_prorate(r.org_id, r.extra);
    if (pr->>'charge')::boolean and (pr->>'amount')::numeric > 0 then
      -- Registrar un cobro es del superadmin
      if not is_platform_admin() then raise exception 'STREET_CHARGE_ADMIN'; end if;
      if v_method is null or length(v_method) > 40 then raise exception 'PAYMENT_METHOD_INVALID'; end if;
      if (pr->>'amount_usd') is null then raise exception 'PAYMENT_RATE_MISSING'; end if;
      insert into subscription_events (org_id, gateway, gateway_ref, amount_usd, status, period_start, period_end,
                                       method, currency, amount_paid, months, recorded_by, note, prev_state, routes, kind)
      values (r.org_id, 'manual', coalesce(nullif(trim(p_ref), ''), gen_random_uuid()::text), (pr->>'amount_usd')::numeric, 'paid',
              current_date, o.next_billing_date, v_method, pr->>'currency', (pr->>'amount')::numeric, null, auth.uid(),
              format('%s ruta(s) extra, %s días hasta %s', r.extra, pr->>'days', to_char(o.next_billing_date, 'DD-MM-YYYY')),
              jsonb_build_object('is_pilot', o.is_pilot, 'next_billing_date', o.next_billing_date,
                                 'status', o.subscription_status, 'grace_ends_at', o.grace_ends_at,
                                 'street_collectors', o.street_collectors),
              r.extra, 'extra_routes');
    end if;
    update organizations set street_collectors = street_collectors + r.extra where id = r.org_id;
  end if;
  update street_requests set status = case when p_approve then 'approved' else 'rejected' end, note = p_note,
         decided_by = auth.uid(), decided_at = now() where id = p_id;
  return jsonb_build_object('status', case when p_approve then 'approved' else 'rejected' end, 'charge', pr);
end $function$;
revoke all on function public.street_decide_request(uuid, boolean, text, text, text) from public, anon;
grant execute on function public.street_decide_request(uuid, boolean, text, text, text) to authenticated;

create or replace function public.admin_street_requests()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not staff_can('street') then raise exception 'PERM_DENIED'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'org_id', r.org_id, 'org', o.name, 'extra', r.extra,
      'contracted', o.street_collectors, 'created_at', r.created_at, 'charge', street_prorate(r.org_id, r.extra)) order by r.created_at)
    from street_requests r join organizations o on o.id = r.org_id where r.status = 'pending'), '[]'::jsonb);
end $function$;
revoke all on function public.admin_street_requests() from public, anon;
grant execute on function public.admin_street_requests() to authenticated;

-- El dueño ve su mensualidad de hoy (con descuento vigente) y lo que paga por las rutas que pidió
create or replace function public.my_street_state(p_org uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare o record; c record; used_c int; used_s int; pend record; f numeric;
begin
  if not exists (select 1 from memberships m where m.org_id = p_org and m.user_id = auth.uid() and m.role = 'owner' and m.is_active and m.deleted_at is null) then
    raise exception 'PERM_DENIED'; end if;
  select street_collectors into o from organizations where id = p_org;
  if o.street_collectors is null then return null; end if;
  select * into c from street_plan where id;
  select count(*) filter (where role = 'collector'), count(*) filter (where role = 'supervisor') into used_c, used_s
    from memberships where org_id = p_org and is_active and deleted_at is null;
  select extra into pend from street_requests where org_id = p_org and status = 'pending';
  f := org_discount_factor(p_org);
  return jsonb_build_object('contracted', o.street_collectors, 'collectors_used', street_routes_used(p_org),
    'supervisors_allowed', street_supervisors_allowed(p_org), 'supervisors_used', used_s,
    'price_bs', c.base_bs + c.collector_bs * (o.street_collectors - 1), 'collector_bs', c.collector_bs,
    'price_usd', c.base_usd + c.collector_usd * (o.street_collectors - 1), 'collector_usd', c.collector_usd,
    'now_bs', round((c.base_bs + c.collector_bs * (o.street_collectors - 1)) * f, 2),
    'now_usd', round((c.base_usd + c.collector_usd * (o.street_collectors - 1)) * f, 2),
    'pending_extra', pend.extra,
    'pending_charge', case when pend.extra is not null then street_prorate(p_org, pend.extra) end);
end $function$;
revoke all on function public.my_street_state(uuid) from public, anon;
grant execute on function public.my_street_state(uuid) to authenticated;

-- El cobro proporcional de rutas no es el pago de meses: no gasta el descuento por invitar ni da el premio a quien invitó
create or replace function public.reward_referrer()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_ref uuid; v_n int; v_pct int; v_ref_price numeric; v_new_price numeric;
begin
  if new.status <> 'paid' or new.kind = 'extra_routes' then return new; end if;
  perform set_config('veltrix.billing', 'on', true);

  if new.gateway in ('manual', 'qr', 'card') then
    update organizations set referral_credit_pct = 0 where id = new.org_id and referral_credit_pct > 0;
  end if;

  select referred_by into v_ref from organizations where id = new.org_id and referral_rewarded_at is null;
  if v_ref is not null then
    update organizations set referral_rewarded_at = now() where id = new.org_id;
    select p.price_usd into v_ref_price from organizations o join plans p on p.id = o.plan_id where o.id = v_ref;
    select p.price_usd into v_new_price from organizations o join plans p on p.id = o.plan_id where o.id = new.org_id;

    if exists (select 1 from organizations where id = v_ref and street_collectors is not null) then
      if exists (select 1 from referral_rewards where referrer_org = v_ref and kind <> 'none') then
        insert into referral_rewards (referrer_org, referred_org, kind, value) values (v_ref, new.org_id, 'none', 0)
        on conflict (referred_org) do nothing;
      else
        update organizations set referral_credit_pct = greatest(referral_credit_pct, 20) where id = v_ref;
        insert into referral_rewards (referrer_org, referred_org, kind, value) values (v_ref, new.org_id, 'discount', 20)
        on conflict (referred_org) do nothing;
      end if;
    elsif coalesce(v_new_price, 0) < coalesce(v_ref_price, 0) then
      insert into referral_rewards (referrer_org, referred_org, kind, value) values (v_ref, new.org_id, 'none', 0)
      on conflict (referred_org) do nothing;
    else
      -- Premio único: 20 % una sola vez; los siguientes invitados ya no dan beneficio.
      if exists (select 1 from referral_rewards where referrer_org = v_ref and kind <> 'none') then
        insert into referral_rewards (referrer_org, referred_org, kind, value) values (v_ref, new.org_id, 'none', 0)
        on conflict (referred_org) do nothing;
      else
        update organizations set referral_credit_pct = greatest(referral_credit_pct, 20) where id = v_ref;
        insert into referral_rewards (referrer_org, referred_org, kind, value) values (v_ref, new.org_id, 'discount', 20)
        on conflict (referred_org) do nothing;
      end if;
    end if;
  end if;

  perform set_config('veltrix.billing', 'off', true);
  return new;
end $function$;
