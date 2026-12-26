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
    public_token uuid DEFAULT gen_random_uuid() NOT NULL,
    checklist jsonb DEFAULT '{}'::jsonb NOT NULL,
    accessories text,
    unlock_code text,
    warranty_of uuid,
    next_service_date date,
    next_service_km integer,
    next_service_note text,
    reminder_sent_at timestamp with time zone,
    survey_rating smallint,
    survey_comment text,
    survey_at timestamp with time zone,
    diagnostic_fee numeric(12,2) DEFAULT 0 NOT NULL,
    tests jsonb DEFAULT '{}'::jsonb NOT NULL,
    declined_at timestamp with time zone,
    unclaimed_notices smallint DEFAULT 0 NOT NULL,
    unclaimed_notified_at timestamp with time zone,
    unclaimed_final_at timestamp with time zone,
    storage_charged numeric(14,2) DEFAULT 0 NOT NULL,
    storage_order_id uuid,
    storage_waived_at timestamp with time zone,
    storage_waived_by uuid,
    abandoned_at timestamp with time zone,
    abandoned_by uuid,
    abandon_destination text,
    abandon_unit_id uuid,
    location text,
    CONSTRAINT work_orders_abandon_destination_check CHECK ((abandon_destination = ANY (ARRAY['stock'::text, 'parts'::text, 'recycle'::text]))),
    CONSTRAINT work_orders_diagnostic_fee_check CHECK ((diagnostic_fee >= (0)::numeric)),
    CONSTRAINT work_orders_location_check CHECK (((location IS NULL) OR ((length(location) >= 1) AND (length(location) <= 40)))),
    CONSTRAINT work_orders_odometer_check CHECK ((((odometer IS NULL) OR (odometer >= 0)) AND ((odometer_out IS NULL) OR (odometer_out >= 0)))),
    CONSTRAINT work_orders_survey_rating_check CHECK (((survey_rating >= 1) AND (survey_rating <= 5))),
    CONSTRAINT work_orders_warranty_days_check CHECK ((warranty_days >= 0))
);

-- TABLE: work_order_inspections
CREATE TABLE public.work_order_inspections (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    work_order_id uuid NOT NULL,
    item text NOT NULL,
    status text NOT NULL,
    note text,
    estimate numeric(14,2),
    photo_path text,
    decision text,
    decided_at timestamp with time zone,
    decided_by uuid,
    line_id uuid,
    created_by uuid,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    followup_count smallint DEFAULT 0 NOT NULL,
    followup_at timestamp with time zone,
    followup_by uuid,
    dismissed_at timestamp with time zone,
    dismissed_by uuid,
    CONSTRAINT work_order_inspections_decision_check CHECK ((decision = ANY (ARRAY['approved'::text, 'declined'::text]))),
    CONSTRAINT work_order_inspections_estimate_check CHECK ((estimate >= (0)::numeric)),
    CONSTRAINT work_order_inspections_status_check CHECK ((status = ANY (ARRAY['green'::text, 'yellow'::text, 'red'::text])))
);

-- TABLE: work_order_advances
CREATE TABLE public.work_order_advances (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    work_order_id uuid NOT NULL,
    payment_id uuid NOT NULL,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: work_order_events
CREATE TABLE public.work_order_events (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    work_order_id uuid NOT NULL,
    from_status public.work_order_status,
    to_status public.work_order_status NOT NULL,
    actor uuid,
    at timestamp with time zone DEFAULT now() NOT NULL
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

-- TABLE: work_order_notes
CREATE TABLE public.work_order_notes (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    work_order_id uuid NOT NULL,
    author_id uuid,
    body text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT work_order_notes_body_check CHECK (((length(btrim(body)) >= 1) AND (length(btrim(body)) <= 1000)))
);

-- TABLE: work_order_part_requests
CREATE TABLE public.work_order_part_requests (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    work_order_id uuid NOT NULL,
    product_id uuid,
    description text NOT NULL,
    qty numeric(14,3) NOT NULL,
    supplier_id uuid,
    status text DEFAULT 'requested'::text NOT NULL,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    unit_cost numeric(14,4),
    received_by uuid,
    received_at timestamp with time zone,
    CONSTRAINT work_order_part_requests_qty_check CHECK ((qty > (0)::numeric)),
    CONSTRAINT work_order_part_requests_status_check CHECK ((status = ANY (ARRAY['requested'::text, 'ordered'::text, 'received'::text, 'cancelled'::text])))
);

-- TABLE: work_order_time
CREATE TABLE public.work_order_time (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    work_order_id uuid NOT NULL,
    user_id uuid NOT NULL,
    started_at timestamp with time zone DEFAULT now() NOT NULL,
    ended_at timestamp with time zone,
    CONSTRAINT work_order_time_check CHECK (((ended_at IS NULL) OR (ended_at >= started_at)))
);

-- ======================================================================
-- Restricciones e índices
-- ======================================================================

-- CONSTRAINT: work_order_advances work_order_advances_payment_id_key
ALTER TABLE ONLY public.work_order_advances
    ADD CONSTRAINT work_order_advances_payment_id_key UNIQUE (payment_id);

-- CONSTRAINT: work_order_advances work_order_advances_pkey
ALTER TABLE ONLY public.work_order_advances
    ADD CONSTRAINT work_order_advances_pkey PRIMARY KEY (id);

-- CONSTRAINT: work_order_events work_order_events_pkey
ALTER TABLE ONLY public.work_order_events
    ADD CONSTRAINT work_order_events_pkey PRIMARY KEY (id);

-- CONSTRAINT: work_order_files work_order_files_pkey
ALTER TABLE ONLY public.work_order_files
    ADD CONSTRAINT work_order_files_pkey PRIMARY KEY (id);

-- CONSTRAINT: work_order_inspections work_order_inspections_pkey
ALTER TABLE ONLY public.work_order_inspections
    ADD CONSTRAINT work_order_inspections_pkey PRIMARY KEY (id);

-- CONSTRAINT: work_order_inspections work_order_inspections_work_order_id_item_key
ALTER TABLE ONLY public.work_order_inspections
    ADD CONSTRAINT work_order_inspections_work_order_id_item_key UNIQUE (work_order_id, item);

-- CONSTRAINT: work_order_notes work_order_notes_pkey
ALTER TABLE ONLY public.work_order_notes
    ADD CONSTRAINT work_order_notes_pkey PRIMARY KEY (id);

-- CONSTRAINT: work_order_part_requests work_order_part_requests_pkey
ALTER TABLE ONLY public.work_order_part_requests
    ADD CONSTRAINT work_order_part_requests_pkey PRIMARY KEY (id);

-- CONSTRAINT: work_order_time work_order_time_pkey
ALTER TABLE ONLY public.work_order_time
    ADD CONSTRAINT work_order_time_pkey PRIMARY KEY (id);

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

-- INDEX: work_order_advances_wo_idx
CREATE INDEX work_order_advances_wo_idx ON public.work_order_advances USING btree (work_order_id);

-- INDEX: work_order_events_wo_idx
CREATE INDEX work_order_events_wo_idx ON public.work_order_events USING btree (work_order_id, at);

-- INDEX: work_order_files_wo_idx
CREATE INDEX work_order_files_wo_idx ON public.work_order_files USING btree (work_order_id, created_at);

-- INDEX: work_order_notes_wo
CREATE INDEX work_order_notes_wo ON public.work_order_notes USING btree (work_order_id, created_at);

-- INDEX: work_order_part_requests_wo_idx
CREATE INDEX work_order_part_requests_wo_idx ON public.work_order_part_requests USING btree (work_order_id);

-- INDEX: work_order_time_user_idx
CREATE INDEX work_order_time_user_idx ON public.work_order_time USING btree (user_id) WHERE (ended_at IS NULL);

-- INDEX: work_order_time_wo_idx
CREATE INDEX work_order_time_wo_idx ON public.work_order_time USING btree (work_order_id);

-- INDEX: work_orders_done_idx
CREATE INDEX work_orders_done_idx ON public.work_orders USING btree (branch_id) WHERE (status = 'done'::public.work_order_status);

-- INDEX: work_orders_next_service_idx
CREATE INDEX work_orders_next_service_idx ON public.work_orders USING btree (branch_id, next_service_date) WHERE (next_service_date IS NOT NULL);

-- INDEX: work_orders_order_idx
CREATE INDEX work_orders_order_idx ON public.work_orders USING btree (org_id, branch_id, order_id);

-- INDEX: work_orders_public_token_key
CREATE UNIQUE INDEX work_orders_public_token_key ON public.work_orders USING btree (public_token);

-- FK CONSTRAINT: work_order_advances work_order_advances_created_by_fkey
ALTER TABLE ONLY public.work_order_advances
    ADD CONSTRAINT work_order_advances_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: work_order_advances work_order_advances_payment_id_fkey
ALTER TABLE ONLY public.work_order_advances
    ADD CONSTRAINT work_order_advances_payment_id_fkey FOREIGN KEY (payment_id) REFERENCES public.payments(id);

-- FK CONSTRAINT: work_order_advances work_order_advances_work_order_id_fkey
ALTER TABLE ONLY public.work_order_advances
    ADD CONSTRAINT work_order_advances_work_order_id_fkey FOREIGN KEY (work_order_id) REFERENCES public.work_orders(id) ON DELETE CASCADE;

-- FK CONSTRAINT: work_order_events work_order_events_actor_fkey
ALTER TABLE ONLY public.work_order_events
    ADD CONSTRAINT work_order_events_actor_fkey FOREIGN KEY (actor) REFERENCES public.profiles(id);

-- FK CONSTRAINT: work_order_events work_order_events_work_order_id_fkey
ALTER TABLE ONLY public.work_order_events
    ADD CONSTRAINT work_order_events_work_order_id_fkey FOREIGN KEY (work_order_id) REFERENCES public.work_orders(id) ON DELETE CASCADE;

-- FK CONSTRAINT: work_order_files work_order_files_branch_id_fkey
ALTER TABLE ONLY public.work_order_files
    ADD CONSTRAINT work_order_files_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: work_order_files work_order_files_work_order_id_fkey
ALTER TABLE ONLY public.work_order_files
    ADD CONSTRAINT work_order_files_work_order_id_fkey FOREIGN KEY (work_order_id) REFERENCES public.work_orders(id) ON DELETE CASCADE;

-- FK CONSTRAINT: work_order_inspections work_order_inspections_created_by_fkey
ALTER TABLE ONLY public.work_order_inspections
    ADD CONSTRAINT work_order_inspections_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: work_order_inspections work_order_inspections_decided_by_fkey
ALTER TABLE ONLY public.work_order_inspections
    ADD CONSTRAINT work_order_inspections_decided_by_fkey FOREIGN KEY (decided_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: work_order_inspections work_order_inspections_dismissed_by_fkey
ALTER TABLE ONLY public.work_order_inspections
    ADD CONSTRAINT work_order_inspections_dismissed_by_fkey FOREIGN KEY (dismissed_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: work_order_inspections work_order_inspections_followup_by_fkey
ALTER TABLE ONLY public.work_order_inspections
    ADD CONSTRAINT work_order_inspections_followup_by_fkey FOREIGN KEY (followup_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: work_order_inspections work_order_inspections_work_order_id_fkey
ALTER TABLE ONLY public.work_order_inspections
    ADD CONSTRAINT work_order_inspections_work_order_id_fkey FOREIGN KEY (work_order_id) REFERENCES public.work_orders(id) ON DELETE CASCADE;

-- FK CONSTRAINT: work_order_notes work_order_notes_author_id_fkey
ALTER TABLE ONLY public.work_order_notes
    ADD CONSTRAINT work_order_notes_author_id_fkey FOREIGN KEY (author_id) REFERENCES public.profiles(id) ON DELETE SET NULL;

-- FK CONSTRAINT: work_order_notes work_order_notes_org_id_fkey
ALTER TABLE ONLY public.work_order_notes
    ADD CONSTRAINT work_order_notes_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: work_order_notes work_order_notes_work_order_id_fkey
ALTER TABLE ONLY public.work_order_notes
    ADD CONSTRAINT work_order_notes_work_order_id_fkey FOREIGN KEY (work_order_id) REFERENCES public.work_orders(id) ON DELETE CASCADE;

-- FK CONSTRAINT: work_order_part_requests work_order_part_requests_created_by_fkey
ALTER TABLE ONLY public.work_order_part_requests
    ADD CONSTRAINT work_order_part_requests_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: work_order_part_requests work_order_part_requests_product_id_fkey
ALTER TABLE ONLY public.work_order_part_requests
    ADD CONSTRAINT work_order_part_requests_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.products(id);

-- FK CONSTRAINT: work_order_part_requests work_order_part_requests_received_by_fkey
ALTER TABLE ONLY public.work_order_part_requests
    ADD CONSTRAINT work_order_part_requests_received_by_fkey FOREIGN KEY (received_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: work_order_part_requests work_order_part_requests_supplier_id_fkey
ALTER TABLE ONLY public.work_order_part_requests
    ADD CONSTRAINT work_order_part_requests_supplier_id_fkey FOREIGN KEY (supplier_id) REFERENCES public.suppliers(id);

-- FK CONSTRAINT: work_order_part_requests work_order_part_requests_work_order_id_fkey
ALTER TABLE ONLY public.work_order_part_requests
    ADD CONSTRAINT work_order_part_requests_work_order_id_fkey FOREIGN KEY (work_order_id) REFERENCES public.work_orders(id) ON DELETE CASCADE;

-- FK CONSTRAINT: work_order_time work_order_time_user_id_fkey
ALTER TABLE ONLY public.work_order_time
    ADD CONSTRAINT work_order_time_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id);

-- FK CONSTRAINT: work_order_time work_order_time_work_order_id_fkey
ALTER TABLE ONLY public.work_order_time
    ADD CONSTRAINT work_order_time_work_order_id_fkey FOREIGN KEY (work_order_id) REFERENCES public.work_orders(id) ON DELETE CASCADE;

-- FK CONSTRAINT: work_orders work_orders_abandon_unit_id_fkey
ALTER TABLE ONLY public.work_orders
    ADD CONSTRAINT work_orders_abandon_unit_id_fkey FOREIGN KEY (abandon_unit_id) REFERENCES public.stock_units(id);

-- FK CONSTRAINT: work_orders work_orders_abandoned_by_fkey
ALTER TABLE ONLY public.work_orders
    ADD CONSTRAINT work_orders_abandoned_by_fkey FOREIGN KEY (abandoned_by) REFERENCES public.profiles(id);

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

-- FK CONSTRAINT: work_orders work_orders_storage_order_id_fkey
ALTER TABLE ONLY public.work_orders
    ADD CONSTRAINT work_orders_storage_order_id_fkey FOREIGN KEY (storage_order_id) REFERENCES public.orders(id);

-- FK CONSTRAINT: work_orders work_orders_storage_waived_by_fkey
ALTER TABLE ONLY public.work_orders
    ADD CONSTRAINT work_orders_storage_waived_by_fkey FOREIGN KEY (storage_waived_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: work_orders work_orders_technician_id_fkey
ALTER TABLE ONLY public.work_orders
    ADD CONSTRAINT work_orders_technician_id_fkey FOREIGN KEY (technician_id) REFERENCES public.profiles(id);

-- FK CONSTRAINT: work_orders work_orders_warranty_of_fkey
ALTER TABLE ONLY public.work_orders
    ADD CONSTRAINT work_orders_warranty_of_fkey FOREIGN KEY (warranty_of) REFERENCES public.work_orders(id);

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
      or (has_branch_role(p_branch, '{reception,cashier,storekeeper}')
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
    or (w.status = 'done' and p_status = 'in_progress' and not v_invoiced and w.declined_at is null)
    or (w.status = 'done' and p_status = 'delivered' and v_invoiced)
    or (w.status = 'done' and p_status = 'cancelled' and not v_invoiced and current_setting('veltrix.wo_abandon', true) = 'on')
    or (w.declined_at is not null and w.status in ('received', 'diagnosing', 'waiting_approval') and p_status = 'done')
  ) then raise exception 'WO_BAD_STEP'; end if;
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
  if w.status = 'in_progress' then perform _wo_clock_stop(w.id, null); end if;
  if p_status = 'in_progress' and auth.uid() is not null and auth.uid() = w.technician_id then
    perform _wo_clock_stop(null, auth.uid());
    insert into work_order_time (org_id, branch_id, work_order_id, user_id) values (w.org_id, w.branch_id, w.id, auth.uid());
  end if;
end $$;

-- FUNCTION: wo_abandon(uuid, text, uuid, text)
CREATE FUNCTION public.wo_abandon(p_wo uuid, p_destination text, p_product uuid, p_condition text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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

-- FUNCTION: wo_add_line(uuid, uuid, text, numeric, numeric)
CREATE FUNCTION public.wo_add_line(p_wo uuid, p_product uuid, p_description text, p_qty numeric, p_price numeric) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype; v_list numeric;
begin
  w := _wo_for(p_wo, case when p_product is null then 'workshop.add_labor' else 'workshop.add_parts' end);
  if p_product is null and p_price is null then raise exception 'Precio inválido'; end if;
  -- Un repuesto a otro precio que el de lista necesita permiso (salvo sin cobro en garantía)
  if p_product is not null and p_price is not null then
    select unit_price into v_list from products where id = p_product;
    if round(p_price, 2) <> v_list and not (w.warranty_of is not null and p_price = 0) and not has_perm('workshop.price', w.branch_id) then
      raise exception 'PERM_DENIED';
    end if;
  end if;
  perform _wo_insert_line(w, p_product, p_description, p_qty, p_price);
end $$;

-- FUNCTION: wo_add_package(uuid, uuid)
CREATE FUNCTION public.wo_add_package(p_wo uuid, p_package uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype; k workshop_packages%rowtype; a assets%rowtype; it jsonb;
begin
  w := _wo_for(p_wo, 'workshop.add_parts');
  if not has_perm('workshop.add_labor', w.branch_id) then raise exception 'PERM_DENIED'; end if;
  select * into k from workshop_packages where id = p_package and is_active
     and company_id = (select company_id from branches where id = w.branch_id);
  if not found then raise exception 'Paquete inexistente'; end if;
  select * into a from assets where id = w.asset_id;
  if _wo_package_fit(k, a) = 0 then raise exception 'WO_PKG_FIT'; end if;
  for it in select * from jsonb_array_elements(k.items) loop
    perform _wo_insert_line(w, (it->>'product_id')::uuid, null, (it->>'qty')::numeric, null);
  end loop;
  if k.labor_price > 0 or k.labor_desc is not null then
    perform _wo_insert_line(w, null, coalesce(k.labor_desc, k.name), 1,
                            case when w.warranty_of is not null then 0 else k.labor_price end, k.std_hours);
  end if;
end $$;

-- FUNCTION: wo_advance_total(uuid)
CREATE FUNCTION public.wo_advance_total(p_wo uuid) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(sum(p.amount), 0) from work_order_advances a join payments p on p.id = a.payment_id
   where a.work_order_id = p_wo and not exists (select 1 from payments r where r.reverses_payment_id = p.id);
$$;

-- FUNCTION: wo_appointment_save(uuid, uuid, uuid, uuid, text, text, text, timestamp with time zone, text)
CREATE FUNCTION public.wo_appointment_save(p_id uuid, p_branch uuid, p_customer uuid, p_asset uuid, p_name text, p_phone text, p_vehicle text, p_at timestamp with time zone, p_reason text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_id uuid;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_work_shop(b.id) or not has_perm('workshop.appointments', b.id) then raise exception 'PERM_DENIED'; end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'Indique el cliente'; end if;
  if p_at is null then raise exception 'WO_BAD_DATE'; end if;
  if p_customer is not null and not exists (select 1 from customers where id = p_customer and company_id = b.company_id) then raise exception 'Cliente inexistente'; end if;
  if p_asset is not null and not exists (select 1 from assets where id = p_asset and company_id = b.company_id) then raise exception 'Vehículo inexistente'; end if;
  if p_id is null then
    insert into workshop_appointments (org_id, company_id, branch_id, customer_id, asset_id, customer_name, phone, vehicle, reason, scheduled_at, created_by)
    values (b.org_id, b.company_id, b.id, p_customer, p_asset, trim(p_name), nullif(trim(coalesce(p_phone, '')), ''),
            nullif(trim(coalesce(p_vehicle, '')), ''), nullif(trim(coalesce(p_reason, '')), ''), p_at, auth.uid())
    returning id into v_id;
  else
    update workshop_appointments set customer_id = p_customer, asset_id = p_asset, customer_name = trim(p_name),
           phone = nullif(trim(coalesce(p_phone, '')), ''), vehicle = nullif(trim(coalesce(p_vehicle, '')), ''),
           reason = nullif(trim(coalesce(p_reason, '')), ''), scheduled_at = p_at, updated_at = now()
     where id = p_id and branch_id = b.id and status = 'scheduled'
    returning id into v_id;
    if v_id is null then raise exception 'WO_BAD_STEP'; end if;
  end if;
  return v_id;
end $$;

-- FUNCTION: wo_appointment_set(uuid, text)
CREATE FUNCTION public.wo_appointment_set(p_id uuid, p_status text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare a workshop_appointments%rowtype;
begin
  select * into a from workshop_appointments where id = p_id;
  if not found or not can_work_shop(a.branch_id) or not has_perm('workshop.appointments', a.branch_id) then raise exception 'PERM_DENIED'; end if;
  if a.status <> 'scheduled' or p_status not in ('cancelled', 'no_show') then raise exception 'WO_BAD_STEP'; end if;
  update workshop_appointments set status = p_status, updated_at = now() where id = a.id;
end $$;

-- FUNCTION: wo_appointments(uuid, date, date)
CREATE FUNCTION public.wo_appointments(p_branch uuid, p_from date, p_to date) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_tz text;
begin
  if not can_work_shop(p_branch) or not has_perm('workshop.appointments', p_branch) then raise exception 'PERM_DENIED'; end if;
  select coalesce(timezone, 'UTC') into v_tz from branches where id = p_branch;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'customer_id', a.customer_id, 'asset_id', a.asset_id,
            'customer', a.customer_name, 'phone', a.phone, 'vehicle', a.vehicle, 'reason', a.reason, 'at', a.scheduled_at,
            'status', a.status, 'work_order_id', a.work_order_id) order by a.scheduled_at), '[]'::jsonb)
            from workshop_appointments a
           where a.branch_id = p_branch and (a.scheduled_at at time zone v_tz)::date between p_from and p_to);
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
  perform _wo_check_advance(w.id);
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

-- FUNCTION: wo_booking_decide(uuid, boolean)
CREATE FUNCTION public.wo_booking_decide(p_id uuid, p_accept boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare a workshop_appointments%rowtype;
begin
  select * into a from workshop_appointments where id = p_id;
  if not found or not can_work_shop(a.branch_id) or not has_perm('workshop.booking', a.branch_id) then raise exception 'PERM_DENIED'; end if;
  if a.status <> 'requested' then raise exception 'WO_BAD_STEP'; end if;
  update workshop_appointments set status = case when p_accept then 'scheduled' else 'cancelled' end, updated_at = now() where id = a.id;
end $$;

-- FUNCTION: wo_booking_pending(uuid)
CREATE FUNCTION public.wo_booking_pending(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not can_work_shop(p_branch) or not has_perm('workshop.booking', p_branch) then raise exception 'PERM_DENIED'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'customer', a.customer_name, 'phone', a.phone, 'vehicle', a.vehicle,
            'reason', a.reason, 'at', a.scheduled_at, 'requested_at', a.created_at) order by a.scheduled_at), '[]'::jsonb)
            from workshop_appointments a where a.branch_id = p_branch and a.status = 'requested' and a.scheduled_at > now());
end $$;

-- FUNCTION: wo_booking_public(uuid)
CREATE FUNCTION public.wo_booking_public(p_token uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare k workshop_booking%rowtype; b branches%rowtype;
begin
  select * into k from workshop_booking where token = p_token and enabled;
  if not found then return null; end if;
  select * into b from branches where id = k.branch_id and deleted_at is null;
  if not found then return null; end if;
  return jsonb_build_object('business', (select legal_name from companies where id = b.company_id), 'branch', b.name,
    'address', b.address, 'tz', coalesce(b.timezone, 'UTC'), 'profile', _workshop_profile(b.company_id),
    'slots', (select coalesce(jsonb_agg(s.slot order by s.slot), '[]'::jsonb) from _booking_slots(b.id) s));
end $$;

-- FUNCTION: wo_booking_request(uuid, timestamp with time zone, text, text, text, text)
CREATE FUNCTION public.wo_booking_request(p_token uuid, p_slot timestamp with time zone, p_name text, p_phone text, p_vehicle text, p_reason text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare k workshop_booking%rowtype; b branches%rowtype; v_phone text := regexp_replace(coalesce(p_phone, ''), '[^0-9+]', '', 'g');
begin
  select * into k from workshop_booking where token = p_token and enabled;
  if not found then raise exception 'BOOKING_OFF'; end if;
  select * into b from branches where id = k.branch_id and deleted_at is null;
  if not found then raise exception 'BOOKING_OFF'; end if;
  if length(btrim(coalesce(p_name, ''))) not between 2 and 80 then raise exception 'BOOKING_NAME'; end if;
  if length(regexp_replace(v_phone, '\D', '', 'g')) not between 7 and 15 then raise exception 'BOOKING_PHONE'; end if;
  if length(coalesce(p_vehicle, '')) > 80 or length(coalesce(p_reason, '')) > 300 then raise exception 'BOOKING_TEXT'; end if;
  perform pg_advisory_xact_lock(hashtextextended(k.branch_id::text, 7));
  if not exists (select 1 from _booking_slots(b.id) s where s.slot = p_slot) then raise exception 'BOOKING_SLOT'; end if;
  if (select count(*) from workshop_appointments where branch_id = b.id and online and status = 'requested'
        and regexp_replace(coalesce(phone, ''), '[^0-9+]', '', 'g') = v_phone and scheduled_at > now()) >= 3 then
    raise exception 'BOOKING_LIMIT';
  end if;
  insert into workshop_appointments (org_id, company_id, branch_id, customer_id, customer_name, phone, vehicle, reason, scheduled_at, status, online)
  values (b.org_id, b.company_id, b.id,
          (select id from customers where company_id = b.company_id and deleted_at is null and not is_walk_in
              and regexp_replace(coalesce(phone, ''), '[^0-9+]', '', 'g') = v_phone order by created_at limit 1),
          left(btrim(p_name), 80), v_phone, nullif(left(btrim(coalesce(p_vehicle, '')), 80), ''),
          nullif(left(btrim(coalesce(p_reason, '')), 300), ''), p_slot, 'requested', true);
end $$;

-- FUNCTION: wo_cancel(uuid)
CREATE FUNCTION public.wo_cancel(p_wo uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  perform _wo_cancel(_wo_for(p_wo, 'workshop.cancel'));
end $$;

-- FUNCTION: wo_clock(uuid, boolean)
CREATE FUNCTION public.wo_clock(p_wo uuid, p_on boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.progress');
  if p_on then
    if w.status <> 'in_progress' then raise exception 'WO_BAD_STEP'; end if;
    perform _wo_clock_stop(null, auth.uid());   -- una persona trabaja en una orden a la vez
    insert into work_order_time (org_id, branch_id, work_order_id, user_id) values (w.org_id, w.branch_id, w.id, auth.uid());
  else
    perform _wo_clock_stop(w.id, auth.uid());
  end if;
end $$;

-- FUNCTION: wo_create(uuid, uuid, text, text, uuid, public.asset_kind, text, text, text, integer, text, integer, text, uuid, timestamp with time zone, jsonb, text, text, uuid, uuid, boolean)
CREATE FUNCTION public.wo_create(p_branch uuid, p_customer uuid, p_customer_name text, p_customer_phone text, p_asset uuid, p_kind public.asset_kind, p_brand text, p_model text, p_identifier text, p_year integer, p_color text, p_odometer integer, p_problem text, p_technician uuid DEFAULT NULL::uuid, p_promised_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_checklist jsonb DEFAULT '{}'::jsonb, p_accessories text DEFAULT NULL::text, p_unlock_code text DEFAULT NULL::text, p_warranty_of uuid DEFAULT NULL::uuid, p_appointment uuid DEFAULT NULL::uuid, p_owner_change boolean DEFAULT false) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_cust uuid; v_asset uuid; v_owner uuid; v_order uuid; v_wo uuid; v_cur char(3); v_ident text; prev work_orders%rowtype;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_work_shop(b.id) then raise exception 'Sin permiso'; end if;
  if not has_perm('workshop.create', b.id) then raise exception 'PERM_DENIED'; end if;
  if coalesce(trim(p_problem), '') = '' then raise exception 'Describa el problema'; end if;
  if p_odometer is not null and p_odometer < 0 then raise exception 'Kilometraje inválido'; end if;
  if jsonb_typeof(coalesce(p_checklist, '{}'::jsonb)) <> 'object' then raise exception 'Checklist inválido'; end if;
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
  end if;

  -- Vehículo o equipo: el elegido, el que ya tiene esa placa / IMEI en la empresa o uno nuevo
  if p_asset is not null then
    select id, customer_id into v_asset, v_owner from assets where id = p_asset and company_id = b.company_id and deleted_at is null;
    if v_asset is null then raise exception 'Vehículo inexistente'; end if;
  else
    v_ident := _wo_identifier(p_identifier, b.company_id, coalesce(p_kind, 'other')::text);
    if v_ident is not null then
      select id, customer_id into v_asset, v_owner from assets where company_id = b.company_id and deleted_at is null and upper(identifier) = v_ident
       order by created_at desc limit 1;
    end if;
  end if;

  -- Servicio técnico: un equipo a nombre de otro cliente solo se recibe confirmando el cambio de dueño
  if v_asset is not null and v_owner is not null and v_owner is distinct from v_cust and _workshop_profile(b.company_id) = 'devices' then
    if not coalesce(p_owner_change, false) then raise exception 'WO_OTHER_OWNER'; end if;
    if not has_perm('workshop.owner_change', b.id) then raise exception 'PERM_DENIED'; end if;
  end if;

  if v_cust is null then
    insert into customers (branch_id, name, phone, created_by)
    values (b.id, trim(p_customer_name), nullif(trim(coalesce(p_customer_phone, '')), ''), auth.uid())
    returning id into v_cust;
  end if;

  if v_asset is not null then
    update assets set customer_id = v_cust,
           year = coalesce(p_year, year), color = coalesce(nullif(trim(coalesce(p_color, '')), ''), color)
     where id = v_asset;
  elsif v_ident is not null or coalesce(trim(p_brand), '') <> '' or coalesce(trim(p_model), '') <> '' then
    -- El tipo debe ser de los del rubro de la empresa
    if not (coalesce(p_kind, 'other')::text = any(_workshop_kinds(b.company_id))) then raise exception 'WO_KIND'; end if;
    insert into assets (org_id, company_id, branch_id, customer_id, kind, brand, model, identifier, year, color)
    values (b.org_id, b.company_id, b.id, v_cust, coalesce(p_kind, 'other'),
            nullif(trim(coalesce(p_brand, '')), ''), nullif(trim(coalesce(p_model, '')), ''), v_ident,
            p_year, nullif(trim(coalesce(p_color, '')), ''))
    returning id into v_asset;
  end if;

  -- Retorno en garantía: el mismo vehículo, entregado y dentro de los días de garantía
  if p_warranty_of is not null then
    if not has_perm('workshop.warranty', b.id) then raise exception 'PERM_DENIED'; end if;
    select * into prev from work_orders where id = p_warranty_of and branch_id = b.id;
    if not found or prev.asset_id is distinct from v_asset or prev.status <> 'delivered'
       or prev.delivered_at + make_interval(days => prev.warranty_days) < now() then
      raise exception 'WO_NO_WARRANTY';
    end if;
  end if;

  select base_currency into v_cur from companies where id = b.company_id;
  perform ensure_default_warehouse(b.id);
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type)
  values (b.id, v_cust, auth.uid(), 'cash', v_cur, 'work_order') returning id into v_order;
  insert into work_orders (branch_id, order_id, asset_id, technician_id, problem_reported, promised_at, odometer,
                           checklist, accessories, unlock_code, warranty_of)
  values (b.id, v_order, v_asset, p_technician, trim(p_problem), p_promised_at, p_odometer,
          coalesce(p_checklist, '{}'::jsonb), nullif(left(trim(coalesce(p_accessories, '')), 500), ''),
          nullif(left(trim(coalesce(p_unlock_code, '')), 100), ''), p_warranty_of)
  returning id into v_wo;
  insert into work_order_events (org_id, branch_id, work_order_id, from_status, to_status, actor)
  values (b.org_id, b.id, v_wo, null, 'received', auth.uid());

  -- Vino por una cita: queda marcada como llegada
  if p_appointment is not null then
    update workshop_appointments set status = 'arrived', work_order_id = v_wo, updated_at = now()
     where id = p_appointment and branch_id = b.id and status = 'scheduled';
  end if;
  return v_wo;
end $$;

-- FUNCTION: wo_decline(uuid, text)
CREATE FUNCTION public.wo_decline(p_wo uuid, p_label text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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

-- FUNCTION: wo_deliver(uuid, integer, integer, date, integer, text)
CREATE FUNCTION public.wo_deliver(p_wo uuid, p_odometer_out integer, p_warranty_days integer, p_next_date date DEFAULT NULL::date, p_next_km integer DEFAULT NULL::integer, p_next_note text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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
end $$;

-- FUNCTION: wo_detail(uuid)
CREATE FUNCTION public.wo_detail(p_wo uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype; o orders%rowtype; v_paid numeric; v_cost boolean;
begin
  w := _wo_for(p_wo, null);
  select * into o from orders where id = w.order_id;
  v_paid := coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0);
  v_cost := has_perm('inv.see_cost', w.branch_id) or is_branch_manager(w.branch_id);
  return jsonb_build_object(
    'id', w.id, 'location', w.location, 'notes', _wo_notes_json(w.id), 'branch_id', w.branch_id, 'status', w.status, 'problem', w.problem_reported, 'diagnosis', w.diagnosis,
    'received_at', w.received_at, 'promised_at', w.promised_at, 'delivered_at', w.delivered_at,
    'odometer', w.odometer, 'odometer_out', w.odometer_out, 'warranty_days', w.warranty_days,
    'quote_sent_at', w.quote_sent_at, 'approved_at', w.approved_at, 'approval_note', w.approval_note,
    'approved_by', (select full_name from profiles where id = w.approved_by),
    'technician_id', w.technician_id, 'currency', o.currency, 'invoiced', o.status = 'confirmed',
    'credit', o.payment_condition = 'credit', 'credit_pending', o.payment_condition = 'credit' and o.approval_status = 'pending_supervisor',
    'customer_credit', (select c.credit_status = 'approved' and not c.is_walk_in from customers c where c.id = o.customer_id),
    'public_token', w.public_token, 'checklist', w.checklist, 'accessories', w.accessories, 'unlock_code', w.unlock_code,
    'signed', exists (select 1 from work_order_files f where f.work_order_id = w.id and f.kind = 'signature'),
    'warranty_of', w.warranty_of,
    'warranty_of_at', (select received_at from work_orders where id = w.warranty_of),
    'next_service_date', w.next_service_date, 'next_service_km', w.next_service_km, 'next_service_note', w.next_service_note,
    'survey', case when w.survey_at is not null then jsonb_build_object('rating', w.survey_rating, 'comment', w.survey_comment) end,
    'advance', wo_advance_total(w.id),
    'total', case when o.status = 'confirmed' then o.total_amount
                  else coalesce((select sum(line_total) from order_items where order_id = o.id), 0) end,
    'due', case when o.status = 'confirmed' then greatest(o.total_amount - v_paid, 0) end,
    'paid', o.status = 'confirmed' and o.total_amount - v_paid <= 0.004,
    'cost', case when v_cost then (select coalesce(round(sum(i.qty * coalesce(p.cost, 0)), 2), 0) from order_items i join products p on p.id = i.product_id where i.order_id = o.id) end,
    'hours', wo_hours(w.id),
    'std_hours', (select sum(std_hours * qty) from order_items where order_id = o.id),
    'clock', (select coalesce(jsonb_agg(jsonb_build_object('user', p.full_name, 'running', t.ended_at is null, 'mine', t.user_id = auth.uid(),
                'hours', round(extract(epoch from (coalesce(t.ended_at, now()) - t.started_at)) / 3600, 2), 'since', t.started_at) order by t.started_at), '[]'::jsonb)
                from work_order_time t join profiles p on p.id = t.user_id where t.work_order_id = w.id),
    'customer', (select jsonb_build_object('name', c.name, 'phone', c.phone) from customers c where c.id = o.customer_id),
    'asset', (select jsonb_build_object('id', a.id, 'kind', a.kind, 'brand', a.brand, 'model', a.model, 'identifier', a.identifier,
                       'year', a.year, 'color', a.color,
                       'visits', (select count(*) from work_orders x where x.asset_id = a.id and x.id <> w.id and x.status <> 'cancelled'))
                from assets a where a.id = w.asset_id),
    'lines', (select coalesce(jsonb_agg(jsonb_build_object(
                'id', i.id, 'kind', i.item_kind, 'description', i.description, 'qty', i.qty,
                'price', i.unit_price, 'total', i.line_total) order by i.created_at), '[]'::jsonb)
                from order_items i where i.order_id = o.id),
    'parts', (select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'description', r.description, 'qty', r.qty, 'status', r.status,
                'product_id', r.product_id,
                'supplier', (select jsonb_build_object('name', s.name, 'phone', s.phone) from suppliers s where s.id = r.supplier_id),
                'at', r.created_at) order by r.created_at), '[]'::jsonb)
                from work_order_part_requests r where r.work_order_id = w.id and r.status <> 'cancelled'),
    'inspection', (select coalesce(jsonb_agg(jsonb_build_object('id', i.id, 'item', i.item, 'status', i.status, 'note', i.note,
                'estimate', i.estimate, 'photo', i.photo_path, 'decision', i.decision) order by i.item), '[]'::jsonb)
                from work_order_inspections i where i.work_order_id = w.id),
    'recommended', (select coalesce(jsonb_agg(jsonb_build_object('item', i.item, 'status', i.status, 'note', i.note, 'estimate', i.estimate,
                'at', x.received_at) order by x.received_at desc), '[]'::jsonb)
                from work_order_inspections i join work_orders x on x.id = i.work_order_id
               where x.asset_id = w.asset_id and x.id <> w.id and _wo_reco_pending(i)),
    'repair', _wo_repair_json(w),
    'events', (select coalesce(jsonb_agg(jsonb_build_object('from', e.from_status, 'to', e.to_status, 'at', e.at,
                'by', (select full_name from profiles where id = e.actor)) order by e.at), '[]'::jsonb)
                from work_order_events e where e.work_order_id = w.id));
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

-- FUNCTION: wo_followup_contact(uuid)
CREATE FUNCTION public.wo_followup_contact(p_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare i work_order_inspections%rowtype;
begin
  i := _wo_reco_for(p_id, 'workshop.followup');
  update work_order_inspections set followup_count = least(followup_count + 1, 99), followup_at = now(), followup_by = auth.uid()
   where id = i.id;
end $$;

-- FUNCTION: wo_followup_dismiss(uuid)
CREATE FUNCTION public.wo_followup_dismiss(p_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare i work_order_inspections%rowtype;
begin
  i := _wo_reco_for(p_id, 'workshop.followup_dismiss');
  update work_order_inspections set dismissed_at = now(), dismissed_by = auth.uid() where id = i.id;
end $$;

-- FUNCTION: wo_followups(uuid)
CREATE FUNCTION public.wo_followups(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not can_work_shop(p_branch) or not has_perm('workshop.followup', p_branch) then raise exception 'PERM_DENIED'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', i.id, 'item', i.item, 'status', i.status, 'note', i.note,
            'estimate', i.estimate, 'at', w.received_at, 'wo_id', w.id, 'currency', o.currency,
            'customer', c.name, 'phone', c.phone,
            'vehicle', nullif(concat_ws(' ', a.brand, a.model), ''), 'identifier', a.identifier, 'asset_id', a.id,
            'contacts', i.followup_count, 'contacted_at', i.followup_at,
            'contacted_by', (select full_name from profiles where id = i.followup_by))
            order by (i.status = 'red') desc, w.received_at), '[]'::jsonb)
            from work_order_inspections i
            join work_orders w on w.id = i.work_order_id
            join orders o on o.id = w.order_id
            left join customers c on c.id = o.customer_id
            left join assets a on a.id = w.asset_id
           where w.branch_id = p_branch and _wo_reco_pending(i));
end $$;

-- FUNCTION: wo_hours(uuid, uuid)
CREATE FUNCTION public.wo_hours(p_wo uuid, p_user uuid DEFAULT NULL::uuid) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(round(sum(extract(epoch from (coalesce(ended_at, now()) - started_at)) / 3600)::numeric, 2), 0)
    from work_order_time where work_order_id = p_wo and (p_user is null or user_id = p_user);
$$;

-- FUNCTION: wo_identifier_check(uuid, text, text, uuid)
CREATE FUNCTION public.wo_identifier_check(p_branch uuid, p_identifier text, p_kind text, p_customer uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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
end $$;

-- FUNCTION: wo_inspection_decide(uuid, boolean)
CREATE FUNCTION public.wo_inspection_decide(p_id uuid, p_approve boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_wo uuid;
begin
  select work_order_id into v_wo from work_order_inspections where id = p_id;
  perform _wo_for(v_wo, 'workshop.quote');
  perform _wo_inspection_decide(p_id, p_approve);
end $$;

-- FUNCTION: wo_inspection_set(uuid, text, text, text, numeric, text)
CREATE FUNCTION public.wo_inspection_set(p_wo uuid, p_item text, p_status text, p_note text, p_estimate numeric, p_photo text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype; v_id uuid;
begin
  w := _wo_for(p_wo, 'workshop.diagnose');
  if w.status in ('delivered', 'cancelled') then raise exception 'WO_CLOSED'; end if;
  if coalesce(trim(p_item), '') = '' or length(p_item) > 60 then raise exception 'Ítem inválido'; end if;
  if p_status not in ('green', 'yellow', 'red') then raise exception 'Estado inválido'; end if;
  if p_estimate is not null and p_estimate < 0 then raise exception 'Precio inválido'; end if;
  if p_photo is not null and (split_part(p_photo, '/', 1) <> w.org_id::text or split_part(p_photo, '/', 2) <> w.branch_id::text) then raise exception 'Ruta inválida'; end if;
  insert into work_order_inspections (org_id, branch_id, work_order_id, item, status, note, estimate, photo_path, created_by)
  values (w.org_id, w.branch_id, w.id, trim(p_item), p_status, nullif(left(trim(coalesce(p_note, '')), 300), ''),
          case when p_status = 'green' then null else round(p_estimate, 2) end, p_photo, auth.uid())
  on conflict (work_order_id, item) do update
     set status = excluded.status, note = excluded.note, estimate = excluded.estimate,
         photo_path = coalesce(excluded.photo_path, work_order_inspections.photo_path), updated_at = now()
   where work_order_inspections.decision is null
  returning id into v_id;
  if v_id is null then raise exception 'WO_DECIDED'; end if;
  return v_id;
end $$;

-- FUNCTION: wo_invoice(uuid, integer)
CREATE FUNCTION public.wo_invoice(p_wo uuid, p_credit_days integer DEFAULT NULL::integer) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype; o orders%rowtype; a record; i record; v_left numeric; v_take numeric;
begin
  w := _wo_for(p_wo, 'workshop.invoice');
  if w.status <> 'done' then raise exception 'WO_NOT_DONE'; end if;
  if not exists (select 1 from order_items where order_id = w.order_id) then raise exception 'WO_NO_LINES'; end if;
  perform _wo_check_advance(w.id);
  select * into o from orders where id = w.order_id for update;
  if o.status <> 'draft' then raise exception 'La orden ya fue facturada'; end if;
  perform _wo_storage_line(w);
  if p_credit_days is not null then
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
  if not (has_perm('workshop.create', b.id) or has_perm('workshop.appointments', b.id)) then raise exception 'PERM_DENIED'; end if;
  if q is null or length(q) < 2 then return '[]'::jsonb; end if;
  qd := nullif(regexp_replace(q, '\D', '', 'g'), '');
  return (select coalesce(jsonb_agg(x order by x->>'name'), '[]'::jsonb) from (
    select jsonb_build_object('id', c.id, 'name', c.name, 'phone', c.phone,
      'assets', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'kind', a.kind, 'brand', a.brand, 'model', a.model,
                   'identifier', a.identifier, 'year', a.year, 'color', a.color,
                   'visits', (select count(*) from work_orders w where w.asset_id = a.id and w.status <> 'cancelled'),
                   'last_odometer', (select coalesce(w.odometer_out, w.odometer) from work_orders w where w.asset_id = a.id
                                      and coalesce(w.odometer_out, w.odometer) is not null order by w.received_at desc limit 1),
                   'in_warranty', (select coalesce(jsonb_agg(jsonb_build_object('id', w.id, 'delivered_at', w.delivered_at, 'problem', w.problem_reported)
                                     order by w.delivered_at desc), '[]'::jsonb)
                                     from work_orders w where w.asset_id = a.id and w.status = 'delivered' and w.branch_id = b.id
                                      and w.delivered_at + make_interval(days => w.warranty_days) >= now()))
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
  select jsonb_object_agg(replace(k, 'workshop.', ''), has_perm(k, p_branch)) from unnest(workshop_perm_keys()) k;
$$;

-- FUNCTION: wo_note_add(uuid, text)
CREATE FUNCTION public.wo_note_add(p_wo uuid, p_body text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype; v_body text := btrim(coalesce(p_body, ''));
begin
  w := _wo_for(p_wo, 'workshop.notes');
  if length(v_body) = 0 or length(v_body) > 1000 then raise exception 'WO_NOTE'; end if;
  insert into work_order_notes (org_id, work_order_id, author_id, body) values (w.org_id, w.id, auth.uid(), v_body);
  update work_orders set updated_at = now() where id = w.id; -- aviso en vivo a quien tenga la orden abierta
  return _wo_notes_json(w.id);
end $$;

-- FUNCTION: wo_package_remove(uuid, uuid)
CREATE FUNCTION public.wo_package_remove(p_id uuid, p_branch uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not can_work_shop(p_branch) or not has_perm('workshop.packages', p_branch) then raise exception 'PERM_DENIED'; end if;
  update workshop_packages set is_active = false, updated_at = now()
   where id = p_id and company_id = (select company_id from branches where id = p_branch);
end $$;

-- FUNCTION: wo_package_save(uuid, uuid, text, text, text, text, numeric, numeric, jsonb)
CREATE FUNCTION public.wo_package_save(p_id uuid, p_branch uuid, p_name text, p_brand text, p_model text, p_labor_desc text, p_labor_price numeric, p_std_hours numeric, p_items jsonb) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_id uuid; it jsonb; v_brand text := nullif(left(trim(coalesce(p_brand, '')), 60), '');
        v_model text := nullif(left(trim(coalesce(p_model, '')), 80), '');
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_work_shop(b.id) or not has_perm('workshop.packages', b.id) then raise exception 'PERM_DENIED'; end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'Indique el nombre'; end if;
  if v_model is not null and v_brand is null then raise exception 'WO_PKG_BRAND'; end if;
  if p_labor_price is null or p_labor_price < 0 or (p_std_hours is not null and p_std_hours < 0) then raise exception 'Precio inválido'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' then raise exception 'Agregue productos'; end if;
  for it in select * from jsonb_array_elements(p_items) loop
    if coalesce((it->>'qty')::numeric, 0) <= 0 or not exists (select 1 from products where id = (it->>'product_id')::uuid and company_id = b.company_id and deleted_at is null) then
      raise exception 'Producto inválido';
    end if;
  end loop;
  if jsonb_array_length(p_items) = 0 and p_labor_price = 0 and coalesce(trim(p_labor_desc), '') = '' then raise exception 'WO_NO_LINES'; end if;
  if exists (select 1 from workshop_packages k where k.company_id = b.company_id and k.is_active and k.id is distinct from p_id
               and _norm_label(k.name) = _norm_label(p_name)
               and _norm_label(k.brand) is not distinct from _norm_label(v_brand)
               and _norm_label(k.model) is not distinct from _norm_label(v_model)) then
    raise exception 'WO_PKG_DUP';
  end if;
  if p_id is null then
    insert into workshop_packages (org_id, company_id, name, brand, model, labor_desc, labor_price, std_hours, items, created_by)
    values (b.org_id, b.company_id, left(trim(p_name), 120), v_brand, v_model, nullif(left(trim(coalesce(p_labor_desc, '')), 200), ''),
            round(p_labor_price, 2), p_std_hours, p_items, auth.uid()) returning id into v_id;
  else
    update workshop_packages set name = left(trim(p_name), 120), brand = v_brand, model = v_model,
           labor_desc = nullif(left(trim(coalesce(p_labor_desc, '')), 200), ''),
           labor_price = round(p_labor_price, 2), std_hours = p_std_hours, items = p_items, updated_at = now()
     where id = p_id and company_id = b.company_id and is_active returning id into v_id;
    if v_id is null then raise exception 'Paquete inexistente'; end if;
  end if;
  return v_id;
end $$;

-- FUNCTION: wo_packages(uuid)
CREATE FUNCTION public.wo_packages(p_branch uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case when can_work_shop(p_branch) then
    (select coalesce(jsonb_agg(_wo_package_json(k) order by k.brand nulls first, k.model nulls first, k.name), '[]'::jsonb)
       from workshop_packages k where k.company_id = (select company_id from branches where id = p_branch) and k.is_active)
  else '[]'::jsonb end;
$$;

-- FUNCTION: wo_packages_for(uuid)
CREATE FUNCTION public.wo_packages_for(p_wo uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype; a assets%rowtype;
begin
  select * into w from work_orders where id = p_wo;
  if not found or not can_work_shop(w.branch_id) then return '[]'::jsonb; end if;
  select * into a from assets where id = w.asset_id;
  return (select coalesce(jsonb_agg(_wo_package_json(k) || jsonb_build_object('fit', z.f) order by z.f desc, k.name), '[]'::jsonb)
            from workshop_packages k cross join lateral (select _wo_package_fit(k, a) f) z
           where k.company_id = w.company_id and k.is_active and z.f > 0);
end $$;

-- FUNCTION: wo_part_receive(uuid, uuid, numeric, text)
CREATE FUNCTION public.wo_part_receive(p_request uuid, p_product uuid, p_cost numeric, p_doc_ref text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r work_order_part_requests%rowtype; w work_orders%rowtype; v_product uuid; v_sup uuid;
begin
  select * into r from work_order_part_requests where id = p_request for update;
  if not found then raise exception 'Pedido inexistente'; end if;
  select * into w from work_orders where id = r.work_order_id;
  if not can_work_shop(w.branch_id) or not has_perm('workshop.parts_receive', w.branch_id) then raise exception 'PERM_DENIED'; end if;
  if r.status not in ('requested', 'ordered') then raise exception 'WO_BAD_STEP'; end if;
  if p_cost is null or p_cost < 0 then raise exception 'Cantidad o costo inválido'; end if;
  v_product := coalesce(p_product, r.product_id);
  if v_product is null then raise exception 'WO_PART_PRODUCT'; end if;
  -- Con proveedor (y módulo de compras) queda como compra recibida; si no, entrada manual
  v_sup := case when r.supplier_id is not null and org_has_module(w.org_id, 'purchasing') then r.supplier_id end;
  perform _stock_receive(w.branch_id, v_sup, jsonb_build_array(jsonb_build_object('product_id', v_product, 'qty', r.qty, 'cost', p_cost)),
                         coalesce(nullif(trim(coalesce(p_doc_ref, '')), ''), 'OT ' || upper(left(w.id::text, 8))), null);
  update work_order_part_requests set status = 'received', product_id = v_product, unit_cost = p_cost,
         received_by = auth.uid(), received_at = now(), updated_at = now()
   where id = r.id;
  if w.status not in ('delivered', 'cancelled') and (select status from orders where id = w.order_id) = 'draft' then
    perform _wo_insert_line(w, v_product, null, r.qty, null);
  end if;
end $$;

-- FUNCTION: wo_part_request(uuid, uuid, text, numeric, uuid)
CREATE FUNCTION public.wo_part_request(p_wo uuid, p_product uuid, p_description text, p_qty numeric, p_supplier uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype; v_desc text; v_id uuid; v_company uuid;
begin
  w := _wo_for(p_wo, 'workshop.parts_order');
  if w.status in ('delivered', 'cancelled') then raise exception 'WO_CLOSED'; end if;
  if w.status not in ('received', 'diagnosing', 'waiting_approval', 'waiting_parts', 'in_progress') then raise exception 'WO_BAD_STEP'; end if;
  if p_qty is null or p_qty <= 0 or p_qty > 10000 then raise exception 'Cantidad inválida'; end if;
  select company_id into v_company from branches where id = w.branch_id;
  if p_product is not null then
    select name into v_desc from products where id = p_product and company_id = v_company and deleted_at is null;
    if v_desc is null then raise exception 'Producto no disponible'; end if;
  else
    v_desc := nullif(left(trim(coalesce(p_description, '')), 200), '');
    if v_desc is null then raise exception 'Describa el repuesto'; end if;
  end if;
  if p_supplier is not null and not exists (select 1 from suppliers where id = p_supplier and company_id = v_company and deleted_at is null) then
    raise exception 'Proveedor inexistente';
  end if;
  insert into work_order_part_requests (org_id, branch_id, work_order_id, product_id, description, qty, supplier_id, created_by)
  values (w.org_id, w.branch_id, w.id, p_product, v_desc, p_qty, p_supplier, auth.uid()) returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: wo_part_request_set(uuid, text)
CREATE FUNCTION public.wo_part_request_set(p_request uuid, p_status text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r work_order_part_requests%rowtype; w work_orders%rowtype;
begin
  select * into r from work_order_part_requests where id = p_request;
  if not found then raise exception 'Pedido inexistente'; end if;
  select * into w from work_orders where id = r.work_order_id;
  if not can_work_shop(w.branch_id) or not has_perm('workshop.parts_order', w.branch_id) then raise exception 'PERM_DENIED'; end if;
  -- "Llegó" es la entrada al inventario: se hace con wo_part_receive
  if p_status not in ('ordered', 'cancelled') or r.status not in ('requested', 'ordered') then raise exception 'WO_BAD_STEP'; end if;
  update work_order_part_requests set status = p_status, updated_at = now() where id = r.id;
end $$;

-- FUNCTION: wo_parts_pending(uuid)
CREATE FUNCTION public.wo_parts_pending(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not can_work_shop(p_branch) or not (has_perm('workshop.parts_order', p_branch) or has_perm('workshop.parts_receive', p_branch)) then
    raise exception 'PERM_DENIED';
  end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'work_order_id', r.work_order_id, 'description', r.description, 'qty', r.qty,
            'status', r.status, 'product_id', r.product_id, 'at', r.created_at,
            'supplier', (select jsonb_build_object('name', s.name, 'phone', s.phone) from suppliers s where s.id = r.supplier_id),
            'asset', (select trim(concat_ws(' ', a.brand, a.model, a.identifier)) from assets a where a.id = w.asset_id),
            'no', upper(left(w.id::text, 8))) order by r.created_at), '[]'::jsonb)
            from work_order_part_requests r join work_orders w on w.id = r.work_order_id
           where w.branch_id = p_branch and r.status in ('requested', 'ordered') and w.status not in ('delivered', 'cancelled'));
end $$;

-- FUNCTION: wo_pay_commission(uuid, uuid, date, date, numeric, boolean)
CREATE FUNCTION public.wo_pay_commission(p_branch uuid, p_user uuid, p_from date, p_to date, p_amount numeric, p_from_cash boolean) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_id uuid; v_mov uuid; v_name text;
begin
  if not can_work_shop(p_branch) or not has_perm('workshop.pay_commission', p_branch) then raise exception 'PERM_DENIED'; end if;
  perform assert_staff(p_user, p_branch, 'technician');
  if p_amount is null or p_amount <= 0 then raise exception 'Monto inválido'; end if;
  if p_from is null or p_to is null or p_to < p_from then raise exception 'WO_BAD_DATE'; end if;
  select full_name into v_name from profiles where id = p_user;
  -- Desde la caja: es un gasto del turno abierto de quien paga (misma regla que cualquier gasto de caja)
  if p_from_cash then
    v_mov := add_cash_movement('expense', p_amount, format('Comisión de taller · %s · %s a %s', v_name, p_from, p_to));
  end if;
  insert into workshop_commission_payouts (org_id, branch_id, user_id, period_from, period_to, amount, cash_movement_id, paid_by)
  values ((select org_id from branches where id = p_branch), p_branch, p_user, p_from, p_to, round(p_amount, 2), v_mov, auth.uid())
  returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: wo_public(uuid)
CREATE FUNCTION public.wo_public(p_token uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype; o orders%rowtype; v_paid numeric;
begin
  select * into w from work_orders where public_token = p_token;
  if not found then return null; end if;
  select * into o from orders where id = w.order_id;
  v_paid := coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0);
  return jsonb_build_object(
    'no', upper(left(w.id::text, 8)), 'status', w.status, 'problem', w.problem_reported, 'diagnosis', w.diagnosis,
    'received_at', w.received_at, 'promised_at', w.promised_at, 'delivered_at', w.delivered_at,
    'odometer', w.odometer, 'odometer_out', w.odometer_out, 'warranty_days', w.warranty_days,
    'quote_sent_at', w.quote_sent_at, 'approved_at', w.approved_at, 'checklist', w.checklist, 'accessories', w.accessories,
    'warranty', w.warranty_of is not null,
    'next_service_date', w.next_service_date, 'next_service_km', w.next_service_km, 'next_service_note', w.next_service_note,
    'currency', o.currency, 'invoiced', o.status = 'confirmed',
    'total', case when o.status = 'confirmed' then o.total_amount else coalesce((select sum(line_total) from order_items where order_id = o.id), 0) end,
    'advance', wo_advance_total(w.id),
    'due', case when o.status = 'confirmed' then greatest(o.total_amount - v_paid, 0) end,
    'can_approve', w.status = 'waiting_approval' and o.status = 'draft' and exists (select 1 from order_items where order_id = o.id),
    'can_decide', w.status not in ('delivered', 'cancelled', 'done') and o.status = 'draft',
    'signed', exists (select 1 from work_order_files f where f.work_order_id = w.id and f.kind = 'signature'),
    'survey', case when w.survey_at is not null then w.survey_rating end,
    'review_url', case when w.survey_rating >= 4 then (select review_url from companies where id = w.company_id) end,
    'business', (select jsonb_build_object('name', coalesce(nullif(org.name, ''), co.legal_name), 'logo', org.logo_path, 'address', b.address)
                   from organizations org join companies co on co.org_id = org.id join branches b on b.company_id = co.id
                  where b.id = w.branch_id),
    'customer', (select c.name from customers c where c.id = o.customer_id),
    'asset', (select jsonb_build_object('kind', a.kind, 'brand', a.brand, 'model', a.model, 'identifier', a.identifier, 'year', a.year, 'color', a.color)
                from assets a where a.id = w.asset_id),
    'inspection', (select coalesce(jsonb_agg(jsonb_build_object('id', i.id, 'item', i.item, 'status', i.status, 'note', i.note,
                'estimate', i.estimate, 'photo', i.photo_path is not null, 'decision', i.decision) order by i.item), '[]'::jsonb)
                from work_order_inspections i where i.work_order_id = w.id),
    'repair', _wo_repair_json(w),
    'lines', (select coalesce(jsonb_agg(jsonb_build_object('kind', i.item_kind, 'description', i.description, 'qty', i.qty,
                'price', i.unit_price, 'total', i.line_total) order by i.created_at), '[]'::jsonb)
                from order_items i where i.order_id = o.id));
end $$;

-- FUNCTION: wo_public_approve(uuid)
CREATE FUNCTION public.wo_public_approve(p_token uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype; v_status order_status;
begin
  select * into w from work_orders where public_token = p_token for update;
  if not found then raise exception 'Orden inexistente'; end if;
  select status into v_status from orders where id = w.order_id;
  if w.status <> 'waiting_approval' or v_status <> 'draft' or not exists (select 1 from order_items where order_id = w.order_id) then
    raise exception 'WO_BAD_STEP';
  end if;
  update work_orders set approved_at = now(), approved_by = null, approval_note = 'Aprobado por el cliente en línea', updated_at = now()
   where id = w.id;
  perform set_work_order_status(w.id, 'in_progress');
end $$;

-- FUNCTION: wo_public_file(uuid, uuid)
CREATE FUNCTION public.wo_public_file(p_token uuid, p_inspection uuid) RETURNS text
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case when p_inspection is null then
           (select f.path from work_orders w join work_order_files f on f.work_order_id = w.id and f.kind = 'signature'
             where w.public_token = p_token order by f.created_at desc limit 1)
         else (select i.photo_path from work_orders w join work_order_inspections i on i.work_order_id = w.id
                where w.public_token = p_token and i.id = p_inspection) end;
$$;

-- FUNCTION: wo_public_inspection_decide(uuid, uuid, boolean)
CREATE FUNCTION public.wo_public_inspection_decide(p_token uuid, p_id uuid, p_approve boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype;
begin
  select * into w from work_orders where public_token = p_token;
  if not found or w.status in ('delivered', 'cancelled', 'done')
     or not exists (select 1 from work_order_inspections where id = p_id and work_order_id = w.id) then
    raise exception 'WO_BAD_STEP';
  end if;
  perform _wo_inspection_decide(p_id, p_approve);
end $$;

-- FUNCTION: wo_public_survey(uuid, integer, text)
CREATE FUNCTION public.wo_public_survey(p_token uuid, p_rating integer, p_comment text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if p_rating is null or p_rating < 1 or p_rating > 5 then raise exception 'WO_BAD_STEP'; end if;
  update work_orders set survey_rating = p_rating, survey_comment = nullif(left(trim(coalesce(p_comment, '')), 500), ''), survey_at = now()
   where public_token = p_token and status = 'delivered' and survey_at is null;
  if not found then raise exception 'WO_BAD_STEP'; end if;
end $$;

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

-- FUNCTION: wo_reminder_sent(uuid)
CREATE FUNCTION public.wo_reminder_sent(p_wo uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype;
begin
  select * into w from work_orders where id = p_wo;
  if not found or not can_work_shop(w.branch_id) or not has_perm('workshop.reminders', w.branch_id) then raise exception 'PERM_DENIED'; end if;
  update work_orders set reminder_sent_at = now() where id = w.id;
end $$;

-- FUNCTION: wo_reminders(uuid)
CREATE FUNCTION public.wo_reminders(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not can_work_shop(p_branch) or not has_perm('workshop.reminders', p_branch) then raise exception 'PERM_DENIED'; end if;
  -- Vencidos o que vencen en los próximos 15 días, del último servicio de cada vehículo
  return (select coalesce(jsonb_agg(jsonb_build_object('id', w.id, 'due', w.next_service_date, 'km', w.next_service_km,
            'note', w.next_service_note, 'sent_at', w.reminder_sent_at, 'customer', c.name, 'phone', c.phone,
            'asset', trim(concat_ws(' ', a.brand, a.model, a.identifier))) order by w.next_service_date), '[]'::jsonb)
            from work_orders w join orders o on o.id = w.order_id join customers c on c.id = o.customer_id
            left join assets a on a.id = w.asset_id
           where w.branch_id = p_branch and w.status = 'delivered' and w.next_service_date is not null
             and w.next_service_date <= current_date + 15
             and not exists (select 1 from work_orders n where n.asset_id = w.asset_id and n.received_at > w.received_at and n.status <> 'cancelled'));
end $$;

-- FUNCTION: wo_remove_line(uuid)
CREATE FUNCTION public.wo_remove_line(p_item uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare i order_items%rowtype; w work_orders%rowtype;
begin
  select * into i from order_items where id = p_item;
  if not found then raise exception 'Ítem inexistente'; end if;
  w := _wo_for((select x.id from work_orders x where x.order_id = i.order_id), 'workshop.remove_line');
  perform _wo_assert_lines_open(w);
  delete from order_items where id = i.id;
  perform _wo_check_advance(w.id);
end $$;

-- FUNCTION: wo_set_checklist(uuid, jsonb, text, text)
CREATE FUNCTION public.wo_set_checklist(p_wo uuid, p_checklist jsonb, p_accessories text, p_unlock_code text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.create');
  if w.status in ('delivered', 'cancelled') then raise exception 'WO_CLOSED'; end if;
  if jsonb_typeof(coalesce(p_checklist, '{}'::jsonb)) <> 'object' then raise exception 'Checklist inválido'; end if;
  update work_orders set checklist = coalesce(p_checklist, '{}'::jsonb),
         accessories = nullif(left(trim(coalesce(p_accessories, '')), 500), ''),
         unlock_code = nullif(left(trim(coalesce(p_unlock_code, '')), 100), ''), updated_at = now()
   where id = w.id;
end $$;

-- FUNCTION: wo_set_commission(uuid, uuid, numeric)
CREATE FUNCTION public.wo_set_commission(p_branch uuid, p_user uuid, p_pct numeric) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_branch_manager(p_branch) then raise exception 'PERM_DENIED'; end if;
  if p_pct is null or p_pct < 0 or p_pct > 100 then raise exception 'Porcentaje inválido'; end if;
  perform assert_staff(p_user, p_branch, 'technician');
  insert into workshop_tech_rates (branch_id, user_id, commission_pct) values (p_branch, p_user, round(p_pct, 2))
  on conflict (branch_id, user_id) do update set commission_pct = excluded.commission_pct, updated_at = now();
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

-- FUNCTION: wo_set_fee(uuid, numeric)
CREATE FUNCTION public.wo_set_fee(p_wo uuid, p_fee numeric) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.diag_fee');
  if w.status in ('delivered', 'cancelled') or w.declined_at is not null then raise exception 'WO_CLOSED'; end if;
  if exists (select 1 from orders where id = w.order_id and status <> 'draft') then raise exception 'La orden ya fue facturada'; end if;
  if p_fee is null or p_fee < 0 then raise exception 'Monto inválido'; end if;
  update work_orders set diagnostic_fee = round(p_fee, 2), updated_at = now() where id = w.id;
end $$;

-- FUNCTION: wo_set_line_price(uuid, numeric)
CREATE FUNCTION public.wo_set_line_price(p_item uuid, p_price numeric) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare i order_items%rowtype; w work_orders%rowtype;
begin
  select * into i from order_items where id = p_item;
  if not found then raise exception 'Ítem inexistente'; end if;
  w := _wo_for((select x.id from work_orders x where x.order_id = i.order_id), 'workshop.price');
  perform _wo_assert_lines_open(w);
  if p_price is null or p_price < 0 then raise exception 'Precio inválido'; end if;
  update order_items set unit_price = round(p_price, 2) where id = i.id;
  perform _wo_check_advance(w.id);
end $$;

-- FUNCTION: wo_set_location(uuid, text)
CREATE FUNCTION public.wo_set_location(p_wo uuid, p_location text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype; v text := nullif(btrim(regexp_replace(coalesce(p_location, ''), '\s+', ' ', 'g')), '');
begin
  w := _wo_for(p_wo, 'workshop.location');
  if w.status in ('delivered', 'cancelled') then raise exception 'WO_CLOSED'; end if;
  if length(v) > 40 then raise exception 'WO_LOCATION'; end if;
  update work_orders set location = v, updated_at = now() where id = w.id;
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

-- FUNCTION: wo_set_tests(uuid, text, jsonb)
CREATE FUNCTION public.wo_set_tests(p_wo uuid, p_stage text, p_tests jsonb) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.tests');
  if w.status in ('delivered', 'cancelled') then raise exception 'WO_CLOSED'; end if;
  if p_stage not in ('before', 'after') then raise exception 'WO_BAD_STEP'; end if;
  if p_stage = 'after' and w.status not in ('in_progress', 'done') then raise exception 'WO_BAD_STEP'; end if;
  if not _tests_valid(p_tests) then raise exception 'WO_TESTS'; end if;
  update work_orders set tests = jsonb_set(coalesce(tests, '{}'::jsonb), array[p_stage], coalesce(p_tests, '{}'::jsonb)), updated_at = now()
   where id = w.id;
end $$;

-- FUNCTION: wo_storage_bill(uuid)
CREATE FUNCTION public.wo_storage_bill(p_wo uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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

-- FUNCTION: wo_storage_waive(uuid)
CREATE FUNCTION public.wo_storage_waive(p_wo uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.storage_waive');
  if w.status <> 'done' then raise exception 'WO_NOT_DONE'; end if;
  update work_orders set storage_waived_at = now(), storage_waived_by = auth.uid(), updated_at = now() where id = w.id;
end $$;

-- FUNCTION: wo_suppliers(uuid)
CREATE FUNCTION public.wo_suppliers(p_branch uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case when can_work_shop(p_branch) and has_perm('workshop.parts_order', p_branch) then
    (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'name', s.name, 'phone', s.phone) order by s.name), '[]'::jsonb)
       from suppliers s where s.company_id = (select company_id from branches where id = p_branch) and s.deleted_at is null)
  else '[]'::jsonb end;
$$;

-- FUNCTION: wo_take_advance(uuid, public.payment_method, numeric)
CREATE FUNCTION public.wo_take_advance(p_wo uuid, p_method public.payment_method, p_amount numeric) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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
end $$;

-- FUNCTION: wo_unclaimed(uuid)
CREATE FUNCTION public.wo_unclaimed(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; c companies%rowtype; v_now timestamptz := now();
begin
  b := _units_branch(p_branch, 'workshop.unclaimed');
  select * into c from companies where id = b.company_id;
  return jsonb_build_object(
    'notice_days', c.unclaimed_notice_days, 'limit_days', c.unclaimed_limit_days, 'final_days', c.unclaimed_final_days,
    'storage_fee', c.unclaimed_storage_fee,
    'products', case when has_perm('workshop.abandon', b.id) then (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name) order by p.name), '[]'::jsonb)
                  from products p where p.company_id = b.company_id and p.serialized and p.is_active and p.deleted_at is null) else '[]'::jsonb end,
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

-- FUNCTION: wo_unclaimed_notice(uuid)
CREATE FUNCTION public.wo_unclaimed_notice(p_wo uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype;
begin
  w := _wo_for(p_wo, 'workshop.unclaimed');
  if _workshop_profile((select company_id from branches where id = w.branch_id)) <> 'devices' then raise exception 'UNITS_PROFILE'; end if;
  if w.status <> 'done' then raise exception 'WO_BAD_STEP'; end if;
  update work_orders set unclaimed_notices = least(unclaimed_notices + 1, 999), unclaimed_notified_at = now(),
         unclaimed_final_at = coalesce(unclaimed_final_at, case when coalesce(_wo_pickup_until(w) < branch_today(w.branch_id), false) then now() end)
   where id = w.id;
end $$;

-- FUNCTION: wo_visible(public.work_orders)
CREATE FUNCTION public.wo_visible(w public.work_orders) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select has_perm('workshop.view_all', w.branch_id)
      or w.technician_id = auth.uid()
      or (has_branch_role(w.branch_id, '{cashier}')
          and (w.status in ('done', 'delivered')
               or (w.status <> 'cancelled' and has_perm('workshop.advance', w.branch_id))));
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
    'manager', is_branch_manager(p_branch),
    'technicians', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.full_name) order by p.full_name), '[]'::jsonb)
                      from memberships m join profiles p on p.id = m.user_id
                     where m.branch_id = p_branch and m.role = 'technician' and m.is_active and m.deleted_at is null),
    'clock', (select jsonb_build_object('work_order_id', t.work_order_id, 'since', t.started_at) from work_order_time t
               where t.user_id = auth.uid() and t.ended_at is null limit 1),
    'orders', (select coalesce(jsonb_agg(jsonb_build_object(
                 'id', w.id, 'location', w.location, 'status', w.status, 'problem', w.problem_reported, 'received_at', w.received_at,
                 'promised_at', w.promised_at, 'customer', c.name, 'phone', c.phone,
                 'asset', trim(concat_ws(' ', a.brand, a.model)), 'plate', a.identifier, 'kind', a.kind,
                 'technician', (select full_name from profiles where id = w.technician_id),
                 'warranty', w.warranty_of is not null,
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

-- TRIGGER: work_order_part_requests live_work_order_parts
CREATE TRIGGER live_work_order_parts AFTER INSERT OR UPDATE ON public.work_order_part_requests FOR EACH ROW EXECUTE FUNCTION public.live_ping('workshop');

-- TRIGGER: work_orders live_work_orders
CREATE TRIGGER live_work_orders AFTER INSERT OR UPDATE ON public.work_orders FOR EACH ROW EXECUTE FUNCTION public.live_ping('workshop');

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

-- ROW SECURITY: work_order_advances
ALTER TABLE public.work_order_advances ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: work_order_events
ALTER TABLE public.work_order_events ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: work_order_files
ALTER TABLE public.work_order_files ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: work_order_inspections
ALTER TABLE public.work_order_inspections ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: work_order_notes
ALTER TABLE public.work_order_notes ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: work_order_part_requests
ALTER TABLE public.work_order_part_requests ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: work_order_time
ALTER TABLE public.work_order_time ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: work_orders
ALTER TABLE public.work_orders ENABLE ROW LEVEL SECURITY;

-- ======================================================================
-- Permisos (GRANT/REVOKE)
-- ======================================================================

-- ACL: TABLE work_orders
GRANT ALL ON TABLE public.work_orders TO authenticated;
GRANT ALL ON TABLE public.work_orders TO service_role;

-- ACL: TABLE work_order_inspections
GRANT ALL ON TABLE public.work_order_inspections TO authenticated;
GRANT ALL ON TABLE public.work_order_inspections TO service_role;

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

-- ACL: FUNCTION wo_abandon(p_wo uuid, p_destination text, p_product uuid, p_condition text)
REVOKE ALL ON FUNCTION public.wo_abandon(p_wo uuid, p_destination text, p_product uuid, p_condition text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_abandon(p_wo uuid, p_destination text, p_product uuid, p_condition text) TO authenticated;
GRANT ALL ON FUNCTION public.wo_abandon(p_wo uuid, p_destination text, p_product uuid, p_condition text) TO service_role;

-- ACL: FUNCTION wo_add_line(p_wo uuid, p_product uuid, p_description text, p_qty numeric, p_price numeric)
REVOKE ALL ON FUNCTION public.wo_add_line(p_wo uuid, p_product uuid, p_description text, p_qty numeric, p_price numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_add_line(p_wo uuid, p_product uuid, p_description text, p_qty numeric, p_price numeric) TO authenticated;
GRANT ALL ON FUNCTION public.wo_add_line(p_wo uuid, p_product uuid, p_description text, p_qty numeric, p_price numeric) TO service_role;

-- ACL: FUNCTION wo_add_package(p_wo uuid, p_package uuid)
REVOKE ALL ON FUNCTION public.wo_add_package(p_wo uuid, p_package uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_add_package(p_wo uuid, p_package uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_add_package(p_wo uuid, p_package uuid) TO service_role;

-- ACL: FUNCTION wo_advance_total(p_wo uuid)
REVOKE ALL ON FUNCTION public.wo_advance_total(p_wo uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_advance_total(p_wo uuid) TO service_role;

-- ACL: FUNCTION wo_appointment_save(p_id uuid, p_branch uuid, p_customer uuid, p_asset uuid, p_name text, p_phone text, p_vehicle text, p_at timestamp with time zone, p_reason text)
REVOKE ALL ON FUNCTION public.wo_appointment_save(p_id uuid, p_branch uuid, p_customer uuid, p_asset uuid, p_name text, p_phone text, p_vehicle text, p_at timestamp with time zone, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_appointment_save(p_id uuid, p_branch uuid, p_customer uuid, p_asset uuid, p_name text, p_phone text, p_vehicle text, p_at timestamp with time zone, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION public.wo_appointment_save(p_id uuid, p_branch uuid, p_customer uuid, p_asset uuid, p_name text, p_phone text, p_vehicle text, p_at timestamp with time zone, p_reason text) TO service_role;

-- ACL: FUNCTION wo_appointment_set(p_id uuid, p_status text)
REVOKE ALL ON FUNCTION public.wo_appointment_set(p_id uuid, p_status text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_appointment_set(p_id uuid, p_status text) TO authenticated;
GRANT ALL ON FUNCTION public.wo_appointment_set(p_id uuid, p_status text) TO service_role;

-- ACL: FUNCTION wo_appointments(p_branch uuid, p_from date, p_to date)
REVOKE ALL ON FUNCTION public.wo_appointments(p_branch uuid, p_from date, p_to date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_appointments(p_branch uuid, p_from date, p_to date) TO authenticated;
GRANT ALL ON FUNCTION public.wo_appointments(p_branch uuid, p_from date, p_to date) TO service_role;

-- ACL: FUNCTION wo_approve(p_wo uuid, p_declined uuid[], p_note text, p_waiting_parts boolean)
REVOKE ALL ON FUNCTION public.wo_approve(p_wo uuid, p_declined uuid[], p_note text, p_waiting_parts boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_approve(p_wo uuid, p_declined uuid[], p_note text, p_waiting_parts boolean) TO authenticated;
GRANT ALL ON FUNCTION public.wo_approve(p_wo uuid, p_declined uuid[], p_note text, p_waiting_parts boolean) TO service_role;

-- ACL: FUNCTION wo_asset_history(p_asset uuid)
REVOKE ALL ON FUNCTION public.wo_asset_history(p_asset uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_asset_history(p_asset uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_asset_history(p_asset uuid) TO service_role;

-- ACL: FUNCTION wo_booking_decide(p_id uuid, p_accept boolean)
REVOKE ALL ON FUNCTION public.wo_booking_decide(p_id uuid, p_accept boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_booking_decide(p_id uuid, p_accept boolean) TO authenticated;
GRANT ALL ON FUNCTION public.wo_booking_decide(p_id uuid, p_accept boolean) TO service_role;

-- ACL: FUNCTION wo_booking_pending(p_branch uuid)
REVOKE ALL ON FUNCTION public.wo_booking_pending(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_booking_pending(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_booking_pending(p_branch uuid) TO service_role;

-- ACL: FUNCTION wo_booking_public(p_token uuid)
REVOKE ALL ON FUNCTION public.wo_booking_public(p_token uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_booking_public(p_token uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_booking_public(p_token uuid) TO service_role;
GRANT ALL ON FUNCTION public.wo_booking_public(p_token uuid) TO anon;

-- ACL: FUNCTION wo_booking_request(p_token uuid, p_slot timestamp with time zone, p_name text, p_phone text, p_vehicle text, p_reason text)
REVOKE ALL ON FUNCTION public.wo_booking_request(p_token uuid, p_slot timestamp with time zone, p_name text, p_phone text, p_vehicle text, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_booking_request(p_token uuid, p_slot timestamp with time zone, p_name text, p_phone text, p_vehicle text, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION public.wo_booking_request(p_token uuid, p_slot timestamp with time zone, p_name text, p_phone text, p_vehicle text, p_reason text) TO service_role;
GRANT ALL ON FUNCTION public.wo_booking_request(p_token uuid, p_slot timestamp with time zone, p_name text, p_phone text, p_vehicle text, p_reason text) TO anon;

-- ACL: FUNCTION wo_cancel(p_wo uuid)
REVOKE ALL ON FUNCTION public.wo_cancel(p_wo uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_cancel(p_wo uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_cancel(p_wo uuid) TO service_role;

-- ACL: FUNCTION wo_clock(p_wo uuid, p_on boolean)
REVOKE ALL ON FUNCTION public.wo_clock(p_wo uuid, p_on boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_clock(p_wo uuid, p_on boolean) TO authenticated;
GRANT ALL ON FUNCTION public.wo_clock(p_wo uuid, p_on boolean) TO service_role;

-- ACL: FUNCTION wo_create(p_branch uuid, p_customer uuid, p_customer_name text, p_customer_phone text, p_asset uuid, p_kind public.asset_kind, p_brand text, p_model text, p_identifier text, p_year integer, p_color text, p_odometer integer, p_problem text, p_technician uuid, p_promised_at timestamp with time zone, p_checklist jsonb, p_accessories text, p_unlock_code text, p_warranty_of uuid, p_appointment uuid, p_owner_change boolean)
REVOKE ALL ON FUNCTION public.wo_create(p_branch uuid, p_customer uuid, p_customer_name text, p_customer_phone text, p_asset uuid, p_kind public.asset_kind, p_brand text, p_model text, p_identifier text, p_year integer, p_color text, p_odometer integer, p_problem text, p_technician uuid, p_promised_at timestamp with time zone, p_checklist jsonb, p_accessories text, p_unlock_code text, p_warranty_of uuid, p_appointment uuid, p_owner_change boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_create(p_branch uuid, p_customer uuid, p_customer_name text, p_customer_phone text, p_asset uuid, p_kind public.asset_kind, p_brand text, p_model text, p_identifier text, p_year integer, p_color text, p_odometer integer, p_problem text, p_technician uuid, p_promised_at timestamp with time zone, p_checklist jsonb, p_accessories text, p_unlock_code text, p_warranty_of uuid, p_appointment uuid, p_owner_change boolean) TO authenticated;
GRANT ALL ON FUNCTION public.wo_create(p_branch uuid, p_customer uuid, p_customer_name text, p_customer_phone text, p_asset uuid, p_kind public.asset_kind, p_brand text, p_model text, p_identifier text, p_year integer, p_color text, p_odometer integer, p_problem text, p_technician uuid, p_promised_at timestamp with time zone, p_checklist jsonb, p_accessories text, p_unlock_code text, p_warranty_of uuid, p_appointment uuid, p_owner_change boolean) TO service_role;

-- ACL: FUNCTION wo_decline(p_wo uuid, p_label text)
REVOKE ALL ON FUNCTION public.wo_decline(p_wo uuid, p_label text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_decline(p_wo uuid, p_label text) TO authenticated;
GRANT ALL ON FUNCTION public.wo_decline(p_wo uuid, p_label text) TO service_role;

-- ACL: FUNCTION wo_deliver(p_wo uuid, p_odometer_out integer, p_warranty_days integer, p_next_date date, p_next_km integer, p_next_note text)
REVOKE ALL ON FUNCTION public.wo_deliver(p_wo uuid, p_odometer_out integer, p_warranty_days integer, p_next_date date, p_next_km integer, p_next_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_deliver(p_wo uuid, p_odometer_out integer, p_warranty_days integer, p_next_date date, p_next_km integer, p_next_note text) TO authenticated;
GRANT ALL ON FUNCTION public.wo_deliver(p_wo uuid, p_odometer_out integer, p_warranty_days integer, p_next_date date, p_next_km integer, p_next_note text) TO service_role;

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

-- ACL: FUNCTION wo_followup_contact(p_id uuid)
REVOKE ALL ON FUNCTION public.wo_followup_contact(p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_followup_contact(p_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_followup_contact(p_id uuid) TO service_role;

-- ACL: FUNCTION wo_followup_dismiss(p_id uuid)
REVOKE ALL ON FUNCTION public.wo_followup_dismiss(p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_followup_dismiss(p_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_followup_dismiss(p_id uuid) TO service_role;

-- ACL: FUNCTION wo_followups(p_branch uuid)
REVOKE ALL ON FUNCTION public.wo_followups(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_followups(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_followups(p_branch uuid) TO service_role;

-- ACL: FUNCTION wo_hours(p_wo uuid, p_user uuid)
REVOKE ALL ON FUNCTION public.wo_hours(p_wo uuid, p_user uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_hours(p_wo uuid, p_user uuid) TO service_role;

-- ACL: FUNCTION wo_identifier_check(p_branch uuid, p_identifier text, p_kind text, p_customer uuid)
REVOKE ALL ON FUNCTION public.wo_identifier_check(p_branch uuid, p_identifier text, p_kind text, p_customer uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_identifier_check(p_branch uuid, p_identifier text, p_kind text, p_customer uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_identifier_check(p_branch uuid, p_identifier text, p_kind text, p_customer uuid) TO service_role;

-- ACL: FUNCTION wo_inspection_decide(p_id uuid, p_approve boolean)
REVOKE ALL ON FUNCTION public.wo_inspection_decide(p_id uuid, p_approve boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_inspection_decide(p_id uuid, p_approve boolean) TO authenticated;
GRANT ALL ON FUNCTION public.wo_inspection_decide(p_id uuid, p_approve boolean) TO service_role;

-- ACL: FUNCTION wo_inspection_set(p_wo uuid, p_item text, p_status text, p_note text, p_estimate numeric, p_photo text)
REVOKE ALL ON FUNCTION public.wo_inspection_set(p_wo uuid, p_item text, p_status text, p_note text, p_estimate numeric, p_photo text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_inspection_set(p_wo uuid, p_item text, p_status text, p_note text, p_estimate numeric, p_photo text) TO authenticated;
GRANT ALL ON FUNCTION public.wo_inspection_set(p_wo uuid, p_item text, p_status text, p_note text, p_estimate numeric, p_photo text) TO service_role;

-- ACL: FUNCTION wo_invoice(p_wo uuid, p_credit_days integer)
REVOKE ALL ON FUNCTION public.wo_invoice(p_wo uuid, p_credit_days integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_invoice(p_wo uuid, p_credit_days integer) TO authenticated;
GRANT ALL ON FUNCTION public.wo_invoice(p_wo uuid, p_credit_days integer) TO service_role;

-- ACL: FUNCTION wo_lookup(p_branch uuid, p_q text)
REVOKE ALL ON FUNCTION public.wo_lookup(p_branch uuid, p_q text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_lookup(p_branch uuid, p_q text) TO authenticated;
GRANT ALL ON FUNCTION public.wo_lookup(p_branch uuid, p_q text) TO service_role;

-- ACL: FUNCTION wo_my_perms(p_branch uuid)
REVOKE ALL ON FUNCTION public.wo_my_perms(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_my_perms(p_branch uuid) TO service_role;

-- ACL: FUNCTION wo_note_add(p_wo uuid, p_body text)
REVOKE ALL ON FUNCTION public.wo_note_add(p_wo uuid, p_body text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_note_add(p_wo uuid, p_body text) TO authenticated;
GRANT ALL ON FUNCTION public.wo_note_add(p_wo uuid, p_body text) TO service_role;

-- ACL: FUNCTION wo_package_remove(p_id uuid, p_branch uuid)
REVOKE ALL ON FUNCTION public.wo_package_remove(p_id uuid, p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_package_remove(p_id uuid, p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_package_remove(p_id uuid, p_branch uuid) TO service_role;

-- ACL: FUNCTION wo_package_save(p_id uuid, p_branch uuid, p_name text, p_brand text, p_model text, p_labor_desc text, p_labor_price numeric, p_std_hours numeric, p_items jsonb)
REVOKE ALL ON FUNCTION public.wo_package_save(p_id uuid, p_branch uuid, p_name text, p_brand text, p_model text, p_labor_desc text, p_labor_price numeric, p_std_hours numeric, p_items jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_package_save(p_id uuid, p_branch uuid, p_name text, p_brand text, p_model text, p_labor_desc text, p_labor_price numeric, p_std_hours numeric, p_items jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.wo_package_save(p_id uuid, p_branch uuid, p_name text, p_brand text, p_model text, p_labor_desc text, p_labor_price numeric, p_std_hours numeric, p_items jsonb) TO service_role;

-- ACL: FUNCTION wo_packages(p_branch uuid)
REVOKE ALL ON FUNCTION public.wo_packages(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_packages(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_packages(p_branch uuid) TO service_role;

-- ACL: FUNCTION wo_packages_for(p_wo uuid)
REVOKE ALL ON FUNCTION public.wo_packages_for(p_wo uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_packages_for(p_wo uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_packages_for(p_wo uuid) TO service_role;

-- ACL: FUNCTION wo_part_receive(p_request uuid, p_product uuid, p_cost numeric, p_doc_ref text)
REVOKE ALL ON FUNCTION public.wo_part_receive(p_request uuid, p_product uuid, p_cost numeric, p_doc_ref text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_part_receive(p_request uuid, p_product uuid, p_cost numeric, p_doc_ref text) TO authenticated;
GRANT ALL ON FUNCTION public.wo_part_receive(p_request uuid, p_product uuid, p_cost numeric, p_doc_ref text) TO service_role;

-- ACL: FUNCTION wo_part_request(p_wo uuid, p_product uuid, p_description text, p_qty numeric, p_supplier uuid)
REVOKE ALL ON FUNCTION public.wo_part_request(p_wo uuid, p_product uuid, p_description text, p_qty numeric, p_supplier uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_part_request(p_wo uuid, p_product uuid, p_description text, p_qty numeric, p_supplier uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_part_request(p_wo uuid, p_product uuid, p_description text, p_qty numeric, p_supplier uuid) TO service_role;

-- ACL: FUNCTION wo_part_request_set(p_request uuid, p_status text)
REVOKE ALL ON FUNCTION public.wo_part_request_set(p_request uuid, p_status text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_part_request_set(p_request uuid, p_status text) TO authenticated;
GRANT ALL ON FUNCTION public.wo_part_request_set(p_request uuid, p_status text) TO service_role;

-- ACL: FUNCTION wo_parts_pending(p_branch uuid)
REVOKE ALL ON FUNCTION public.wo_parts_pending(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_parts_pending(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_parts_pending(p_branch uuid) TO service_role;

-- ACL: FUNCTION wo_pay_commission(p_branch uuid, p_user uuid, p_from date, p_to date, p_amount numeric, p_from_cash boolean)
REVOKE ALL ON FUNCTION public.wo_pay_commission(p_branch uuid, p_user uuid, p_from date, p_to date, p_amount numeric, p_from_cash boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_pay_commission(p_branch uuid, p_user uuid, p_from date, p_to date, p_amount numeric, p_from_cash boolean) TO authenticated;
GRANT ALL ON FUNCTION public.wo_pay_commission(p_branch uuid, p_user uuid, p_from date, p_to date, p_amount numeric, p_from_cash boolean) TO service_role;

-- ACL: FUNCTION wo_public(p_token uuid)
REVOKE ALL ON FUNCTION public.wo_public(p_token uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_public(p_token uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_public(p_token uuid) TO service_role;
GRANT ALL ON FUNCTION public.wo_public(p_token uuid) TO anon;

-- ACL: FUNCTION wo_public_approve(p_token uuid)
REVOKE ALL ON FUNCTION public.wo_public_approve(p_token uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_public_approve(p_token uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_public_approve(p_token uuid) TO service_role;
GRANT ALL ON FUNCTION public.wo_public_approve(p_token uuid) TO anon;

-- ACL: FUNCTION wo_public_file(p_token uuid, p_inspection uuid)
REVOKE ALL ON FUNCTION public.wo_public_file(p_token uuid, p_inspection uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_public_file(p_token uuid, p_inspection uuid) TO service_role;

-- ACL: FUNCTION wo_public_inspection_decide(p_token uuid, p_id uuid, p_approve boolean)
REVOKE ALL ON FUNCTION public.wo_public_inspection_decide(p_token uuid, p_id uuid, p_approve boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_public_inspection_decide(p_token uuid, p_id uuid, p_approve boolean) TO authenticated;
GRANT ALL ON FUNCTION public.wo_public_inspection_decide(p_token uuid, p_id uuid, p_approve boolean) TO service_role;
GRANT ALL ON FUNCTION public.wo_public_inspection_decide(p_token uuid, p_id uuid, p_approve boolean) TO anon;

-- ACL: FUNCTION wo_public_survey(p_token uuid, p_rating integer, p_comment text)
REVOKE ALL ON FUNCTION public.wo_public_survey(p_token uuid, p_rating integer, p_comment text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_public_survey(p_token uuid, p_rating integer, p_comment text) TO authenticated;
GRANT ALL ON FUNCTION public.wo_public_survey(p_token uuid, p_rating integer, p_comment text) TO service_role;
GRANT ALL ON FUNCTION public.wo_public_survey(p_token uuid, p_rating integer, p_comment text) TO anon;

-- ACL: FUNCTION wo_quote_sent(p_wo uuid)
REVOKE ALL ON FUNCTION public.wo_quote_sent(p_wo uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_quote_sent(p_wo uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_quote_sent(p_wo uuid) TO service_role;

-- ACL: FUNCTION wo_reminder_sent(p_wo uuid)
REVOKE ALL ON FUNCTION public.wo_reminder_sent(p_wo uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_reminder_sent(p_wo uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_reminder_sent(p_wo uuid) TO service_role;

-- ACL: FUNCTION wo_reminders(p_branch uuid)
REVOKE ALL ON FUNCTION public.wo_reminders(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_reminders(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_reminders(p_branch uuid) TO service_role;

-- ACL: FUNCTION wo_remove_line(p_item uuid)
REVOKE ALL ON FUNCTION public.wo_remove_line(p_item uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_remove_line(p_item uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_remove_line(p_item uuid) TO service_role;

-- ACL: FUNCTION wo_set_checklist(p_wo uuid, p_checklist jsonb, p_accessories text, p_unlock_code text)
REVOKE ALL ON FUNCTION public.wo_set_checklist(p_wo uuid, p_checklist jsonb, p_accessories text, p_unlock_code text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_set_checklist(p_wo uuid, p_checklist jsonb, p_accessories text, p_unlock_code text) TO authenticated;
GRANT ALL ON FUNCTION public.wo_set_checklist(p_wo uuid, p_checklist jsonb, p_accessories text, p_unlock_code text) TO service_role;

-- ACL: FUNCTION wo_set_commission(p_branch uuid, p_user uuid, p_pct numeric)
REVOKE ALL ON FUNCTION public.wo_set_commission(p_branch uuid, p_user uuid, p_pct numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_set_commission(p_branch uuid, p_user uuid, p_pct numeric) TO authenticated;
GRANT ALL ON FUNCTION public.wo_set_commission(p_branch uuid, p_user uuid, p_pct numeric) TO service_role;

-- ACL: FUNCTION wo_set_diagnosis(p_wo uuid, p_diagnosis text)
REVOKE ALL ON FUNCTION public.wo_set_diagnosis(p_wo uuid, p_diagnosis text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_set_diagnosis(p_wo uuid, p_diagnosis text) TO authenticated;
GRANT ALL ON FUNCTION public.wo_set_diagnosis(p_wo uuid, p_diagnosis text) TO service_role;

-- ACL: FUNCTION wo_set_fee(p_wo uuid, p_fee numeric)
REVOKE ALL ON FUNCTION public.wo_set_fee(p_wo uuid, p_fee numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_set_fee(p_wo uuid, p_fee numeric) TO authenticated;
GRANT ALL ON FUNCTION public.wo_set_fee(p_wo uuid, p_fee numeric) TO service_role;

-- ACL: FUNCTION wo_set_line_price(p_item uuid, p_price numeric)
REVOKE ALL ON FUNCTION public.wo_set_line_price(p_item uuid, p_price numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_set_line_price(p_item uuid, p_price numeric) TO authenticated;
GRANT ALL ON FUNCTION public.wo_set_line_price(p_item uuid, p_price numeric) TO service_role;

-- ACL: FUNCTION wo_set_location(p_wo uuid, p_location text)
REVOKE ALL ON FUNCTION public.wo_set_location(p_wo uuid, p_location text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_set_location(p_wo uuid, p_location text) TO authenticated;
GRANT ALL ON FUNCTION public.wo_set_location(p_wo uuid, p_location text) TO service_role;

-- ACL: FUNCTION wo_set_status(p_wo uuid, p_status public.work_order_status)
REVOKE ALL ON FUNCTION public.wo_set_status(p_wo uuid, p_status public.work_order_status) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_set_status(p_wo uuid, p_status public.work_order_status) TO authenticated;
GRANT ALL ON FUNCTION public.wo_set_status(p_wo uuid, p_status public.work_order_status) TO service_role;

-- ACL: FUNCTION wo_set_technician(p_wo uuid, p_technician uuid)
REVOKE ALL ON FUNCTION public.wo_set_technician(p_wo uuid, p_technician uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_set_technician(p_wo uuid, p_technician uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_set_technician(p_wo uuid, p_technician uuid) TO service_role;

-- ACL: FUNCTION wo_set_tests(p_wo uuid, p_stage text, p_tests jsonb)
REVOKE ALL ON FUNCTION public.wo_set_tests(p_wo uuid, p_stage text, p_tests jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_set_tests(p_wo uuid, p_stage text, p_tests jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.wo_set_tests(p_wo uuid, p_stage text, p_tests jsonb) TO service_role;

-- ACL: FUNCTION wo_storage_bill(p_wo uuid)
REVOKE ALL ON FUNCTION public.wo_storage_bill(p_wo uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_storage_bill(p_wo uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_storage_bill(p_wo uuid) TO service_role;

-- ACL: FUNCTION wo_storage_waive(p_wo uuid)
REVOKE ALL ON FUNCTION public.wo_storage_waive(p_wo uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_storage_waive(p_wo uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_storage_waive(p_wo uuid) TO service_role;

-- ACL: FUNCTION wo_suppliers(p_branch uuid)
REVOKE ALL ON FUNCTION public.wo_suppliers(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_suppliers(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_suppliers(p_branch uuid) TO service_role;

-- ACL: FUNCTION wo_take_advance(p_wo uuid, p_method public.payment_method, p_amount numeric)
REVOKE ALL ON FUNCTION public.wo_take_advance(p_wo uuid, p_method public.payment_method, p_amount numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_take_advance(p_wo uuid, p_method public.payment_method, p_amount numeric) TO authenticated;
GRANT ALL ON FUNCTION public.wo_take_advance(p_wo uuid, p_method public.payment_method, p_amount numeric) TO service_role;

-- ACL: FUNCTION wo_unclaimed(p_branch uuid)
REVOKE ALL ON FUNCTION public.wo_unclaimed(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_unclaimed(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_unclaimed(p_branch uuid) TO service_role;

-- ACL: FUNCTION wo_unclaimed_notice(p_wo uuid)
REVOKE ALL ON FUNCTION public.wo_unclaimed_notice(p_wo uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_unclaimed_notice(p_wo uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_unclaimed_notice(p_wo uuid) TO service_role;

-- ACL: FUNCTION wo_visible(w public.work_orders)
REVOKE ALL ON FUNCTION public.wo_visible(w public.work_orders) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_visible(w public.work_orders) TO service_role;

-- ACL: FUNCTION workshop_board(p_branch uuid)
REVOKE ALL ON FUNCTION public.workshop_board(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.workshop_board(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.workshop_board(p_branch uuid) TO service_role;

-- ACL: TABLE work_order_advances
GRANT ALL ON TABLE public.work_order_advances TO authenticated;
GRANT ALL ON TABLE public.work_order_advances TO service_role;

-- ACL: TABLE work_order_events
GRANT ALL ON TABLE public.work_order_events TO authenticated;
GRANT ALL ON TABLE public.work_order_events TO service_role;

-- ACL: TABLE work_order_files
GRANT ALL ON TABLE public.work_order_files TO authenticated;
GRANT ALL ON TABLE public.work_order_files TO service_role;

-- ACL: TABLE work_order_notes
GRANT ALL ON TABLE public.work_order_notes TO service_role;

-- ACL: TABLE work_order_part_requests
GRANT ALL ON TABLE public.work_order_part_requests TO authenticated;
GRANT ALL ON TABLE public.work_order_part_requests TO service_role;

-- ACL: TABLE work_order_time
GRANT ALL ON TABLE public.work_order_time TO authenticated;
GRANT ALL ON TABLE public.work_order_time TO service_role;
