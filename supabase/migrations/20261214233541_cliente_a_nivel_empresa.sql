-- Cliente a nivel empresa: la ficha del cliente es de la empresa, no de una sucursal.
-- La sucursal del cliente queda como la sucursal donde se dio de alta.
-- Quien vende, cobra en caja o atiende clientes en cualquier sucursal de la empresa (con el rol y los
-- permisos que ya tiene en su sucursal) encuentra y usa la misma ficha. Así ya funcionaban mesas y taller.
-- La cobranza en calle no cambia: cada ruta sigue con los clientes de su sucursal.
-- El cobro en caja queda en la sucursal del turno que lo recibe.

-- Ayudas: el usuario lee o atiende clientes en alguna sucursal de la empresa
create or replace function public.can_read_company_customers(p_company uuid)
returns boolean
language sql
stable security definer
set search_path to 'public'
as $function$
  select exists (select 1 from branches b where b.company_id = p_company and b.deleted_at is null and can_read_customers(b.id));
$function$;

revoke all on function public.can_read_company_customers(uuid) from public, anon;
grant execute on function public.can_read_company_customers(uuid) to authenticated, service_role;

create or replace function public.can_handle_company_customers(p_company uuid)
returns boolean
language sql
stable security definer
set search_path to 'public'
as $function$
  select exists (select 1 from branches b where b.company_id = p_company and b.deleted_at is null and can_handle_customers(b.id));
$function$;

revoke all on function public.can_handle_company_customers(uuid) from public, anon;
grant execute on function public.can_handle_company_customers(uuid) to authenticated, service_role;

-- Lectura de la ficha: además de lo de hoy, quien lee clientes en alguna sucursal de la empresa
alter policy customers_read on public.customers
  using (org_reader(org_id) or branch_reader(branch_id) or has_branch_role(branch_id, '{vendor,technician}'::app_role[])
         or can_work_shop(branch_id) or collector_sees_customer(id) or (is_walk_in and is_branch_member(branch_id))
         or (not is_walk_in and can_read_company_customers(company_id)));

-- Lista de clientes: los de la empresa de la sucursal desde donde se consulta
create or replace function public.customers_list(p_branch uuid, p_search text default null)
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $function$
declare q text := nullif(lower(trim(coalesce(p_search, ''))), ''); today date := branch_today(p_branch); v_company uuid;
begin
  if not can_read_customers(p_branch) then raise exception 'Sin permiso'; end if;
  select company_id into v_company from branches where id = p_branch;
  return (
    select coalesce(jsonb_agg(x order by x->>'name'), '[]'::jsonb) from (
      select jsonb_build_object('id', c.id, 'name', c.name, 'tax_id', c.tax_id, 'phone', c.phone,
               'credit_limit', c.credit_limit, 'credit_status', c.credit_status,
               'balance', coalesce(s.bal, 0), 'overdue', coalesce(s.ovd, 0),
               'has_doc', c.doc_photo_path is not null) as x
        from (select * from customers c0
               where c0.company_id = v_company and not c0.is_walk_in and c0.deleted_at is null
                 and (q is null or lower(c0.name) like '%' || q || '%' or lower(coalesce(c0.tax_id, '')) like '%' || q || '%' or coalesce(c0.phone, '') like '%' || q || '%')
               limit 300) c
        left join lateral (
          select sum(i.amount - coalesce(t.paid, 0)) filter (where o.approval_status in ('auto_approved','approved','pending_supervisor')) bal,
                 sum(i.amount - coalesce(t.paid, 0)) filter (where o.approval_status in ('auto_approved','approved') and i.due_date < today and i.amount - coalesce(t.paid, 0) > 0) ovd
            from orders o join installments i on i.order_id = o.id
            left join installment_totals t on t.installment_id = i.id
           where o.customer_id = c.id and o.status = 'confirmed' and o.approval_status in ('auto_approved','approved','pending_supervisor')) s on true) t);
end $function$;

-- Detalle de la ficha
create or replace function public.customer_detail(p_customer uuid)
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $function$
declare c customers%rowtype;
begin
  select * into c from customers where id = p_customer and deleted_at is null;
  if not found or not can_read_company_customers(c.company_id) then raise exception 'Sin permiso'; end if;
  return jsonb_build_object(
    'customer', jsonb_build_object(
      'id', c.id, 'org_id', c.org_id, 'branch_id', c.branch_id, 'name', c.name, 'tax_id', c.tax_id,
      'phone', c.phone, 'address', c.address, 'notes', c.notes,
      'credit_limit', c.credit_limit, 'credit_status', c.credit_status,
      'doc_photo_path', c.doc_photo_path, 'photo_path', c.photo_path, 'doc_consent_at', c.doc_consent_at,
      'balance', customer_open_balance(c.id), 'overdue', customer_overdue(c.id),
      'currency', (select base_currency from companies where id = c.company_id),
      'can_edit_credit', is_branch_manager(c.branch_id)),
    'credits', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'order_id', o.id, 'at', o.confirmed_at, 'total', o.total_amount, 'approval', o.approval_status,
               'installments', (select coalesce(jsonb_agg(jsonb_build_object(
                                   'number', i.number, 'due', i.due_date, 'amount', i.amount,
                                   'paid', installment_paid(i.id)) order by i.number), '[]'::jsonb)
                                  from installments i where i.order_id = o.id))
             order by o.confirmed_at desc), '[]'::jsonb)
        from orders o
       where o.customer_id = c.id and o.status = 'confirmed' and o.payment_condition = 'credit'),
    'payments', (
      select coalesce(jsonb_agg(jsonb_build_object('at', p.collected_at, 'amount', p.amount, 'method', p.method)
             order by p.collected_at desc), '[]'::jsonb)
        from (select * from payments where customer_id = c.id order by collected_at desc limit 50) p)
  );
end $function$;

-- Crear o editar la ficha: se edita desde cualquier sucursal de la empresa; el tope de crédito lo sigue
-- poniendo el encargado de la sucursal de alta
create or replace function public.save_customer(p_id uuid, p_branch uuid, p_name text, p_tax_id text default null, p_phone text default null, p_address text default null, p_credit_limit numeric default 0, p_notes text default null)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v_id uuid; v_org uuid; v_company uuid;
begin
  select org_id, company_id into v_org, v_company from branches where id = p_branch and deleted_at is null;
  if v_org is null then raise exception 'Sucursal inexistente'; end if;
  if not can_handle_customers(p_branch) then raise exception 'Sin permiso'; end if;
  if not has_perm(case when p_id is null then 'customers.create' else 'customers.edit' end, p_branch) then raise exception 'Tu usuario no tiene permiso para crear o editar clientes'; end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'Indique el nombre'; end if;
  if p_credit_limit is null or p_credit_limit < 0 then raise exception 'Límite inválido'; end if;

  if p_id is null then
    insert into customers (branch_id, name, tax_id, phone, address, credit_limit, notes, created_by)
    values (p_branch, trim(p_name), nullif(trim(coalesce(p_tax_id, '')), ''), nullif(trim(coalesce(p_phone, '')), ''),
            nullif(trim(coalesce(p_address, '')), ''), round(p_credit_limit, 2), nullif(trim(coalesce(p_notes, '')), ''), auth.uid())
    returning id into v_id;
  else
    update customers
       set name = trim(p_name), tax_id = nullif(trim(coalesce(p_tax_id, '')), ''),
           phone = nullif(trim(coalesce(p_phone, '')), ''), address = nullif(trim(coalesce(p_address, '')), ''),
           notes = nullif(trim(coalesce(p_notes, '')), ''),
           credit_limit = case when is_branch_manager(branch_id) then round(p_credit_limit, 2) else credit_limit end
     where id = p_id and company_id = v_company and not is_walk_in and deleted_at is null
    returning id into v_id;
    if v_id is null then raise exception 'Cliente inexistente'; end if;
  end if;
  return v_id;
end $function$;

-- Fotos y documento de la ficha
create or replace function public.set_customer_files(p_customer uuid, p_doc_path text, p_photo_path text, p_consent boolean)
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
declare c customers%rowtype;
begin
  select * into c from customers where id = p_customer and deleted_at is null;
  if not found or not can_handle_company_customers(c.company_id) then raise exception 'Sin permiso'; end if;
  if p_doc_path is not null then
    if not coalesce(p_consent, false) then raise exception 'Falta el consentimiento del cliente'; end if;
    if split_part(p_doc_path, '/', 2) <> c.id::text then raise exception 'Ruta inválida'; end if;
    update customers set doc_photo_path = p_doc_path, doc_consent_at = now() where id = c.id;
  end if;
  if p_photo_path is not null then
    if split_part(p_photo_path, '/', 2) <> c.id::text then raise exception 'Ruta inválida'; end if;
    update customers set photo_path = p_photo_path where id = c.id;
  end if;
end $function$;

create or replace function public.can_access_customer_file(p_name text)
returns boolean
language sql
stable security definer
set search_path to 'public'
as $function$
  select exists (
    select 1 from customers c
     where c.id::text = split_part(p_name, '/', 2)
       and c.org_id::text = split_part(p_name, '/', 1)
       and c.deleted_at is null
       and (
         exists (select 1 from branches b where b.company_id = c.company_id and b.deleted_at is null
                   and (is_branch_manager(b.id) or has_branch_role(b.id, '{supervisor,vendor}')) and has_perm('customers.view_docs', b.id))
         or exists (select 1 from collection_routes r where r.id = c.route_id and r.collector_id = auth.uid() and r.is_active and r.deleted_at is null
                      and has_perm('loans.customers', c.branch_id))
       ));
$function$;

create or replace function public.can_upload_customer_file(p_name text)
returns boolean
language sql
stable security definer
set search_path to 'public'
as $function$
  select exists (
    select 1 from customers c
     where c.id::text = split_part(p_name, '/', 2)
       and c.org_id::text = split_part(p_name, '/', 1)
       and c.deleted_at is null
       and (
         exists (select 1 from branches b where b.company_id = c.company_id and b.deleted_at is null
                   and (is_branch_manager(b.id) or has_branch_role(b.id, '{supervisor,vendor}')) and has_perm('customers.upload_docs', b.id))
         or exists (select 1 from collection_routes r where r.id = c.route_id and r.collector_id = auth.uid() and r.is_active and r.deleted_at is null
                      and has_perm('loans.customers', c.branch_id))
       ));
$function$;

-- Deudores para cobrar en caja: los de la empresa
create or replace function public.cashier_find_debtors(p_search text)
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $function$
declare v_branch uuid := (my_open_shift()).branch_id; q text := nullif(lower(trim(coalesce(p_search, ''))), ''); v_company uuid;
begin
  if v_branch is null then raise exception 'Necesita un turno de caja abierto'; end if;
  if q is null or length(q) < 2 then return '[]'::jsonb; end if;
  select company_id into v_company from branches where id = v_branch;
  return (
    select coalesce(jsonb_agg(x), '[]'::jsonb) from (
      select jsonb_build_object('id', c.id, 'name', c.name,
               'doc', case when c.tax_id is null then null else '•••' || right(c.tax_id, 3) end,
               'balance', customer_open_balance(c.id), 'overdue', customer_overdue(c.id)) as x
        from customers c
       where c.company_id = v_company and not c.is_walk_in and c.deleted_at is null
         and (lower(c.name) like '%' || q || '%' or lower(coalesce(c.tax_id, '')) = q)
         and customer_open_balance(c.id) > 0
       order by c.name limit 20) t);
end $function$;

-- Pedido de tienda: el mismo teléfono es la misma ficha en toda la empresa
create or replace function public.customer_by_phone(p_branch uuid, p_name text, p_phone text, p_address text default null)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v_key text := phone_key(p_phone); v_id uuid; v_company uuid;
        v_name text := nullif(left(trim(coalesce(p_name, '')), 120), '');
begin
  if v_key is null or length(v_key) < 7 then return walk_in_customer(p_branch); end if;
  select company_id into v_company from branches where id = p_branch;
  -- Un pedido a la vez por teléfono y empresa, para no crear dos fichas iguales
  perform pg_advisory_xact_lock(hashtextextended(v_company::text || ':' || v_key, 0));
  select id into v_id from customers
   where company_id = v_company and not is_walk_in and deleted_at is null and phone_key(phone) = v_key
   order by created_at limit 1;
  if v_id is null then
    insert into customers (branch_id, name, phone, address, created_by)
    values (p_branch, coalesce(v_name, trim(p_phone)), trim(p_phone), nullif(left(trim(coalesce(p_address, '')), 300), ''), auth.uid())
    returning id into v_id;
  end if;
  return v_id;
end $function$;

-- Venta en caja con cliente: el cliente puede ser de cualquier sucursal de la empresa
create or replace function public.create_sale(p_branch uuid, p_items jsonb, p_notes text, p_discount numeric default 0, p_at timestamptz default null, p_customer uuid default null, p_type order_type default 'counter')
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
  -- Cliente elegido en caja (de la empresa); sin cliente, Consumidor final
  if p_customer is not null then
    select id into v_customer from customers
     where id = p_customer and company_id = b.company_id and (not is_walk_in or branch_id = b.id) and deleted_at is null;
    if v_customer is null then raise exception 'Cliente inexistente'; end if;
  end if;
  -- Preventa o venta en el momento: según los permisos de quien vende
  perform check_sale_type(b.id, coalesce(p_type, 'counter'), v_customer);
  if v_customer is null then v_customer := walk_in_customer(b.id); end if;
  perform ensure_default_warehouse(b.id);
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, notes)
  values (b.id, v_customer, auth.uid(), 'cash', v_cur, coalesce(p_type, 'counter'),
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

-- Venta a crédito: el cliente puede ser de cualquier sucursal de la empresa
create or replace function public.create_credit_sale(p_branch uuid, p_customer uuid, p_items jsonb, p_count integer, p_every_days integer, p_first_due date, p_notes text default null, p_type order_type default 'counter')
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare b branches%rowtype; c customers%rowtype; v_cur char(3); v_order uuid; it jsonb; pr products%rowtype;
        v_qty numeric; v_status approval_status;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found then raise exception 'Sucursal inexistente'; end if;
  if not can_sell(b.id) or not can_handle_customers(b.id) then raise exception 'Sin permiso para vender a crédito'; end if;
  if not has_perm('sales.credit', b.id) then raise exception 'Tu usuario no tiene permiso para vender a crédito'; end if;
  if not org_uses_credit(b.org_id) then raise exception 'CREDIT_OFF'; end if;
  select * into c from customers where id = p_customer and company_id = b.company_id and deleted_at is null;
  if not found or c.is_walk_in then raise exception 'Elija un cliente registrado'; end if;
  -- Preventa o venta en el momento: según los permisos de quien vende
  perform check_sale_type(b.id, coalesce(p_type, 'counter'), c.id);
  if p_count is null or p_count < 1 or p_count > 120 then raise exception 'Número de cuotas inválido'; end if;
  if p_every_days is null or p_every_days < 1 or p_every_days > 92 then raise exception 'Frecuencia inválida'; end if;
  if p_first_due is null or p_first_due < branch_today(b.id) then raise exception 'Fecha de primera cuota inválida'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'El pedido no tiene ítems';
  end if;

  select base_currency into v_cur from companies where id = b.company_id;
  perform ensure_default_warehouse(b.id);

  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, notes)
  values (b.id, c.id, auth.uid(), 'credit', v_cur, coalesce(p_type, 'counter'), nullif(trim(coalesce(p_notes, '')), ''))
  returning id into v_order;

  for it in select * from jsonb_array_elements(p_items) loop
    v_qty := (it->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 or v_qty > 100000 then raise exception 'Cantidad inválida'; end if;
    select * into pr from products
     where id = (it->>'product_id')::uuid and company_id = b.company_id and is_active and is_sellable and deleted_at is null;
    if not found then raise exception 'Producto no disponible'; end if;
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate)
    values (b.org_id, v_order, pr.id, pr.name, v_qty, pr.unit_price, pr.tax_rate);
  end loop;

  perform generate_installments(v_order, p_count, p_every_days, p_first_due, false);
  update orders set status = 'confirmed' where id = v_order;
  select approval_status into v_status from orders where id = v_order;
  return jsonb_build_object('order_id', v_order, 'approval', v_status);
end $function$;

-- Cobro: en caja, el turno puede ser de cualquier sucursal de la empresa del cliente y el cobro queda en
-- la sucursal del turno; en la calle no cambia (la ruta del cobrador, de la sucursal del cliente)
create or replace function public.register_payment(p_customer uuid, p_origin payment_origin, p_method payment_method, p_amount numeric, p_shift uuid default null, p_route uuid default null, p_installment_ids uuid[] default null, p_offline_uuid uuid default null, p_collected_at timestamptz default now(), p_order uuid default null, p_kind text default null)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_id uuid; c customers%rowtype; v_currency char(3); v_custody custody_status;
  v_left numeric := p_amount; v_take numeric; v_bal numeric; v_r record; v_branch uuid;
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
    select s.branch_id into v_branch
      from register_shifts s join branches sb on sb.id = s.branch_id
     where s.id = p_shift and s.cashier_id = auth.uid() and s.status = 'open' and sb.company_id = c.company_id
       for share of s;
    if v_branch is null then
      raise exception 'Necesita un turno de caja abierto propio en esta sucursal';
    end if;
    p_route := null;
  else
    if not exists (select 1 from collection_routes r where r.id = p_route and r.collector_id = auth.uid()
                     and r.is_active and r.branch_id = c.branch_id) then
      raise exception 'Esta ruta no está asignada a usted';
    end if;
    v_branch := c.branch_id;
    p_shift := null;
  end if;

  v_custody := case when p_method <> 'cash' then 'direct_to_account'
                    when p_origin = 'field_route' then 'in_collector_hands'
                    else 'in_register' end;
  select base_currency into v_currency from companies where id = c.company_id;

  insert into payments (branch_id, customer_id, origin_type, shift_id, route_id, collected_by,
                        method, amount, currency, custody_status, offline_uuid, collected_at, kind)
  values (v_branch, c.id, p_origin, p_shift, p_route, auth.uid(),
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
end $function$;
