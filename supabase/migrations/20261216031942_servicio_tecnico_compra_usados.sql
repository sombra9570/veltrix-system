-- Servicio técnico, fase 2, punto 4 (aprobado por el usuario, 15 dic): compra de equipos usados.
-- Solo el perfil 'devices'. Permiso nuevo, uno por acción: workshop.used_buy (por defecto solo gerente y supervisor).
--   * Vendedor = cliente de la empresa (se busca por su carnet; si no existe, se crea): used_seller.
--   * Verificación ATT (att.gob.bo/verificacion): con un IMEI es obligatoria; se anota el resultado, quién y cuándo.
--     Un IMEI "Reportado" no se compra (USED_ATT_REPORTED).
--   * Foto del carnet del vendedor (anverso obligatorio, reverso opcional) con su autorización, guardada en customer-files
--     bajo <org>/<cliente>/used-… (can_upload/access_customer_file permiten SOLO esos archivos a quien tiene workshop.used_buy).
--   * Prueba de funciones del equipo (misma regla que la orden: _tests_valid, que ahora usa también wo_set_tests).
--   * Precio pagado = costo del equipo; entra al inventario por IMEI (stock_units; si el equipo ya se vendió aquí, vuelve).
--   * Pago: efectivo sale de la caja abierta de quien compra (movimiento 'used_purchase'); QR/transferencia o tarjeta solo se anotan.
--   * units_list: muestra la compra del usado (vendedor, carnet, precio, ATT, fotos) y la venta solo si el equipo está vendido.

-- ---------- Una sola regla para la prueba de funciones ----------
create or replace function public._tests_valid(p_tests jsonb)
returns boolean language sql immutable set search_path = public as $$
  select jsonb_typeof(coalesce(p_tests, '{}'::jsonb)) = 'object'
     and not exists (select 1 from jsonb_each(coalesce(p_tests, '{}'::jsonb)) e where e.value not in ('"ok"', '"fail"', '"na"'));
$$;
revoke all on function public._tests_valid(jsonb) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION public.wo_set_tests(p_wo uuid, p_stage text, p_tests jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.tests');
  if w.status in ('delivered', 'cancelled') then raise exception 'WO_CLOSED'; end if;
  if p_stage not in ('before', 'after') then raise exception 'WO_BAD_STEP'; end if;
  if p_stage = 'after' and w.status not in ('in_progress', 'done') then raise exception 'WO_BAD_STEP'; end if;
  if not _tests_valid(p_tests) then raise exception 'WO_TESTS'; end if;
  update work_orders set tests = jsonb_set(coalesce(tests, '{}'::jsonb), array[p_stage], coalesce(p_tests, '{}'::jsonb)), updated_at = now()
   where id = w.id;
end $function$;

-- ---------- Compras de usados ----------
create table if not exists public.used_purchases (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id),
  company_id uuid not null references public.companies(id),
  branch_id uuid not null references public.branches(id),
  unit_id uuid not null references public.stock_units(id),
  product_id uuid not null references public.products(id),
  customer_id uuid not null references public.customers(id),
  seller_doc text not null,
  doc_front_path text not null,
  doc_back_path text,
  consent_at timestamptz not null default now(),
  att_result text check (att_result in ('clear', 'reported')),
  att_checked_by uuid references public.profiles(id),
  att_checked_at timestamptz,
  tests jsonb not null default '{}'::jsonb,
  notes text,
  price numeric(14,2) not null check (price > 0),
  pay_method public.payment_method not null,
  cash_movement_id uuid references public.cash_movements(id),
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now()
);
create index if not exists used_purchases_unit on public.used_purchases (unit_id, created_at desc);
create index if not exists used_purchases_branch on public.used_purchases (branch_id, created_at desc);
create index if not exists used_purchases_customer on public.used_purchases (customer_id);
alter table public.used_purchases enable row level security;
revoke all on public.used_purchases from anon, authenticated;
drop trigger if exists cuenta_solo_lectura on public.used_purchases;
create trigger cuenta_solo_lectura after insert or update or delete on public.used_purchases for each row execute function public.org_solo_lectura();
drop trigger if exists used_purchases_audit on public.used_purchases;
create trigger used_purchases_audit after insert or update or delete on public.used_purchases for each row execute function public.audit_row();

-- ---------- Permiso ----------
CREATE OR REPLACE FUNCTION public.workshop_perm_keys()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select array['workshop.create', 'workshop.assign', 'workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor',
    'workshop.price', 'workshop.remove_line', 'workshop.quote', 'workshop.progress', 'workshop.view_all', 'workshop.invoice',
    'workshop.deliver', 'workshop.deliver_unpaid', 'workshop.cancel', 'workshop.advance', 'workshop.parts_order',
    'workshop.warranty', 'workshop.appointments', 'workshop.reminders', 'workshop.reports',
    'workshop.parts_receive', 'workshop.packages', 'workshop.invoice_credit', 'workshop.pay_commission',
    'workshop.diag_fee', 'workshop.decline', 'workshop.tests', 'workshop.owner_change',
    'workshop.units_view', 'workshop.units_receive', 'workshop.units_setup', 'workshop.used_buy'];
$function$;

CREATE OR REPLACE FUNCTION public.workshop_offered_keys(p_role text)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
    when p_role in ('supervisor', 'manager') then workshop_perm_keys()
    when p_role = 'reception' then array_remove(array_remove(workshop_perm_keys(), 'workshop.advance'), 'workshop.pay_commission')
    when p_role = 'technician' then array['workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor', 'workshop.progress',
      'workshop.view_all', 'workshop.remove_line', 'workshop.parts_order', 'workshop.tests']
    when p_role = 'cashier' then array['workshop.invoice', 'workshop.deliver', 'workshop.deliver_unpaid', 'workshop.advance', 'workshop.invoice_credit',
      'workshop.units_view', 'workshop.used_buy']
    when p_role = 'storekeeper' then array['workshop.parts_order', 'workshop.parts_receive', 'workshop.units_view', 'workshop.units_receive']
    else '{}'::text[] end;
$function$;

-- ---------- Fotos del carnet del vendedor: solo los archivos used-… para quien compra usados ----------
create or replace function public._used_doc_access(p_name text)
returns boolean language sql stable security definer set search_path = public as $$
  select split_part(p_name, '/', 3) like 'used-%' and exists (
    select 1 from customers c join branches b on b.company_id = c.company_id and b.deleted_at is null
     where c.id::text = split_part(p_name, '/', 2) and c.org_id::text = split_part(p_name, '/', 1) and c.deleted_at is null
       and can_work_shop(b.id) and has_perm('workshop.used_buy', b.id));
$$;
revoke all on function public._used_doc_access(text) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION public.can_upload_customer_file(p_name text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
       ))
    or _used_doc_access(p_name);
$function$;

CREATE OR REPLACE FUNCTION public.can_access_customer_file(p_name text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
       ))
    or _used_doc_access(p_name);
$function$;

-- ---------- Vendedor: se busca por su carnet en la empresa; si no existe, se crea ----------
create or replace function public.used_seller(p_branch uuid, p_name text, p_tax_id text, p_phone text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare b branches%rowtype; v_doc text := upper(regexp_replace(trim(coalesce(p_tax_id, '')), '[\s.\-]', '', 'g')); v_id uuid;
begin
  b := _units_branch(p_branch, 'workshop.used_buy');
  if v_doc = '' then raise exception 'USED_SELLER'; end if;
  select id into v_id from customers
   where company_id = b.company_id and not is_walk_in and deleted_at is null
     and upper(regexp_replace(coalesce(tax_id, ''), '[\s.\-]', '', 'g')) = v_doc
   order by created_at limit 1;
  if v_id is null then
    if coalesce(trim(p_name), '') = '' then raise exception 'USED_SELLER'; end if;
    insert into customers (branch_id, name, tax_id, phone, created_by)
    values (b.id, trim(p_name), trim(p_tax_id), nullif(trim(coalesce(p_phone, '')), ''), auth.uid())
    returning id into v_id;
  else
    update customers set phone = coalesce(phone, nullif(trim(coalesce(p_phone, '')), '')) where id = v_id;
  end if;
  return jsonb_build_object('id', v_id, 'org', b.org_id, 'name', (select name from customers where id = v_id));
end $$;
revoke all on function public.used_seller(uuid, text, text, text) from public, anon;
grant execute on function public.used_seller(uuid, text, text, text) to authenticated;

-- ---------- Comprar el usado ----------
create or replace function public.used_purchase(p_branch uuid, p_seller uuid, p_product uuid, p_identifier text, p_att text,
  p_doc_front text, p_doc_back text, p_consent boolean, p_tests jsonb, p_notes text, p_price numeric, p_method public.payment_method)
returns uuid language plpgsql security definer set search_path = public as $$
declare b branches%rowtype; c customers%rowtype; pr products%rowtype; v text; u stock_units%rowtype; s register_shifts%rowtype;
  v_wh uuid; v_id uuid := gen_random_uuid(); v_mov uuid; v_cur char(3); v_imei boolean;
begin
  b := _units_branch(p_branch, 'workshop.used_buy');
  select * into c from customers where id = p_seller and company_id = b.company_id and not is_walk_in and deleted_at is null;
  if not found or coalesce(trim(c.tax_id), '') = '' then raise exception 'USED_SELLER'; end if;
  select * into pr from products where id = p_product and company_id = b.company_id and is_active and deleted_at is null;
  if not found then raise exception 'Producto no disponible'; end if;
  if not pr.serialized then raise exception 'UNITS_NOT_SERIAL'; end if;
  begin
    v := _wo_identifier(p_identifier, b.company_id, 'device');
  exception when raise_exception then
    if sqlerrm = 'WO_IMEI' then raise exception 'UNIT_IMEI:%', trim(p_identifier); end if;
    raise;
  end;
  if v is null then raise exception 'USED_IDENT'; end if;
  -- Verificación ATT: obligatoria para un IMEI; un equipo reportado no se compra
  v_imei := _imei_valid(v);
  if v_imei and coalesce(p_att, '') not in ('clear', 'reported') then raise exception 'USED_ATT'; end if;
  if p_att = 'reported' then raise exception 'USED_ATT_REPORTED'; end if;
  -- Foto del carnet del vendedor, con su autorización
  if not coalesce(p_consent, false) then raise exception 'USED_CONSENT'; end if;
  if coalesce(p_doc_front, '') = '' then raise exception 'USED_DOC'; end if;
  if exists (select 1 from unnest(array[p_doc_front, p_doc_back]) x
              where x is not null and (split_part(x, '/', 1) <> b.org_id::text or split_part(x, '/', 2) <> c.id::text or split_part(x, '/', 3) not like 'used-%')) then
    raise exception 'USED_DOC';
  end if;
  if not _tests_valid(p_tests) then raise exception 'WO_TESTS'; end if;
  if p_price is null or p_price <= 0 then raise exception 'USED_PRICE'; end if;
  if p_method is null then raise exception 'USED_METHOD'; end if;
  -- Efectivo: sale de la caja abierta de quien compra, en esta sucursal
  if p_method = 'cash' then
    s := my_open_shift();
    if s.id is null or s.branch_id <> b.id then raise exception 'USED_NO_SHIFT'; end if;
  end if;

  perform ensure_default_warehouse(b.id);
  v_wh := default_warehouse(b.id);
  -- El equipo: nuevo en el inventario, o uno que ya se vendió aquí y vuelve
  select * into u from stock_units where company_id = b.company_id and identifier = v for update;
  if found then
    if u.status <> 'sold' then raise exception 'UNIT_EXISTS:%', v; end if;
    update stock_units set status = 'in_stock', product_id = pr.id, branch_id = b.id, warehouse_id = v_wh, cost = round(p_price, 2),
           received_at = now(), received_by = auth.uid(), updated_at = now()
     where id = u.id;
  else
    insert into stock_units (org_id, company_id, branch_id, warehouse_id, product_id, identifier, cost, received_by)
    values (b.org_id, b.company_id, b.id, v_wh, pr.id, v, round(p_price, 2), auth.uid())
    returning * into u;
  end if;
  perform post_stock(b.id, v_wh, pr.id, 1, 'purchase', round(p_price, 2), 'used_purchases', v_id, 'Compra de usado');

  if p_method = 'cash' then
    select base_currency into v_cur from companies where id = b.company_id;
    insert into cash_movements (branch_id, type, amount, currency, shift_id, description, created_by)
    values (b.id, 'used_purchase', round(p_price, 2), v_cur, s.id, left(_unit_label(v) || ' · ' || pr.name || ' · ' || c.name, 300), auth.uid())
    returning id into v_mov;
  end if;

  insert into used_purchases (id, org_id, company_id, branch_id, unit_id, product_id, customer_id, seller_doc, doc_front_path, doc_back_path,
                              att_result, att_checked_by, att_checked_at, tests, notes, price, pay_method, cash_movement_id, created_by)
  values (v_id, b.org_id, b.company_id, b.id, u.id, pr.id, c.id, trim(c.tax_id), p_doc_front, nullif(p_doc_back, ''),
          case when v_imei then p_att end, case when v_imei then auth.uid() end, case when v_imei then now() end,
          coalesce(p_tests, '{}'::jsonb), nullif(left(trim(coalesce(p_notes, '')), 500), ''), round(p_price, 2), p_method, v_mov, auth.uid());
  return v_id;
end $$;
revoke all on function public.used_purchase(uuid, uuid, uuid, text, text, text, text, boolean, jsonb, text, numeric, public.payment_method) from public, anon;
grant execute on function public.used_purchase(uuid, uuid, uuid, text, text, text, text, boolean, jsonb, text, numeric, public.payment_method) to authenticated;

-- ---------- units_list: + compra del usado; la venta solo si el equipo está vendido ----------
CREATE OR REPLACE FUNCTION public.units_list(p_branch uuid, p_search text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare b branches%rowtype; v_wh uuid; q text := nullif(trim(coalesce(p_search, '')), ''); v_cost boolean; v_today date; v_used boolean;
begin
  b := _units_branch(p_branch, 'workshop.units_view');
  v_wh := default_warehouse(b.id);
  v_cost := is_branch_manager(b.id);
  v_used := has_perm('workshop.used_buy', b.id);
  v_today := branch_today(b.id);
  return jsonb_build_object(
    'products', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', p.id, 'name', p.name, 'price', p.unit_price, 'serialized', p.serialized, 'warranty_days', p.warranty_days,
        'stock', coalesce((select sum(qty) from stock_levels where product_id = p.id and warehouse_id = v_wh), 0))
        order by p.serialized desc, p.name), '[]'::jsonb)
      from products p where p.company_id = b.company_id and p.is_active and p.deleted_at is null and p.product_type = 'good'),
    'units', (select coalesce(jsonb_agg(x.j order by x.received_at desc), '[]'::jsonb) from (
      select u.received_at, jsonb_build_object(
          'id', u.id, 'identifier', u.identifier, 'imei', _imei_valid(u.identifier), 'status', u.status, 'product', p.name,
          'received_at', u.received_at, 'cost', case when v_cost or v_used then u.cost end,
          'sale', case when u.status = 'sold' then (select jsonb_build_object('at', s.sold_at, 'until', s.warranty_until,
                     'active', s.warranty_until is not null and s.warranty_until >= v_today,
                     'customer', (select case when c.is_walk_in then null else c.name end from orders o join customers c on c.id = o.customer_id where o.id = s.order_id),
                     'receipt_no', (select o.receipt_no from orders o where o.id = s.order_id))
                   from sale_units s where s.unit_id = u.id and s.returned_at is null order by s.sold_at desc limit 1) end,
          -- Comprado usado: a quién, su carnet, ATT (resultado, quién y cuándo) y las fotos del carnet (solo para quien compra usados)
          'used', (select jsonb_build_object('at', up.created_at, 'seller', c.name, 'doc', up.seller_doc,
                     'att', up.att_result, 'att_at', up.att_checked_at, 'att_by', (select full_name from profiles where id = up.att_checked_by),
                     'tests', up.tests, 'notes', up.notes,
                     'doc_front', case when v_used then up.doc_front_path end, 'doc_back', case when v_used then up.doc_back_path end)
                   from used_purchases up join customers c on c.id = up.customer_id
                  where up.unit_id = u.id
                  order by up.created_at desc limit 1)) j
        from stock_units u join products p on p.id = u.product_id
       where u.branch_id = b.id
         and (q is null or u.identifier ilike '%' || regexp_replace(upper(q), '[\s\-./]', '', 'g') || '%' or p.name ilike '%' || q || '%')
       order by u.received_at desc limit 200) x));
end $function$;
