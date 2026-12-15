-- Una sola regla para cambiar las líneas de una orden (agregar, quitar, cambiar precio):
-- abierta, sin facturar y sin "el cliente no aprobó". Antes cada función repetía su verificación.
create or replace function public._wo_assert_lines_open(w work_orders)
returns void
language plpgsql stable security definer set search_path to 'public'
as $$
begin
  if w.status in ('delivered', 'cancelled') or w.declined_at is not null then raise exception 'WO_CLOSED'; end if;
  if exists (select 1 from orders where id = w.order_id and status <> 'draft') then raise exception 'La orden ya fue facturada'; end if;
end $$;
revoke all on function public._wo_assert_lines_open(work_orders) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION public._wo_insert_line(w work_orders, p_product uuid, p_description text, p_qty numeric, p_price numeric, p_std_hours numeric DEFAULT NULL::numeric)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare o orders%rowtype; pr products%rowtype; v_price numeric; v_id uuid;
begin
  perform _wo_assert_lines_open(w);
  select * into o from orders where id = w.order_id;
  if p_qty is null or p_qty <= 0 or p_qty > 10000 then raise exception 'Cantidad inválida'; end if;
  if p_product is not null then
    select * into pr from products where id = p_product and company_id = o.company_id and is_active and deleted_at is null;
    if not found then raise exception 'Producto no disponible'; end if;
    v_price := coalesce(round(p_price, 2), case when w.warranty_of is not null then 0 else pr.unit_price end);
    if v_price < 0 then raise exception 'Precio inválido'; end if;
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate, item_kind)
    values (o.org_id, o.id, pr.id, pr.name, p_qty, v_price, pr.tax_rate,
            case when pr.product_type = 'service' then 'service' else 'product' end)
    returning id into v_id;
  else
    if coalesce(trim(p_description), '') = '' then raise exception 'Describa el trabajo'; end if;
    v_price := coalesce(round(p_price, 2), 0);
    if v_price < 0 then raise exception 'Precio inválido'; end if;
    -- La mano de obra va sin impuesto (la factura fiscal lo define después)
    insert into order_items (org_id, order_id, description, qty, unit_price, tax_rate, item_kind, technician_id, std_hours)
    values (o.org_id, o.id, left(trim(p_description), 200), p_qty, v_price, 0, 'labor', w.technician_id, p_std_hours)
    returning id into v_id;
  end if;
  return v_id;
end $function$;

CREATE OR REPLACE FUNCTION public.wo_remove_line(p_item uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare i order_items%rowtype; w work_orders%rowtype;
begin
  select * into i from order_items where id = p_item;
  if not found then raise exception 'Ítem inexistente'; end if;
  w := _wo_for((select x.id from work_orders x where x.order_id = i.order_id), 'workshop.remove_line');
  perform _wo_assert_lines_open(w);
  delete from order_items where id = i.id;
  perform _wo_check_advance(w.id);
end $function$;

CREATE OR REPLACE FUNCTION public.wo_set_line_price(p_item uuid, p_price numeric)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare i order_items%rowtype; w work_orders%rowtype;
begin
  select * into i from order_items where id = p_item;
  if not found then raise exception 'Ítem inexistente'; end if;
  w := _wo_for((select x.id from work_orders x where x.order_id = i.order_id), 'workshop.price');
  perform _wo_assert_lines_open(w);
  if p_price is null or p_price < 0 then raise exception 'Precio inválido'; end if;
  update order_items set unit_price = round(p_price, 2) where id = i.id;
  perform _wo_check_advance(w.id);
end $function$;

-- "No aprobó": primero deja solo la línea de revisión y recién después marca la orden como no aprobada
-- (desde ahí sus líneas ya no se pueden cambiar)
create or replace function public.wo_decline(p_wo uuid, p_label text)
returns void
language plpgsql security definer set search_path to 'public'
as $$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.decline');
  if w.status not in ('received', 'diagnosing', 'waiting_approval') or w.declined_at is not null then raise exception 'WO_BAD_STEP'; end if;
  if exists (select 1 from orders where id = w.order_id and status <> 'draft') then raise exception 'La orden ya fue facturada'; end if;
  if wo_advance_total(w.id) > w.diagnostic_fee + 0.004 and w.diagnostic_fee > 0 then raise exception 'WO_ADVANCE_EXCEEDS'; end if;
  if w.diagnostic_fee > 0 then
    delete from order_items where order_id = w.order_id;
    perform _wo_insert_line(w, null, coalesce(nullif(trim(coalesce(p_label, '')), ''), 'Revisión'), 1, w.diagnostic_fee);
  end if;
  update work_orders set declined_at = now(), approval_note = 'No aprobó la reparación', updated_at = now() where id = w.id;
  select * into w from work_orders where id = w.id;
  if w.diagnostic_fee > 0 then
    perform set_work_order_status(w.id, 'done');
  else
    perform _wo_cancel(w);
  end if;
end $$;
