-- Estado y ficha de la cuenta en la moneda en que se le cobra, con sus rutas y su dueño

create or replace function public.org_account_state(p_org uuid) returns jsonb
    language plpgsql stable security definer
    set search_path to 'public'
    as $$
declare
  o organizations%rowtype; pl plans%rowtype;
  v_paid boolean; v_state text; v_until date; v_days int; v_months int; v_debt numeric;
  v_ro timestamptz; v_purge_days int; v_price numeric; v_local numeric; v_cur text; v_change timestamptz; v_login timestamptz; v_active timestamptz;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  select * into o from organizations where id = p_org;
  if not found then return null; end if;
  select * into pl from plans where id = o.plan_id;
  v_price := org_price_usd(p_org);
  v_local := org_price_local(p_org);
  v_cur := org_billing_currency(p_org);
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
    'currency', v_cur,
    'price_local', v_local,
    'debt_local', round(case when v_debt is not null then greatest(1, ceil(v_days / 30.0)) * v_local end, 2),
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

-- Fila de la cuenta: precio de lista en su moneda, rutas contratadas y en uso, y el dueño con su correo
create or replace function public.admin_account_row(p_org uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v jsonb;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  select jsonb_build_object(
    'org_id', o.id, 'name', o.name, 'email', o.billing_email, 'created_at', o.created_at,
    'country', o.signup_country, 'city', o.signup_city,
    'plan_code', p.code, 'plan', p.name, 'list_price', org_base_price(o.id), 'currency', org_billing_currency(o.id),
    'routes', case when o.street_collectors is not null then
                jsonb_build_object('contracted', o.street_collectors, 'used', street_routes_used(o.id)) end,
    'owner', (select jsonb_build_object('user_id', m.user_id, 'name', pr.full_name, 'email', u.email)
                from memberships m join profiles pr on pr.id = m.user_id join auth.users u on u.id = m.user_id
               where m.org_id = o.id and m.role = 'owner' and m.deleted_at is null
               order by m.created_at limit 1),
    'is_pilot', o.is_pilot, 'trial_ends_at', o.trial_ends_at, 'next_billing_date', o.next_billing_date,
    'founder_discount_pct', o.founder_discount_pct, 'founder_until', o.founder_until, 'referral_credit_pct', o.referral_credit_pct,
    'cats', coalesce((select jsonb_agg(distinct cat) from companies c cross join lateral unnest(coalesce(c.business_categories, '{}')) cat
                       where c.org_id = o.id and c.deleted_at is null), '[]'::jsonb),
    'status', org_account_state(o.id),
    'last_payment', (select jsonb_build_object('at', e.created_at, 'amount_usd', e.amount_usd, 'method', coalesce(e.method, e.gateway),
                             'currency', e.currency, 'amount_paid', e.amount_paid, 'months', e.months)
                       from subscription_events e
                      where e.org_id = o.id and e.status = 'paid'
                        and not exists (select 1 from subscription_voids v where v.event_id = e.id)
                      order by e.created_at desc limit 1),
    'usage', (select jsonb_build_object('users', l.used_users, 'max_users', l.max_users,
                       'branches', l.used_branches, 'max_branches', l.max_branches,
                       'companies', l.used_companies, 'max_companies', l.max_companies,
                       'storage_mb', round(coalesce((select sum((so.metadata->>'size')::numeric) from storage.objects so
                                                      where (storage.foldername(so.name))[1] = o.id::text), 0) / 1048576.0, 2),
                       'max_storage_mb', l.max_storage_mb)
                from org_limits(o.id) l),
    'pending_proofs', (select count(*) from payment_proofs pp where pp.org_id = o.id and pp.status = 'pending'),
    'open_promise', (select jsonb_build_object('date', n.promise_date, 'amount', n.promise_amount)
                       from platform_account_notes n
                      where n.org_id = o.id and n.done_at is null and n.promise_date is not null
                      order by n.promise_date limit 1)
  ) into v
  from organizations o join plans p on p.id = o.plan_id
  where o.id = p_org and o.deleted_at is null;
  return v;
end $function$;
revoke all on function public.admin_account_row(uuid) from public, anon;
grant execute on function public.admin_account_row(uuid) to authenticated;

-- Ficha: pagos con las rutas que cubren, mensualidad en la moneda de la cuenta y otras cuentas del mismo dueño
create or replace function public.admin_account(p_org uuid) returns jsonb
    language plpgsql stable security definer
    set search_path to 'public'
    as $$
declare v_row jsonb; v_last uuid;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  v_row := admin_account_row(p_org);
  if v_row is null then raise exception 'Organización inexistente'; end if;
  -- Solo se puede anular el último pago válido, el que fijó el "pagado hasta" actual
  select e.id into v_last from subscription_events e join organizations o on o.id = e.org_id
   where e.org_id = p_org and e.status = 'paid' and e.gateway in ('manual', 'qr')
     and e.period_end is not distinct from o.next_billing_date
     and not exists (select 1 from subscription_voids v where v.event_id = e.id)
   order by e.created_at desc limit 1;
  return jsonb_build_object(
    'account', v_row,
    'payments', coalesce((select jsonb_agg(jsonb_build_object(
        'id', e.id, 'at', e.created_at, 'status', e.status, 'gateway', e.gateway, 'ref', e.gateway_ref,
        'method', e.method, 'currency', e.currency, 'amount_paid', e.amount_paid, 'amount_usd', e.amount_usd,
        'months', e.months, 'routes', e.routes, 'kind', e.kind, 'period_start', e.period_start, 'period_end', e.period_end, 'note', e.note,
        'recorded_by', (select pr.full_name from profiles pr where pr.id = e.recorded_by),
        'can_void', e.id = v_last,
        'void', (select jsonb_build_object('reason', vd.reason, 'at', vd.voided_at,
                          'by', (select pr.full_name from profiles pr where pr.id = vd.voided_by))
                   from subscription_voids vd where vd.event_id = e.id))
        order by e.created_at desc) from subscription_events e where e.org_id = p_org), '[]'::jsonb),
    'proofs', coalesce((select jsonb_agg(jsonb_build_object(
        'id', pp.id, 'at', pp.created_at, 'months', pp.months, 'amount', pp.amount, 'currency', pp.currency,
        'method', pp.method, 'reference', pp.reference, 'path', pp.file_path, 'status', pp.status, 'note', pp.note,
        'decided_at', pp.decided_at, 'decided_by', (select pr.full_name from profiles pr where pr.id = pp.decided_by))
        order by pp.created_at desc) from payment_proofs pp where pp.org_id = p_org), '[]'::jsonb),
    'price', (select jsonb_build_object('list', org_base_price(o.id), 'currency', org_billing_currency(o.id),
                     'addons', round(org_addons_usd(o.id) * usd_rate(org_billing_currency(o.id)), 2),
                     'founder_pct', case when o.founder_until is not null and current_date < o.founder_until then o.founder_discount_pct else 0 end,
                     'referral_pct', o.referral_credit_pct, 'now', org_price_local(o.id), 'now_usd', org_price_usd(o.id),
                     'rate', usd_rate(org_billing_currency(o.id)),
                     'route_price', case when o.street_collectors is not null then
                        (select case when org_billing_currency(o.id) = 'BOB' then sp.collector_bs else sp.collector_usd end from street_plan sp where sp.id) end)
                from organizations o where o.id = p_org),
    -- Otras cuentas del mismo dueño, para no registrar un pago o un piloto en la cuenta equivocada
    'owner_accounts', coalesce((select jsonb_agg(jsonb_build_object('org_id', o2.id, 'name', o2.name,
                     'state', org_account_state(o2.id)->>'state') order by o2.created_at)
                from organizations o2
               where o2.id <> p_org and o2.deleted_at is null
                 and exists (select 1 from memberships m2 where m2.org_id = o2.id and m2.role = 'owner' and m2.deleted_at is null
                               and m2.user_id = (select m.user_id from memberships m where m.org_id = p_org and m.role = 'owner'
                                                   and m.deleted_at is null order by m.created_at limit 1))), '[]'::jsonb),
    'plans', coalesce((select jsonb_agg(jsonb_build_object('code', p.code, 'name', p.name, 'price_usd', p.price_usd,
                     'max_users', p.max_users, 'max_branches', p.max_branches, 'max_companies', p.max_companies) order by p.price_usd)
                from plans p where p.is_active), '[]'::jsonb),
    'modules', coalesce((select jsonb_agg(om.module order by om.module) from org_modules om
                where om.org_id = p_org and om.enabled), '[]'::jsonb),
    'companies', coalesce((select jsonb_agg(jsonb_build_object('name', c.legal_name, 'type', c.business_type,
                     'cats', coalesce(c.business_categories, '{}'),
                     'branches', (select count(*) from branches b where b.company_id = c.id and b.deleted_at is null))
                     order by c.created_at) from companies c where c.org_id = p_org and c.deleted_at is null), '[]'::jsonb),
    'team', coalesce((select jsonb_agg(t order by t->>'role', t->>'name') from (
        select jsonb_build_object('name', pr.full_name, 'role', string_agg(distinct m.role::text, ', '),
                                  'active', bool_or(coalesce(m.is_active, true)),
                                  'last_login', (select u.last_sign_in_at from auth.users u where u.id = m.user_id)) t
          from memberships m join profiles pr on pr.id = m.user_id
         where m.org_id = p_org and m.deleted_at is null
         group by m.user_id, pr.full_name) x), '[]'::jsonb),
    'notes', coalesce((select jsonb_agg(jsonb_build_object('id', n.id, 'at', n.created_at, 'body', n.body,
                     'promise_date', n.promise_date, 'promise_amount', n.promise_amount, 'done_at', n.done_at,
                     'by', (select pr.full_name from profiles pr where pr.id = n.created_by))
                     order by n.done_at is not null, n.created_at desc) from platform_account_notes n where n.org_id = p_org), '[]'::jsonb),
    -- Lo que se hizo sobre la cuenta: cambios del superadmin y movimientos de cobro
    'activity', coalesce((select jsonb_agg(jsonb_build_object('at', a.created_at, 'table', a.table_name, 'action', a.action,
                     'by', (select pr.full_name from profiles pr where pr.id = a.actor_id),
                     'data', case when a.action = 'UPDATE' then (
                                select jsonb_object_agg(k, jsonb_build_array(a.old_data->k, a.new_data->k))
                                  from unnest(array['plan_id','subscription_status','next_billing_date','trial_ends_at','grace_ends_at',
                                                    'is_pilot','founder_discount_pct','founder_until','referral_credit_pct','billing_email',
                                                    'street_collectors','status','done_at']) k
                                 where a.old_data->k is distinct from a.new_data->k)
                              when a.table_name = 'organizations' and a.action = 'INSERT' then null
                              else a.new_data - array['org_id','id','created_by','recorded_by','voided_by','file_path'] end)
                     order by a.created_at desc)
                from (select * from audit_log a
                       where a.org_id = p_org
                         and (a.table_name in ('subscription_events','subscription_voids','payment_proofs','platform_account_notes')
                              or (a.table_name = 'organizations' and a.action <> 'UPDATE')
                              or (a.table_name = 'organizations' and exists (select 1 from platform_admins pa where pa.user_id = a.actor_id)))
                       order by a.created_at desc limit 60) a
               where a.action <> 'UPDATE' or a.table_name <> 'organizations'
                  or exists (select 1 from unnest(array['plan_id','subscription_status','next_billing_date','trial_ends_at','grace_ends_at',
                                                        'is_pilot','founder_discount_pct','founder_until','referral_credit_pct','billing_email',
                                                        'street_collectors']) k
                              where a.old_data->k is distinct from a.new_data->k)), '[]'::jsonb)
  );
end $$;

revoke all on function public.admin_account_row(uuid) from public, anon;
grant execute on function public.admin_account_row(uuid) to authenticated;
revoke all on function public.admin_accounts() from public, anon;
grant execute on function public.admin_accounts() to authenticated;
revoke all on function public.admin_account(uuid) from public, anon;
grant execute on function public.admin_account(uuid) to authenticated;
