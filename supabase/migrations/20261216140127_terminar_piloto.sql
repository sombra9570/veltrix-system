-- Terminar el piloto antes de su fecha: quita el descuento y desde hoy paga el precio original, salvo lo ya pagado.
create or replace function public.admin_clear_pilot(p_org uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_paid_until date;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  select max(e.period_end) into v_paid_until from subscription_events e
   where e.org_id = p_org and e.status = 'paid' and not exists (select 1 from subscription_voids v where v.event_id = e.id);
  update organizations
     set next_billing_date = case when is_pilot then greatest(coalesce(v_paid_until, current_date), current_date) else next_billing_date end,
         trial_ends_at = case when is_pilot then least(trial_ends_at, now()) else trial_ends_at end,
         is_pilot = false, founder_discount_pct = 0, founder_until = null
   where id = p_org and deleted_at is null;
end $$;

revoke all on function public.admin_clear_pilot(uuid) from public, anon;
grant execute on function public.admin_clear_pilot(uuid) to authenticated;
