-- El QR de pago del cobrador es solo el que él pone en la configuración de su ruta.
-- Si la ruta no tiene QR propio ya no se toma el de la sucursal: el botón "Enviar QR de pago por WhatsApp" no aparece.
create or replace function public.collector_day() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select jsonb_build_object(
    'generated_at', now(),
    'routes', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', r.id, 'name', r.name, 'branch', b.name,
        'currency', (select base_currency from companies where id = r.company_id),
        'today', branch_today(r.branch_id),
        'unsettled_cash', (select coalesce(sum(amount), 0) from payments
                            where route_id = r.id and collected_by = auth.uid() and settlement_id is null and method = 'cash'),
        'unsettled_digital', (select coalesce(sum(amount), 0) from payments
                               where route_id = r.id and collected_by = auth.uid() and settlement_id is null and method <> 'cash'),
        'unsettled_expenses', (select coalesce(sum(amount), 0) from cash_movements
                                where route_id = r.id and created_by = auth.uid() and settlement_id is null and type = 'expense'),
        'unsettled_loans', (select coalesce(sum(case when type = 'loan_return' then -amount else amount end), 0) from cash_movements
                               where route_id = r.id and created_by = auth.uid() and settlement_id is null
                                 and type in ('loan_disbursement', 'loan_return')),
        'policy', loan_policy(r.org_id),
        'fund_balance', route_fund_balance(r.id),
        'period', route_period(r.id), 'days', route_days(r.id, 14),
        'liquidations', route_liquidations_list(r.id, 3),
        'fund_float', (loan_policy(r.org_id)->>'route_float')::numeric,
        'can_loan', coalesce((r.permissions->>'loans.create')::boolean, has_perm('loans.create', r.branch_id)),
        'can_liquidate', coalesce((r.permissions->>'routes.liquidate')::boolean, has_perm('routes.liquidate', r.branch_id)),
        'can_invest', coalesce((r.permissions->>'routes.invest')::boolean, has_perm('routes.invest', r.branch_id)),
        'can_customers', coalesce((r.permissions->>'loans.customers')::boolean, has_perm('loans.customers', r.branch_id)),
        'can_no_photo', coalesce((r.permissions->>'loans.no_photo')::boolean, has_perm('loans.no_photo', r.branch_id)),
        'can_no_id_photo', coalesce((r.permissions->>'loans.no_id_photo')::boolean, has_perm('loans.no_id_photo', r.branch_id)),
        'can_backdate', coalesce((r.permissions->>'loans.backdate')::boolean, false),
        'can_gallery', coalesce((r.permissions->>'customers.photo_gallery')::boolean, has_perm('customers.photo_gallery', r.branch_id)),
        'can_change_loc', coalesce((r.permissions->>'customers.change_location')::boolean, has_perm('customers.change_location', r.branch_id)),
        'can_interest', coalesce((r.permissions->>'loans.interest')::boolean, has_perm('loans.interest', r.branch_id)),
        'can_expenses', coalesce((r.permissions->>'collector.expenses')::boolean, has_perm('collector.expenses', r.branch_id)),
        'can_portfolio', coalesce((r.permissions->>'collector.portfolio')::boolean, has_perm('collector.portfolio', r.branch_id)),
        'can_delete_credits', coalesce((r.permissions->>'collector.delete_credits')::boolean, has_perm('collector.delete_credits', r.branch_id)),
        'can_delete_customers', coalesce((r.permissions->>'collector.delete_customers')::boolean, has_perm('collector.delete_customers', r.branch_id)),
        'can_delete_installments', coalesce((r.permissions->>'collector.delete_installments')::boolean, has_perm('collector.delete_installments', r.branch_id)),
        'commission_pct', coalesce((r.permissions->>'commission_pct')::numeric, 3),
        'max_loan', coalesce((r.permissions->>'max_loan')::numeric, 0),
        'locked', (r.locked_by is not null), 'can_settings', coalesce((r.permissions->>'collector.settings')::boolean, has_perm('collector.settings', r.branch_id)),
        'pay_qr', r.pay_qr_path, 'branch_id', r.branch_id, 'own_qr', (r.pay_qr_path is not null),
        'pay_qr_note', case when r.pay_qr_path is not null then r.pay_qr_note end,
        'org_id', r.org_id,
        'notices_unread', (select count(*) from route_notices n where n.route_id = r.id and n.read_at is null and n.kind <> 'report'),
        'customers', coalesce((
          select jsonb_agg(x order by (x->>'overdue')::numeric desc, x->>'name') from (
            select jsonb_build_object(
              'id', c.id, 'name', c.name, 'phone', c.phone, 'address', c.address, 'tax_id', c.tax_id, 'business', c.business,
              'g_name', c.guarantor_name, 'g_phone', c.guarantor_phone, 'g_lat', c.guarantor_lat, 'g_lng', c.guarantor_lng,
              'lat', c.gps_lat, 'lng', c.gps_lng,
              'credits', customer_credit_cards(c.id), 'rating', customer_rating(c.id),
              'last_visit', (select jsonb_build_object('at', v.visited_at, 'result', v.result, 'notes', v.notes,
                                 'promise_date', v.promise_date, 'promise_amount', v.promise_amount)
                                 from visits v where v.customer_id = c.id order by v.visited_at desc limit 1),
              'paid_today', exists (select 1 from payments p2 where p2.customer_id = c.id and p2.route_id = r.id and p2.amount > 0 and p2.reverses_payment_id is null
                                    and (p2.collected_at at time zone b.timezone)::date = branch_today(r.branch_id)),
              'balance', customer_open_balance(c.id),
              'overdue', customer_overdue(c.id),
              'due_today', (select coalesce(sum(i.amount - installment_paid(i.id)), 0)
                              from installments i join orders o on o.id = i.order_id
                             where o.customer_id = c.id and o.status = 'confirmed'
                               and o.approval_status in ('auto_approved','approved')
                               and i.due_date = branch_today(c.branch_id)),
              'next_due', (select min(i.due_date) from installments i join orders o on o.id = i.order_id
                            where o.customer_id = c.id and o.status = 'confirmed'
                              and o.approval_status in ('auto_approved','approved')
                              and i.amount - installment_paid(i.id) > 0),
              'visited_today', exists (select 1 from visits v where v.customer_id = c.id and v.route_id = r.id
                                         and (v.visited_at at time zone b.timezone)::date = branch_today(r.branch_id))
                            or exists (select 1 from payments p where p.customer_id = c.id and p.route_id = r.id
                                         and (p.collected_at at time zone b.timezone)::date = branch_today(r.branch_id))
            ) as x
              from customers c
             where c.route_id = r.id and c.deleted_at is null) t), '[]'::jsonb),
        'settlements', coalesce((
          select jsonb_agg(jsonb_build_object('id', s.id, 'at', s.created_at, 'status', s.status,
                   'cash', s.total_cash_collected, 'expenses', s.total_expenses, 'deliver', s.expected_cash_delivery)
                 order by s.created_at desc)
            from (select * from route_settlements where route_id = r.id and collector_id = auth.uid()
                  order by created_at desc limit 5) s), '[]'::jsonb)
      ) order by r.name)
        from collection_routes r join branches b on b.id = r.branch_id
       where r.collector_id = auth.uid() and r.is_active and r.deleted_at is null), '[]'::jsonb));
$$;

revoke all on function public.collector_day() from public, anon;
grant execute on function public.collector_day() to authenticated;
