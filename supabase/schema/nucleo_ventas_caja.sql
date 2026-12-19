-- Núcleo: ventas, pagos, caja y turnos
-- Generado desde la base de datos real por scripts/schema/dividir.py. No editar a mano:
-- los cambios se hacen con una migración nueva en supabase/migrations/.

-- ======================================================================
-- Tipos
-- ======================================================================

-- TYPE: cash_movement_type
CREATE TYPE public.cash_movement_type AS ENUM (
    'expense',
    'withdrawal',
    'deposit',
    'change_fund',
    'loan_disbursement',
    'loan_return',
    'used_purchase'
);

-- TYPE: custody_status
CREATE TYPE public.custody_status AS ENUM (
    'in_collector_hands',
    'in_register',
    'direct_to_account'
);

-- TYPE: order_status
CREATE TYPE public.order_status AS ENUM (
    'draft',
    'confirmed',
    'cancelled'
);

-- TYPE: order_type
CREATE TYPE public.order_type AS ENUM (
    'counter',
    'dine_in',
    'takeaway',
    'delivery',
    'field_presale',
    'work_order',
    'loan'
);

-- TYPE: payment_condition
CREATE TYPE public.payment_condition AS ENUM (
    'cash',
    'credit'
);

-- TYPE: payment_method
CREATE TYPE public.payment_method AS ENUM (
    'cash',
    'qr_transfer',
    'card'
);

-- TYPE: payment_origin
CREATE TYPE public.payment_origin AS ENUM (
    'pos_counter',
    'field_route'
);

-- TYPE: reversal_status
CREATE TYPE public.reversal_status AS ENUM (
    'pending',
    'approved',
    'rejected'
);

-- TYPE: shift_status
CREATE TYPE public.shift_status AS ENUM (
    'open',
    'closed_ok',
    'discrepancy'
);

-- ======================================================================
-- Tablas
-- ======================================================================

-- TABLE: orders
CREATE TABLE public.orders (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    customer_id uuid NOT NULL,
    vendor_id uuid NOT NULL,
    payment_condition public.payment_condition NOT NULL,
    status public.order_status DEFAULT 'draft'::public.order_status NOT NULL,
    approval_status public.approval_status,
    approved_by uuid,
    approved_at timestamp with time zone,
    rejection_reason text,
    currency character(3) NOT NULL,
    subtotal numeric(14,2) DEFAULT 0 NOT NULL,
    tax_amount numeric(14,2) DEFAULT 0 NOT NULL,
    total_amount numeric(14,2) DEFAULT 0 NOT NULL,
    notes text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    deleted_at timestamp with time zone,
    order_type public.order_type DEFAULT 'counter'::public.order_type NOT NULL,
    table_id uuid,
    guests integer,
    route_id uuid,
    delivery_status public.delivery_status,
    delivery_address text,
    warehouse_id uuid,
    tip_amount numeric(14,2) DEFAULT 0 NOT NULL,
    confirmed_at timestamp with time zone,
    ticket_no integer,
    service_table_id uuid,
    invoice_no text,
    invoice_code text,
    invoiced_at timestamp with time zone,
    receipt_no bigint,
    CONSTRAINT orders_check CHECK (((status <> 'confirmed'::public.order_status) OR (approval_status IS NOT NULL))),
    CONSTRAINT orders_check1 CHECK (((order_type <> 'dine_in'::public.order_type) OR (table_id IS NOT NULL))),
    CONSTRAINT orders_guests_check CHECK ((guests > 0)),
    CONSTRAINT orders_tip_amount_check CHECK ((tip_amount >= (0)::numeric))
);

-- TABLE: register_shifts
CREATE TABLE public.register_shifts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    register_id uuid NOT NULL,
    cashier_id uuid NOT NULL,
    opened_at timestamp with time zone DEFAULT now() NOT NULL,
    closed_at timestamp with time zone,
    opening_cash numeric(14,2) NOT NULL,
    expected_cash numeric(14,2),
    declared_cash numeric(14,2),
    difference numeric(14,2),
    status public.shift_status DEFAULT 'open'::public.shift_status NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT register_shifts_check CHECK (((status = 'open'::public.shift_status) = (closed_at IS NULL))),
    CONSTRAINT register_shifts_check1 CHECK (((status = 'open'::public.shift_status) OR ((expected_cash IS NOT NULL) AND (declared_cash IS NOT NULL)))),
    CONSTRAINT register_shifts_opening_cash_check CHECK ((opening_cash >= (0)::numeric))
);

-- TABLE: cash_movements
CREATE TABLE public.cash_movements (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    type public.cash_movement_type NOT NULL,
    amount numeric(14,2) NOT NULL,
    currency character(3) NOT NULL,
    shift_id uuid,
    route_id uuid,
    settlement_id uuid,
    description text NOT NULL,
    created_by uuid NOT NULL,
    approved_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    offline_uuid uuid,
    CONSTRAINT cash_movements_amount_check CHECK ((amount > (0)::numeric)),
    CONSTRAINT cash_movements_check CHECK (((shift_id IS NOT NULL) <> (route_id IS NOT NULL))),
    CONSTRAINT cash_movements_check1 CHECK (((route_id IS NULL) OR (type = ANY (ARRAY['expense'::public.cash_movement_type, 'loan_disbursement'::public.cash_movement_type, 'loan_return'::public.cash_movement_type]))))
);

-- TABLE: cash_registers
CREATE TABLE public.cash_registers (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    name text NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    created_by uuid,
    deleted_at timestamp with time zone
);

-- TABLE: offline_ops
CREATE TABLE public.offline_ops (
    op_id uuid NOT NULL,
    user_id uuid NOT NULL,
    kind text NOT NULL,
    result jsonb NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: offline_sales
CREATE TABLE public.offline_sales (
    uuid uuid NOT NULL,
    org_id uuid NOT NULL,
    order_id uuid NOT NULL,
    vendor_id uuid NOT NULL,
    client_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: order_items
CREATE TABLE public.order_items (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    order_id uuid NOT NULL,
    product_id uuid,
    description text NOT NULL,
    qty numeric(12,3) NOT NULL,
    unit_price numeric(14,2) NOT NULL,
    tax_rate numeric(6,4) DEFAULT 0 NOT NULL,
    line_total numeric(14,2) GENERATED ALWAYS AS (round((qty * unit_price), 2)) STORED,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    item_kind text DEFAULT 'product'::text NOT NULL,
    kitchen_status public.kitchen_status,
    notes text,
    technician_id uuid,
    ready_at timestamp with time zone,
    course smallint,
    held boolean DEFAULT false NOT NULL,
    fired_at timestamp with time zone,
    prep_at timestamp with time zone,
    station text,
    cancelled_at timestamp with time zone,
    std_hours numeric(6,2),
    pack_units integer,
    CONSTRAINT order_items_course_check CHECK (((course >= 1) AND (course <= 3))),
    CONSTRAINT order_items_item_kind_check CHECK ((item_kind = ANY (ARRAY['product'::text, 'service'::text, 'labor'::text]))),
    CONSTRAINT order_items_pack_units_check CHECK (((pack_units IS NULL) OR (pack_units >= 2))),
    CONSTRAINT order_items_qty_check CHECK ((qty > (0)::numeric)),
    CONSTRAINT order_items_tax_rate_check CHECK (((tax_rate >= (0)::numeric) AND (tax_rate <= (1)::numeric))),
    CONSTRAINT order_items_unit_price_check CHECK ((unit_price >= (0)::numeric))
);

-- TABLE: payment_allocations
CREATE TABLE public.payment_allocations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    payment_id uuid NOT NULL,
    installment_id uuid NOT NULL,
    amount numeric(14,2) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT payment_allocations_amount_check CHECK ((amount <> (0)::numeric))
);

-- TABLE: payment_attachments
CREATE TABLE public.payment_attachments (
    payment_id uuid NOT NULL,
    org_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    path text NOT NULL,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: payment_geo
CREATE TABLE public.payment_geo (
    payment_id uuid NOT NULL,
    org_id uuid NOT NULL,
    lat numeric(9,6) NOT NULL,
    lng numeric(9,6) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT payment_geo_lat_check CHECK (((lat >= ('-90'::integer)::numeric) AND (lat <= (90)::numeric))),
    CONSTRAINT payment_geo_lng_check CHECK (((lng >= ('-180'::integer)::numeric) AND (lng <= (180)::numeric)))
);

-- TABLE: payment_reminder_runs
CREATE TABLE public.payment_reminder_runs (
    org_id uuid NOT NULL,
    due_date date NOT NULL,
    stage text NOT NULL,
    sent_at timestamp with time zone DEFAULT now() NOT NULL,
    notice_ids uuid[] DEFAULT '{}'::uuid[] NOT NULL,
    pushed integer,
    CONSTRAINT payment_reminder_runs_stage_check CHECK ((stage = ANY (ARRAY['before'::text, 'due'::text, 'late'::text])))
);

-- TABLE: payment_reversals
CREATE TABLE public.payment_reversals (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    payment_id uuid NOT NULL,
    requested_by uuid NOT NULL,
    reason text NOT NULL,
    status public.reversal_status DEFAULT 'pending'::public.reversal_status NOT NULL,
    decided_by uuid,
    decided_at timestamp with time zone,
    reversal_payment_id uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: payments
CREATE TABLE public.payments (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    customer_id uuid NOT NULL,
    origin_type public.payment_origin NOT NULL,
    shift_id uuid,
    route_id uuid,
    settlement_id uuid,
    collected_by uuid NOT NULL,
    method public.payment_method NOT NULL,
    amount numeric(14,2) NOT NULL,
    currency character(3) NOT NULL,
    custody_status public.custody_status NOT NULL,
    offline_uuid uuid,
    reverses_payment_id uuid,
    needs_review boolean DEFAULT false NOT NULL,
    review_note text,
    collected_at timestamp with time zone DEFAULT now() NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    kind text,
    receipt_no bigint,
    CONSTRAINT payments_amount_check CHECK ((amount <> (0)::numeric)),
    CONSTRAINT payments_check CHECK ((((origin_type = 'pos_counter'::public.payment_origin) AND (shift_id IS NOT NULL) AND (route_id IS NULL)) OR ((origin_type = 'field_route'::public.payment_origin) AND (route_id IS NOT NULL) AND (shift_id IS NULL)))),
    CONSTRAINT payments_check1 CHECK (((method = 'cash'::public.payment_method) = (custody_status <> 'direct_to_account'::public.custody_status))),
    CONSTRAINT payments_check2 CHECK (((custody_status <> 'in_collector_hands'::public.custody_status) OR (origin_type = 'field_route'::public.payment_origin))),
    CONSTRAINT payments_check3 CHECK (((amount > (0)::numeric) = (reverses_payment_id IS NULL))),
    CONSTRAINT payments_kind_check CHECK ((kind = ANY (ARRAY['installment'::text, 'partial'::text])))
);

-- ======================================================================
-- Restricciones e índices
-- ======================================================================

-- CONSTRAINT: cash_movements cash_movements_offline_uuid_key
ALTER TABLE ONLY public.cash_movements
    ADD CONSTRAINT cash_movements_offline_uuid_key UNIQUE (offline_uuid);

-- CONSTRAINT: cash_movements cash_movements_pkey
ALTER TABLE ONLY public.cash_movements
    ADD CONSTRAINT cash_movements_pkey PRIMARY KEY (id);

-- CONSTRAINT: cash_registers cash_registers_branch_id_name_key
ALTER TABLE ONLY public.cash_registers
    ADD CONSTRAINT cash_registers_branch_id_name_key UNIQUE (branch_id, name);

-- CONSTRAINT: cash_registers cash_registers_org_id_branch_id_id_key
ALTER TABLE ONLY public.cash_registers
    ADD CONSTRAINT cash_registers_org_id_branch_id_id_key UNIQUE (org_id, branch_id, id);

-- CONSTRAINT: cash_registers cash_registers_pkey
ALTER TABLE ONLY public.cash_registers
    ADD CONSTRAINT cash_registers_pkey PRIMARY KEY (id);

-- CONSTRAINT: offline_ops offline_ops_pkey
ALTER TABLE ONLY public.offline_ops
    ADD CONSTRAINT offline_ops_pkey PRIMARY KEY (op_id);

-- CONSTRAINT: offline_sales offline_sales_pkey
ALTER TABLE ONLY public.offline_sales
    ADD CONSTRAINT offline_sales_pkey PRIMARY KEY (uuid);

-- CONSTRAINT: order_items order_items_pkey
ALTER TABLE ONLY public.order_items
    ADD CONSTRAINT order_items_pkey PRIMARY KEY (id);

-- CONSTRAINT: orders orders_org_id_branch_id_id_key
ALTER TABLE ONLY public.orders
    ADD CONSTRAINT orders_org_id_branch_id_id_key UNIQUE (org_id, branch_id, id);

-- CONSTRAINT: orders orders_org_id_id_key
ALTER TABLE ONLY public.orders
    ADD CONSTRAINT orders_org_id_id_key UNIQUE (org_id, id);

-- CONSTRAINT: orders orders_pkey
ALTER TABLE ONLY public.orders
    ADD CONSTRAINT orders_pkey PRIMARY KEY (id);

-- CONSTRAINT: payment_allocations payment_allocations_payment_id_installment_id_key
ALTER TABLE ONLY public.payment_allocations
    ADD CONSTRAINT payment_allocations_payment_id_installment_id_key UNIQUE (payment_id, installment_id);

-- CONSTRAINT: payment_allocations payment_allocations_pkey
ALTER TABLE ONLY public.payment_allocations
    ADD CONSTRAINT payment_allocations_pkey PRIMARY KEY (id);

-- CONSTRAINT: payment_attachments payment_attachments_pkey
ALTER TABLE ONLY public.payment_attachments
    ADD CONSTRAINT payment_attachments_pkey PRIMARY KEY (payment_id);

-- CONSTRAINT: payment_geo payment_geo_pkey
ALTER TABLE ONLY public.payment_geo
    ADD CONSTRAINT payment_geo_pkey PRIMARY KEY (payment_id);

-- CONSTRAINT: payment_reminder_runs payment_reminder_runs_pkey
ALTER TABLE ONLY public.payment_reminder_runs
    ADD CONSTRAINT payment_reminder_runs_pkey PRIMARY KEY (org_id, due_date, stage);

-- CONSTRAINT: payment_reversals payment_reversals_payment_id_key
ALTER TABLE ONLY public.payment_reversals
    ADD CONSTRAINT payment_reversals_payment_id_key UNIQUE (payment_id);

-- CONSTRAINT: payment_reversals payment_reversals_pkey
ALTER TABLE ONLY public.payment_reversals
    ADD CONSTRAINT payment_reversals_pkey PRIMARY KEY (id);

-- CONSTRAINT: payments payments_offline_uuid_key
ALTER TABLE ONLY public.payments
    ADD CONSTRAINT payments_offline_uuid_key UNIQUE (offline_uuid);

-- CONSTRAINT: payments payments_org_id_id_key
ALTER TABLE ONLY public.payments
    ADD CONSTRAINT payments_org_id_id_key UNIQUE (org_id, id);

-- CONSTRAINT: payments payments_pkey
ALTER TABLE ONLY public.payments
    ADD CONSTRAINT payments_pkey PRIMARY KEY (id);

-- CONSTRAINT: payments payments_reverses_payment_id_key
ALTER TABLE ONLY public.payments
    ADD CONSTRAINT payments_reverses_payment_id_key UNIQUE (reverses_payment_id);

-- CONSTRAINT: register_shifts register_shifts_org_id_branch_id_id_key
ALTER TABLE ONLY public.register_shifts
    ADD CONSTRAINT register_shifts_org_id_branch_id_id_key UNIQUE (org_id, branch_id, id);

-- CONSTRAINT: register_shifts register_shifts_pkey
ALTER TABLE ONLY public.register_shifts
    ADD CONSTRAINT register_shifts_pkey PRIMARY KEY (id);

-- INDEX: cash_mov_shift_idx
CREATE INDEX cash_mov_shift_idx ON public.cash_movements USING btree (org_id, branch_id, shift_id);

-- INDEX: cash_movements_route_idx
CREATE INDEX cash_movements_route_idx ON public.cash_movements USING btree (route_id) WHERE (route_id IS NOT NULL);

-- INDEX: cash_movements_settlement_idx
CREATE INDEX cash_movements_settlement_idx ON public.cash_movements USING btree (settlement_id) WHERE (settlement_id IS NOT NULL);

-- INDEX: cash_movements_shift_idx
CREATE INDEX cash_movements_shift_idx ON public.cash_movements USING btree (shift_id) WHERE (shift_id IS NOT NULL);

-- INDEX: fk_cash_movements_approved_by
CREATE INDEX fk_cash_movements_approved_by ON public.cash_movements USING btree (approved_by);

-- INDEX: fk_cash_movements_created_by
CREATE INDEX fk_cash_movements_created_by ON public.cash_movements USING btree (created_by);

-- INDEX: fk_cash_movements_org_id_branch_id_route_id
CREATE INDEX fk_cash_movements_org_id_branch_id_route_id ON public.cash_movements USING btree (org_id, branch_id, route_id);

-- INDEX: fk_cash_movements_org_id_branch_id_settlement_id
CREATE INDEX fk_cash_movements_org_id_branch_id_settlement_id ON public.cash_movements USING btree (org_id, branch_id, settlement_id);

-- INDEX: fk_cash_movements_org_id_company_id_branch_id
CREATE INDEX fk_cash_movements_org_id_company_id_branch_id ON public.cash_movements USING btree (org_id, company_id, branch_id);

-- INDEX: fk_cash_registers_org_id_company_id_branch_id
CREATE INDEX fk_cash_registers_org_id_company_id_branch_id ON public.cash_registers USING btree (org_id, company_id, branch_id);

-- INDEX: fk_offline_sales_order_id
CREATE INDEX fk_offline_sales_order_id ON public.offline_sales USING btree (order_id);

-- INDEX: fk_order_items_technician_id
CREATE INDEX fk_order_items_technician_id ON public.order_items USING btree (technician_id);

-- INDEX: fk_orders_approved_by
CREATE INDEX fk_orders_approved_by ON public.orders USING btree (approved_by);

-- INDEX: fk_orders_org_id_branch_id_route_id
CREATE INDEX fk_orders_org_id_branch_id_route_id ON public.orders USING btree (org_id, branch_id, route_id);

-- INDEX: fk_orders_org_id_branch_id_warehouse_id
CREATE INDEX fk_orders_org_id_branch_id_warehouse_id ON public.orders USING btree (org_id, branch_id, warehouse_id);

-- INDEX: fk_orders_org_id_company_id_branch_id
CREATE INDEX fk_orders_org_id_company_id_branch_id ON public.orders USING btree (org_id, company_id, branch_id);

-- INDEX: fk_payment_attachments_branch_id
CREATE INDEX fk_payment_attachments_branch_id ON public.payment_attachments USING btree (branch_id);

-- INDEX: fk_payment_reversals_decided_by
CREATE INDEX fk_payment_reversals_decided_by ON public.payment_reversals USING btree (decided_by);

-- INDEX: fk_payment_reversals_org_id_company_id_branch_id
CREATE INDEX fk_payment_reversals_org_id_company_id_branch_id ON public.payment_reversals USING btree (org_id, company_id, branch_id);

-- INDEX: fk_payment_reversals_requested_by
CREATE INDEX fk_payment_reversals_requested_by ON public.payment_reversals USING btree (requested_by);

-- INDEX: fk_payment_reversals_reversal_payment_id
CREATE INDEX fk_payment_reversals_reversal_payment_id ON public.payment_reversals USING btree (reversal_payment_id);

-- INDEX: fk_payments_org_id_branch_id_route_id
CREATE INDEX fk_payments_org_id_branch_id_route_id ON public.payments USING btree (org_id, branch_id, route_id);

-- INDEX: fk_payments_org_id_branch_id_settlement_id
CREATE INDEX fk_payments_org_id_branch_id_settlement_id ON public.payments USING btree (org_id, branch_id, settlement_id);

-- INDEX: fk_payments_org_id_company_id_branch_id
CREATE INDEX fk_payments_org_id_company_id_branch_id ON public.payments USING btree (org_id, company_id, branch_id);

-- INDEX: fk_register_shifts_org_id_branch_id_register_id
CREATE INDEX fk_register_shifts_org_id_branch_id_register_id ON public.register_shifts USING btree (org_id, branch_id, register_id);

-- INDEX: fk_register_shifts_org_id_company_id_branch_id
CREATE INDEX fk_register_shifts_org_id_company_id_branch_id ON public.register_shifts USING btree (org_id, company_id, branch_id);

-- INDEX: offline_sales_vendor_idx
CREATE INDEX offline_sales_vendor_idx ON public.offline_sales USING btree (vendor_id, created_at DESC);

-- INDEX: one_open_order_per_table
CREATE UNIQUE INDEX one_open_order_per_table ON public.orders USING btree (table_id) WHERE ((status = 'draft'::public.order_status) AND (table_id IS NOT NULL));

-- INDEX: one_open_shift_per_cashier
CREATE UNIQUE INDEX one_open_shift_per_cashier ON public.register_shifts USING btree (cashier_id, org_id) WHERE (status = 'open'::public.shift_status);

-- INDEX: one_open_shift_per_register
CREATE UNIQUE INDEX one_open_shift_per_register ON public.register_shifts USING btree (register_id) WHERE (status = 'open'::public.shift_status);

-- INDEX: order_items_order_idx
CREATE INDEX order_items_order_idx ON public.order_items USING btree (order_id);

-- INDEX: order_items_org_order_idx
CREATE INDEX order_items_org_order_idx ON public.order_items USING btree (org_id, order_id);

-- INDEX: order_items_product_created_idx
CREATE INDEX order_items_product_created_idx ON public.order_items USING btree (product_id, created_at);

-- INDEX: order_items_product_idx
CREATE INDEX order_items_product_idx ON public.order_items USING btree (product_id);

-- INDEX: orders_branch_created_idx
CREATE INDEX orders_branch_created_idx ON public.orders USING btree (branch_id, created_at DESC);

-- INDEX: orders_company_id_receipt_no_key
CREATE UNIQUE INDEX orders_company_id_receipt_no_key ON public.orders USING btree (company_id, receipt_no) WHERE (receipt_no IS NOT NULL);

-- INDEX: orders_cust_idx
CREATE INDEX orders_cust_idx ON public.orders USING btree (org_id, branch_id, customer_id);

-- INDEX: orders_customer_idx
CREATE INDEX orders_customer_idx ON public.orders USING btree (customer_id);

-- INDEX: orders_route_idx
CREATE INDEX orders_route_idx ON public.orders USING btree (route_id) WHERE (route_id IS NOT NULL);

-- INDEX: orders_service_table_idx
CREATE INDEX orders_service_table_idx ON public.orders USING btree (service_table_id);

-- INDEX: orders_table_idx
CREATE INDEX orders_table_idx ON public.orders USING btree (org_id, branch_id, table_id);

-- INDEX: orders_vendor_idx
CREATE INDEX orders_vendor_idx ON public.orders USING btree (vendor_id);

-- INDEX: payment_alloc_payment_idx
CREATE INDEX payment_alloc_payment_idx ON public.payment_allocations USING btree (org_id, payment_id);

-- INDEX: payment_allocations_installment
CREATE INDEX payment_allocations_installment ON public.payment_allocations USING btree (installment_id);

-- INDEX: payment_reversals_one_active_idx
CREATE UNIQUE INDEX payment_reversals_one_active_idx ON public.payment_reversals USING btree (payment_id) WHERE (status = ANY (ARRAY['pending'::public.reversal_status, 'approved'::public.reversal_status]));

-- INDEX: payments_branch_collected_idx
CREATE INDEX payments_branch_collected_idx ON public.payments USING btree (branch_id, collected_at DESC);

-- INDEX: payments_collector_idx
CREATE INDEX payments_collector_idx ON public.payments USING btree (collected_by);

-- INDEX: payments_company_id_receipt_no_key
CREATE UNIQUE INDEX payments_company_id_receipt_no_key ON public.payments USING btree (company_id, receipt_no) WHERE (receipt_no IS NOT NULL);

-- INDEX: payments_cust_idx
CREATE INDEX payments_cust_idx ON public.payments USING btree (org_id, branch_id, customer_id);

-- INDEX: payments_customer_idx
CREATE INDEX payments_customer_idx ON public.payments USING btree (customer_id);

-- INDEX: payments_one_reversal_idx
CREATE UNIQUE INDEX payments_one_reversal_idx ON public.payments USING btree (reverses_payment_id) WHERE (reverses_payment_id IS NOT NULL);

-- INDEX: payments_route_idx
CREATE INDEX payments_route_idx ON public.payments USING btree (route_id) WHERE (route_id IS NOT NULL);

-- INDEX: payments_route_unsettled
CREATE INDEX payments_route_unsettled ON public.payments USING btree (route_id) WHERE (settlement_id IS NULL);

-- INDEX: payments_settlement_idx
CREATE INDEX payments_settlement_idx ON public.payments USING btree (settlement_id) WHERE (settlement_id IS NOT NULL);

-- INDEX: payments_shift
CREATE INDEX payments_shift ON public.payments USING btree (shift_id);

-- INDEX: payments_shift_idx
CREATE INDEX payments_shift_idx ON public.payments USING btree (org_id, branch_id, shift_id);

-- INDEX: register_shifts_branch_idx
CREATE INDEX register_shifts_branch_idx ON public.register_shifts USING btree (branch_id);

-- FK CONSTRAINT: cash_movements cash_movements_approved_by_fkey
ALTER TABLE ONLY public.cash_movements
    ADD CONSTRAINT cash_movements_approved_by_fkey FOREIGN KEY (approved_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: cash_movements cash_movements_created_by_fkey
ALTER TABLE ONLY public.cash_movements
    ADD CONSTRAINT cash_movements_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: cash_movements cash_movements_org_id_branch_id_route_id_fkey
ALTER TABLE ONLY public.cash_movements
    ADD CONSTRAINT cash_movements_org_id_branch_id_route_id_fkey FOREIGN KEY (org_id, branch_id, route_id) REFERENCES public.collection_routes(org_id, branch_id, id);

-- FK CONSTRAINT: cash_movements cash_movements_org_id_branch_id_settlement_id_fkey
ALTER TABLE ONLY public.cash_movements
    ADD CONSTRAINT cash_movements_org_id_branch_id_settlement_id_fkey FOREIGN KEY (org_id, branch_id, settlement_id) REFERENCES public.route_settlements(org_id, branch_id, id);

-- FK CONSTRAINT: cash_movements cash_movements_org_id_branch_id_shift_id_fkey
ALTER TABLE ONLY public.cash_movements
    ADD CONSTRAINT cash_movements_org_id_branch_id_shift_id_fkey FOREIGN KEY (org_id, branch_id, shift_id) REFERENCES public.register_shifts(org_id, branch_id, id);

-- FK CONSTRAINT: cash_movements cash_movements_org_id_company_id_branch_id_fkey
ALTER TABLE ONLY public.cash_movements
    ADD CONSTRAINT cash_movements_org_id_company_id_branch_id_fkey FOREIGN KEY (org_id, company_id, branch_id) REFERENCES public.branches(org_id, company_id, id);

-- FK CONSTRAINT: cash_registers cash_registers_org_id_company_id_branch_id_fkey
ALTER TABLE ONLY public.cash_registers
    ADD CONSTRAINT cash_registers_org_id_company_id_branch_id_fkey FOREIGN KEY (org_id, company_id, branch_id) REFERENCES public.branches(org_id, company_id, id);

-- FK CONSTRAINT: offline_sales offline_sales_order_id_fkey
ALTER TABLE ONLY public.offline_sales
    ADD CONSTRAINT offline_sales_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id);

-- FK CONSTRAINT: order_items order_items_org_id_order_id_fkey
ALTER TABLE ONLY public.order_items
    ADD CONSTRAINT order_items_org_id_order_id_fkey FOREIGN KEY (org_id, order_id) REFERENCES public.orders(org_id, id) ON DELETE CASCADE;

-- FK CONSTRAINT: order_items order_items_product_id_fkey
ALTER TABLE ONLY public.order_items
    ADD CONSTRAINT order_items_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.products(id);

-- FK CONSTRAINT: order_items order_items_technician_id_fkey
ALTER TABLE ONLY public.order_items
    ADD CONSTRAINT order_items_technician_id_fkey FOREIGN KEY (technician_id) REFERENCES public.profiles(id);

-- FK CONSTRAINT: orders orders_approved_by_fkey
ALTER TABLE ONLY public.orders
    ADD CONSTRAINT orders_approved_by_fkey FOREIGN KEY (approved_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: orders orders_org_id_branch_id_route_id_fkey
ALTER TABLE ONLY public.orders
    ADD CONSTRAINT orders_org_id_branch_id_route_id_fkey FOREIGN KEY (org_id, branch_id, route_id) REFERENCES public.collection_routes(org_id, branch_id, id);

-- FK CONSTRAINT: orders orders_org_id_branch_id_table_id_fkey
ALTER TABLE ONLY public.orders
    ADD CONSTRAINT orders_org_id_branch_id_table_id_fkey FOREIGN KEY (org_id, branch_id, table_id) REFERENCES public.dining_tables(org_id, branch_id, id);

-- FK CONSTRAINT: orders orders_org_id_branch_id_warehouse_id_fkey
ALTER TABLE ONLY public.orders
    ADD CONSTRAINT orders_org_id_branch_id_warehouse_id_fkey FOREIGN KEY (org_id, branch_id, warehouse_id) REFERENCES public.warehouses(org_id, branch_id, id);

-- FK CONSTRAINT: orders orders_org_id_company_id_branch_id_fkey
ALTER TABLE ONLY public.orders
    ADD CONSTRAINT orders_org_id_company_id_branch_id_fkey FOREIGN KEY (org_id, company_id, branch_id) REFERENCES public.branches(org_id, company_id, id);

-- FK CONSTRAINT: orders orders_org_id_company_id_customer_id_fkey
ALTER TABLE ONLY public.orders
    ADD CONSTRAINT orders_org_id_company_id_customer_id_fkey FOREIGN KEY (org_id, company_id, customer_id) REFERENCES public.customers(org_id, company_id, id);

-- FK CONSTRAINT: orders orders_service_table_id_fkey
ALTER TABLE ONLY public.orders
    ADD CONSTRAINT orders_service_table_id_fkey FOREIGN KEY (service_table_id) REFERENCES public.dining_tables(id) ON DELETE SET NULL;

-- FK CONSTRAINT: orders orders_vendor_id_fkey
ALTER TABLE ONLY public.orders
    ADD CONSTRAINT orders_vendor_id_fkey FOREIGN KEY (vendor_id) REFERENCES public.profiles(id);

-- FK CONSTRAINT: payment_allocations payment_allocations_installment_id_fkey
ALTER TABLE ONLY public.payment_allocations
    ADD CONSTRAINT payment_allocations_installment_id_fkey FOREIGN KEY (installment_id) REFERENCES public.installments(id);

-- FK CONSTRAINT: payment_allocations payment_allocations_org_id_payment_id_fkey
ALTER TABLE ONLY public.payment_allocations
    ADD CONSTRAINT payment_allocations_org_id_payment_id_fkey FOREIGN KEY (org_id, payment_id) REFERENCES public.payments(org_id, id);

-- FK CONSTRAINT: payment_attachments payment_attachments_branch_id_fkey
ALTER TABLE ONLY public.payment_attachments
    ADD CONSTRAINT payment_attachments_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: payment_attachments payment_attachments_payment_id_fkey
ALTER TABLE ONLY public.payment_attachments
    ADD CONSTRAINT payment_attachments_payment_id_fkey FOREIGN KEY (payment_id) REFERENCES public.payments(id) ON DELETE CASCADE;

-- FK CONSTRAINT: payment_geo payment_geo_payment_id_fkey
ALTER TABLE ONLY public.payment_geo
    ADD CONSTRAINT payment_geo_payment_id_fkey FOREIGN KEY (payment_id) REFERENCES public.payments(id) ON DELETE CASCADE;

-- FK CONSTRAINT: payment_reminder_runs payment_reminder_runs_org_id_fkey
ALTER TABLE ONLY public.payment_reminder_runs
    ADD CONSTRAINT payment_reminder_runs_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: payment_reversals payment_reversals_decided_by_fkey
ALTER TABLE ONLY public.payment_reversals
    ADD CONSTRAINT payment_reversals_decided_by_fkey FOREIGN KEY (decided_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: payment_reversals payment_reversals_org_id_company_id_branch_id_fkey
ALTER TABLE ONLY public.payment_reversals
    ADD CONSTRAINT payment_reversals_org_id_company_id_branch_id_fkey FOREIGN KEY (org_id, company_id, branch_id) REFERENCES public.branches(org_id, company_id, id);

-- FK CONSTRAINT: payment_reversals payment_reversals_payment_id_fkey
ALTER TABLE ONLY public.payment_reversals
    ADD CONSTRAINT payment_reversals_payment_id_fkey FOREIGN KEY (payment_id) REFERENCES public.payments(id);

-- FK CONSTRAINT: payment_reversals payment_reversals_requested_by_fkey
ALTER TABLE ONLY public.payment_reversals
    ADD CONSTRAINT payment_reversals_requested_by_fkey FOREIGN KEY (requested_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: payment_reversals payment_reversals_reversal_payment_id_fkey
ALTER TABLE ONLY public.payment_reversals
    ADD CONSTRAINT payment_reversals_reversal_payment_id_fkey FOREIGN KEY (reversal_payment_id) REFERENCES public.payments(id);

-- FK CONSTRAINT: payments payments_collected_by_fkey
ALTER TABLE ONLY public.payments
    ADD CONSTRAINT payments_collected_by_fkey FOREIGN KEY (collected_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: payments payments_org_id_branch_id_route_id_fkey
ALTER TABLE ONLY public.payments
    ADD CONSTRAINT payments_org_id_branch_id_route_id_fkey FOREIGN KEY (org_id, branch_id, route_id) REFERENCES public.collection_routes(org_id, branch_id, id);

-- FK CONSTRAINT: payments payments_org_id_branch_id_settlement_id_fkey
ALTER TABLE ONLY public.payments
    ADD CONSTRAINT payments_org_id_branch_id_settlement_id_fkey FOREIGN KEY (org_id, branch_id, settlement_id) REFERENCES public.route_settlements(org_id, branch_id, id);

-- FK CONSTRAINT: payments payments_org_id_branch_id_shift_id_fkey
ALTER TABLE ONLY public.payments
    ADD CONSTRAINT payments_org_id_branch_id_shift_id_fkey FOREIGN KEY (org_id, branch_id, shift_id) REFERENCES public.register_shifts(org_id, branch_id, id);

-- FK CONSTRAINT: payments payments_org_id_company_id_branch_id_fkey
ALTER TABLE ONLY public.payments
    ADD CONSTRAINT payments_org_id_company_id_branch_id_fkey FOREIGN KEY (org_id, company_id, branch_id) REFERENCES public.branches(org_id, company_id, id);

-- FK CONSTRAINT: payments payments_org_id_company_id_customer_id_fkey
ALTER TABLE ONLY public.payments
    ADD CONSTRAINT payments_org_id_company_id_customer_id_fkey FOREIGN KEY (org_id, company_id, customer_id) REFERENCES public.customers(org_id, company_id, id);

-- FK CONSTRAINT: payments payments_reverses_payment_id_fkey
ALTER TABLE ONLY public.payments
    ADD CONSTRAINT payments_reverses_payment_id_fkey FOREIGN KEY (reverses_payment_id) REFERENCES public.payments(id);

-- FK CONSTRAINT: register_shifts register_shifts_cashier_id_fkey
ALTER TABLE ONLY public.register_shifts
    ADD CONSTRAINT register_shifts_cashier_id_fkey FOREIGN KEY (cashier_id) REFERENCES public.profiles(id);

-- FK CONSTRAINT: register_shifts register_shifts_org_id_branch_id_register_id_fkey
ALTER TABLE ONLY public.register_shifts
    ADD CONSTRAINT register_shifts_org_id_branch_id_register_id_fkey FOREIGN KEY (org_id, branch_id, register_id) REFERENCES public.cash_registers(org_id, branch_id, id);

-- FK CONSTRAINT: register_shifts register_shifts_org_id_company_id_branch_id_fkey
ALTER TABLE ONLY public.register_shifts
    ADD CONSTRAINT register_shifts_org_id_company_id_branch_id_fkey FOREIGN KEY (org_id, company_id, branch_id) REFERENCES public.branches(org_id, company_id, id);

-- ======================================================================
-- Funciones
-- ======================================================================

-- FUNCTION: _order_paid(uuid)
CREATE FUNCTION public._order_paid(p_order uuid) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(sum(installment_paid(i.id)), 0) from installments i where i.order_id = p_order;
$$;

-- FUNCTION: _shift_expected_cash(uuid)
CREATE FUNCTION public._shift_expected_cash(p_shift uuid) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select s.opening_cash
       + coalesce((select sum(amount) from payments where shift_id = s.id and method = 'cash'), 0)
       + coalesce((select sum(declared_cash_delivered) from route_settlements where received_by_shift_id = s.id), 0)
       + coalesce((select sum(case when type in ('deposit','change_fund') then amount else -amount end)
                     from cash_movements where shift_id = s.id), 0)
  from register_shifts s where s.id = p_shift;
$$;

-- FUNCTION: add_cash_movement(public.cash_movement_type, numeric, text)
CREATE FUNCTION public.add_cash_movement(p_type public.cash_movement_type, p_amount numeric, p_description text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare s register_shifts%rowtype; v_id uuid; v_cur char(3);
begin
  s := my_open_shift();
  if s.id is null then raise exception 'Necesita un turno de caja abierto'; end if;
  if p_type = 'withdrawal' and not company_allows_withdrawals(s.company_id) then
    raise exception 'En este rubro no hay retiros: registre un gasto';
  end if;
  if not has_perm(case p_type when 'withdrawal' then 'cash.withdraw' when 'deposit' then 'cash.deposit' when 'change_fund' then 'cash.change_fund' else 'cash.expense' end, s.branch_id) then raise exception 'Tu usuario no tiene permiso para registrar este movimiento de caja'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Monto inválido'; end if;
  if coalesce(trim(p_description), '') = '' then raise exception 'Indique el motivo'; end if;
  select base_currency into v_cur from companies where id = s.company_id;

  insert into cash_movements (branch_id, type, amount, currency, shift_id, description, created_by)
  values (s.branch_id, p_type, round(p_amount, 2), v_cur, s.id, trim(p_description), auth.uid())
  returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: can_access_sale_file(text, boolean)
CREATE FUNCTION public.can_access_sale_file(p_name text, p_write boolean) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (select 1 from branches b
                  where b.id::text = split_part(p_name, '/', 2) and b.org_id::text = split_part(p_name, '/', 1)
                    and b.deleted_at is null
                    and (is_branch_member(b.id) or (not p_write and (org_reader(b.org_id) or branch_reader(b.id)))));
$$;

-- FUNCTION: can_edit_order(uuid)
CREATE FUNCTION public.can_edit_order(p_order uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (
    select 1 from orders o where o.id = p_order and o.status = 'draft'
      and ( o.vendor_id = auth.uid() or is_branch_manager(o.branch_id)
         or (o.order_type in ('dine_in','takeaway','delivery') and has_branch_role(o.branch_id, '{waiter,cashier}'))
         or (o.order_type = 'work_order' and has_branch_role(o.branch_id, '{technician}')) ));
$$;

-- FUNCTION: can_sell(uuid)
CREATE FUNCTION public.can_sell(p_branch uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select is_branch_manager(p_branch)
      or has_branch_role(p_branch, '{vendor,supervisor,cashier,waiter,technician}');
$$;

-- FUNCTION: cancel_sale(uuid, text)
CREATE FUNCTION public.cancel_sale(p_order uuid, p_reason text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o orders%rowtype;
begin
  select * into o from orders where id = p_order and deleted_at is null for update;
  if not found or not is_branch_manager(o.branch_id) then raise exception 'Sin permiso'; end if;
  if o.status <> 'confirmed' then raise exception 'SALE_NOT_CANCELLABLE'; end if;
  if coalesce(trim(p_reason), '') = '' then raise exception 'Indique el motivo'; end if;
  perform 1 from installments where order_id = o.id for update;
  if _order_paid(o.id) <> 0 then raise exception 'SALE_HAS_PAYMENTS'; end if;
  update orders
     set status = 'cancelled',
         notes = concat_ws(E'\n', nullif(notes, ''), 'Anulada: ' || left(trim(p_reason), 300))
   where id = o.id;
  insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
  values (o.org_id, o.branch_id, 'orders', o.id, 'sale_cancelled', auth.uid(),
          jsonb_build_object('reason', left(trim(p_reason), 300), 'total', o.total_amount));
end $$;

-- FUNCTION: cash_mov_guard()
CREATE FUNCTION public.cash_mov_guard() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
begin
  if coalesce(current_setting('veltrix.delete_expense', true), '') = '1' and old.type = 'expense' and old.route_id is not null then
    return old;
  end if;
  raise exception 'Este registro no se puede modificar ni borrar';
end $$;

-- FUNCTION: cash_movement_types()
CREATE FUNCTION public.cash_movement_types() RETURNS text[]
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare s register_shifts%rowtype;
begin
  s := my_open_shift();
  if s.branch_id is null then return '{}'; end if;
  return array(select t from (values ('expense','cash.expense'),('withdrawal','cash.withdraw'),('deposit','cash.deposit'),('change_fund','cash.change_fund')) v(t,k)
                where has_perm(k, s.branch_id) and (t <> 'withdrawal' or company_allows_withdrawals(s.company_id)));
end $$;

-- FUNCTION: cash_overview(uuid)
CREATE FUNCTION public.cash_overview(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_branch_manager(p_branch) then raise exception 'Sin permiso'; end if;
  return jsonb_build_object(
    'currency', (select c.base_currency from branches b join companies c on c.id = b.company_id where b.id = p_branch),
    'registers', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'id', r.id, 'name', r.name, 'active', r.is_active,
               'shift', (select jsonb_build_object(
                    'id', s.id, 'cashier', pr.full_name, 'opened_at', s.opened_at, 'opening', s.opening_cash,
                    'expected', _shift_expected_cash(s.id),
                    'cash_in', coalesce((select sum(amount) from payments where shift_id = s.id and method = 'cash'), 0),
                    'digital_in', coalesce((select sum(amount) from payments where shift_id = s.id and method <> 'cash'), 0),
                    'count', (select count(*) from payments where shift_id = s.id and amount > 0))
                  from register_shifts s left join profiles pr on pr.id = s.cashier_id
                 where s.register_id = r.id and s.status = 'open'))
             order by r.is_active desc, r.name), '[]'::jsonb)
        from cash_registers r where r.branch_id = p_branch and r.deleted_at is null),
    'closed', (
      select coalesce(jsonb_agg(x order by x->>'closed_at' desc), '[]'::jsonb) from (
        select jsonb_build_object(
                 'id', s.id, 'register', r.name, 'cashier', pr.full_name, 'opened_at', s.opened_at,
                 'closed_at', s.closed_at, 'expected', s.expected_cash, 'declared', s.declared_cash,
                 'difference', s.difference, 'status', s.status) as x
          from register_shifts s
          join cash_registers r on r.id = s.register_id
          left join profiles pr on pr.id = s.cashier_id
         where s.branch_id = p_branch and s.status <> 'open'
         order by s.closed_at desc limit 30) t),
    'reversals', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'id', rv.id, 'at', rv.created_at, 'reason', rv.reason, 'requested_by', rq.full_name,
               'amount', p.amount, 'method', p.method, 'customer', c.name, 'paid_at', p.collected_at)
             order by rv.created_at), '[]'::jsonb)
        from payment_reversals rv
        join payments p on p.id = rv.payment_id
        join customers c on c.id = p.customer_id
        left join profiles rq on rq.id = rv.requested_by
       where rv.branch_id = p_branch and rv.status = 'pending')
  );
end $$;

-- FUNCTION: cashier_find_debtors(text)
CREATE FUNCTION public.cashier_find_debtors(p_search text) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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
end $$;

-- FUNCTION: cashier_home()
CREATE FUNCTION public.cashier_home() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare s register_shifts%rowtype;
begin
  s := my_open_shift();

  return jsonb_build_object(
    'shift', case when s.id is null then null else jsonb_build_object(
      'id', s.id, 'can_reverse', has_perm('payments.reverse', s.branch_id),
      'opened_at', s.opened_at,
      'opening_cash', s.opening_cash, 'expected', case when has_perm('cash.see_expected', s.branch_id) then _shift_expected_cash(s.id) end,
      'register', (select name from cash_registers where id = s.register_id),
      'branch', (select name from branches where id = s.branch_id),
      'currency', (select base_currency from companies where id = s.company_id),
      'payments', (
        select coalesce(jsonb_agg(jsonb_build_object(
                 'id', p.id, 'at', p.collected_at, 'customer', c.name,
                 'method', p.method, 'amount', p.amount, 'is_reversal', p.reverses_payment_id is not null,
                 'reversal', (select r.status::text from payment_reversals r where r.payment_id = p.id and r.status in ('pending', 'approved') limit 1)) order by p.collected_at desc), '[]'::jsonb)
          from payments p join customers c on c.id = p.customer_id
         where p.shift_id = s.id),
      'movements', (
        select coalesce(jsonb_agg(jsonb_build_object(
                 'id', m.id, 'at', m.created_at, 'type', m.type,
                 'amount', m.amount, 'description', m.description) order by m.created_at desc), '[]'::jsonb)
          from cash_movements m
         where m.shift_id = s.id)
    ) end,

    'registers', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'id', r.id, 'name', r.name, 'branch', b.name, 'currency', co.base_currency,
               'busy', exists (select 1 from register_shifts x where x.register_id = r.id and x.status = 'open'))
             order by b.name, r.name), '[]'::jsonb)
        from cash_registers r
        join branches b on b.id = r.branch_id
        join companies co on co.id = r.company_id
       where r.is_active and r.deleted_at is null and b.is_active and b.deleted_at is null
         and (has_branch_role(r.branch_id, '{cashier}') or owner_of_branch(r.branch_id) or can_charge_tables(r.branch_id))),

    'last_closed', (
      select jsonb_build_object('status', x.status, 'difference', x.difference, 'closed_at', x.closed_at,
                                'currency', (select base_currency from companies where id = x.company_id))
        from register_shifts x
       where x.cashier_id = auth.uid() and x.status <> 'open'
         and x.org_id = (select p.org_id from profiles p where p.id = auth.uid())
       order by x.closed_at desc limit 1)
  );
end $$;

-- FUNCTION: cashier_order_items_v2(uuid)
CREATE FUNCTION public.cashier_order_items_v2(p_order uuid) RETURNS TABLE(description text, qty numeric, unit_price numeric, line_total numeric, sku text)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select i.description, i.qty, i.unit_price, i.line_total,
         case when has_perm('products.see_code', o.branch_id) then pr.sku end
    from order_items i
    join orders o on o.id = i.order_id
    left join products pr on pr.id = i.product_id
   where o.id = p_order
     and o.status = 'confirmed'
     and o.branch_id = (my_open_shift()).branch_id
     and i.kitchen_status is distinct from 'cancelled'
   order by i.created_at;
$$;

-- FUNCTION: check_order_module()
CREATE FUNCTION public.check_order_module() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_mod text := order_type_module(new.order_type); v_org uuid;
begin
  select org_id into v_org from branches where id = new.branch_id;
  if v_mod is not null and not module_enabled(v_org, v_mod) then
    raise exception 'El módulo % no está activo en esta cuenta', v_mod;
  end if;
  return new;
end $$;

-- FUNCTION: close_shift(uuid, numeric)
CREATE FUNCTION public.close_shift(p_shift uuid, p_declared_cash numeric) RETURNS public.shift_status
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare s register_shifts%rowtype; v_expected numeric; v_status shift_status;
begin
  select * into s from register_shifts where id = p_shift for update;
  if not found or s.cashier_id <> auth.uid() then raise exception 'Este turno no es suyo'; end if;
  if s.status <> 'open' then raise exception 'El turno ya está cerrado'; end if;
  if p_declared_cash is null or p_declared_cash < 0 then raise exception 'Declare el efectivo contado'; end if;

  v_expected := _shift_expected_cash(p_shift);
  v_status := case when p_declared_cash = v_expected then 'closed_ok' else 'discrepancy' end;
  update register_shifts
     set expected_cash = v_expected, declared_cash = p_declared_cash,
         difference = p_declared_cash - v_expected, status = v_status, closed_at = now()
   where id = p_shift;
  return v_status;
end $$;

-- FUNCTION: create_sale(uuid, jsonb, text, numeric, timestamp with time zone, uuid, public.order_type)
CREATE FUNCTION public.create_sale(p_branch uuid, p_items jsonb, p_notes text, p_discount numeric DEFAULT 0, p_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_customer uuid DEFAULT NULL::uuid, p_type public.order_type DEFAULT 'counter'::public.order_type) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_cur char(3); v_order uuid; v_customer uuid; it jsonb; pr products%rowtype; v_qty numeric;
  v_pct numeric := coalesce(p_discount, 0); v_cap numeric; v_full numeric := 0; v_net numeric := 0; v_price numeric;
  v_opt jsonb; v_base numeric; v_item uuid; v_pack integer;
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
    v_pack := _sale_pack(pr, it, v_qty);
    v_opt := item_options_check(pr.id, it->'options');
    -- Precio del producto: cotizado, por mayor o el que vio el cajero (si fue real); si no, el actual
    v_unit := _sale_item_price(b.id, pr, it, v_since, true);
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
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate, pack_units)
    values (b.org_id, v_order, pr.id, pr.name || coalesce(' (x' || v_pack || ')', '') || coalesce(' · ' || (v_opt->>'label'), ''), v_qty, v_price, pr.tax_rate, v_pack)
    returning id into v_item;
    -- Receta: número, médico y (controlado) paciente; las unidades que salen
    perform _rx_record(b, pr, it, v_order, v_item, v_qty * coalesce(v_pack, 1));
    insert into order_item_modifiers (org_id, order_item_id, option_id, name, price_delta)
    select b.org_id, v_item, mo.id, mo.name, mo.price_delta from modifier_options mo
     where mo.id in (select x::uuid from jsonb_array_elements_text(v_opt->'ids') x);
    -- Producto controlado por IMEI: los equipos elegidos salen vendidos, con su garantía
    perform _units_sell(v_item, it->'units');
  end loop;
  perform _quotes_convert(v_order, p_items);
  update orders set status = 'confirmed' where id = v_order;
  if v_pct > 0 then
    insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
    values (b.org_id, b.id, 'orders', v_order, 'sale_discount', auth.uid(),
            jsonb_build_object('pct', v_pct, 'amount', round(v_full - v_net, 2)));
  end if;
  return v_order;
end $$;

-- FUNCTION: create_sale_idem(uuid, jsonb, text, numeric, uuid, timestamp with time zone, text, uuid, public.payment_method, uuid, uuid, uuid)
CREATE FUNCTION public.create_sale_idem(p_branch uuid, p_items jsonb, p_notes text, p_discount numeric, p_uuid uuid, p_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_type text DEFAULT NULL::text, p_table uuid DEFAULT NULL::uuid, p_pay_method public.payment_method DEFAULT NULL::public.payment_method, p_shift uuid DEFAULT NULL::uuid, p_pay_uuid uuid DEFAULT NULL::uuid, p_customer uuid DEFAULT NULL::uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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
    v_order := create_sale(p_branch, p_items, p_notes, coalesce(p_discount, 0), v_at, p_customer,
                           case when p_type = 'field_presale' then 'field_presale' else 'counter' end::order_type);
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
end $$;

-- FUNCTION: decide_reversal(uuid, boolean)
CREATE FUNCTION public.decide_reversal(p_reversal uuid, p_approve boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare rv payment_reversals%rowtype; p payments%rowtype; v_new uuid; a record; v_late boolean;
begin
  select * into rv from payment_reversals where id = p_reversal for update;
  if not found or rv.status <> 'pending' then raise exception 'Solicitud inexistente o ya resuelta'; end if;
  if not is_branch_manager(rv.branch_id) then raise exception 'Solo supervisor u owner aprueban reversos'; end if;

  if not p_approve then
    update payment_reversals set status = 'rejected', decided_by = auth.uid(), decided_at = now() where id = rv.id;
    return;
  end if;

  select * into p from payments where id = rv.payment_id for update;
  if exists (select 1 from payments x where x.reverses_payment_id = p.id) then raise exception 'REVERSAL_EXISTS'; end if;
  -- ¿El dinero ya pasó por un cierre? Entonces es un ajuste posterior: queda marcado
  v_late := exists (select 1 from register_shifts where id = p.shift_id and status <> 'open')
         or exists (select 1 from route_settlements where id = p.settlement_id and status <> 'pending_delivery');

  insert into payments (branch_id, customer_id, origin_type, shift_id, route_id, settlement_id,
                        collected_by, method, amount, currency, custody_status, reverses_payment_id,
                        needs_review, review_note, collected_at)
  values (p.branch_id, p.customer_id, p.origin_type, p.shift_id, p.route_id, p.settlement_id,
          auth.uid(), p.method, -p.amount, p.currency, p.custody_status, p.id,
          v_late, case when v_late then 'Reverso posterior al cierre: ajustar en auditoría' end, now())
  returning id into v_new;

  for a in select installment_id, amount from payment_allocations where payment_id = p.id loop
    insert into payment_allocations (payment_id, installment_id, amount) values (v_new, a.installment_id, -a.amount);
  end loop;

  update payment_reversals set status = 'approved', decided_by = auth.uid(), decided_at = now(),
         reversal_payment_id = v_new where id = rv.id;
end $$;

-- FUNCTION: fill_org_from_payment()
CREATE FUNCTION public.fill_org_from_payment() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  select org_id into new.org_id from payments where id = new.payment_id;
  return new;
end $$;

-- FUNCTION: get_cashier_queue()
CREATE FUNCTION public.get_cashier_queue() RETURNS TABLE(order_id uuid, customer_id uuid, customer_name text, vendor_name text, total numeric, balance numeric, created_at timestamp with time zone, detail text)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select o.id, c.id, coalesce((select dt.name from dining_tables dt where dt.id = o.table_id), c.name), pv.full_name, o.total_amount,
         o.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0),
         o.created_at,
         (select nullif(trim(concat_ws(' ', a.brand, a.model, a.identifier)), '')
            from work_orders w join assets a on a.id = w.asset_id where w.order_id = o.id)
    from orders o
    join customers c on c.id = o.customer_id
    join profiles pv on pv.id = o.vendor_id
   where o.status = 'confirmed' and o.payment_condition = 'cash'
     and o.approval_status in ('auto_approved','approved')
     and o.branch_id = (my_open_shift()).branch_id
     and o.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0) > 0
     and not exists (select 1 from hotel_stays hs where hs.order_id = o.id)
     and not exists (select 1 from hotel_stay_orders so where so.order_id = o.id)
     and (has_branch_role(o.branch_id, '{cashier}') or owner_of_branch(o.branch_id) or is_branch_manager(o.branch_id)
          or (o.table_id is not null and can_charge_tables(o.branch_id)
              and (o.vendor_id = auth.uid() or has_perm('tables.others', o.branch_id))))
   order by o.created_at;
$$;

-- FUNCTION: guard_payment_update()
CREATE FUNCTION public.guard_payment_update() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
declare v_free text[] := array['settlement_id', 'custody_status', 'needs_review', 'review_note']
                         || case when old.receipt_no is null then array['receipt_no'] else array[]::text[] end;
begin
  if (to_jsonb(new) - v_free) <> (to_jsonb(old) - v_free) then
    raise exception 'Un cobro no se puede modificar: solicite un reverso';
  end if;
  return new;
end $$;

-- FUNCTION: my_sales(uuid, date, date, text)
CREATE FUNCTION public.my_sales(p_branch uuid, p_from date, p_to date, p_search text DEFAULT NULL::text) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare
  tz text; t0 timestamptz; t1 timestamptz; q text := nullif(lower(trim(coalesce(p_search, ''))), '');
  rows jsonb; s jsonb;
begin
  if not can_sell(p_branch) then raise exception 'Sin permiso'; end if;
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'Rango de fechas no válido'; end if;
  select timezone into tz from branches where id = p_branch;
  t0 := p_from::timestamp at time zone tz;
  t1 := (p_to + 1)::timestamp at time zone tz;
  select coalesce(jsonb_agg(x order by (x->>'at') desc), '[]'::jsonb) into rows from (
    select jsonb_build_object(
      'id', o.id, 'at', coalesce(o.confirmed_at, o.created_at), 'status', o.status, 'total', o.total_amount, 'currency', o.currency,
      'items', (select count(*) from order_items i where i.order_id = o.id),
      'condition', o.payment_condition,
      'customer', (select case when c.is_walk_in then null else c.name end from customers c where c.id = o.customer_id),
      'paid', o.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0) <= 0) as x
    from orders o
    where o.vendor_id = auth.uid() and o.branch_id = p_branch and o.deleted_at is null
      and o.status in ('confirmed', 'cancelled')
      and coalesce(o.confirmed_at, o.created_at) >= t0 and coalesce(o.confirmed_at, o.created_at) < t1
      and (q is null or lower(o.id::text) like q || '%'
           or exists (select 1 from customers c where c.id = o.customer_id and lower(c.name) like '%' || q || '%'))
    order by coalesce(o.confirmed_at, o.created_at) desc limit 300) t;
  select jsonb_build_object(
    'count', count(*) filter (where o.status = 'confirmed'),
    'total', coalesce(sum(o.total_amount) filter (where o.status = 'confirmed'), 0),
    'cancelled', count(*) filter (where o.status = 'cancelled'),
    'cancelled_total', coalesce(sum(o.total_amount) filter (where o.status = 'cancelled'), 0)) into s
  from orders o
  where o.vendor_id = auth.uid() and o.branch_id = p_branch and o.deleted_at is null
    and o.status in ('confirmed', 'cancelled')
    and coalesce(o.confirmed_at, o.created_at) >= t0 and coalesce(o.confirmed_at, o.created_at) < t1;
  return jsonb_build_object('summary', s, 'sales', rows);
end $$;

-- FUNCTION: open_shift(uuid, numeric)
CREATE FUNCTION public.open_shift(p_register uuid, p_opening_cash numeric) RETURNS uuid
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
declare v_id uuid; v_branch uuid;
begin
  select branch_id into v_branch from cash_registers where id = p_register;
  insert into register_shifts (branch_id, register_id, cashier_id, opening_cash)
  values (v_branch, p_register, auth.uid(), p_opening_cash) returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: order_lifecycle()
CREATE FUNCTION public.order_lifecycle() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_sub numeric; v_tax numeric; v_inst numeric; c record;
begin
  -- Borrador → Confirmado
  if old.status = 'draft' and new.status = 'confirmed' then
    select coalesce(sum(line_total),0), coalesce(sum(round(line_total * tax_rate, 2)),0)
      into v_sub, v_tax from order_items
     where order_id = new.id and kitchen_status is distinct from 'cancelled';
    if v_sub <= 0 then raise exception 'El pedido no tiene ítems'; end if;
    new.subtotal := v_sub; new.tax_amount := v_tax;
    new.total_amount := v_sub + v_tax + new.tip_amount;
    new.approved_by := null; new.approved_at := null; new.confirmed_at := now();
    select credit_status, credit_limit, is_walk_in into c from customers where id = new.customer_id;

    if new.payment_condition = 'cash' then
      delete from installments where order_id = new.id;
      insert into installments (order_id, number, due_date, amount)
      values (new.id, 1, branch_today(new.branch_id), new.total_amount);
      new.approval_status := 'auto_approved';
    else
      if c.is_walk_in then raise exception 'Consumidor final no puede comprar a crédito'; end if;
      select coalesce(sum(amount),0) into v_inst from installments where order_id = new.id;
      if v_inst <> new.total_amount then
        raise exception 'Las cuotas suman % pero el total es %', v_inst, new.total_amount;
      end if;
      if new.order_type = 'loan' then
        new.approval_status := coalesce(nullif(current_setting('veltrix.loan_approval', true), ''), 'pending_supervisor')::approval_status;
      elsif c.credit_status <> 'approved'
         or customer_open_balance(new.customer_id) + new.total_amount > c.credit_limit then
        new.approval_status := 'pending_supervisor';
      else
        new.approval_status := 'auto_approved';
      end if;
    end if;

    -- Descuento de inventario (productos + recetas)
    perform apply_order_stock(new.id, new.branch_id, new.warehouse_id, new.order_type::text, 1);
    if new.order_type = 'delivery' or new.order_type = 'field_presale' then
      new.delivery_status := coalesce(new.delivery_status, 'pending');
    end if;
    return new;
  end if;

  if old.status = 'draft' then
    if new.approval_status is distinct from old.approval_status then
      raise exception 'La aprobación la define el sistema o el supervisor';
    end if;
    return new;
  end if;

  -- Pedido confirmado
  if (new.customer_id, new.payment_condition, new.currency, new.subtotal, new.tax_amount, new.total_amount, new.branch_id)
     is distinct from
     (old.customer_id, old.payment_condition, old.currency, old.subtotal, old.tax_amount, old.total_amount, old.branch_id) then
    raise exception 'Los montos de un pedido confirmado no se pueden cambiar';
  end if;
  if new.status = 'draft' then raise exception 'Un pedido confirmado no vuelve a borrador'; end if;

  -- Solo cambia el estado de entrega: lo puede hacer quien vende o reparte
  if (to_jsonb(new) - array['delivery_status','updated_at']) = (to_jsonb(old) - array['delivery_status','updated_at']) then
    return new;
  end if;

  if auth.uid() is not null and not is_branch_manager(old.branch_id)
     and current_setting('veltrix.loan_cancel', true) is distinct from 'on' then
    raise exception 'Solo supervisor u owner pueden modificar un pedido confirmado';
  end if;
  if new.status = 'cancelled' and old.status <> 'cancelled' then
    if exists (select 1 from installments i where i.order_id = old.id and installment_paid(i.id) <> 0) then
      raise exception 'El pedido tiene cobros: primero hay que reversarlos';
    end if;
    if old.approval_status <> 'rejected' then
      perform apply_order_stock(old.id, old.branch_id, old.warehouse_id, old.order_type::text, -1);
    end if;
  end if;
  if new.approval_status is distinct from old.approval_status then
    if old.approval_status <> 'pending_supervisor' or new.approval_status not in ('approved','rejected') then
      raise exception 'Cambio de aprobación no permitido';
    end if;
    new.approved_by := auth.uid(); new.approved_at := now();
    if new.approval_status = 'rejected' then   -- crédito rechazado: la mercadería vuelve al stock
      perform apply_order_stock(old.id, old.branch_id, old.warehouse_id, old.order_type::text, -1);
    end if;
  end if;
  return new;
end $$;

-- FUNCTION: order_ticket(uuid)
CREATE FUNCTION public.order_ticket(p_order uuid) RETURNS integer
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$ select o.ticket_no from orders o where o.id = p_order and can_sell(o.branch_id); $$;

-- FUNCTION: order_type_module(public.order_type)
CREATE FUNCTION public.order_type_module(p_type public.order_type) RETURNS text
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case p_type when 'dine_in' then 'restaurant' when 'takeaway' then 'restaurant'
                     when 'work_order' then 'workshop' when 'field_presale' then 'distribution' end;
$$;

-- FUNCTION: pay_qr_info(uuid, uuid)
CREATE FUNCTION public.pay_qr_info(p_branch uuid DEFAULT NULL::uuid, p_shift uuid DEFAULT NULL::uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_branch uuid; b branches%rowtype;
begin
  if p_shift is not null then
    select branch_id into v_branch from register_shifts where id = p_shift and (cashier_id = auth.uid() or is_branch_manager(branch_id));
  else
    v_branch := p_branch;
  end if;
  if v_branch is null or not is_branch_member(v_branch) then raise exception 'PERM_DENIED'; end if;
  select * into b from branches where id = v_branch;
  return jsonb_build_object('org_id', b.org_id, 'branch_id', b.id, 'path', b.pay_qr_path, 'note', b.pay_qr_note,
                            'manager', is_branch_manager(b.id));
end $$;

-- FUNCTION: payment_proof_add(uuid, text)
CREATE FUNCTION public.payment_proof_add(p_offline_uuid uuid, p_path text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare p payments%rowtype;
begin
  select * into p from payments where offline_uuid = p_offline_uuid;
  if not found then raise exception 'Cobro no encontrado'; end if;
  if not (p.collected_by = auth.uid() or is_branch_manager(p.branch_id)) then raise exception 'PERM_DENIED'; end if;
  if split_part(p_path, '/', 1) <> p.org_id::text or split_part(p_path, '/', 2) <> p.branch_id::text then raise exception 'Ruta inválida'; end if;
  insert into payment_attachments (payment_id, org_id, branch_id, path, created_by)
  values (p.id, p.org_id, p.branch_id, p_path, auth.uid())
  on conflict (payment_id) do update set path = excluded.path, created_by = excluded.created_by, created_at = now();
end $$;

-- FUNCTION: payment_receipt_data(uuid)
CREATE FUNCTION public.payment_receipt_data(p_payment uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare p payments%rowtype; c customers%rowtype;
begin
  select * into p from payments where (id = p_payment or offline_uuid = p_payment) and reverses_payment_id is null limit 1;
  if not found then raise exception 'RECEIPT_PENDING'; end if;
  if not (p.collected_by = auth.uid() or branch_reader(p.branch_id) or has_branch_role(p.branch_id, '{cashier}')
          or exists (select 1 from collection_routes r where r.id = p.route_id and r.collector_id = auth.uid())) then
    raise exception 'Sin permiso';
  end if;
  select * into c from customers where id = p.customer_id;
  return jsonb_build_object(
    'id', p.id, 'receipt_no', p.receipt_no, 'at', p.collected_at, 'currency', p.currency, 'amount', p.amount,
    'method', p.method, 'kind', p.kind, 'origin', p.origin_type,
    'voided', exists (select 1 from payments r where r.reverses_payment_id = p.id),
    'company', (select jsonb_build_object('name', co.legal_name, 'tax_id', co.tax_id) from companies co where co.id = p.company_id),
    'branch', (select jsonb_build_object('name', b.name, 'address', b.address, 'timezone', b.timezone) from branches b where b.id = p.branch_id),
    'customer', case when c.is_walk_in then null else c.name end,
    'collector', (select full_name from profiles where id = p.collected_by),
    'applied', (select coalesce(jsonb_agg(jsonb_build_object('sale', o.receipt_no, 'number', i.number, 'amount', a.amount)
                                          order by i.due_date, o.created_at, i.number), '[]'::jsonb)
                  from payment_allocations a join installments i on i.id = a.installment_id join orders o on o.id = i.order_id
                 where a.payment_id = p.id),
    'balance', case when c.is_walk_in then null else customer_open_balance(c.id) end);
end $$;

-- FUNCTION: pos_catalog(uuid)
CREATE FUNCTION public.pos_catalog(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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
                        (select coalesce(jsonb_agg(jsonb_build_object('id', u.id, 'identifier', u.identifier) order by u.received_at), '[]'::jsonb)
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
end $$;

-- FUNCTION: pos_categories(uuid)
CREATE FUNCTION public.pos_categories(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not can_sell(p_branch) then raise exception 'Sin permiso para vender en esta sucursal'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name) order by c.position, c.name)
          from product_categories c join branches b on b.company_id = c.company_id
         where b.id = p_branch and c.deleted_at is null), '[]'::jsonb);
end $$;

-- FUNCTION: receipt_data(uuid)
CREATE FUNCTION public.receipt_data(p_order uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o orders%rowtype;
begin
  select * into o from orders where id = p_order and deleted_at is null;
  if not found or not (o.vendor_id = auth.uid() or branch_reader(o.branch_id) or has_branch_role(o.branch_id, '{cashier,waiter}')) then
    raise exception 'Sin permiso';
  end if;
  return jsonb_build_object(
    'id', o.id, 'receipt_no', o.receipt_no, 'at', coalesce(o.confirmed_at, o.created_at), 'status', o.status, 'condition', o.payment_condition,
    'currency', o.currency, 'total', o.total_amount, 'tip', o.tip_amount, 'notes', o.notes,
    'paid', _order_paid(o.id),
    'invoice', case when o.invoice_no is not null then jsonb_build_object('no', o.invoice_no, 'code', o.invoice_code, 'at', o.invoiced_at) end,
    'company', (select jsonb_build_object('name', c.legal_name, 'tax_id', c.tax_id) from companies c where c.id = o.company_id),
    'branch', (select jsonb_build_object('name', b.name, 'address', b.address, 'timezone', b.timezone) from branches b where b.id = o.branch_id),
    'customer', (select case when c.is_walk_in then null else c.name end from customers c where c.id = o.customer_id),
    'vendor', (select full_name from profiles where id = o.vendor_id),
    'items', (select coalesce(jsonb_agg(jsonb_build_object('description', i.description, 'qty', i.qty, 'price', i.unit_price, 'total', i.line_total,
                'warranty', _item_warranty(i.id),
                'rx', (select jsonb_build_object('no', d.rx_number, 'doctor', d.doctor) from dispensations d where d.order_item_id = i.id limit 1))
                order by i.created_at), '[]'::jsonb) from order_items i where i.order_id = o.id),
    'installments', (select coalesce(jsonb_agg(jsonb_build_object('number', i.number, 'due', i.due_date, 'amount', i.amount) order by i.number), '[]'::jsonb) from installments i where i.order_id = o.id));
end $$;

-- FUNCTION: refund_sale(uuid, text)
CREATE FUNCTION public.refund_sale(p_order uuid, p_reason text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o orders%rowtype; pay record; v_rev uuid;
begin
  select * into o from orders where id = p_order and deleted_at is null for update;
  if not found or not is_branch_manager(o.branch_id) then raise exception 'Sin permiso'; end if;
  if o.status <> 'confirmed' then raise exception 'SALE_NOT_CANCELLABLE'; end if;
  if coalesce(trim(p_reason), '') = '' then raise exception 'Indique el motivo'; end if;
  for pay in
    select distinct p.id
      from payments p
      join payment_allocations pa on pa.payment_id = p.id
      join installments i on i.id = pa.installment_id
     where i.order_id = o.id and p.reverses_payment_id is null
       and not exists (select 1 from payments r where r.reverses_payment_id = p.id)
  loop
    if exists (select 1 from payment_allocations pa2 join installments i2 on i2.id = pa2.installment_id
                where pa2.payment_id = pay.id and i2.order_id <> o.id) then
      raise exception 'REFUND_SHARED_PAYMENT';
    end if;
    insert into payment_reversals (branch_id, payment_id, requested_by, reason)
    values (o.branch_id, pay.id, auth.uid(), 'Devolución de venta: ' || left(trim(p_reason), 200)) returning id into v_rev;
    perform decide_reversal(v_rev, true);
  end loop;
  perform cancel_sale(p_order, 'Devolución: ' || left(trim(p_reason), 280));
  insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
  values (o.org_id, o.branch_id, 'orders', o.id, 'sale_refunded', auth.uid(),
          jsonb_build_object('reason', left(trim(p_reason), 300), 'total', o.total_amount));
end $$;

-- FUNCTION: register_payment(uuid, public.payment_origin, public.payment_method, numeric, uuid, uuid, uuid[], uuid, timestamp with time zone, uuid, text)
CREATE FUNCTION public.register_payment(p_customer uuid, p_origin public.payment_origin, p_method public.payment_method, p_amount numeric, p_shift uuid DEFAULT NULL::uuid, p_route uuid DEFAULT NULL::uuid, p_installment_ids uuid[] DEFAULT NULL::uuid[], p_offline_uuid uuid DEFAULT NULL::uuid, p_collected_at timestamp with time zone DEFAULT now(), p_order uuid DEFAULT NULL::uuid, p_kind text DEFAULT NULL::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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
end $$;

-- FUNCTION: request_cancel_sale(uuid, text)
CREATE FUNCTION public.request_cancel_sale(p_order uuid, p_reason text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o orders%rowtype; v_id uuid; v_paid boolean; v_kind text;
begin
  select * into o from orders where id = p_order and deleted_at is null;
  if not found then raise exception 'Venta inexistente'; end if;
  if coalesce(trim(p_reason), '') = '' then raise exception 'Indique el motivo'; end if;
  v_paid := _order_paid(o.id) <> 0;
  v_kind := case when v_paid then 'refund_sale' else 'cancel_sale' end;
  if is_branch_manager(o.branch_id) then
    if v_paid then perform refund_sale(p_order, p_reason); else perform cancel_sale(p_order, p_reason); end if;
    return null;
  end if;
  if not (o.vendor_id = auth.uid() or can_sell(o.branch_id)) then raise exception 'Sin permiso'; end if;
  if not has_perm('sales.cancel_request', o.branch_id) then raise exception 'PERM_DENIED'; end if;
  if o.status <> 'confirmed' then raise exception 'SALE_NOT_CANCELLABLE'; end if;
  if exists (select 1 from approval_requests where ref_id = p_order and status = 'pending') then raise exception 'REQUEST_PENDING'; end if;
  insert into approval_requests (org_id, branch_id, kind, ref_id, amount, reason)
  values (o.org_id, o.branch_id, v_kind, o.id, o.total_amount, left(trim(p_reason), 300)) returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: request_reversal(uuid, text)
CREATE FUNCTION public.request_reversal(p_payment uuid, p_reason text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare p payments%rowtype; v_id uuid;
begin
  select * into p from payments where id = p_payment;
  if not found then raise exception 'Cobro inexistente'; end if; if not has_perm('payments.reverse', p.branch_id) then raise exception 'PERM_DENIED'; end if;
  if p.reverses_payment_id is not null then raise exception 'Un reverso no se puede reversar'; end if;
  if p.collected_by <> auth.uid() and not is_branch_manager(p.branch_id) then
    raise exception 'Sin permiso para solicitar este reverso';
  end if;
  if coalesce(trim(p_reason), '') = '' then raise exception 'Indique el motivo'; end if;
  if exists (select 1 from payment_reversals r where r.payment_id = p.id and r.status in ('pending','approved')) then raise exception 'REVERSAL_EXISTS'; end if;
  insert into payment_reversals (branch_id, payment_id, requested_by, reason)
  values (p.branch_id, p.id, auth.uid(), p_reason) returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: sale_detail(uuid)
CREATE FUNCTION public.sale_detail(p_order uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o orders%rowtype; v_sku boolean;
begin
  select * into o from orders where id = p_order and deleted_at is null;
  if not found or not branch_reader(o.branch_id) then raise exception 'Sin permiso'; end if; v_sku := has_perm('products.see_code', o.branch_id);
  return jsonb_build_object(
    'id', o.id, 'at', o.confirmed_at, 'status', o.status, 'condition', o.payment_condition,
    'approval', o.approval_status, 'type', o.order_type, 'total', o.total_amount, 'currency', o.currency,
    'notes', o.notes, 'paid', _order_paid(o.id),
    'customer', (select case when is_walk_in then null else name end from customers where id = o.customer_id),
    'vendor', (select full_name from profiles where id = o.vendor_id),
    'items', (select coalesce(jsonb_agg(jsonb_build_object(
                'description', i.description, 'qty', i.qty, 'price', i.unit_price, 'total', i.line_total, 'sku', case when v_sku then (select pr.sku from products pr where pr.id = i.product_id) end,
                'warranty', _item_warranty(i.id))
                order by i.created_at), '[]'::jsonb) from order_items i where i.order_id = o.id),
    'installments', (select coalesce(jsonb_agg(jsonb_build_object(
                'number', i.number, 'due', i.due_date, 'amount', i.amount, 'paid', installment_paid(i.id))
                order by i.number), '[]'::jsonb) from installments i where i.order_id = o.id),
    'payments', (select coalesce(jsonb_agg(jsonb_build_object(
                'at', p.collected_at, 'method', p.method, 'amount', a.amount,
                'by', pr.full_name, 'origin', p.origin_type) order by p.collected_at), '[]'::jsonb)
                from payment_allocations a
                join installments i on i.id = a.installment_id
                join payments p on p.id = a.payment_id
                left join profiles pr on pr.id = p.collected_by
               where i.order_id = o.id)
  );
end $$;

-- FUNCTION: sales_list(uuid, date, date, text)
CREATE FUNCTION public.sales_list(p_branch uuid, p_from date, p_to date, p_search text DEFAULT NULL::text) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_tz text; v_cur char(3); v_q text; v_from timestamptz; v_to timestamptz; v jsonb;
begin
  if not branch_reader(p_branch) then raise exception 'Sin permiso'; end if;
  if p_from is null or p_to is null or p_to < p_from then raise exception 'Rango de fechas inválido'; end if;
  if p_to - p_from > 366 then raise exception 'Rango de fechas demasiado grande'; end if;
  select b.timezone, c.base_currency into v_tz, v_cur
    from branches b join companies c on c.id = b.company_id where b.id = p_branch;
  v_from := p_from::timestamp at time zone v_tz;
  v_to := (p_to + 1)::timestamp at time zone v_tz;
  v_q := nullif(lower(trim(coalesce(p_search, ''))), '');

  with base as (
    select o.id, o.confirmed_at, o.status, o.payment_condition, o.approval_status, o.order_type,
           o.total_amount, o.currency, c.name as customer, c.is_walk_in, pr.full_name as vendor,
           case when o.status = 'confirmed' then _order_paid(o.id) else 0 end as paid,
           (select count(*) from order_items i where i.order_id = o.id) as items
      from orders o
      join customers c on c.id = o.customer_id
      left join profiles pr on pr.id = o.vendor_id
     where o.branch_id = p_branch and o.deleted_at is null
       and o.status in ('confirmed', 'cancelled')
       and o.confirmed_at >= v_from and o.confirmed_at < v_to
       and (v_q is null or lower(c.name) like '%' || v_q || '%'
            or lower(coalesce(pr.full_name, '')) like '%' || v_q || '%'
            or lower(o.id::text) like v_q || '%')
  )
  select jsonb_build_object(
    'currency', v_cur,
    'summary', (select jsonb_build_object(
        'count', count(*) filter (where status = 'confirmed' and approval_status is distinct from 'rejected'),
        'total', coalesce(sum(total_amount) filter (where status = 'confirmed' and approval_status is distinct from 'rejected'), 0),
        'paid', coalesce(sum(paid) filter (where status = 'confirmed'), 0),
        'cash_sales', coalesce(sum(total_amount) filter (where status = 'confirmed' and payment_condition = 'cash'), 0),
        'credit_sales', coalesce(sum(total_amount) filter (where status = 'confirmed' and payment_condition = 'credit'
                                                           and approval_status is distinct from 'rejected'), 0),
        'cancelled', count(*) filter (where status = 'cancelled')) from base),
    'by_vendor', (select coalesce(jsonb_agg(x order by x.total desc), '[]'::jsonb) from (
        select coalesce(vendor, '—') as name, count(*) as count, sum(total_amount) as total
          from base where status = 'confirmed' and approval_status is distinct from 'rejected'
         group by vendor) x),
    'orders', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', id, 'at', confirmed_at, 'status', status, 'condition', payment_condition,
        'approval', approval_status, 'type', order_type, 'total', total_amount, 'paid', paid,
        'customer', case when is_walk_in then null else customer end, 'vendor', vendor, 'items', items)
        order by confirmed_at desc), '[]'::jsonb)
        from (select * from base order by confirmed_at desc limit 300) l),
    'truncated', (select count(*) > 300 from base)
  ) into v;
  return v;
end $$;

-- FUNCTION: save_register(uuid, uuid, text, boolean)
CREATE FUNCTION public.save_register(p_id uuid, p_branch uuid, p_name text, p_active boolean DEFAULT true) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_id uuid; v_name text := trim(coalesce(p_name, ''));
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not is_branch_manager(b.id) then raise exception 'Sin permiso'; end if;
  if v_name = '' or length(v_name) > 60 then raise exception 'Indique el nombre'; end if;
  if exists (select 1 from cash_registers where branch_id = b.id and lower(name) = lower(v_name)
               and deleted_at is null and id is distinct from p_id) then
    raise exception 'REGISTER_NAME_TAKEN';
  end if;
  if p_id is null then
    if (select count(*) from cash_registers where branch_id = b.id and deleted_at is null) >= 20 then
      raise exception 'REGISTER_LIMIT';
    end if;
    insert into cash_registers (org_id, company_id, branch_id, name, created_by)
    values (b.org_id, b.company_id, b.id, v_name, auth.uid()) returning id into v_id;
  else
    if not coalesce(p_active, true)
       and exists (select 1 from register_shifts where register_id = p_id and status = 'open') then
      raise exception 'REGISTER_HAS_OPEN_SHIFT';
    end if;
    update cash_registers set name = v_name, is_active = coalesce(p_active, true), updated_at = now()
     where id = p_id and branch_id = b.id and deleted_at is null returning id into v_id;
    if v_id is null then raise exception 'Caja inexistente'; end if;
  end if;
  return v_id;
end $$;

-- FUNCTION: seller_branches()
CREATE FUNCTION public.seller_branches() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', b.id, 'name', b.name, 'company', c.legal_name, 'currency', c.base_currency)
         order by c.legal_name, b.code), '[]'::jsonb)
    from branches b join companies c on c.id = b.company_id
   where b.deleted_at is null and b.is_active and c.deleted_at is null and can_sell(b.id);
$$;

-- FUNCTION: set_pay_qr(uuid, text, text)
CREATE FUNCTION public.set_pay_qr(p_branch uuid, p_path text, p_note text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype;
begin
  select * into b from branches where id = p_branch;
  if not found or not is_branch_manager(p_branch) then raise exception 'PERM_DENIED'; end if;
  if p_path is not null and split_part(p_path, '/', 1) <> b.org_id::text or p_path is not null and split_part(p_path, '/', 2) <> b.id::text then
    raise exception 'Ruta inválida';
  end if;
  update branches set pay_qr_path = p_path, pay_qr_note = nullif(left(trim(coalesce(p_note, '')), 160), ''), updated_at = now()
   where id = p_branch;
end $$;

-- FUNCTION: set_payment_geo(uuid, numeric, numeric)
CREATE FUNCTION public.set_payment_geo(p_offline_uuid uuid, p_lat numeric, p_lng numeric) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_pay payments%rowtype;
begin
  if p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180 then return; end if;
  select * into v_pay from payments where offline_uuid = p_offline_uuid and collected_by = auth.uid();
  if not found then return; end if;
  insert into payment_geo (payment_id, org_id, lat, lng)
  values (v_pay.id, v_pay.org_id, round(p_lat, 6), round(p_lng, 6))
  on conflict (payment_id) do nothing;
end $$;

-- FUNCTION: set_ticket_no()
CREATE FUNCTION public.set_ticket_no() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_tz text; v_day date;
begin
  if old.status = 'draft' and new.status = 'confirmed' and new.order_type <> 'dine_in' and new.ticket_no is null
     and new.order_type::text in ('counter', 'takeaway', 'delivery') and org_service(new.org_id, 'tickets') then
    perform pg_advisory_xact_lock(hashtextextended('ticket:' || new.branch_id::text, 0));
    select coalesce(timezone, 'UTC') into v_tz from branches where id = new.branch_id;
    v_day := (now() at time zone v_tz)::date;
    new.ticket_no := coalesce((select max(o.ticket_no) from orders o
                                where o.branch_id = new.branch_id and o.ticket_no is not null
                                  and (o.confirmed_at at time zone v_tz)::date = v_day), 0) + 1;
  end if;
  return new;
end $$;

-- FUNCTION: shift_detail(uuid)
CREATE FUNCTION public.shift_detail(p_shift uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare s register_shifts%rowtype;
begin
  select * into s from register_shifts where id = p_shift;
  if not found or not is_branch_manager(s.branch_id) then raise exception 'Sin permiso'; end if;
  return jsonb_build_object(
    'id', s.id, 'status', s.status, 'opened_at', s.opened_at, 'closed_at', s.closed_at,
    'opening', s.opening_cash,
    'expected', coalesce(s.expected_cash, _shift_expected_cash(s.id)),
    'declared', s.declared_cash, 'difference', s.difference,
    'cashier', (select full_name from profiles where id = s.cashier_id),
    'register', (select name from cash_registers where id = s.register_id),
    'payments', (select coalesce(jsonb_agg(jsonb_build_object(
                   'at', p.collected_at, 'customer', c.name, 'walk_in', c.is_walk_in, 'method', p.method,
                   'amount', p.amount, 'reversal', p.reverses_payment_id is not null)
                   order by p.collected_at), '[]'::jsonb)
                   from payments p join customers c on c.id = p.customer_id where p.shift_id = s.id),
    'movements', (select coalesce(jsonb_agg(jsonb_build_object(
                   'at', m.created_at, 'type', m.type, 'amount', m.amount, 'description', m.description)
                   order by m.created_at), '[]'::jsonb) from cash_movements m where m.shift_id = s.id),
    'settlements', (select coalesce(jsonb_agg(jsonb_build_object(
                   'at', st.received_at, 'collector', pr.full_name, 'expected', st.expected_cash_delivery,
                   'declared', st.declared_cash_delivered, 'difference', st.difference)
                   order by st.received_at), '[]'::jsonb)
                   from route_settlements st left join profiles pr on pr.id = st.collector_id
                  where st.received_by_shift_id = s.id)
  );
end $$;

-- FUNCTION: shift_proofs(uuid)
CREATE FUNCTION public.shift_proofs(p_shift uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare s register_shifts%rowtype;
begin
  select * into s from register_shifts where id = p_shift;
  if not found or not (is_branch_manager(s.branch_id) or branch_reader(s.branch_id)) then raise exception 'PERM_DENIED'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object(
            'at', p.collected_at, 'amount', p.amount, 'method', p.method, 'path', a.path,
            'customer', (select c.name from customers c where c.id = p.customer_id and not c.is_walk_in))
          order by p.collected_at), '[]'::jsonb)
    from payments p join payment_attachments a on a.payment_id = p.id
   where p.shift_id = p_shift);
end $$;

-- FUNCTION: track_allocation()
CREATE FUNCTION public.track_allocation() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_at timestamptz;
begin
  if tg_op = 'INSERT' then
    if new.amount > 0 then select collected_at into v_at from payments where id = new.payment_id; end if;
    insert into installment_totals (installment_id, paid, last_at) values (new.installment_id, new.amount, v_at)
    on conflict (installment_id) do update
      set paid = installment_totals.paid + excluded.paid,
          last_at = greatest(installment_totals.last_at, excluded.last_at);
  elsif tg_op = 'DELETE' then
    update installment_totals set paid = paid - old.amount where installment_id = old.installment_id;
  end if;
  return null;
end $$;

-- FUNCTION: validate_allocation()
CREATE FUNCTION public.validate_allocation() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare p payments%rowtype; i record; v_sum_pay numeric;
begin
  perform 1 from installments where id = new.installment_id for update;
  select * into p from payments where id = new.payment_id;
  select ins.*, o.status as o_status, o.approval_status
    into i from installments ins join orders o on o.id = ins.order_id
   where ins.id = new.installment_id;

  if p.currency <> i.currency then raise exception 'Moneda del cobro distinta a la de la cuota'; end if;
  if p.customer_id <> i.customer_id then raise exception 'El cobro y la cuota son de clientes distintos'; end if;
  if sign(new.amount) <> sign(p.amount) then raise exception 'Signo de aplicación inválido'; end if;

  select coalesce(sum(amount),0) into v_sum_pay from payment_allocations where payment_id = p.id;
  if abs(v_sum_pay + new.amount) > abs(p.amount) then
    raise exception 'Se aplicó más de lo cobrado';
  end if;

  if p.reverses_payment_id is null then
    if i.o_status <> 'confirmed' or i.approval_status not in ('auto_approved','approved') then
      raise exception 'Esa cuota no está habilitada para cobro';
    end if;
    if installment_paid(i.id) + new.amount > i.amount then
      raise exception 'El monto excede el saldo de la cuota';
    end if;
    if p.origin_type = 'field_route' and not exists (
         select 1 from route_assignments ra join branches b on b.id = ra.branch_id
         where ra.installment_id = i.id and ra.route_id = p.route_id
           and ra.assign_date = (p.collected_at at time zone b.timezone)::date) then
      update payments set needs_review = true,
             review_note = 'Cobro sin asignación vigente para esa ruta y fecha (posible conflicto offline)'
       where id = p.id;
    end if;
  end if;

  new.org_id := p.org_id;
  return new;
end $$;

-- ======================================================================
-- Triggers
-- ======================================================================

-- TRIGGER: payment_allocations allocations_immutable
CREATE TRIGGER allocations_immutable BEFORE DELETE OR UPDATE ON public.payment_allocations FOR EACH ROW EXECUTE FUNCTION public.forbid_change();

-- TRIGGER: payment_allocations allocations_scope
CREATE TRIGGER allocations_scope BEFORE INSERT ON public.payment_allocations FOR EACH ROW EXECUTE FUNCTION public.fill_org_from_payment();

-- TRIGGER: payment_allocations allocations_validate
CREATE TRIGGER allocations_validate BEFORE INSERT ON public.payment_allocations FOR EACH ROW EXECUTE FUNCTION public.validate_allocation();

-- TRIGGER: cash_movements cash_mov_no_delete
CREATE TRIGGER cash_mov_no_delete BEFORE DELETE ON public.cash_movements FOR EACH ROW EXECUTE FUNCTION public.cash_mov_guard();

-- TRIGGER: cash_movements cash_movements_audit
CREATE TRIGGER cash_movements_audit AFTER INSERT OR DELETE OR UPDATE ON public.cash_movements FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: cash_movements cash_movements_scope
CREATE TRIGGER cash_movements_scope BEFORE INSERT OR UPDATE OF branch_id ON public.cash_movements FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: cash_registers cash_registers_audit
CREATE TRIGGER cash_registers_audit AFTER INSERT OR DELETE OR UPDATE ON public.cash_registers FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: cash_registers cash_registers_scope
CREATE TRIGGER cash_registers_scope BEFORE INSERT OR UPDATE OF branch_id ON public.cash_registers FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: cash_registers cash_registers_updated_at
CREATE TRIGGER cash_registers_updated_at BEFORE UPDATE ON public.cash_registers FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- TRIGGER: cash_movements cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.cash_movements FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: cash_registers cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.cash_registers FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: offline_sales cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.offline_sales FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: order_items cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.order_items FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: orders cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.orders FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: payment_allocations cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.payment_allocations FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: payment_attachments cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.payment_attachments FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: payment_geo cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.payment_geo FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: payment_reversals cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.payment_reversals FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: payments cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.payments FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: register_shifts cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.register_shifts FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: order_items live_order_items
CREATE TRIGGER live_order_items AFTER INSERT OR DELETE OR UPDATE ON public.order_items FOR EACH ROW EXECUTE FUNCTION public.live_ping('tables');

-- TRIGGER: orders live_orders
CREATE TRIGGER live_orders AFTER INSERT OR UPDATE ON public.orders FOR EACH ROW EXECUTE FUNCTION public.live_ping('tables,delivery,dispatch');

-- TRIGGER: cash_movements notice_expense
CREATE TRIGGER notice_expense AFTER INSERT OR DELETE ON public.cash_movements FOR EACH ROW EXECUTE FUNCTION public.trg_notice_expense();

-- TRIGGER: order_items order_items_draft
CREATE TRIGGER order_items_draft BEFORE INSERT OR DELETE OR UPDATE ON public.order_items FOR EACH ROW EXECUTE FUNCTION public.guard_draft_children();

-- TRIGGER: order_items order_items_events
CREATE TRIGGER order_items_events AFTER INSERT OR DELETE OR UPDATE ON public.order_items FOR EACH ROW EXECUTE FUNCTION public.log_order_item_event();

-- TRIGGER: order_items order_items_kitchen
CREATE TRIGGER order_items_kitchen BEFORE INSERT ON public.order_items FOR EACH ROW EXECUTE FUNCTION public.set_kitchen_status();

-- TRIGGER: order_items order_items_portions
CREATE TRIGGER order_items_portions BEFORE INSERT OR UPDATE OF qty, product_id ON public.order_items FOR EACH ROW EXECUTE FUNCTION public.order_items_portions();

-- TRIGGER: order_items order_items_ready_at
CREATE TRIGGER order_items_ready_at BEFORE UPDATE OF kitchen_status ON public.order_items FOR EACH ROW EXECUTE FUNCTION public.set_item_ready_at();

-- TRIGGER: order_items order_items_scope
CREATE TRIGGER order_items_scope BEFORE INSERT ON public.order_items FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_order();

-- TRIGGER: orders orders_audit
CREATE TRIGGER orders_audit AFTER INSERT OR DELETE OR UPDATE ON public.orders FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: orders orders_events
CREATE TRIGGER orders_events AFTER UPDATE OF status ON public.orders FOR EACH ROW WHEN ((old.status IS DISTINCT FROM new.status)) EXECUTE FUNCTION public.emit_order_event();

-- TRIGGER: orders orders_lifecycle
CREATE TRIGGER orders_lifecycle BEFORE UPDATE ON public.orders FOR EACH ROW EXECUTE FUNCTION public.order_lifecycle();

-- TRIGGER: orders orders_loan_disburse
CREATE TRIGGER orders_loan_disburse AFTER UPDATE ON public.orders FOR EACH ROW EXECUTE FUNCTION public.loan_disburse();

-- TRIGGER: orders orders_receipt
CREATE TRIGGER orders_receipt BEFORE INSERT OR UPDATE OF status ON public.orders FOR EACH ROW EXECUTE FUNCTION public.set_order_receipt_no();

-- TRIGGER: orders orders_scope
CREATE TRIGGER orders_scope BEFORE INSERT OR UPDATE OF branch_id ON public.orders FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: orders orders_ticket
CREATE TRIGGER orders_ticket BEFORE UPDATE ON public.orders FOR EACH ROW EXECUTE FUNCTION public.set_ticket_no();

-- TRIGGER: orders orders_updated_at
CREATE TRIGGER orders_updated_at BEFORE UPDATE ON public.orders FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- TRIGGER: orders orders_zmodule
CREATE TRIGGER orders_zmodule BEFORE INSERT ON public.orders FOR EACH ROW EXECUTE FUNCTION public.check_order_module();

-- TRIGGER: payment_allocations payment_allocations_audit
CREATE TRIGGER payment_allocations_audit AFTER INSERT OR DELETE OR UPDATE ON public.payment_allocations FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: payment_allocations payment_allocations_totals
CREATE TRIGGER payment_allocations_totals AFTER INSERT OR DELETE ON public.payment_allocations FOR EACH ROW EXECUTE FUNCTION public.track_allocation();

-- TRIGGER: payment_reversals payment_reversals_audit
CREATE TRIGGER payment_reversals_audit AFTER INSERT OR DELETE OR UPDATE ON public.payment_reversals FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: payment_reversals payment_reversals_scope
CREATE TRIGGER payment_reversals_scope BEFORE INSERT OR UPDATE OF branch_id ON public.payment_reversals FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: payments payments_audit
CREATE TRIGGER payments_audit AFTER INSERT OR DELETE OR UPDATE ON public.payments FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: payments payments_events
CREATE TRIGGER payments_events AFTER INSERT ON public.payments FOR EACH ROW EXECUTE FUNCTION public.emit_payment_event();

-- TRIGGER: payments payments_immutable
CREATE TRIGGER payments_immutable BEFORE UPDATE ON public.payments FOR EACH ROW EXECUTE FUNCTION public.guard_payment_update();

-- TRIGGER: payments payments_no_delete
CREATE TRIGGER payments_no_delete BEFORE DELETE ON public.payments FOR EACH ROW EXECUTE FUNCTION public.forbid_change();

-- TRIGGER: payments payments_receipt
CREATE TRIGGER payments_receipt BEFORE INSERT ON public.payments FOR EACH ROW EXECUTE FUNCTION public.set_payment_receipt_no();

-- TRIGGER: payments payments_scope
CREATE TRIGGER payments_scope BEFORE INSERT OR UPDATE OF branch_id ON public.payments FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: register_shifts register_shifts_audit
CREATE TRIGGER register_shifts_audit AFTER INSERT OR DELETE OR UPDATE ON public.register_shifts FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: register_shifts register_shifts_scope
CREATE TRIGGER register_shifts_scope BEFORE INSERT OR UPDATE OF branch_id ON public.register_shifts FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: register_shifts register_shifts_updated_at
CREATE TRIGGER register_shifts_updated_at BEFORE UPDATE ON public.register_shifts FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- TRIGGER: register_shifts shifts_staff
CREATE TRIGGER shifts_staff BEFORE INSERT ON public.register_shifts FOR EACH ROW EXECUTE FUNCTION public.validate_shift_staff();

-- ======================================================================
-- Seguridad por fila (RLS)
-- ======================================================================

-- POLICY: payment_allocations alloc_read
CREATE POLICY alloc_read ON public.payment_allocations FOR SELECT TO authenticated USING ((EXISTS ( SELECT 1
   FROM public.payments p
  WHERE (p.id = payment_allocations.payment_id))));

-- ROW SECURITY: cash_movements
ALTER TABLE public.cash_movements ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: cash_registers
ALTER TABLE public.cash_registers ENABLE ROW LEVEL SECURITY;

-- POLICY: cash_movements cashmov_insert
CREATE POLICY cashmov_insert ON public.cash_movements FOR INSERT TO authenticated WITH CHECK (((created_by = ( SELECT auth.uid() AS uid)) AND (settlement_id IS NULL) AND (((shift_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM public.register_shifts s
  WHERE ((s.id = cash_movements.shift_id) AND (s.cashier_id = ( SELECT auth.uid() AS uid)) AND (s.status = 'open'::public.shift_status))))) OR ((route_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM public.collection_routes r
  WHERE ((r.id = cash_movements.route_id) AND (r.collector_id = ( SELECT auth.uid() AS uid)))))))));

-- POLICY: cash_movements cashmov_read
CREATE POLICY cashmov_read ON public.cash_movements FOR SELECT TO authenticated USING ((public.org_reader(org_id) OR public.branch_reader(branch_id) OR (created_by = ( SELECT auth.uid() AS uid))));

-- POLICY: order_items items_read
CREATE POLICY items_read ON public.order_items FOR SELECT TO authenticated USING (((EXISTS ( SELECT 1
   FROM public.orders o
  WHERE (o.id = order_items.order_id))) OR public.can_edit_order(order_id)));

-- POLICY: order_items items_write_del
CREATE POLICY items_write_del ON public.order_items FOR DELETE TO authenticated USING (public.can_edit_order(order_id));

-- POLICY: order_items items_write_ins
CREATE POLICY items_write_ins ON public.order_items FOR INSERT TO authenticated WITH CHECK (public.can_edit_order(order_id));

-- POLICY: order_items items_write_upd
CREATE POLICY items_write_upd ON public.order_items FOR UPDATE TO authenticated USING (public.can_edit_order(order_id)) WITH CHECK (public.can_edit_order(order_id));

-- ROW SECURITY: offline_ops
ALTER TABLE public.offline_ops ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: offline_sales
ALTER TABLE public.offline_sales ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: order_items
ALTER TABLE public.order_items ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: orders
ALTER TABLE public.orders ENABLE ROW LEVEL SECURITY;

-- POLICY: orders orders_insert
CREATE POLICY orders_insert ON public.orders FOR INSERT TO authenticated WITH CHECK (((vendor_id = ( SELECT auth.uid() AS uid)) AND public.can_sell(branch_id) AND (status = 'draft'::public.order_status) AND (approval_status IS NULL)));

-- POLICY: orders orders_read
CREATE POLICY orders_read ON public.orders FOR SELECT TO authenticated USING ((public.org_reader(org_id) OR public.branch_reader(branch_id) OR (vendor_id = ( SELECT auth.uid() AS uid)) OR ((order_type = ANY (ARRAY['dine_in'::public.order_type, 'takeaway'::public.order_type, 'delivery'::public.order_type])) AND public.has_branch_role(branch_id, '{waiter,cashier}'::public.app_role[])) OR ((order_type = 'work_order'::public.order_type) AND public.has_branch_role(branch_id, '{technician}'::public.app_role[]))));

-- POLICY: orders orders_update
CREATE POLICY orders_update ON public.orders FOR UPDATE TO authenticated USING ((public.is_branch_manager(branch_id) OR public.can_edit_order(id) OR ((status = 'confirmed'::public.order_status) AND (delivery_status IS NOT NULL) AND ((vendor_id = ( SELECT auth.uid() AS uid)) OR public.can_sell(branch_id))))) WITH CHECK ((public.is_branch_manager(branch_id) OR public.can_sell(branch_id)));

-- POLICY: payment_attachments payatt_read
CREATE POLICY payatt_read ON public.payment_attachments FOR SELECT USING ((public.org_reader(org_id) OR public.branch_reader(branch_id) OR (created_by = ( SELECT auth.uid() AS uid))));

-- ROW SECURITY: payment_allocations
ALTER TABLE public.payment_allocations ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: payment_attachments
ALTER TABLE public.payment_attachments ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: payment_geo
ALTER TABLE public.payment_geo ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: payment_reminder_runs
ALTER TABLE public.payment_reminder_runs ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: payment_reversals
ALTER TABLE public.payment_reversals ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: payments
ALTER TABLE public.payments ENABLE ROW LEVEL SECURITY;

-- POLICY: payments payments_read
CREATE POLICY payments_read ON public.payments FOR SELECT TO authenticated USING ((public.org_reader(org_id) OR public.branch_reader(branch_id) OR (collected_by = ( SELECT auth.uid() AS uid)) OR (EXISTS ( SELECT 1
   FROM public.register_shifts s
  WHERE ((s.id = payments.shift_id) AND (s.cashier_id = ( SELECT auth.uid() AS uid)))))));

-- ROW SECURITY: register_shifts
ALTER TABLE public.register_shifts ENABLE ROW LEVEL SECURITY;

-- POLICY: cash_registers registers_insert
CREATE POLICY registers_insert ON public.cash_registers FOR INSERT TO authenticated WITH CHECK (public.is_org_owner(org_id));

-- POLICY: cash_registers registers_read
CREATE POLICY registers_read ON public.cash_registers FOR SELECT TO authenticated USING ((public.org_reader(org_id) OR public.has_branch_role(branch_id, '{supervisor,cashier}'::public.app_role[])));

-- POLICY: cash_registers registers_update
CREATE POLICY registers_update ON public.cash_registers FOR UPDATE TO authenticated USING (public.is_org_owner(org_id)) WITH CHECK (public.is_org_owner(org_id));

-- POLICY: payment_reversals reversals_read
CREATE POLICY reversals_read ON public.payment_reversals FOR SELECT TO authenticated USING ((public.org_reader(org_id) OR public.is_branch_manager(branch_id) OR (requested_by = ( SELECT auth.uid() AS uid))));

-- POLICY: register_shifts shifts_insert
CREATE POLICY shifts_insert ON public.register_shifts FOR INSERT TO authenticated WITH CHECK (((cashier_id = ( SELECT auth.uid() AS uid)) AND (public.has_branch_role(branch_id, '{cashier}'::public.app_role[]) OR public.owner_of_branch(branch_id) OR public.can_charge_tables(branch_id)) AND (status = 'open'::public.shift_status) AND (expected_cash IS NULL) AND (declared_cash IS NULL) AND (difference IS NULL)));

-- POLICY: register_shifts shifts_read
CREATE POLICY shifts_read ON public.register_shifts FOR SELECT TO authenticated USING ((public.org_reader(org_id) OR public.is_branch_manager(branch_id) OR (cashier_id = ( SELECT auth.uid() AS uid))));

-- ======================================================================
-- Permisos (GRANT/REVOKE)
-- ======================================================================

-- ACL: TABLE orders
GRANT ALL ON TABLE public.orders TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.orders TO authenticated;

-- ACL: FUNCTION _order_paid(p_order uuid)
REVOKE ALL ON FUNCTION public._order_paid(p_order uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._order_paid(p_order uuid) TO service_role;

-- ACL: FUNCTION _shift_expected_cash(p_shift uuid)
REVOKE ALL ON FUNCTION public._shift_expected_cash(p_shift uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._shift_expected_cash(p_shift uuid) TO service_role;

-- ACL: FUNCTION add_cash_movement(p_type public.cash_movement_type, p_amount numeric, p_description text)
REVOKE ALL ON FUNCTION public.add_cash_movement(p_type public.cash_movement_type, p_amount numeric, p_description text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.add_cash_movement(p_type public.cash_movement_type, p_amount numeric, p_description text) TO authenticated;
GRANT ALL ON FUNCTION public.add_cash_movement(p_type public.cash_movement_type, p_amount numeric, p_description text) TO service_role;

-- ACL: FUNCTION can_access_sale_file(p_name text, p_write boolean)
REVOKE ALL ON FUNCTION public.can_access_sale_file(p_name text, p_write boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_access_sale_file(p_name text, p_write boolean) TO authenticated;
GRANT ALL ON FUNCTION public.can_access_sale_file(p_name text, p_write boolean) TO service_role;

-- ACL: FUNCTION can_edit_order(p_order uuid)
REVOKE ALL ON FUNCTION public.can_edit_order(p_order uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_edit_order(p_order uuid) TO authenticated;
GRANT ALL ON FUNCTION public.can_edit_order(p_order uuid) TO service_role;

-- ACL: FUNCTION can_sell(p_branch uuid)
REVOKE ALL ON FUNCTION public.can_sell(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_sell(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.can_sell(p_branch uuid) TO service_role;

-- ACL: FUNCTION cancel_sale(p_order uuid, p_reason text)
REVOKE ALL ON FUNCTION public.cancel_sale(p_order uuid, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.cancel_sale(p_order uuid, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION public.cancel_sale(p_order uuid, p_reason text) TO service_role;

-- ACL: FUNCTION cash_mov_guard()
REVOKE ALL ON FUNCTION public.cash_mov_guard() FROM PUBLIC;
GRANT ALL ON FUNCTION public.cash_mov_guard() TO service_role;

-- ACL: FUNCTION cash_movement_types()
REVOKE ALL ON FUNCTION public.cash_movement_types() FROM PUBLIC;
GRANT ALL ON FUNCTION public.cash_movement_types() TO authenticated;
GRANT ALL ON FUNCTION public.cash_movement_types() TO service_role;

-- ACL: FUNCTION cash_overview(p_branch uuid)
REVOKE ALL ON FUNCTION public.cash_overview(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.cash_overview(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.cash_overview(p_branch uuid) TO service_role;

-- ACL: FUNCTION cashier_find_debtors(p_search text)
REVOKE ALL ON FUNCTION public.cashier_find_debtors(p_search text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.cashier_find_debtors(p_search text) TO authenticated;
GRANT ALL ON FUNCTION public.cashier_find_debtors(p_search text) TO service_role;

-- ACL: FUNCTION cashier_home()
REVOKE ALL ON FUNCTION public.cashier_home() FROM PUBLIC;
GRANT ALL ON FUNCTION public.cashier_home() TO authenticated;
GRANT ALL ON FUNCTION public.cashier_home() TO service_role;

-- ACL: FUNCTION cashier_order_items_v2(p_order uuid)
REVOKE ALL ON FUNCTION public.cashier_order_items_v2(p_order uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.cashier_order_items_v2(p_order uuid) TO authenticated;
GRANT ALL ON FUNCTION public.cashier_order_items_v2(p_order uuid) TO service_role;

-- ACL: FUNCTION check_order_module()
REVOKE ALL ON FUNCTION public.check_order_module() FROM PUBLIC;
GRANT ALL ON FUNCTION public.check_order_module() TO service_role;

-- ACL: FUNCTION close_shift(p_shift uuid, p_declared_cash numeric)
REVOKE ALL ON FUNCTION public.close_shift(p_shift uuid, p_declared_cash numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.close_shift(p_shift uuid, p_declared_cash numeric) TO authenticated;
GRANT ALL ON FUNCTION public.close_shift(p_shift uuid, p_declared_cash numeric) TO service_role;

-- ACL: FUNCTION create_sale(p_branch uuid, p_items jsonb, p_notes text, p_discount numeric, p_at timestamp with time zone, p_customer uuid, p_type public.order_type)
REVOKE ALL ON FUNCTION public.create_sale(p_branch uuid, p_items jsonb, p_notes text, p_discount numeric, p_at timestamp with time zone, p_customer uuid, p_type public.order_type) FROM PUBLIC;
GRANT ALL ON FUNCTION public.create_sale(p_branch uuid, p_items jsonb, p_notes text, p_discount numeric, p_at timestamp with time zone, p_customer uuid, p_type public.order_type) TO service_role;

-- ACL: FUNCTION create_sale_idem(p_branch uuid, p_items jsonb, p_notes text, p_discount numeric, p_uuid uuid, p_at timestamp with time zone, p_type text, p_table uuid, p_pay_method public.payment_method, p_shift uuid, p_pay_uuid uuid, p_customer uuid)
REVOKE ALL ON FUNCTION public.create_sale_idem(p_branch uuid, p_items jsonb, p_notes text, p_discount numeric, p_uuid uuid, p_at timestamp with time zone, p_type text, p_table uuid, p_pay_method public.payment_method, p_shift uuid, p_pay_uuid uuid, p_customer uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.create_sale_idem(p_branch uuid, p_items jsonb, p_notes text, p_discount numeric, p_uuid uuid, p_at timestamp with time zone, p_type text, p_table uuid, p_pay_method public.payment_method, p_shift uuid, p_pay_uuid uuid, p_customer uuid) TO authenticated;
GRANT ALL ON FUNCTION public.create_sale_idem(p_branch uuid, p_items jsonb, p_notes text, p_discount numeric, p_uuid uuid, p_at timestamp with time zone, p_type text, p_table uuid, p_pay_method public.payment_method, p_shift uuid, p_pay_uuid uuid, p_customer uuid) TO service_role;

-- ACL: FUNCTION decide_reversal(p_reversal uuid, p_approve boolean)
REVOKE ALL ON FUNCTION public.decide_reversal(p_reversal uuid, p_approve boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.decide_reversal(p_reversal uuid, p_approve boolean) TO authenticated;
GRANT ALL ON FUNCTION public.decide_reversal(p_reversal uuid, p_approve boolean) TO service_role;

-- ACL: FUNCTION fill_org_from_payment()
REVOKE ALL ON FUNCTION public.fill_org_from_payment() FROM PUBLIC;
GRANT ALL ON FUNCTION public.fill_org_from_payment() TO service_role;

-- ACL: FUNCTION get_cashier_queue()
REVOKE ALL ON FUNCTION public.get_cashier_queue() FROM PUBLIC;
GRANT ALL ON FUNCTION public.get_cashier_queue() TO authenticated;
GRANT ALL ON FUNCTION public.get_cashier_queue() TO service_role;

-- ACL: FUNCTION guard_payment_update()
REVOKE ALL ON FUNCTION public.guard_payment_update() FROM PUBLIC;
GRANT ALL ON FUNCTION public.guard_payment_update() TO service_role;

-- ACL: TABLE register_shifts
GRANT ALL ON TABLE public.register_shifts TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.register_shifts TO authenticated;

-- ACL: FUNCTION my_sales(p_branch uuid, p_from date, p_to date, p_search text)
REVOKE ALL ON FUNCTION public.my_sales(p_branch uuid, p_from date, p_to date, p_search text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_sales(p_branch uuid, p_from date, p_to date, p_search text) TO authenticated;
GRANT ALL ON FUNCTION public.my_sales(p_branch uuid, p_from date, p_to date, p_search text) TO service_role;

-- ACL: FUNCTION open_shift(p_register uuid, p_opening_cash numeric)
REVOKE ALL ON FUNCTION public.open_shift(p_register uuid, p_opening_cash numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.open_shift(p_register uuid, p_opening_cash numeric) TO authenticated;
GRANT ALL ON FUNCTION public.open_shift(p_register uuid, p_opening_cash numeric) TO service_role;

-- ACL: FUNCTION order_lifecycle()
REVOKE ALL ON FUNCTION public.order_lifecycle() FROM PUBLIC;
GRANT ALL ON FUNCTION public.order_lifecycle() TO service_role;

-- ACL: FUNCTION order_ticket(p_order uuid)
REVOKE ALL ON FUNCTION public.order_ticket(p_order uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.order_ticket(p_order uuid) TO authenticated;
GRANT ALL ON FUNCTION public.order_ticket(p_order uuid) TO service_role;

-- ACL: FUNCTION order_type_module(p_type public.order_type)
REVOKE ALL ON FUNCTION public.order_type_module(p_type public.order_type) FROM PUBLIC;
GRANT ALL ON FUNCTION public.order_type_module(p_type public.order_type) TO authenticated;
GRANT ALL ON FUNCTION public.order_type_module(p_type public.order_type) TO service_role;

-- ACL: FUNCTION pay_qr_info(p_branch uuid, p_shift uuid)
REVOKE ALL ON FUNCTION public.pay_qr_info(p_branch uuid, p_shift uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.pay_qr_info(p_branch uuid, p_shift uuid) TO authenticated;
GRANT ALL ON FUNCTION public.pay_qr_info(p_branch uuid, p_shift uuid) TO service_role;

-- ACL: FUNCTION payment_proof_add(p_offline_uuid uuid, p_path text)
REVOKE ALL ON FUNCTION public.payment_proof_add(p_offline_uuid uuid, p_path text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.payment_proof_add(p_offline_uuid uuid, p_path text) TO authenticated;
GRANT ALL ON FUNCTION public.payment_proof_add(p_offline_uuid uuid, p_path text) TO service_role;

-- ACL: FUNCTION payment_receipt_data(p_payment uuid)
REVOKE ALL ON FUNCTION public.payment_receipt_data(p_payment uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.payment_receipt_data(p_payment uuid) TO authenticated;
GRANT ALL ON FUNCTION public.payment_receipt_data(p_payment uuid) TO service_role;

-- ACL: FUNCTION pos_catalog(p_branch uuid)
REVOKE ALL ON FUNCTION public.pos_catalog(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.pos_catalog(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.pos_catalog(p_branch uuid) TO service_role;

-- ACL: FUNCTION pos_categories(p_branch uuid)
REVOKE ALL ON FUNCTION public.pos_categories(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.pos_categories(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.pos_categories(p_branch uuid) TO service_role;

-- ACL: FUNCTION receipt_data(p_order uuid)
REVOKE ALL ON FUNCTION public.receipt_data(p_order uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.receipt_data(p_order uuid) TO authenticated;
GRANT ALL ON FUNCTION public.receipt_data(p_order uuid) TO service_role;

-- ACL: FUNCTION refund_sale(p_order uuid, p_reason text)
REVOKE ALL ON FUNCTION public.refund_sale(p_order uuid, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.refund_sale(p_order uuid, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION public.refund_sale(p_order uuid, p_reason text) TO service_role;

-- ACL: FUNCTION register_payment(p_customer uuid, p_origin public.payment_origin, p_method public.payment_method, p_amount numeric, p_shift uuid, p_route uuid, p_installment_ids uuid[], p_offline_uuid uuid, p_collected_at timestamp with time zone, p_order uuid, p_kind text)
REVOKE ALL ON FUNCTION public.register_payment(p_customer uuid, p_origin public.payment_origin, p_method public.payment_method, p_amount numeric, p_shift uuid, p_route uuid, p_installment_ids uuid[], p_offline_uuid uuid, p_collected_at timestamp with time zone, p_order uuid, p_kind text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.register_payment(p_customer uuid, p_origin public.payment_origin, p_method public.payment_method, p_amount numeric, p_shift uuid, p_route uuid, p_installment_ids uuid[], p_offline_uuid uuid, p_collected_at timestamp with time zone, p_order uuid, p_kind text) TO authenticated;
GRANT ALL ON FUNCTION public.register_payment(p_customer uuid, p_origin public.payment_origin, p_method public.payment_method, p_amount numeric, p_shift uuid, p_route uuid, p_installment_ids uuid[], p_offline_uuid uuid, p_collected_at timestamp with time zone, p_order uuid, p_kind text) TO service_role;

-- ACL: FUNCTION request_cancel_sale(p_order uuid, p_reason text)
REVOKE ALL ON FUNCTION public.request_cancel_sale(p_order uuid, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.request_cancel_sale(p_order uuid, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION public.request_cancel_sale(p_order uuid, p_reason text) TO service_role;

-- ACL: FUNCTION request_reversal(p_payment uuid, p_reason text)
REVOKE ALL ON FUNCTION public.request_reversal(p_payment uuid, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.request_reversal(p_payment uuid, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION public.request_reversal(p_payment uuid, p_reason text) TO service_role;

-- ACL: FUNCTION sale_detail(p_order uuid)
REVOKE ALL ON FUNCTION public.sale_detail(p_order uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.sale_detail(p_order uuid) TO authenticated;
GRANT ALL ON FUNCTION public.sale_detail(p_order uuid) TO service_role;

-- ACL: FUNCTION sales_list(p_branch uuid, p_from date, p_to date, p_search text)
REVOKE ALL ON FUNCTION public.sales_list(p_branch uuid, p_from date, p_to date, p_search text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.sales_list(p_branch uuid, p_from date, p_to date, p_search text) TO authenticated;
GRANT ALL ON FUNCTION public.sales_list(p_branch uuid, p_from date, p_to date, p_search text) TO service_role;

-- ACL: FUNCTION save_register(p_id uuid, p_branch uuid, p_name text, p_active boolean)
REVOKE ALL ON FUNCTION public.save_register(p_id uuid, p_branch uuid, p_name text, p_active boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.save_register(p_id uuid, p_branch uuid, p_name text, p_active boolean) TO authenticated;
GRANT ALL ON FUNCTION public.save_register(p_id uuid, p_branch uuid, p_name text, p_active boolean) TO service_role;

-- ACL: FUNCTION seller_branches()
REVOKE ALL ON FUNCTION public.seller_branches() FROM PUBLIC;
GRANT ALL ON FUNCTION public.seller_branches() TO authenticated;
GRANT ALL ON FUNCTION public.seller_branches() TO service_role;

-- ACL: FUNCTION set_pay_qr(p_branch uuid, p_path text, p_note text)
REVOKE ALL ON FUNCTION public.set_pay_qr(p_branch uuid, p_path text, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_pay_qr(p_branch uuid, p_path text, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.set_pay_qr(p_branch uuid, p_path text, p_note text) TO service_role;

-- ACL: FUNCTION set_payment_geo(p_offline_uuid uuid, p_lat numeric, p_lng numeric)
REVOKE ALL ON FUNCTION public.set_payment_geo(p_offline_uuid uuid, p_lat numeric, p_lng numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_payment_geo(p_offline_uuid uuid, p_lat numeric, p_lng numeric) TO authenticated;
GRANT ALL ON FUNCTION public.set_payment_geo(p_offline_uuid uuid, p_lat numeric, p_lng numeric) TO service_role;

-- ACL: FUNCTION set_ticket_no()
REVOKE ALL ON FUNCTION public.set_ticket_no() FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_ticket_no() TO service_role;

-- ACL: FUNCTION shift_detail(p_shift uuid)
REVOKE ALL ON FUNCTION public.shift_detail(p_shift uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.shift_detail(p_shift uuid) TO authenticated;
GRANT ALL ON FUNCTION public.shift_detail(p_shift uuid) TO service_role;

-- ACL: FUNCTION shift_proofs(p_shift uuid)
REVOKE ALL ON FUNCTION public.shift_proofs(p_shift uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.shift_proofs(p_shift uuid) TO authenticated;
GRANT ALL ON FUNCTION public.shift_proofs(p_shift uuid) TO service_role;

-- ACL: FUNCTION track_allocation()
REVOKE ALL ON FUNCTION public.track_allocation() FROM PUBLIC;
GRANT ALL ON FUNCTION public.track_allocation() TO service_role;

-- ACL: FUNCTION validate_allocation()
REVOKE ALL ON FUNCTION public.validate_allocation() FROM PUBLIC;
GRANT ALL ON FUNCTION public.validate_allocation() TO service_role;

-- ACL: TABLE cash_movements
GRANT ALL ON TABLE public.cash_movements TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.cash_movements TO authenticated;

-- ACL: TABLE cash_registers
GRANT ALL ON TABLE public.cash_registers TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.cash_registers TO authenticated;

-- ACL: TABLE offline_ops
GRANT ALL ON TABLE public.offline_ops TO authenticated;
GRANT ALL ON TABLE public.offline_ops TO service_role;

-- ACL: TABLE offline_sales
GRANT ALL ON TABLE public.offline_sales TO authenticated;
GRANT ALL ON TABLE public.offline_sales TO service_role;

-- ACL: SEQUENCE order_item_events_id_seq
GRANT ALL ON SEQUENCE public.order_item_events_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.order_item_events_id_seq TO service_role;

-- ACL: TABLE order_items
GRANT ALL ON TABLE public.order_items TO service_role;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.order_items TO authenticated;

-- ACL: TABLE payment_allocations
GRANT ALL ON TABLE public.payment_allocations TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.payment_allocations TO authenticated;

-- ACL: TABLE payment_attachments
GRANT ALL ON TABLE public.payment_attachments TO authenticated;
GRANT ALL ON TABLE public.payment_attachments TO service_role;

-- ACL: TABLE payment_geo
GRANT ALL ON TABLE public.payment_geo TO service_role;

-- ACL: TABLE payment_reminder_runs
GRANT ALL ON TABLE public.payment_reminder_runs TO authenticated;
GRANT ALL ON TABLE public.payment_reminder_runs TO service_role;

-- ACL: TABLE payment_reversals
GRANT ALL ON TABLE public.payment_reversals TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.payment_reversals TO authenticated;

-- ACL: TABLE payments
GRANT ALL ON TABLE public.payments TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.payments TO authenticated;

-- ======================================================================
-- Comentarios
-- ======================================================================

-- COMMENT: COLUMN orders.invoice_no
COMMENT ON COLUMN public.orders.invoice_no IS 'Número de la factura de la venta, cuando la empresa factura.';

-- COMMENT: COLUMN orders.invoice_code
COMMENT ON COLUMN public.orders.invoice_code IS 'Código de autorización de la factura que da el sistema de facturas del país.';

-- COMMENT: COLUMN orders.invoiced_at
COMMENT ON COLUMN public.orders.invoiced_at IS 'Cuándo se emitió la factura.';

-- COMMENT: COLUMN orders.receipt_no
COMMENT ON COLUMN public.orders.receipt_no IS 'Número del recibo de la venta, seguido por empresa.';

-- COMMENT: COLUMN payments.kind
COMMENT ON COLUMN public.payments.kind IS 'Tipo de cobro en la tarjeta de cuotas: installment (cuota completa) o partial (abono). Vacío en cobros de caja y en los anteriores a este cambio.';

-- COMMENT: COLUMN payments.receipt_no
COMMENT ON COLUMN public.payments.receipt_no IS 'Número del recibo del cobro, seguido por empresa. Los reversos no llevan.';
