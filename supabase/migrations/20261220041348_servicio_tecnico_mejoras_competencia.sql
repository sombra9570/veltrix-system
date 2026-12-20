-- Servicio técnico: mejoras tras comparar con RepairDesk, RepairShopr y CellSmart (aprobado por el usuario el 20 dic: "todo").
-- Solo el perfil 'devices'.
--   1) Cada equipo: segundo IMEI (celulares con dos chips), estado (nuevo, reacondicionado, usado A/B/C) y color.
--      Un IMEI (primero o segundo) es un solo equipo en la empresa. Una sola regla para que un equipo entre al inventario:
--      _unit_stock_in (la usan el ingreso, la compra de usados y el abandono).
--   2) Compra de usados: foto del vendedor (además de su carnet), segundo IMEI, estado y color.
--   3) Equipos no retirados:
--      - La regla de retiro sale en la orden desde la recepción (pickup_days, storage_fee en _wo_repair_json).
--      - Aviso final: el primer aviso con el plazo vencido queda como aviso final (unclaimed_final_at).
--      - Almacenaje opcional por empresa (monto por día desde el día siguiente al plazo): al facturar se agrega a la orden;
--        si ya estaba facturada, se cobra aparte (wo_storage_bill) y sin pagarlo no se entrega. Se puede perdonar con permiso.
--      - Abandono (wo_abandon, permiso propio): con el plazo vencido, el aviso final hecho y los días de gracia cumplidos.
--        Destino: al inventario como usado, para repuestos o reciclaje. Solo órdenes sin facturar y sin adelantos.
-- Permisos nuevos, uno por acción: workshop.abandon, workshop.storage_waive (por defecto solo gerente y supervisor).

-- ---------- 1) Equipos: segundo IMEI, estado y color ----------
alter table public.stock_units
  add column if not exists identifier2 text,
  add column if not exists condition text not null default 'new',
  add column if not exists color text;
alter table public.stock_units drop constraint if exists stock_units_condition_check;
alter table public.stock_units add constraint stock_units_condition_check check (condition in ('new', 'refurbished', 'used_a', 'used_b', 'used_c'));
create unique index if not exists stock_units_identifier2 on public.stock_units (company_id, identifier2) where identifier2 is not null;

-- Estado válido de un equipo
create or replace function public._unit_condition(p text)
returns text language plpgsql immutable set search_path = public as $$
begin
  if coalesce(p, '') not in ('new', 'refurbished', 'used_a', 'used_b', 'used_c') then raise exception 'UNIT_CONDITION'; end if;
  return p;
end $$;
revoke all on function public._unit_condition(text) from public, anon, authenticated;

-- El equipo que tiene este IMEI (primero o segundo) en la empresa
create or replace function public._unit_by_ident(p_company uuid, p_ident text)
returns public.stock_units language sql stable security definer set search_path = public as $$
  select * from stock_units where company_id = p_company and (identifier = p_ident or identifier2 = p_ident) limit 1;
$$;
revoke all on function public._unit_by_ident(uuid, text) from public, anon, authenticated;

-- Una sola regla para que un equipo entre al inventario: nuevo, o uno que ya salió (vendido) y vuelve.
-- Valida los dos IMEI, que no sean de otro equipo, y mueve el stock (la regla _units_match lo exige).
create or replace function public._unit_stock_in(b public.branches, p_product uuid, p_ident text, p_ident2 text, p_cost numeric,
  p_condition text, p_color text, p_ref_table text, p_ref uuid, p_note text)
returns public.stock_units language plpgsql security definer set search_path = public as $$
declare pr products%rowtype; v text; v2 text; u stock_units%rowtype; o stock_units%rowtype; v_wh uuid; v_cond text := _unit_condition(p_condition);
begin
  select * into pr from products where id = p_product and company_id = b.company_id and is_active and deleted_at is null;
  if not found then raise exception 'Producto no disponible'; end if;
  if not pr.serialized then raise exception 'UNITS_NOT_SERIAL'; end if;
  if p_cost is null or p_cost < 0 then raise exception 'Costo inválido'; end if;
  begin
    v := _wo_identifier(p_ident, b.company_id, 'device');
  exception when raise_exception then
    if sqlerrm = 'WO_IMEI' then raise exception 'UNIT_IMEI:%', trim(p_ident); end if;
    raise;
  end;
  begin
    v2 := _wo_identifier(p_ident2, b.company_id, 'device');
  exception when raise_exception then
    if sqlerrm = 'WO_IMEI' then raise exception 'UNIT_IMEI:%', trim(p_ident2); end if;
    raise;
  end;
  if v is null then raise exception 'USED_IDENT'; end if;
  if v2 = v then v2 := null; end if;
  select * into u from stock_units where company_id = b.company_id and (identifier = v or identifier2 = v) for update;
  -- El segundo IMEI no puede ser de otro equipo
  if v2 is not null then
    select * into o from stock_units where company_id = b.company_id and (identifier = v2 or identifier2 = v2) and id is distinct from u.id;
    if found then raise exception 'UNIT_EXISTS:%', v2; end if;
  end if;
  perform ensure_default_warehouse(b.id);
  v_wh := default_warehouse(b.id);
  if u.id is not null then
    if u.status <> 'sold' then raise exception 'UNIT_EXISTS:%', v; end if;
    update stock_units set status = 'in_stock', product_id = pr.id, branch_id = b.id, warehouse_id = v_wh, cost = round(p_cost, 2),
           identifier2 = coalesce(v2, identifier2), condition = v_cond, color = coalesce(nullif(trim(coalesce(p_color, '')), ''), color),
           received_at = now(), received_by = auth.uid(), updated_at = now()
     where id = u.id returning * into u;
  else
    insert into stock_units (org_id, company_id, branch_id, warehouse_id, product_id, identifier, identifier2, condition, color, cost, received_by)
    values (b.org_id, b.company_id, b.id, v_wh, pr.id, v, v2, v_cond, nullif(left(trim(coalesce(p_color, '')), 40), ''), round(p_cost, 2), auth.uid())
    returning * into u;
  end if;
  perform post_stock(b.id, v_wh, pr.id, 1, 'purchase', round(p_cost, 2), p_ref_table, p_ref, p_note);
  return u;
end $$;
revoke all on function public._unit_stock_in(public.branches, uuid, text, text, numeric, text, text, text, uuid, text) from public, anon, authenticated;

-- IMEI o serie (y el segundo IMEI), como se escribe en la venta y el recibo
create or replace function public._unit_text(u public.stock_units)
returns text language sql immutable set search_path = public as $$
  select _unit_label(u.identifier) || coalesce(' / ' || u.identifier2, '');
$$;
revoke all on function public._unit_text(public.stock_units) from public, anon, authenticated;

-- Ingreso de equipos: cada línea "IMEI" o "IMEI / IMEI2"; estado y color para el lote
drop function if exists public.units_receive(uuid, uuid, text[], numeric);
create or replace function public.units_receive(p_branch uuid, p_product uuid, p_identifiers text[], p_cost numeric, p_condition text, p_color text)
returns integer language plpgsql security definer set search_path = public as $$
declare b branches%rowtype; pr products%rowtype; x text; y text; parts text[]; v_seen text[] := '{}'; v text; n integer := 0;
begin
  b := _units_branch(p_branch, 'workshop.units_receive');
  select * into pr from products where id = p_product and company_id = b.company_id and is_active and deleted_at is null;
  if not found then raise exception 'Producto no disponible'; end if;
  if coalesce(cardinality(p_identifiers), 0) = 0 or cardinality(p_identifiers) > 100 then raise exception 'UNITS_COUNT'; end if;
  foreach x in array p_identifiers loop
    continue when coalesce(trim(x), '') = '';
    parts := regexp_split_to_array(trim(x), '\s*[/|]\s*');
    -- Repetido en la misma lista (primero o segundo IMEI)
    foreach y in array parts loop
      v := upper(regexp_replace(regexp_replace(y, '\s+', '', 'g'), '[-.]', '', 'g'));
      if v <> '' and v = any(v_seen) then raise exception 'UNIT_DUP:%', v; end if;
      v_seen := v_seen || v;
    end loop;
    perform _unit_stock_in(b, pr.id, parts[1], parts[2], coalesce(p_cost, pr.cost, 0), coalesce(p_condition, 'new'), p_color,
                           'stock_units', null, 'Ingreso por IMEI');
    n := n + 1;
  end loop;
  if n = 0 then raise exception 'UNITS_COUNT'; end if;
  return n;
end $$;
revoke all on function public.units_receive(uuid, uuid, text[], numeric, text, text) from public, anon;
grant execute on function public.units_receive(uuid, uuid, text[], numeric, text, text) to authenticated;

-- Venta: el renglón lleva los dos IMEI
CREATE OR REPLACE FUNCTION public._units_sell(p_item uuid, p_units jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare it order_items%rowtype; o orders%rowtype; pr products%rowtype; v_ids uuid[]; v_wh uuid; v_n integer; v_label text; v_until date;
begin
  select * into it from order_items where id = p_item;
  select * into pr from products where id = it.product_id;
  if not coalesce(pr.serialized, false) then
    if jsonb_typeof(p_units) = 'array' and jsonb_array_length(p_units) > 0 then raise exception 'UNITS_NOT_SERIAL'; end if;
    return;
  end if;
  if jsonb_typeof(p_units) is distinct from 'array' then raise exception 'SALE_UNITS:%', pr.name; end if;
  select array_agg(distinct x::uuid) into v_ids from jsonb_array_elements_text(p_units) x;
  if coalesce(cardinality(v_ids), 0) <> it.qty then raise exception 'SALE_UNITS:%', pr.name; end if;
  select * into o from orders where id = it.order_id;
  v_wh := coalesce(o.warehouse_id, default_warehouse(o.branch_id));
  perform 1 from stock_units where id = any(v_ids) order by id for update;
  select count(*), string_agg(_unit_text(u), ', ' order by u.identifier) into v_n, v_label
    from stock_units u where u.id = any(v_ids) and u.product_id = pr.id and u.warehouse_id = v_wh and u.status = 'in_stock';
  if v_n <> cardinality(v_ids) then raise exception 'UNIT_NOT_AVAILABLE'; end if;
  v_until := case when pr.warranty_days > 0 then branch_today(o.branch_id) + pr.warranty_days end;
  update stock_units set status = 'sold', updated_at = now() where id = any(v_ids);
  insert into sale_units (org_id, unit_id, order_id, order_item_id, warranty_until)
  select o.org_id, u, o.id, it.id, v_until from unnest(v_ids) u;
  update order_items set description = left(description || ' · ' || v_label, 1000) where id = it.id;
end $function$;

-- Punto de venta: igual que antes; cada equipo trae su segundo IMEI, estado y color
CREATE OR REPLACE FUNCTION public.pos_catalog(p_branch uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_company uuid; v_wh uuid; v_whole boolean; v_today date;
begin
  if not can_sell(p_branch) then raise exception 'Sin permiso para vender en esta sucursal'; end if;
  select company_id into v_company from branches where id = p_branch;
  v_wh := default_warehouse(p_branch);
  -- El precio por mayor solo lo recibe quien puede venderlo
  v_whole := has_perm('sales.wholesale_price', p_branch);
  -- Con vencimientos: el stock que se ofrece no cuenta los lotes vencidos ni retirados
  if (select c.inv_lots from companies c where c.id = v_company) then v_today := branch_today(p_branch); end if;
  return (
    select coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'sku', p.sku, 'name', p.name, 'price', p.unit_price, 'type', p.product_type,
             'unit', p.unit, 'sold_out', p.sold_out or coalesce(portions_left(p.id, p_branch), 1) <= 0, 'left', portions_left(p.id, p_branch), 'mods', product_mods_json(p.id), 'station', p.kitchen_station, 'category', p.category_id, 'photo', p.photo_path,
             'stock', case when p.track_stock
                           then coalesce((select qty from stock_levels where warehouse_id = v_wh and product_id = p.id), 0) - _lots_unsellable(v_wh, p.id, v_today)
                      end,
             'units', case when p.serialized then
                        (select coalesce(jsonb_agg(jsonb_build_object('id', u.id, 'identifier', u.identifier, 'identifier2', u.identifier2,
                                  'condition', u.condition, 'color', u.color) order by u.received_at), '[]'::jsonb)
                           from stock_units u where u.warehouse_id = v_wh and u.product_id = p.id and u.status = 'in_stock')
                      end,
             'warranty_days', case when p.serialized then p.warranty_days end,
             'barcode', p.barcode, 'fractional', p.fractional,
             'wholesale', case when v_whole then p.wholesale_price end,
             'ingredient', p.active_ingredient, 'lab', p.laboratory, 'rx', p.rx_required, 'controlled', p.controlled,
             'pack', case when p.pack_units is not null and p.pack_price is not null then jsonb_build_object('units', p.pack_units, 'price', p.pack_price) end)
           order by p.name), '[]'::jsonb)
      from products p
     where p.company_id = v_company and p.is_active and p.is_sellable and p.deleted_at is null
       and p.product_type in ('good', 'service', 'combo'));
end $function$;

-- ---------- 2) Compra de usados: foto del vendedor, segundo IMEI, estado y color ----------
alter table public.used_purchases add column if not exists seller_photo_path text;

drop function if exists public.used_purchase(uuid, uuid, uuid, text, text, text, text, boolean, jsonb, text, numeric, public.payment_method);
create or replace function public.used_purchase(p_branch uuid, p_seller uuid, p_product uuid, p_identifier text, p_identifier2 text,
  p_condition text, p_color text, p_att text, p_doc_front text, p_doc_back text, p_seller_photo text, p_consent boolean,
  p_tests jsonb, p_notes text, p_price numeric, p_method public.payment_method)
returns uuid language plpgsql security definer set search_path = public as $$
declare b branches%rowtype; c customers%rowtype; v text; u stock_units%rowtype; s register_shifts%rowtype;
  v_id uuid := gen_random_uuid(); v_mov uuid; v_cur char(3); v_imei boolean; v_cond text;
begin
  b := _units_branch(p_branch, 'workshop.used_buy');
  select * into c from customers where id = p_seller and company_id = b.company_id and not is_walk_in and deleted_at is null;
  if not found or coalesce(trim(c.tax_id), '') = '' then raise exception 'USED_SELLER'; end if;
  -- Un usado nunca entra como nuevo
  v_cond := _unit_condition(p_condition);
  if v_cond = 'new' then raise exception 'UNIT_CONDITION'; end if;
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
  -- Carnet del vendedor (y su foto, si se tomó), con su autorización: solo archivos used-… de ese vendedor
  if not coalesce(p_consent, false) then raise exception 'USED_CONSENT'; end if;
  if coalesce(p_doc_front, '') = '' then raise exception 'USED_DOC'; end if;
  if exists (select 1 from unnest(array[p_doc_front, p_doc_back, p_seller_photo]) x
              where x is not null and (split_part(x, '/', 1) <> b.org_id::text or split_part(x, '/', 2) <> c.id::text or split_part(x, '/', 3) not like 'used-%')) then
    raise exception 'USED_DOC';
  end if;
  if not _tests_valid(p_tests) then raise exception 'WO_TESTS'; end if;
  if p_price is null or p_price <= 0 then raise exception 'USED_PRICE'; end if;
  if p_method is null then raise exception 'USED_METHOD'; end if;
  if p_method = 'cash' then
    s := my_open_shift();
    if s.id is null or s.branch_id <> b.id then raise exception 'USED_NO_SHIFT'; end if;
  end if;

  u := _unit_stock_in(b, p_product, v, p_identifier2, p_price, v_cond, p_color, 'used_purchases', v_id, 'Compra de usado');

  if p_method = 'cash' then
    select base_currency into v_cur from companies where id = b.company_id;
    insert into cash_movements (branch_id, type, amount, currency, shift_id, description, created_by)
    values (b.id, 'used_purchase', round(p_price, 2), v_cur, s.id,
            left(_unit_text(u) || ' · ' || (select name from products where id = u.product_id) || ' · ' || c.name, 300), auth.uid())
    returning id into v_mov;
  end if;

  insert into used_purchases (id, org_id, company_id, branch_id, unit_id, product_id, customer_id, seller_doc, doc_front_path, doc_back_path,
                              seller_photo_path, att_result, att_checked_by, att_checked_at, tests, notes, price, pay_method, cash_movement_id, created_by)
  values (v_id, b.org_id, b.company_id, b.id, u.id, u.product_id, c.id, trim(c.tax_id), p_doc_front, nullif(p_doc_back, ''),
          nullif(p_seller_photo, ''), case when v_imei then p_att end, case when v_imei then auth.uid() end, case when v_imei then now() end,
          coalesce(p_tests, '{}'::jsonb), nullif(left(trim(coalesce(p_notes, '')), 500), ''), round(p_price, 2), p_method, v_mov, auth.uid());
  return v_id;
end $$;
revoke all on function public.used_purchase(uuid, uuid, uuid, text, text, text, text, text, text, text, text, boolean, jsonb, text, numeric, public.payment_method) from public, anon;
grant execute on function public.used_purchase(uuid, uuid, uuid, text, text, text, text, text, text, text, text, boolean, jsonb, text, numeric, public.payment_method) to authenticated;

-- ---------- 3) No retirados: aviso final, almacenaje y abandono ----------
alter table public.companies
  add column if not exists unclaimed_final_days smallint,
  add column if not exists unclaimed_storage_fee numeric(14,2);
alter table public.companies drop constraint if exists companies_unclaimed_final_days_check;
alter table public.companies add constraint companies_unclaimed_final_days_check check (unclaimed_final_days between 1 and 60);
alter table public.companies drop constraint if exists companies_unclaimed_storage_fee_check;
alter table public.companies add constraint companies_unclaimed_storage_fee_check check (unclaimed_storage_fee > 0);

alter table public.work_orders
  add column if not exists unclaimed_final_at timestamptz,
  add column if not exists storage_charged numeric(14,2) not null default 0,
  add column if not exists storage_order_id uuid references public.orders(id),
  add column if not exists storage_waived_at timestamptz,
  add column if not exists storage_waived_by uuid references public.profiles(id),
  add column if not exists abandoned_at timestamptz,
  add column if not exists abandoned_by uuid references public.profiles(id),
  add column if not exists abandon_destination text,
  add column if not exists abandon_unit_id uuid references public.stock_units(id);
alter table public.work_orders drop constraint if exists work_orders_abandon_destination_check;
alter table public.work_orders add constraint work_orders_abandon_destination_check check (abandon_destination in ('stock', 'parts', 'recycle'));

-- Almacenaje: días desde el día siguiente al plazo × monto de la empresa, menos lo ya cobrado; perdonado = 0
create or replace function public._wo_storage(w public.work_orders)
returns jsonb language sql stable security definer set search_path = public as $$
  select case when c.unclaimed_storage_fee is null or u.until is null or w.storage_waived_at is not null then null
              else jsonb_build_object('days', greatest(branch_today(w.branch_id) - u.until, 0), 'fee', c.unclaimed_storage_fee,
                     'due', greatest(round(greatest(branch_today(w.branch_id) - u.until, 0) * c.unclaimed_storage_fee, 2) - w.storage_charged, 0)) end
    from branches b join companies c on c.id = b.company_id cross join (select _wo_pickup_until(w) as until) u
   where b.id = w.branch_id;
$$;
revoke all on function public._wo_storage(public.work_orders) from public, anon, authenticated;

create or replace function public._wo_storage_due(w public.work_orders)
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce((_wo_storage(w)->>'due')::numeric, 0);
$$;
revoke all on function public._wo_storage_due(public.work_orders) from public, anon, authenticated;

-- Lo propio del servicio técnico en la orden: + regla de retiro (días y almacenaje) desde la recepción y lo que se debe de almacenaje
create or replace function public._wo_repair_json(w public.work_orders)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('fee', w.diagnostic_fee, 'tests', w.tests, 'declined', w.declined_at is not null,
           'pickup_until', _wo_pickup_until(w),
           'pickup_days', case when _workshop_profile(c.id) = 'devices' then c.unclaimed_limit_days end,
           'storage_fee', case when _workshop_profile(c.id) = 'devices' and c.unclaimed_limit_days is not null then c.unclaimed_storage_fee end,
           'storage', _wo_storage(w),
           'storage_order', case when w.storage_order_id is not null then (
               select jsonb_build_object('total', o.total_amount,
                        'due', greatest(o.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0), 0))
                 from orders o where o.id = w.storage_order_id) end,
           'abandoned', case when w.abandoned_at is not null then jsonb_build_object('at', w.abandoned_at, 'destination', w.abandon_destination,
               'by', (select full_name from profiles where id = w.abandoned_by)) end)
    from branches b join companies c on c.id = b.company_id where b.id = w.branch_id;
$$;
revoke all on function public._wo_repair_json(public.work_orders) from public, anon, authenticated;

-- Renglón de almacenaje en la orden sin facturar (no es un trabajo: no pasa por las reglas de líneas)
create or replace function public._wo_storage_line(w public.work_orders)
returns void language plpgsql security definer set search_path = public as $$
declare v_due numeric := _wo_storage_due(w); s jsonb := _wo_storage(w);
begin
  if v_due <= 0 then return; end if;
  insert into order_items (org_id, order_id, description, qty, unit_price, tax_rate, item_kind)
  values (w.org_id, w.order_id, 'Almacenaje · ' || (s->>'days') || ' días', 1, v_due, 0, 'service');
  update work_orders set storage_charged = storage_charged + v_due, updated_at = now() where id = w.id;
end $$;
revoke all on function public._wo_storage_line(public.work_orders) from public, anon, authenticated;

-- Facturar: igual que antes; si corre almacenaje, se agrega a la orden
CREATE OR REPLACE FUNCTION public.wo_invoice(p_wo uuid, p_credit_days integer DEFAULT NULL::integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare w work_orders%rowtype; o orders%rowtype; a record; i record; v_left numeric; v_take numeric;
begin
  w := _wo_for(p_wo, 'workshop.invoice');
  if w.status <> 'done' then raise exception 'WO_NOT_DONE'; end if;
  if not exists (select 1 from order_items where order_id = w.order_id) then raise exception 'WO_NO_LINES'; end if;
  perform _wo_check_advance(w.id);
  select * into o from orders where id = w.order_id for update;
  if o.status <> 'draft' then raise exception 'La orden ya fue facturada'; end if;
  -- Servicio técnico: el almacenaje que corre desde el día siguiente al plazo de retiro va en la misma orden
  perform _wo_storage_line(w);
  if p_credit_days is not null then
    -- A crédito: cliente con cuenta (no consumidor final), empresa con ventas a crédito y permiso propio.
    -- Si pasa su límite, queda para aprobación del supervisor (order_lifecycle).
    if not has_perm('workshop.invoice_credit', w.branch_id) then raise exception 'PERM_DENIED'; end if;
    if not org_uses_credit(w.org_id) then raise exception 'CREDIT_OFF'; end if;
    if p_credit_days < 1 or p_credit_days > 120 then raise exception 'Frecuencia inválida'; end if;
    if (select is_walk_in from customers where id = o.customer_id) then raise exception 'Consumidor final no puede comprar a crédito'; end if;
    update orders set payment_condition = 'credit' where id = o.id;
    perform generate_installments(o.id, 1, p_credit_days, branch_today(w.branch_id) + p_credit_days, false);
  end if;
  update orders set status = 'confirmed' where id = o.id;
  for a in select p.id, p.amount - coalesce((select sum(x.amount) from payment_allocations x where x.payment_id = p.id), 0) as free
             from work_order_advances wa join payments p on p.id = wa.payment_id
            where wa.work_order_id = w.id and not exists (select 1 from payments r where r.reverses_payment_id = p.id)
            order by p.collected_at loop
    v_left := a.free;
    for i in select ins.id, ins.amount - installment_paid(ins.id) as bal from installments ins
              where ins.order_id = w.order_id order by ins.number loop
      exit when v_left <= 0;
      continue when i.bal <= 0;
      v_take := least(v_left, i.bal);
      insert into payment_allocations (payment_id, installment_id, amount) values (a.id, i.id, v_take);
      v_left := v_left - v_take;
    end loop;
  end loop;
end $function$;

-- Orden ya facturada y corre almacenaje: se cobra aparte, en caja (va a la cola como cualquier venta)
create or replace function public.wo_storage_bill(p_wo uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare w work_orders%rowtype; o orders%rowtype; v_due numeric; s jsonb; v_order uuid;
begin
  w := _wo_for(p_wo, 'workshop.invoice');
  if w.status <> 'done' then raise exception 'WO_NOT_DONE'; end if;
  select * into o from orders where id = w.order_id;
  if o.status <> 'confirmed' then raise exception 'WO_STORAGE_DRAFT'; end if;
  v_due := _wo_storage_due(w);
  if v_due <= 0 then raise exception 'WO_STORAGE_NONE'; end if;
  if w.storage_order_id is not null and exists (
       select 1 from orders x where x.id = w.storage_order_id and x.status = 'confirmed'
          and x.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = x.id), 0) > 0.004) then
    raise exception 'WO_STORAGE_PENDING';
  end if;
  s := _wo_storage(w);
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, notes)
  values (w.branch_id, o.customer_id, auth.uid(), 'cash', o.currency, 'counter', 'Almacenaje · orden ' || upper(left(w.id::text, 8)))
  returning id into v_order;
  insert into order_items (org_id, order_id, description, qty, unit_price, tax_rate, item_kind)
  values (w.org_id, v_order, 'Almacenaje · ' || (s->>'days') || ' días · orden ' || upper(left(w.id::text, 8)), 1, v_due, 0, 'service');
  update orders set status = 'confirmed' where id = v_order;
  update work_orders set storage_charged = storage_charged + v_due, storage_order_id = v_order, updated_at = now() where id = w.id;
  return v_order;
end $$;
revoke all on function public.wo_storage_bill(uuid) from public, anon;
grant execute on function public.wo_storage_bill(uuid) to authenticated;

-- Perdonar el almacenaje (desde ahora no corre más para esta orden)
create or replace function public.wo_storage_waive(p_wo uuid)
returns void language plpgsql security definer set search_path = public as $$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.storage_waive');
  if w.status <> 'done' then raise exception 'WO_NOT_DONE'; end if;
  update work_orders set storage_waived_at = now(), storage_waived_by = auth.uid(), updated_at = now() where id = w.id;
end $$;
revoke all on function public.wo_storage_waive(uuid) from public, anon;
grant execute on function public.wo_storage_waive(uuid) to authenticated;

-- Entregar: igual que antes; con almacenaje por cobrar o sin pagar no se entrega (salvo permiso de entregar sin pagar)
CREATE OR REPLACE FUNCTION public.wo_deliver(p_wo uuid, p_odometer_out integer, p_warranty_days integer, p_next_date date DEFAULT NULL::date, p_next_km integer DEFAULT NULL::integer, p_next_note text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare w work_orders%rowtype; o orders%rowtype; v_due numeric;
begin
  w := _wo_for(p_wo, 'workshop.deliver');
  select * into o from orders where id = w.order_id;
  if o.status <> 'confirmed' then raise exception 'Primero se factura (confirma) la orden'; end if;
  if o.payment_condition = 'credit' then
    if o.approval_status not in ('auto_approved', 'approved') then raise exception 'WO_CREDIT_PENDING'; end if;
  else
    v_due := o.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0);
    if v_due > 0.004 and not has_perm('workshop.deliver_unpaid', w.branch_id) then raise exception 'WO_UNPAID'; end if;
  end if;
  -- Servicio técnico: el almacenaje se cobra antes de entregar
  if _wo_storage_due(w) > 0 then raise exception 'WO_STORAGE_DUE'; end if;
  if w.storage_order_id is not null and not has_perm('workshop.deliver_unpaid', w.branch_id) and exists (
       select 1 from orders x where x.id = w.storage_order_id and x.status = 'confirmed'
          and x.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = x.id), 0) > 0.004) then
    raise exception 'WO_STORAGE_UNPAID';
  end if;
  if p_odometer_out is not null and (p_odometer_out < 0 or (w.odometer is not null and p_odometer_out < w.odometer)) then raise exception 'Kilometraje inválido'; end if;
  if p_warranty_days is not null and (p_warranty_days < 0 or p_warranty_days > 3650) then raise exception 'Garantía inválida'; end if;
  if p_next_km is not null and (p_next_km < 0 or (coalesce(p_odometer_out, w.odometer) is not null and p_next_km <= coalesce(p_odometer_out, w.odometer))) then raise exception 'Kilometraje inválido'; end if;
  if p_next_date is not null and p_next_date <= current_date then raise exception 'WO_BAD_DATE'; end if;
  update work_orders set odometer_out = p_odometer_out, warranty_days = coalesce(p_warranty_days, warranty_days),
         next_service_date = p_next_date, next_service_km = p_next_km,
         next_service_note = nullif(left(trim(coalesce(p_next_note, '')), 200), ''), updated_at = now()
   where id = w.id;
  perform set_work_order_status(w.id, 'delivered');
end $function$;

-- Estados: igual que antes; un equipo Terminado sin facturar puede anularse solo al declararlo abandonado
CREATE OR REPLACE FUNCTION public.set_work_order_status(p_wo uuid, p_status work_order_status)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare w work_orders%rowtype; v_invoiced boolean;
begin
  select * into w from work_orders where id = p_wo for update;
  if not found then raise exception 'Orden inexistente'; end if;
  if w.status = p_status then return; end if;
  select status = 'confirmed' into v_invoiced from orders where id = w.order_id;
  if not (
       (w.status = 'received' and p_status in ('diagnosing', 'waiting_approval', 'waiting_parts', 'in_progress', 'cancelled'))
    or (w.status = 'diagnosing' and p_status in ('waiting_approval', 'waiting_parts', 'in_progress', 'cancelled'))
    or (w.status = 'waiting_approval' and p_status in ('diagnosing', 'waiting_parts', 'in_progress', 'cancelled'))
    or (w.status = 'waiting_parts' and p_status in ('in_progress', 'cancelled'))
    or (w.status = 'in_progress' and p_status in ('waiting_parts', 'done', 'cancelled'))
    or (w.status = 'done' and p_status = 'in_progress' and not v_invoiced and w.declined_at is null)
    or (w.status = 'done' and p_status = 'delivered' and v_invoiced)
    or (w.status = 'done' and p_status = 'cancelled' and not v_invoiced and current_setting('veltrix.wo_abandon', true) = 'on')
    or (w.declined_at is not null and w.status in ('received', 'diagnosing', 'waiting_approval') and p_status = 'done')
  ) then raise exception 'WO_BAD_STEP'; end if;
  -- Reparar exige la aprobación del cliente anotada
  if p_status in ('waiting_parts', 'in_progress') and w.approved_at is null then raise exception 'WO_NOT_APPROVED'; end if;
  if p_status = 'cancelled' and v_invoiced then raise exception 'La orden ya fue facturada'; end if;
  update work_orders set status = p_status,
         delivered_at = case when p_status = 'delivered' then now() else delivered_at end,
         cancelled_at = case when p_status = 'cancelled' then now() else cancelled_at end,
         quote_sent_at = case when p_status = 'waiting_approval' then now() else quote_sent_at end,
         updated_at = now()
   where id = w.id;
  insert into work_order_events (org_id, branch_id, work_order_id, from_status, to_status, actor)
  values (w.org_id, w.branch_id, w.id, w.status, p_status, auth.uid());
  -- Reloj: al salir de "En trabajo" se detiene; si el técnico asignado la pone en trabajo, empieza a correr el suyo
  if w.status = 'in_progress' then perform _wo_clock_stop(w.id, null); end if;
  if p_status = 'in_progress' and auth.uid() is not null and auth.uid() = w.technician_id then
    perform _wo_clock_stop(null, auth.uid());
    insert into work_order_time (org_id, branch_id, work_order_id, user_id) values (w.org_id, w.branch_id, w.id, auth.uid());
  end if;
end $function$;

-- Se puede declarar abandonado: plazo vencido, aviso final hecho y días de gracia cumplidos
create or replace function public._wo_abandon_ready(w public.work_orders)
returns boolean language sql stable security definer set search_path = public as $$
  select w.status = 'done' and w.abandoned_at is null and w.unclaimed_final_at is not null
     and coalesce(_wo_pickup_until(w) < branch_today(w.branch_id), false)
     and (w.unclaimed_final_at at time zone b.timezone)::date + coalesce(c.unclaimed_final_days, 0) <= branch_today(w.branch_id)
    from branches b join companies c on c.id = b.company_id where b.id = w.branch_id;
$$;
revoke all on function public._wo_abandon_ready(public.work_orders) from public, anon, authenticated;

-- Declarar abandonado. Los repuestos puestos salen del inventario (como al facturar), la orden se anula
-- y el equipo va a su destino: al inventario como usado (con el costo de esos repuestos), para repuestos o reciclaje.
create or replace function public.wo_abandon(p_wo uuid, p_destination text, p_product uuid, p_condition text)
returns void language plpgsql security definer set search_path = public as $$
declare w work_orders%rowtype; b branches%rowtype; a assets%rowtype; o orders%rowtype; u stock_units%rowtype; v_cost numeric;
begin
  w := _wo_for(p_wo, 'workshop.abandon');
  select * into b from branches where id = w.branch_id;
  if _workshop_profile(b.company_id) <> 'devices' then raise exception 'UNITS_PROFILE'; end if;
  if p_destination not in ('stock', 'parts', 'recycle') then raise exception 'WO_ABANDON_DEST'; end if;
  if not coalesce(_wo_abandon_ready(w), false) then raise exception 'WO_ABANDON_NOT_READY'; end if;
  select * into o from orders where id = w.order_id for update;
  if o.status <> 'draft' then raise exception 'WO_ABANDON_INVOICED'; end if;
  if exists (select 1 from work_order_advances wa join payments p on p.id = wa.payment_id where wa.work_order_id = w.id
              and not exists (select 1 from payments r where r.reverses_payment_id = p.id)) then
    raise exception 'WO_ABANDON_ADVANCE';
  end if;
  -- Repuestos ya puestos en el equipo: salen del inventario
  perform apply_order_stock(o.id, o.branch_id, o.warehouse_id, 'work_order', 1);
  v_cost := coalesce((select round(sum(i.qty * coalesce(p.cost, 0)), 2) from order_items i join products p on p.id = i.product_id
                       where i.order_id = o.id and p.track_stock), 0);
  if p_destination = 'stock' then
    select * into a from assets where id = w.asset_id;
    if coalesce(a.identifier, '') = '' then raise exception 'USED_IDENT'; end if;
    if _unit_condition(p_condition) = 'new' then raise exception 'UNIT_CONDITION'; end if;
    u := _unit_stock_in(b, p_product, a.identifier, null, v_cost, p_condition, a.color, 'work_orders', w.id, 'Equipo abandonado');
  end if;
  perform set_config('veltrix.wo_abandon', 'on', true);
  perform set_work_order_status(w.id, 'cancelled');
  perform set_config('veltrix.wo_abandon', 'off', true);
  update orders set status = 'cancelled', notes = concat_ws(E'\n', nullif(notes, ''), 'Equipo abandonado') where id = o.id and status = 'draft';
  update work_orders set abandoned_at = now(), abandoned_by = auth.uid(), abandon_destination = p_destination, abandon_unit_id = u.id
   where id = w.id;
end $$;
revoke all on function public.wo_abandon(uuid, text, uuid, text) from public, anon;
grant execute on function public.wo_abandon(uuid, text, uuid, text) to authenticated;

-- Aviso al cliente: el primero con el plazo vencido queda como aviso final
create or replace function public.wo_unclaimed_notice(p_wo uuid)
returns void language plpgsql security definer set search_path = public as $$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.unclaimed');
  if _workshop_profile((select company_id from branches where id = w.branch_id)) <> 'devices' then raise exception 'UNITS_PROFILE'; end if;
  if w.status <> 'done' then raise exception 'WO_BAD_STEP'; end if;
  update work_orders set unclaimed_notices = least(unclaimed_notices + 1, 999), unclaimed_notified_at = now(),
         unclaimed_final_at = coalesce(unclaimed_final_at, case when coalesce(_wo_pickup_until(w) < branch_today(w.branch_id), false) then now() end)
   where id = w.id;
end $$;

-- Lista de no retirados: + aviso final, almacenaje y si ya se puede declarar abandonado
create or replace function public.wo_unclaimed(p_branch uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare b branches%rowtype; c companies%rowtype; v_now timestamptz := now();
begin
  b := _units_branch(p_branch, 'workshop.unclaimed');
  select * into c from companies where id = b.company_id;
  return jsonb_build_object(
    'notice_days', c.unclaimed_notice_days, 'limit_days', c.unclaimed_limit_days, 'final_days', c.unclaimed_final_days,
    'storage_fee', c.unclaimed_storage_fee,
    'list', (select coalesce(jsonb_agg(x.j order by x.overdue desc, x.ready_at), '[]'::jsonb) from (
      select r.ready_at, coalesce(r.until < branch_today(b.id), false) as overdue, jsonb_build_object(
          'id', w.id, 'no', upper(left(w.id::text, 8)), 'token', w.public_token,
          'customer', cu.name, 'phone', cu.phone,
          'asset', (select trim(concat_ws(' ', a.brand, a.model)) from assets a where a.id = w.asset_id),
          'identifier', (select a.identifier from assets a where a.id = w.asset_id),
          'ready_at', r.ready_at, 'days', (branch_today(b.id) - (r.ready_at at time zone b.timezone)::date),
          'until', r.until, 'overdue', coalesce(r.until < branch_today(b.id), false),
          'notice_due', w.unclaimed_notified_at is null
                        or (c.unclaimed_notice_days is not null and w.unclaimed_notified_at <= v_now - make_interval(days => c.unclaimed_notice_days))
                        or (coalesce(r.until < branch_today(b.id), false) and w.unclaimed_final_at is null),
          'notices', w.unclaimed_notices, 'notified_at', w.unclaimed_notified_at, 'final_at', w.unclaimed_final_at,
          'abandon_ready', coalesce(_wo_abandon_ready(w), false),
          'storage', _wo_storage(w),
          'currency', o.currency, 'invoiced', o.status = 'confirmed',
          'total', case when o.status = 'confirmed' then o.total_amount
                        else coalesce((select sum(line_total) from order_items where order_id = o.id), 0) end,
          'due', case when o.status = 'confirmed'
                      then greatest(o.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0), 0) end) j
        from work_orders w
        join orders o on o.id = w.order_id
        join customers cu on cu.id = o.customer_id
        cross join lateral (select _wo_ready_at(w) as ready_at, _wo_pickup_until(w) as until) r
       where w.branch_id = b.id and w.status = 'done' and wo_visible(w)) x));
end $$;

-- Panel del administrador: + días de gracia tras el aviso final y almacenaje por día
create or replace function public.company_unclaimed(p_org uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not is_org_owner(p_org) then raise exception 'Sin permiso'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.legal_name, 'currency', c.base_currency,
            'notice_days', c.unclaimed_notice_days, 'limit_days', c.unclaimed_limit_days,
            'final_days', c.unclaimed_final_days, 'storage_fee', c.unclaimed_storage_fee) order by c.created_at), '[]'::jsonb)
            from companies c where c.org_id = p_org and c.deleted_at is null and _workshop_profile(c.id) = 'devices');
end $$;

drop function if exists public.set_company_unclaimed(uuid, integer, integer);
create or replace function public.set_company_unclaimed(p_company uuid, p_notice_days integer, p_limit_days integer, p_final_days integer, p_storage_fee numeric)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_org uuid;
begin
  select org_id into v_org from companies where id = p_company and deleted_at is null;
  if v_org is null or not is_org_owner(v_org) then raise exception 'Sin permiso'; end if;
  if _workshop_profile(p_company) <> 'devices' then raise exception 'UNITS_PROFILE'; end if;
  if p_notice_days is not null and (p_notice_days < 1 or p_notice_days > 60) then raise exception 'UNCLAIMED_NOTICE'; end if;
  if p_limit_days is not null and (p_limit_days < 1 or p_limit_days > 365) then raise exception 'UNCLAIMED_LIMIT'; end if;
  if p_final_days is not null and (p_final_days < 1 or p_final_days > 60) then raise exception 'UNCLAIMED_FINAL'; end if;
  if p_storage_fee is not null and p_storage_fee <= 0 then raise exception 'UNCLAIMED_FEE'; end if;
  update companies set unclaimed_notice_days = p_notice_days, unclaimed_limit_days = p_limit_days,
         unclaimed_final_days = p_final_days, unclaimed_storage_fee = round(p_storage_fee, 2), updated_at = now()
   where id = p_company;
  return company_unclaimed(v_org);
end $$;
revoke all on function public.set_company_unclaimed(uuid, integer, integer, integer, numeric) from public, anon;
grant execute on function public.set_company_unclaimed(uuid, integer, integer, integer, numeric) to authenticated;

-- ---------- Búsquedas por cualquiera de los dos IMEI ----------
CREATE OR REPLACE FUNCTION public.wo_identifier_check(p_branch uuid, p_identifier text, p_kind text, p_customer uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare b branches%rowtype; v text; a assets%rowtype; w work_orders%rowtype; v_sale jsonb;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_work_shop(b.id) then raise exception 'Sin permiso'; end if;
  if not has_perm('workshop.create', b.id) then raise exception 'PERM_DENIED'; end if;
  begin
    v := _wo_identifier(p_identifier, b.company_id, p_kind);
  exception when raise_exception then
    if sqlerrm = 'WO_IMEI' then return jsonb_build_object('imei', 'bad'); end if;
    raise;
  end;
  if v is null then return jsonb_build_object('imei', null); end if;
  select * into a from assets where company_id = b.company_id and deleted_at is null and upper(identifier) = v
   order by created_at desc limit 1;
  if found then
    select * into w from work_orders where asset_id = a.id and status not in ('delivered', 'cancelled')
     order by received_at desc limit 1;
  end if;
  -- Vendido por la empresa (por cualquiera de sus dos IMEI): fecha, producto y garantía de venta
  select jsonb_build_object('at', s.sold_at, 'product', p.name, 'until', s.warranty_until,
           'active', s.warranty_until is not null and s.warranty_until >= branch_today(b.id))
    into v_sale
    from stock_units u join sale_units s on s.unit_id = u.id and s.returned_at is null join products p on p.id = u.product_id
   where u.company_id = b.company_id and (u.identifier = v or u.identifier2 = v) and u.status = 'sold'
   order by s.sold_at desc limit 1;
  return jsonb_build_object(
    'identifier', v,
    'imei', case when _imei_valid(v) then 'ok' end,
    'asset', case when a.id is not null then jsonb_build_object('id', a.id, 'kind', a.kind, 'brand', a.brand, 'model', a.model,
      'owner', (select name from customers where id = a.customer_id),
      'same_owner', p_customer is not null and a.customer_id = p_customer) end,
    'open', case when w.id is not null then jsonb_build_object('id', w.id, 'status', w.status, 'received_at', w.received_at) end,
    'sale', v_sale);
end $function$;

CREATE OR REPLACE FUNCTION public.units_list(p_branch uuid, p_search text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare b branches%rowtype; v_wh uuid; q text := nullif(trim(coalesce(p_search, '')), ''); v_cost boolean; v_today date; v_used boolean; v_q text;
begin
  b := _units_branch(p_branch, 'workshop.units_view');
  v_wh := default_warehouse(b.id);
  v_cost := is_branch_manager(b.id);
  v_used := has_perm('workshop.used_buy', b.id);
  v_today := branch_today(b.id);
  v_q := regexp_replace(upper(coalesce(q, '')), '[\s\-./]', '', 'g');
  return jsonb_build_object(
    'products', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', p.id, 'name', p.name, 'price', p.unit_price, 'serialized', p.serialized, 'warranty_days', p.warranty_days,
        'stock', coalesce((select sum(qty) from stock_levels where product_id = p.id and warehouse_id = v_wh), 0))
        order by p.serialized desc, p.name), '[]'::jsonb)
      from products p where p.company_id = b.company_id and p.is_active and p.deleted_at is null and p.product_type = 'good'),
    'units', (select coalesce(jsonb_agg(x.j order by x.received_at desc), '[]'::jsonb) from (
      select u.received_at, jsonb_build_object(
          'id', u.id, 'identifier', u.identifier, 'identifier2', u.identifier2, 'condition', u.condition, 'color', u.color,
          'imei', _imei_valid(u.identifier), 'status', u.status, 'product', p.name,
          'received_at', u.received_at, 'cost', case when v_cost or v_used then u.cost end,
          'sale', case when u.status = 'sold' then (select jsonb_build_object('at', s.sold_at, 'until', s.warranty_until,
                     'active', s.warranty_until is not null and s.warranty_until >= v_today,
                     'customer', (select case when c.is_walk_in then null else c.name end from orders o join customers c on c.id = o.customer_id where o.id = s.order_id),
                     'receipt_no', (select o.receipt_no from orders o where o.id = s.order_id))
                   from sale_units s where s.unit_id = u.id and s.returned_at is null order by s.sold_at desc limit 1) end,
          -- Comprado usado: a quién, su carnet, ATT (resultado, quién y cuándo) y las fotos (solo para quien compra usados)
          'used', (select jsonb_build_object('at', up.created_at, 'seller', c.name, 'doc', up.seller_doc,
                     'att', up.att_result, 'att_at', up.att_checked_at, 'att_by', (select full_name from profiles where id = up.att_checked_by),
                     'tests', up.tests, 'notes', up.notes,
                     'doc_front', case when v_used then up.doc_front_path end, 'doc_back', case when v_used then up.doc_back_path end,
                     'seller_photo', case when v_used then up.seller_photo_path end)
                   from used_purchases up join customers c on c.id = up.customer_id
                  where up.unit_id = u.id
                  order by up.created_at desc limit 1),
          -- Quedó de un equipo abandonado
          'abandoned', exists (select 1 from work_orders wa where wa.abandon_unit_id = u.id)) j
        from stock_units u join products p on p.id = u.product_id
       where u.branch_id = b.id
         and (q is null or u.identifier ilike '%' || v_q || '%' or coalesce(u.identifier2, '') ilike '%' || v_q || '%' or p.name ilike '%' || q || '%')
       order by u.received_at desc limit 200) x));
end $function$;

-- ---------- Permisos ----------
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
    'workshop.units_view', 'workshop.units_receive', 'workshop.units_setup', 'workshop.used_buy', 'workshop.unclaimed',
    'workshop.abandon', 'workshop.storage_waive'];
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
      'workshop.units_view', 'workshop.used_buy', 'workshop.unclaimed', 'workshop.storage_waive']
    when p_role = 'storekeeper' then array['workshop.parts_order', 'workshop.parts_receive', 'workshop.units_view', 'workshop.units_receive']
    else '{}'::text[] end;
$function$;
