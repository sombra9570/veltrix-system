-- Rubro taller: órdenes de trabajo
-- Generado desde la base de datos real por scripts/schema/dividir.py. No editar a mano:
-- los cambios se hacen con una migración nueva en supabase/migrations/.

-- ======================================================================
-- Tipos
-- ======================================================================

-- TYPE: work_order_status
CREATE TYPE public.work_order_status AS ENUM (
    'received',
    'diagnosing',
    'waiting_approval',
    'waiting_parts',
    'in_progress',
    'done',
    'delivered',
    'cancelled'
);

-- ======================================================================
-- Tablas
-- ======================================================================

-- TABLE: work_orders
CREATE TABLE public.work_orders (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    order_id uuid NOT NULL,
    asset_id uuid,
    technician_id uuid,
    status public.work_order_status DEFAULT 'received'::public.work_order_status NOT NULL,
    problem_reported text NOT NULL,
    diagnosis text,
    odometer integer,
    received_at timestamp with time zone DEFAULT now() NOT NULL,
    promised_at timestamp with time zone,
    delivered_at timestamp with time zone,
    warranty_days integer DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    quote_sent_at timestamp with time zone,
    approved_at timestamp with time zone,
    approved_by uuid,
    approval_note text,
    odometer_out integer,
    cancelled_at timestamp with time zone,
    CONSTRAINT work_orders_odometer_check CHECK ((((odometer IS NULL) OR (odometer >= 0)) AND ((odometer_out IS NULL) OR (odometer_out >= 0)))),
    CONSTRAINT work_orders_warranty_days_check CHECK ((warranty_days >= 0))
);

-- TABLE: work_order_files
CREATE TABLE public.work_order_files (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    work_order_id uuid NOT NULL,
    kind text NOT NULL,
    path text NOT NULL,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT work_order_files_kind_check CHECK ((kind = ANY (ARRAY['photo'::text, 'photo_out'::text, 'signature'::text])))
);

-- ======================================================================
-- Restricciones e índices
-- ======================================================================

-- CONSTRAINT: work_order_files work_order_files_pkey
ALTER TABLE ONLY public.work_order_files
    ADD CONSTRAINT work_order_files_pkey PRIMARY KEY (id);

-- CONSTRAINT: work_orders work_orders_order_id_key
ALTER TABLE ONLY public.work_orders
    ADD CONSTRAINT work_orders_order_id_key UNIQUE (order_id);

-- CONSTRAINT: work_orders work_orders_pkey
ALTER TABLE ONLY public.work_orders
    ADD CONSTRAINT work_orders_pkey PRIMARY KEY (id);

-- INDEX: fk_work_order_files_branch_id
CREATE INDEX fk_work_order_files_branch_id ON public.work_order_files USING btree (branch_id);

-- INDEX: fk_work_orders_asset_id
CREATE INDEX fk_work_orders_asset_id ON public.work_orders USING btree (asset_id);

-- INDEX: fk_work_orders_org_id_company_id_branch_id
CREATE INDEX fk_work_orders_org_id_company_id_branch_id ON public.work_orders USING btree (org_id, company_id, branch_id);

-- INDEX: fk_work_orders_technician_id
CREATE INDEX fk_work_orders_technician_id ON public.work_orders USING btree (technician_id);

-- INDEX: work_order_files_wo_idx
CREATE INDEX work_order_files_wo_idx ON public.work_order_files USING btree (work_order_id, created_at);

-- INDEX: work_orders_order_idx
CREATE INDEX work_orders_order_idx ON public.work_orders USING btree (org_id, branch_id, order_id);

-- FK CONSTRAINT: work_order_files work_order_files_branch_id_fkey
ALTER TABLE ONLY public.work_order_files
    ADD CONSTRAINT work_order_files_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: work_order_files work_order_files_work_order_id_fkey
ALTER TABLE ONLY public.work_order_files
    ADD CONSTRAINT work_order_files_work_order_id_fkey FOREIGN KEY (work_order_id) REFERENCES public.work_orders(id) ON DELETE CASCADE;

-- FK CONSTRAINT: work_orders work_orders_approved_by_fkey
ALTER TABLE ONLY public.work_orders
    ADD CONSTRAINT work_orders_approved_by_fkey FOREIGN KEY (approved_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: work_orders work_orders_asset_id_fkey
ALTER TABLE ONLY public.work_orders
    ADD CONSTRAINT work_orders_asset_id_fkey FOREIGN KEY (asset_id) REFERENCES public.assets(id);

-- FK CONSTRAINT: work_orders work_orders_org_id_branch_id_order_id_fkey
ALTER TABLE ONLY public.work_orders
    ADD CONSTRAINT work_orders_org_id_branch_id_order_id_fkey FOREIGN KEY (org_id, branch_id, order_id) REFERENCES public.orders(org_id, branch_id, id);

-- FK CONSTRAINT: work_orders work_orders_org_id_company_id_branch_id_fkey
ALTER TABLE ONLY public.work_orders
    ADD CONSTRAINT work_orders_org_id_company_id_branch_id_fkey FOREIGN KEY (org_id, company_id, branch_id) REFERENCES public.branches(org_id, company_id, id);

-- FK CONSTRAINT: work_orders work_orders_technician_id_fkey
ALTER TABLE ONLY public.work_orders
    ADD CONSTRAINT work_orders_technician_id_fkey FOREIGN KEY (technician_id) REFERENCES public.profiles(id);

-- ======================================================================
-- Funciones
-- ======================================================================

-- FUNCTION: _wo_resolve(uuid)
CREATE FUNCTION public._wo_resolve(p_wo uuid) RETURNS public.work_orders
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select * from work_orders where id = p_wo or order_id = p_wo limit 1;
$$;

-- FUNCTION: can_work_shop(uuid)
CREATE FUNCTION public.can_work_shop(p_branch uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select is_branch_manager(p_branch) or has_branch_role(p_branch, '{technician}')
      or (has_branch_role(p_branch, '{reception,cashier}')
          and 'workshop' = any(company_modules((select b.company_id from branches b where b.id = p_branch))));
$$;

-- FUNCTION: set_work_order_status(uuid, public.work_order_status)
CREATE FUNCTION public.set_work_order_status(p_wo uuid, p_status public.work_order_status) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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
    or (w.status = 'done' and p_status = 'in_progress' and not v_invoiced)
    or (w.status = 'done' and p_status = 'delivered' and v_invoiced)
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
end $$;

-- FUNCTION: wo_add_line(uuid, uuid, text, numeric, numeric)
CREATE FUNCTION public.wo_add_line(p_wo uuid, p_product uuid, p_description text, p_qty numeric, p_price numeric) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype; o orders%rowtype; pr products%rowtype;
begin
  w := _wo_for(p_wo, case when p_product is null then 'workshop.add_labor' else 'workshop.add_parts' end);
  if w.status in ('delivered', 'cancelled') then raise exception 'WO_CLOSED'; end if;
  select * into o from orders where id = w.order_id;
  if o.status <> 'draft' then raise exception 'La orden ya fue facturada'; end if;
  if p_qty is null or p_qty <= 0 or p_qty > 10000 then raise exception 'Cantidad inválida'; end if;
  if p_product is not null then
    select * into pr from products where id = p_product and company_id = o.company_id and is_active and deleted_at is null;
    if not found then raise exception 'Producto no disponible'; end if;
    if p_price is not null and round(p_price, 2) <> pr.unit_price and not has_perm('workshop.price', w.branch_id) then raise exception 'PERM_DENIED'; end if;
    if p_price is not null and p_price < 0 then raise exception 'Precio inválido'; end if;
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate, item_kind)
    values (o.org_id, o.id, pr.id, pr.name, p_qty, coalesce(round(p_price, 2), pr.unit_price), pr.tax_rate,
            case when pr.product_type = 'service' then 'service' else 'product' end);
  else
    if coalesce(trim(p_description), '') = '' then raise exception 'Describa el trabajo'; end if;
    if p_price is null or p_price < 0 then raise exception 'Precio inválido'; end if;
    insert into order_items (org_id, order_id, description, qty, unit_price, tax_rate, item_kind, technician_id)
    values (o.org_id, o.id, left(trim(p_description), 200), p_qty, round(p_price, 2), 0, 'labor', w.technician_id);
  end if;
end $$;

-- FUNCTION: wo_approve(uuid, uuid[], text, boolean)
CREATE FUNCTION public.wo_approve(p_wo uuid, p_declined uuid[], p_note text, p_waiting_parts boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype; v_status order_status; v_declined text;
begin
  w := _wo_for(p_wo, 'workshop.quote');
  if w.status not in ('received', 'diagnosing', 'waiting_approval') then raise exception 'WO_BAD_STEP'; end if;
  select status into v_status from orders where id = w.order_id;
  if v_status <> 'draft' then raise exception 'La orden ya fue facturada'; end if;
  select string_agg(description, ', ') into v_declined from order_items where order_id = w.order_id and id = any(coalesce(p_declined, '{}'));
  delete from order_items where order_id = w.order_id and id = any(coalesce(p_declined, '{}'));
  if not exists (select 1 from order_items where order_id = w.order_id) then raise exception 'WO_NO_LINES'; end if;
  update work_orders set approved_at = now(), approved_by = auth.uid(),
         approval_note = nullif(concat_ws(' · ', nullif(trim(coalesce(p_note, '')), ''),
                                          case when v_declined is not null then 'No aprobó: ' || v_declined end), ''),
         updated_at = now()
   where id = w.id;
  perform set_work_order_status(w.id, case when p_waiting_parts then 'waiting_parts' else 'in_progress' end::work_order_status);
end $$;

-- FUNCTION: wo_asset_history(uuid)
CREATE FUNCTION public.wo_asset_history(p_asset uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare a assets%rowtype;
begin
  select * into a from assets where id = p_asset and deleted_at is null;
  if not found or not can_work_shop(a.branch_id) then raise exception 'Sin permiso'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', w.id, 'status', w.status, 'received_at', w.received_at,
            'problem', w.problem_reported, 'diagnosis', w.diagnosis, 'odometer', w.odometer,
            'total', case when o.status = 'confirmed' then o.total_amount end) order by w.received_at desc), '[]'::jsonb)
            from work_orders w join orders o on o.id = w.order_id
           where w.asset_id = a.id and w.status <> 'cancelled');
end $$;

-- FUNCTION: wo_cancel(uuid)
CREATE FUNCTION public.wo_cancel(p_wo uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.cancel');
  perform set_work_order_status(w.id, 'cancelled');
  update orders set status = 'cancelled' where id = w.order_id and status = 'draft';
end $$;

-- FUNCTION: wo_create(uuid, uuid, text, text, uuid, public.asset_kind, text, text, text, integer, text, integer, text, uuid, timestamp with time zone)
CREATE FUNCTION public.wo_create(p_branch uuid, p_customer uuid, p_customer_name text, p_customer_phone text, p_asset uuid, p_kind public.asset_kind, p_brand text, p_model text, p_identifier text, p_year integer, p_color text, p_odometer integer, p_problem text, p_technician uuid DEFAULT NULL::uuid, p_promised_at timestamp with time zone DEFAULT NULL::timestamp with time zone) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_cust uuid; v_asset uuid; v_order uuid; v_wo uuid; v_cur char(3); v_ident text;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_work_shop(b.id) then raise exception 'Sin permiso'; end if;
  if not has_perm('workshop.create', b.id) then raise exception 'PERM_DENIED'; end if;
  if coalesce(trim(p_problem), '') = '' then raise exception 'Describa el problema'; end if;
  if p_odometer is not null and p_odometer < 0 then raise exception 'Kilometraje inválido'; end if;
  if p_technician is not null then
    if not has_perm('workshop.assign', b.id) then raise exception 'PERM_DENIED'; end if;
    perform assert_staff(p_technician, b.id, 'technician');
  end if;

  -- Cliente: el elegido de la lista o uno nuevo
  if p_customer is not null then
    select id into v_cust from customers where id = p_customer and company_id = b.company_id and not is_walk_in and route_id is null and deleted_at is null;
    if v_cust is null then raise exception 'Cliente inexistente'; end if;
  else
    if coalesce(trim(p_customer_name), '') = '' then raise exception 'Indique el cliente'; end if;
    insert into customers (branch_id, name, phone, created_by)
    values (b.id, trim(p_customer_name), nullif(trim(coalesce(p_customer_phone, '')), ''), auth.uid())
    returning id into v_cust;
  end if;

  -- Vehículo: el elegido, el que ya tiene esa placa en la empresa (cambia de dueño si hace falta) o uno nuevo
  v_ident := nullif(upper(regexp_replace(trim(coalesce(p_identifier, '')), '\s+', '', 'g')), '');
  if p_asset is not null then
    select id into v_asset from assets where id = p_asset and company_id = b.company_id and deleted_at is null;
    if v_asset is null then raise exception 'Vehículo inexistente'; end if;
  elsif v_ident is not null then
    select id into v_asset from assets where company_id = b.company_id and deleted_at is null and upper(identifier) = v_ident
     order by created_at desc limit 1;
  end if;
  if v_asset is not null then
    update assets set customer_id = v_cust,
           year = coalesce(p_year, year), color = coalesce(nullif(trim(coalesce(p_color, '')), ''), color)
     where id = v_asset;
  elsif v_ident is not null or coalesce(trim(p_brand), '') <> '' or coalesce(trim(p_model), '') <> '' then
    insert into assets (org_id, company_id, branch_id, customer_id, kind, brand, model, identifier, year, color)
    values (b.org_id, b.company_id, b.id, v_cust, coalesce(p_kind, 'other'),
            nullif(trim(coalesce(p_brand, '')), ''), nullif(trim(coalesce(p_model, '')), ''), v_ident,
            p_year, nullif(trim(coalesce(p_color, '')), ''))
    returning id into v_asset;
  end if;

  select base_currency into v_cur from companies where id = b.company_id;
  perform ensure_default_warehouse(b.id);
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type)
  values (b.id, v_cust, auth.uid(), 'cash', v_cur, 'work_order') returning id into v_order;
  insert into work_orders (branch_id, order_id, asset_id, technician_id, problem_reported, promised_at, odometer)
  values (b.id, v_order, v_asset, p_technician, trim(p_problem), p_promised_at, p_odometer) returning id into v_wo;
  return v_wo;
end $$;

-- FUNCTION: wo_deliver(uuid, integer, integer)
CREATE FUNCTION public.wo_deliver(p_wo uuid, p_odometer_out integer, p_warranty_days integer) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype; o orders%rowtype; v_due numeric;
begin
  w := _wo_for(p_wo, 'workshop.deliver');
  select * into o from orders where id = w.order_id;
  if o.status <> 'confirmed' then raise exception 'Primero se factura (confirma) la orden'; end if;
  v_due := o.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0);
  if v_due > 0.004 and not has_perm('workshop.deliver_unpaid', w.branch_id) then raise exception 'WO_UNPAID'; end if;
  if p_odometer_out is not null and (p_odometer_out < 0 or (w.odometer is not null and p_odometer_out < w.odometer)) then raise exception 'Kilometraje inválido'; end if;
  if p_warranty_days is not null and (p_warranty_days < 0 or p_warranty_days > 3650) then raise exception 'Garantía inválida'; end if;
  update work_orders set odometer_out = p_odometer_out, warranty_days = coalesce(p_warranty_days, warranty_days), updated_at = now() where id = w.id;
  perform set_work_order_status(w.id, 'delivered');
end $$;

-- FUNCTION: wo_detail(uuid)
CREATE FUNCTION public.wo_detail(p_wo uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype; o orders%rowtype; v_paid numeric;
begin
  w := _wo_for(p_wo, null);
  select * into o from orders where id = w.order_id;
  v_paid := coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0);
  return jsonb_build_object(
    'id', w.id, 'branch_id', w.branch_id, 'status', w.status, 'problem', w.problem_reported, 'diagnosis', w.diagnosis,
    'received_at', w.received_at, 'promised_at', w.promised_at, 'delivered_at', w.delivered_at,
    'odometer', w.odometer, 'odometer_out', w.odometer_out, 'warranty_days', w.warranty_days,
    'quote_sent_at', w.quote_sent_at, 'approved_at', w.approved_at, 'approval_note', w.approval_note,
    'approved_by', (select full_name from profiles where id = w.approved_by),
    'technician_id', w.technician_id, 'currency', o.currency, 'invoiced', o.status = 'confirmed',
    'total', case when o.status = 'confirmed' then o.total_amount
                  else coalesce((select sum(line_total) from order_items where order_id = o.id), 0) end,
    'due', case when o.status = 'confirmed' then greatest(o.total_amount - v_paid, 0) end,
    'paid', o.status = 'confirmed' and o.total_amount - v_paid <= 0.004,
    'customer', (select jsonb_build_object('name', c.name, 'phone', c.phone) from customers c where c.id = o.customer_id),
    'asset', (select jsonb_build_object('id', a.id, 'kind', a.kind, 'brand', a.brand, 'model', a.model, 'identifier', a.identifier,
                       'year', a.year, 'color', a.color,
                       'visits', (select count(*) from work_orders x where x.asset_id = a.id and x.id <> w.id and x.status <> 'cancelled'))
                from assets a where a.id = w.asset_id),
    'lines', (select coalesce(jsonb_agg(jsonb_build_object(
                'id', i.id, 'kind', i.item_kind, 'description', i.description, 'qty', i.qty,
                'price', i.unit_price, 'total', i.line_total) order by i.created_at), '[]'::jsonb)
                from order_items i where i.order_id = o.id));
end $$;

-- FUNCTION: wo_file_add(uuid, text, text)
CREATE FUNCTION public.wo_file_add(p_wo uuid, p_kind text, p_path text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype; v_id uuid; n int;
begin
  w := _wo_resolve(p_wo);
  if w.id is null then raise exception 'Orden inexistente'; end if;
  if not can_work_shop(w.branch_id) or not wo_visible(w) then raise exception 'PERM_DENIED'; end if;
  if w.status = 'cancelled' then raise exception 'WO_CLOSED'; end if;
  if p_kind not in ('photo', 'photo_out', 'signature') then raise exception 'Tipo inválido'; end if;
  if split_part(p_path, '/', 1) <> w.org_id::text or split_part(p_path, '/', 2) <> w.branch_id::text then raise exception 'Ruta inválida'; end if;
  select count(*) into n from work_order_files where work_order_id = w.id and kind = p_kind;
  if p_kind in ('photo', 'photo_out') and n >= 8 then raise exception 'WO_PHOTO_LIMIT'; end if;
  if p_kind = 'signature' then delete from work_order_files where work_order_id = w.id and kind = 'signature'; end if;
  insert into work_order_files (org_id, branch_id, work_order_id, kind, path, created_by)
  values (w.org_id, w.branch_id, w.id, p_kind, p_path, auth.uid()) returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: wo_files(uuid)
CREATE FUNCTION public.wo_files(p_wo uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype;
begin
  w := _wo_resolve(p_wo);
  if w.id is null or not (can_work_shop(w.branch_id) or branch_reader(w.branch_id) or org_reader(w.org_id)) then raise exception 'PERM_DENIED'; end if;
  return jsonb_build_object('org_id', w.org_id, 'branch_id', w.branch_id,
    'files', (select coalesce(jsonb_agg(jsonb_build_object('id', f.id, 'kind', f.kind, 'path', f.path, 'at', f.created_at) order by f.created_at), '[]'::jsonb)
                from work_order_files f where f.work_order_id = w.id));
end $$;

-- FUNCTION: wo_invoice(uuid)
CREATE FUNCTION public.wo_invoice(p_wo uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.invoice');
  if w.status <> 'done' then raise exception 'WO_NOT_DONE'; end if;
  if not exists (select 1 from order_items where order_id = w.order_id) then raise exception 'WO_NO_LINES'; end if;
  update orders set status = 'confirmed' where id = w.order_id and status = 'draft';
  if not found then raise exception 'La orden ya fue facturada'; end if;
end $$;

-- FUNCTION: wo_lookup(uuid, text)
CREATE FUNCTION public.wo_lookup(p_branch uuid, p_q text) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; q text := nullif(lower(trim(coalesce(p_q, ''))), ''); qd text;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_work_shop(b.id) then raise exception 'Sin permiso'; end if;
  if not has_perm('workshop.create', b.id) then raise exception 'PERM_DENIED'; end if;
  if q is null or length(q) < 2 then return '[]'::jsonb; end if;
  qd := nullif(regexp_replace(q, '\D', '', 'g'), '');
  return (select coalesce(jsonb_agg(x order by x->>'name'), '[]'::jsonb) from (
    select jsonb_build_object('id', c.id, 'name', c.name, 'phone', c.phone,
      'assets', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'kind', a.kind, 'brand', a.brand, 'model', a.model,
                   'identifier', a.identifier, 'year', a.year, 'color', a.color,
                   'visits', (select count(*) from work_orders w where w.asset_id = a.id and w.status <> 'cancelled'),
                   'last_odometer', (select coalesce(w.odometer_out, w.odometer) from work_orders w where w.asset_id = a.id
                                      and coalesce(w.odometer_out, w.odometer) is not null order by w.received_at desc limit 1))
                   order by a.created_at desc), '[]'::jsonb)
                   from assets a where a.customer_id = c.id and a.deleted_at is null)) as x
      from customers c
     where c.company_id = b.company_id and c.deleted_at is null and not c.is_walk_in and c.route_id is null
       and (lower(c.name) like '%' || q || '%'
            or (qd is not null and length(qd) >= 4 and regexp_replace(coalesce(c.phone, ''), '\D', '', 'g') like '%' || qd || '%')
            or exists (select 1 from assets a where a.customer_id = c.id and a.deleted_at is null
                        and (lower(coalesce(a.identifier, '')) like '%' || replace(q, ' ', '') || '%'
                             or lower(concat_ws(' ', a.brand, a.model)) like '%' || q || '%')))
     order by c.name limit 15) t);
end $$;

-- FUNCTION: wo_my_perms(uuid)
CREATE FUNCTION public.wo_my_perms(p_branch uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select jsonb_object_agg(replace(k, 'workshop.', ''), has_perm(k, p_branch))
    from unnest(array['workshop.create', 'workshop.assign', 'workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor',
                      'workshop.price', 'workshop.remove_line', 'workshop.quote', 'workshop.progress', 'workshop.view_all',
                      'workshop.invoice', 'workshop.deliver', 'workshop.deliver_unpaid', 'workshop.cancel']) k;
$$;

-- FUNCTION: wo_quote_sent(uuid)
CREATE FUNCTION public.wo_quote_sent(p_wo uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.quote');
  if not exists (select 1 from order_items where order_id = w.order_id) then raise exception 'WO_NO_LINES'; end if;
  if w.status = 'waiting_approval' then
    update work_orders set quote_sent_at = now(), updated_at = now() where id = w.id;
  else
    perform set_work_order_status(w.id, 'waiting_approval');
  end if;
end $$;

-- FUNCTION: wo_remove_line(uuid)
CREATE FUNCTION public.wo_remove_line(p_item uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare i order_items%rowtype; w work_orders%rowtype; v_status order_status;
begin
  select * into i from order_items where id = p_item;
  if not found then raise exception 'Ítem inexistente'; end if;
  w := _wo_for((select x.id from work_orders x where x.order_id = i.order_id), 'workshop.remove_line');
  select status into v_status from orders where id = i.order_id;
  if v_status <> 'draft' then raise exception 'La orden ya fue facturada'; end if;
  delete from order_items where id = i.id;
end $$;

-- FUNCTION: wo_set_diagnosis(uuid, text)
CREATE FUNCTION public.wo_set_diagnosis(p_wo uuid, p_diagnosis text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.diagnose');
  if w.status in ('delivered', 'cancelled') then raise exception 'WO_CLOSED'; end if;
  update work_orders set diagnosis = nullif(left(trim(coalesce(p_diagnosis, '')), 4000), ''), updated_at = now() where id = w.id;
  -- Al anotar el diagnóstico de una orden recién recibida, pasa a "Diagnóstico"
  if w.status = 'received' and nullif(trim(coalesce(p_diagnosis, '')), '') is not null then
    perform set_work_order_status(w.id, 'diagnosing');
  end if;
end $$;

-- FUNCTION: wo_set_line_price(uuid, numeric)
CREATE FUNCTION public.wo_set_line_price(p_item uuid, p_price numeric) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare i order_items%rowtype; w work_orders%rowtype; v_status order_status;
begin
  select * into i from order_items where id = p_item;
  if not found then raise exception 'Ítem inexistente'; end if;
  w := _wo_for((select x.id from work_orders x where x.order_id = i.order_id), 'workshop.price');
  select status into v_status from orders where id = i.order_id;
  if v_status <> 'draft' then raise exception 'La orden ya fue facturada'; end if;
  if p_price is null or p_price < 0 then raise exception 'Precio inválido'; end if;
  update order_items set unit_price = round(p_price, 2) where id = i.id;
end $$;

-- FUNCTION: wo_set_status(uuid, public.work_order_status)
CREATE FUNCTION public.wo_set_status(p_wo uuid, p_status public.work_order_status) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype;
begin
  if p_status not in ('diagnosing', 'waiting_parts', 'in_progress', 'done') then raise exception 'WO_BAD_STEP'; end if;
  w := _wo_for(p_wo, 'workshop.progress');
  perform set_work_order_status(w.id, p_status);
end $$;

-- FUNCTION: wo_set_technician(uuid, uuid)
CREATE FUNCTION public.wo_set_technician(p_wo uuid, p_technician uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.assign');
  if w.status in ('delivered', 'cancelled') then raise exception 'WO_CLOSED'; end if;
  if p_technician is not null then perform assert_staff(p_technician, w.branch_id, 'technician'); end if;
  update work_orders set technician_id = p_technician, updated_at = now() where id = w.id;
end $$;

-- FUNCTION: wo_visible(public.work_orders)
CREATE FUNCTION public.wo_visible(w public.work_orders) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select has_perm('workshop.view_all', w.branch_id)
      or w.technician_id = auth.uid()
      or (has_branch_role(w.branch_id, '{cashier}') and w.status in ('done', 'delivered'));
$$;

-- FUNCTION: workshop_board(uuid)
CREATE FUNCTION public.workshop_board(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not can_work_shop(p_branch) then raise exception 'Sin permiso'; end if;
  return jsonb_build_object(
    'perms', wo_my_perms(p_branch),
    'technicians', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.full_name) order by p.full_name), '[]'::jsonb)
                      from memberships m join profiles p on p.id = m.user_id
                     where m.branch_id = p_branch and m.role = 'technician' and m.is_active and m.deleted_at is null),
    'orders', (select coalesce(jsonb_agg(jsonb_build_object(
                 'id', w.id, 'status', w.status, 'problem', w.problem_reported, 'received_at', w.received_at,
                 'promised_at', w.promised_at, 'customer', c.name, 'phone', c.phone,
                 'asset', trim(concat_ws(' ', a.brand, a.model)), 'plate', a.identifier, 'kind', a.kind,
                 'technician', (select full_name from profiles where id = w.technician_id),
                 'total', coalesce((select sum(line_total) from order_items where order_id = o.id), 0),
                 'invoiced', o.status = 'confirmed',
                 'paid', o.status = 'confirmed' and o.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0) <= 0.004)
               order by w.received_at desc), '[]'::jsonb)
                 from work_orders w
                 join orders o on o.id = w.order_id
                 join customers c on c.id = o.customer_id
                 left join assets a on a.id = w.asset_id
                where w.branch_id = p_branch and wo_visible(w)
                  and (w.status not in ('delivered', 'cancelled') or w.updated_at > now() - interval '7 days'))
  );
end $$;

-- ======================================================================
-- Triggers
-- ======================================================================

-- TRIGGER: work_order_files cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.work_order_files FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: work_orders cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.work_orders FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: work_orders work_orders_audit
CREATE TRIGGER work_orders_audit AFTER INSERT OR DELETE OR UPDATE ON public.work_orders FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: work_orders work_orders_scope
CREATE TRIGGER work_orders_scope BEFORE INSERT OR UPDATE OF branch_id ON public.work_orders FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: work_orders work_orders_updated_at
CREATE TRIGGER work_orders_updated_at BEFORE UPDATE ON public.work_orders FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ======================================================================
-- Seguridad por fila (RLS)
-- ======================================================================

-- POLICY: work_orders wo_insert
CREATE POLICY wo_insert ON public.work_orders FOR INSERT TO authenticated WITH CHECK ((public.can_sell(branch_id) AND public.module_enabled(org_id, 'workshop'::text)));

-- POLICY: work_orders wo_read
CREATE POLICY wo_read ON public.work_orders FOR SELECT TO authenticated USING ((public.org_reader(org_id) OR public.branch_reader(branch_id) OR public.has_branch_role(branch_id, '{technician,cashier}'::public.app_role[])));

-- POLICY: work_orders wo_update
CREATE POLICY wo_update ON public.work_orders FOR UPDATE TO authenticated USING ((public.is_branch_manager(branch_id) OR (technician_id = ( SELECT auth.uid() AS uid)))) WITH CHECK ((public.is_branch_manager(branch_id) OR (technician_id = ( SELECT auth.uid() AS uid))));

-- POLICY: work_order_files wofiles_read
CREATE POLICY wofiles_read ON public.work_order_files FOR SELECT USING ((public.org_reader(org_id) OR public.branch_reader(branch_id) OR public.can_work_shop(branch_id)));

-- ROW SECURITY: work_order_files
ALTER TABLE public.work_order_files ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: work_orders
ALTER TABLE public.work_orders ENABLE ROW LEVEL SECURITY;

-- ======================================================================
-- Permisos (GRANT/REVOKE)
-- ======================================================================

-- ACL: TABLE work_orders
GRANT ALL ON TABLE public.work_orders TO authenticated;
GRANT ALL ON TABLE public.work_orders TO service_role;

-- ACL: FUNCTION _wo_resolve(p_wo uuid)
REVOKE ALL ON FUNCTION public._wo_resolve(p_wo uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._wo_resolve(p_wo uuid) TO service_role;

-- ACL: FUNCTION can_work_shop(p_branch uuid)
REVOKE ALL ON FUNCTION public.can_work_shop(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_work_shop(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.can_work_shop(p_branch uuid) TO service_role;

-- ACL: FUNCTION set_work_order_status(p_wo uuid, p_status public.work_order_status)
REVOKE ALL ON FUNCTION public.set_work_order_status(p_wo uuid, p_status public.work_order_status) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_work_order_status(p_wo uuid, p_status public.work_order_status) TO service_role;

-- ACL: FUNCTION wo_add_line(p_wo uuid, p_product uuid, p_description text, p_qty numeric, p_price numeric)
REVOKE ALL ON FUNCTION public.wo_add_line(p_wo uuid, p_product uuid, p_description text, p_qty numeric, p_price numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_add_line(p_wo uuid, p_product uuid, p_description text, p_qty numeric, p_price numeric) TO authenticated;
GRANT ALL ON FUNCTION public.wo_add_line(p_wo uuid, p_product uuid, p_description text, p_qty numeric, p_price numeric) TO service_role;

-- ACL: FUNCTION wo_approve(p_wo uuid, p_declined uuid[], p_note text, p_waiting_parts boolean)
REVOKE ALL ON FUNCTION public.wo_approve(p_wo uuid, p_declined uuid[], p_note text, p_waiting_parts boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_approve(p_wo uuid, p_declined uuid[], p_note text, p_waiting_parts boolean) TO authenticated;
GRANT ALL ON FUNCTION public.wo_approve(p_wo uuid, p_declined uuid[], p_note text, p_waiting_parts boolean) TO service_role;

-- ACL: FUNCTION wo_asset_history(p_asset uuid)
REVOKE ALL ON FUNCTION public.wo_asset_history(p_asset uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_asset_history(p_asset uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_asset_history(p_asset uuid) TO service_role;

-- ACL: FUNCTION wo_cancel(p_wo uuid)
REVOKE ALL ON FUNCTION public.wo_cancel(p_wo uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_cancel(p_wo uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_cancel(p_wo uuid) TO service_role;

-- ACL: FUNCTION wo_create(p_branch uuid, p_customer uuid, p_customer_name text, p_customer_phone text, p_asset uuid, p_kind public.asset_kind, p_brand text, p_model text, p_identifier text, p_year integer, p_color text, p_odometer integer, p_problem text, p_technician uuid, p_promised_at timestamp with time zone)
REVOKE ALL ON FUNCTION public.wo_create(p_branch uuid, p_customer uuid, p_customer_name text, p_customer_phone text, p_asset uuid, p_kind public.asset_kind, p_brand text, p_model text, p_identifier text, p_year integer, p_color text, p_odometer integer, p_problem text, p_technician uuid, p_promised_at timestamp with time zone) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_create(p_branch uuid, p_customer uuid, p_customer_name text, p_customer_phone text, p_asset uuid, p_kind public.asset_kind, p_brand text, p_model text, p_identifier text, p_year integer, p_color text, p_odometer integer, p_problem text, p_technician uuid, p_promised_at timestamp with time zone) TO authenticated;
GRANT ALL ON FUNCTION public.wo_create(p_branch uuid, p_customer uuid, p_customer_name text, p_customer_phone text, p_asset uuid, p_kind public.asset_kind, p_brand text, p_model text, p_identifier text, p_year integer, p_color text, p_odometer integer, p_problem text, p_technician uuid, p_promised_at timestamp with time zone) TO service_role;

-- ACL: FUNCTION wo_deliver(p_wo uuid, p_odometer_out integer, p_warranty_days integer)
REVOKE ALL ON FUNCTION public.wo_deliver(p_wo uuid, p_odometer_out integer, p_warranty_days integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_deliver(p_wo uuid, p_odometer_out integer, p_warranty_days integer) TO authenticated;
GRANT ALL ON FUNCTION public.wo_deliver(p_wo uuid, p_odometer_out integer, p_warranty_days integer) TO service_role;

-- ACL: FUNCTION wo_detail(p_wo uuid)
REVOKE ALL ON FUNCTION public.wo_detail(p_wo uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_detail(p_wo uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_detail(p_wo uuid) TO service_role;

-- ACL: FUNCTION wo_file_add(p_wo uuid, p_kind text, p_path text)
REVOKE ALL ON FUNCTION public.wo_file_add(p_wo uuid, p_kind text, p_path text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_file_add(p_wo uuid, p_kind text, p_path text) TO authenticated;
GRANT ALL ON FUNCTION public.wo_file_add(p_wo uuid, p_kind text, p_path text) TO service_role;

-- ACL: FUNCTION wo_files(p_wo uuid)
REVOKE ALL ON FUNCTION public.wo_files(p_wo uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_files(p_wo uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_files(p_wo uuid) TO service_role;

-- ACL: FUNCTION wo_invoice(p_wo uuid)
REVOKE ALL ON FUNCTION public.wo_invoice(p_wo uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_invoice(p_wo uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_invoice(p_wo uuid) TO service_role;

-- ACL: FUNCTION wo_lookup(p_branch uuid, p_q text)
REVOKE ALL ON FUNCTION public.wo_lookup(p_branch uuid, p_q text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_lookup(p_branch uuid, p_q text) TO authenticated;
GRANT ALL ON FUNCTION public.wo_lookup(p_branch uuid, p_q text) TO service_role;

-- ACL: FUNCTION wo_my_perms(p_branch uuid)
REVOKE ALL ON FUNCTION public.wo_my_perms(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_my_perms(p_branch uuid) TO service_role;

-- ACL: FUNCTION wo_quote_sent(p_wo uuid)
REVOKE ALL ON FUNCTION public.wo_quote_sent(p_wo uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_quote_sent(p_wo uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_quote_sent(p_wo uuid) TO service_role;

-- ACL: FUNCTION wo_remove_line(p_item uuid)
REVOKE ALL ON FUNCTION public.wo_remove_line(p_item uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_remove_line(p_item uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_remove_line(p_item uuid) TO service_role;

-- ACL: FUNCTION wo_set_diagnosis(p_wo uuid, p_diagnosis text)
REVOKE ALL ON FUNCTION public.wo_set_diagnosis(p_wo uuid, p_diagnosis text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_set_diagnosis(p_wo uuid, p_diagnosis text) TO authenticated;
GRANT ALL ON FUNCTION public.wo_set_diagnosis(p_wo uuid, p_diagnosis text) TO service_role;

-- ACL: FUNCTION wo_set_line_price(p_item uuid, p_price numeric)
REVOKE ALL ON FUNCTION public.wo_set_line_price(p_item uuid, p_price numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_set_line_price(p_item uuid, p_price numeric) TO authenticated;
GRANT ALL ON FUNCTION public.wo_set_line_price(p_item uuid, p_price numeric) TO service_role;

-- ACL: FUNCTION wo_set_status(p_wo uuid, p_status public.work_order_status)
REVOKE ALL ON FUNCTION public.wo_set_status(p_wo uuid, p_status public.work_order_status) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_set_status(p_wo uuid, p_status public.work_order_status) TO authenticated;
GRANT ALL ON FUNCTION public.wo_set_status(p_wo uuid, p_status public.work_order_status) TO service_role;

-- ACL: FUNCTION wo_set_technician(p_wo uuid, p_technician uuid)
REVOKE ALL ON FUNCTION public.wo_set_technician(p_wo uuid, p_technician uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_set_technician(p_wo uuid, p_technician uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_set_technician(p_wo uuid, p_technician uuid) TO service_role;

-- ACL: FUNCTION wo_visible(w public.work_orders)
REVOKE ALL ON FUNCTION public.wo_visible(w public.work_orders) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_visible(w public.work_orders) TO service_role;

-- ACL: FUNCTION workshop_board(p_branch uuid)
REVOKE ALL ON FUNCTION public.workshop_board(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.workshop_board(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.workshop_board(p_branch uuid) TO service_role;

-- ACL: TABLE work_order_files
GRANT ALL ON TABLE public.work_order_files TO authenticated;
GRANT ALL ON TABLE public.work_order_files TO service_role;
