-- No retirados: + productos con IMEI de la empresa (solo a quien puede declarar abandonado),
-- para pasar un equipo abandonado al inventario como usado.
create or replace function public.wo_unclaimed(p_branch uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare b branches%rowtype; c companies%rowtype; v_now timestamptz := now();
begin
  b := _units_branch(p_branch, 'workshop.unclaimed');
  select * into c from companies where id = b.company_id;
  return jsonb_build_object(
    'notice_days', c.unclaimed_notice_days, 'limit_days', c.unclaimed_limit_days, 'final_days', c.unclaimed_final_days,
    'storage_fee', c.unclaimed_storage_fee,
    'products', case when has_perm('workshop.abandon', b.id) then (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name) order by p.name), '[]'::jsonb)
                  from products p where p.company_id = b.company_id and p.serialized and p.is_active and p.deleted_at is null) else '[]'::jsonb end,
    'list', (select coalesce(jsonb_agg(x.j order by x.overdue desc, x.ready_at), '[]'::jsonb) from (
      select r.ready_at, coalesce(r.until < branch_today(b.id), false) as overdue, jsonb_build_object(
          'id', w.id, 'no', upper(left(w.id::text, 8)), 'token', w.public_token,
          'customer', cu.name, 'phone', cu.phone,
          'asset', (select trim(concat_ws(' ', a.brand, a.model)) from assets a where a.id = w.asset_id),
          'identifier', (select a.identifier from assets a where a.id = w.asset_id),
          'ready_at', r.ready_at, 'days', (branch_today(b.id) - (r.ready_at at time zone b.timezone)::date),
          'until', r.until, 'overdue', coalesce(r.until < branch_today(b.id), false),
          'notice_due', w.unclaimed_notified_at is null
                        or (c.unclaimed_notice_days is not null and w.unclaimed_notified_at <= v_now - make_interval(days => c.unclaimed_notice_days))
                        or (coalesce(r.until < branch_today(b.id), false) and w.unclaimed_final_at is null),
          'notices', w.unclaimed_notices, 'notified_at', w.unclaimed_notified_at, 'final_at', w.unclaimed_final_at,
          'abandon_ready', coalesce(_wo_abandon_ready(w), false),
          'storage', _wo_storage(w),
          'currency', o.currency, 'invoiced', o.status = 'confirmed',
          'total', case when o.status = 'confirmed' then o.total_amount
                        else coalesce((select sum(line_total) from order_items where order_id = o.id), 0) end,
          'due', case when o.status = 'confirmed'
                      then greatest(o.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0), 0) end) j
        from work_orders w
        join orders o on o.id = w.order_id
        join customers cu on cu.id = o.customer_id
        cross join lateral (select _wo_ready_at(w) as ready_at, _wo_pickup_until(w) as until) r
       where w.branch_id = b.id and w.status = 'done' and wo_visible(w)) x));
end $$;
