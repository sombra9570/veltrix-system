-- El adelanto guarda la custodia con su tipo (igual que register_payment)
create or replace function public.wo_take_advance(p_wo uuid, p_method public.payment_method, p_amount numeric) returns uuid
  language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype; o orders%rowtype; v_shift uuid; v_pay uuid; v_total numeric;
begin
  w := _wo_for(p_wo, 'workshop.advance');
  if w.status in ('delivered', 'cancelled') then raise exception 'WO_CLOSED'; end if;
  select * into o from orders where id = w.order_id;
  if o.status <> 'draft' then raise exception 'La orden ya fue facturada'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Monto inválido'; end if;
  v_total := coalesce((select sum(line_total) from order_items where order_id = o.id), 0);
  if v_total <= 0 then raise exception 'WO_NO_LINES'; end if;
  if wo_advance_total(w.id) + p_amount > v_total + 0.004 then raise exception 'WO_ADVANCE_EXCEEDS'; end if;
  select id into v_shift from register_shifts where cashier_id = auth.uid() and status = 'open' and branch_id = w.branch_id limit 1;
  if v_shift is null then raise exception 'Necesita un turno de caja abierto propio en esta sucursal'; end if;
  insert into payments (branch_id, customer_id, origin_type, shift_id, collected_by, method, amount, currency, custody_status, collected_at)
  values (w.branch_id, o.customer_id, 'pos_counter', v_shift, auth.uid(), p_method, round(p_amount, 2), o.currency,
          (case when p_method <> 'cash' then 'direct_to_account' else 'in_register' end)::custody_status, now())
  returning id into v_pay;
  insert into work_order_advances (org_id, branch_id, work_order_id, payment_id, created_by)
  values (w.org_id, w.branch_id, w.id, v_pay, auth.uid());
  return v_pay;
end $$;
