-- Tarjeta de cuotas: un abono solo se completa con abono.
-- * El cobro guarda su tipo (cuota completa o abono) en payments.kind.
-- * La cuota completa son cuotas enteras desde la primera pendiente: lo abonado en esa cuota pasa a la siguiente,
--   que queda esperando completarse.
-- * La tarjeta marca la cuota que se completó con abono (se ve con el nombre Abono y la fecha en que se completó).
alter table public.payments add column kind text check (kind in ('installment', 'partial'));
comment on column public.payments.kind is 'Tipo de cobro en la tarjeta de cuotas: installment (cuota completa) o partial (abono). Vacío en cobros de caja y en los anteriores a este cambio.';

-- Cuota completa: el monto tiene que ser una o más cuotas enteras, contadas desde la primera pendiente
-- en el mismo orden en que se reparte el cobro (lo ya abonado en la primera no se descuenta: pasa a la siguiente)
CREATE OR REPLACE FUNCTION public.fits_whole_installments(p_customer uuid, p_order uuid, p_amount numeric) RETURNS boolean
    LANGUAGE sql STABLE
    SET search_path TO 'public'
    AS $$
  select exists (
    select 1 from (
      select sum(i.amount) over (order by i.due_date, o.created_at, i.number rows between unbounded preceding and current row) as acc
        from installments i join orders o on o.id = i.order_id
       where o.customer_id = p_customer and o.status = 'confirmed'
         and o.approval_status in ('auto_approved', 'approved')
         and (p_order is null or o.id = p_order)
         and i.amount - installment_paid(i.id) > 0
    ) q
    where abs(q.acc - p_amount) < 0.005);
$$;

revoke all on function public.fits_whole_installments(uuid, uuid, numeric) from public, anon, authenticated;
grant execute on function public.fits_whole_installments(uuid, uuid, numeric) to service_role;

-- register_payment recibe el tipo de cobro (p_kind); se reemplaza la versión sin él
drop function public.register_payment(uuid, public.payment_origin, public.payment_method, numeric, uuid, uuid, uuid[], uuid, timestamp with time zone, uuid);

CREATE OR REPLACE FUNCTION public.register_payment(p_customer uuid, p_origin public.payment_origin, p_method public.payment_method, p_amount numeric, p_shift uuid DEFAULT NULL::uuid, p_route uuid DEFAULT NULL::uuid, p_installment_ids uuid[] DEFAULT NULL::uuid[], p_offline_uuid uuid DEFAULT NULL::uuid, p_collected_at timestamp with time zone DEFAULT now(), p_order uuid DEFAULT NULL::uuid, p_kind text DEFAULT NULL::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare
  v_id uuid; c customers%rowtype; v_currency char(3); v_custody custody_status;
  v_left numeric := p_amount; v_take numeric; v_bal numeric; v_r record;
begin
  perform assert_route_open(p_route);
  perform assert_route_open((select route_id from customers where id = p_customer));
  if p_amount is null or p_amount <= 0 then raise exception 'Monto inválido'; end if;

  -- Idempotencia: si ya llegó este cobro offline, devuelve el existente
  if p_offline_uuid is not null then
    select id into v_id from payments where offline_uuid = p_offline_uuid;
    if v_id is not null then return v_id; end if;
  end if;

  select * into c from customers where id = p_customer and deleted_at is null;
  if not found then raise exception 'Cliente inexistente'; end if;
  if p_method = 'card' and not org_service(c.org_id, 'card')
     and exists (select 1 from branches b join companies co on co.id = b.company_id
                  where b.id = c.branch_id and 'restaurant' = any(co.business_categories)) then
    raise exception 'CARD_OFF';
  end if;
  if c.is_walk_in and p_order is null and p_installment_ids is null then
    raise exception 'Para consumidor final indique el pedido que se cobra';
  end if;

  -- Tipo de cobro de la tarjeta de cuotas: cuota completa o abono. La cuota completa son cuotas enteras desde la
  -- primera pendiente; lo abonado en esa cuota pasa a la siguiente (un abono solo se completa con abono).
  if p_kind is not null and p_kind not in ('installment', 'partial') then raise exception 'Tipo de cobro inválido'; end if;
  if p_kind = 'installment' and not fits_whole_installments(c.id, p_order, p_amount) then raise exception 'INSTALLMENT_WHOLE_ONLY'; end if;

  -- Permisos según origen
  if p_origin = 'pos_counter' then
    perform 1 from register_shifts s where s.id = p_shift and s.cashier_id = auth.uid()
                     and s.status = 'open' and s.branch_id = c.branch_id for share;
    if not found then
      raise exception 'Necesita un turno de caja abierto propio en esta sucursal';
    end if;
    p_route := null;
  else
    if not exists (select 1 from collection_routes r where r.id = p_route and r.collector_id = auth.uid()
                     and r.is_active and r.branch_id = c.branch_id) then
      raise exception 'Esta ruta no está asignada a usted';
    end if;
    p_shift := null;
  end if;

  v_custody := case when p_method <> 'cash' then 'direct_to_account'
                    when p_origin = 'field_route' then 'in_collector_hands'
                    else 'in_register' end;
  select base_currency into v_currency from companies where id = c.company_id;

  insert into payments (branch_id, customer_id, origin_type, shift_id, route_id, collected_by,
                        method, amount, currency, custody_status, offline_uuid, collected_at, kind)
  values (c.branch_id, c.id, p_origin, p_shift, p_route, auth.uid(),
          p_method, p_amount, v_currency, v_custody, p_offline_uuid, p_collected_at, p_kind)
  returning id into v_id;

  -- Aplicación a cuotas (más antigua primero). Cada cuota se bloquea mientras se cobra,
  -- así dos cobros simultáneos no pueden pasarse del saldo.
  for v_r in
    select i.id, i.amount
      from installments i join orders o on o.id = i.order_id
     where o.customer_id = c.id and o.status = 'confirmed'
       and o.approval_status in ('auto_approved','approved')
       and (p_installment_ids is null or i.id = any(p_installment_ids))
       and (p_order is null or o.id = p_order)
     order by i.due_date, o.created_at, i.number
       for update of i
  loop
    exit when v_left <= 0;
    v_bal := v_r.amount - installment_paid(v_r.id);
    continue when v_bal <= 0;
    v_take := least(v_left, v_bal);
    insert into payment_allocations (payment_id, installment_id, amount) values (v_id, v_r.id, v_take);
    v_left := v_left - v_take;
  end loop;

  if v_left > 0 then
    raise exception 'El monto excede la deuda pendiente en % (no se registró nada)', v_left;
  end if;
  return v_id;
end $$;

revoke all on function public.register_payment(uuid, public.payment_origin, public.payment_method, numeric, uuid, uuid, uuid[], uuid, timestamp with time zone, uuid, text) from public, anon;
grant execute on function public.register_payment(uuid, public.payment_origin, public.payment_method, numeric, uuid, uuid, uuid[], uuid, timestamp with time zone, uuid, text) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.sup_register_payment(p_route uuid, p_customer uuid, p_method public.payment_method, p_amount numeric, p_kind text, p_order uuid DEFAULT NULL::uuid, p_offline_uuid uuid DEFAULT NULL::uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes; c customers%rowtype; v_sup uuid; v_id uuid; v_left numeric; v_bal numeric; v_take numeric;
        v_cur char(3); v_r record; v_custody custody_status;
begin
  r := _sup_route(p_route);
  if r.supervisor_id = auth.uid() then v_sup := _sup_open(p_route); end if;
  if p_kind = 'installment' then
    if not has_perm('payments.record_installment', r.branch_id) then raise exception 'LOAN_NO_PERMISSION'; end if;
  elsif p_kind = 'partial' then
    if not has_perm('payments.record_partial', r.branch_id) then raise exception 'LOAN_NO_PERMISSION'; end if;
  else raise exception 'Tipo de cobro inválido'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Monto inválido'; end if;
  if p_offline_uuid is not null then
    select id into v_id from payments where offline_uuid = p_offline_uuid;
    if v_id is not null then return v_id; end if;
  end if;
  select * into c from customers where id = p_customer and deleted_at is null and route_id = r.id;
  if not found then raise exception 'Cliente inexistente'; end if;
  -- Cuota completa: cuotas enteras desde la primera pendiente; lo abonado pasa a la siguiente (un abono solo se completa con abono)
  if p_kind = 'installment' and not fits_whole_installments(c.id, p_order, p_amount) then raise exception 'INSTALLMENT_WHOLE_ONLY'; end if;
  v_custody := case when p_method <> 'cash' then 'direct_to_account' else 'in_collector_hands' end;
  select base_currency into v_cur from companies where id = c.company_id;
  insert into payments (branch_id, customer_id, origin_type, route_id, collected_by, method, amount, currency, custody_status, offline_uuid, collected_at, kind)
  values (c.branch_id, c.id, 'field_route', r.id, auth.uid(), p_method, p_amount, v_cur, v_custody, p_offline_uuid, now(), p_kind)
  returning id into v_id;
  v_left := p_amount;
  for v_r in
    select i.id, i.amount from installments i join orders o on o.id = i.order_id
     where o.customer_id = c.id and o.status = 'confirmed' and o.approval_status in ('auto_approved','approved')
       and (p_order is null or o.id = p_order)
     order by i.due_date, o.created_at, i.number for update of i
  loop
    exit when v_left <= 0;
    v_bal := v_r.amount - installment_paid(v_r.id);
    continue when v_bal <= 0;
    v_take := least(v_left, v_bal);
    insert into payment_allocations (payment_id, installment_id, amount) values (v_id, v_r.id, v_take);
    v_left := v_left - v_take;
  end loop;
  if v_left > 0 then raise exception 'El monto excede la deuda pendiente en % (no se registró nada)', v_left; end if;
  if v_sup is not null then
  insert into route_supervision_log (supervision_id, org_id, route_id, supervisor_id, action, detail)
  values (v_sup, r.org_id, r.id, auth.uid(), 'other',
          jsonb_build_object('text', case p_kind when 'partial' then 'Registró un abono de ' else 'Registró un cobro de ' end || p_amount || ' a ' || c.name));
  end if;
  return v_id;
end $$;

revoke all on function public.sup_register_payment(uuid, uuid, public.payment_method, numeric, text, uuid, uuid) from public, anon;
grant execute on function public.sup_register_payment(uuid, uuid, public.payment_method, numeric, text, uuid, uuid) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.customer_credit_cards(p_customer uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(x order by x->>'created'), '[]'::jsonb) from (
    select jsonb_build_object(
      'id', o.id, 'created', o.created_at, 'total', o.total_amount,
      -- Capital: lo prestado sin interés (en ventas a crédito, el precio)
      'principal', coalesce((select l.principal from loans l where l.order_id = o.id), o.subtotal),
      'every_days', (select i2.due_date - i1.due_date from installments i1 join installments i2
                       on i2.order_id = i1.order_id and i2.number = i1.number + 1
                      where i1.order_id = o.id order by i1.number limit 1),
      -- Cada cuota: número, vencimiento, monto, pagado, último cobro y si se completó con abono
      -- (está pagada y el último cobro que la tocó fue un abono)
      'i', (select jsonb_agg(jsonb_build_array(i.number, i.due_date, i.amount, coalesce(t.paid, 0), t.last_at,
                coalesce(t.paid, 0) >= i.amount - 0.004 and coalesce((
                  select pp.kind = 'partial' from payment_allocations al join payments pp on pp.id = al.payment_id
                   where al.installment_id = i.id and al.amount > 0 and pp.reverses_payment_id is null
                     and not exists (select 1 from payments x where x.reverses_payment_id = pp.id)
                   order by pp.collected_at desc, al.created_at desc limit 1), false)) order by i.number)
              from installments i left join installment_totals t on t.installment_id = i.id where i.order_id = o.id)
    ) as x
      from orders o
     where o.customer_id = p_customer and o.status = 'confirmed' and o.deleted_at is null
       and o.approval_status in ('auto_approved', 'approved')
       and (exists (select 1 from installments i left join installment_totals t on t.installment_id = i.id
                     where i.order_id = o.id and i.amount - coalesce(t.paid, 0) > 0)
            or exists (select 1 from installments i join payment_allocations a on a.installment_id = i.id
                         join payments p on p.id = a.payment_id
                        where i.order_id = o.id and p.settlement_id is null))
  ) t;
$$;

revoke all on function public.customer_credit_cards(uuid) from public, anon, authenticated;
grant execute on function public.customer_credit_cards(uuid) to service_role;
