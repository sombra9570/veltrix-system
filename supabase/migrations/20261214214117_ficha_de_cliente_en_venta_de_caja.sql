-- Venta de caja en la ficha del cliente: quien vende puede elegir al cliente también en la venta al contado
-- (de la misma sucursal). Sin cliente elegido, la venta sigue como Consumidor final.
drop function if exists public.create_sale(uuid, jsonb, text, numeric, timestamptz);

create or replace function public.create_sale(p_branch uuid, p_items jsonb, p_notes text, p_discount numeric default 0, p_at timestamptz default null, p_customer uuid default null)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare b branches%rowtype; v_cur char(3); v_order uuid; v_customer uuid; it jsonb; pr products%rowtype; v_qty numeric;
  v_pct numeric := coalesce(p_discount, 0); v_cap numeric; v_full numeric := 0; v_net numeric := 0; v_price numeric;
  v_opt jsonb; v_base numeric; v_item uuid;
  -- Desde cuándo un precio cuenta como visto: una semana antes de la venta
  v_since timestamptz := least(coalesce(p_at, now()), now()) - interval '7 days';
  v_unit numeric; v_delta numeric; v_seen numeric; v_lo numeric; v_hi numeric;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found then raise exception 'Sucursal inexistente'; end if;
  if not can_sell(b.id) then raise exception 'Sin permiso para vender en esta sucursal'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'El pedido no tiene ítems'; end if;
  if jsonb_array_length(p_items) > 200 then raise exception 'Demasiados ítems en un solo pedido'; end if;
  if v_pct < 0 or v_pct >= 100 then raise exception 'Descuento inválido'; end if;
  if v_pct > 0 then
    v_cap := my_limit('discount_pct', b.id);
    if v_cap is not null and v_pct > v_cap then raise exception 'DISCOUNT_OVER_LIMIT:%', v_cap; end if;
  end if;
  select base_currency into v_cur from companies where id = b.company_id;
  -- Cliente elegido en caja (de esta sucursal); sin cliente, Consumidor final
  if p_customer is not null then
    select id into v_customer from customers where id = p_customer and branch_id = b.id and deleted_at is null;
    if v_customer is null then raise exception 'Cliente inexistente'; end if;
  else
    v_customer := walk_in_customer(b.id);
  end if;
  perform ensure_default_warehouse(b.id);
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, notes)
  values (b.id, v_customer, auth.uid(), 'cash', v_cur, 'counter',
          nullif(concat_ws(' · ', nullif(trim(coalesce(p_notes, '')), ''), case when v_pct > 0 then 'Descuento ' || v_pct || '%' end), ''))
  returning id into v_order;
  for it in select * from jsonb_array_elements(p_items) loop
    v_qty := (it->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 or v_qty > 100000 then raise exception 'Cantidad inválida'; end if;
    select * into pr from products where id = (it->>'product_id')::uuid and company_id = b.company_id and is_active and is_sellable and deleted_at is null;
    if not found then raise exception 'Producto no disponible'; end if;
    v_opt := item_options_check(pr.id, it->'options');
    -- Precio del producto: el que vio el cajero, si fue real; si no, el actual
    v_unit := pr.unit_price;
    if jsonb_typeof(it->'price') = 'number' then
      v_seen := (it->>'price')::numeric;
      if v_seen = any(price_seen_values(pr.org_id, 'products', pr.id, 'unit_price', pr.unit_price, v_since)) then v_unit := v_seen; end if;
    end if;
    -- Opciones: lo que sumaron al verlas, si está entre lo mínimo y lo máximo que pudieron sumar; si no, lo actual
    v_delta := (v_opt->>'delta')::numeric;
    if jsonb_typeof(it->'delta') = 'number' and jsonb_array_length(v_opt->'ids') > 0 then
      v_seen := (it->>'delta')::numeric;
      select coalesce(sum((select min(x) from unnest(s.vals) x)), 0), coalesce(sum((select max(x) from unnest(s.vals) x)), 0)
        into v_lo, v_hi
        from (select price_seen_values(mo.org_id, 'modifier_options', mo.id, 'price_delta', mo.price_delta, v_since) vals
                from modifier_options mo where mo.id in (select x::uuid from jsonb_array_elements_text(v_opt->'ids') x)) s;
      if v_seen between v_lo and v_hi then v_delta := v_seen; end if;
    end if;
    v_base := v_unit + v_delta;
    v_price := round(v_base * (1 - v_pct / 100), 2);
    v_full := v_full + v_qty * v_base; v_net := v_net + v_qty * v_price;
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate)
    values (b.org_id, v_order, pr.id, pr.name || coalesce(' · ' || (v_opt->>'label'), ''), v_qty, v_price, pr.tax_rate)
    returning id into v_item;
    insert into order_item_modifiers (org_id, order_item_id, option_id, name, price_delta)
    select b.org_id, v_item, mo.id, mo.name, mo.price_delta from modifier_options mo
     where mo.id in (select x::uuid from jsonb_array_elements_text(v_opt->'ids') x);
  end loop;
  update orders set status = 'confirmed' where id = v_order;
  if v_pct > 0 then
    insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
    values (b.org_id, b.id, 'orders', v_order, 'sale_discount', auth.uid(),
            jsonb_build_object('pct', v_pct, 'amount', round(v_full - v_net, 2)));
  end if;
  return v_order;
end $function$;

revoke all on function public.create_sale(uuid, jsonb, text, numeric, timestamptz, uuid) from public, anon, authenticated;
grant execute on function public.create_sale(uuid, jsonb, text, numeric, timestamptz, uuid) to service_role;

drop function if exists public.create_sale_idem(uuid, jsonb, text, numeric, uuid, timestamptz, text, uuid, payment_method, uuid, uuid);

create or replace function public.create_sale_idem(p_branch uuid, p_items jsonb, p_notes text, p_discount numeric, p_uuid uuid,
  p_at timestamptz default null, p_type text default null, p_table uuid default null,
  p_pay_method payment_method default null, p_shift uuid default null, p_pay_uuid uuid default null, p_customer uuid default null)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v_order uuid; v_org uuid; ex offline_sales%rowtype; v_at timestamptz; v_customer uuid; v_balance numeric;
begin
  if p_uuid is null then raise exception 'Identificador de venta faltante'; end if;
  if p_pay_method is not null and p_pay_uuid is null then raise exception 'Identificador de cobro faltante'; end if;
  perform pg_advisory_xact_lock(hashtextextended(p_uuid::text, 0));
  v_at := case when p_at is null then null else greatest(least(p_at, now()), now() - interval '30 days') end;
  select * into ex from offline_sales where uuid = p_uuid;
  if found then
    if ex.vendor_id <> auth.uid() then raise exception 'Sin permiso'; end if;
    v_order := ex.order_id;
  else
    v_order := create_sale(p_branch, p_items, p_notes, coalesce(p_discount, 0), v_at, p_customer);
    if p_type = 'takeaway' then
      update orders set order_type = 'takeaway' where id = v_order and order_type = 'counter';
    elsif p_table is not null then
      if not exists (select 1 from dining_tables where id = p_table and branch_id = p_branch and is_active) then raise exception 'Mesa inexistente'; end if;
      update orders set service_table_id = p_table where id = v_order;
    end if;
    select org_id into v_org from orders where id = v_order;
    insert into offline_sales (uuid, org_id, order_id, vendor_id, client_at)
    values (p_uuid, v_org, v_order, auth.uid(), v_at);
  end if;

  -- Cobro en la misma operación: el saldo exacto de esta venta, en la caja de quien vende
  if p_pay_method is not null and not exists (select 1 from payments where offline_uuid = p_pay_uuid) then
    select o.customer_id, coalesce(sum(i.amount - installment_paid(i.id)), 0) into v_customer, v_balance
      from orders o left join installments i on i.order_id = o.id
     where o.id = v_order group by o.customer_id;
    if v_balance > 0 then
      perform register_payment(v_customer, 'pos_counter', p_pay_method, v_balance, p_shift, null, null, p_pay_uuid,
                               coalesce(v_at, now()), v_order);
    end if;
  end if;
  return v_order;
end $function$;

revoke all on function public.create_sale_idem(uuid, jsonb, text, numeric, uuid, timestamptz, text, uuid, payment_method, uuid, uuid, uuid) from public, anon;
grant execute on function public.create_sale_idem(uuid, jsonb, text, numeric, uuid, timestamptz, text, uuid, payment_method, uuid, uuid, uuid) to authenticated, service_role;
