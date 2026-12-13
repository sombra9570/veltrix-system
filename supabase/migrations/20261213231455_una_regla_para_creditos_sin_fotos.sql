-- Una sola regla para saber si en una ruta se puede crear un crédito sin la foto del cliente o sin las fotos del documento:
-- lo puede el administrador de la empresa (y el de la plataforma), y el cobrador solo si la ruta lo permite (si la ruta no lo dice, es No).
-- Antes el teléfono (collector_day) usaba has_perm, que junta los permisos de todas las rutas del cobrador en la sucursal,
-- y el servidor (create_street_loan) miraba solo la ruta del crédito, también para el administrador. Por eso el teléfono
-- podía dejar crear el crédito sin fotos y el servidor después lo rechazaba. Ahora los dos usan route_allows.
-- Para los cobradores no cambia nada hoy: solo las rutas dicen estos permisos.

create or replace function public.route_allows(p_route collection_routes, p_key text)
 returns boolean
 language sql
 stable
 set search_path to 'public'
as $function$
  select is_platform_admin() or is_org_owner(p_route.org_id) or coalesce((p_route.permissions ->> p_key)::boolean, false)
$function$;

revoke all on function public.route_allows(collection_routes, text) from public, anon, authenticated;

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
        'can_no_photo', route_allows(r, 'loans.no_photo'),
        'can_no_id_photo', route_allows(r, 'loans.no_id_photo'),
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
        'locked', (r.locked_by is not null), 'read_only', not org_writable(r.org_id), 'can_settings', coalesce((r.permissions->>'collector.settings')::boolean, has_perm('collector.settings', r.branch_id)),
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

create or replace function public.create_street_loan(p_route uuid, p_customer uuid, p_principal numeric, p_interest numeric, p_count integer, p_every_days integer, p_first_due date, p_notes text DEFAULT NULL::text, p_loan_date date DEFAULT NULL::date) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes%rowtype; c customers%rowtype; pol jsonb; v_int numeric; v_total numeric; v_cur char(3);
        v_order uuid; v_reasons text[] := '{}'; v_status approval_status; v_today date;
        v_can_back boolean; v_at timestamptz; v_tz text;
begin
  perform assert_route_open(p_route);
  select * into r from collection_routes where id = p_route and deleted_at is null and is_active;
  if not found or not (r.collector_id = auth.uid() or is_branch_manager(r.branch_id) or is_org_owner(r.org_id)) then
    raise exception 'Esta ruta no está asignada a usted';
  end if;
  if not has_perm('loans.create', r.branch_id) then raise exception 'LOAN_NO_PERMISSION'; end if;
  select * into c from customers where id = p_customer and branch_id = r.branch_id and deleted_at is null and not is_walk_in;
  if not found then raise exception 'Elija un cliente registrado'; end if;
  if c.route_id is distinct from r.id then
    if c.route_id is null then update customers set route_id = r.id where id = c.id;
    else raise exception 'LOAN_OTHER_ROUTE'; end if;
  end if;

  pol := loan_policy(r.org_id);
  v_today := branch_today(r.branch_id);
  -- Fecha distinta a la de hoy (rutas que ya existían en cuaderno u otro sistema): solo con el permiso de la ruta
  v_can_back := is_org_owner(r.org_id) or is_branch_manager(r.branch_id) or coalesce((r.permissions->>'loans.backdate')::boolean, false);
  if p_loan_date is not null and p_loan_date <> v_today then
    if not v_can_back then raise exception 'LOAN_BACKDATE_LOCKED'; end if;
    if p_loan_date > v_today then raise exception 'Fecha del préstamo inválida'; end if;
  end if;
  v_int := coalesce(p_interest, (pol->>'interest_default')::numeric);
  if v_int <> (pol->>'interest_default')::numeric and not has_perm('loans.interest', r.branch_id) then
    raise exception 'LOAN_INTEREST_LOCKED';
  end if;
  if p_principal is null or p_principal <= 0 then raise exception 'Monto inválido'; end if;
  if p_count is null or p_count < 1 or p_count > 120 then raise exception 'Número de cuotas inválido'; end if;
  if p_every_days is null or p_every_days < 1 or p_every_days > 92 then raise exception 'Frecuencia inválida'; end if;
  if p_first_due is null or (p_first_due < v_today and not v_can_back) then raise exception 'Fecha de primera cuota inválida'; end if;
  if v_int < 0 or v_int > 500 then raise exception 'LOAN_POLICY_INVALID'; end if;

  if c.credit_cap is not null then
    if p_principal > c.credit_cap then raise exception 'LOAN_CUSTOMER_CAP:%', c.credit_cap; end if;
  elsif coalesce((r.permissions->>'max_loan')::numeric, 0) > 0 and p_principal > (r.permissions->>'max_loan')::numeric then raise exception 'LOAN_ROUTE_MAX_AMOUNT'; end if;
  if coalesce((r.permissions->>'max_cards')::numeric, 0) > 0
     and (select count(*) from loans l2 join orders o2 on o2.id = l2.order_id
           where l2.customer_id = c.id and l2.cancelled_at is null and o2.status = 'confirmed' and o2.approval_status <> 'rejected'
             and exists (select 1 from installments i2 where i2.order_id = o2.id and i2.amount - installment_paid(i2.id) > 0))
         >= (r.permissions->>'max_cards')::numeric then raise exception 'LOAN_ROUTE_MAX_CARDS'; end if;
  if not route_allows(r, 'loans.no_photo') and c.photo_path is null then raise exception 'LOAN_NEEDS_PHOTO'; end if;
  if not route_allows(r, 'loans.no_id_photo') and (c.doc_photo_path is null or c.doc_back_photo_path is null) then raise exception 'LOAN_NEEDS_ID'; end if;
  v_total := round(p_principal * (1 + v_int / 100), 2);

  if v_int < (pol->>'interest_min')::numeric or v_int > (pol->>'interest_max')::numeric then v_reasons := array_append(v_reasons, 'interest'); end if;
  if p_count > (pol->>'max_installments')::numeric then v_reasons := array_append(v_reasons, 'installments'); end if;
  if (pol->>'max_amount_customer')::numeric > 0
     and customer_open_balance(c.id) + v_total > (pol->>'max_amount_customer')::numeric then v_reasons := array_append(v_reasons, 'amount'); end if;
  if (pol->>'max_active_loans_customer')::numeric > 0
     and (select count(*) from loans l join orders o on o.id = l.order_id
           where l.customer_id = c.id and o.status = 'confirmed' and o.approval_status <> 'rejected'
             and exists (select 1 from installments i where i.order_id = o.id and i.amount - installment_paid(i.id) > 0))
         >= (pol->>'max_active_loans_customer')::numeric then v_reasons := array_append(v_reasons, 'active_loans'); end if;
  if (pol->>'max_daily_lent_collector')::numeric > 0
     and (select coalesce(sum(l.principal), 0) from loans l join orders o on o.id = l.order_id
           where l.created_by = auth.uid() and o.approval_status <> 'rejected' and l.cancelled_at is null
             and (l.created_at at time zone (select timezone from branches where id = r.branch_id))::date = v_today)
         + p_principal > (pol->>'max_daily_lent_collector')::numeric then v_reasons := array_append(v_reasons, 'daily'); end if;

  if p_principal > route_fund_balance(r.id) then v_reasons := array_append(v_reasons, 'funds'); end if;
  select base_currency into v_cur from companies where id = r.company_id;
  select timezone into v_tz from branches where id = r.branch_id;
  v_at := case when p_loan_date is null or p_loan_date = v_today then now() else (p_loan_date + time '12:00') at time zone v_tz end;
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, notes, route_id, created_at)
  values (r.branch_id, c.id, auth.uid(), 'credit', v_cur, 'loan', nullif(trim(coalesce(p_notes, '')), ''), r.id, v_at)
  returning id into v_order;
  insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate)
  values (r.org_id, v_order, null, 'Préstamo', 1, v_total, 0);
  perform generate_installments(v_order, p_count, p_every_days, p_first_due, false);

  insert into loans (order_id, org_id, branch_id, customer_id, route_id, collector_id, principal, interest_pct,
                     installments, every_days, first_due, pending_reasons, created_at)
  values (v_order, r.org_id, r.branch_id, c.id, r.id, r.collector_id, round(p_principal, 2), v_int,
          p_count, p_every_days, p_first_due, v_reasons, v_at);

  perform set_config('veltrix.loan_approval',
                     case when cardinality(v_reasons) = 0 or is_branch_manager(r.branch_id) or is_org_owner(r.org_id) then 'auto_approved' else 'pending_supervisor' end, true);
  update orders set status = 'confirmed' where id = v_order;
  perform set_config('veltrix.loan_approval', '', true);

  -- El movimiento de caja del desembolso queda con la misma fecha del préstamo
  if p_loan_date is not null and p_loan_date <> v_today then
    update cash_movements set created_at = v_at where id = (select movement_id from loans where order_id = v_order);
  end if;
  select approval_status into v_status from orders where id = v_order;
  return jsonb_build_object('order_id', v_order, 'approval', v_status, 'reasons', to_jsonb(v_reasons),
                            'total', v_total, 'each', (select amount from installments where order_id = v_order and number = 1));
end $$;

revoke all on function public.create_street_loan(uuid, uuid, numeric, numeric, integer, integer, date, text, date) from public, anon, authenticated;
