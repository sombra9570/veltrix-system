-- Recibo numerado de cada pago de la suscripción a Veltrix (serie única de la plataforma).
-- El dueño lo descarga en Mi plan y el superadmin (o quien tenga el permiso de ver cobros) en la ficha de la cuenta.
-- Un pago anulado conserva su número y su recibo sale marcado como anulado.
create sequence public.subscription_receipt_seq;
-- Los pagos que ya existen reciben su número al crear la columna (los registros de pagos no se editan);
-- desde ahí, el número lo pone la base al registrar cada pago confirmado.
alter table public.subscription_events add column receipt_no integer unique default nextval('public.subscription_receipt_seq');
alter table public.subscription_events alter column receipt_no drop default;

create or replace function public.subscription_receipt_no() returns trigger
  language plpgsql security definer set search_path to 'public' as $$
begin
  if new.status = 'paid' and new.receipt_no is null then new.receipt_no := nextval('subscription_receipt_seq'); end if;
  return new;
end $$;
create trigger subscription_events_receipt_no before insert on public.subscription_events
  for each row execute function public.subscription_receipt_no();

-- Datos del recibo: lo ve el dueño de la cuenta o el equipo con el permiso de ver cobros
create or replace function public.subscription_receipt_data(p_event uuid) returns jsonb
  language plpgsql stable security definer set search_path to 'public' as $$
declare e subscription_events%rowtype; o organizations%rowtype;
begin
  select * into e from subscription_events where id = p_event;
  if not found then raise exception 'RECEIPT_NOT_FOUND'; end if;
  if not (is_org_owner(e.org_id) or staff_can('billing_view')) then raise exception 'PERM_DENIED'; end if;
  if e.status <> 'paid' or e.receipt_no is null then raise exception 'RECEIPT_PENDING'; end if;
  select * into o from organizations where id = e.org_id;
  return jsonb_build_object(
    'id', e.id, 'receipt_no', e.receipt_no, 'at', e.created_at,
    'account', o.name,
    'owner', (select pr.full_name from memberships m join profiles pr on pr.id = m.user_id
               where m.org_id = o.id and m.role = 'owner' and m.deleted_at is null order by m.created_at limit 1),
    'kind', e.kind,
    'plan', case when e.routes is null and o.street_collectors is null then (select p.name from plans p where p.id = o.plan_id) end,
    'routes', e.routes, 'months', e.months,
    'period_start', e.period_start, 'period_end', e.period_end,
    'currency', coalesce(case when e.amount_paid is not null then e.currency end, 'USD'),
    'amount', coalesce(e.amount_paid, e.amount_usd),
    'method', coalesce(e.method, e.gateway),
    'voided', exists (select 1 from subscription_voids v where v.event_id = e.id));
end $$;

revoke all on function public.subscription_receipt_no() from public, anon, authenticated;
revoke all on function public.subscription_receipt_data(uuid) from public, anon;
grant execute on function public.subscription_receipt_data(uuid) to authenticated;

-- Mi plan: cada pago del historial trae su código y número de recibo
create or replace function public.my_billing(p_org uuid) returns jsonb
  language plpgsql stable security definer set search_path to 'public' as $function$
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
    'founder_active', o.is_pilot and o.founder_until is not null and current_date < o.founder_until,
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
                  'id', e.id, 'receipt_no', e.receipt_no,
                  'at', e.created_at, 'amount', e.amount_usd, 'status', e.status, 'gateway', e.gateway,
                  'period_end', e.period_end) order by e.created_at desc), '[]'::jsonb)
                  from (select * from subscription_events e where e.org_id = p_org and not exists (select 1 from subscription_voids v where v.event_id = e.id) order by e.created_at desc limit 24) e)
  );
end $function$;
