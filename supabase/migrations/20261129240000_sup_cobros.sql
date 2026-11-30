-- El supervisor (en supervisión activa) registra cobros de cuota completa o abonos en las rutas que supervisa.
-- Función nueva: no modifica register_payment ni nada existente. Cada acción exige su permiso propio.
create or replace function public.sup_register_payment(
  p_route uuid, p_customer uuid, p_method payment_method, p_amount numeric, p_kind text,
  p_order uuid default null, p_offline_uuid uuid default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare r collection_routes; c customers%rowtype; v_sup uuid; v_id uuid; v_left numeric; v_bal numeric; v_take numeric;
        v_cur char(3); v_r record; v_custody custody_status;
begin
  r := _sup_route(p_route);
  if r.supervisor_id is distinct from auth.uid() then raise exception 'PERM_DENIED'; end if;
  select s.id into v_sup from route_supervisions s where s.route_id = r.id and s.supervisor_id = auth.uid() and s.ended_at is null limit 1;
  if v_sup is null then raise exception 'SUPERVISION_NOT_STARTED'; end if;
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
  if not org_writable(c.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  v_custody := case when p_method <> 'cash' then 'direct_to_account' else 'in_collector_hands' end;
  select base_currency into v_cur from companies where id = c.company_id;
  insert into payments (branch_id, customer_id, origin_type, route_id, collected_by, method, amount, currency, custody_status, offline_uuid, collected_at)
  values (c.branch_id, c.id, 'field_route', r.id, auth.uid(), p_method, p_amount, v_cur, v_custody, p_offline_uuid, now())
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
  insert into route_supervision_log (supervision_id, org_id, route_id, supervisor_id, action, detail)
  values (v_sup, r.org_id, r.id, auth.uid(), 'other',
          jsonb_build_object('text', case p_kind when 'partial' then 'Registró un abono de ' else 'Registró un cobro de ' end || p_amount || ' a ' || c.name));
  return v_id;
end $$;
revoke execute on function public.sup_register_payment(uuid, uuid, payment_method, numeric, text, uuid, uuid) from public, anon;
grant execute on function public.sup_register_payment(uuid, uuid, payment_method, numeric, text, uuid, uuid) to authenticated;

-- Solo agrega dos claves de lectura a sup_route_detail (lo demás queda igual)
do $$ declare d text; begin
  d := pg_get_functiondef('public.sup_route_detail'::regproc);
  if position('can_record_installment' in d) = 0 then
    d := replace(d, '''can_invest'', has_perm(''routes.invest'', r.branch_id),',
      '''can_invest'', has_perm(''routes.invest'', r.branch_id), ''can_record_installment'', has_perm(''payments.record_installment'', r.branch_id), ''can_record_partial'', has_perm(''payments.record_partial'', r.branch_id),');
    assert position('can_record_partial' in d) > 0, 'sup_route_detail no cambió';
    execute d;
  end if;
end $$;
