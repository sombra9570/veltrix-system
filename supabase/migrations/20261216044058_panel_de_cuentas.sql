-- Lista de Clientes y ficha de una cuenta del panel del superadmin. Ambas usan org_account_state.
create or replace function public.admin_account_row(p_org uuid) returns jsonb
    language plpgsql stable security definer
    set search_path to 'public'
    as $$
declare v jsonb;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  select jsonb_build_object(
    'org_id', o.id, 'name', o.name, 'email', o.billing_email, 'created_at', o.created_at,
    'country', o.signup_country, 'city', o.signup_city,
    'plan_code', p.code, 'plan', p.name, 'list_price', plan_price_for(o.plan_id, o.id),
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
end $$;

create or replace function public.admin_accounts() returns jsonb
    language plpgsql stable security definer
    set search_path to 'public'
    as $$
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  return coalesce((select jsonb_agg(admin_account_row(o.id) order by o.created_at desc)
                     from organizations o where o.deleted_at is null), '[]'::jsonb);
end $$;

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
        'months', e.months, 'period_start', e.period_start, 'period_end', e.period_end, 'note', e.note,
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
    'price', (select jsonb_build_object('list', plan_price_for(o.plan_id, o.id), 'addons', org_addons_usd(o.id),
                     'founder_pct', case when o.founder_until is not null and current_date < o.founder_until then o.founder_discount_pct else 0 end,
                     'referral_pct', o.referral_credit_pct, 'now', org_price_usd(o.id))
                from organizations o where o.id = p_org),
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
                                                    'status','done_at']) k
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
                                                        'is_pilot','founder_discount_pct','founder_until','referral_credit_pct','billing_email']) k
                              where a.old_data->k is distinct from a.new_data->k)), '[]'::jsonb)
  );
end $$;

revoke all on function public.admin_account_row(uuid) from public, anon;
grant execute on function public.admin_account_row(uuid) to authenticated;
revoke all on function public.admin_accounts() from public, anon;
grant execute on function public.admin_accounts() to authenticated;
revoke all on function public.admin_account(uuid) from public, anon;
grant execute on function public.admin_account(uuid) to authenticated;
