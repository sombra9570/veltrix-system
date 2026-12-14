-- Pedidos de la tienda virtual en la ficha del cliente: al aceptar un pedido se usa la ficha de la sucursal
-- con el mismo teléfono, o se crea una con el nombre, teléfono y dirección del pedido. Sin teléfono, Consumidor final.

-- Clave de un teléfono para compararlo: solo dígitos y los últimos 8 (iguala números con y sin código de país)
create or replace function public.phone_key(p_phone text)
returns text
language sql
immutable
set search_path to 'public'
as $function$
  select case when length(d) >= 8 then right(d, 8) when length(d) > 0 then d end
    from (select regexp_replace(coalesce(p_phone, ''), '\D', '', 'g') d) x
$function$;

revoke all on function public.phone_key(text) from public, anon;
grant execute on function public.phone_key(text) to authenticated, service_role;

-- Ficha del cliente por teléfono en una sucursal: la existente o una nueva
create or replace function public.customer_by_phone(p_branch uuid, p_name text, p_phone text, p_address text default null)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v_key text := phone_key(p_phone); v_id uuid; v_name text := nullif(left(trim(coalesce(p_name, '')), 120), '');
begin
  if v_key is null or length(v_key) < 7 then return walk_in_customer(p_branch); end if;
  -- Un pedido a la vez por teléfono y sucursal, para no crear dos fichas iguales
  perform pg_advisory_xact_lock(hashtextextended(p_branch::text || ':' || v_key, 0));
  select id into v_id from customers
   where branch_id = p_branch and not is_walk_in and deleted_at is null and phone_key(phone) = v_key
   order by created_at limit 1;
  if v_id is null then
    insert into customers (branch_id, name, phone, address, created_by)
    values (p_branch, coalesce(v_name, trim(p_phone)), trim(p_phone), nullif(left(trim(coalesce(p_address, '')), 300), ''), auth.uid())
    returning id into v_id;
  end if;
  return v_id;
end $function$;

revoke all on function public.customer_by_phone(uuid, text, text, text) from public, anon, authenticated;
grant execute on function public.customer_by_phone(uuid, text, text, text) to service_role;

create or replace function public.store_order_resolve(p_request uuid, p_accept boolean, p_reason text default null::text)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare r delivery_requests%rowtype; v_order uuid; v_org uuid; v_comp uuid; v_cur char(3); it jsonb; pr products%rowtype;
        v_fee_prod uuid; v_notes text;
begin
  select * into r from delivery_requests where id = p_request for update;
  if not found then raise exception 'REQUEST_NOT_FOUND'; end if;
  if not store_perm('store.orders', (select company_id from branches where id = r.branch_id)) then raise exception 'PERM_DENIED'; end if;
  if r.status <> 'pending' then raise exception 'REQUEST_NOT_PENDING'; end if;
  if not p_accept then
    update delivery_requests set status = 'rejected', reject_reason = nullif(left(trim(coalesce(p_reason, '')), 200), ''),
           resolved_by = auth.uid(), resolved_at = now() where id = r.id;
    return null;
  end if;
  select b.org_id, b.company_id into v_org, v_comp from branches b where b.id = r.branch_id;
  select base_currency into v_cur from companies where id = v_comp;
  perform ensure_default_warehouse(r.branch_id);
  v_notes := concat_ws(' · ', case when r.kind = 'pickup' then 'Recojo: ' else 'Delivery: ' end || r.customer_name, 'Tel ' || r.phone, r.zone_name,
                       case when r.reference is not null then 'Ref: ' || r.reference end,
                       case when r.lat is not null then 'https://maps.google.com/?q=' || r.lat || ',' || r.lng end, r.notes);
  -- El pedido queda en la ficha del cliente (por su teléfono)
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, delivery_address, notes)
  values (r.branch_id, customer_by_phone(r.branch_id, r.customer_name, r.phone, case when r.kind = 'pickup' then null else r.address end),
          auth.uid(), 'cash', v_cur, (case when r.kind = 'pickup' then 'counter' else 'delivery' end)::order_type, case when r.kind = 'pickup' then null else r.address end, v_notes)
  returning id into v_order;
  for it in select * from jsonb_array_elements(r.items) loop
    select * into pr from products where id = (it->>'product_id')::uuid and company_id = v_comp and is_active and is_sellable and deleted_at is null;
    if not found then raise exception 'PRODUCT_UNAVAILABLE'; end if;
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate, notes)
    values (v_org, v_order, pr.id, pr.name, (it->>'qty')::numeric, pr.unit_price, pr.tax_rate, nullif(it->>'notes', ''));
  end loop;
  if r.fee > 0 then
    select id into v_fee_prod from products where company_id = v_comp and sku = 'ENVIO-DELIVERY' and deleted_at is null;
    if v_fee_prod is null then
      insert into products (org_id, company_id, sku, name, unit_price, currency, product_type, is_sellable, in_store)
      values (v_org, v_comp, 'ENVIO-DELIVERY', 'Envío (delivery)', 0, v_cur, 'service', false, false) returning id into v_fee_prod;
    end if;
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate)
    values (v_org, v_order, v_fee_prod, 'Envío (delivery)', 1, r.fee, 0);
  end if;
  update orders set status = 'confirmed' where id = v_order;
  update delivery_requests set status = 'accepted', order_id = v_order, resolved_by = auth.uid(), resolved_at = now() where id = r.id;
  return v_order;
end $function$;
