-- Restaurante: dividir la cuenta por platos y reabrir una cuenta cerrada que aún no se cobró.
--   tables.split   separar platos de una mesa en una cuenta aparte que va a caja (el resto sigue abierto)
--   tables.reopen  reabrir una cuenta de mesa enviada a caja y todavía sin cobrar (por defecto, solo el encargado)
-- Partes iguales: se cobra en caja en varios pagos (la caja ya acepta cobros parciales).

do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.perm_catalog()'::regprocedure);
  n := replace(d, $x$'kitchen.sold_out']$x$, $x$'kitchen.sold_out', 'tables.split', 'tables.reopen']$x$);
  assert n <> d, 'catálogo';
  execute n;

  d := pg_get_functiondef('public.role_offered_keys_base(text)'::regprocedure);
  -- mozo
  n := replace(d, $x$'tables.transfer','tables.others','tables.close']
    when$x$, $x$'tables.transfer','tables.others','tables.close','tables.split','tables.reopen']
    when$x$);
  assert n <> d, 'ofrecidos';
  d := n;
  -- encargado (supervisor)
  n := replace(d, $x$'tables.close','kitchen.sold_out']$x$, $x$'tables.close','kitchen.sold_out','tables.split','tables.reopen']$x$);
  assert n <> d, 'ofrecidos encargado';
  execute n;

  d := pg_get_functiondef('public.role_default_keys(text)'::regprocedure);
  n := replace(d, $x$'tables.transfer','tables.others','tables.close']$x$, $x$'tables.transfer','tables.others','tables.close','tables.split']$x$);
  assert n <> d, 'por defecto';
  execute n;
end $mig$;

-- Separar platos de la mesa en una cuenta aparte (va a caja); la mesa sigue abierta con el resto
create or replace function public.close_table_split(p_order uuid, p_items uuid[], p_tip numeric default 0, p_discount numeric default 0)
 returns uuid language plpgsql security definer set search_path to 'public'
as $function$
declare o orders%rowtype; v_new uuid; v_pct numeric := coalesce(p_discount, 0); v_cap numeric; v_full numeric; v_n int; v_left int;
begin
  select * into o from orders where id = p_order for update;
  if not found or o.status <> 'draft' or o.order_type <> 'dine_in' then raise exception 'La cuenta ya está cerrada'; end if;
  perform table_check(o, 'tables.split');
  if not org_writable(o.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if coalesce(p_tip, 0) < 0 then raise exception 'Propina inválida'; end if;
  if v_pct < 0 or v_pct >= 100 then raise exception 'Descuento inválido'; end if;
  select count(*) into v_n from order_items where order_id = o.id and id = any(coalesce(p_items, '{}')) and kitchen_status is distinct from 'cancelled';
  if v_n = 0 or v_n <> coalesce(array_length(p_items, 1), 0) then raise exception 'SPLIT_ITEMS'; end if;
  select count(*) into v_left from order_items where order_id = o.id and kitchen_status is distinct from 'cancelled' and id <> all(p_items);
  if v_left = 0 then raise exception 'SPLIT_ALL'; end if;
  if v_pct > 0 then
    if not has_perm('tables.discount', o.branch_id) then raise exception 'PERM_DENIED'; end if;
    v_cap := my_limit('discount_pct', o.branch_id);
    if v_cap is not null and v_pct > v_cap then raise exception 'DISCOUNT_OVER_LIMIT:%', v_cap; end if;
  end if;
  -- La cuenta aparte nace como borrador sin mesa (una mesa tiene una sola cuenta abierta)
  -- y al confirmarse queda como cuenta de esa mesa
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, guests, notes)
  values (o.branch_id, o.customer_id, o.vendor_id, 'cash', o.currency, 'counter', null, o.notes)
  returning id into v_new;
  update order_items set order_id = v_new where order_id = o.id and id = any(p_items);
  if v_pct > 0 then
    select coalesce(sum(line_total), 0) into v_full from order_items where order_id = v_new and kitchen_status is distinct from 'cancelled';
    update order_items set unit_price = round(unit_price * (1 - v_pct / 100), 2) where order_id = v_new;
    update orders set notes = concat_ws(' · ', nullif(notes, ''), 'Descuento ' || v_pct || '%') where id = v_new;
    insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
    values (o.org_id, o.branch_id, 'orders', v_new, 'sale_discount', auth.uid(),
            jsonb_build_object('pct', v_pct, 'amount', round(v_full - (select coalesce(sum(line_total), 0) from order_items where order_id = v_new and kitchen_status is distinct from 'cancelled'), 2)));
  end if;
  update orders set tip_amount = round(coalesce(p_tip, 0), 2), status = 'confirmed', order_type = 'dine_in', table_id = o.table_id where id = v_new;
  insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
  values (o.org_id, o.branch_id, 'orders', v_new, 'table_split', auth.uid(), jsonb_build_object('from', o.id, 'items', v_n));
  return v_new;
end $function$;

-- ¿Se puede reabrir esta cuenta? (para mostrar el botón en caja)
create or replace function public.table_reopen_info(p_order uuid)
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $function$
declare o orders%rowtype;
begin
  select * into o from orders where id = p_order;
  if not found or o.order_type <> 'dine_in' or o.table_id is null or o.status <> 'confirmed' then return jsonb_build_object('can', false); end if;
  return jsonb_build_object('can',
    has_perm('tables.reopen', o.branch_id)
    and not exists (select 1 from installments i where i.order_id = o.id and installment_paid(i.id) <> 0),
    'table_busy', exists (select 1 from orders x where x.table_id = o.table_id and x.status = 'draft'));
end $function$;

-- Reabrir: la cuenta enviada a caja (sin cobros) vuelve a la mesa con los mismos platos y sin propina ni descuento
create or replace function public.reopen_table_order(p_order uuid)
 returns uuid language plpgsql security definer set search_path to 'public'
as $function$
declare o orders%rowtype; v_new uuid; v_pct numeric; it order_items%rowtype; v_item uuid;
begin
  select * into o from orders where id = p_order for update;
  if not found or o.order_type <> 'dine_in' or o.table_id is null or o.status <> 'confirmed' then raise exception 'REOPEN_INVALID'; end if;
  if not has_perm('tables.reopen', o.branch_id) then raise exception 'PERM_DENIED'; end if;
  if not org_writable(o.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if exists (select 1 from installments i where i.order_id = o.id and installment_paid(i.id) <> 0) then raise exception 'REOPEN_PAID'; end if;
  if exists (select 1 from orders x where x.table_id = o.table_id and x.status = 'draft') then raise exception 'TABLE_BUSY'; end if;
  -- descuento aplicado al cerrar: los precios vuelven a los de la carta
  select (new_data->>'pct')::numeric into v_pct from audit_log
   where table_name = 'orders' and row_id = o.id and action = 'sale_discount' order by created_at desc limit 1;
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, table_id, guests, notes)
  values (o.branch_id, o.customer_id, o.vendor_id, 'cash', o.currency, 'dine_in', o.table_id, o.guests,
          nullif(regexp_replace(coalesce(o.notes, ''), '( · )?Descuento [0-9.]+%', '', 'g'), ''))
  returning id into v_new;
  for it in select * from order_items where order_id = o.id order by created_at loop
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate, notes, kitchen_status, item_kind)
    values (it.org_id, v_new, it.product_id, it.description, it.qty,
            case when coalesce(v_pct, 0) > 0 then round(it.unit_price / (1 - v_pct / 100), 2) else it.unit_price end,
            it.tax_rate, it.notes, it.kitchen_status, it.item_kind)
    returning id into v_item;
    insert into order_item_modifiers (org_id, order_item_id, option_id, name, price_delta)
    select m.org_id, v_item, m.option_id, m.name, m.price_delta from order_item_modifiers m where m.order_item_id = it.id;
  end loop;
  -- la cuenta cerrada se anula (el inventario vuelve y se descuenta de nuevo al cerrar otra vez)
  perform set_config('veltrix.loan_cancel', 'on', true);
  update orders set status = 'cancelled' where id = o.id;
  perform set_config('veltrix.loan_cancel', '', true);
  insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
  values (o.org_id, o.branch_id, 'orders', o.id, 'table_reopen', auth.uid(), jsonb_build_object('new_order', v_new, 'total', o.total_amount));
  return v_new;
end $function$;

revoke all on function public.close_table_split(uuid, uuid[], numeric, numeric) from public, anon;
revoke all on function public.table_reopen_info(uuid) from public, anon;
revoke all on function public.reopen_table_order(uuid) from public, anon;
grant execute on function public.close_table_split(uuid, uuid[], numeric, numeric) to authenticated;
grant execute on function public.table_reopen_info(uuid) to authenticated;
grant execute on function public.reopen_table_order(uuid) to authenticated;
