-- Estado único de una cuenta, calculado en un solo lugar y usado por la lista de Clientes y la ficha.
-- state: demo | expired_trial | overdue | grace | pilot | trial | due_soon | prepaid | current
create or replace function public.org_account_state(p_org uuid) returns jsonb
    language plpgsql stable security definer
    set search_path to 'public'
    as $$
declare
  o organizations%rowtype; pl plans%rowtype;
  v_paid boolean; v_state text; v_until date; v_days int; v_months int; v_debt numeric;
  v_ro timestamptz; v_purge_days int; v_price numeric; v_change timestamptz; v_login timestamptz; v_active timestamptz;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  select * into o from organizations where id = p_org;
  if not found then return null; end if;
  select * into pl from plans where id = o.plan_id;
  v_price := org_price_usd(p_org);
  v_paid := exists (select 1 from subscription_events e where e.org_id = p_org and e.status = 'paid'
                     and not exists (select 1 from subscription_voids v where v.event_id = e.id));
  -- Días en solo lectura antes del borrado: la misma regla que auto_purge_candidates
  v_purge_days := coalesce(case when module_enabled(p_org, 'field_collection') then (select sp.purge_after_days from street_plan sp where sp.id) end,
                           pl.purge_after_days, (select s.days from purge_auto_settings s));

  if o.is_demo then
    v_state := 'demo';
  elsif o.subscription_status = 'suspended' then
    v_state := case when v_paid then 'overdue' else 'expired_trial' end;
    v_until := o.next_billing_date;
    v_days := current_date - o.next_billing_date;
    v_ro := coalesce(o.grace_ends_at, o.updated_at);
  elsif o.subscription_status = 'past_due_grace' then
    -- Una cuenta que nunca pagó no debe nada: su prueba venció
    v_state := case when v_paid then 'grace' else 'expired_trial' end;
    v_until := o.next_billing_date;
    v_days := current_date - o.next_billing_date;
    v_ro := o.grace_ends_at;
  elsif o.next_billing_date is not null and o.next_billing_date < current_date then
    -- Vencida, todavía sin pasar por el proceso de cada hora
    v_state := case when v_paid then 'overdue' else 'expired_trial' end;
    v_until := o.next_billing_date;
    v_days := current_date - o.next_billing_date;
  elsif o.is_pilot then
    v_state := 'pilot';
    v_until := coalesce(o.next_billing_date, o.trial_ends_at::date);
    v_days := v_until - current_date;
  elsif not v_paid then
    v_state := 'trial';
    v_until := coalesce(o.next_billing_date, o.trial_ends_at::date);
    v_days := v_until - current_date;
  else
    v_until := o.next_billing_date;
    v_days := v_until - current_date;
    if v_days <= 7 then
      v_state := 'due_soon';
    elsif v_until > (current_date + interval '1 month')::date then
      v_state := 'prepaid';
      v_months := (extract(year from age(v_until, current_date)) * 12 + extract(month from age(v_until, current_date)))::int;
    else
      v_state := 'current';
    end if;
  end if;

  if v_state in ('overdue', 'grace') and v_days is not null then
    v_debt := greatest(1, ceil(v_days / 30.0)) * v_price;
  end if;

  select max(a.created_at) into v_change from audit_log a
   where a.org_id = p_org and a.actor_id is not null
     and not exists (select 1 from platform_admins pa where pa.user_id = a.actor_id);
  select max(u.last_sign_in_at) into v_login from memberships m join auth.users u on u.id = m.user_id
   where m.org_id = p_org and m.deleted_at is null
     and not exists (select 1 from platform_admins pa where pa.user_id = m.user_id);
  v_active := greatest(v_change, v_login);

  return jsonb_build_object(
    'state', v_state,
    'until', v_until,
    'days', v_days,
    'months_ahead', v_months,
    'debt_usd', round(v_debt, 2),
    'price_now', v_price,
    'ever_paid', v_paid,
    'read_only_since', v_ro,
    'purge_on', case when v_ro is not null then (v_ro + make_interval(days => v_purge_days))::date end,
    'purge_days', v_purge_days,
    'purge_auto', (select s.enabled from purge_auto_settings s),
    'last_change', v_change,
    'last_login', v_login,
    'last_active', v_active,
    'health', case
      when v_state = 'demo' then 'none'
      when v_state in ('overdue', 'grace', 'expired_trial') then 'red'
      when v_active is null or v_active < now() - interval '7 days' then 'red'
      when v_state in ('due_soon', 'trial', 'pilot') and v_days <= 7 then 'yellow'
      else 'green' end
  );
end $$;

revoke all on function public.org_account_state(uuid) from public, anon;
grant execute on function public.org_account_state(uuid) to authenticated;
