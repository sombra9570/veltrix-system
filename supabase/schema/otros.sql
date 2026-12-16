-- Sin tema asignado (agregar en scripts/schema/temas.py)
-- Generado desde la base de datos real por scripts/schema/dividir.py. No editar a mano:
-- los cambios se hacen con una migración nueva en supabase/migrations/.

-- ======================================================================
-- Tablas
-- ======================================================================

-- TABLE: workshop_packages
CREATE TABLE public.workshop_packages (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    name text NOT NULL,
    labor_desc text,
    labor_price numeric(14,2) DEFAULT 0 NOT NULL,
    std_hours numeric(6,2),
    items jsonb DEFAULT '[]'::jsonb NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    brand text,
    model text,
    CONSTRAINT workshop_packages_labor_price_check CHECK ((labor_price >= (0)::numeric)),
    CONSTRAINT workshop_packages_model_needs_brand CHECK (((model IS NULL) OR (brand IS NOT NULL))),
    CONSTRAINT workshop_packages_std_hours_check CHECK ((std_hours >= (0)::numeric))
);

-- TABLE: business_events
CREATE TABLE public.business_events (
    id bigint NOT NULL,
    org_id uuid NOT NULL,
    branch_id uuid,
    kind text NOT NULL,
    ref_id uuid NOT NULL,
    actor_id uuid,
    payload jsonb DEFAULT '{}'::jsonb NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    attempts integer DEFAULT 0 NOT NULL,
    next_at timestamp with time zone DEFAULT now() NOT NULL,
    done_at timestamp with time zone,
    failed_at timestamp with time zone,
    last_error text,
    CONSTRAINT business_events_kind_check CHECK ((kind = ANY (ARRAY['sale_completed'::text, 'sale_cancelled'::text, 'payment_received'::text, 'payment_reversed'::text])))
);

-- TABLE: app_errors
CREATE TABLE public.app_errors (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    fingerprint text NOT NULL,
    source text NOT NULL,
    message text NOT NULL,
    detail text,
    path text,
    user_id uuid,
    release text,
    hits integer DEFAULT 1 NOT NULL,
    first_seen timestamp with time zone DEFAULT now() NOT NULL,
    last_seen timestamp with time zone DEFAULT now() NOT NULL,
    notified_at timestamp with time zone,
    CONSTRAINT app_errors_source_check CHECK ((source = ANY (ARRAY['pantalla'::text, 'servidor'::text, 'base'::text])))
);

-- SEQUENCE: business_events_id_seq
ALTER TABLE public.business_events ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.business_events_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);

-- TABLE: receipt_counters
CREATE TABLE public.receipt_counters (
    company_id uuid NOT NULL,
    kind text NOT NULL,
    last_no bigint DEFAULT 0 NOT NULL,
    CONSTRAINT receipt_counters_kind_check CHECK ((kind = ANY (ARRAY['sale'::text, 'payment'::text])))
);

-- TABLE: sale_units
CREATE TABLE public.sale_units (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    unit_id uuid NOT NULL,
    order_id uuid NOT NULL,
    order_item_id uuid NOT NULL,
    sold_at timestamp with time zone DEFAULT now() NOT NULL,
    warranty_until date,
    returned_at timestamp with time zone
);

-- TABLE: workshop_appointments
CREATE TABLE public.workshop_appointments (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    customer_id uuid,
    asset_id uuid,
    customer_name text NOT NULL,
    phone text,
    vehicle text,
    reason text,
    scheduled_at timestamp with time zone NOT NULL,
    status text DEFAULT 'scheduled'::text NOT NULL,
    work_order_id uuid,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT workshop_appointments_status_check CHECK ((status = ANY (ARRAY['scheduled'::text, 'arrived'::text, 'cancelled'::text, 'no_show'::text])))
);

-- TABLE: workshop_commission_payouts
CREATE TABLE public.workshop_commission_payouts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    user_id uuid NOT NULL,
    period_from date NOT NULL,
    period_to date NOT NULL,
    amount numeric(14,2) NOT NULL,
    cash_movement_id uuid,
    paid_by uuid,
    paid_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT workshop_commission_payouts_amount_check CHECK ((amount > (0)::numeric)),
    CONSTRAINT workshop_commission_payouts_check CHECK ((period_to >= period_from))
);

-- TABLE: workshop_tech_rates
CREATE TABLE public.workshop_tech_rates (
    branch_id uuid NOT NULL,
    user_id uuid NOT NULL,
    commission_pct numeric(5,2) DEFAULT 0 NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT workshop_tech_rates_commission_pct_check CHECK (((commission_pct >= (0)::numeric) AND (commission_pct <= (100)::numeric)))
);

-- ======================================================================
-- Restricciones e índices
-- ======================================================================

-- CONSTRAINT: app_errors app_errors_fingerprint_key
ALTER TABLE ONLY public.app_errors
    ADD CONSTRAINT app_errors_fingerprint_key UNIQUE (fingerprint);

-- CONSTRAINT: app_errors app_errors_pkey
ALTER TABLE ONLY public.app_errors
    ADD CONSTRAINT app_errors_pkey PRIMARY KEY (id);

-- CONSTRAINT: business_events business_events_pkey
ALTER TABLE ONLY public.business_events
    ADD CONSTRAINT business_events_pkey PRIMARY KEY (id);

-- CONSTRAINT: receipt_counters receipt_counters_pkey
ALTER TABLE ONLY public.receipt_counters
    ADD CONSTRAINT receipt_counters_pkey PRIMARY KEY (company_id, kind);

-- CONSTRAINT: sale_units sale_units_pkey
ALTER TABLE ONLY public.sale_units
    ADD CONSTRAINT sale_units_pkey PRIMARY KEY (id);

-- CONSTRAINT: workshop_appointments workshop_appointments_pkey
ALTER TABLE ONLY public.workshop_appointments
    ADD CONSTRAINT workshop_appointments_pkey PRIMARY KEY (id);

-- CONSTRAINT: workshop_commission_payouts workshop_commission_payouts_pkey
ALTER TABLE ONLY public.workshop_commission_payouts
    ADD CONSTRAINT workshop_commission_payouts_pkey PRIMARY KEY (id);

-- CONSTRAINT: workshop_packages workshop_packages_pkey
ALTER TABLE ONLY public.workshop_packages
    ADD CONSTRAINT workshop_packages_pkey PRIMARY KEY (id);

-- CONSTRAINT: workshop_tech_rates workshop_tech_rates_pkey
ALTER TABLE ONLY public.workshop_tech_rates
    ADD CONSTRAINT workshop_tech_rates_pkey PRIMARY KEY (branch_id, user_id);

-- INDEX: app_errors_first_seen
CREATE INDEX app_errors_first_seen ON public.app_errors USING btree (first_seen DESC);

-- INDEX: app_errors_last_seen
CREATE INDEX app_errors_last_seen ON public.app_errors USING btree (last_seen);

-- INDEX: business_events_org
CREATE INDEX business_events_org ON public.business_events USING btree (org_id, created_at);

-- INDEX: business_events_pending
CREATE INDEX business_events_pending ON public.business_events USING btree (next_at, id) WHERE ((done_at IS NULL) AND (failed_at IS NULL));

-- INDEX: sale_units_item
CREATE INDEX sale_units_item ON public.sale_units USING btree (order_item_id);

-- INDEX: sale_units_order
CREATE INDEX sale_units_order ON public.sale_units USING btree (order_id);

-- INDEX: sale_units_unit
CREATE INDEX sale_units_unit ON public.sale_units USING btree (unit_id, sold_at DESC);

-- INDEX: workshop_appointments_day_idx
CREATE INDEX workshop_appointments_day_idx ON public.workshop_appointments USING btree (branch_id, scheduled_at);

-- INDEX: workshop_commission_payouts_idx
CREATE INDEX workshop_commission_payouts_idx ON public.workshop_commission_payouts USING btree (branch_id, user_id, period_from);

-- INDEX: workshop_packages_company_idx
CREATE INDEX workshop_packages_company_idx ON public.workshop_packages USING btree (company_id) WHERE is_active;

-- FK CONSTRAINT: receipt_counters receipt_counters_company_id_fkey
ALTER TABLE ONLY public.receipt_counters
    ADD CONSTRAINT receipt_counters_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: sale_units sale_units_order_id_fkey
ALTER TABLE ONLY public.sale_units
    ADD CONSTRAINT sale_units_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id);

-- FK CONSTRAINT: sale_units sale_units_order_item_id_fkey
ALTER TABLE ONLY public.sale_units
    ADD CONSTRAINT sale_units_order_item_id_fkey FOREIGN KEY (order_item_id) REFERENCES public.order_items(id);

-- FK CONSTRAINT: sale_units sale_units_org_id_fkey
ALTER TABLE ONLY public.sale_units
    ADD CONSTRAINT sale_units_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id);

-- FK CONSTRAINT: sale_units sale_units_unit_id_fkey
ALTER TABLE ONLY public.sale_units
    ADD CONSTRAINT sale_units_unit_id_fkey FOREIGN KEY (unit_id) REFERENCES public.stock_units(id);

-- FK CONSTRAINT: workshop_appointments workshop_appointments_asset_id_fkey
ALTER TABLE ONLY public.workshop_appointments
    ADD CONSTRAINT workshop_appointments_asset_id_fkey FOREIGN KEY (asset_id) REFERENCES public.assets(id);

-- FK CONSTRAINT: workshop_appointments workshop_appointments_created_by_fkey
ALTER TABLE ONLY public.workshop_appointments
    ADD CONSTRAINT workshop_appointments_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: workshop_appointments workshop_appointments_customer_id_fkey
ALTER TABLE ONLY public.workshop_appointments
    ADD CONSTRAINT workshop_appointments_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES public.customers(id);

-- FK CONSTRAINT: workshop_appointments workshop_appointments_work_order_id_fkey
ALTER TABLE ONLY public.workshop_appointments
    ADD CONSTRAINT workshop_appointments_work_order_id_fkey FOREIGN KEY (work_order_id) REFERENCES public.work_orders(id);

-- FK CONSTRAINT: workshop_commission_payouts workshop_commission_payouts_branch_id_fkey
ALTER TABLE ONLY public.workshop_commission_payouts
    ADD CONSTRAINT workshop_commission_payouts_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: workshop_commission_payouts workshop_commission_payouts_cash_movement_id_fkey
ALTER TABLE ONLY public.workshop_commission_payouts
    ADD CONSTRAINT workshop_commission_payouts_cash_movement_id_fkey FOREIGN KEY (cash_movement_id) REFERENCES public.cash_movements(id);

-- FK CONSTRAINT: workshop_commission_payouts workshop_commission_payouts_paid_by_fkey
ALTER TABLE ONLY public.workshop_commission_payouts
    ADD CONSTRAINT workshop_commission_payouts_paid_by_fkey FOREIGN KEY (paid_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: workshop_commission_payouts workshop_commission_payouts_user_id_fkey
ALTER TABLE ONLY public.workshop_commission_payouts
    ADD CONSTRAINT workshop_commission_payouts_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id);

-- FK CONSTRAINT: workshop_packages workshop_packages_company_id_fkey
ALTER TABLE ONLY public.workshop_packages
    ADD CONSTRAINT workshop_packages_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id);

-- FK CONSTRAINT: workshop_packages workshop_packages_created_by_fkey
ALTER TABLE ONLY public.workshop_packages
    ADD CONSTRAINT workshop_packages_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: workshop_tech_rates workshop_tech_rates_branch_id_fkey
ALTER TABLE ONLY public.workshop_tech_rates
    ADD CONSTRAINT workshop_tech_rates_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: workshop_tech_rates workshop_tech_rates_user_id_fkey
ALTER TABLE ONLY public.workshop_tech_rates
    ADD CONSTRAINT workshop_tech_rates_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id);

-- ======================================================================
-- Funciones
-- ======================================================================

-- FUNCTION: _imei_valid(text)
CREATE FUNCTION public._imei_valid(p text) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $_$
  select coalesce(p ~ '^\d{15}$', false) and (
    select sum(case when i % 2 = 1 then (d * 2) / 10 + (d * 2) % 10 else d end) % 10 = 0
      from (select substr(reverse(p), i + 1, 1)::int as d, i from generate_series(0, 14) i) x);
$_$;

-- FUNCTION: _item_warranty(uuid)
CREATE FUNCTION public._item_warranty(p_item uuid) RETURNS date
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select max(warranty_until) from sale_units where order_item_id = p_item and returned_at is null;
$$;

-- FUNCTION: _norm_label(text)
CREATE FUNCTION public._norm_label(p text) RETURNS text
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select nullif(lower(regexp_replace(trim(coalesce(p, '')), '\s+', ' ', 'g')), '')
$$;

-- FUNCTION: _receive_purchase(uuid)
CREATE FUNCTION public._receive_purchase(p_purchase uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare pu purchases%rowtype; it record; v_total numeric; v_onhand numeric; v_cost numeric; v_terms int;
begin
  select * into pu from purchases where id = p_purchase for update;
  if not found or pu.status <> 'draft' then raise exception 'Compra inexistente o ya recibida'; end if;
  select coalesce(sum(line_total), 0) into v_total from purchase_items where purchase_id = pu.id;
  if v_total <= 0 then raise exception 'La compra no tiene ítems'; end if;
  for it in select product_id, qty, unit_cost from purchase_items where purchase_id = pu.id loop
    -- Costo promedio ponderado de la empresa
    select coalesce(sum(sl.qty), 0) into v_onhand
      from stock_levels sl join warehouses w on w.id = sl.warehouse_id
     where sl.product_id = it.product_id and w.company_id = pu.company_id and sl.qty > 0;
    select cost into v_cost from products where id = it.product_id;
    update products set cost = round((v_onhand * v_cost + it.qty * it.unit_cost) / (v_onhand + it.qty), 4), track_stock = true
     where id = it.product_id;
    perform post_stock(pu.branch_id, pu.warehouse_id, it.product_id, it.qty, 'purchase', it.unit_cost, 'purchases', pu.id);
  end loop;
  select payment_terms_days into v_terms from suppliers where id = pu.supplier_id;
  update purchases set status = 'received', received_at = now(), total_amount = v_total,
         due_date = coalesce(due_date, current_date + v_terms), updated_at = now()
   where id = pu.id;
end $$;


SET default_tablespace = '';

SET default_table_access_method = heap;

-- FUNCTION: _stock_receive(uuid, uuid, jsonb, text, integer)
CREATE FUNCTION public._stock_receive(p_branch uuid, p_supplier uuid, p_items jsonb, p_doc_ref text, p_due_days integer) RETURNS numeric
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_wh uuid; v_cur char(3); it jsonb; v_pid uuid; v_qty numeric; v_cost numeric;
        v_total numeric := 0; v_purchase uuid; v_onhand numeric; v_old numeric; v_ref uuid := gen_random_uuid();
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found then raise exception 'Sucursal inexistente'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'Agregue productos';
  end if;
  if jsonb_array_length(p_items) > 200 then raise exception 'Demasiados ítems'; end if;
  select base_currency into v_cur from companies where id = b.company_id;
  v_wh := ensure_default_warehouse(b.id);

  for it in select * from jsonb_array_elements(p_items) loop
    v_pid := (it->>'product_id')::uuid; v_qty := (it->>'qty')::numeric; v_cost := coalesce((it->>'cost')::numeric, 0);
    if v_qty is null or v_qty <= 0 or v_cost < 0 then raise exception 'Cantidad o costo inválido'; end if;
    if not exists (select 1 from products where id = v_pid and company_id = b.company_id and deleted_at is null
                     and product_type in ('good', 'ingredient')) then
      raise exception 'Producto inválido';
    end if;
  end loop;

  if p_supplier is not null then
    if not org_has_module(b.org_id, 'purchasing') then raise exception 'MODULE_PURCHASING'; end if;
    if not exists (select 1 from suppliers where id = p_supplier and company_id = b.company_id and deleted_at is null) then
      raise exception 'Proveedor inválido';
    end if;
    insert into purchases (org_id, company_id, branch_id, supplier_id, warehouse_id, currency, supplier_doc_ref, due_date, created_by)
    values (b.org_id, b.company_id, b.id, p_supplier, v_wh, v_cur, nullif(trim(coalesce(p_doc_ref, '')), ''),
            case when p_due_days is not null then current_date + greatest(p_due_days, 0) end, auth.uid())
    returning id into v_purchase;
    insert into purchase_items (org_id, purchase_id, product_id, qty, unit_cost)
    select b.org_id, v_purchase, (x->>'product_id')::uuid, (x->>'qty')::numeric, coalesce((x->>'cost')::numeric, 0)
      from jsonb_array_elements(p_items) x;
    -- El vencimiento de cada producto viaja a los lotes que crea la recepción
    perform set_config('veltrix.lot_expiries',
      coalesce((select jsonb_object_agg(x->>'product_id', x->>'expires')::text
                  from jsonb_array_elements(p_items) x
                 where nullif(trim(coalesce(x->>'expires', '')), '') is not null), ''), true);
    perform _receive_purchase(v_purchase);
    perform set_config('veltrix.lot_expiries', '', true);
    select total_amount into v_total from purchases where id = v_purchase;
    return v_total;
  end if;

  for it in select * from jsonb_array_elements(p_items) loop
    v_pid := (it->>'product_id')::uuid; v_qty := (it->>'qty')::numeric; v_cost := coalesce((it->>'cost')::numeric, 0);
    select coalesce(sum(sl.qty), 0) into v_onhand
      from stock_levels sl join warehouses w on w.id = sl.warehouse_id
     where sl.product_id = v_pid and w.company_id = b.company_id and sl.qty > 0;
    select cost into v_old from products where id = v_pid;
    update products
       set cost = case when v_cost > 0 then round((v_onhand * v_old + v_qty * v_cost) / (v_onhand + v_qty), 4) else cost end,
           track_stock = true, updated_at = now()
     where id = v_pid;
    perform set_config('veltrix.lot_expiry', coalesce(nullif(trim(it->>'expires'), ''), ''), true);
    perform post_stock(b.id, v_wh, v_pid, v_qty, 'purchase', v_cost, 'manual_entry', v_ref,
                       nullif(left(trim(coalesce(p_doc_ref, '')), 120), ''));
    perform set_config('veltrix.lot_expiry', '', true);
    v_total := v_total + round(v_qty * v_cost, 2);
  end loop;
  return v_total;
end $$;

-- FUNCTION: _unit_label(text)
CREATE FUNCTION public._unit_label(p_identifier text) RETURNS text
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case when _imei_valid(p_identifier) then 'IMEI ' else 'S/N ' end || p_identifier;
$$;

-- FUNCTION: _units_branch(uuid, text)
CREATE FUNCTION public._units_branch(p_branch uuid, p_perm text) RETURNS public.branches
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_work_shop(b.id) then raise exception 'Sin permiso'; end if;
  if _workshop_profile(b.company_id) <> 'devices' then raise exception 'UNITS_PROFILE'; end if;
  if not has_perm(p_perm, b.id) then raise exception 'PERM_DENIED'; end if;
  return b;
end $$;

-- FUNCTION: _units_match()
CREATE FUNCTION public._units_match() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_level numeric; v_units integer; v_name text;
begin
  select name into v_name from products where id = new.product_id and serialized;
  if v_name is null then return null; end if;
  select coalesce(sum(qty), 0) into v_level from stock_levels where warehouse_id = new.warehouse_id and product_id = new.product_id;
  select count(*) into v_units from stock_units where warehouse_id = new.warehouse_id and product_id = new.product_id and status = 'in_stock';
  if v_level <> v_units then raise exception 'UNITS_REQUIRED:%', v_name; end if;
  return null;
end $$;

-- FUNCTION: _units_sell(uuid, jsonb)
CREATE FUNCTION public._units_sell(p_item uuid, p_units jsonb) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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
  select count(*), string_agg(_unit_label(identifier), ', ' order by identifier) into v_n, v_label
    from stock_units where id = any(v_ids) and product_id = pr.id and warehouse_id = v_wh and status = 'in_stock';
  if v_n <> cardinality(v_ids) then raise exception 'UNIT_NOT_AVAILABLE'; end if;
  v_until := case when pr.warranty_days > 0 then branch_today(o.branch_id) + pr.warranty_days end;
  update stock_units set status = 'sold', updated_at = now() where id = any(v_ids);
  insert into sale_units (org_id, unit_id, order_id, order_item_id, warranty_until)
  select o.org_id, u, o.id, it.id, v_until from unnest(v_ids) u;
  update order_items set description = left(description || ' · ' || v_label, 1000) where id = it.id;
end $$;

-- FUNCTION: _wo_assert_lines_open(public.work_orders)
CREATE FUNCTION public._wo_assert_lines_open(w public.work_orders) RETURNS void
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if w.status in ('delivered', 'cancelled') or w.declined_at is not null then raise exception 'WO_CLOSED'; end if;
  if exists (select 1 from orders where id = w.order_id and status <> 'draft') then raise exception 'La orden ya fue facturada'; end if;
end $$;

-- FUNCTION: _wo_cancel(public.work_orders)
CREATE FUNCTION public._wo_cancel(w public.work_orders) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare p payments%rowtype; v_late boolean;
begin
  perform set_work_order_status(w.id, 'cancelled');
  for p in select py.* from work_order_advances a join payments py on py.id = a.payment_id
            where a.work_order_id = w.id and not exists (select 1 from payments r where r.reverses_payment_id = py.id) loop
    v_late := exists (select 1 from register_shifts where id = p.shift_id and status <> 'open');
    insert into payments (branch_id, customer_id, origin_type, shift_id, collected_by, method, amount, currency,
                          custody_status, reverses_payment_id, needs_review, review_note, collected_at)
    values (p.branch_id, p.customer_id, p.origin_type, p.shift_id, auth.uid(), p.method, -p.amount, p.currency,
            p.custody_status, p.id, v_late,
            case when v_late then 'Devolución de adelanto de taller después del cierre de caja' end, now());
  end loop;
  update orders set status = 'cancelled' where id = w.order_id and status = 'draft';
end $$;

-- FUNCTION: _wo_check_advance(uuid)
CREATE FUNCTION public._wo_check_advance(p_wo uuid) RETURNS void
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if wo_advance_total(p_wo) > coalesce((select sum(i.line_total) from order_items i join work_orders w on w.order_id = i.order_id where w.id = p_wo), 0) + 0.004 then
    raise exception 'WO_ADVANCE_EXCEEDS';
  end if;
end $$;

-- FUNCTION: _wo_clock_stop(uuid, uuid)
CREATE FUNCTION public._wo_clock_stop(p_wo uuid, p_user uuid) RETURNS void
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  update work_order_time set ended_at = now()
   where ended_at is null and (p_wo is null or work_order_id = p_wo) and (p_user is null or user_id = p_user);
$$;

-- FUNCTION: _wo_for(uuid, text)
CREATE FUNCTION public._wo_for(p_wo uuid, p_perm text) RETURNS public.work_orders
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype;
begin
  select * into w from work_orders where id = p_wo;
  if not found then raise exception 'Orden inexistente'; end if;
  if not can_work_shop(w.branch_id) or not wo_visible(w) then raise exception 'Sin permiso'; end if;
  if p_perm is not null and not has_perm(p_perm, w.branch_id) then raise exception 'PERM_DENIED'; end if;
  return w;
end $$;

-- FUNCTION: _wo_identifier(text, uuid, text)
CREATE FUNCTION public._wo_identifier(p_ident text, p_company uuid, p_kind text) RETURNS text
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $_$
declare v text := upper(regexp_replace(trim(coalesce(p_ident, '')), '\s+', '', 'g')); n text;
begin
  if v = '' then return null; end if;
  if p_kind = 'device' and _workshop_profile(p_company) = 'devices' then
    n := regexp_replace(v, '[-./]', '', 'g');
    if n ~ '^\d+$' then
      if not _imei_valid(n) then raise exception 'WO_IMEI'; end if;
      return n;
    end if;
  end if;
  return v;
end $_$;

-- FUNCTION: _wo_insert_line(public.work_orders, uuid, text, numeric, numeric, numeric)
CREATE FUNCTION public._wo_insert_line(w public.work_orders, p_product uuid, p_description text, p_qty numeric, p_price numeric, p_std_hours numeric DEFAULT NULL::numeric) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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
end $$;

-- FUNCTION: _wo_inspection_decide(uuid, boolean)
CREATE FUNCTION public._wo_inspection_decide(p_id uuid, p_approve boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare i work_order_inspections%rowtype; w work_orders%rowtype; v_line uuid;
begin
  select * into i from work_order_inspections where id = p_id for update;
  if not found or i.status = 'green' or i.decision is not null then raise exception 'WO_BAD_STEP'; end if;
  select * into w from work_orders where id = i.work_order_id;
  if p_approve and coalesce(i.estimate, 0) > 0 then
    v_line := _wo_insert_line(w, null, concat_ws(': ', i.item, i.note), 1, i.estimate);
  end if;
  update work_order_inspections set decision = case when p_approve then 'approved' else 'declined' end,
         decided_at = now(), decided_by = auth.uid(), line_id = v_line, updated_at = now()
   where id = i.id;
end $$;

-- FUNCTION: _wo_package_fit(public.workshop_packages, public.assets)
CREATE FUNCTION public._wo_package_fit(k public.workshop_packages, a public.assets) RETURNS integer
    LANGUAGE sql STABLE
    SET search_path TO 'public'
    AS $$
  select case
    when k.brand is null then 1
    when a.id is null or _norm_label(a.brand) is null then 0
    when _norm_label(k.brand) <> _norm_label(a.brand) then 0
    when k.model is null then 2
    when _norm_label(k.model) = _norm_label(a.model) then 3
    else 0 end
$$;

-- FUNCTION: _wo_package_json(public.workshop_packages)
CREATE FUNCTION public._wo_package_json(k public.workshop_packages) RETURNS jsonb
    LANGUAGE sql STABLE
    SET search_path TO 'public'
    AS $$
  select jsonb_build_object('id', k.id, 'name', k.name, 'brand', k.brand, 'model', k.model,
    'labor_desc', k.labor_desc, 'labor_price', k.labor_price, 'std_hours', k.std_hours,
    'items', (select coalesce(jsonb_agg(jsonb_build_object('product_id', p.id, 'name', p.name, 'qty', (x->>'qty')::numeric,
                'price', p.unit_price)), '[]'::jsonb)
                from jsonb_array_elements(k.items) x join products p on p.id = (x->>'product_id')::uuid and p.deleted_at is null),
    'total', k.labor_price + coalesce((select sum(p.unit_price * (x->>'qty')::numeric) from jsonb_array_elements(k.items) x
                                         join products p on p.id = (x->>'product_id')::uuid and p.deleted_at is null), 0))
$$;

-- FUNCTION: _workshop_kinds(uuid)
CREATE FUNCTION public._workshop_kinds(p_company uuid) RETURNS text[]
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case when _workshop_profile(p_company) = 'automotive'
    then array['vehicle', 'pickup', 'suv', 'motorcycle', 'truck', 'dump_truck', 'bus', 'minibus']
    else array['device', 'equipment', 'other'] end;
$$;

-- FUNCTION: _workshop_profile(uuid)
CREATE FUNCTION public._workshop_profile(p_company uuid) RETURNS text
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case
    when 'mechanic' = any(c.business_categories) then 'automotive'
    when 'tech_repair' = any(c.business_categories) then 'devices'
    else 'general' end
    from companies c where c.id = p_company;
$$;

-- FUNCTION: app_errors_cleanup()
CREATE FUNCTION public.app_errors_cleanup() RETURNS void
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  delete from app_errors where last_seen < now() - interval '90 days';
$$;

-- FUNCTION: business_events_cleanup()
CREATE FUNCTION public.business_events_cleanup() RETURNS void
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  delete from business_events where coalesce(done_at, failed_at) < now() - interval '90 days';
  delete from cron.job_run_details where end_time < now() - interval '7 days';
$$;

-- FUNCTION: can_dispatch(uuid)
CREATE FUNCTION public.can_dispatch(p_branch uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select can_stock(p_branch) or has_branch_role(p_branch, '{delivery}');
$$;

-- FUNCTION: can_handle_company_customers(uuid)
CREATE FUNCTION public.can_handle_company_customers(p_company uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (select 1 from branches b where b.company_id = p_company and b.deleted_at is null and can_handle_customers(b.id));
$$;

-- FUNCTION: can_read_company_customers(uuid)
CREATE FUNCTION public.can_read_company_customers(p_company uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (select 1 from branches b where b.company_id = p_company and b.deleted_at is null and can_read_customers(b.id));
$$;

-- FUNCTION: check_sale_type(uuid, public.order_type, uuid)
CREATE FUNCTION public.check_sale_type(p_branch uuid, p_type public.order_type, p_customer uuid) RETURNS void
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_company uuid;
begin
  select company_id into v_company from branches where id = p_branch;
  if p_type = 'field_presale' then
    if not 'distribution' = any(company_modules(v_company)) or not has_perm('sales.presale', p_branch) then
      raise exception 'PRESALE_OFF';
    end if;
    if p_customer is null or exists (select 1 from customers where id = p_customer and is_walk_in) then
      raise exception 'PRESALE_CUSTOMER';
    end if;
  elsif p_type = 'counter' then
    if 'distribution' = any(company_modules(v_company)) and not has_perm('sales.van_sale', p_branch) then
      raise exception 'VAN_SALE_OFF';
    end if;
  else
    raise exception 'Tipo de venta inválido';
  end if;
end $$;

-- FUNCTION: companies_inv_format()
CREATE FUNCTION public.companies_inv_format() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
begin
  if tg_op = 'UPDATE' and new.business_categories is not distinct from old.business_categories then return new; end if;
  -- Solo si la empresa aún no eligió formato y no tiene movimientos de inventario
  if new.inv_costing = 'avg' and not new.inv_lots
     and exists (select 1 from unnest(coalesce(new.business_categories, '{}')) c where inv_perishable(c))
     and (tg_op = 'INSERT' or not exists (select 1 from stock_movements s where s.company_id = new.id)) then
    new.inv_costing := 'fifo';
    new.inv_lots := true;
  end if;
  return new;
end $$;

-- FUNCTION: company_invoicing(uuid)
CREATE FUNCTION public.company_invoicing(p_org uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_org_owner(p_org) then raise exception 'PERM_DENIED'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.legal_name, 'on', c.invoicing_enabled)
                                    order by c.created_at), '[]'::jsonb)
            from companies c where c.org_id = p_org and c.deleted_at is null);
end $$;

-- FUNCTION: days_late(date, date)
CREATE FUNCTION public.days_late(p_due date, p_today date) RETURNS integer
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  -- Días desde el vencimiento hasta hoy, sin contar los domingos (0 si todavía no vence)
  select count(*)::integer
    from generate_series(p_due + 1, p_today, interval '1 day') d
   where extract(isodow from d) <> 7;
$$;

-- FUNCTION: distribution_offered_keys(text)
CREATE FUNCTION public.distribution_offered_keys(p_role text) RETURNS text[]
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case when p_role in ('vendor', 'supervisor', 'manager') then distribution_perm_keys() else '{}'::text[] end;
$$;

-- FUNCTION: distribution_perm_keys()
CREATE FUNCTION public.distribution_perm_keys() RETURNS text[]
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select array['sales.presale', 'sales.van_sale'];
$$;

-- FUNCTION: emit_order_event()
CREATE FUNCTION public.emit_order_event() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_kind text;
begin
  if new.status = 'confirmed' then v_kind := 'sale_completed';
  elsif old.status = 'confirmed' and new.status = 'cancelled' then v_kind := 'sale_cancelled';
  else return null; end if;
  insert into business_events (org_id, branch_id, kind, ref_id, actor_id, payload)
  values (new.org_id, new.branch_id, v_kind, new.id, auth.uid(),
          jsonb_build_object('customer_id', new.customer_id, 'total', new.total_amount, 'currency', new.currency,
                             'condition', new.payment_condition, 'type', new.order_type, 'ticket', new.ticket_no,
                             'route_id', new.route_id,
                             'cascade', coalesce(current_setting('veltrix.cascade_delete', true), '') = '1'));
  return null;
end $$;

-- FUNCTION: emit_payment_event()
CREATE FUNCTION public.emit_payment_event() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  insert into business_events (org_id, branch_id, kind, ref_id, actor_id, payload)
  values (new.org_id, new.branch_id,
          case when new.reverses_payment_id is null then 'payment_received' else 'payment_reversed' end,
          new.id, auth.uid(),
          jsonb_build_object('customer_id', new.customer_id, 'amount', new.amount, 'currency', new.currency,
                             'method', new.method, 'origin', new.origin_type, 'route_id', new.route_id,
                             'shift_id', new.shift_id, 'reverses', new.reverses_payment_id,
                             'cascade', coalesce(current_setting('veltrix.cascade_delete', true), '') = '1'));
  return null;
end $$;

-- FUNCTION: fits_whole_installments(uuid, uuid, numeric)
CREATE FUNCTION public.fits_whole_installments(p_customer uuid, p_order uuid, p_amount numeric) RETURNS boolean
    LANGUAGE sql STABLE
    SET search_path TO 'public'
    AS $$
  select exists (
    select 1 from (
      select sum(i.amount) over (order by i.due_date, o.created_at, i.number rows between unbounded preceding and current row) as acc
        from installments i join orders o on o.id = i.order_id
       where o.customer_id = p_customer and o.status = 'confirmed'
         and o.approval_status in ('auto_approved', 'approved')
         and (p_order is null or o.id = p_order)
         and i.amount - installment_paid(i.id) > 0
    ) q
    where abs(q.acc - p_amount) < 0.005);
$$;

-- FUNCTION: handle_business_event(public.business_events)
CREATE FUNCTION public.handle_business_event(e public.business_events) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_route uuid := (e.payload->>'route_id')::uuid; v_amount numeric := (e.payload->>'amount')::numeric;
begin
  if e.kind in ('payment_received', 'payment_reversed') then
    -- Aviso al cobrador cuando el administrador o el gerente toca cobros de su ruta
    if v_route is not null and not coalesce((e.payload->>'cascade')::boolean, false) then
      if e.kind = 'payment_received' then
        perform route_activity_notice(v_route, 'registró un cobro de ' || money_txt(v_amount) || ' a ' || cust_name((e.payload->>'customer_id')::uuid) || '.', e.actor_id);
      else
        perform route_activity_notice(v_route, 'borró un cobro de ' || money_txt(abs(v_amount)) || ' de ' || cust_name((e.payload->>'customer_id')::uuid) || '.', e.actor_id);
      end if;
    end if;
  end if;
end $$;

-- FUNCTION: my_open_shift()
CREATE FUNCTION public.my_open_shift() RETURNS public.register_shifts
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select s.* from register_shifts s
   where s.cashier_id = auth.uid() and s.status = 'open'
     and s.org_id = (select p.org_id from profiles p where p.id = auth.uid());
$$;

-- FUNCTION: my_workshop_profile()
CREATE FUNCTION public.my_workshop_profile() RETURNS text
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select _workshop_profile(c.id) from companies c
   where c.org_id = (select org_id from profiles where id = auth.uid()) and c.deleted_at is null
   order by c.created_at limit 1;
$$;

-- FUNCTION: next_receipt_no(uuid, text)
CREATE FUNCTION public.next_receipt_no(p_company uuid, p_kind text) RETURNS bigint
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  insert into receipt_counters as rc (company_id, kind, last_no) values (p_company, p_kind, 1)
  on conflict (company_id, kind) do update set last_no = rc.last_no + 1
  returning last_no;
$$;

-- FUNCTION: phone_key(text)
CREATE FUNCTION public.phone_key(p_phone text) RETURNS text
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case when length(d) >= 8 then right(d, 8) when length(d) > 0 then d end
    from (select regexp_replace(coalesce(p_phone, ''), '\D', '', 'g') d) x
$$;

-- FUNCTION: price_seen_values(uuid, text, uuid, text, numeric, timestamp with time zone)
CREATE FUNCTION public.price_seen_values(p_org uuid, p_table text, p_row uuid, p_col text, p_current numeric, p_since timestamp with time zone) RETURNS numeric[]
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select array_agg(distinct v) from (
    select p_current as v
    union all
    select (a.old_data->>p_col)::numeric from audit_log a
     where a.org_id = p_org and a.created_at >= p_since and a.table_name = p_table and a.row_id = p_row
       and a.action = 'UPDATE' and a.old_data ? p_col
    union all
    select (a.new_data->>p_col)::numeric from audit_log a
     where a.org_id = p_org and a.created_at >= p_since and a.table_name = p_table and a.row_id = p_row
       and a.action = 'UPDATE' and a.new_data ? p_col
  ) x where v is not null
$$;

-- FUNCTION: process_business_events(integer)
CREATE FUNCTION public.process_business_events(p_limit integer DEFAULT 200) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare e business_events%rowtype; v_err text; v_n int := 0;
begin
  for e in
    select * from business_events
     where done_at is null and failed_at is null and next_at <= now()
     order by next_at, id limit p_limit
     for update skip locked
  loop
    begin
      perform handle_business_event(e);
      update business_events set done_at = now(), attempts = attempts + 1, last_error = null where id = e.id;
      v_n := v_n + 1;
    exception when others then
      get stacked diagnostics v_err = message_text;
      if e.attempts + 1 >= 8 then
        update business_events set attempts = attempts + 1, last_error = left(v_err, 1000), failed_at = now() where id = e.id;
        perform report_app_error('base', 'Evento sin atender: ' || e.kind, left(v_err, 1000) || ' · evento ' || e.id);
      else
        update business_events set attempts = attempts + 1, last_error = left(v_err, 1000),
               next_at = now() + make_interval(mins => least(power(2, e.attempts)::int, 60))
         where id = e.id;
      end if;
    end;
  end loop;
  return v_n;
end $$;

-- FUNCTION: public_workshop_screen(text)
CREATE FUNCTION public.public_workshop_screen(p_token text) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select (select jsonb_build_object('name', b.name,
    'orders', (select coalesce(jsonb_agg(jsonb_build_object('no', upper(left(w.id::text, 8)), 'status', w.status,
                 'asset', trim(concat_ws(' ', a.brand, a.model)), 'plate', a.identifier,
                 'technician', (select split_part(full_name, ' ', 1) from profiles where id = w.technician_id),
                 'promised_at', w.promised_at) order by w.received_at), '[]'::jsonb)
                 from work_orders w left join assets a on a.id = w.asset_id
                where w.branch_id = b.id and w.status not in ('delivered', 'cancelled')))
    from branches b where b.screen_token = p_token and b.deleted_at is null and length(p_token) >= 20);
$$;

-- FUNCTION: set_company_invoicing(uuid, boolean)
CREATE FUNCTION public.set_company_invoicing(p_company uuid, p_on boolean) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_org uuid;
begin
  select org_id into v_org from companies where id = p_company and deleted_at is null;
  if v_org is null or not is_org_owner(v_org) then raise exception 'PERM_DENIED'; end if;
  update companies set invoicing_enabled = coalesce(p_on, false) where id = p_company;
  return company_invoicing(v_org);
end $$;

-- FUNCTION: set_order_receipt_no()
CREATE FUNCTION public.set_order_receipt_no() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if new.receipt_no is null and new.status = 'confirmed' and new.order_type <> 'loan'
     and (tg_op = 'INSERT' or old.status is distinct from 'confirmed') then
    new.receipt_no := next_receipt_no((select company_id from branches where id = new.branch_id), 'sale');
  end if;
  return new;
end $$;

-- FUNCTION: set_payment_receipt_no()
CREATE FUNCTION public.set_payment_receipt_no() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if new.receipt_no is null and new.reverses_payment_id is null then
    new.receipt_no := next_receipt_no((select company_id from branches where id = new.branch_id), 'payment');
  end if;
  return new;
end $$;

-- FUNCTION: units_list(uuid, text)
CREATE FUNCTION public.units_list(p_branch uuid, p_search text) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_wh uuid; q text := nullif(trim(coalesce(p_search, '')), ''); v_cost boolean; v_today date;
begin
  b := _units_branch(p_branch, 'workshop.units_view');
  v_wh := default_warehouse(b.id);
  v_cost := is_branch_manager(b.id);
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
          'received_at', u.received_at, 'cost', case when v_cost then u.cost end,
          'sale', (select jsonb_build_object('at', s.sold_at, 'until', s.warranty_until,
                     'active', s.warranty_until is not null and s.warranty_until >= v_today,
                     'customer', (select case when c.is_walk_in then null else c.name end from orders o join customers c on c.id = o.customer_id where o.id = s.order_id),
                     'receipt_no', (select o.receipt_no from orders o where o.id = s.order_id))
                   from sale_units s where s.unit_id = u.id and s.returned_at is null order by s.sold_at desc limit 1)) j
        from stock_units u join products p on p.id = u.product_id
       where u.branch_id = b.id
         and (q is null or u.identifier ilike '%' || regexp_replace(upper(q), '[\s\-./]', '', 'g') || '%' or p.name ilike '%' || q || '%')
       order by u.received_at desc limit 200) x));
end $$;

-- FUNCTION: units_product_setup(uuid, uuid, boolean, integer)
CREATE FUNCTION public.units_product_setup(p_branch uuid, p_product uuid, p_serialized boolean, p_warranty_days integer) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; pr products%rowtype;
begin
  b := _units_branch(p_branch, 'workshop.units_setup');
  select * into pr from products where id = p_product and company_id = b.company_id and deleted_at is null for update;
  if not found then raise exception 'Producto no disponible'; end if;
  if p_warranty_days is null or p_warranty_days < 0 or p_warranty_days > 3650 then raise exception 'UNITS_WARRANTY'; end if;
  if coalesce(p_serialized, false) and not pr.serialized then
    if pr.product_type <> 'good' then raise exception 'UNITS_GOOD'; end if;
    if exists (select 1 from stock_levels where product_id = pr.id and qty <> 0) then raise exception 'UNITS_HAS_STOCK'; end if;
  elsif not coalesce(p_serialized, false) and pr.serialized then
    if exists (select 1 from stock_units where product_id = pr.id and status = 'in_stock') then raise exception 'UNITS_IN_STOCK'; end if;
  end if;
  update products set serialized = coalesce(p_serialized, false), warranty_days = p_warranty_days,
         track_stock = track_stock or coalesce(p_serialized, false)
   where id = pr.id;
end $$;

-- FUNCTION: units_receive(uuid, uuid, text[], numeric)
CREATE FUNCTION public.units_receive(p_branch uuid, p_product uuid, p_identifiers text[], p_cost numeric) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; pr products%rowtype; v_wh uuid; x text; v text; v_list text[] := '{}'; v_cost numeric;
begin
  b := _units_branch(p_branch, 'workshop.units_receive');
  select * into pr from products where id = p_product and company_id = b.company_id and is_active and deleted_at is null;
  if not found then raise exception 'Producto no disponible'; end if;
  if not pr.serialized then raise exception 'UNITS_NOT_SERIAL'; end if;
  if coalesce(cardinality(p_identifiers), 0) = 0 or cardinality(p_identifiers) > 100 then raise exception 'UNITS_COUNT'; end if;
  v_cost := coalesce(p_cost, pr.cost, 0);
  if v_cost < 0 then raise exception 'Costo inválido'; end if;
  foreach x in array p_identifiers loop
    begin
      v := _wo_identifier(x, b.company_id, 'device');
    exception when raise_exception then
      if sqlerrm = 'WO_IMEI' then raise exception 'UNIT_IMEI:%', trim(x); end if;
      raise;
    end;
    if v is null then continue; end if;
    if v = any(v_list) then raise exception 'UNIT_DUP:%', v; end if;
    if exists (select 1 from stock_units where company_id = b.company_id and identifier = v) then raise exception 'UNIT_EXISTS:%', v; end if;
    v_list := v_list || v;
  end loop;
  if cardinality(v_list) = 0 then raise exception 'UNITS_COUNT'; end if;
  perform ensure_default_warehouse(b.id);
  v_wh := default_warehouse(b.id);
  insert into stock_units (org_id, company_id, branch_id, warehouse_id, product_id, identifier, cost, received_by)
  select b.org_id, b.company_id, b.id, v_wh, pr.id, u, v_cost, auth.uid() from unnest(v_list) u;
  perform post_stock(b.id, v_wh, pr.id, cardinality(v_list), 'purchase', v_cost, 'stock_units', null, 'Ingreso por IMEI');
  return cardinality(v_list);
end $$;

-- FUNCTION: workshop_branches()
CREATE FUNCTION public.workshop_branches() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'company', c.legal_name, 'currency', c.base_currency)
           order by c.legal_name, b.code), '[]'::jsonb)
    from branches b join companies c on c.id = b.company_id
   where b.deleted_at is null and b.is_active and c.deleted_at is null and can_work_shop(b.id);
$$;

-- FUNCTION: workshop_kinds(uuid)
CREATE FUNCTION public.workshop_kinds(p_branch uuid) RETURNS text[]
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_company uuid;
begin
  if not can_work_shop(p_branch) then raise exception 'Sin permiso'; end if;
  select company_id into v_company from branches where id = p_branch;
  return _workshop_kinds(v_company);
end $$;

-- FUNCTION: workshop_offered_keys(text)
CREATE FUNCTION public.workshop_offered_keys(p_role text) RETURNS text[]
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case
    when p_role in ('supervisor', 'manager') then workshop_perm_keys()
    when p_role = 'reception' then array_remove(array_remove(workshop_perm_keys(), 'workshop.advance'), 'workshop.pay_commission')
    when p_role = 'technician' then array['workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor', 'workshop.progress',
      'workshop.view_all', 'workshop.remove_line', 'workshop.parts_order', 'workshop.tests']
    when p_role = 'cashier' then array['workshop.invoice', 'workshop.deliver', 'workshop.deliver_unpaid', 'workshop.advance', 'workshop.invoice_credit',
      'workshop.units_view']
    when p_role = 'storekeeper' then array['workshop.parts_order', 'workshop.parts_receive', 'workshop.units_view', 'workshop.units_receive']
    else '{}'::text[] end;
$$;

-- FUNCTION: workshop_perm_default(text, text)
CREATE FUNCTION public.workshop_perm_default(p_role text, p_key text) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case
    when p_role in ('supervisor', 'manager') then true
    when p_role = 'reception' then p_key in ('workshop.create', 'workshop.assign', 'workshop.diagnose', 'workshop.add_parts',
      'workshop.add_labor', 'workshop.quote', 'workshop.progress', 'workshop.view_all', 'workshop.remove_line',
      'workshop.invoice', 'workshop.deliver', 'workshop.parts_order', 'workshop.warranty',
      'workshop.appointments', 'workshop.reminders', 'workshop.diag_fee', 'workshop.decline', 'workshop.tests',
      'workshop.owner_change', 'workshop.units_view')
    when p_role = 'technician' then p_key in ('workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor', 'workshop.progress', 'workshop.tests')
    when p_role = 'cashier' then p_key in ('workshop.invoice', 'workshop.deliver', 'workshop.advance', 'workshop.units_view')
    when p_role = 'storekeeper' then p_key in ('workshop.parts_order', 'workshop.parts_receive', 'workshop.units_view', 'workshop.units_receive')
    else false end;
$$;

-- FUNCTION: workshop_perm_keys()
CREATE FUNCTION public.workshop_perm_keys() RETURNS text[]
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select array['workshop.create', 'workshop.assign', 'workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor',
    'workshop.price', 'workshop.remove_line', 'workshop.quote', 'workshop.progress', 'workshop.view_all', 'workshop.invoice',
    'workshop.deliver', 'workshop.deliver_unpaid', 'workshop.cancel', 'workshop.advance', 'workshop.parts_order',
    'workshop.warranty', 'workshop.appointments', 'workshop.reminders', 'workshop.reports',
    'workshop.parts_receive', 'workshop.packages', 'workshop.invoice_credit', 'workshop.pay_commission',
    'workshop.diag_fee', 'workshop.decline', 'workshop.tests', 'workshop.owner_change',
    'workshop.units_view', 'workshop.units_receive', 'workshop.units_setup'];
$$;

-- FUNCTION: workshop_report(uuid, date, date)
CREATE FUNCTION public.workshop_report(p_branch uuid, p_from date, p_to date) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_tz text; v_cost boolean;
begin
  if not can_work_shop(p_branch) or not has_perm('workshop.reports', p_branch) then raise exception 'PERM_DENIED'; end if;
  select coalesce(timezone, 'UTC') into v_tz from branches where id = p_branch;
  v_cost := has_perm('inv.see_cost', p_branch) or is_branch_manager(p_branch);
  return (with
    inv as (  -- órdenes facturadas en el periodo
      select w.id, w.order_id, w.technician_id, o.total_amount
        from work_orders w join orders o on o.id = w.order_id
       where w.branch_id = p_branch and o.status = 'confirmed'
         and (coalesce(o.confirmed_at, o.updated_at) at time zone v_tz)::date between p_from and p_to),
    lines as (select i.*, inv.technician_id as wo_tech from inv join order_items i on i.order_id = inv.order_id),
    done as (  -- órdenes terminadas en el periodo
      select e.work_order_id, max(e.at) as done_at from work_order_events e join work_orders w on w.id = e.work_order_id
       where w.branch_id = p_branch and e.to_status = 'done' and (e.at at time zone v_tz)::date between p_from and p_to
       group by e.work_order_id),
    clock as (  -- horas del reloj de cada persona dentro del periodo
      select t.user_id, sum(extract(epoch from (coalesce(t.ended_at, now()) - t.started_at)) / 3600) as h
        from work_order_time t
       where t.branch_id = p_branch and (t.started_at at time zone v_tz)::date between p_from and p_to
       group by t.user_id),
    surveys as (select survey_rating from work_orders where branch_id = p_branch and survey_at is not null
                   and (survey_at at time zone v_tz)::date between p_from and p_to)
    select jsonb_build_object(
      'received', (select count(*) from work_orders w where w.branch_id = p_branch and (w.received_at at time zone v_tz)::date between p_from and p_to),
      'delivered', (select count(*) from work_orders w where w.branch_id = p_branch and w.status = 'delivered' and (w.delivered_at at time zone v_tz)::date between p_from and p_to),
      'invoiced', (select count(*) from inv),
      'revenue', (select coalesce(sum(total_amount), 0) from inv),
      'labor', (select coalesce(sum(line_total), 0) from lines where item_kind = 'labor'),
      'parts', (select coalesce(sum(line_total), 0) from lines where item_kind <> 'labor'),
      'parts_cost', case when v_cost then (select coalesce(round(sum(l.qty * coalesce(p.cost, 0)), 2), 0) from lines l join products p on p.id = l.product_id) end,
      'warranty_returns', (select count(*) from work_orders w where w.branch_id = p_branch and w.warranty_of is not null and (w.received_at at time zone v_tz)::date between p_from and p_to),
      'avg_days', (select round(avg(extract(epoch from (d.done_at - w.received_at)) / 86400)::numeric, 1) from done d join work_orders w on w.id = d.work_order_id),
      'rating', (select round(avg(survey_rating)::numeric, 1) from surveys),
      'ratings', (select count(*) from surveys),
      'open', (select jsonb_object_agg(s, n) from (select w.status::text s, count(*) n from work_orders w where w.branch_id = p_branch and w.status not in ('delivered', 'cancelled') group by 1) x),
      'technicians', (select coalesce(jsonb_agg(t order by t->>'name'), '[]'::jsonb) from (
        select jsonb_build_object('id', p.id, 'name', p.full_name,
          'orders', (select count(*) from done d join work_orders w on w.id = d.work_order_id where w.technician_id = p.id),
          'hours', coalesce((select round(h::numeric, 2) from clock where user_id = p.id), 0),
          'std_hours', (select coalesce(sum(l.std_hours * l.qty), 0) from lines l where l.item_kind = 'labor' and coalesce(l.technician_id, l.wo_tech) = p.id),
          'labor', x.labor,
          'returns', (select count(*) from work_orders r join work_orders orig on orig.id = r.warranty_of
                       where r.branch_id = p_branch and orig.technician_id = p.id and (r.received_at at time zone v_tz)::date between p_from and p_to),
          'pct', x.pct,
          'commission', round(x.labor * x.pct / 100, 2),
          'paid', (select coalesce(sum(amount), 0) from workshop_commission_payouts c
                    where c.branch_id = p_branch and c.user_id = p.id and c.period_from >= p_from and c.period_to <= p_to)) as t
          from memberships m join profiles p on p.id = m.user_id
          cross join lateral (select
              (select coalesce(sum(l.line_total), 0) from lines l where l.item_kind = 'labor' and coalesce(l.technician_id, l.wo_tech) = p.id) as labor,
              coalesce((select commission_pct from workshop_tech_rates where branch_id = p_branch and user_id = p.id), 0) as pct) x
         where m.branch_id = p_branch and m.role = 'technician' and m.deleted_at is null) z),
      'can_set_commission', is_branch_manager(p_branch),
      'can_pay', has_perm('workshop.pay_commission', p_branch)));
end $$;

-- FUNCTION: workshop_setup(uuid)
CREATE FUNCTION public.workshop_setup(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_company uuid;
begin
  if not can_work_shop(p_branch) then raise exception 'Sin permiso'; end if;
  select company_id into v_company from branches where id = p_branch;
  return jsonb_build_object('profile', _workshop_profile(v_company), 'kinds', to_jsonb(_workshop_kinds(v_company)));
end $$;

-- ======================================================================
-- Triggers
-- ======================================================================

-- TRIGGER: sale_units cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.sale_units FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- ======================================================================
-- Seguridad por fila (RLS)
-- ======================================================================

-- ROW SECURITY: app_errors
ALTER TABLE public.app_errors ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: business_events
ALTER TABLE public.business_events ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: receipt_counters
ALTER TABLE public.receipt_counters ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: sale_units
ALTER TABLE public.sale_units ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: workshop_appointments
ALTER TABLE public.workshop_appointments ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: workshop_commission_payouts
ALTER TABLE public.workshop_commission_payouts ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: workshop_packages
ALTER TABLE public.workshop_packages ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: workshop_tech_rates
ALTER TABLE public.workshop_tech_rates ENABLE ROW LEVEL SECURITY;

-- ======================================================================
-- Permisos (GRANT/REVOKE)
-- ======================================================================

-- ACL: FUNCTION _imei_valid(p text)
REVOKE ALL ON FUNCTION public._imei_valid(p text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._imei_valid(p text) TO service_role;

-- ACL: FUNCTION _item_warranty(p_item uuid)
REVOKE ALL ON FUNCTION public._item_warranty(p_item uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._item_warranty(p_item uuid) TO service_role;

-- ACL: FUNCTION _norm_label(p text)
REVOKE ALL ON FUNCTION public._norm_label(p text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._norm_label(p text) TO service_role;

-- ACL: FUNCTION _receive_purchase(p_purchase uuid)
REVOKE ALL ON FUNCTION public._receive_purchase(p_purchase uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._receive_purchase(p_purchase uuid) TO service_role;

-- ACL: FUNCTION _stock_receive(p_branch uuid, p_supplier uuid, p_items jsonb, p_doc_ref text, p_due_days integer)
REVOKE ALL ON FUNCTION public._stock_receive(p_branch uuid, p_supplier uuid, p_items jsonb, p_doc_ref text, p_due_days integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public._stock_receive(p_branch uuid, p_supplier uuid, p_items jsonb, p_doc_ref text, p_due_days integer) TO service_role;

-- ACL: FUNCTION _unit_label(p_identifier text)
REVOKE ALL ON FUNCTION public._unit_label(p_identifier text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._unit_label(p_identifier text) TO service_role;

-- ACL: FUNCTION _units_branch(p_branch uuid, p_perm text)
REVOKE ALL ON FUNCTION public._units_branch(p_branch uuid, p_perm text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._units_branch(p_branch uuid, p_perm text) TO service_role;

-- ACL: FUNCTION _units_match()
REVOKE ALL ON FUNCTION public._units_match() FROM PUBLIC;
GRANT ALL ON FUNCTION public._units_match() TO service_role;

-- ACL: FUNCTION _units_sell(p_item uuid, p_units jsonb)
REVOKE ALL ON FUNCTION public._units_sell(p_item uuid, p_units jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public._units_sell(p_item uuid, p_units jsonb) TO service_role;

-- ACL: FUNCTION _wo_assert_lines_open(w public.work_orders)
REVOKE ALL ON FUNCTION public._wo_assert_lines_open(w public.work_orders) FROM PUBLIC;
GRANT ALL ON FUNCTION public._wo_assert_lines_open(w public.work_orders) TO service_role;

-- ACL: FUNCTION _wo_cancel(w public.work_orders)
REVOKE ALL ON FUNCTION public._wo_cancel(w public.work_orders) FROM PUBLIC;
GRANT ALL ON FUNCTION public._wo_cancel(w public.work_orders) TO service_role;

-- ACL: FUNCTION _wo_check_advance(p_wo uuid)
REVOKE ALL ON FUNCTION public._wo_check_advance(p_wo uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._wo_check_advance(p_wo uuid) TO service_role;

-- ACL: FUNCTION _wo_clock_stop(p_wo uuid, p_user uuid)
REVOKE ALL ON FUNCTION public._wo_clock_stop(p_wo uuid, p_user uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._wo_clock_stop(p_wo uuid, p_user uuid) TO service_role;

-- ACL: FUNCTION _wo_for(p_wo uuid, p_perm text)
REVOKE ALL ON FUNCTION public._wo_for(p_wo uuid, p_perm text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._wo_for(p_wo uuid, p_perm text) TO service_role;

-- ACL: FUNCTION _wo_identifier(p_ident text, p_company uuid, p_kind text)
REVOKE ALL ON FUNCTION public._wo_identifier(p_ident text, p_company uuid, p_kind text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._wo_identifier(p_ident text, p_company uuid, p_kind text) TO service_role;

-- ACL: FUNCTION _wo_insert_line(w public.work_orders, p_product uuid, p_description text, p_qty numeric, p_price numeric, p_std_hours numeric)
REVOKE ALL ON FUNCTION public._wo_insert_line(w public.work_orders, p_product uuid, p_description text, p_qty numeric, p_price numeric, p_std_hours numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public._wo_insert_line(w public.work_orders, p_product uuid, p_description text, p_qty numeric, p_price numeric, p_std_hours numeric) TO service_role;

-- ACL: FUNCTION _wo_inspection_decide(p_id uuid, p_approve boolean)
REVOKE ALL ON FUNCTION public._wo_inspection_decide(p_id uuid, p_approve boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public._wo_inspection_decide(p_id uuid, p_approve boolean) TO service_role;

-- ACL: TABLE workshop_packages
GRANT ALL ON TABLE public.workshop_packages TO authenticated;
GRANT ALL ON TABLE public.workshop_packages TO service_role;

-- ACL: FUNCTION _wo_package_fit(k public.workshop_packages, a public.assets)
REVOKE ALL ON FUNCTION public._wo_package_fit(k public.workshop_packages, a public.assets) FROM PUBLIC;
GRANT ALL ON FUNCTION public._wo_package_fit(k public.workshop_packages, a public.assets) TO service_role;

-- ACL: FUNCTION _wo_package_json(k public.workshop_packages)
REVOKE ALL ON FUNCTION public._wo_package_json(k public.workshop_packages) FROM PUBLIC;
GRANT ALL ON FUNCTION public._wo_package_json(k public.workshop_packages) TO service_role;

-- ACL: FUNCTION _workshop_kinds(p_company uuid)
REVOKE ALL ON FUNCTION public._workshop_kinds(p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._workshop_kinds(p_company uuid) TO service_role;

-- ACL: FUNCTION _workshop_profile(p_company uuid)
REVOKE ALL ON FUNCTION public._workshop_profile(p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._workshop_profile(p_company uuid) TO service_role;

-- ACL: FUNCTION app_errors_cleanup()
REVOKE ALL ON FUNCTION public.app_errors_cleanup() FROM PUBLIC;
GRANT ALL ON FUNCTION public.app_errors_cleanup() TO service_role;

-- ACL: FUNCTION business_events_cleanup()
REVOKE ALL ON FUNCTION public.business_events_cleanup() FROM PUBLIC;
GRANT ALL ON FUNCTION public.business_events_cleanup() TO service_role;

-- ACL: FUNCTION can_dispatch(p_branch uuid)
REVOKE ALL ON FUNCTION public.can_dispatch(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_dispatch(p_branch uuid) TO service_role;

-- ACL: FUNCTION can_handle_company_customers(p_company uuid)
REVOKE ALL ON FUNCTION public.can_handle_company_customers(p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_handle_company_customers(p_company uuid) TO authenticated;
GRANT ALL ON FUNCTION public.can_handle_company_customers(p_company uuid) TO service_role;

-- ACL: FUNCTION can_read_company_customers(p_company uuid)
REVOKE ALL ON FUNCTION public.can_read_company_customers(p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_read_company_customers(p_company uuid) TO authenticated;
GRANT ALL ON FUNCTION public.can_read_company_customers(p_company uuid) TO service_role;

-- ACL: FUNCTION check_sale_type(p_branch uuid, p_type public.order_type, p_customer uuid)
REVOKE ALL ON FUNCTION public.check_sale_type(p_branch uuid, p_type public.order_type, p_customer uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.check_sale_type(p_branch uuid, p_type public.order_type, p_customer uuid) TO service_role;

-- ACL: FUNCTION companies_inv_format()
GRANT ALL ON FUNCTION public.companies_inv_format() TO authenticated;
GRANT ALL ON FUNCTION public.companies_inv_format() TO service_role;

-- ACL: FUNCTION company_invoicing(p_org uuid)
REVOKE ALL ON FUNCTION public.company_invoicing(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.company_invoicing(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.company_invoicing(p_org uuid) TO service_role;

-- ACL: FUNCTION days_late(p_due date, p_today date)
REVOKE ALL ON FUNCTION public.days_late(p_due date, p_today date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.days_late(p_due date, p_today date) TO authenticated;
GRANT ALL ON FUNCTION public.days_late(p_due date, p_today date) TO service_role;

-- ACL: FUNCTION distribution_offered_keys(p_role text)
REVOKE ALL ON FUNCTION public.distribution_offered_keys(p_role text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.distribution_offered_keys(p_role text) TO service_role;

-- ACL: FUNCTION distribution_perm_keys()
REVOKE ALL ON FUNCTION public.distribution_perm_keys() FROM PUBLIC;
GRANT ALL ON FUNCTION public.distribution_perm_keys() TO service_role;

-- ACL: FUNCTION emit_order_event()
REVOKE ALL ON FUNCTION public.emit_order_event() FROM PUBLIC;
GRANT ALL ON FUNCTION public.emit_order_event() TO service_role;

-- ACL: FUNCTION emit_payment_event()
REVOKE ALL ON FUNCTION public.emit_payment_event() FROM PUBLIC;
GRANT ALL ON FUNCTION public.emit_payment_event() TO service_role;

-- ACL: FUNCTION fits_whole_installments(p_customer uuid, p_order uuid, p_amount numeric)
REVOKE ALL ON FUNCTION public.fits_whole_installments(p_customer uuid, p_order uuid, p_amount numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.fits_whole_installments(p_customer uuid, p_order uuid, p_amount numeric) TO service_role;

-- ACL: TABLE business_events
GRANT ALL ON TABLE public.business_events TO service_role;

-- ACL: FUNCTION handle_business_event(e public.business_events)
REVOKE ALL ON FUNCTION public.handle_business_event(e public.business_events) FROM PUBLIC;
GRANT ALL ON FUNCTION public.handle_business_event(e public.business_events) TO service_role;

-- ACL: FUNCTION my_open_shift()
REVOKE ALL ON FUNCTION public.my_open_shift() FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_open_shift() TO authenticated;
GRANT ALL ON FUNCTION public.my_open_shift() TO service_role;

-- ACL: FUNCTION my_workshop_profile()
REVOKE ALL ON FUNCTION public.my_workshop_profile() FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_workshop_profile() TO authenticated;
GRANT ALL ON FUNCTION public.my_workshop_profile() TO service_role;

-- ACL: FUNCTION next_receipt_no(p_company uuid, p_kind text)
REVOKE ALL ON FUNCTION public.next_receipt_no(p_company uuid, p_kind text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.next_receipt_no(p_company uuid, p_kind text) TO service_role;

-- ACL: FUNCTION phone_key(p_phone text)
REVOKE ALL ON FUNCTION public.phone_key(p_phone text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.phone_key(p_phone text) TO authenticated;
GRANT ALL ON FUNCTION public.phone_key(p_phone text) TO service_role;

-- ACL: FUNCTION price_seen_values(p_org uuid, p_table text, p_row uuid, p_col text, p_current numeric, p_since timestamp with time zone)
REVOKE ALL ON FUNCTION public.price_seen_values(p_org uuid, p_table text, p_row uuid, p_col text, p_current numeric, p_since timestamp with time zone) FROM PUBLIC;
GRANT ALL ON FUNCTION public.price_seen_values(p_org uuid, p_table text, p_row uuid, p_col text, p_current numeric, p_since timestamp with time zone) TO service_role;

-- ACL: FUNCTION process_business_events(p_limit integer)
REVOKE ALL ON FUNCTION public.process_business_events(p_limit integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.process_business_events(p_limit integer) TO service_role;

-- ACL: FUNCTION public_workshop_screen(p_token text)
REVOKE ALL ON FUNCTION public.public_workshop_screen(p_token text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.public_workshop_screen(p_token text) TO authenticated;
GRANT ALL ON FUNCTION public.public_workshop_screen(p_token text) TO service_role;
GRANT ALL ON FUNCTION public.public_workshop_screen(p_token text) TO anon;

-- ACL: FUNCTION set_company_invoicing(p_company uuid, p_on boolean)
REVOKE ALL ON FUNCTION public.set_company_invoicing(p_company uuid, p_on boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_company_invoicing(p_company uuid, p_on boolean) TO authenticated;
GRANT ALL ON FUNCTION public.set_company_invoicing(p_company uuid, p_on boolean) TO service_role;

-- ACL: FUNCTION set_order_receipt_no()
REVOKE ALL ON FUNCTION public.set_order_receipt_no() FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_order_receipt_no() TO service_role;

-- ACL: FUNCTION set_payment_receipt_no()
REVOKE ALL ON FUNCTION public.set_payment_receipt_no() FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_payment_receipt_no() TO service_role;

-- ACL: FUNCTION units_list(p_branch uuid, p_search text)
REVOKE ALL ON FUNCTION public.units_list(p_branch uuid, p_search text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.units_list(p_branch uuid, p_search text) TO authenticated;
GRANT ALL ON FUNCTION public.units_list(p_branch uuid, p_search text) TO service_role;

-- ACL: FUNCTION units_product_setup(p_branch uuid, p_product uuid, p_serialized boolean, p_warranty_days integer)
REVOKE ALL ON FUNCTION public.units_product_setup(p_branch uuid, p_product uuid, p_serialized boolean, p_warranty_days integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.units_product_setup(p_branch uuid, p_product uuid, p_serialized boolean, p_warranty_days integer) TO authenticated;
GRANT ALL ON FUNCTION public.units_product_setup(p_branch uuid, p_product uuid, p_serialized boolean, p_warranty_days integer) TO service_role;

-- ACL: FUNCTION units_receive(p_branch uuid, p_product uuid, p_identifiers text[], p_cost numeric)
REVOKE ALL ON FUNCTION public.units_receive(p_branch uuid, p_product uuid, p_identifiers text[], p_cost numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.units_receive(p_branch uuid, p_product uuid, p_identifiers text[], p_cost numeric) TO authenticated;
GRANT ALL ON FUNCTION public.units_receive(p_branch uuid, p_product uuid, p_identifiers text[], p_cost numeric) TO service_role;

-- ACL: FUNCTION workshop_branches()
REVOKE ALL ON FUNCTION public.workshop_branches() FROM PUBLIC;
GRANT ALL ON FUNCTION public.workshop_branches() TO authenticated;
GRANT ALL ON FUNCTION public.workshop_branches() TO service_role;

-- ACL: FUNCTION workshop_kinds(p_branch uuid)
REVOKE ALL ON FUNCTION public.workshop_kinds(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.workshop_kinds(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.workshop_kinds(p_branch uuid) TO service_role;

-- ACL: FUNCTION workshop_offered_keys(p_role text)
REVOKE ALL ON FUNCTION public.workshop_offered_keys(p_role text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.workshop_offered_keys(p_role text) TO service_role;

-- ACL: FUNCTION workshop_perm_default(p_role text, p_key text)
REVOKE ALL ON FUNCTION public.workshop_perm_default(p_role text, p_key text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.workshop_perm_default(p_role text, p_key text) TO service_role;

-- ACL: FUNCTION workshop_perm_keys()
REVOKE ALL ON FUNCTION public.workshop_perm_keys() FROM PUBLIC;
GRANT ALL ON FUNCTION public.workshop_perm_keys() TO service_role;

-- ACL: FUNCTION workshop_report(p_branch uuid, p_from date, p_to date)
REVOKE ALL ON FUNCTION public.workshop_report(p_branch uuid, p_from date, p_to date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.workshop_report(p_branch uuid, p_from date, p_to date) TO authenticated;
GRANT ALL ON FUNCTION public.workshop_report(p_branch uuid, p_from date, p_to date) TO service_role;

-- ACL: FUNCTION workshop_setup(p_branch uuid)
REVOKE ALL ON FUNCTION public.workshop_setup(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.workshop_setup(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.workshop_setup(p_branch uuid) TO service_role;

-- ACL: TABLE app_errors
GRANT ALL ON TABLE public.app_errors TO service_role;

-- ACL: SEQUENCE business_events_id_seq
GRANT ALL ON SEQUENCE public.business_events_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.business_events_id_seq TO service_role;

-- ACL: TABLE receipt_counters
GRANT ALL ON TABLE public.receipt_counters TO service_role;

-- ACL: TABLE sale_units
GRANT ALL ON TABLE public.sale_units TO service_role;

-- ACL: TABLE workshop_appointments
GRANT ALL ON TABLE public.workshop_appointments TO authenticated;
GRANT ALL ON TABLE public.workshop_appointments TO service_role;

-- ACL: TABLE workshop_commission_payouts
GRANT ALL ON TABLE public.workshop_commission_payouts TO authenticated;
GRANT ALL ON TABLE public.workshop_commission_payouts TO service_role;

-- ACL: TABLE workshop_tech_rates
GRANT ALL ON TABLE public.workshop_tech_rates TO authenticated;
GRANT ALL ON TABLE public.workshop_tech_rates TO service_role;

-- ======================================================================
-- Comentarios
-- ======================================================================

-- COMMENT: TABLE app_errors
COMMENT ON TABLE public.app_errors IS 'Errores de la app agrupados por tipo. Solo se escribe con report_app_error; lo lee el equipo de la plataforma.';

-- COMMENT: TABLE receipt_counters
COMMENT ON TABLE public.receipt_counters IS 'Último número de recibo usado por empresa: ventas y cobros llevan series separadas.';
