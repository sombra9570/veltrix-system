-- Caja: el turno abierto del usuario se busca SIEMPRE en su empresa activa (profiles.org_id).
-- Antes cada función buscaba "el turno abierto de este usuario" sin empresa: quien trabaja en dos
-- empresas (dueño con dos negocios, zona de pruebas) veía en una el turno de la otra.
-- Una sola función base reemplaza las búsquedas repetidas.

drop index if exists public.one_open_shift_per_cashier;
create unique index one_open_shift_per_cashier on public.register_shifts (cashier_id, org_id) where status = 'open';

create or replace function public.my_open_shift()
returns public.register_shifts
language sql stable security definer set search_path to 'public'
as $$
  select s.* from register_shifts s
   where s.cashier_id = auth.uid() and s.status = 'open'
     and s.org_id = (select p.org_id from profiles p where p.id = auth.uid());
$$;
revoke all on function public.my_open_shift() from public, anon;
grant execute on function public.my_open_shift() to authenticated;

CREATE OR REPLACE FUNCTION public.cashier_home()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare s register_shifts%rowtype;
begin
  s := my_open_shift();

  return jsonb_build_object(
    'shift', case when s.id is null then null else jsonb_build_object(
      'id', s.id, 'can_reverse', has_perm('payments.reverse', s.branch_id),
      'opened_at', s.opened_at,
      'opening_cash', s.opening_cash, 'expected', case when has_perm('cash.see_expected', s.branch_id) then _shift_expected_cash(s.id) end,
      'register', (select name from cash_registers where id = s.register_id),
      'branch', (select name from branches where id = s.branch_id),
      'currency', (select base_currency from companies where id = s.company_id),
      'payments', (
        select coalesce(jsonb_agg(jsonb_build_object(
                 'id', p.id, 'at', p.collected_at, 'customer', c.name,
                 'method', p.method, 'amount', p.amount, 'is_reversal', p.reverses_payment_id is not null,
                 'reversal', (select r.status::text from payment_reversals r where r.payment_id = p.id and r.status in ('pending', 'approved') limit 1)) order by p.collected_at desc), '[]'::jsonb)
          from payments p join customers c on c.id = p.customer_id
         where p.shift_id = s.id),
      'movements', (
        select coalesce(jsonb_agg(jsonb_build_object(
                 'id', m.id, 'at', m.created_at, 'type', m.type,
                 'amount', m.amount, 'description', m.description) order by m.created_at desc), '[]'::jsonb)
          from cash_movements m
         where m.shift_id = s.id)
    ) end,

    'registers', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'id', r.id, 'name', r.name, 'branch', b.name, 'currency', co.base_currency,
               'busy', exists (select 1 from register_shifts x where x.register_id = r.id and x.status = 'open'))
             order by b.name, r.name), '[]'::jsonb)
        from cash_registers r
        join branches b on b.id = r.branch_id
        join companies co on co.id = r.company_id
       where r.is_active and r.deleted_at is null and b.is_active and b.deleted_at is null
         and (has_branch_role(r.branch_id, '{cashier}') or owner_of_branch(r.branch_id) or can_charge_tables(r.branch_id))),

    'last_closed', (
      select jsonb_build_object('status', x.status, 'difference', x.difference, 'closed_at', x.closed_at,
                                'currency', (select base_currency from companies where id = x.company_id))
        from register_shifts x
       where x.cashier_id = auth.uid() and x.status <> 'open'
         and x.org_id = (select p.org_id from profiles p where p.id = auth.uid())
       order by x.closed_at desc limit 1)
  );
end $function$;

CREATE OR REPLACE FUNCTION public.get_cashier_queue()
 RETURNS TABLE(order_id uuid, customer_id uuid, customer_name text, vendor_name text, total numeric, balance numeric, created_at timestamp with time zone, detail text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select o.id, c.id, coalesce((select dt.name from dining_tables dt where dt.id = o.table_id), c.name), pv.full_name, o.total_amount,
         o.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0),
         o.created_at,
         (select nullif(trim(concat_ws(' ', a.brand, a.model, a.identifier)), '')
            from work_orders w join assets a on a.id = w.asset_id where w.order_id = o.id)
    from orders o
    join customers c on c.id = o.customer_id
    join profiles pv on pv.id = o.vendor_id
   where o.status = 'confirmed' and o.payment_condition = 'cash'
     and o.approval_status in ('auto_approved','approved')
     and o.branch_id = (my_open_shift()).branch_id
     and o.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0) > 0
     and (has_branch_role(o.branch_id, '{cashier}') or owner_of_branch(o.branch_id) or is_branch_manager(o.branch_id)
          or (o.table_id is not null and can_charge_tables(o.branch_id)
              and (o.vendor_id = auth.uid() or has_perm('tables.others', o.branch_id))))
   order by o.created_at;
$function$;

CREATE OR REPLACE FUNCTION public.cashier_order_items_v2(p_order uuid)
 RETURNS TABLE(description text, qty numeric, unit_price numeric, line_total numeric, sku text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select i.description, i.qty, i.unit_price, i.line_total,
         case when has_perm('products.see_code', o.branch_id) then pr.sku end
    from order_items i
    join orders o on o.id = i.order_id
    left join products pr on pr.id = i.product_id
   where o.id = p_order
     and o.status = 'confirmed'
     and o.branch_id = (my_open_shift()).branch_id
     and i.kitchen_status is distinct from 'cancelled'
   order by i.created_at;
$function$;

CREATE OR REPLACE FUNCTION public.get_pending_settlements()
 RETURNS TABLE(settlement_id uuid, route_name text, collector_name text, created_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select st.id, r.name, p.full_name, st.created_at
    from route_settlements st
    join collection_routes r on r.id = st.route_id
    join profiles p on p.id = st.collector_id
   where st.status = 'pending_delivery'
     and st.branch_id = (my_open_shift()).branch_id
   order by st.created_at;
$function$;

CREATE OR REPLACE FUNCTION public.add_cash_movement(p_type cash_movement_type, p_amount numeric, p_description text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare s register_shifts%rowtype; v_id uuid; v_cur char(3);
begin
  s := my_open_shift();
  if s.id is null then raise exception 'Necesita un turno de caja abierto'; end if;
  if p_type = 'withdrawal' and not company_allows_withdrawals(s.company_id) then
    raise exception 'En este rubro no hay retiros: registre un gasto';
  end if;
  if not has_perm(case p_type when 'withdrawal' then 'cash.withdraw' when 'deposit' then 'cash.deposit' when 'change_fund' then 'cash.change_fund' else 'cash.expense' end, s.branch_id) then raise exception 'Tu usuario no tiene permiso para registrar este movimiento de caja'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Monto inválido'; end if;
  if coalesce(trim(p_description), '') = '' then raise exception 'Indique el motivo'; end if;
  select base_currency into v_cur from companies where id = s.company_id;

  insert into cash_movements (branch_id, type, amount, currency, shift_id, description, created_by)
  values (s.branch_id, p_type, round(p_amount, 2), v_cur, s.id, trim(p_description), auth.uid())
  returning id into v_id;
  return v_id;
end $function$;

CREATE OR REPLACE FUNCTION public.cash_movement_types()
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare s register_shifts%rowtype;
begin
  s := my_open_shift();
  if s.branch_id is null then return '{}'; end if;
  return array(select t from (values ('expense','cash.expense'),('withdrawal','cash.withdraw'),('deposit','cash.deposit'),('change_fund','cash.change_fund')) v(t,k)
                where has_perm(k, s.branch_id) and (t <> 'withdrawal' or company_allows_withdrawals(s.company_id)));
end $function$;

CREATE OR REPLACE FUNCTION public.cashier_find_debtors(p_search text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_branch uuid := (my_open_shift()).branch_id; q text := nullif(lower(trim(coalesce(p_search, ''))), '');
begin
  if v_branch is null then raise exception 'Necesita un turno de caja abierto'; end if;
  if q is null or length(q) < 2 then return '[]'::jsonb; end if;
  return (
    select coalesce(jsonb_agg(x), '[]'::jsonb) from (
      select jsonb_build_object('id', c.id, 'name', c.name,
               'doc', case when c.tax_id is null then null else '•••' || right(c.tax_id, 3) end,
               'balance', customer_open_balance(c.id), 'overdue', customer_overdue(c.id)) as x
        from customers c
       where c.branch_id = v_branch and not c.is_walk_in and c.deleted_at is null
         and (lower(c.name) like '%' || q || '%' or lower(coalesce(c.tax_id, '')) = q)
         and customer_open_balance(c.id) > 0
       order by c.name limit 20) t);
end $function$;

CREATE OR REPLACE FUNCTION public.delivery_cash_receive(p_order uuid, p_counted numeric)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare dc delivery_cash%rowtype; o orders%rowtype; s register_shifts%rowtype;
begin
  select * into dc from delivery_cash where order_id = p_order for update;
  if not found or dc.status <> 'with_driver' then raise exception 'CASH_NOT_PENDING'; end if;
  if not can_delivery(dc.branch_id, 'delivery.cash') then raise exception 'PERM_DENIED'; end if;
  if p_counted is null or p_counted < 0 then raise exception 'CASH_INVALID'; end if;
  select * into o from orders where id = p_order;
  s := my_open_shift();
  if s.id is null or s.branch_id <> dc.branch_id then raise exception 'SHIFT_REQUIRED'; end if;
  if p_counted > 0 then
    perform register_payment(o.customer_id, 'pos_counter', 'cash', round(p_counted, 2), s.id, null, null, null, now(), o.id);
  end if;
  update delivery_cash set status = 'received', received_by = auth.uid(), received_at = now(),
         counted = round(p_counted, 2), difference = round(p_counted, 2) - amount where order_id = p_order;
end $function$;

CREATE OR REPLACE FUNCTION public.receive_settlement(p_settlement uuid, p_declared_cash numeric)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare st route_settlements%rowtype; s register_shifts%rowtype;
begin
  select * into st from route_settlements where id = p_settlement for update;
  if not found or st.status <> 'pending_delivery' then raise exception 'Rendición inexistente o ya recibida'; end if;
  s := my_open_shift();
  if s.id is null or s.branch_id <> st.branch_id then raise exception 'Necesita un turno de caja abierto en esta sucursal'; end if;
  if p_declared_cash is null or p_declared_cash < 0 then raise exception 'Declare el efectivo contado'; end if;

  update route_settlements
     set received_by_shift_id = s.id, received_at = now(),
         declared_cash_delivered = p_declared_cash,
         difference = p_declared_cash - expected_cash_delivery,
         status = 'received_in_pos'
   where id = st.id;
  update payments set custody_status = 'in_register'
   where settlement_id = st.id and custody_status = 'in_collector_hands';
end $function$;

CREATE OR REPLACE FUNCTION public.wo_take_advance(p_wo uuid, p_method payment_method, p_amount numeric)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare w work_orders%rowtype; o orders%rowtype; s register_shifts%rowtype; v_pay uuid; v_total numeric;
begin
  w := _wo_for(p_wo, 'workshop.advance');
  if w.status in ('delivered', 'cancelled') then raise exception 'WO_CLOSED'; end if;
  select * into o from orders where id = w.order_id;
  if o.status <> 'draft' then raise exception 'La orden ya fue facturada'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Monto inválido'; end if;
  v_total := coalesce((select sum(line_total) from order_items where order_id = o.id), 0);
  if v_total <= 0 then raise exception 'WO_NO_LINES'; end if;
  if wo_advance_total(w.id) + p_amount > v_total + 0.004 then raise exception 'WO_ADVANCE_EXCEEDS'; end if;
  s := my_open_shift();
  if s.id is null or s.branch_id <> w.branch_id then raise exception 'Necesita un turno de caja abierto propio en esta sucursal'; end if;
  insert into payments (branch_id, customer_id, origin_type, shift_id, collected_by, method, amount, currency, custody_status, collected_at)
  values (w.branch_id, o.customer_id, 'pos_counter', s.id, auth.uid(), p_method, round(p_amount, 2), o.currency,
          (case when p_method <> 'cash' then 'direct_to_account' else 'in_register' end)::custody_status, now())
  returning id into v_pay;
  insert into work_order_advances (org_id, branch_id, work_order_id, payment_id, created_by)
  values (w.org_id, w.branch_id, w.id, v_pay, auth.uid());
  return v_pay;
end $function$;
