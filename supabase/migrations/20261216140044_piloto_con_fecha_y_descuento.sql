-- Piloto: el superadmin fija hasta qué fecha dura y su descuento, de 0 a 100 % sobre el precio original.
-- Al 100 % la cuenta no paga hasta esa fecha; con menos de 100 % paga cada mes el precio con descuento.
-- Reemplaza los dos tramos anteriores (días gratis y después meses con descuento de fundador hasta 90 %).
-- El descuento del piloto llega a 100 % (antes el tope era 90 %)
alter table public.organizations drop constraint organizations_founder_discount_pct_check,
  add constraint organizations_founder_discount_pct_check check (founder_discount_pct between 0 and 100);

drop function if exists public.admin_set_pilot(uuid, integer, integer, integer);

create or replace function public.admin_set_pilot(p_org uuid, p_until date, p_discount_pct integer) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_paid_until date; v_next date;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  if p_until is null or p_until <= current_date or p_until > current_date + 730 then raise exception 'PILOT_UNTIL_INVALID'; end if;
  if p_discount_pct is null or p_discount_pct not between 0 and 100 then raise exception 'PILOT_DISCOUNT_INVALID'; end if;
  perform 1 from organizations where id = p_org and deleted_at is null for update;
  if not found then raise exception 'Organización inexistente'; end if;
  -- Hasta dónde cubren los pagos válidos de la cuenta
  select max(e.period_end) into v_paid_until from subscription_events e
   where e.org_id = p_org and e.status = 'paid' and not exists (select 1 from subscription_voids v where v.event_id = e.id);
  -- Al 100 % el próximo cobro es al terminar el piloto; con menos, desde hoy, salvo lo ya pagado
  v_next := case when p_discount_pct = 100 then greatest(p_until, coalesce(v_paid_until, p_until))
                 else greatest(coalesce(v_paid_until, current_date), current_date) end;
  update organizations
     set is_pilot = true,
         founder_discount_pct = p_discount_pct,
         founder_until = p_until,
         trial_ends_at = p_until::timestamp at time zone 'UTC',
         next_billing_date = v_next,
         subscription_status = 'active',
         grace_ends_at = null
   where id = p_org;
  return jsonb_build_object('pilot_until', p_until, 'discount_pct', p_discount_pct,
    'next_charge', case when p_discount_pct < 100 then v_next end,
    'price_now', org_price_local(p_org), 'currency', org_billing_currency(p_org));
end $$;

revoke all on function public.admin_set_pilot(uuid, date, integer) from public, anon;
grant execute on function public.admin_set_pilot(uuid, date, integer) to authenticated;
