-- Rubro cobranza en calle y préstamos: rutas, cobradores, supervisores
-- Generado desde la base de datos real por scripts/schema/dividir.py. No editar a mano:
-- los cambios se hacen con una migración nueva en supabase/migrations/.

-- ======================================================================
-- Tipos
-- ======================================================================

-- TYPE: settlement_status
CREATE TYPE public.settlement_status AS ENUM (
    'pending_delivery',
    'received_in_pos',
    'audited'
);

-- TYPE: visit_result
CREATE TYPE public.visit_result AS ENUM (
    'paid',
    'partial',
    'promise',
    'no_one_home',
    'refused',
    'other'
);

-- ======================================================================
-- Tablas
-- ======================================================================

-- TABLE: collection_routes
CREATE TABLE public.collection_routes (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    name text NOT NULL,
    zone_code text,
    supervisor_id uuid,
    collector_id uuid,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    created_by uuid,
    deleted_at timestamp with time zone,
    pay_qr_path text,
    pay_qr_note text,
    permissions jsonb DEFAULT '{}'::jsonb NOT NULL,
    locked_by uuid,
    locked_at timestamp with time zone
);

-- TABLE: collector_ratings
CREATE TABLE public.collector_ratings (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    route_id uuid NOT NULL,
    collector_id uuid NOT NULL,
    rated_by uuid NOT NULL,
    period date NOT NULL,
    overall smallint NOT NULL,
    punctuality smallint NOT NULL,
    temperament smallint NOT NULL,
    efficiency smallint NOT NULL,
    responsibility smallint NOT NULL,
    communication smallint NOT NULL,
    condition smallint NOT NULL,
    vehicle_care smallint NOT NULL,
    notes text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT collector_ratings_communication_check CHECK (((communication >= 1) AND (communication <= 5))),
    CONSTRAINT collector_ratings_condition_check CHECK (((condition >= 1) AND (condition <= 5))),
    CONSTRAINT collector_ratings_efficiency_check CHECK (((efficiency >= 1) AND (efficiency <= 5))),
    CONSTRAINT collector_ratings_overall_check CHECK (((overall >= 1) AND (overall <= 5))),
    CONSTRAINT collector_ratings_punctuality_check CHECK (((punctuality >= 1) AND (punctuality <= 5))),
    CONSTRAINT collector_ratings_responsibility_check CHECK (((responsibility >= 1) AND (responsibility <= 5))),
    CONSTRAINT collector_ratings_temperament_check CHECK (((temperament >= 1) AND (temperament <= 5))),
    CONSTRAINT collector_ratings_vehicle_care_check CHECK (((vehicle_care >= 1) AND (vehicle_care <= 5)))
);

-- TABLE: commission_rules
CREATE TABLE public.commission_rules (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    user_id uuid,
    role public.app_role,
    rate numeric(6,4) NOT NULL,
    CONSTRAINT commission_rules_check CHECK (((user_id IS NULL) <> (role IS NULL))),
    CONSTRAINT commission_rules_rate_check CHECK (((rate >= (0)::numeric) AND (rate <= (1)::numeric)))
);

-- TABLE: customer_sup_ratings
CREATE TABLE public.customer_sup_ratings (
    id bigint NOT NULL,
    org_id uuid NOT NULL,
    customer_id uuid NOT NULL,
    route_id uuid NOT NULL,
    supervision_id uuid NOT NULL,
    supervisor_id uuid NOT NULL,
    rating text NOT NULL,
    at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT customer_sup_ratings_rating_check CHECK ((rating = ANY (ARRAY['excellent'::text, 'good'::text, 'bad'::text, 'clavo'::text, 'volado'::text, 'suspicious'::text])))
);

-- SEQUENCE: customer_sup_ratings_id_seq
ALTER TABLE public.customer_sup_ratings ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.customer_sup_ratings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);

-- TABLE: loans
CREATE TABLE public.loans (
    order_id uuid NOT NULL,
    org_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    customer_id uuid NOT NULL,
    route_id uuid,
    collector_id uuid,
    principal numeric(14,2) NOT NULL,
    interest_pct numeric(6,2) NOT NULL,
    installments integer NOT NULL,
    every_days integer NOT NULL,
    first_due date NOT NULL,
    pending_reasons text[] DEFAULT '{}'::text[] NOT NULL,
    movement_id uuid,
    disbursed_at timestamp with time zone,
    cancelled_at timestamp with time zone,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT loans_interest_pct_check CHECK (((interest_pct >= (0)::numeric) AND (interest_pct <= (500)::numeric))),
    CONSTRAINT loans_principal_check CHECK ((principal > (0)::numeric))
);

-- TABLE: route_assignments
CREATE TABLE public.route_assignments (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    route_id uuid NOT NULL,
    installment_id uuid NOT NULL,
    assign_date date NOT NULL,
    visit_order integer,
    assigned_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: route_day_cuts
CREATE TABLE public.route_day_cuts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    route_id uuid NOT NULL,
    day date NOT NULL,
    collected_cash numeric(14,2) DEFAULT 0 NOT NULL,
    collected_digital numeric(14,2) DEFAULT 0 NOT NULL,
    lent numeric(14,2) DEFAULT 0 NOT NULL,
    expenses numeric(14,2) DEFAULT 0 NOT NULL,
    payments_n integer DEFAULT 0 NOT NULL,
    cut_by uuid DEFAULT auth.uid(),
    cut_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: route_fund_moves
CREATE TABLE public.route_fund_moves (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    route_id uuid NOT NULL,
    type text NOT NULL,
    amount numeric(14,2) NOT NULL,
    note text,
    settlement_id uuid,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    category text,
    liquidation_id uuid,
    CONSTRAINT route_fund_moves_amount_check CHECK ((amount > (0)::numeric)),
    CONSTRAINT route_fund_moves_type_check CHECK ((type = ANY (ARRAY['investment'::text, 'withdrawal'::text, 'delivery'::text, 'op_expense'::text, 'payment_out'::text, 'shortage'::text, 'surplus'::text])))
);

-- TABLE: route_liquidations
CREATE TABLE public.route_liquidations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    route_id uuid NOT NULL,
    collector_id uuid,
    settlement_id uuid,
    period_from timestamp with time zone,
    opening numeric(14,2) DEFAULT 0 NOT NULL,
    investments numeric(14,2) DEFAULT 0 NOT NULL,
    withdrawals_before numeric(14,2) DEFAULT 0 NOT NULL,
    collected_cash numeric(14,2) DEFAULT 0 NOT NULL,
    collected_digital numeric(14,2) DEFAULT 0 NOT NULL,
    lent numeric(14,2) DEFAULT 0 NOT NULL,
    collector_expenses numeric(14,2) DEFAULT 0 NOT NULL,
    expected numeric(14,2) DEFAULT 0 NOT NULL,
    counted numeric(14,2) DEFAULT 0 NOT NULL,
    difference numeric(14,2) DEFAULT 0 NOT NULL,
    op_expenses numeric(14,2) DEFAULT 0 NOT NULL,
    payments_out numeric(14,2) DEFAULT 0 NOT NULL,
    withdrawals numeric(14,2) DEFAULT 0 NOT NULL,
    closing numeric(14,2) DEFAULT 0 NOT NULL,
    lines jsonb DEFAULT '[]'::jsonb NOT NULL,
    notes text,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: route_notices
CREATE TABLE public.route_notices (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    route_id uuid NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    kind text NOT NULL,
    body text NOT NULL,
    created_by uuid,
    read_at timestamp with time zone
);

-- TABLE: route_settlements
CREATE TABLE public.route_settlements (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    route_id uuid NOT NULL,
    collector_id uuid NOT NULL,
    supervisor_id uuid,
    currency character(3) NOT NULL,
    total_cash_collected numeric(14,2) DEFAULT 0 NOT NULL,
    total_digital_collected numeric(14,2) DEFAULT 0 NOT NULL,
    total_expenses numeric(14,2) DEFAULT 0 NOT NULL,
    expected_cash_delivery numeric(14,2) DEFAULT 0 NOT NULL,
    declared_cash_delivered numeric(14,2),
    difference numeric(14,2),
    received_by_shift_id uuid,
    received_at timestamp with time zone,
    audited_by uuid,
    audited_at timestamp with time zone,
    audit_notes text,
    status public.settlement_status DEFAULT 'pending_delivery'::public.settlement_status NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: route_supervision_log
CREATE TABLE public.route_supervision_log (
    id bigint NOT NULL,
    supervision_id uuid NOT NULL,
    org_id uuid NOT NULL,
    route_id uuid NOT NULL,
    supervisor_id uuid NOT NULL,
    at timestamp with time zone DEFAULT now() NOT NULL,
    action text NOT NULL,
    detail jsonb DEFAULT '{}'::jsonb NOT NULL
);

-- SEQUENCE: route_supervision_log_id_seq
ALTER TABLE public.route_supervision_log ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.route_supervision_log_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);

-- TABLE: route_supervisions
CREATE TABLE public.route_supervisions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    route_id uuid NOT NULL,
    supervisor_id uuid NOT NULL,
    started_at timestamp with time zone DEFAULT now() NOT NULL,
    ended_at timestamp with time zone
);

-- TABLE: street_plan
CREATE TABLE public.street_plan (
    id boolean DEFAULT true NOT NULL,
    base_bs numeric(10,2) DEFAULT 130 NOT NULL,
    collector_bs numeric(10,2) DEFAULT 130 NOT NULL,
    collectors_per_supervisor integer DEFAULT 3 NOT NULL,
    manager_after_collectors integer DEFAULT 5 NOT NULL,
    manager_free boolean DEFAULT true NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    base_usd numeric(10,2) DEFAULT 12 NOT NULL,
    collector_usd numeric(10,2) DEFAULT 12 NOT NULL,
    CONSTRAINT street_plan_base_bs_check CHECK ((base_bs >= (0)::numeric)),
    CONSTRAINT street_plan_base_usd_check CHECK ((base_usd >= (0)::numeric)),
    CONSTRAINT street_plan_collector_bs_check CHECK ((collector_bs >= (0)::numeric)),
    CONSTRAINT street_plan_collector_usd_check CHECK ((collector_usd >= (0)::numeric)),
    CONSTRAINT street_plan_collectors_per_supervisor_check CHECK (((collectors_per_supervisor >= 1) AND (collectors_per_supervisor <= 100))),
    CONSTRAINT street_plan_id_check CHECK (id),
    CONSTRAINT street_plan_manager_after_collectors_check CHECK (((manager_after_collectors >= 0) AND (manager_after_collectors <= 1000)))
);

-- TABLE: street_requests
CREATE TABLE public.street_requests (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    extra integer NOT NULL,
    status text DEFAULT 'pending'::text NOT NULL,
    note text,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    decided_by uuid,
    decided_at timestamp with time zone,
    CONSTRAINT street_requests_extra_check CHECK (((extra >= 1) AND (extra <= 500))),
    CONSTRAINT street_requests_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text])))
);

-- VIEW: v_commissions
CREATE VIEW public.v_commissions WITH (security_invoker='true') AS
 SELECT o.org_id,
    o.branch_id,
    o.vendor_id,
    pr.full_name AS seller,
    (date_trunc('month'::text, o.confirmed_at))::date AS month,
    sum(o.subtotal) AS sales,
    COALESCE(( SELECT cr.rate
           FROM public.commission_rules cr
          WHERE ((cr.org_id = o.org_id) AND (cr.user_id = o.vendor_id))), ( SELECT max(cr.rate) AS max
           FROM (public.commission_rules cr
             JOIN public.memberships m ON (((m.role = cr.role) AND (m.user_id = o.vendor_id) AND (m.org_id = o.org_id))))
          WHERE ((cr.org_id = o.org_id) AND (cr.user_id IS NULL))), (0)::numeric) AS rate,
    round((sum(o.subtotal) * COALESCE(( SELECT cr.rate
           FROM public.commission_rules cr
          WHERE ((cr.org_id = o.org_id) AND (cr.user_id = o.vendor_id))), ( SELECT max(cr.rate) AS max
           FROM (public.commission_rules cr
             JOIN public.memberships m ON (((m.role = cr.role) AND (m.user_id = o.vendor_id) AND (m.org_id = o.org_id))))
          WHERE ((cr.org_id = o.org_id) AND (cr.user_id IS NULL))), (0)::numeric)), 2) AS commission
   FROM (public.orders o
     JOIN public.profiles pr ON ((pr.id = o.vendor_id)))
  WHERE ((o.status = 'confirmed'::public.order_status) AND (o.approval_status <> 'rejected'::public.approval_status))
  GROUP BY o.org_id, o.branch_id, o.vendor_id, pr.full_name, (date_trunc('month'::text, o.confirmed_at));

-- VIEW: v_my_route_today
CREATE VIEW public.v_my_route_today WITH (security_invoker='true') AS
 SELECT ra.id AS assignment_id,
    ra.route_id,
    ra.visit_order,
    ra.assign_date,
    c.id AS customer_id,
    c.name AS customer_name,
    c.phone,
    c.address,
    c.gps_lat,
    c.gps_lng,
    i.id AS installment_id,
    i.number,
    i.due_date,
    i.amount,
    (i.amount - public.installment_paid(i.id)) AS balance
   FROM ((public.route_assignments ra
     JOIN public.installments i ON ((i.id = ra.installment_id)))
     JOIN public.customers c ON ((c.id = i.customer_id)))
  WHERE (ra.assign_date = public.branch_today(ra.branch_id));

-- TABLE: visits
CREATE TABLE public.visits (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    route_id uuid NOT NULL,
    customer_id uuid NOT NULL,
    assignment_id uuid,
    collector_id uuid NOT NULL,
    result public.visit_result NOT NULL,
    promise_date date,
    promise_amount numeric(14,2),
    notes text,
    gps_lat numeric(9,6),
    gps_lng numeric(9,6),
    offline_uuid uuid,
    visited_at timestamp with time zone DEFAULT now() NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT visits_check CHECK (((result <> 'promise'::public.visit_result) OR (promise_date IS NOT NULL))),
    CONSTRAINT visits_promise_amount_check CHECK ((promise_amount > (0)::numeric))
);

-- ======================================================================
-- Restricciones e índices
-- ======================================================================

-- CONSTRAINT: collection_routes collection_routes_org_id_branch_id_id_key
ALTER TABLE ONLY public.collection_routes
    ADD CONSTRAINT collection_routes_org_id_branch_id_id_key UNIQUE (org_id, branch_id, id);

-- CONSTRAINT: collection_routes collection_routes_pkey
ALTER TABLE ONLY public.collection_routes
    ADD CONSTRAINT collection_routes_pkey PRIMARY KEY (id);

-- CONSTRAINT: collector_ratings collector_ratings_collector_id_period_key
ALTER TABLE ONLY public.collector_ratings
    ADD CONSTRAINT collector_ratings_collector_id_period_key UNIQUE (collector_id, period);

-- CONSTRAINT: collector_ratings collector_ratings_pkey
ALTER TABLE ONLY public.collector_ratings
    ADD CONSTRAINT collector_ratings_pkey PRIMARY KEY (id);

-- CONSTRAINT: commission_rules commission_rules_pkey
ALTER TABLE ONLY public.commission_rules
    ADD CONSTRAINT commission_rules_pkey PRIMARY KEY (id);

-- CONSTRAINT: customer_sup_ratings customer_sup_ratings_pkey
ALTER TABLE ONLY public.customer_sup_ratings
    ADD CONSTRAINT customer_sup_ratings_pkey PRIMARY KEY (id);

-- CONSTRAINT: loans loans_pkey
ALTER TABLE ONLY public.loans
    ADD CONSTRAINT loans_pkey PRIMARY KEY (order_id);

-- CONSTRAINT: route_assignments route_assignments_installment_id_assign_date_key
ALTER TABLE ONLY public.route_assignments
    ADD CONSTRAINT route_assignments_installment_id_assign_date_key UNIQUE (installment_id, assign_date);

-- CONSTRAINT: route_assignments route_assignments_pkey
ALTER TABLE ONLY public.route_assignments
    ADD CONSTRAINT route_assignments_pkey PRIMARY KEY (id);

-- CONSTRAINT: route_day_cuts route_day_cuts_pkey
ALTER TABLE ONLY public.route_day_cuts
    ADD CONSTRAINT route_day_cuts_pkey PRIMARY KEY (id);

-- CONSTRAINT: route_day_cuts route_day_cuts_route_id_day_key
ALTER TABLE ONLY public.route_day_cuts
    ADD CONSTRAINT route_day_cuts_route_id_day_key UNIQUE (route_id, day);

-- CONSTRAINT: route_fund_moves route_fund_moves_pkey
ALTER TABLE ONLY public.route_fund_moves
    ADD CONSTRAINT route_fund_moves_pkey PRIMARY KEY (id);

-- CONSTRAINT: route_liquidations route_liquidations_pkey
ALTER TABLE ONLY public.route_liquidations
    ADD CONSTRAINT route_liquidations_pkey PRIMARY KEY (id);

-- CONSTRAINT: route_notices route_notices_pkey
ALTER TABLE ONLY public.route_notices
    ADD CONSTRAINT route_notices_pkey PRIMARY KEY (id);

-- CONSTRAINT: route_settlements route_settlements_org_id_branch_id_id_key
ALTER TABLE ONLY public.route_settlements
    ADD CONSTRAINT route_settlements_org_id_branch_id_id_key UNIQUE (org_id, branch_id, id);

-- CONSTRAINT: route_settlements route_settlements_pkey
ALTER TABLE ONLY public.route_settlements
    ADD CONSTRAINT route_settlements_pkey PRIMARY KEY (id);

-- CONSTRAINT: route_supervision_log route_supervision_log_pkey
ALTER TABLE ONLY public.route_supervision_log
    ADD CONSTRAINT route_supervision_log_pkey PRIMARY KEY (id);

-- CONSTRAINT: route_supervisions route_supervisions_pkey
ALTER TABLE ONLY public.route_supervisions
    ADD CONSTRAINT route_supervisions_pkey PRIMARY KEY (id);

-- CONSTRAINT: street_plan street_plan_pkey
ALTER TABLE ONLY public.street_plan
    ADD CONSTRAINT street_plan_pkey PRIMARY KEY (id);

-- CONSTRAINT: street_requests street_requests_pkey
ALTER TABLE ONLY public.street_requests
    ADD CONSTRAINT street_requests_pkey PRIMARY KEY (id);

-- CONSTRAINT: visits visits_offline_uuid_key
ALTER TABLE ONLY public.visits
    ADD CONSTRAINT visits_offline_uuid_key UNIQUE (offline_uuid);

-- CONSTRAINT: visits visits_pkey
ALTER TABLE ONLY public.visits
    ADD CONSTRAINT visits_pkey PRIMARY KEY (id);

-- INDEX: customer_sup_ratings_cust_idx
CREATE INDEX customer_sup_ratings_cust_idx ON public.customer_sup_ratings USING btree (customer_id, at DESC);

-- INDEX: customer_sup_ratings_sup_idx
CREATE INDEX customer_sup_ratings_sup_idx ON public.customer_sup_ratings USING btree (supervision_id);

-- INDEX: fk_collection_routes_org_id_company_id_branch_id
CREATE INDEX fk_collection_routes_org_id_company_id_branch_id ON public.collection_routes USING btree (org_id, company_id, branch_id);

-- INDEX: fk_collection_routes_supervisor_id
CREATE INDEX fk_collection_routes_supervisor_id ON public.collection_routes USING btree (supervisor_id);

-- INDEX: fk_commission_rules_org_id
CREATE INDEX fk_commission_rules_org_id ON public.commission_rules USING btree (org_id);

-- INDEX: fk_commission_rules_user_id
CREATE INDEX fk_commission_rules_user_id ON public.commission_rules USING btree (user_id);

-- INDEX: fk_route_assignments_assigned_by
CREATE INDEX fk_route_assignments_assigned_by ON public.route_assignments USING btree (assigned_by);

-- INDEX: fk_route_assignments_org_id_branch_id_installment_id
CREATE INDEX fk_route_assignments_org_id_branch_id_installment_id ON public.route_assignments USING btree (org_id, branch_id, installment_id);

-- INDEX: fk_route_assignments_org_id_branch_id_route_id
CREATE INDEX fk_route_assignments_org_id_branch_id_route_id ON public.route_assignments USING btree (org_id, branch_id, route_id);

-- INDEX: fk_route_settlements_audited_by
CREATE INDEX fk_route_settlements_audited_by ON public.route_settlements USING btree (audited_by);

-- INDEX: fk_route_settlements_collector_id
CREATE INDEX fk_route_settlements_collector_id ON public.route_settlements USING btree (collector_id);

-- INDEX: fk_route_settlements_org_id_branch_id_received_by_shift_id
CREATE INDEX fk_route_settlements_org_id_branch_id_received_by_shift_id ON public.route_settlements USING btree (org_id, branch_id, received_by_shift_id);

-- INDEX: fk_route_settlements_org_id_branch_id_route_id
CREATE INDEX fk_route_settlements_org_id_branch_id_route_id ON public.route_settlements USING btree (org_id, branch_id, route_id);

-- INDEX: fk_route_settlements_org_id_company_id_branch_id
CREATE INDEX fk_route_settlements_org_id_company_id_branch_id ON public.route_settlements USING btree (org_id, company_id, branch_id);

-- INDEX: fk_route_settlements_supervisor_id
CREATE INDEX fk_route_settlements_supervisor_id ON public.route_settlements USING btree (supervisor_id);

-- INDEX: fk_visits_assignment_id
CREATE INDEX fk_visits_assignment_id ON public.visits USING btree (assignment_id);

-- INDEX: fk_visits_org_id_branch_id_route_id
CREATE INDEX fk_visits_org_id_branch_id_route_id ON public.visits USING btree (org_id, branch_id, route_id);

-- INDEX: loans_customer_idx
CREATE INDEX loans_customer_idx ON public.loans USING btree (customer_id);

-- INDEX: loans_route_idx
CREATE INDEX loans_route_idx ON public.loans USING btree (route_id, created_at);

-- INDEX: route_fund_moves_route_idx
CREATE INDEX route_fund_moves_route_idx ON public.route_fund_moves USING btree (route_id, created_at);

-- INDEX: route_liquidations_route_idx
CREATE INDEX route_liquidations_route_idx ON public.route_liquidations USING btree (route_id, created_at DESC);

-- INDEX: route_notices_route_idx
CREATE INDEX route_notices_route_idx ON public.route_notices USING btree (route_id, created_at DESC);

-- INDEX: route_supervision_log_sup_idx
CREATE INDEX route_supervision_log_sup_idx ON public.route_supervision_log USING btree (supervision_id);

-- INDEX: route_supervisions_route_idx
CREATE INDEX route_supervisions_route_idx ON public.route_supervisions USING btree (route_id, ended_at);

-- INDEX: routes_branch_idx
CREATE INDEX routes_branch_idx ON public.collection_routes USING btree (branch_id);

-- INDEX: routes_collector_idx
CREATE INDEX routes_collector_idx ON public.collection_routes USING btree (collector_id) WHERE (collector_id IS NOT NULL);

-- INDEX: settlements_route_idx
CREATE INDEX settlements_route_idx ON public.route_settlements USING btree (route_id, created_at DESC);

-- INDEX: street_requests_one_pending
CREATE UNIQUE INDEX street_requests_one_pending ON public.street_requests USING btree (org_id) WHERE (status = 'pending'::text);

-- INDEX: visits_collector_idx
CREATE INDEX visits_collector_idx ON public.visits USING btree (collector_id);

-- INDEX: visits_cust_idx
CREATE INDEX visits_cust_idx ON public.visits USING btree (org_id, branch_id, customer_id);

-- INDEX: visits_customer_idx
CREATE INDEX visits_customer_idx ON public.visits USING btree (customer_id, visited_at DESC);

-- INDEX: visits_route_idx
CREATE INDEX visits_route_idx ON public.visits USING btree (route_id, visited_at DESC);

-- FK CONSTRAINT: collection_routes collection_routes_collector_id_fkey
ALTER TABLE ONLY public.collection_routes
    ADD CONSTRAINT collection_routes_collector_id_fkey FOREIGN KEY (collector_id) REFERENCES public.profiles(id);

-- FK CONSTRAINT: collection_routes collection_routes_org_id_company_id_branch_id_fkey
ALTER TABLE ONLY public.collection_routes
    ADD CONSTRAINT collection_routes_org_id_company_id_branch_id_fkey FOREIGN KEY (org_id, company_id, branch_id) REFERENCES public.branches(org_id, company_id, id);

-- FK CONSTRAINT: collection_routes collection_routes_supervisor_id_fkey
ALTER TABLE ONLY public.collection_routes
    ADD CONSTRAINT collection_routes_supervisor_id_fkey FOREIGN KEY (supervisor_id) REFERENCES public.profiles(id);

-- FK CONSTRAINT: collector_ratings collector_ratings_org_id_fkey
ALTER TABLE ONLY public.collector_ratings
    ADD CONSTRAINT collector_ratings_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id);

-- FK CONSTRAINT: commission_rules commission_rules_org_id_fkey
ALTER TABLE ONLY public.commission_rules
    ADD CONSTRAINT commission_rules_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id);

-- FK CONSTRAINT: commission_rules commission_rules_user_id_fkey
ALTER TABLE ONLY public.commission_rules
    ADD CONSTRAINT commission_rules_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id);

-- FK CONSTRAINT: customer_sup_ratings customer_sup_ratings_customer_id_fkey
ALTER TABLE ONLY public.customer_sup_ratings
    ADD CONSTRAINT customer_sup_ratings_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES public.customers(id);

-- FK CONSTRAINT: loans loans_order_id_fkey
ALTER TABLE ONLY public.loans
    ADD CONSTRAINT loans_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE CASCADE;

-- FK CONSTRAINT: loans loans_route_id_fkey
ALTER TABLE ONLY public.loans
    ADD CONSTRAINT loans_route_id_fkey FOREIGN KEY (route_id) REFERENCES public.collection_routes(id);

-- FK CONSTRAINT: route_assignments route_assignments_assigned_by_fkey
ALTER TABLE ONLY public.route_assignments
    ADD CONSTRAINT route_assignments_assigned_by_fkey FOREIGN KEY (assigned_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: route_assignments route_assignments_org_id_branch_id_installment_id_fkey
ALTER TABLE ONLY public.route_assignments
    ADD CONSTRAINT route_assignments_org_id_branch_id_installment_id_fkey FOREIGN KEY (org_id, branch_id, installment_id) REFERENCES public.installments(org_id, branch_id, id);

-- FK CONSTRAINT: route_assignments route_assignments_org_id_branch_id_route_id_fkey
ALTER TABLE ONLY public.route_assignments
    ADD CONSTRAINT route_assignments_org_id_branch_id_route_id_fkey FOREIGN KEY (org_id, branch_id, route_id) REFERENCES public.collection_routes(org_id, branch_id, id);

-- FK CONSTRAINT: route_day_cuts route_day_cuts_route_id_fkey
ALTER TABLE ONLY public.route_day_cuts
    ADD CONSTRAINT route_day_cuts_route_id_fkey FOREIGN KEY (route_id) REFERENCES public.collection_routes(id);

-- FK CONSTRAINT: route_fund_moves route_fund_moves_route_id_fkey
ALTER TABLE ONLY public.route_fund_moves
    ADD CONSTRAINT route_fund_moves_route_id_fkey FOREIGN KEY (route_id) REFERENCES public.collection_routes(id);

-- FK CONSTRAINT: route_liquidations route_liquidations_route_id_fkey
ALTER TABLE ONLY public.route_liquidations
    ADD CONSTRAINT route_liquidations_route_id_fkey FOREIGN KEY (route_id) REFERENCES public.collection_routes(id);

-- FK CONSTRAINT: route_notices route_notices_route_id_fkey
ALTER TABLE ONLY public.route_notices
    ADD CONSTRAINT route_notices_route_id_fkey FOREIGN KEY (route_id) REFERENCES public.collection_routes(id) ON DELETE CASCADE;

-- FK CONSTRAINT: route_settlements route_settlements_audited_by_fkey
ALTER TABLE ONLY public.route_settlements
    ADD CONSTRAINT route_settlements_audited_by_fkey FOREIGN KEY (audited_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: route_settlements route_settlements_collector_id_fkey
ALTER TABLE ONLY public.route_settlements
    ADD CONSTRAINT route_settlements_collector_id_fkey FOREIGN KEY (collector_id) REFERENCES public.profiles(id);

-- FK CONSTRAINT: route_settlements route_settlements_org_id_branch_id_received_by_shift_id_fkey
ALTER TABLE ONLY public.route_settlements
    ADD CONSTRAINT route_settlements_org_id_branch_id_received_by_shift_id_fkey FOREIGN KEY (org_id, branch_id, received_by_shift_id) REFERENCES public.register_shifts(org_id, branch_id, id);

-- FK CONSTRAINT: route_settlements route_settlements_org_id_branch_id_route_id_fkey
ALTER TABLE ONLY public.route_settlements
    ADD CONSTRAINT route_settlements_org_id_branch_id_route_id_fkey FOREIGN KEY (org_id, branch_id, route_id) REFERENCES public.collection_routes(org_id, branch_id, id);

-- FK CONSTRAINT: route_settlements route_settlements_org_id_company_id_branch_id_fkey
ALTER TABLE ONLY public.route_settlements
    ADD CONSTRAINT route_settlements_org_id_company_id_branch_id_fkey FOREIGN KEY (org_id, company_id, branch_id) REFERENCES public.branches(org_id, company_id, id);

-- FK CONSTRAINT: route_settlements route_settlements_supervisor_id_fkey
ALTER TABLE ONLY public.route_settlements
    ADD CONSTRAINT route_settlements_supervisor_id_fkey FOREIGN KEY (supervisor_id) REFERENCES public.profiles(id);

-- FK CONSTRAINT: route_supervision_log route_supervision_log_supervision_id_fkey
ALTER TABLE ONLY public.route_supervision_log
    ADD CONSTRAINT route_supervision_log_supervision_id_fkey FOREIGN KEY (supervision_id) REFERENCES public.route_supervisions(id) ON DELETE CASCADE;

-- FK CONSTRAINT: route_supervisions route_supervisions_route_id_fkey
ALTER TABLE ONLY public.route_supervisions
    ADD CONSTRAINT route_supervisions_route_id_fkey FOREIGN KEY (route_id) REFERENCES public.collection_routes(id);

-- FK CONSTRAINT: street_requests street_requests_org_id_fkey
ALTER TABLE ONLY public.street_requests
    ADD CONSTRAINT street_requests_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id);

-- FK CONSTRAINT: visits visits_assignment_id_fkey
ALTER TABLE ONLY public.visits
    ADD CONSTRAINT visits_assignment_id_fkey FOREIGN KEY (assignment_id) REFERENCES public.route_assignments(id) ON DELETE SET NULL;

-- FK CONSTRAINT: visits visits_collector_id_fkey
ALTER TABLE ONLY public.visits
    ADD CONSTRAINT visits_collector_id_fkey FOREIGN KEY (collector_id) REFERENCES public.profiles(id);

-- FK CONSTRAINT: visits visits_org_id_branch_id_customer_id_fkey
ALTER TABLE ONLY public.visits
    ADD CONSTRAINT visits_org_id_branch_id_customer_id_fkey FOREIGN KEY (org_id, branch_id, customer_id) REFERENCES public.customers(org_id, branch_id, id);

-- FK CONSTRAINT: visits visits_org_id_branch_id_route_id_fkey
ALTER TABLE ONLY public.visits
    ADD CONSTRAINT visits_org_id_branch_id_route_id_fkey FOREIGN KEY (org_id, branch_id, route_id) REFERENCES public.collection_routes(org_id, branch_id, id);

-- ======================================================================
-- Funciones
-- ======================================================================

-- FUNCTION: _route_actor(uuid)
CREATE FUNCTION public._route_actor(p_route uuid) RETURNS public.collection_routes
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes;
begin
  select * into r from collection_routes where id = p_route and deleted_at is null and is_active;
  if not found or not (r.collector_id = auth.uid() or r.supervisor_id = auth.uid() or is_branch_manager(r.branch_id) or is_org_owner(r.org_id)) then
    raise exception 'PERM_DENIED';
  end if;
  return r;
end $$;

-- FUNCTION: _sup_active(uuid)
CREATE FUNCTION public._sup_active(p_route uuid) RETURNS public.collection_routes
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes; v uuid;
begin
  r := _sup_route(p_route);
  -- Si no hay supervisión abierta (p. ej. otro día), se abre sola; _sup_open bloquea solo si ya envió el informe de hoy
  if r.supervisor_id = auth.uid() then v := _sup_open(p_route); end if;
  return r;
end $$;

-- FUNCTION: _sup_note(uuid, text)
CREATE FUNCTION public._sup_note(p_route uuid, p_text text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes; v uuid;
begin
  r := _sup_route(p_route);
  select s.id into v from route_supervisions s where s.route_id = r.id and s.supervisor_id = auth.uid() and s.ended_at is null limit 1;
  if v is not null then
    insert into route_supervision_log (supervision_id, org_id, route_id, supervisor_id, action, detail)
    values (v, r.org_id, r.id, auth.uid(), 'other', jsonb_build_object('text', p_text));
  end if;
end $$;

-- FUNCTION: _sup_open(uuid)
CREATE FUNCTION public._sup_open(p_route uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes; v uuid;
begin
  r := _sup_route(p_route);
  select id into v from route_supervisions where route_id = p_route and supervisor_id = auth.uid() and ended_at is null order by started_at desc limit 1;
  if v is null then
    insert into route_supervisions (org_id, route_id, supervisor_id) values (r.org_id, r.id, auth.uid()) returning id into v;
    insert into route_supervision_log (supervision_id, org_id, route_id, supervisor_id, action) values (v, r.org_id, r.id, auth.uid(), 'start');
  end if;
  return v;
end $$;

-- FUNCTION: _sup_route(uuid)
CREATE FUNCTION public._sup_route(p_route uuid) RETURNS public.collection_routes
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes%rowtype;
begin
  select * into r from collection_routes where id = p_route and deleted_at is null and is_active;
  if not found or not (r.supervisor_id = auth.uid() or is_org_owner(r.org_id) or is_org_manager(r.org_id)) then raise exception 'PERM_DENIED'; end if;
  return r;
end $$;

-- FUNCTION: admin_save_street_plan(numeric, numeric, numeric, numeric, integer, integer, boolean)
CREATE FUNCTION public.admin_save_street_plan(p_base_bs numeric, p_collector_bs numeric, p_base_usd numeric, p_collector_usd numeric, p_collectors_per_supervisor integer, p_manager_after_collectors integer, p_manager_free boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  if p_base_bs < 0 or p_collector_bs < 0 or p_base_usd < 0 or p_collector_usd < 0
     or p_collectors_per_supervisor not between 1 and 100 or p_manager_after_collectors not between 0 and 1000 then raise exception 'STREET_INVALID'; end if;
  update street_plan set base_bs = round(p_base_bs,2), collector_bs = round(p_collector_bs,2),
    base_usd = round(p_base_usd,2), collector_usd = round(p_collector_usd,2),
    collectors_per_supervisor = p_collectors_per_supervisor, manager_after_collectors = p_manager_after_collectors,
    manager_free = coalesce(p_manager_free,true), updated_at = now() where id;
end $$;

-- FUNCTION: admin_street_requests()
CREATE FUNCTION public.admin_street_requests() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not staff_can('street') then raise exception 'PERM_DENIED'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'org_id', r.org_id, 'org', o.name, 'extra', r.extra,
      'contracted', o.street_collectors, 'created_at', r.created_at) order by r.created_at)
    from street_requests r join organizations o on o.id = r.org_id where r.status = 'pending'), '[]'::jsonb);
end $$;

-- FUNCTION: assert_route_open(uuid)
CREATE FUNCTION public.assert_route_open(p_route uuid) RETURNS void
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if p_route is not null and exists (select 1 from collection_routes where id = p_route and locked_by is not null and collector_id = auth.uid()) then
    raise exception 'ROUTE_LOCKED';
  end if;
end $$;

-- FUNCTION: audit_settlement(uuid, text)
CREATE FUNCTION public.audit_settlement(p_settlement uuid, p_notes text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare st route_settlements%rowtype;
begin
  select * into st from route_settlements where id = p_settlement for update;
  if not found or st.status <> 'received_in_pos' then raise exception 'La rendición aún no fue recibida en caja'; end if;
  if not is_branch_manager(st.branch_id) then raise exception 'Solo supervisor u owner auditan'; end if;
  update route_settlements set status = 'audited', audited_by = auth.uid(), audited_at = now(), audit_notes = p_notes
   where id = st.id;
end $$;

-- FUNCTION: auto_route_day_cuts()
CREATE FUNCTION public.auto_route_day_cuts() RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r record; d jsonb; v_day date; n integer := 0;
begin
  for r in select cr.id, cr.org_id, cr.branch_id from collection_routes cr
            where cr.deleted_at is null and cr.is_active loop
    v_day := branch_today(r.branch_id) - 1;
    if exists (select 1 from route_day_cuts c where c.route_id = r.id and c.day = v_day) then continue; end if;
    select x into d from jsonb_array_elements(route_days(r.id, 62)) x where (x->>'day')::date = v_day;
    if d is null then continue; end if;
    insert into route_day_cuts (org_id, branch_id, route_id, day, collected_cash, collected_digital, lent, expenses, payments_n, cut_by)
    values (r.org_id, r.branch_id, r.id, v_day, coalesce((d->>'cash')::numeric, 0), coalesce((d->>'digital')::numeric, 0),
            coalesce((d->>'lent')::numeric, 0), coalesce((d->>'expenses')::numeric, 0), coalesce((d->>'payments')::int, 0), null)
    on conflict (route_id, day) do nothing;
    n := n + 1;
  end loop;
  return n;
end $$;

-- FUNCTION: cancel_street_loan(uuid, text)
CREATE FUNCTION public.cancel_street_loan(p_order uuid, p_reason text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare l loans%rowtype; o orders%rowtype;
begin
  select * into l from loans where order_id = p_order for update;
  if not found or l.cancelled_at is not null then raise exception 'Préstamo inexistente'; end if;
  select * into o from orders where id = p_order;
  if not has_perm('loans.cancel', l.branch_id) then raise exception 'LOAN_NO_PERMISSION'; end if;
  if exists (select 1 from installments i where i.order_id = p_order and installment_paid(i.id) <> 0) then
    raise exception 'El pedido tiene cobros: primero hay que reversarlos';
  end if;
  if exists (select 1 from cash_movements m where m.id = l.movement_id and liquidated(m.route_id, m.created_at)) then
    raise exception 'AFTER_CLOSE';
  end if;
  perform set_config('veltrix.loan_cancel', 'on', true);
  update orders set status = 'cancelled', rejection_reason = coalesce(nullif(trim(coalesce(p_reason, '')), ''), rejection_reason)
   where id = p_order;
  perform set_config('veltrix.loan_cancel', '', true);
  if l.movement_id is not null then
    insert into cash_movements (branch_id, type, amount, currency, route_id, description, created_by)
    values (l.branch_id, 'loan_return', l.principal, o.currency, l.route_id,
            'Préstamo anulado · ' || coalesce((select name from customers where id = l.customer_id), ''), l.collector_id);
  end if;
  update loans set cancelled_at = now() where order_id = p_order;
end $$;

-- FUNCTION: close_route(uuid, numeric)
CREATE FUNCTION public.close_route(p_route uuid, p_deliver numeric DEFAULT NULL::numeric) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes%rowtype; v_id uuid; v_cash numeric; v_dig numeric; v_exp numeric; v_cur char(3);
        v_bal numeric; v_float numeric; v_del numeric;
begin
  perform assert_route_open(p_route);
  if exists (select 1 from collection_routes cr join organizations o on o.id = cr.org_id where cr.id = p_route and o.street_collectors is not null) then
    raise exception 'ROUTE_CLOSE_NOT_APPLICABLE';
  end if;
  select * into r from collection_routes where id = p_route for no key update;
  if not found or r.collector_id <> auth.uid() then raise exception 'Esta ruta no está asignada a usted'; end if;
  if (select count(distinct currency) from payments
       where route_id = p_route and settlement_id is null and collected_by = auth.uid()) > 1 then
    raise exception 'Hay cobros en más de una moneda en esta ruta';
  end if;
  select base_currency into v_cur from companies where id = r.company_id;

  v_bal := route_fund_balance(p_route);
  v_float := coalesce((loan_policy(r.org_id)->>'route_float')::numeric, 0);
  v_del := round(coalesce(p_deliver, greatest(0, v_bal - v_float)), 2);
  if v_del < 0 or v_del > greatest(v_bal, 0) + 0.004 then raise exception 'ROUTE_DELIVER_INVALID'; end if;

  insert into route_settlements (branch_id, route_id, collector_id, supervisor_id, currency)
  values (r.branch_id, r.id, auth.uid(), r.supervisor_id, v_cur) returning id into v_id;

  update payments set settlement_id = v_id
   where route_id = p_route and settlement_id is null and collected_by = auth.uid();
  update cash_movements set settlement_id = v_id
   where route_id = p_route and settlement_id is null and created_by = auth.uid();

  select coalesce(sum(amount) filter (where method = 'cash'), 0), coalesce(sum(amount) filter (where method <> 'cash'), 0)
    into v_cash, v_dig from payments where settlement_id = v_id;
  select coalesce(sum(case when type = 'loan_return' then -amount else amount end), 0) into v_exp
    from cash_movements where settlement_id = v_id;

  if v_cash = 0 and v_dig = 0 and v_exp = 0 and v_del = 0 then raise exception 'No hay nada que rendir'; end if;

  update route_settlements
     set total_cash_collected = v_cash, total_digital_collected = v_dig,
         total_expenses = v_exp, expected_cash_delivery = v_del
   where id = v_id;
  if v_del > 0 then
    insert into route_fund_moves (org_id, branch_id, route_id, type, amount, note, settlement_id)
    values (r.org_id, r.branch_id, r.id, 'delivery', v_del, 'Entrega al cerrar el día', v_id);
  end if;
  return v_id;
end $$;

-- FUNCTION: collector_credit_sale(uuid, uuid, jsonb, integer, integer, date, text)
CREATE FUNCTION public.collector_credit_sale(p_route uuid, p_customer uuid, p_items jsonb, p_count integer, p_every_days integer, p_first_due date, p_notes text DEFAULT NULL::text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes%rowtype; c customers%rowtype; v_cur char(3); v_order uuid; it jsonb; pr products%rowtype; v_qty numeric; v_status approval_status;
begin
  perform assert_route_open(p_route);
  select * into r from collection_routes where id = p_route and deleted_at is null and is_active;
  if not found or not (r.collector_id = auth.uid() or is_branch_manager(r.branch_id) or is_org_owner(r.org_id)) then
    raise exception 'Esta ruta no está asignada a usted';
  end if;
  if module_enabled(r.org_id, 'finance') then raise exception 'SALE_NOT_MERCH'; end if;
  if not has_perm('sales.credit', r.branch_id) then raise exception 'SALE_NO_PERMISSION'; end if;
  if not org_writable(r.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  select * into c from customers where id = p_customer and branch_id = r.branch_id and deleted_at is null and not is_walk_in;
  if not found then raise exception 'Elija un cliente registrado'; end if;
  if c.route_id is distinct from r.id then
    if c.route_id is null then update customers set route_id = r.id where id = c.id; else raise exception 'LOAN_OTHER_ROUTE'; end if;
  end if;
  if p_count is null or p_count < 1 or p_count > 120 then raise exception 'Número de cuotas inválido'; end if;
  if p_every_days is null or p_every_days < 1 or p_every_days > 92 then raise exception 'Frecuencia inválida'; end if;
  if p_first_due is null or p_first_due < branch_today(r.branch_id) then raise exception 'Fecha de primera cuota inválida'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'El pedido no tiene ítems'; end if;
  select base_currency into v_cur from companies where id = r.company_id;
  perform ensure_default_warehouse(r.branch_id);
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, notes, route_id)
  values (r.branch_id, c.id, auth.uid(), 'credit', v_cur, 'counter', nullif(trim(coalesce(p_notes, '')), ''), r.id) returning id into v_order;
  for it in select * from jsonb_array_elements(p_items) loop
    v_qty := (it->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 or v_qty > 100000 then raise exception 'Cantidad inválida'; end if;
    select * into pr from products where id = (it->>'product_id')::uuid and company_id = r.company_id and is_active and is_sellable and deleted_at is null;
    if not found then raise exception 'Producto no disponible'; end if;
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate)
    values (r.org_id, v_order, pr.id, pr.name, v_qty, pr.unit_price, pr.tax_rate);
  end loop;
  perform generate_installments(v_order, p_count, p_every_days, p_first_due, false);
  update orders set status = 'confirmed' where id = v_order;
  select approval_status into v_status from orders where id = v_order;
  return jsonb_build_object('order_id', v_order, 'approval', v_status,
    'total', (select coalesce(sum(amount),0) from installments where order_id = v_order),
    'each', (select amount from installments where order_id = v_order and number = 1));
end $$;

-- FUNCTION: collector_credit_sale_v2(uuid, uuid, jsonb, integer, integer, date, text, uuid)
CREATE FUNCTION public.collector_credit_sale_v2(p_route uuid, p_customer uuid, p_items jsonb, p_count integer, p_every_days integer, p_first_due date, p_notes text, p_offline_uuid uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare prev jsonb; res jsonb;
begin
  if auth.uid() is null then raise exception 'Sin sesión'; end if;
  if p_offline_uuid is null then raise exception 'Identificador requerido'; end if;
  perform pg_advisory_xact_lock(hashtext(p_offline_uuid::text));
  select result into prev from offline_ops where op_id = p_offline_uuid and user_id = auth.uid();
  if found then return prev; end if;
  res := collector_credit_sale(p_route, p_customer, p_items, p_count, p_every_days, p_first_due, p_notes);
  insert into offline_ops (op_id, user_id, kind, result) values (p_offline_uuid, auth.uid(), 'credit_sale', res);
  return res;
end $$;

-- FUNCTION: collector_customer_row(uuid, uuid)
CREATE FUNCTION public.collector_customer_row(p_route uuid, p_customer uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes; tz text; c customers; res jsonb;
begin
  r := _route_actor(p_route);
  select timezone into tz from branches where id = r.branch_id;
  select * into c from customers where id = p_customer and route_id = r.id and deleted_at is null;
  if not found then return null; end if;
  select jsonb_build_object(
    'id', c.id, 'name', c.name, 'phone', c.phone, 'address', c.address, 'tax_id', c.tax_id, 'business', c.business,
    'g_name', c.guarantor_name, 'g_phone', c.guarantor_phone, 'g_lat', c.guarantor_lat, 'g_lng', c.guarantor_lng,
    'lat', c.gps_lat, 'lng', c.gps_lng,
    'credits', customer_credit_cards(c.id), 'rating', customer_rating(c.id),
    'last_visit', (select jsonb_build_object('at', v.visited_at, 'result', v.result, 'notes', v.notes, 'promise_date', v.promise_date, 'promise_amount', v.promise_amount)
                     from visits v where v.customer_id = c.id order by v.visited_at desc limit 1),
    'paid_today', exists (select 1 from payments p2 where p2.customer_id = c.id and p2.route_id = r.id and p2.amount > 0 and p2.reverses_payment_id is null
                          and (p2.collected_at at time zone tz)::date = branch_today(r.branch_id)),
    'balance', customer_open_balance(c.id), 'overdue', customer_overdue(c.id),
    'due_today', (select coalesce(sum(i.amount - installment_paid(i.id)), 0) from installments i join orders o on o.id = i.order_id
                   where o.customer_id = c.id and o.status = 'confirmed' and o.approval_status in ('auto_approved','approved') and i.due_date = branch_today(c.branch_id)),
    'next_due', (select min(i.due_date) from installments i join orders o on o.id = i.order_id
                  where o.customer_id = c.id and o.status = 'confirmed' and o.approval_status in ('auto_approved','approved') and i.amount - installment_paid(i.id) > 0),
    'visited_today', exists (select 1 from visits v where v.customer_id = c.id and v.route_id = r.id and (v.visited_at at time zone tz)::date = branch_today(r.branch_id))
                  or exists (select 1 from payments p where p.customer_id = c.id and p.route_id = r.id and (p.collected_at at time zone tz)::date = branch_today(r.branch_id)),
    'sup_rating', (select s.rating from customer_sup_ratings s where s.customer_id = c.id order by s.at desc limit 1)
  ) into res;
  return res;
end $$;

-- FUNCTION: collector_day()
CREATE FUNCTION public.collector_day() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select jsonb_build_object(
    'generated_at', now(),
    'routes', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', r.id, 'name', r.name, 'branch', b.name,
        'currency', (select base_currency from companies where id = r.company_id),
        'today', branch_today(r.branch_id),
        'unsettled_cash', (select coalesce(sum(amount), 0) from payments
                            where route_id = r.id and collected_by = auth.uid() and settlement_id is null and method = 'cash'),
        'unsettled_digital', (select coalesce(sum(amount), 0) from payments
                               where route_id = r.id and collected_by = auth.uid() and settlement_id is null and method <> 'cash'),
        'unsettled_expenses', (select coalesce(sum(amount), 0) from cash_movements
                                where route_id = r.id and created_by = auth.uid() and settlement_id is null and type = 'expense'),
        'unsettled_loans', (select coalesce(sum(case when type = 'loan_return' then -amount else amount end), 0) from cash_movements
                               where route_id = r.id and created_by = auth.uid() and settlement_id is null
                                 and type in ('loan_disbursement', 'loan_return')),
        'policy', loan_policy(r.org_id),
        'fund_balance', route_fund_balance(r.id),
        'period', route_period(r.id), 'days', route_days(r.id, 14),
        'liquidations', route_liquidations_list(r.id, 3),
        'fund_float', (loan_policy(r.org_id)->>'route_float')::numeric,
        'can_loan', coalesce((r.permissions->>'loans.create')::boolean, has_perm('loans.create', r.branch_id)),
        'can_liquidate', coalesce((r.permissions->>'routes.liquidate')::boolean, has_perm('routes.liquidate', r.branch_id)),
        'can_invest', coalesce((r.permissions->>'routes.invest')::boolean, has_perm('routes.invest', r.branch_id)),
        'can_customers', coalesce((r.permissions->>'loans.customers')::boolean, has_perm('loans.customers', r.branch_id)),
        'can_no_photo', coalesce((r.permissions->>'loans.no_photo')::boolean, has_perm('loans.no_photo', r.branch_id)),
        'can_no_id_photo', coalesce((r.permissions->>'loans.no_id_photo')::boolean, has_perm('loans.no_id_photo', r.branch_id)),
        'can_backdate', coalesce((r.permissions->>'loans.backdate')::boolean, false),
        'can_gallery', coalesce((r.permissions->>'customers.photo_gallery')::boolean, has_perm('customers.photo_gallery', r.branch_id)),
        'can_change_loc', coalesce((r.permissions->>'customers.change_location')::boolean, has_perm('customers.change_location', r.branch_id)),
        'can_interest', coalesce((r.permissions->>'loans.interest')::boolean, has_perm('loans.interest', r.branch_id)),
        'can_expenses', coalesce((r.permissions->>'collector.expenses')::boolean, has_perm('collector.expenses', r.branch_id)),
        'can_portfolio', coalesce((r.permissions->>'collector.portfolio')::boolean, has_perm('collector.portfolio', r.branch_id)),
        'can_delete_credits', coalesce((r.permissions->>'collector.delete_credits')::boolean, has_perm('collector.delete_credits', r.branch_id)),
        'can_delete_customers', coalesce((r.permissions->>'collector.delete_customers')::boolean, has_perm('collector.delete_customers', r.branch_id)),
        'can_delete_installments', coalesce((r.permissions->>'collector.delete_installments')::boolean, has_perm('collector.delete_installments', r.branch_id)),
        'commission_pct', coalesce((r.permissions->>'commission_pct')::numeric, 3),
        'max_loan', coalesce((r.permissions->>'max_loan')::numeric, 0),
        'locked', (r.locked_by is not null), 'can_settings', coalesce((r.permissions->>'collector.settings')::boolean, has_perm('collector.settings', r.branch_id)),
        'pay_qr', coalesce(r.pay_qr_path, (select b2.pay_qr_path from branches b2 where b2.id = r.branch_id)), 'branch_id', r.branch_id, 'own_qr', (r.pay_qr_path is not null),
        'pay_qr_note', case when r.pay_qr_path is not null then r.pay_qr_note else (select b2.pay_qr_note from branches b2 where b2.id = r.branch_id) end,
        'org_id', r.org_id,
        'notices_unread', (select count(*) from route_notices n where n.route_id = r.id and n.read_at is null and n.kind <> 'report'),
        'customers', coalesce((
          select jsonb_agg(x order by (x->>'overdue')::numeric desc, x->>'name') from (
            select jsonb_build_object(
              'id', c.id, 'name', c.name, 'phone', c.phone, 'address', c.address, 'tax_id', c.tax_id, 'business', c.business,
              'g_name', c.guarantor_name, 'g_phone', c.guarantor_phone, 'g_lat', c.guarantor_lat, 'g_lng', c.guarantor_lng,
              'lat', c.gps_lat, 'lng', c.gps_lng,
              'credits', customer_credit_cards(c.id), 'rating', customer_rating(c.id),
              'last_visit', (select jsonb_build_object('at', v.visited_at, 'result', v.result, 'notes', v.notes,
                                 'promise_date', v.promise_date, 'promise_amount', v.promise_amount)
                                 from visits v where v.customer_id = c.id order by v.visited_at desc limit 1),
              'paid_today', exists (select 1 from payments p2 where p2.customer_id = c.id and p2.route_id = r.id and p2.amount > 0 and p2.reverses_payment_id is null
                                    and (p2.collected_at at time zone b.timezone)::date = branch_today(r.branch_id)),
              'balance', customer_open_balance(c.id),
              'overdue', customer_overdue(c.id),
              'due_today', (select coalesce(sum(i.amount - installment_paid(i.id)), 0)
                              from installments i join orders o on o.id = i.order_id
                             where o.customer_id = c.id and o.status = 'confirmed'
                               and o.approval_status in ('auto_approved','approved')
                               and i.due_date = branch_today(c.branch_id)),
              'next_due', (select min(i.due_date) from installments i join orders o on o.id = i.order_id
                            where o.customer_id = c.id and o.status = 'confirmed'
                              and o.approval_status in ('auto_approved','approved')
                              and i.amount - installment_paid(i.id) > 0),
              'visited_today', exists (select 1 from visits v where v.customer_id = c.id and v.route_id = r.id
                                         and (v.visited_at at time zone b.timezone)::date = branch_today(r.branch_id))
                            or exists (select 1 from payments p where p.customer_id = c.id and p.route_id = r.id
                                         and (p.collected_at at time zone b.timezone)::date = branch_today(r.branch_id))
            ) as x
              from customers c
             where c.route_id = r.id and c.deleted_at is null) t), '[]'::jsonb),
        'settlements', coalesce((
          select jsonb_agg(jsonb_build_object('id', s.id, 'at', s.created_at, 'status', s.status,
                   'cash', s.total_cash_collected, 'expenses', s.total_expenses, 'deliver', s.expected_cash_delivery)
                 order by s.created_at desc)
            from (select * from route_settlements where route_id = r.id and collector_id = auth.uid()
                  order by created_at desc limit 5) s), '[]'::jsonb)
      ) order by r.name)
        from collection_routes r join branches b on b.id = r.branch_id
       where r.collector_id = auth.uid() and r.is_active and r.deleted_at is null), '[]'::jsonb));
$$;

-- FUNCTION: collector_delete_credit(uuid)
CREATE FUNCTION public.collector_delete_credit(p_order uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare l loans%rowtype; o orders%rowtype; r collection_routes%rowtype; v_n integer; v_prev text;
begin
  select * into l from loans where order_id = p_order for update;
  if not found or l.cancelled_at is not null then raise exception 'Préstamo inexistente'; end if;
  select * into r from collection_routes where id = l.route_id and deleted_at is null;
  if not found then raise exception 'LOAN_NO_PERMISSION'; end if;
  if coalesce(current_setting('veltrix.cascade_delete', true), '') <> '1' then
    if r.collector_id = auth.uid() then
      if not coalesce((r.permissions->>'collector.delete_credits')::boolean, has_perm('collector.delete_credits', r.branch_id)) then raise exception 'LOAN_NO_PERMISSION'; end if;
    elsif is_org_owner(r.org_id) then null;
    elsif is_branch_manager(r.branch_id) or is_org_manager(r.org_id) then
      if not has_perm('collector.delete_credits', r.branch_id) then raise exception 'LOAN_NO_PERMISSION'; end if;
    else raise exception 'LOAN_NO_PERMISSION'; end if;
  end if;
  perform assert_route_open(r.id);
  select * into o from orders where id = p_order;
  v_prev := coalesce(current_setting('veltrix.cascade_delete', true), '');
  perform set_config('veltrix.cascade_delete', '1', true);
  loop
    select min(i.number) into v_n from installments i where i.order_id = p_order and installment_paid(i.id) > 0;
    exit when v_n is null;
    perform collector_delete_installment(p_order, v_n);
  end loop;
  perform set_config('veltrix.cascade_delete', v_prev, true);
  if exists (select 1 from cash_movements m where m.id = l.movement_id and liquidated(m.route_id, m.created_at))
     or exists (select 1 from payment_allocations al join installments i on i.id = al.installment_id join payments pp on pp.id = al.payment_id
                 where i.order_id = p_order and liquidated(pp.route_id, pp.collected_at)) then
    raise exception 'AFTER_CLOSE';
  end if;
  perform set_config('veltrix.loan_cancel', 'on', true);
  update orders set status = 'cancelled' where id = p_order;
  perform set_config('veltrix.loan_cancel', '', true);
  if l.movement_id is not null then
    insert into cash_movements (branch_id, type, amount, currency, route_id, description, created_by)
    values (l.branch_id, 'loan_return', l.principal, o.currency, l.route_id,
            'Crédito borrado · ' || coalesce((select name from customers where id = l.customer_id), ''), l.collector_id);
  end if;
  update loans set cancelled_at = now() where order_id = p_order;
end $$;

-- FUNCTION: collector_delete_customer(uuid)
CREATE FUNCTION public.collector_delete_customer(p_customer uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c customers%rowtype; r collection_routes%rowtype; v_o uuid;
begin
  select * into c from customers where id = p_customer and deleted_at is null;
  if not found then raise exception 'Sin permiso'; end if;
  select * into r from collection_routes where id = c.route_id and deleted_at is null;
  if not found or not (r.collector_id = auth.uid() or is_org_owner(r.org_id) or is_branch_manager(r.branch_id) or is_org_manager(r.org_id)) then raise exception 'LOAN_NO_PERMISSION'; end if;
  if r.collector_id = auth.uid() then
    if not coalesce((r.permissions->>'collector.delete_customers')::boolean, has_perm('collector.delete_customers', r.branch_id)) then raise exception 'LOAN_NO_PERMISSION'; end if;
  elsif not (is_org_owner(r.org_id) or has_perm('collector.delete_customers', r.branch_id)) then raise exception 'LOAN_NO_PERMISSION'; end if;
  perform assert_route_open(r.id);
  perform set_config('veltrix.cascade_delete', '1', true);
  for v_o in select l.order_id from loans l where l.customer_id = c.id and l.cancelled_at is null loop
    perform collector_delete_credit(v_o);
  end loop;
  perform set_config('veltrix.cascade_delete', '', true);
  if exists (select 1 from payments pp where pp.customer_id = c.id and liquidated(pp.route_id, pp.collected_at))
     or exists (select 1 from loans l join cash_movements m on m.id = l.movement_id where l.customer_id = c.id and liquidated(m.route_id, m.created_at)) then
    raise exception 'AFTER_CLOSE';
  end if;
  update customers set deleted_at = now() where id = c.id;
end $$;

-- FUNCTION: collector_delete_installment(uuid, integer)
CREATE FUNCTION public.collector_delete_installment(p_order uuid, p_n integer) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o record; r collection_routes; i installments; p payments; v_new uuid; a record; allowed boolean; v uuid;
begin
  select ord.id, ord.customer_id into o from orders ord where ord.id = p_order;
  if not found then raise exception 'Sin permiso'; end if;
  select cr.* into r from collection_routes cr join customers c on c.route_id = cr.id where c.id = o.customer_id and cr.deleted_at is null and cr.is_active;
  if not found then raise exception 'Sin permiso'; end if;
  perform assert_route_open(r.id);
  if coalesce(current_setting('veltrix.cascade_delete', true), '') = '1' then
    allowed := true;
  elsif r.collector_id = auth.uid() then
    allowed := coalesce((r.permissions->>'collector.delete_installments')::boolean, has_perm('collector.delete_installments', r.branch_id));
  elsif r.supervisor_id = auth.uid() or is_branch_manager(r.branch_id) or is_org_owner(r.org_id) or is_org_manager(r.org_id) then
    allowed := has_perm('collector.delete_installments', r.branch_id);
  else allowed := false; end if;
  if not allowed then raise exception 'LOAN_NO_PERMISSION'; end if;
  if not org_writable(r.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  select * into i from installments where order_id = p_order and number = p_n;
  if not found then raise exception 'Sin permiso'; end if;
  select pp.* into p from payment_allocations al join payments pp on pp.id = al.payment_id
   where al.installment_id = i.id and al.amount > 0 and pp.reverses_payment_id is null
     and not exists (select 1 from payments x where x.reverses_payment_id = pp.id)
   order by pp.collected_at desc limit 1 for update of pp;
  if not found then raise exception 'INSTALLMENT_NOT_PAID'; end if;
  if liquidated(p.route_id, p.collected_at) then raise exception 'AFTER_CLOSE'; end if;
  insert into payments (branch_id, customer_id, origin_type, shift_id, route_id, settlement_id, collected_by, method, amount, currency,
                        custody_status, reverses_payment_id, needs_review, review_note, collected_at)
  values (p.branch_id, p.customer_id, p.origin_type, p.shift_id, p.route_id, p.settlement_id, coalesce(p.collected_by, auth.uid()), p.method, -p.amount, p.currency,
          p.custody_status, p.id, false, null, now())
  returning id into v_new;
  for a in select installment_id, amount from payment_allocations where payment_id = p.id loop
    insert into payment_allocations (payment_id, installment_id, amount) values (v_new, a.installment_id, -a.amount);
  end loop;
  insert into payment_reversals (org_id, company_id, branch_id, payment_id, requested_by, reason, status, decided_by, decided_at, reversal_payment_id)
  values (p.org_id, p.company_id, p.branch_id, p.id, auth.uid(), 'Cuota ' || p_n || ' borrada', 'approved', auth.uid(), now(), v_new);
  if r.supervisor_id = auth.uid() then
    select s.id into v from route_supervisions s where s.route_id = r.id and s.supervisor_id = auth.uid() and s.ended_at is null limit 1;
    if v is not null then
      insert into route_supervision_log (supervision_id, org_id, route_id, supervisor_id, action, detail)
      values (v, r.org_id, r.id, auth.uid(), 'other', jsonb_build_object('text', 'Borró la cuota ' || p_n || ' (revirtió un cobro de ' || p.amount || ')'));
    end if;
  end if;
end $$;

-- FUNCTION: collector_delete_installments(uuid, integer[])
CREATE FUNCTION public.collector_delete_installments(p_order uuid, p_numbers integer[]) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare n integer;
begin
  if p_numbers is null or cardinality(p_numbers) = 0 then raise exception 'Sin permiso'; end if;
  for n in select distinct x from unnest(p_numbers) as x order by x desc loop
    perform collector_delete_installment(p_order, n);
  end loop;
end $$;

-- FUNCTION: collector_expense(uuid, numeric, text, uuid)
CREATE FUNCTION public.collector_expense(p_route uuid, p_amount numeric, p_description text, p_offline_uuid uuid DEFAULT NULL::uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes%rowtype; v_id uuid; v_cur char(3);
begin
  perform assert_route_open(p_route);
  if p_offline_uuid is not null then
    select id into v_id from cash_movements where offline_uuid = p_offline_uuid;
    if v_id is not null then return v_id; end if;
  end if;
  select * into r from collection_routes where id = p_route and collector_id = auth.uid() and deleted_at is null;
  if not found then raise exception 'Esta ruta no está asignada a usted'; end if;
  if not has_perm('collector.expenses', r.branch_id) then raise exception 'Tu usuario no tiene permiso para registrar gastos de ruta'; end if;
  if not org_writable(r.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Monto inválido'; end if;
  if coalesce(trim(p_description), '') = '' then raise exception 'Indique el motivo'; end if;
  select base_currency into v_cur from companies where id = r.company_id;
  insert into cash_movements (branch_id, type, amount, currency, route_id, description, created_by, offline_uuid)
  values (r.branch_id, 'expense', round(p_amount, 2), v_cur, r.id, trim(p_description), auth.uid(), p_offline_uuid)
  returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: collector_info()
CREATE FUNCTION public.collector_info() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_object_agg(r.id::text, route_freq_split(r.id, auth.uid())), '{}'::jsonb)
    from collection_routes r
   where r.collector_id = auth.uid() and r.is_active and r.deleted_at is null;
$$;

-- FUNCTION: collector_notices(uuid)
CREATE FUNCTION public.collector_notices(p_route uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object('id', n.id, 'at', n.created_at, 'kind', n.kind, 'body', n.body, 'unread', n.read_at is null) order by n.created_at desc), '[]'::jsonb)
    from (select x.* from route_notices x join collection_routes r on r.id = x.route_id
           where x.route_id = p_route and x.kind <> 'report' and r.collector_id = auth.uid() order by x.created_at desc limit 50) n;
$$;

-- FUNCTION: collector_notices_read(uuid)
CREATE FUNCTION public.collector_notices_read(p_route uuid) RETURNS void
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  update route_notices n set read_at = now()
   where n.route_id = p_route and n.read_at is null
     and exists (select 1 from collection_routes r where r.id = n.route_id and r.collector_id = auth.uid());
$$;

-- FUNCTION: collector_products(uuid)
CREATE FUNCTION public.collector_products(p_route uuid) RETURNS TABLE(id uuid, name text, unit_price numeric)
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes%rowtype;
begin
  select * into r from collection_routes where id = p_route and deleted_at is null and is_active;
  if not found or not (r.collector_id = auth.uid() or is_branch_manager(r.branch_id) or is_org_owner(r.org_id)) then
    raise exception 'Esta ruta no está asignada a usted';
  end if;
  if not has_perm('sales.credit', r.branch_id) then raise exception 'SALE_NO_PERMISSION'; end if;
  return query select p.id, p.name::text, p.unit_price from products p
    where p.company_id = r.company_id and p.is_active and p.is_sellable and p.deleted_at is null order by p.name limit 500;
end $$;

-- FUNCTION: collector_products_v2(uuid)
CREATE FUNCTION public.collector_products_v2(p_route uuid) RETURNS TABLE(id uuid, name text, unit_price numeric, sku text)
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes%rowtype;
begin
  select * into r from collection_routes where collection_routes.id = p_route and deleted_at is null and is_active;
  if not found or not (r.collector_id = auth.uid() or is_branch_manager(r.branch_id) or is_org_owner(r.org_id)) then
    raise exception 'Esta ruta no está asignada a usted';
  end if;
  if not has_perm('sales.credit', r.branch_id) then raise exception 'SALE_NO_PERMISSION'; end if;
  return query select p.id, p.name::text, p.unit_price,
                      case when has_perm('products.see_code', r.branch_id) then p.sku end
    from products p
    where p.company_id = r.company_id and p.is_active and p.is_sellable and p.deleted_at is null order by p.name limit 500;
end $$;

-- FUNCTION: collector_route_totals(uuid)
CREATE FUNCTION public.collector_route_totals(p_route uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes;
begin
  r := _route_actor(p_route);
  return jsonb_build_object(
    'unsettled_cash', (select coalesce(sum(amount), 0) from payments where route_id = r.id and collected_by = r.collector_id and settlement_id is null and method = 'cash'),
    'unsettled_digital', (select coalesce(sum(amount), 0) from payments where route_id = r.id and collected_by = r.collector_id and settlement_id is null and method <> 'cash'),
    'unsettled_expenses', (select coalesce(sum(amount), 0) from cash_movements where route_id = r.id and created_by = r.collector_id and settlement_id is null and type = 'expense'),
    'unsettled_loans', (select coalesce(sum(case when type = 'loan_return' then -amount else amount end), 0) from cash_movements
                          where route_id = r.id and created_by = r.collector_id and settlement_id is null and type in ('loan_disbursement', 'loan_return')),
    'fund_balance', route_fund_balance(r.id), 'period', route_period(r.id), 'days', route_days(r.id, 14),
    'liquidations', route_liquidations_list(r.id, 3),
    'portfolio', coalesce((select sum(i.amount - installment_paid(i.id)) from installments i join orders o on o.id = i.order_id join customers c on c.id = o.customer_id
                            where c.route_id = r.id and o.status = 'confirmed' and o.approval_status in ('approved', 'auto_approved')), 0),
    'locked', r.locked_by is not null);
end $$;

-- FUNCTION: collector_sale_mode(uuid)
CREATE FUNCTION public.collector_sale_mode(p_route uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes%rowtype; merch boolean;
begin
  select * into r from collection_routes where id = p_route and deleted_at is null and is_active;
  if not found or not (r.collector_id = auth.uid() or is_branch_manager(r.branch_id) or is_org_owner(r.org_id)) then
    return jsonb_build_object('mode', 'loan', 'can', false);
  end if;
  merch := not module_enabled(r.org_id, 'finance');
  return jsonb_build_object('mode', case when merch then 'merch' else 'loan' end,
    'can', case when merch then has_perm('sales.credit', r.branch_id) else has_perm('loans.create', r.branch_id) end);
end $$;

-- FUNCTION: collector_save_customer(uuid, text, text, text, text, text, numeric, numeric, text, text, text, numeric, numeric, uuid, text)
CREATE FUNCTION public.collector_save_customer(p_route uuid, p_name text, p_phone text DEFAULT NULL::text, p_address text DEFAULT NULL::text, p_tax_id text DEFAULT NULL::text, p_notes text DEFAULT NULL::text, p_lat numeric DEFAULT NULL::numeric, p_lng numeric DEFAULT NULL::numeric, p_g_name text DEFAULT NULL::text, p_g_phone text DEFAULT NULL::text, p_g_address text DEFAULT NULL::text, p_g_lat numeric DEFAULT NULL::numeric, p_g_lng numeric DEFAULT NULL::numeric, p_offline_uuid uuid DEFAULT NULL::uuid, p_business text DEFAULT NULL::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes%rowtype; pol jsonb; v_id uuid;
begin
  perform assert_route_open(p_route);
  select * into r from collection_routes where id = p_route and deleted_at is null and is_active;
  if not found or not (r.collector_id = auth.uid() or r.supervisor_id = auth.uid() or is_branch_manager(r.branch_id) or is_org_owner(r.org_id)) then
    raise exception 'Esta ruta no está asignada a usted';
  end if;
  if not has_perm('loans.customers', r.branch_id) then raise exception 'LOAN_NO_PERMISSION'; end if;
  if not org_writable(r.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  -- Reintento de un cliente creado sin señal: el identificador evita duplicarlo
  if p_offline_uuid is not null then
    select id into v_id from customers where id = p_offline_uuid and route_id = r.id;
    if found then return v_id; end if;
    if exists (select 1 from customers where id = p_offline_uuid) then raise exception 'Identificador en uso'; end if;
  end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'Indique el nombre'; end if;
  if coalesce(trim(p_tax_id), '') = '' or coalesce(trim(p_phone), '') = '' or coalesce(trim(p_address), '') = ''
     or p_lat is null or p_lng is null then raise exception 'CUSTOMER_REQUIRED'; end if;
  pol := loan_policy(r.org_id);
  if (pol->>'max_customers_collector')::numeric > 0
     and (select count(*) from customers where route_id = r.id and deleted_at is null) >= (pol->>'max_customers_collector')::numeric then
    raise exception 'LOAN_MAX_CUSTOMERS';
  end if;
  insert into customers (id, branch_id, route_id, name, phone, address, tax_id, notes, gps_lat, gps_lng,
                         guarantor_name, guarantor_phone, guarantor_address, guarantor_lat, guarantor_lng, business)
  values (coalesce(p_offline_uuid, gen_random_uuid()), r.branch_id, r.id, trim(p_name), nullif(trim(coalesce(p_phone, '')), ''), nullif(trim(coalesce(p_address, '')), ''),
          nullif(trim(coalesce(p_tax_id, '')), ''), nullif(trim(coalesce(p_notes, '')), ''), p_lat, p_lng,
          nullif(trim(coalesce(p_g_name, '')), ''), nullif(trim(coalesce(p_g_phone, '')), ''), nullif(trim(coalesce(p_g_address, '')), ''), p_g_lat, p_g_lng, nullif(trim(coalesce(p_business, '')), ''))
  returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: collector_sees_customer(uuid)
CREATE FUNCTION public.collector_sees_customer(p_customer uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (
    select 1 from customers c join collection_routes r on r.id = c.route_id
    where c.id = p_customer and r.collector_id = auth.uid())
  or exists (
    select 1 from route_assignments ra
    join collection_routes r on r.id = ra.route_id
    join installments i on i.id = ra.installment_id
    where i.customer_id = p_customer and r.collector_id = auth.uid()
      and ra.assign_date = branch_today(ra.branch_id));
$$;

-- FUNCTION: collector_sees_installment(uuid)
CREATE FUNCTION public.collector_sees_installment(p_installment uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (
    select 1 from route_assignments ra join collection_routes r on r.id = ra.route_id
    where ra.installment_id = p_installment and r.collector_id = auth.uid()
      and ra.assign_date = branch_today(ra.branch_id));
$$;

-- FUNCTION: collector_set_customer_files(uuid, text, text, text, text, boolean)
CREATE FUNCTION public.collector_set_customer_files(p_customer uuid, p_doc_front text, p_doc_back text, p_photo text, p_g_photo text, p_consent boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c customers%rowtype; p text;
begin
  select * into c from customers where id = p_customer and deleted_at is null;
  if not found then raise exception 'Sin permiso'; end if;
  perform assert_route_open(c.route_id);
  if not (is_branch_manager(c.branch_id) or exists (select 1 from collection_routes r where r.id = c.route_id and (r.collector_id = auth.uid() or r.supervisor_id = auth.uid()) and r.is_active and r.deleted_at is null)) then
    raise exception 'Sin permiso';
  end if;
  if not has_perm('loans.customers', c.branch_id) then raise exception 'LOAN_NO_PERMISSION'; end if;
  foreach p in array array[p_doc_front, p_doc_back, p_photo, p_g_photo] loop
    if p is not null and (split_part(p, '/', 2) <> c.id::text or split_part(p, '/', 1) <> c.org_id::text) then raise exception 'Ruta inválida'; end if;
  end loop;
  if (p_doc_front is not null or p_doc_back is not null) and not coalesce(p_consent, false) then raise exception 'Falta el consentimiento del cliente'; end if;
  update customers set
    doc_photo_path = coalesce(p_doc_front, doc_photo_path),
    doc_back_photo_path = coalesce(p_doc_back, doc_back_photo_path),
    photo_path = coalesce(p_photo, photo_path),
    guarantor_photo_path = coalesce(p_g_photo, guarantor_photo_path),
    doc_consent_at = case when p_doc_front is not null or p_doc_back is not null then now() else doc_consent_at end
  where id = c.id;
end $$;

-- FUNCTION: collector_set_customer_location(uuid, uuid, numeric, numeric)
CREATE FUNCTION public.collector_set_customer_location(p_route uuid, p_customer uuid, p_lat numeric, p_lng numeric) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes;
begin
  r := _route_actor(p_route);
  if not (r.collector_id = auth.uid() or is_org_owner(r.org_id)) then raise exception 'LOAN_NO_PERMISSION'; end if;
  if not coalesce((r.permissions->>'customers.change_location')::boolean, has_perm('customers.change_location', r.branch_id)) then
    raise exception 'LOAN_NO_PERMISSION';
  end if;
  if p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180 then raise exception 'GPS_INVALID'; end if;
  perform assert_route_open(r.id);
  update customers set gps_lat = p_lat, gps_lng = p_lng where id = p_customer and route_id = r.id and deleted_at is null;
  if not found then raise exception 'Sin permiso'; end if;
end $$;

-- FUNCTION: collector_set_qr(uuid, text, text)
CREATE FUNCTION public.collector_set_qr(p_route uuid, p_path text, p_note text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r record;
begin
  perform assert_route_open(p_route);
  select * into r from collection_routes where id = p_route and collector_id = auth.uid() and deleted_at is null;
  if not found then raise exception 'Ruta no encontrada'; end if;
  if p_path is not null and p_path <> '' and split_part(p_path, '/', 1) <> r.org_id::text then raise exception 'Archivo no válido'; end if;
  update collection_routes set pay_qr_path = nullif(p_path, ''), pay_qr_note = nullif(trim(coalesce(p_note, '')), '') where id = p_route;
end $$;

-- FUNCTION: collector_visit(uuid, uuid, public.visit_result, date, numeric, text, numeric, numeric, uuid, timestamp with time zone)
CREATE FUNCTION public.collector_visit(p_route uuid, p_customer uuid, p_result public.visit_result, p_promise_date date DEFAULT NULL::date, p_promise_amount numeric DEFAULT NULL::numeric, p_notes text DEFAULT NULL::text, p_lat numeric DEFAULT NULL::numeric, p_lng numeric DEFAULT NULL::numeric, p_offline_uuid uuid DEFAULT NULL::uuid, p_visited_at timestamp with time zone DEFAULT now()) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes%rowtype; v_id uuid;
begin
  perform assert_route_open(p_route);
  if p_offline_uuid is not null then
    select id into v_id from visits where offline_uuid = p_offline_uuid;
    if v_id is not null then return v_id; end if;
  end if;
  select * into r from collection_routes where id = p_route and collector_id = auth.uid() and deleted_at is null;
  if not found then raise exception 'Esta ruta no está asignada a usted'; end if;
  if not exists (select 1 from customers where id = p_customer and branch_id = r.branch_id) then
    raise exception 'Cliente inexistente';
  end if;
  insert into visits (branch_id, route_id, customer_id, collector_id, result, promise_date, promise_amount,
                      notes, gps_lat, gps_lng, offline_uuid, visited_at)
  values (r.branch_id, r.id, p_customer, auth.uid(), p_result,
          case when p_result = 'promise' then p_promise_date end,
          case when p_result = 'promise' and p_promise_amount > 0 then p_promise_amount end,
          nullif(trim(coalesce(p_notes, '')), ''), p_lat, p_lng, p_offline_uuid,
          least(coalesce(p_visited_at, now()), now()))
  returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: create_street_loan(uuid, uuid, numeric, numeric, integer, integer, date, text, date)
CREATE FUNCTION public.create_street_loan(p_route uuid, p_customer uuid, p_principal numeric, p_interest numeric, p_count integer, p_every_days integer, p_first_due date, p_notes text DEFAULT NULL::text, p_loan_date date DEFAULT NULL::date) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes%rowtype; c customers%rowtype; pol jsonb; v_int numeric; v_total numeric; v_cur char(3);
        v_order uuid; v_reasons text[] := '{}'; v_status approval_status; v_today date;
        v_can_back boolean; v_at timestamptz; v_tz text;
begin
  perform assert_route_open(p_route);
  select * into r from collection_routes where id = p_route and deleted_at is null and is_active;
  if not found or not (r.collector_id = auth.uid() or is_branch_manager(r.branch_id) or is_org_owner(r.org_id)) then
    raise exception 'Esta ruta no está asignada a usted';
  end if;
  if not has_perm('loans.create', r.branch_id) then raise exception 'LOAN_NO_PERMISSION'; end if;
  if not org_writable(r.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  select * into c from customers where id = p_customer and branch_id = r.branch_id and deleted_at is null and not is_walk_in;
  if not found then raise exception 'Elija un cliente registrado'; end if;
  if c.route_id is distinct from r.id then
    if c.route_id is null then update customers set route_id = r.id where id = c.id;
    else raise exception 'LOAN_OTHER_ROUTE'; end if;
  end if;

  pol := loan_policy(r.org_id);
  v_today := branch_today(r.branch_id);
  -- Fecha distinta a la de hoy (rutas que ya existían en cuaderno u otro sistema): solo con el permiso de la ruta
  v_can_back := is_org_owner(r.org_id) or is_branch_manager(r.branch_id) or coalesce((r.permissions->>'loans.backdate')::boolean, false);
  if p_loan_date is not null and p_loan_date <> v_today then
    if not v_can_back then raise exception 'LOAN_BACKDATE_LOCKED'; end if;
    if p_loan_date > v_today then raise exception 'Fecha del préstamo inválida'; end if;
  end if;
  v_int := coalesce(p_interest, (pol->>'interest_default')::numeric);
  if v_int <> (pol->>'interest_default')::numeric and not has_perm('loans.interest', r.branch_id) then
    raise exception 'LOAN_INTEREST_LOCKED';
  end if;
  if p_principal is null or p_principal <= 0 then raise exception 'Monto inválido'; end if;
  if p_count is null or p_count < 1 or p_count > 120 then raise exception 'Número de cuotas inválido'; end if;
  if p_every_days is null or p_every_days < 1 or p_every_days > 92 then raise exception 'Frecuencia inválida'; end if;
  if p_first_due is null or (p_first_due < v_today and not v_can_back) then raise exception 'Fecha de primera cuota inválida'; end if;
  if v_int < 0 or v_int > 500 then raise exception 'LOAN_POLICY_INVALID'; end if;

  if c.credit_cap is not null then
    if p_principal > c.credit_cap then raise exception 'LOAN_CUSTOMER_CAP:%', c.credit_cap; end if;
  elsif coalesce((r.permissions->>'max_loan')::numeric, 0) > 0 and p_principal > (r.permissions->>'max_loan')::numeric then raise exception 'LOAN_ROUTE_MAX_AMOUNT'; end if;
  if coalesce((r.permissions->>'max_cards')::numeric, 0) > 0
     and (select count(*) from loans l2 join orders o2 on o2.id = l2.order_id
           where l2.customer_id = c.id and l2.cancelled_at is null and o2.status = 'confirmed' and o2.approval_status <> 'rejected'
             and exists (select 1 from installments i2 where i2.order_id = o2.id and i2.amount - installment_paid(i2.id) > 0))
         >= (r.permissions->>'max_cards')::numeric then raise exception 'LOAN_ROUTE_MAX_CARDS'; end if;
  if not coalesce((r.permissions->>'loans.no_photo')::boolean, false) and c.photo_path is null then raise exception 'LOAN_NEEDS_PHOTO'; end if;
  if not coalesce((r.permissions->>'loans.no_id_photo')::boolean, false) and (c.doc_photo_path is null or c.doc_back_photo_path is null) then raise exception 'LOAN_NEEDS_ID'; end if;
  v_total := round(p_principal * (1 + v_int / 100), 2);

  if v_int < (pol->>'interest_min')::numeric or v_int > (pol->>'interest_max')::numeric then v_reasons := array_append(v_reasons, 'interest'); end if;
  if p_count > (pol->>'max_installments')::numeric then v_reasons := array_append(v_reasons, 'installments'); end if;
  if (pol->>'max_amount_customer')::numeric > 0
     and customer_open_balance(c.id) + v_total > (pol->>'max_amount_customer')::numeric then v_reasons := array_append(v_reasons, 'amount'); end if;
  if (pol->>'max_active_loans_customer')::numeric > 0
     and (select count(*) from loans l join orders o on o.id = l.order_id
           where l.customer_id = c.id and o.status = 'confirmed' and o.approval_status <> 'rejected'
             and exists (select 1 from installments i where i.order_id = o.id and i.amount - installment_paid(i.id) > 0))
         >= (pol->>'max_active_loans_customer')::numeric then v_reasons := array_append(v_reasons, 'active_loans'); end if;
  if (pol->>'max_daily_lent_collector')::numeric > 0
     and (select coalesce(sum(l.principal), 0) from loans l join orders o on o.id = l.order_id
           where l.created_by = auth.uid() and o.approval_status <> 'rejected' and l.cancelled_at is null
             and (l.created_at at time zone (select timezone from branches where id = r.branch_id))::date = v_today)
         + p_principal > (pol->>'max_daily_lent_collector')::numeric then v_reasons := array_append(v_reasons, 'daily'); end if;

  if p_principal > route_fund_balance(r.id) then v_reasons := array_append(v_reasons, 'funds'); end if;
  select base_currency into v_cur from companies where id = r.company_id;
  select timezone into v_tz from branches where id = r.branch_id;
  v_at := case when p_loan_date is null or p_loan_date = v_today then now() else (p_loan_date + time '12:00') at time zone v_tz end;
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, notes, route_id, created_at)
  values (r.branch_id, c.id, auth.uid(), 'credit', v_cur, 'loan', nullif(trim(coalesce(p_notes, '')), ''), r.id, v_at)
  returning id into v_order;
  insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate)
  values (r.org_id, v_order, null, 'Préstamo', 1, v_total, 0);
  perform generate_installments(v_order, p_count, p_every_days, p_first_due, false);

  insert into loans (order_id, org_id, branch_id, customer_id, route_id, collector_id, principal, interest_pct,
                     installments, every_days, first_due, pending_reasons, created_at)
  values (v_order, r.org_id, r.branch_id, c.id, r.id, r.collector_id, round(p_principal, 2), v_int,
          p_count, p_every_days, p_first_due, v_reasons, v_at);

  perform set_config('veltrix.loan_approval',
                     case when cardinality(v_reasons) = 0 or is_branch_manager(r.branch_id) or is_org_owner(r.org_id) then 'auto_approved' else 'pending_supervisor' end, true);
  update orders set status = 'confirmed' where id = v_order;
  perform set_config('veltrix.loan_approval', '', true);

  -- El movimiento de caja del desembolso queda con la misma fecha del préstamo
  if p_loan_date is not null and p_loan_date <> v_today then
    update cash_movements set created_at = v_at where id = (select movement_id from loans where order_id = v_order);
  end if;
  select approval_status into v_status from orders where id = v_order;
  return jsonb_build_object('order_id', v_order, 'approval', v_status, 'reasons', to_jsonb(v_reasons),
                            'total', v_total, 'each', (select amount from installments where order_id = v_order and number = 1));
end $$;

-- FUNCTION: create_street_loan_v2(uuid, uuid, numeric, numeric, integer, integer, date, text, uuid, date)
CREATE FUNCTION public.create_street_loan_v2(p_route uuid, p_customer uuid, p_principal numeric, p_interest numeric, p_count integer, p_every_days integer, p_first_due date, p_notes text, p_offline_uuid uuid, p_loan_date date DEFAULT NULL::date) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare prev jsonb; res jsonb;
begin
  if auth.uid() is null then raise exception 'Sin sesión'; end if;
  if p_offline_uuid is null then raise exception 'Identificador requerido'; end if;
  perform pg_advisory_xact_lock(hashtext(p_offline_uuid::text));
  select result into prev from offline_ops where op_id = p_offline_uuid and user_id = auth.uid();
  if found then return prev; end if;
  res := create_street_loan(p_route, p_customer, p_principal, p_interest, p_count, p_every_days, p_first_due, p_notes, p_loan_date);
  insert into offline_ops (op_id, user_id, kind, result) values (p_offline_uuid, auth.uid(), 'loan', res);
  return res;
end $$;

-- FUNCTION: decide_street_loan(uuid, boolean, text)
CREATE FUNCTION public.decide_street_loan(p_order uuid, p_approve boolean, p_reason text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o orders%rowtype;
begin
  select * into o from orders where id = p_order and order_type = 'loan';
  if not found then raise exception 'Préstamo inexistente'; end if;
  if not has_perm('routes.approve_loans', o.branch_id) then raise exception 'ROUTE_NO_PERMISSION'; end if;
  if o.status <> 'confirmed' or o.approval_status <> 'pending_supervisor' then raise exception 'LOAN_NOT_PENDING'; end if;
  perform set_config('veltrix.loan_cancel', 'on', true);
  update orders set approval_status = case when p_approve then 'approved'::approval_status else 'rejected'::approval_status end,
                    rejection_reason = case when p_approve then null else coalesce(nullif(trim(coalesce(p_reason, '')), ''), 'Rechazado') end
   where id = p_order;
  perform set_config('veltrix.loan_cancel', '', true);
end $$;

-- FUNCTION: enforce_street_limits()
CREATE FUNCTION public.enforce_street_limits() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare sc int; used int; mgr int; main_branch uuid; allowed int;
begin
  if new.deleted_at is not null or not new.is_active or new.role not in ('collector','supervisor','manager') then return new; end if;
  if tg_op = 'UPDATE' and old.is_active and old.deleted_at is null and old.role = new.role then return new; end if;
  select street_collectors into sc from organizations where id = new.org_id;
  if sc is null then return new; end if;
  select manager_after_collectors into mgr from street_plan where id;
  if new.role = 'manager' then
    select id into main_branch from branches where org_id = new.org_id and deleted_at is null order by created_at limit 1;
    if new.branch_id is not distinct from main_branch and sc <= mgr then raise exception 'STREET_MANAGER_LOCKED:%', mgr + 1; end if;
    if exists (select 1 from memberships where org_id = new.org_id and role = 'manager' and is_active and deleted_at is null
                  and branch_id is not distinct from new.branch_id and id <> new.id) then raise exception 'STREET_MANAGER_LIMIT'; end if;
    return new;
  end if;
  if new.role = 'collector' then
    used := street_routes_used(new.org_id);
    if not exists (select 1 from collection_routes r where r.org_id = new.org_id and r.collector_id = new.user_id and r.deleted_at is null and r.is_active)
       and used + 1 > sc then raise exception 'STREET_COLLECTORS_LIMIT:%', sc; end if;
    return new;
  end if;
  allowed := street_supervisors_allowed(new.org_id);
  select count(*) into used from memberships where org_id = new.org_id and role = 'supervisor' and is_active and deleted_at is null and id <> new.id;
  if used + 1 > allowed then raise exception 'STREET_SUPERVISORS_LIMIT:%', allowed; end if;
  return new;
end $$;

-- FUNCTION: get_pending_settlements()
CREATE FUNCTION public.get_pending_settlements() RETURNS TABLE(settlement_id uuid, route_name text, collector_name text, created_at timestamp with time zone)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select st.id, r.name, p.full_name, st.created_at
    from route_settlements st
    join collection_routes r on r.id = st.route_id
    join profiles p on p.id = st.collector_id
   where st.status = 'pending_delivery'
     and st.branch_id in (select branch_id from register_shifts where cashier_id = auth.uid() and status = 'open')
   order by st.created_at;
$$;

-- FUNCTION: liquidate_route(uuid, numeric, jsonb, text)
CREATE FUNCTION public.liquidate_route(p_route uuid, p_counted numeric, p_lines jsonb DEFAULT '[]'::jsonb, p_notes text DEFAULT NULL::text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes%rowtype; per jsonb; v_exp numeric; v_diff numeric; v_out numeric := 0; v_liq uuid; v_set uuid;
        ln jsonb; v_kind text; v_amt numeric; v_opx numeric := 0; v_pay numeric := 0; v_wd numeric := 0; v_cur char(3); v_close numeric;
begin
  select * into r from collection_routes where id = p_route and deleted_at is null for no key update;
  if not found or not has_perm('routes.liquidate', r.branch_id) then raise exception 'ROUTE_NO_PERMISSION'; end if;
  if not org_writable(r.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if p_counted is null or p_counted < 0 then raise exception 'LIQ_COUNTED_INVALID'; end if;
  if p_lines is null or jsonb_typeof(p_lines) <> 'array' then p_lines := '[]'::jsonb; end if;

  for ln in select * from jsonb_array_elements(p_lines) loop
    v_kind := ln->>'kind'; v_amt := round((ln->>'amount')::numeric, 2);
    if v_kind not in ('op_expense', 'payment_out') or v_amt is null or v_amt <= 0 then raise exception 'LIQ_LINE_INVALID'; end if;
    if v_kind = 'op_expense' and not coalesce((r.permissions->>'collector.expenses')::boolean, has_perm('collector.expenses', r.branch_id)) then raise exception 'ROUTE_NO_PERMISSION'; end if;
    if v_kind = 'payment_out' and not coalesce((r.permissions->>'collector.pay_out')::boolean, has_perm('collector.pay_out', r.branch_id)) then raise exception 'ROUTE_NO_PERMISSION'; end if;
    v_out := v_out + v_amt;
  end loop;
  if v_out > round(p_counted, 2) + 0.004 then raise exception 'LIQ_OUT_EXCEEDS'; end if;

  per := route_period(p_route);
  v_exp := (per->>'expected')::numeric;
  v_diff := round(p_counted - v_exp, 2);
  select base_currency into v_cur from companies where id = r.company_id;

  insert into route_liquidations (org_id, branch_id, route_id, collector_id, period_from, opening, investments, withdrawals_before,
                                  collected_cash, collected_digital, lent, collector_expenses, expected, counted, difference, lines, notes)
  values (r.org_id, r.branch_id, r.id, r.collector_id, (per->>'since')::timestamptz, (per->>'opening')::numeric, (per->>'investments')::numeric,
          (per->>'withdrawals')::numeric, (per->>'collected_cash')::numeric, (per->>'collected_digital')::numeric, (per->>'lent')::numeric,
          (per->>'collector_expenses')::numeric, v_exp, round(p_counted, 2), v_diff, p_lines, nullif(trim(coalesce(p_notes, '')), ''))
  returning id into v_liq;

  if v_diff < 0 then
    insert into route_fund_moves (org_id, branch_id, route_id, type, amount, category, note, liquidation_id)
    values (r.org_id, r.branch_id, r.id, 'shortage', -v_diff, 'shortage', 'Faltante en el corte', v_liq);
  elsif v_diff > 0 then
    insert into route_fund_moves (org_id, branch_id, route_id, type, amount, category, note, liquidation_id)
    values (r.org_id, r.branch_id, r.id, 'surplus', v_diff, 'surplus', 'Sobrante en el corte', v_liq);
  end if;

  for ln in select * from jsonb_array_elements(p_lines) loop
    v_kind := ln->>'kind'; v_amt := round((ln->>'amount')::numeric, 2);
    insert into route_fund_moves (org_id, branch_id, route_id, type, amount, category, note, liquidation_id)
    values (r.org_id, r.branch_id, r.id, v_kind, v_amt, nullif(ln->>'category', ''), nullif(trim(coalesce(ln->>'note', '')), ''), v_liq);
    if v_kind = 'op_expense' then v_opx := v_opx + v_amt; elsif v_kind = 'payment_out' then v_pay := v_pay + v_amt; else v_wd := v_wd + v_amt; end if;
  end loop;

  insert into route_settlements (branch_id, route_id, collector_id, supervisor_id, currency, status, audited_by, audited_at,
                                 total_cash_collected, total_digital_collected, total_expenses, expected_cash_delivery,
                                 declared_cash_delivered, difference, audit_notes)
  values (r.branch_id, r.id, coalesce(r.collector_id, auth.uid()), r.supervisor_id, v_cur, 'audited', auth.uid(), now(),
          (per->>'collected_cash')::numeric, (per->>'collected_digital')::numeric,
          (per->>'collector_expenses')::numeric + (per->>'lent')::numeric, v_wd, v_wd, v_diff, 'Corte de caja')
  returning id into v_set;
  update payments set settlement_id = v_set where route_id = p_route and settlement_id is null;
  update cash_movements set settlement_id = v_set where route_id = p_route and settlement_id is null;

  v_close := route_fund_balance(p_route);
  update route_liquidations set settlement_id = v_set, op_expenses = v_opx, payments_out = v_pay, withdrawals = v_wd, closing = v_close
   where id = v_liq;
  insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
  values (r.org_id, r.branch_id, 'route_liquidations', v_liq, 'route_liquidation', auth.uid(),
          jsonb_build_object('expected', v_exp, 'counted', p_counted, 'difference', v_diff, 'closing', v_close));
  return jsonb_build_object('id', v_liq, 'expected', v_exp, 'counted', p_counted, 'difference', v_diff, 'closing', v_close);
end $$;

-- FUNCTION: liquidated(uuid, timestamp with time zone)
CREATE FUNCTION public.liquidated(p_route uuid, p_at timestamp with time zone) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select p_route is not null and p_at is not null
     and exists (select 1 from route_liquidations rl where rl.route_id = p_route and rl.created_at >= p_at);
$$;

-- FUNCTION: liquidations_admin(uuid)
CREATE FUNCTION public.liquidations_admin(p_org uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case when is_org_owner(p_org) then coalesce((
    select jsonb_agg(jsonb_build_object('id', l.id, 'route', r.name, 'at', l.created_at, 'opening', l.opening,
      'collected', l.collected_cash + l.collected_digital, 'lent', l.lent, 'expenses', l.collector_expenses + l.op_expenses,
      'expected', l.expected, 'counted', l.counted, 'difference', l.difference, 'closing', l.closing,
      'currency', (select base_currency from companies where id = r.company_id)) order by l.created_at desc)
      from (select * from route_liquidations where org_id = p_org order by created_at desc limit 100) l
      join collection_routes r on r.id = l.route_id), '[]'::jsonb) else '[]'::jsonb end;
$$;

-- FUNCTION: loan_disburse()
CREATE FUNCTION public.loan_disburse() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare l loans%rowtype; v_id uuid;
begin
  if new.order_type <> 'loan' or new.status <> 'confirmed' or new.approval_status not in ('approved', 'auto_approved') then
    return new;
  end if;
  select * into l from loans where order_id = new.id for update;
  if not found or l.movement_id is not null or l.route_id is null then return new; end if;
  insert into cash_movements (branch_id, type, amount, currency, route_id, description, created_by)
  values (new.branch_id, 'loan_disbursement', l.principal, new.currency, l.route_id,
          'Préstamo · ' || coalesce((select name from customers where id = new.customer_id), ''), l.collector_id)
  returning id into v_id;
  update loans set movement_id = v_id, disbursed_at = now() where order_id = new.id;
  return new;
end $$;

-- FUNCTION: loan_policy(uuid)
CREATE FUNCTION public.loan_policy(p_org uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select jsonb_build_object(
      'interest_default', 20, 'interest_min', 10, 'interest_max', 30,
      'max_amount_customer', 0, 'max_active_loans_customer', 2, 'max_installments', 60,
      'max_customers_collector', 0, 'max_daily_lent_collector', 0,
      'late_daily', 10, 'late_weekly', 2, 'late_biweekly', 1, 'late_monthly', 1,
      'route_float', 0)
    || coalesce((select loan_policy from organizations where id = p_org), '{}'::jsonb);
$$;

-- FUNCTION: loans_admin(uuid)
CREATE FUNCTION public.loans_admin(p_org uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not (is_org_owner(p_org)) then raise exception 'Sin permiso'; end if;
  return jsonb_build_object(
    'policy', loan_policy(p_org),
    'loans', coalesce((select jsonb_agg(x) from (
      select jsonb_build_object(
        'order_id', l.order_id, 'created_at', l.created_at, 'customer', c.name, 'customer_id', c.id,
        'route', r.name, 'collector', p.full_name, 'branch', b.name, 'currency', o.currency,
        'principal', l.principal, 'interest', l.interest_pct, 'total', o.total_amount,
        'installments', l.installments, 'every_days', l.every_days, 'first_due', l.first_due,
        'reasons', to_jsonb(l.pending_reasons), 'approval', o.approval_status, 'status', o.status,
        'balance', (select coalesce(sum(i.amount - installment_paid(i.id)), 0) from installments i where i.order_id = o.id),
        'paid_any', exists (select 1 from installments i where i.order_id = o.id and installment_paid(i.id) <> 0),
        'rating', customer_rating(c.id)) as x
        from loans l join orders o on o.id = l.order_id join customers c on c.id = l.customer_id
        join branches b on b.id = l.branch_id
        left join collection_routes r on r.id = l.route_id left join profiles p on p.id = l.collector_id
       where l.org_id = p_org
       order by (o.approval_status = 'pending_supervisor') desc, l.created_at desc
       limit 200) t), '[]'::jsonb));
end $$;

-- FUNCTION: manager_street_default(text)
CREATE FUNCTION public.manager_street_default(p_key text) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select p_key = any(array['perms.manage','routes.assign','reports.supervisors','loans.set_cap','customers.edit',
    'collector.delete_customers','collector.delete_credits','collector.delete_installments','collector.delete_expenses',
    'collector.expenses','routes.liquidate','routes.invest','ai.use','collectors.lock']);
$$;

-- FUNCTION: mark_street_org()
CREATE FUNCTION public.mark_street_org() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if new.business_categories is not null and cardinality(new.business_categories) > 0
     and not exists (select 1 from unnest(new.business_categories) c where c not in ('collections','microfinance')) then
    -- solo cuentas recién creadas: las existentes no se modifican
    update organizations set street_collectors = 1
     where id = new.org_id and street_collectors is null and created_at > now() - interval '1 day';
    -- la cuenta nueva nace con su primera ruta
    perform street_first_route(new.org_id);
  end if;
  return new;
end $$;

-- FUNCTION: my_street_state(uuid)
CREATE FUNCTION public.my_street_state(p_org uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o record; c record; used_c int; used_s int; pend record;
begin
  if not exists (select 1 from memberships m where m.org_id = p_org and m.user_id = auth.uid() and m.role = 'owner' and m.is_active and m.deleted_at is null) then
    raise exception 'PERM_DENIED'; end if;
  select street_collectors into o from organizations where id = p_org;
  if o.street_collectors is null then return null; end if;
  select * into c from street_plan where id;
  select count(*) filter (where role = 'collector'), count(*) filter (where role = 'supervisor') into used_c, used_s
    from memberships where org_id = p_org and is_active and deleted_at is null;
  select extra into pend from street_requests where org_id = p_org and status = 'pending';
  return jsonb_build_object('contracted', o.street_collectors, 'collectors_used', street_routes_used(p_org),
    'supervisors_allowed', street_supervisors_allowed(p_org), 'supervisors_used', used_s,
    'price_bs', c.base_bs + c.collector_bs * (o.street_collectors - 1), 'collector_bs', c.collector_bs,
    'price_usd', c.base_usd + c.collector_usd * (o.street_collectors - 1), 'collector_usd', c.collector_usd,
    'pending_extra', pend.extra);
end $$;

-- FUNCTION: owner_collector_ratings(uuid)
CREATE FUNCTION public.owner_collector_ratings(p_org uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case when is_org_owner(p_org) then coalesce((
    select jsonb_agg(jsonb_build_object('id', x.id, 'period', x.period, 'collector', (select full_name from profiles where id = x.collector_id),
      'rated_by', (select full_name from profiles where id = x.rated_by), 'route', (select name from collection_routes where id = x.route_id),
      'overall', x.overall, 'punctuality', x.punctuality, 'temperament', x.temperament, 'efficiency', x.efficiency, 'responsibility', x.responsibility,
      'communication', x.communication, 'condition', x.condition, 'vehicle_care', x.vehicle_care, 'notes', x.notes) order by x.period desc, x.created_at desc)
    from (select * from collector_ratings where org_id = p_org order by period desc, created_at desc limit 200) x), '[]'::jsonb)
  else '[]'::jsonb end;
$$;

-- FUNCTION: owner_routes(uuid)
CREATE FUNCTION public.owner_routes(p_org uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case when is_org_owner(p_org) or (is_org_manager(p_org) and street_org(p_org)) then coalesce((
    select jsonb_agg(jsonb_build_object('id', r.id, 'name', r.name, 'permissions', r.permissions,
      'collector', p.full_name, 'currency', (select base_currency from companies where id = r.company_id)) order by r.name)
      from collection_routes r left join profiles p on p.id = r.collector_id
     where r.org_id = p_org and r.is_active and r.deleted_at is null), '[]'::jsonb) else '[]'::jsonb end;
$$;

-- FUNCTION: owner_supervisors(uuid)
CREATE FUNCTION public.owner_supervisors(p_org uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case when is_org_owner(p_org) or (is_org_manager(p_org) and street_org(p_org)) then coalesce((
    select jsonb_agg(jsonb_build_object('membership_id', m.id, 'user_id', m.user_id, 'name', coalesce(p.full_name, '—'),
      'branch_id', m.branch_id, 'permissions', m.permissions, 'is_owner', m.role = 'owner',
      'routes', coalesce((select jsonb_agg(r.id) from collection_routes r where r.supervisor_id = m.user_id and r.org_id = p_org and r.deleted_at is null), '[]'::jsonb))
      order by p.full_name)
      from memberships m left join profiles p on p.id = m.user_id
     -- Supervisores del equipo y el administrador que activó el rol Supervisor en "Mis roles"
     where m.org_id = p_org and m.is_active and m.deleted_at is null
       and (m.role = 'supervisor' or (m.role = 'owner' and 'supervisor' = any(m.extra_roles)))), '[]'::jsonb) else '[]'::jsonb end;
$$;

-- FUNCTION: public_street_plan()
CREATE FUNCTION public.public_street_plan() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select jsonb_build_object('base_bs', base_bs, 'collector_bs', collector_bs, 'base_usd', base_usd, 'collector_usd', collector_usd,
    'collectors_per_supervisor', collectors_per_supervisor,
    'manager_after_collectors', manager_after_collectors, 'manager_free', manager_free)
  from street_plan where id;
$$;

-- FUNCTION: receive_settlement(uuid, numeric)
CREATE FUNCTION public.receive_settlement(p_settlement uuid, p_declared_cash numeric) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare st route_settlements%rowtype; v_shift uuid;
begin
  select * into st from route_settlements where id = p_settlement for update;
  if not found or st.status <> 'pending_delivery' then raise exception 'Rendición inexistente o ya recibida'; end if;
  select id into v_shift from register_shifts
   where cashier_id = auth.uid() and status = 'open' and branch_id = st.branch_id;
  if v_shift is null then raise exception 'Necesita un turno de caja abierto en esta sucursal'; end if;
  if p_declared_cash is null or p_declared_cash < 0 then raise exception 'Declare el efectivo contado'; end if;

  update route_settlements
     set received_by_shift_id = v_shift, received_at = now(),
         declared_cash_delivered = p_declared_cash,
         difference = p_declared_cash - expected_cash_delivery,
         status = 'received_in_pos'
   where id = st.id;
  update payments set custody_status = 'in_register'
   where settlement_id = st.id and custody_status = 'in_collector_hands';
end $$;

-- FUNCTION: reschedule_loan(uuid, integer, integer)
CREATE FUNCTION public.reschedule_loan(p_order uuid, p_days integer, p_from_number integer DEFAULT NULL::integer) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o orders%rowtype; n int;
begin
  select * into o from orders where id = p_order and status = 'confirmed' and payment_condition = 'credit';
  if not found then raise exception 'Crédito inexistente'; end if;
  if not has_perm('loans.reschedule', o.branch_id) then raise exception 'LOAN_NO_PERMISSION'; end if;
  if p_days is null or p_days < 1 or p_days > 365 then raise exception 'RESCHEDULE_INVALID'; end if;
  perform set_config('veltrix.reschedule', 'on', true);
  update installments i set due_date = i.due_date + p_days
   where i.order_id = p_order and (p_from_number is null or i.number >= p_from_number)
     and i.amount - installment_paid(i.id) > 0;
  get diagnostics n = row_count;
  perform set_config('veltrix.reschedule', '', true);
  return n;
end $$;

-- FUNCTION: route_activity_notice(uuid, text)
CREATE FUNCTION public.route_activity_notice(p_route uuid, p_text text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes; who text;
begin
  if p_route is null or auth.uid() is null then return; end if;
  select * into r from collection_routes where id = p_route;
  if not found or not street_org(r.org_id) or r.collector_id is null or r.collector_id = auth.uid() then return; end if;
  if is_org_owner(r.org_id) then who := 'El administrador';
  elsif is_org_manager(r.org_id) then who := 'El gerente';
  else return; end if;
  insert into route_notices (org_id, route_id, kind, body, created_by)
  values (r.org_id, r.id, 'activity', who || ' ' || p_text, auth.uid());
end $$;

-- FUNCTION: route_customers(uuid)
CREATE FUNCTION public.route_customers(p_route uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'phone', c.phone, 'address', c.address,
                                               'balance', customer_open_balance(c.id), 'rating', customer_rating(c.id))
                            order by c.name), '[]'::jsonb)
    from customers c join collection_routes r on r.id = c.route_id
   where c.route_id = p_route and c.deleted_at is null
     and (r.collector_id = auth.uid() or is_branch_manager(r.branch_id) or is_org_owner(r.org_id));
$$;

-- FUNCTION: route_customers_admin(uuid)
CREATE FUNCTION public.route_customers_admin(p_route uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes%rowtype;
begin
  select * into r from collection_routes where id = p_route and deleted_at is null;
  if not found or not (org_delegate_can(r.org_id, 'loans.set_cap') or is_org_owner(r.org_id) or is_org_manager(r.org_id)) then raise exception 'PERM_DENIED'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
      'id', c.id, 'name', c.name, 'phone', c.phone, 'address', c.address, 'tax_id', c.tax_id,
      'lat', c.gps_lat, 'lng', c.gps_lng, 'rating', customer_rating(c.id),
      'credit_cap', c.credit_cap, 'balance', customer_open_balance(c.id), 'overdue', customer_overdue(c.id),
      'credits', customer_credit_cards(c.id)) order by c.name)
    from customers c where c.route_id = r.id and c.deleted_at is null), '[]'::jsonb);
end $$;

-- FUNCTION: route_cut_perms(uuid)
CREATE FUNCTION public.route_cut_perms(p_route uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select jsonb_build_object(
    'expenses', coalesce((r.permissions->>'collector.expenses')::boolean, has_perm('collector.expenses', r.branch_id)),
    'pay_out',  coalesce((r.permissions->>'collector.pay_out')::boolean,  has_perm('collector.pay_out',  r.branch_id)))
  from collection_routes r where r.id = p_route and r.deleted_at is null;
$$;

-- FUNCTION: route_day_cut(uuid)
CREATE FUNCTION public.route_day_cut(p_route uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes%rowtype; v_today date; d jsonb;
begin
  select * into r from collection_routes where id = p_route and deleted_at is null;
  if not found or not (r.collector_id = auth.uid() or is_org_owner(r.org_id) or is_branch_manager(r.branch_id)) then
    raise exception 'Esta ruta no está asignada a usted';
  end if;
  v_today := branch_today(r.branch_id);
  select x into d from jsonb_array_elements(route_days(p_route, 62)) x where (x->>'day')::date = v_today;
  insert into route_day_cuts (org_id, branch_id, route_id, day, collected_cash, collected_digital, lent, expenses, payments_n)
  values (r.org_id, r.branch_id, r.id, v_today, coalesce((d->>'cash')::numeric, 0), coalesce((d->>'digital')::numeric, 0),
          coalesce((d->>'lent')::numeric, 0), coalesce((d->>'expenses')::numeric, 0), coalesce((d->>'payments')::int, 0))
  on conflict (route_id, day) do update
    set collected_cash = excluded.collected_cash, collected_digital = excluded.collected_digital, lent = excluded.lent,
        expenses = excluded.expenses, payments_n = excluded.payments_n, cut_by = auth.uid(), cut_at = now();
  return jsonb_build_object('day', v_today, 'cash', coalesce((d->>'cash')::numeric, 0), 'lent', coalesce((d->>'lent')::numeric, 0));
end $$;

-- FUNCTION: route_days(uuid, integer)
CREATE FUNCTION public.route_days(p_route uuid, p_limit integer DEFAULT 14) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  with rt as (select r.id, r.branch_id, b.timezone as tz from collection_routes r join branches b on b.id = r.branch_id where r.id = p_route),
  p as (select (pm.collected_at at time zone rt.tz)::date as d,
               coalesce(sum(pm.amount) filter (where pm.method = 'cash'), 0) as cash,
               coalesce(sum(pm.amount) filter (where pm.method <> 'cash'), 0) as dig,
               count(*) as n
          from payments pm, rt where pm.route_id = p_route and pm.settlement_id is null group by 1),
  m as (select (cm.created_at at time zone rt.tz)::date as d,
               coalesce(sum(case cm.type when 'loan_disbursement' then cm.amount when 'loan_return' then -cm.amount else 0 end), 0) as lent,
               coalesce(sum(cm.amount) filter (where cm.type = 'expense'), 0) as exp
          from cash_movements cm, rt where cm.route_id = p_route and cm.settlement_id is null group by 1),
  days as (select d from p union select d from m union select branch_today(rt.branch_id) from rt)
  select coalesce(jsonb_agg(x order by x->>'day' desc), '[]'::jsonb) from (
    select jsonb_build_object('day', days.d, 'cash', coalesce(p.cash, 0), 'digital', coalesce(p.dig, 0), 'payments', coalesce(p.n, 0),
                              'lent', coalesce(m.lent, 0), 'expenses', coalesce(m.exp, 0),
                              'cut_at', (select c.cut_at from route_day_cuts c where c.route_id = p_route and c.day = days.d)) as x
      from days left join p on p.d = days.d left join m on m.d = days.d
     order by days.d desc limit 62) t;
$$;

-- FUNCTION: route_delete_expense(uuid, uuid)
CREATE FUNCTION public.route_delete_expense(p_route uuid, p_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes; m cash_movements; v uuid;
begin
  select * into r from collection_routes where id = p_route and deleted_at is null and is_active;
  if not found then raise exception 'PERM_DENIED'; end if;
  if r.collector_id = auth.uid() then
    perform assert_route_open(r.id);
    if not coalesce((r.permissions->>'collector.delete_expenses')::boolean, has_perm('collector.delete_expenses', r.branch_id)) then raise exception 'LOAN_NO_PERMISSION'; end if;
  elsif is_org_owner(r.org_id) then
    null;
  elsif is_org_manager(r.org_id) then
    if not has_perm('collector.delete_expenses', r.branch_id) then raise exception 'LOAN_NO_PERMISSION'; end if;
  elsif r.supervisor_id = auth.uid() then
    r := _sup_active(p_route);
    if not has_perm('collector.delete_expenses', r.branch_id) then raise exception 'LOAN_NO_PERMISSION'; end if;
  else raise exception 'PERM_DENIED'; end if;
  if not org_writable(r.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  select * into m from cash_movements where id = p_id and route_id = r.id and type = 'expense' for update;
  if not found then raise exception 'Gasto inexistente'; end if;
  if liquidated(m.route_id, m.created_at) then raise exception 'AFTER_CLOSE'; end if;
  perform set_config('veltrix.delete_expense', '1', true);
  delete from cash_movements where id = m.id;
  perform set_config('veltrix.delete_expense', '', true);
  select s.id into v from route_supervisions s where s.route_id = r.id and s.supervisor_id = auth.uid() and s.ended_at is null limit 1;
  if v is not null then
    insert into route_supervision_log (supervision_id, org_id, route_id, supervisor_id, action, detail)
    values (v, r.org_id, r.id, auth.uid(), 'other', jsonb_build_object('text', 'Eliminó un gasto de ' || m.amount || ': ' || coalesce(m.description, '')));
  end if;
end $$;

-- FUNCTION: route_expenses(uuid)
CREATE FUNCTION public.route_expenses(p_route uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes; v_can boolean;
begin
  select * into r from collection_routes where id = p_route and deleted_at is null and is_active;
  if not found then raise exception 'PERM_DENIED'; end if;
  if r.collector_id = auth.uid() then
    v_can := coalesce((r.permissions->>'collector.delete_expenses')::boolean, has_perm('collector.delete_expenses', r.branch_id));
  elsif r.supervisor_id = auth.uid() or is_org_manager(r.org_id) or is_org_owner(r.org_id) then
    v_can := has_perm('collector.delete_expenses', r.branch_id);
  else raise exception 'PERM_DENIED'; end if;
  return jsonb_build_object('can_delete', coalesce(v_can, false), 'items', coalesce((
    select jsonb_agg(jsonb_build_object('id', m.id, 'amount', m.amount, 'description', m.description, 'at', m.created_at,
             'by', (select full_name from profiles where id = m.created_by)) order by m.created_at desc)
      from (select * from cash_movements x where x.route_id = p_route and x.type = 'expense' and not liquidated(x.route_id, x.created_at)
             order by x.created_at desc limit 100) m), '[]'::jsonb));
end $$;

-- FUNCTION: route_freq_split(uuid, uuid)
CREATE FUNCTION public.route_freq_split(p_route uuid, p_collector uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  with rt as (select r.id, r.branch_id, b.timezone tz from collection_routes r join branches b on b.id = r.branch_id where r.id = p_route),
  tod as (select branch_today(rt.branch_id) d from rt),
  col as (
    select (p.collected_at at time zone rt.tz)::date = tod.d is_today, sum(pa.amount) a
      from payments p join payment_allocations pa on pa.payment_id = p.id, rt, tod
     where p.route_id = p_route and (p.collected_by = p_collector or p.collected_by in (select s.supervisor_id from route_supervisions s where s.route_id = p_route union select r.supervisor_id from collection_routes r where r.id = p_route)) and p.settlement_id is null
     group by 1),
  lent as (
    select (cm.created_at at time zone rt.tz)::date = tod.d is_today,
           sum(case cm.type when 'loan_return' then -cm.amount else cm.amount end) a
      from cash_movements cm, rt, tod
     where cm.route_id = p_route and cm.type in ('loan_disbursement', 'loan_return')
       and cm.settlement_id is null and (cm.created_by = p_collector or cm.created_by in (select s.supervisor_id from route_supervisions s where s.route_id = p_route union select r.supervisor_id from collection_routes r where r.id = p_route))
     group by 1)
  select jsonb_build_object(
    'daily',  jsonb_build_object('collected', coalesce((select a from col where is_today), 0),
                                 'lent', coalesce((select a from lent where is_today), 0)),
    'weekly', jsonb_build_object('collected', coalesce((select sum(a) from col), 0),
                                 'lent', coalesce((select sum(a) from lent), 0)));
$$;

-- FUNCTION: route_fund_balance(uuid)
CREATE FUNCTION public.route_fund_balance(p_route uuid) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select round(
      coalesce((select sum(case when type in ('investment', 'surplus') then amount else -amount end)
                  from route_fund_moves where route_id = p_route), 0)
    + coalesce((select sum(amount) from payments where route_id = p_route and method = 'cash'), 0)
    - coalesce((select sum(case when type = 'loan_return' then -amount else amount end) from cash_movements where route_id = p_route), 0), 2);
$$;

-- FUNCTION: route_fund_move(uuid, text, numeric, text)
CREATE FUNCTION public.route_fund_move(p_route uuid, p_type text, p_amount numeric, p_note text DEFAULT NULL::text) RETURNS numeric
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes%rowtype;
begin
  select * into r from collection_routes where id = p_route and deleted_at is null;
  if not found or not has_perm('routes.invest', r.branch_id) then raise exception 'ROUTE_NO_PERMISSION'; end if;
  if not org_writable(r.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if p_type <> 'investment' then raise exception 'Movimiento inválido'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Monto inválido'; end if;
  insert into route_fund_moves (org_id, branch_id, route_id, type, amount, note)
  values (r.org_id, r.branch_id, r.id, p_type, round(p_amount, 2), nullif(trim(coalesce(p_note, '')), ''));
  insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
  values (r.org_id, r.branch_id, 'route_fund_moves', r.id, 'route_fund_' || p_type, auth.uid(),
          jsonb_build_object('amount', p_amount, 'note', p_note));
  return route_fund_balance(p_route);
end $$;

-- FUNCTION: route_funds_admin(uuid)
CREATE FUNCTION public.route_funds_admin(p_org uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not (is_org_owner(p_org) or (street_org(p_org) and is_org_manager(p_org))) then raise exception 'Sin permiso'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
      'id', r.id, 'name', r.name, 'branch', b.name, 'collector', p.full_name,
      'currency', (select base_currency from companies where id = r.company_id),
      'balance', route_fund_balance(r.id), 'period', route_period(r.id), 'days', route_days(r.id, 14),
      'liquidations', route_liquidations_list(r.id, 5),
      'invested', coalesce((select sum(case when m.type = 'investment' then m.amount when m.type = 'withdrawal' then -m.amount else 0 end)
                              from route_fund_moves m where m.route_id = r.id), 0),
      'delivered', coalesce((select sum(m.amount) from route_fund_moves m where m.route_id = r.id and m.type = 'delivery'), 0),
      'lent_open', coalesce((select sum(l.principal) from loans l join orders o on o.id = l.order_id
                              where l.route_id = r.id and o.status = 'confirmed' and o.approval_status in ('approved', 'auto_approved')
                                and exists (select 1 from installments i where i.order_id = o.id and i.amount - installment_paid(i.id) > 0)), 0),
      'portfolio', coalesce((select sum(i.amount - installment_paid(i.id)) from installments i join orders o on o.id = i.order_id
                              join customers c on c.id = o.customer_id
                              where c.route_id = r.id and o.status = 'confirmed' and o.approval_status in ('approved', 'auto_approved')), 0),
      'moves', coalesce((select jsonb_agg(jsonb_build_object('at', m.created_at, 'type', m.type, 'amount', m.amount, 'note', m.note)
                                          order by m.created_at desc)
                           from (select * from route_fund_moves where route_id = r.id order by created_at desc limit 8) m), '[]'::jsonb)
    ) order by b.name, r.name)
    from collection_routes r join branches b on b.id = r.branch_id left join profiles p on p.id = r.collector_id
   where r.org_id = p_org and r.deleted_at is null), '[]'::jsonb);
end $$;

-- FUNCTION: route_growth(uuid)
CREATE FUNCTION public.route_growth(p_org uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case when is_org_owner(p_org) then coalesce((
    select jsonb_agg(jsonb_build_object('id', r.id, 'name', r.name,
      'currency', (select base_currency from companies where id = r.company_id),
      'days', route_days(r.id, 21)) order by r.name)
      from collection_routes r where r.org_id = p_org and r.is_active and r.deleted_at is null), '[]'::jsonb) else '[]'::jsonb end;
$$;

-- FUNCTION: route_growth_periods(uuid, integer)
CREATE FUNCTION public.route_growth_periods(p_org uuid, p_n integer DEFAULT 3) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case when is_org_owner(p_org) then coalesce((
    select jsonb_agg(jsonb_build_object('id', r.id, 'currency', (select base_currency from companies where id = r.company_id),
      'periods', (
        select coalesce(jsonb_agg(x order by x->>'at' nulls last), '[]'::jsonb) from (
          select jsonb_build_object('at', l.created_at, 'collected', l.collected_cash + l.collected_digital, 'lent', l.lent,
                                    'expenses', coalesce(l.collector_expenses, 0) + coalesce(l.op_expenses, 0)) x
            from (select * from route_liquidations where route_id = r.id order by created_at desc limit greatest(least(p_n, 24) - 1, 1)) l
          union all
          select jsonb_build_object('at', null, 'collected', (route_period(r.id)->>'collected_cash')::numeric + (route_period(r.id)->>'collected_digital')::numeric,
                                    'lent', (route_period(r.id)->>'lent')::numeric,
                                    'expenses', (route_period(r.id)->>'collector_expenses')::numeric)
        ) t)) order by r.name)
      from collection_routes r where r.org_id = p_org and r.is_active and r.deleted_at is null), '[]'::jsonb) else '[]'::jsonb end;
$$;

-- FUNCTION: route_liquidations_list(uuid, integer)
CREATE FUNCTION public.route_liquidations_list(p_route uuid, p_limit integer DEFAULT 10) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(to_jsonb(l) - 'org_id' - 'branch_id' order by l.created_at desc), '[]'::jsonb)
    from (select * from route_liquidations where route_id = p_route order by created_at desc limit least(greatest(p_limit, 1), 50)) l
    join collection_routes r on r.id = l.route_id
   where r.collector_id = auth.uid() or is_org_owner(r.org_id) or is_branch_manager(r.branch_id);
$$;

-- FUNCTION: route_period(uuid)
CREATE FUNCTION public.route_period(p_route uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  with last as (select created_at, closing from route_liquidations where route_id = p_route order by created_at desc limit 1),
  since as (select coalesce((select created_at from last), '-infinity'::timestamptz) as t)
  select jsonb_build_object(
    'since', (select created_at from last),
    'opening', coalesce((select closing from last), 0),
    'investments', coalesce((select sum(amount) from route_fund_moves, since where route_id = p_route and type = 'investment' and created_at > since.t), 0),
    'withdrawals', coalesce((select sum(amount) from route_fund_moves, since where route_id = p_route
                              and type in ('withdrawal', 'delivery') and liquidation_id is null and created_at > since.t), 0),
    'collected_cash', coalesce((select sum(amount) from payments where route_id = p_route and method = 'cash' and settlement_id is null), 0),
    'collected_digital', coalesce((select sum(amount) from payments where route_id = p_route and method <> 'cash' and settlement_id is null), 0),
    'lent', coalesce((select sum(case when type = 'loan_return' then -amount else amount end) from cash_movements
                       where route_id = p_route and type in ('loan_disbursement', 'loan_return') and settlement_id is null), 0),
    'collector_expenses', coalesce((select sum(amount) from cash_movements where route_id = p_route and type = 'expense' and settlement_id is null), 0),
    'payments_n', (select count(*) from payments where route_id = p_route and settlement_id is null),
    'expected', route_fund_balance(p_route));
$$;

-- FUNCTION: route_set_permissions(uuid, jsonb)
CREATE FUNCTION public.route_set_permissions(p_route uuid, p_perms jsonb) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes%rowtype;
begin
  select * into r from collection_routes where id = p_route and deleted_at is null;
  if not found or not (org_delegate_can(r.org_id, 'perms.manage') or is_platform_admin()) then raise exception 'PERM_DENIED'; end if;
  update collection_routes set permissions = coalesce(p_perms, '{}'::jsonb), updated_at = now() where id = p_route;
  return coalesce(p_perms, '{}'::jsonb);
end $$;

-- FUNCTION: route_trail(uuid, date)
CREATE FUNCTION public.route_trail(p_route uuid, p_day date DEFAULT NULL::date) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes%rowtype; v_tz text; v_day date; v_from timestamptz; v_to timestamptz;
begin
  select * into r from collection_routes where id = p_route and deleted_at is null;
  if not found or not (r.collector_id = auth.uid() or branch_reader(r.branch_id) or has_branch_role(r.branch_id, '{supervisor}')) then
    raise exception 'ROUTE_NO_PERMISSION';
  end if;
  select coalesce(timezone, 'UTC') into v_tz from branches where id = r.branch_id;
  v_day := coalesce(p_day, (now() at time zone v_tz)::date);
  v_from := v_day::timestamp at time zone v_tz;
  v_to := (v_day + 1)::timestamp at time zone v_tz;
  return jsonb_build_object(
    'day', v_day, 'tz', v_tz,
    'points', coalesce((
      select jsonb_agg(x order by x->>'at') from (
        select jsonb_build_object('kind', 'payment', 'at', p.collected_at, 'customer', c.name, 'amount', p.amount,
                                  'method', p.method, 'lat', g.lat, 'lng', g.lng) x
          from payments p join customers c on c.id = p.customer_id
          left join payment_geo g on g.payment_id = p.id
         where p.route_id = r.id and p.collected_at >= v_from and p.collected_at < v_to
        union all
        select jsonb_build_object('kind', 'visit', 'at', v.visited_at, 'customer', c.name, 'result', v.result,
                                  'lat', v.gps_lat, 'lng', v.gps_lng)
          from visits v join customers c on c.id = v.customer_id
         where v.route_id = r.id and v.visited_at >= v_from and v.visited_at < v_to
      ) s), '[]'::jsonb)
  );
end $$;

-- FUNCTION: routes_admin(uuid)
CREATE FUNCTION public.routes_admin(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not (is_branch_manager(p_branch) or exists (select 1 from branches b where b.id = p_branch and street_org(b.org_id) and org_delegate_can(b.org_id, 'routes.assign'))) then raise exception 'Sin permiso'; end if;
  return jsonb_build_object(
    'routes', (select coalesce(jsonb_agg(jsonb_build_object(
                 'id', r.id, 'name', r.name, 'collector_id', r.collector_id, 'active', r.is_active,
                 'collector', (select full_name from profiles where id = r.collector_id),
                 'customers', (select count(*) from customers c where c.route_id = r.id and c.deleted_at is null))
               order by r.name), '[]'::jsonb)
                 from collection_routes r where r.branch_id = p_branch and r.deleted_at is null),
    -- Cobradores de la sucursal, y el administrador que activó el rol Cobrador en "Mis roles"
    'collectors', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.full_name) order by p.full_name), '[]'::jsonb)
                     from profiles p
                    where p.is_active and (
                      exists (select 1 from memberships m
                               where m.user_id = p.id and m.branch_id = p_branch and m.role in ('collector','delivery') and m.is_active and m.deleted_at is null)
                      or exists (select 1 from memberships m join branches b on b.id = p_branch and b.org_id = m.org_id
                                  where m.user_id = p.id and m.role = 'owner' and 'collector' = any(m.extra_roles) and m.is_active and m.deleted_at is null))),
    'customers', (select coalesce(jsonb_agg(jsonb_build_object(
                    'id', c.id, 'name', c.name, 'address', c.address, 'route_id', c.route_id,
                    'balance', customer_open_balance(c.id)) order by c.name), '[]'::jsonb)
                    from customers c where c.branch_id = p_branch and not c.is_walk_in and c.deleted_at is null)
  );
end $$;

-- FUNCTION: save_route(uuid, uuid, text, uuid, boolean)
CREATE FUNCTION public.save_route(p_id uuid, p_branch uuid, p_name text, p_collector uuid, p_active boolean DEFAULT true) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_id uuid; b branches%rowtype; v_old uuid;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not (is_org_owner(b.org_id) or org_delegate_can(b.org_id, 'routes.assign') or (is_branch_manager(b.id) and not street_org(b.org_id))) then raise exception 'Sin permiso'; end if;
  if not org_writable(b.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'Indique el nombre'; end if;
  if p_id is null then
    -- Cobranza en calle: la ruta viene con el cobrador (se crea al darlo de alta)
    if street_org(b.org_id) then raise exception 'STREET_ROUTE_WITH_COLLECTOR'; end if;
    insert into collection_routes (branch_id, name, collector_id, is_active, created_by)
    values (b.id, trim(p_name), p_collector, p_active, auth.uid()) returning id into v_id;
  else
    -- La ruta (con sus clientes) se puede entregar a otro cobrador
    select collector_id into v_old from collection_routes where id = p_id and branch_id = b.id and deleted_at is null;
    update collection_routes set name = trim(p_name), collector_id = p_collector, is_active = p_active
     where id = p_id and branch_id = b.id and deleted_at is null returning id into v_id;
    if v_id is null then raise exception 'Ruta inexistente'; end if;
    -- Si el administrador entregó su única ruta, su perfil de Cobrador queda apagado
    if street_org(b.org_id) and v_old is not null and v_old is distinct from p_collector
       and not exists (select 1 from collection_routes x where x.org_id = b.org_id and x.collector_id = v_old and x.deleted_at is null) then
      update memberships set extra_roles = array_remove(extra_roles, 'collector')
       where org_id = b.org_id and role = 'owner' and user_id = v_old;
    end if;
  end if;
  return v_id;
end $$;

-- FUNCTION: set_customer_route(uuid, uuid)
CREATE FUNCTION public.set_customer_route(p_customer uuid, p_route uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c customers%rowtype;
begin
  select * into c from customers where id = p_customer and deleted_at is null;
  if not found or not is_branch_manager(c.branch_id) then raise exception 'Sin permiso'; end if;
  if p_route is not null and not exists (select 1 from collection_routes where id = p_route and branch_id = c.branch_id and deleted_at is null) then
    raise exception 'La ruta no es de esta sucursal';
  end if;
  if c.route_id is not null and p_route is distinct from c.route_id and street_org(c.org_id) then raise exception 'ROUTE_LOCKED'; end if;
  update customers set route_id = p_route where id = c.id;
end $$;

-- FUNCTION: set_loan_policy(uuid, jsonb)
CREATE FUNCTION public.set_loan_policy(p_org uuid, p_policy jsonb) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare k text; v numeric; clean jsonb := '{}'::jsonb;
begin
  if not is_org_owner(p_org) then raise exception 'Solo el administrador cambia las reglas de préstamos'; end if;
  foreach k in array array['interest_default','interest_min','interest_max','max_amount_customer','max_active_loans_customer',
                           'max_installments','max_customers_collector','max_daily_lent_collector',
                           'late_daily','late_weekly','late_biweekly','late_monthly','route_float'] loop
    if p_policy ? k then
      v := (p_policy->>k)::numeric;
      if v is null or v < 0 or v > 100000000 then raise exception 'LOAN_POLICY_INVALID'; end if;
      clean := clean || jsonb_build_object(k, v);
    end if;
  end loop;
  clean := (loan_policy(p_org) || clean);
  if (clean->>'interest_min')::numeric > (clean->>'interest_default')::numeric
     or (clean->>'interest_default')::numeric > (clean->>'interest_max')::numeric
     or (clean->>'interest_max')::numeric > 500
     or (clean->>'max_installments')::numeric not between 1 and 120 then
    raise exception 'LOAN_POLICY_INVALID';
  end if;
  perform set_config('veltrix.billing', 'on', true);
  update organizations set loan_policy = clean where id = p_org;
  perform set_config('veltrix.billing', 'off', true);
  return clean;
end $$;

-- FUNCTION: street_decide_request(uuid, boolean, text)
CREATE FUNCTION public.street_decide_request(p_id uuid, p_approve boolean, p_note text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r record;
begin
  if not staff_can('street') then raise exception 'PERM_DENIED'; end if;
  select * into r from street_requests where id = p_id and status = 'pending' for update;
  if not found then raise exception 'STREET_NOT_FOUND'; end if;
  update street_requests set status = case when p_approve then 'approved' else 'rejected' end, note = p_note,
         decided_by = auth.uid(), decided_at = now() where id = p_id;
  if p_approve then update organizations set street_collectors = street_collectors + r.extra where id = r.org_id; end if;
end $$;

-- FUNCTION: street_first_route(uuid)
CREATE FUNCTION public.street_first_route(p_org uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_owner uuid; v_branch uuid;
begin
  begin
    if not street_org(p_org) then return; end if;
    if not exists (select 1 from organizations where id = p_org and created_at > now() - interval '1 day') then return; end if;
    if exists (select 1 from collection_routes where org_id = p_org and deleted_at is null) then return; end if;
    select user_id into v_owner from memberships where org_id = p_org and role = 'owner' and is_active and deleted_at is null order by created_at limit 1;
    select id into v_branch from branches where org_id = p_org and deleted_at is null order by created_at limit 1;
    if v_owner is null or v_branch is null then return; end if;
    update memberships set extra_roles = array(select distinct unnest(coalesce(extra_roles, '{}') || '{collector}'::app_role[]))
     where org_id = p_org and role = 'owner' and user_id = v_owner;
    -- Nombre por número: sigue siendo claro cuando la ruta se entrega a otro cobrador
    insert into collection_routes (branch_id, name, collector_id, is_active, created_by)
    values (v_branch, 'Ruta 1', v_owner, true, v_owner);
  exception when others then
    null;
  end;
end $$;

-- FUNCTION: street_first_route_trg()
CREATE FUNCTION public.street_first_route_trg() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  -- Cada tabla tiene su propia condición: "role" solo existe en memberships
  if tg_table_name = 'memberships' then
    if new.role <> 'owner' then return new; end if;
  end if;
  perform street_first_route(new.org_id);
  return new;
end $$;

-- FUNCTION: street_org(uuid)
CREATE FUNCTION public.street_org(p_org uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$ select exists (select 1 from organizations where id = p_org and street_collectors is not null); $$;

-- FUNCTION: street_reconcile_supervisors(uuid)
CREATE FUNCTION public.street_reconcile_supervisors(p_org uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare extra int;
begin
  if not street_org(p_org) then return; end if;
  select greatest(count(*) - street_supervisors_allowed(p_org), 0) into extra from memberships
   where org_id = p_org and role = 'supervisor' and is_active and deleted_at is null;
  if extra > 0 then
    update memberships set is_active = false
     where id in (select id from memberships where org_id = p_org and role = 'supervisor' and is_active and deleted_at is null
                   order by created_at desc limit extra);
  end if;
end $$;

-- FUNCTION: street_request_collectors(uuid, integer)
CREATE FUNCTION public.street_request_collectors(p_org uuid, p_extra integer) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not exists (select 1 from memberships m where m.org_id = p_org and m.user_id = auth.uid() and m.role = 'owner' and m.is_active and m.deleted_at is null) then
    raise exception 'PERM_DENIED'; end if;
  if not exists (select 1 from organizations where id = p_org and street_collectors is not null) then raise exception 'STREET_NOT_APPLICABLE'; end if;
  if p_extra is null or p_extra not between 1 and 500 then raise exception 'STREET_INVALID'; end if;
  if exists (select 1 from street_requests where org_id = p_org and status = 'pending') then raise exception 'STREET_PENDING'; end if;
  insert into street_requests(org_id, extra) values (p_org, p_extra);
end $$;

-- FUNCTION: street_route_for_collector()
CREATE FUNCTION public.street_route_for_collector() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_branch uuid; v_name text;
begin
  if new.role <> 'collector' or not new.is_active or new.deleted_at is not null or not street_org(new.org_id) then return new; end if;
  if exists (select 1 from collection_routes r where r.org_id = new.org_id and r.collector_id = new.user_id and r.deleted_at is null) then return new; end if;
  v_branch := coalesce(new.branch_id, (select id from branches where org_id = new.org_id and deleted_at is null order by created_at limit 1));
  if v_branch is null then return new; end if;
  select coalesce(nullif(trim(full_name), ''), 'Cobrador') into v_name from profiles where id = new.user_id;
  insert into collection_routes (branch_id, name, collector_id, is_active, created_by)
  values (v_branch, 'Ruta ' || coalesce(v_name, 'Cobrador'), new.user_id, true, auth.uid());
  return new;
end $$;

-- FUNCTION: street_route_limit()
CREATE FUNCTION public.street_route_limit() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare sc int; v_org uuid;
begin
  if new.deleted_at is not null or not new.is_active then return new; end if;
  if tg_op = 'UPDATE' and old.deleted_at is null and old.is_active then return new; end if;
  v_org := coalesce(new.org_id, (select org_id from branches where id = new.branch_id));
  select street_collectors into sc from organizations where id = v_org;
  if sc is null then return new; end if;
  if street_routes_used(v_org, new.id) + 1 > sc then raise exception 'STREET_COLLECTORS_LIMIT:%', sc; end if;
  return new;
end $$;

-- FUNCTION: street_routes_used(uuid, uuid)
CREATE FUNCTION public.street_routes_used(p_org uuid, p_except uuid DEFAULT NULL::uuid) RETURNS integer
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select count(*)::int from collection_routes r
   where r.org_id = p_org and r.deleted_at is null and r.is_active and r.id is distinct from p_except;
$$;

-- FUNCTION: street_supervisors_allowed(uuid)
CREATE FUNCTION public.street_supervisors_allowed(p_org uuid) RETURNS integer
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce((select greatest(1, ceil(o.street_collectors::numeric / sp.collectors_per_supervisor))::int
                     from organizations o, street_plan sp
                    where o.id = p_org and sp.id and o.street_collectors is not null), 0);
$$;

-- FUNCTION: street_workers_in_branch(uuid, uuid)
CREATE FUNCTION public.street_workers_in_branch(p_org uuid, p_branch uuid) RETURNS integer
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select count(*)::int from memberships m
   where m.org_id = p_org and m.role = 'collector' and m.is_active and m.deleted_at is null and m.branch_id is not distinct from p_branch
     and not exists (select 1 from memberships o where o.org_id = p_org and o.user_id = m.user_id and o.role = 'owner' and o.is_active and o.deleted_at is null);
$$;

-- FUNCTION: sup_collector_rated(uuid)
CREATE FUNCTION public.sup_collector_rated(p_route uuid) RETURNS boolean
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes;
begin
  r := _sup_route(p_route);
  return exists (select 1 from collector_ratings where collector_id = r.collector_id and period = date_trunc('month', branch_today(r.branch_id))::date);
end $$;

-- FUNCTION: sup_create_loan(uuid, uuid, numeric, numeric, integer, integer, date, text, uuid)
CREATE FUNCTION public.sup_create_loan(p_route uuid, p_customer uuid, p_principal numeric, p_interest numeric, p_count integer, p_every_days integer, p_first_due date, p_notes text, p_offline_uuid uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes; res jsonb;
begin
  r := _sup_active(p_route);
  if not has_perm('loans.create', r.branch_id) then raise exception 'LOAN_NO_PERMISSION'; end if;
  res := create_street_loan_v2(p_route, p_customer, p_principal, p_interest, p_count, p_every_days, p_first_due, p_notes, p_offline_uuid);
  perform _sup_note(p_route, 'Registró un préstamo de ' || p_principal || ' a ' || coalesce((select name from customers where id = p_customer), ''));
  return res;
end $$;

-- FUNCTION: sup_delete_credit(uuid, uuid)
CREATE FUNCTION public.sup_delete_credit(p_route uuid, p_order uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes;
begin
  r := _sup_active(p_route);
  if not is_org_owner(r.org_id) and not has_perm('collector.delete_credits', r.branch_id) then raise exception 'LOAN_NO_PERMISSION'; end if;
  if not exists (select 1 from loans where order_id = p_order and route_id = r.id) then raise exception 'Préstamo inexistente'; end if;
  perform collector_delete_credit(p_order);
  perform _sup_note(p_route, 'Borró un crédito');
end $$;

-- FUNCTION: sup_delete_customer(uuid, uuid)
CREATE FUNCTION public.sup_delete_customer(p_route uuid, p_customer uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes; v_name text;
begin
  r := _sup_active(p_route);
  if not is_org_owner(r.org_id) and not has_perm('collector.delete_customers', r.branch_id) then raise exception 'LOAN_NO_PERMISSION'; end if;
  select name into v_name from customers where id = p_customer and route_id = r.id and deleted_at is null;
  if v_name is null then raise exception 'Sin permiso'; end if;
  perform collector_delete_customer(p_customer);
  perform _sup_note(p_route, 'Borró al cliente ' || v_name);
end $$;

-- FUNCTION: sup_expense(uuid, numeric, text, uuid)
CREATE FUNCTION public.sup_expense(p_route uuid, p_amount numeric, p_description text, p_offline_uuid uuid DEFAULT NULL::uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes; v_id uuid; v_cur char(3);
begin
  r := _sup_active(p_route);
  if not has_perm('collector.expenses', r.branch_id) then raise exception 'LOAN_NO_PERMISSION'; end if;
  perform assert_route_open(r.id);
  if p_offline_uuid is not null then
    select id into v_id from cash_movements where offline_uuid = p_offline_uuid;
    if v_id is not null then return v_id; end if;
  end if;
  if not org_writable(r.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Monto inválido'; end if;
  if coalesce(trim(p_description), '') = '' then raise exception 'Indique el motivo'; end if;
  select base_currency into v_cur from companies where id = r.company_id;
  insert into cash_movements (branch_id, type, amount, currency, route_id, description, created_by, offline_uuid)
  values (r.branch_id, 'expense', round(p_amount, 2), v_cur, r.id, trim(p_description), auth.uid(), p_offline_uuid)
  returning id into v_id;
  perform _sup_note(p_route, 'Registró un gasto de ' || round(p_amount, 2) || ': ' || trim(p_description));
  return v_id;
end $$;

-- FUNCTION: sup_finish(uuid)
CREATE FUNCTION public.sup_finish(p_route uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes; v uuid; s route_supervisions; body text; l record; who text; tz text;
begin
  r := _sup_route(p_route);
  if r.supervisor_id is distinct from auth.uid() then raise exception 'PERM_DENIED'; end if;
  select timezone into tz from branches where id = r.branch_id;
  if exists (select 1 from route_notices n where n.route_id = r.id and n.kind = 'report'
               and (n.created_at at time zone coalesce(tz, 'UTC'))::date = (now() at time zone coalesce(tz, 'UTC'))::date) then
    raise exception 'REPORT_ALREADY_SENT';
  end if;
  select * into s from route_supervisions where route_id = p_route and supervisor_id = auth.uid() and ended_at is null order by started_at desc limit 1;
  if not found then raise exception 'SUPERVISION_NOT_STARTED'; end if;
  select full_name into who from profiles where id = auth.uid();
  body := 'Ruta supervisada: ' || r.name || E'\nSupervisor: ' || coalesce(who, '—') || E'\nCobrador: ' || coalesce((select full_name from profiles where id = r.collector_id), '—')
          || E'\nInicio: ' || to_char(s.started_at at time zone coalesce(tz, 'UTC'), 'DD/MM HH24:MI') || '  Fin: ' || to_char(now() at time zone coalesce(tz, 'UTC'), 'DD/MM HH24:MI') || E'\n';
  for l in select * from route_supervision_log where supervision_id = s.id and action not in ('start', 'rate_customer') order by at loop
    body := body || E'\n' || to_char(l.at at time zone coalesce(tz, 'UTC'), 'HH24:MI') || ' · ' || case l.action
      when 'lock' then 'Bloqueó las acciones del cobrador'
      when 'unlock' then 'Desbloqueó al cobrador'
      when 'update_phone' then 'Actualizó teléfono de ' || coalesce(l.detail->>'customer', '')
      when 'update_location' then 'Actualizó ubicación de ' || coalesce(l.detail->>'customer', '')
      when 'verify_customer' then 'Verificó al cliente ' || coalesce(l.detail->>'customer', '')
      when 'verify_credit' then 'Verificó montos de ' || coalesce(l.detail->>'customer', '')
      when 'rate_customer' then 'Calificó a ' || coalesce(l.detail->>'customer', '') || ' (' || coalesce(l.detail->>'score', '') || '/5)'
      when 'rate_collector' then 'Calificó al cobrador (' || coalesce(l.detail->>'score', '') || '/5)'
      when 'liquidate' then 'Liquidó la ruta ' || coalesce(l.detail->>'text', '')
      when 'invest' then 'Inversión ' || coalesce(l.detail->>'text', '')
      when 'note' then 'Nota: ' || coalesce(l.detail->>'text', '')
      when 'other' then coalesce(l.detail->>'text', 'Otra acción')
      else l.action end;
  end loop;
  body := body || E'\n\nResumen de la supervisión:' ||
    E'\n- Cuotas cobradas: ' || coalesce((select count(distinct pa.installment_id) from payments p join payment_allocations pa on pa.payment_id = p.id where p.route_id = r.id and p.collected_at >= s.started_at), 0)
      || ' por ' || coalesce((select round(sum(pa.amount), 2) from payments p join payment_allocations pa on pa.payment_id = p.id where p.route_id = r.id and p.collected_at >= s.started_at), 0) ||
    E'\n- Montos verificados: ' || (select count(*) from route_supervision_log x where x.supervision_id = s.id and x.action = 'verify_credit') ||
    E'\n- Clientes verificados: ' || (select count(*) from route_supervision_log x where x.supervision_id = s.id and x.action = 'verify_customer') ||
    E'\n- Clientes calificados: ' || (select count(distinct x.customer_id) from customer_sup_ratings x where x.supervision_id = s.id) ||
    E'\n- Clientes puestos al día: ' || coalesce((
      select count(*) || case when count(*) > 0 then ' ('|| string_agg(nm, ', ') || ')' else '' end from (
        select c.name nm from customers c
         where c.route_id = r.id and c.deleted_at is null
           and exists (select 1 from payments p where p.customer_id = c.id and p.route_id = r.id and p.collected_at >= s.started_at)
           and not exists (select 1 from installments i join orders o on o.id = i.order_id
                            where o.customer_id = c.id and o.status = 'confirmed' and i.due_date <= branch_today(r.branch_id)
                              and i.amount - installment_paid(i.id) > 0.004)
         order by c.name limit 40) q), '0');
  if exists (select 1 from customer_sup_ratings where supervision_id = s.id) then
    body := body || E'\n\nCalificación de clientes (dada por el supervisor):';
    for l in select distinct on (x.customer_id) x.customer_id, x.rating, (select name from customers where id = x.customer_id) as cname
               from customer_sup_ratings x where x.supervision_id = s.id order by x.customer_id, x.at desc loop
      body := body || E'\n- ' || coalesce(l.cname, '—') || ': ' || sup_rating_label(l.rating);
    end loop;
  end if;
  insert into route_notices (org_id, route_id, kind, body, created_by) values (r.org_id, r.id, 'report', left(body, 8000), auth.uid());
  update route_supervisions set ended_at = now() where id = s.id;
end $$;

-- FUNCTION: sup_fund_invest(uuid, numeric, text)
CREATE FUNCTION public.sup_fund_invest(p_route uuid, p_amount numeric, p_note text DEFAULT NULL::text) RETURNS numeric
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes; res numeric;
begin
  r := _sup_active(p_route);
  if not has_perm('routes.invest', r.branch_id) then raise exception 'ROUTE_NO_PERMISSION'; end if;
  res := route_fund_move(p_route, 'investment', p_amount, p_note);
  perform _sup_note(p_route, 'Registró una inversión de ' || p_amount);
  return res;
end $$;

-- FUNCTION: sup_log(uuid, text, jsonb)
CREATE FUNCTION public.sup_log(p_route uuid, p_action text, p_detail jsonb DEFAULT '{}'::jsonb) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes; v uuid;
begin
  r := _sup_route(p_route);
  if p_action not in ('liquidate', 'verify_customer', 'verify_credit', 'rate_customer', 'rate_collector', 'note', 'invest', 'other') then raise exception 'Acción inválida'; end if;
  v := _sup_open(p_route);
  insert into route_supervision_log (supervision_id, org_id, route_id, supervisor_id, action, detail)
  values (v, r.org_id, r.id, auth.uid(), p_action, coalesce(p_detail, '{}'::jsonb));
end $$;

-- FUNCTION: sup_my_routes()
CREATE FUNCTION public.sup_my_routes() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'name', r.name, 'collector', p.full_name, 'locked', r.locked_by is not null,
      'currency', (select base_currency from companies where id = r.company_id),
      'customers', (select count(*) from customers c where c.route_id = r.id and c.deleted_at is null),
      'balance', route_fund_balance(r.id),
      'supervising', exists (select 1 from route_supervisions s where s.route_id = r.id and s.supervisor_id = auth.uid() and s.ended_at is null))
    order by r.name), '[]'::jsonb)
  from collection_routes r left join profiles p on p.id = r.collector_id
  where (r.supervisor_id = auth.uid() or is_org_manager(r.org_id)) and r.is_active and r.deleted_at is null;
$$;

-- FUNCTION: sup_rate_collector(uuid, jsonb, text)
CREATE FUNCTION public.sup_rate_collector(p_route uuid, p_scores jsonb, p_notes text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes; k text; v int; v_period date;
begin
  r := _sup_route(p_route);
  if r.collector_id is null then raise exception 'ROUTE_NO_COLLECTOR'; end if;
  if r.supervisor_id is distinct from auth.uid() then raise exception 'PERM_DENIED'; end if;
  if not has_perm('collectors.rate', r.branch_id) then raise exception 'PERM_DENIED'; end if;
  perform _sup_open(p_route);
  foreach k in array array['overall','punctuality','temperament','efficiency','responsibility','communication','condition','vehicle_care'] loop
    v := (p_scores->>k)::int;
    if v is null or v not between 1 and 5 then raise exception 'RATING_INVALID'; end if;
  end loop;
  v_period := date_trunc('month', branch_today(r.branch_id))::date;
  if exists (select 1 from collector_ratings where collector_id = r.collector_id and period = v_period) then
    raise exception 'RATING_ALREADY_THIS_MONTH';
  end if;
  insert into collector_ratings (org_id, route_id, collector_id, rated_by, period, overall, punctuality, temperament, efficiency, responsibility, communication, condition, vehicle_care, notes)
  values (r.org_id, r.id, r.collector_id, auth.uid(), v_period, (p_scores->>'overall')::int, (p_scores->>'punctuality')::int, (p_scores->>'temperament')::int,
          (p_scores->>'efficiency')::int, (p_scores->>'responsibility')::int, (p_scores->>'communication')::int, (p_scores->>'condition')::int,
          (p_scores->>'vehicle_care')::int, nullif(trim(coalesce(p_notes, '')), ''));
  perform sup_log(p_route, 'rate_collector', jsonb_build_object('score', (p_scores->>'overall')::int));
end $$;

-- FUNCTION: sup_rate_customer(uuid, uuid, text)
CREATE FUNCTION public.sup_rate_customer(p_route uuid, p_customer uuid, p_rating text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes; v uuid; c customers;
begin
  r := _sup_route(p_route);
  select * into c from customers where id = p_customer and route_id = r.id and deleted_at is null;
  if not found then raise exception 'PERM_DENIED'; end if;
  if p_rating not in ('excellent','good','bad','clavo','volado','suspicious') then raise exception 'RATING_INVALID'; end if;
  v := _sup_open(p_route);
  insert into customer_sup_ratings (org_id, customer_id, route_id, supervision_id, supervisor_id, rating)
  values (r.org_id, c.id, r.id, v, auth.uid(), p_rating);
  insert into route_supervision_log (supervision_id, org_id, route_id, supervisor_id, action, detail)
  values (v, r.org_id, r.id, auth.uid(), 'rate_customer', jsonb_build_object('customer', c.name, 'rating', p_rating));
end $$;

-- FUNCTION: sup_rating_label(text)
CREATE FUNCTION public.sup_rating_label(p text) RETURNS text
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case p when 'excellent' then 'Excelente' when 'good' then 'Bueno' when 'bad' then 'Malo' when 'clavo' then 'Clavo'
                when 'volado' then 'Volado' when 'suspicious' then 'Sospechoso' else p end;
$$;

-- FUNCTION: sup_register_payment(uuid, uuid, public.payment_method, numeric, text, uuid, uuid)
CREATE FUNCTION public.sup_register_payment(p_route uuid, p_customer uuid, p_method public.payment_method, p_amount numeric, p_kind text, p_order uuid DEFAULT NULL::uuid, p_offline_uuid uuid DEFAULT NULL::uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes; c customers%rowtype; v_sup uuid; v_id uuid; v_left numeric; v_bal numeric; v_take numeric;
        v_cur char(3); v_r record; v_custody custody_status;
begin
  r := _sup_route(p_route);
  if r.supervisor_id = auth.uid() then v_sup := _sup_open(p_route); end if;
  if p_kind = 'installment' then
    if not has_perm('payments.record_installment', r.branch_id) then raise exception 'LOAN_NO_PERMISSION'; end if;
  elsif p_kind = 'partial' then
    if not has_perm('payments.record_partial', r.branch_id) then raise exception 'LOAN_NO_PERMISSION'; end if;
  else raise exception 'Tipo de cobro inválido'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Monto inválido'; end if;
  if p_offline_uuid is not null then
    select id into v_id from payments where offline_uuid = p_offline_uuid;
    if v_id is not null then return v_id; end if;
  end if;
  select * into c from customers where id = p_customer and deleted_at is null and route_id = r.id;
  if not found then raise exception 'Cliente inexistente'; end if;
  if not org_writable(c.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  v_custody := case when p_method <> 'cash' then 'direct_to_account' else 'in_collector_hands' end;
  select base_currency into v_cur from companies where id = c.company_id;
  insert into payments (branch_id, customer_id, origin_type, route_id, collected_by, method, amount, currency, custody_status, offline_uuid, collected_at)
  values (c.branch_id, c.id, 'field_route', r.id, auth.uid(), p_method, p_amount, v_cur, v_custody, p_offline_uuid, now())
  returning id into v_id;
  v_left := p_amount;
  for v_r in
    select i.id, i.amount from installments i join orders o on o.id = i.order_id
     where o.customer_id = c.id and o.status = 'confirmed' and o.approval_status in ('auto_approved','approved')
       and (p_order is null or o.id = p_order)
     order by i.due_date, o.created_at, i.number for update of i
  loop
    exit when v_left <= 0;
    v_bal := v_r.amount - installment_paid(v_r.id);
    continue when v_bal <= 0;
    v_take := least(v_left, v_bal);
    insert into payment_allocations (payment_id, installment_id, amount) values (v_id, v_r.id, v_take);
    v_left := v_left - v_take;
  end loop;
  if v_left > 0 then raise exception 'El monto excede la deuda pendiente en % (no se registró nada)', v_left; end if;
  if v_sup is not null then
  insert into route_supervision_log (supervision_id, org_id, route_id, supervisor_id, action, detail)
  values (v_sup, r.org_id, r.id, auth.uid(), 'other',
          jsonb_build_object('text', case p_kind when 'partial' then 'Registró un abono de ' else 'Registró un cobro de ' end || p_amount || ' a ' || c.name));
  end if;
  return v_id;
end $$;

-- FUNCTION: sup_reports()
CREATE FUNCTION public.sup_reports() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select jsonb_build_object(
    'sent', coalesce((select jsonb_agg(jsonb_build_object('id', n.id, 'at', n.created_at, 'route', r.name, 'body', n.body) order by n.created_at desc)
                        from (select * from route_notices where kind = 'report' and created_by = auth.uid() order by created_at desc limit 60) n
                        join collection_routes r on r.id = n.route_id), '[]'::jsonb),
    'received', coalesce((select jsonb_agg(jsonb_build_object('id', n.id, 'at', n.created_at, 'route', r.name, 'body', n.body, 'kind', n.kind) order by n.created_at desc)
                        from (select x.* from route_notices x join collection_routes rr on rr.id = x.route_id
                               where rr.supervisor_id = auth.uid() and x.kind in ('message', 'report') and x.created_by is distinct from auth.uid()
                               order by x.created_at desc limit 60) n
                        join collection_routes r on r.id = n.route_id), '[]'::jsonb));
$$;

-- FUNCTION: sup_reports_sent_today()
CREATE FUNCTION public.sup_reports_sent_today() RETURNS uuid[]
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(array_agg(r.id), '{}') from collection_routes r
   where r.deleted_at is null and r.is_active
     and (r.supervisor_id = auth.uid() or is_org_manager(r.org_id) or is_org_owner(r.org_id))
     and exists (select 1 from route_notices n where n.route_id = r.id and n.kind = 'report'
                  and n.created_at >= (branch_today(r.branch_id)::timestamp at time zone coalesce((select timezone from branches where id = r.branch_id), 'UTC')));
$$;

-- FUNCTION: sup_reports_team()
CREATE FUNCTION public.sup_reports_team() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object('id', n.id, 'at', n.created_at, 'route', r.name, 'body', n.body,
           'author', (select full_name from profiles where id = n.created_by)) order by n.created_at desc), '[]'::jsonb)
    from (select x.* from route_notices x where x.kind = 'report' and org_delegate_can(x.org_id, 'reports.supervisors')
           order by x.created_at desc limit 100) n
    join collection_routes r on r.id = n.route_id;
$$;

-- FUNCTION: sup_route_detail(uuid)
CREATE FUNCTION public.sup_route_detail(p_route uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes;
begin
  r := _sup_route(p_route);
  return jsonb_build_object(
    'id', r.id, 'name', r.name, 'locked', r.locked_by is not null, 'branch_id', r.branch_id,
    'collector', (select full_name from profiles where id = r.collector_id),
    'currency', (select base_currency from companies where id = r.company_id),
    'balance', route_fund_balance(r.id), 'period', route_period(r.id),
    'portfolio', coalesce((select sum(i.amount - installment_paid(i.id)) from installments i join orders o on o.id = i.order_id
                             join customers c on c.id = o.customer_id
                            where c.route_id = r.id and o.status = 'confirmed' and o.approval_status in ('approved', 'auto_approved')), 0),
    'liquidations', route_liquidations_list(r.id, 5),
    'can_liquidate', has_perm('routes.liquidate', r.branch_id), 'can_lock', has_perm('collectors.lock', r.branch_id), 'can_report', r.supervisor_id = auth.uid(),
    'org_id', r.org_id, 'today', branch_today(r.branch_id),
    'can_customers', has_perm('loans.customers', r.branch_id),
    'can_delete_installments', has_perm('collector.delete_installments', r.branch_id),
    'can_invest', has_perm('routes.invest', r.branch_id), 'can_delete_expenses', has_perm('collector.delete_expenses', r.branch_id), 'can_loan', has_perm('loans.create', r.branch_id), 'can_interest', has_perm('loans.interest', r.branch_id), 'can_expenses', has_perm('collector.expenses', r.branch_id), 'can_delete_credits', has_perm('collector.delete_credits', r.branch_id), 'can_delete_customers', has_perm('collector.delete_customers', r.branch_id), 'policy', loan_policy(r.org_id), 'max_loan', coalesce((r.permissions->>'max_loan')::numeric, 0), 'can_record_installment', has_perm('payments.record_installment', r.branch_id), 'can_record_partial', has_perm('payments.record_partial', r.branch_id),
    'supervising', exists (select 1 from route_supervisions s where s.route_id = r.id and s.supervisor_id = auth.uid() and s.ended_at is null),
    'customers', coalesce((select jsonb_agg(jsonb_build_object(
        'id', c.id, 'name', c.name, 'phone', c.phone, 'address', c.address, 'tax_id', c.tax_id, 'lat', c.gps_lat, 'lng', c.gps_lng,
        'rating', customer_rating(c.id), 'balance', customer_open_balance(c.id), 'overdue', customer_overdue(c.id),
        'due_today', (select coalesce(sum(i.amount - installment_paid(i.id)), 0) from installments i join orders o on o.id = i.order_id
                       where o.customer_id = c.id and o.status = 'confirmed' and o.approval_status in ('auto_approved','approved')
                         and i.due_date = branch_today(c.branch_id)),
        'next_due', (select min(i.due_date) from installments i join orders o on o.id = i.order_id
                      where o.customer_id = c.id and o.status = 'confirmed' and o.approval_status in ('auto_approved','approved')
                        and i.amount - installment_paid(i.id) > 0),
        'paid_today', exists (select 1 from payments p2 where p2.customer_id = c.id and p2.route_id = r.id and p2.amount > 0 and p2.reverses_payment_id is null
                              and (p2.collected_at at time zone (select timezone from branches where id = r.branch_id))::date = branch_today(r.branch_id)),
        'visited_today', exists (select 1 from visits v where v.customer_id = c.id and v.route_id = r.id
                                  and (v.visited_at at time zone (select timezone from branches where id = r.branch_id))::date = branch_today(r.branch_id)),
        'last_visit', (select jsonb_build_object('at', v.visited_at, 'result', v.result, 'notes', v.notes, 'promise_date', v.promise_date, 'promise_amount', v.promise_amount)
                         from visits v where v.customer_id = c.id order by v.visited_at desc limit 1),
        'credits', customer_credit_cards(c.id),
        'sup_rating', (select s.rating from customer_sup_ratings s where s.customer_id = c.id order by s.at desc limit 1)) order by c.name)
      from customers c where c.route_id = r.id and c.deleted_at is null), '[]'::jsonb));
end $$;

-- FUNCTION: sup_route_info(uuid)
CREATE FUNCTION public.sup_route_info(p_route uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes;
begin
  r := _sup_route(p_route);
  return jsonb_build_object(
    'split', route_freq_split(r.id, r.collector_id),
    'today', branch_today(r.branch_id),
    'commission_pct', coalesce((r.permissions->>'commission_pct')::numeric, 3));
end $$;

-- FUNCTION: sup_set_lock(uuid, boolean)
CREATE FUNCTION public.sup_set_lock(p_route uuid, p_lock boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes; v uuid; who text;
begin
  r := _sup_route(p_route);
  if not is_org_owner(r.org_id) and not has_perm('collectors.lock', r.branch_id) then raise exception 'LOAN_NO_PERMISSION'; end if;
  update collection_routes set locked_by = case when p_lock then auth.uid() else null end,
         locked_at = case when p_lock then now() else null end where id = r.id;
  if r.supervisor_id = auth.uid() then
    v := _sup_open(p_route);
    insert into route_supervision_log (supervision_id, org_id, route_id, supervisor_id, action)
    values (v, r.org_id, r.id, auth.uid(), case when p_lock then 'lock' else 'unlock' end);
    who := 'el supervisor';
  elsif is_org_manager(r.org_id) then who := 'el gerente';
  else who := 'el administrador'; end if;
  insert into route_notices (org_id, route_id, kind, body, created_by)
  values (r.org_id, r.id, case when p_lock then 'lock' else 'unlock' end,
          case when p_lock then 'Su ruta fue bloqueada por ' || who || ': solo puede consultar hasta que la desbloquee.' else 'Su ruta fue desbloqueada: ya puede trabajar con normalidad.' end, auth.uid());
end $$;

-- FUNCTION: sup_update_customer(uuid, uuid, text, numeric, numeric)
CREATE FUNCTION public.sup_update_customer(p_route uuid, p_customer uuid, p_phone text, p_lat numeric, p_lng numeric) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes; v uuid; c customers%rowtype;
begin
  r := _sup_route(p_route);
  select * into c from customers where id = p_customer and route_id = r.id and deleted_at is null;
  if not found then raise exception 'Cliente inexistente'; end if;
  v := _sup_open(p_route);
  if p_phone is not null and trim(p_phone) <> '' and p_phone is distinct from c.phone then
    update customers set phone = trim(p_phone) where id = c.id;
    insert into route_supervision_log (supervision_id, org_id, route_id, supervisor_id, action, detail)
    values (v, r.org_id, r.id, auth.uid(), 'update_phone', jsonb_build_object('customer', c.name, 'from', c.phone, 'to', trim(p_phone)));
  end if;
  if p_lat is not null and p_lng is not null and p_lat between -90 and 90 and p_lng between -180 and 180 then
    update customers set gps_lat = round(p_lat, 6), gps_lng = round(p_lng, 6) where id = c.id;
    insert into route_supervision_log (supervision_id, org_id, route_id, supervisor_id, action, detail)
    values (v, r.org_id, r.id, auth.uid(), 'update_location', jsonb_build_object('customer', c.name));
  end if;
end $$;

-- FUNCTION: supervisor_board()
CREATE FUNCTION public.supervisor_board() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  with br as (
    select b.id, b.name, b.org_id, c.legal_name as company, c.base_currency as currency
      from branches b join companies c on c.id = b.company_id
     where b.deleted_at is null
       and exists (select 1 from memberships m where m.user_id = auth.uid() and m.org_id = b.org_id
                     and m.role = 'supervisor' and m.is_active and m.deleted_at is null)
       and is_branch_manager(b.id))
  select jsonb_build_object(
    'branches', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'name', name, 'company', company, 'currency', currency,
                          'can_liquidate', has_perm('routes.liquidate', id), 'can_invest', has_perm('routes.invest', id),
                          'can_approve', has_perm('routes.approve_loans', id)) order by name) from br), '[]'::jsonb),
    'routes', coalesce((select jsonb_agg(jsonb_build_object(
        'id', r.id, 'name', r.name, 'branch_id', r.branch_id, 'branch', br.name, 'collector', p.full_name, 'currency', br.currency,
        'balance', route_fund_balance(r.id), 'period', route_period(r.id), 'days', route_days(r.id, 14),
        'liquidations', route_liquidations_list(r.id, 3),
        'lent_open', coalesce((select sum(l.principal) from loans l join orders o on o.id = l.order_id
                                where l.route_id = r.id and o.status = 'confirmed' and o.approval_status in ('approved', 'auto_approved')
                                  and exists (select 1 from installments i where i.order_id = o.id and i.amount - installment_paid(i.id) > 0)), 0),
        'portfolio', coalesce((select sum(i.amount - installment_paid(i.id)) from installments i join orders o on o.id = i.order_id
                                join customers cu on cu.id = o.customer_id
                                where cu.route_id = r.id and o.status = 'confirmed' and o.approval_status in ('approved', 'auto_approved')), 0),
        'customers', (select count(*) from customers cu where cu.route_id = r.id and cu.deleted_at is null),
        'late_customers', (select count(distinct o.customer_id) from installments i join orders o on o.id = i.order_id
                            join customers cu on cu.id = o.customer_id
                           where cu.route_id = r.id and o.status = 'confirmed' and o.approval_status in ('approved', 'auto_approved')
                             and i.due_date < branch_today(r.branch_id) and i.amount - installment_paid(i.id) > 0)
      ) order by br.name, r.name)
      from collection_routes r join br on br.id = r.branch_id left join profiles p on p.id = r.collector_id
     where r.deleted_at is null and r.is_active), '[]'::jsonb),
    'loans', coalesce((select jsonb_agg(x) from (
        select jsonb_build_object(
          'order_id', l.order_id, 'created_at', l.created_at, 'customer', cu.name, 'route', r.name, 'collector', p.full_name,
          'branch', br.name, 'branch_id', l.branch_id, 'currency', o.currency, 'principal', l.principal, 'interest', l.interest_pct,
          'total', o.total_amount, 'installments', l.installments, 'every_days', l.every_days,
          'reasons', to_jsonb(l.pending_reasons), 'approval', o.approval_status, 'status', o.status,
          'balance', (select coalesce(sum(i.amount - installment_paid(i.id)), 0) from installments i where i.order_id = o.id),
          'rating', customer_rating(cu.id)) as x
          from loans l join br on br.id = l.branch_id join orders o on o.id = l.order_id join customers cu on cu.id = l.customer_id
          left join collection_routes r on r.id = l.route_id left join profiles p on p.id = l.collector_id
         order by (o.approval_status = 'pending_supervisor' and o.status = 'confirmed') desc, l.created_at desc
         limit 100) t), '[]'::jsonb));
$$;

-- FUNCTION: supervisor_branch_default(uuid, text)
CREATE FUNCTION public.supervisor_branch_default(p_branch uuid, p_key text) RETURNS boolean
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare cats text[]; mods text[]; lending boolean; fld boolean;
begin
  if p_key = 'ai.use' then return false; end if;
  cats := branch_cats(p_branch);
  if p_key in ('collector.delete_credits','collector.delete_customers','collector.delete_installments','collector.delete_expenses') then return false; end if;
  if cardinality(cats) = 0 then
    -- sin rubro definido: se conserva el comportamiento anterior
    return not (p_key in ('loans.customers','payments.record_installment','payments.record_partial','loans.create','loans.interest','routes.liquidate','collector.expenses','routes.invest'));
  end if;
  select coalesce(array_agg(distinct x), '{}') into mods from (select unnest(category_modules(c)) x from unnest(cats) c) s;
  lending := cats && array['microfinance','collections'];
  fld := 'field_collection' = any(mods);
  return case
    when p_key like 'loans.%' or p_key = 'routes.invest' then lending
    when p_key in ('routes.liquidate','payments.record_installment','payments.record_partial') or p_key like 'collector.%' then fld
    when p_key like 'inv.%' or (p_key like 'products.%' and p_key <> 'products.see_code') then 'inventory' = any(mods)
    when p_key like 'store.%' then mods && array['retail','restaurant']
    else true end;
end $$;

-- FUNCTION: supervisor_report(uuid, text)
CREATE FUNCTION public.supervisor_report(p_route uuid, p_body text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes%rowtype;
begin
  select * into r from collection_routes where id = p_route and deleted_at is null;
  if not found or not (r.supervisor_id = auth.uid() or is_org_owner(r.org_id) or is_branch_manager(r.branch_id)) then raise exception 'PERM_DENIED'; end if;
  if coalesce(trim(p_body), '') = '' then raise exception 'NOTICE_INVALID'; end if;
  insert into route_notices (org_id, route_id, kind, body, created_by) values (r.org_id, r.id, 'report', left(trim(p_body), 2000), auth.uid());
end $$;

-- FUNCTION: supervisor_reports_admin(uuid)
CREATE FUNCTION public.supervisor_reports_admin(p_org uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case when org_delegate_can(p_org, 'reports.supervisors') then coalesce((
    select jsonb_agg(jsonb_build_object('id', n.id, 'route', r.name, 'at', n.created_at, 'body', n.body, 'author_id', n.created_by,
      'author', (select full_name from profiles where id = n.created_by)) order by n.created_at desc)
      from (select * from route_notices where org_id = p_org and kind = 'report' order by created_at desc limit 100) n
      join collection_routes r on r.id = n.route_id), '[]'::jsonb) else '[]'::jsonb end;
$$;

-- FUNCTION: supervisor_set_permission(uuid, text, boolean)
CREATE FUNCTION public.supervisor_set_permission(p_membership uuid, p_key text, p_value boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m memberships%rowtype;
begin
  select * into m from memberships where id = p_membership and role = 'supervisor' and deleted_at is null;
  if not found or not org_delegate_can(m.org_id, 'perms.manage') then raise exception 'PERM_DENIED'; end if;
  if not (p_key = any(array['loans.customers','payments.record_installment','collector.delete_installments','loans.create','collector.delete_credits',
                            'payments.record_partial','collector.delete_customers','loans.interest','routes.liquidate','collector.expenses','collector.pay_out',
                            'collector.delete_expenses','routes.invest','collectors.lock'])) then raise exception 'Permiso inexistente'; end if;
  update memberships set permissions = case when p_value is null then permissions - p_key else permissions || jsonb_build_object(p_key, p_value) end,
         updated_at = now() where id = p_membership;
end $$;

-- FUNCTION: supervisor_set_routes(uuid, uuid[])
CREATE FUNCTION public.supervisor_set_routes(p_membership uuid, p_routes uuid[]) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m memberships%rowtype;
begin
  -- Un supervisor del equipo o el administrador con el rol Supervisor activado
  select * into m from memberships
   where id = p_membership and deleted_at is null
     and (role = 'supervisor' or (role = 'owner' and 'supervisor' = any(extra_roles)));
  if not found or not org_delegate_can(m.org_id, 'routes.assign') then raise exception 'PERM_DENIED'; end if;
  update collection_routes set supervisor_id = null, updated_at = now()
   where org_id = m.org_id and supervisor_id = m.user_id and not (id = any(coalesce(p_routes, '{}')));
  update collection_routes set supervisor_id = m.user_id, updated_at = now()
   where org_id = m.org_id and id = any(coalesce(p_routes, '{}')) and deleted_at is null;
end $$;

-- FUNCTION: transfer_worker_post(uuid, uuid, uuid)
CREATE FUNCTION public.transfer_worker_post(p_org uuid, p_from uuid, p_to uuid) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m record; n integer := 0;
begin
  if not is_org_owner(p_org) then raise exception 'PERM_DENIED'; end if;
  if p_from = p_to then raise exception 'SAME_USER'; end if;
  if exists (select 1 from memberships where org_id = p_org and user_id in (p_from, p_to) and role = 'owner' and deleted_at is null) then
    raise exception 'OWNER_NOT_ALLOWED';
  end if;
  if not exists (select 1 from memberships where org_id = p_org and user_id = p_to and deleted_at is null) then
    raise exception 'TARGET_NOT_FOUND';
  end if;
  if not exists (select 1 from memberships where org_id = p_org and user_id = p_from and deleted_at is null) then
    raise exception 'SOURCE_NOT_FOUND';
  end if;
  -- Una caja abierta se cierra antes de pasar el cargo: así el efectivo no queda a nombre de otra persona
  if exists (select 1 from register_shifts s where s.org_id = p_org and s.cashier_id = p_from and s.status = 'open') then
    raise exception 'SHIFT_OPEN';
  end if;

  for m in select * from memberships where org_id = p_org and user_id = p_from and deleted_at is null loop
    insert into memberships (org_id, user_id, company_id, branch_id, role, is_active, permissions, limits, custom_role_id, extra_roles, created_by)
    values (p_org, p_to, m.company_id, m.branch_id, m.role, true, m.permissions, m.limits, m.custom_role_id, m.extra_roles, auth.uid())
    on conflict (user_id, branch_id, role) do update
      set is_active = true, deleted_at = null, custom_role_id = excluded.custom_role_id;
    n := n + 1;
  end loop;

  -- La persona anterior queda inactiva: su historial (ventas, cobros, turnos) sigue a su nombre
  update memberships set is_active = false where org_id = p_org and user_id = p_from and deleted_at is null;

  -- Los pedidos de tienda aún sin entregar pasan a la nueva persona
  update delivery_requests set assigned_to = p_to
   where assigned_to = p_from and fulfilled_at is null
     and branch_id in (select id from branches where org_id = p_org);
  return n;
end $$;

-- FUNCTION: trg_notice_customer()
CREATE FUNCTION public.trg_notice_customer() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if new.route_id is null then return new; end if;
  if old.deleted_at is null and new.deleted_at is not null then
    perform route_activity_notice(new.route_id, 'borró al cliente ' || new.name || '.');
  else
    if (old.name, old.phone, old.address, old.tax_id) is distinct from (new.name, new.phone, new.address, new.tax_id) then
      perform route_activity_notice(new.route_id, 'corrigió los datos de ' || new.name || '.');
    end if;
    if old.credit_cap is distinct from new.credit_cap then
      perform route_activity_notice(new.route_id, 'cambió el tope de crédito de ' || new.name || ' a ' || coalesce(money_txt(new.credit_cap), 'sin tope') || '.');
    end if;
  end if;
  return new;
end $$;

-- FUNCTION: trg_notice_customer_route()
CREATE FUNCTION public.trg_notice_customer_route() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r collection_routes%rowtype;
begin
  if tg_op = 'UPDATE' and old.route_id is distinct from new.route_id then
    if old.route_id is not null then
      select * into r from collection_routes where id = old.route_id;
      if found and coalesce(r.collector_id, '00000000-0000-0000-0000-000000000000') <> coalesce(auth.uid(), '00000000-0000-0000-0000-000000000001') then
        insert into route_notices (org_id, route_id, kind, body, created_by) values (r.org_id, r.id, 'customer_removed', 'Se quitó de tu ruta al cliente ' || new.name, auth.uid());
      end if;
    end if;
    if new.route_id is not null then
      select * into r from collection_routes where id = new.route_id;
      if found and coalesce(r.collector_id, '00000000-0000-0000-0000-000000000000') <> coalesce(auth.uid(), '00000000-0000-0000-0000-000000000001') then
        insert into route_notices (org_id, route_id, kind, body, created_by) values (r.org_id, r.id, 'customer_added', 'Se agregó a tu ruta al cliente ' || new.name, auth.uid());
      end if;
    end if;
  end if;
  return null;
end $$;

-- FUNCTION: trg_notice_expense()
CREATE FUNCTION public.trg_notice_expense() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if tg_op = 'INSERT' and new.type = 'expense' then
    perform route_activity_notice(new.route_id, 'anotó un gasto de ' || money_txt(new.amount) || coalesce(': ' || nullif(new.description, ''), '') || '.');
  elsif tg_op = 'DELETE' and old.type = 'expense' then
    perform route_activity_notice(old.route_id, 'borró el gasto de ' || money_txt(old.amount) || coalesce(': ' || nullif(old.description, ''), '') || '.');
  end if;
  return coalesce(new, old);
end $$;

-- FUNCTION: trg_notice_fund_move()
CREATE FUNCTION public.trg_notice_fund_move() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if new.type = 'investment' then
    perform route_activity_notice(new.route_id, 'invirtió ' || money_txt(new.amount) || ' en la ruta.');
  end if;
  return new;
end $$;

-- FUNCTION: trg_notice_liquidation()
CREATE FUNCTION public.trg_notice_liquidation() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  perform route_activity_notice(new.route_id, 'liquidó la ruta. Caja actual: ' || money_txt(new.closing) || '.');
  return new;
end $$;

-- FUNCTION: trg_notice_loan()
CREATE FUNCTION public.trg_notice_loan() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if tg_op = 'INSERT' then
    perform route_activity_notice(new.route_id, 'prestó ' || money_txt(new.principal) || ' a ' || cust_name(new.customer_id) || '.');
  elsif old.cancelled_at is null and new.cancelled_at is not null and coalesce(current_setting('veltrix.cascade_delete', true), '') <> '1' then
    perform route_activity_notice(new.route_id, 'borró el crédito de ' || money_txt(new.principal) || ' de ' || cust_name(new.customer_id) || '.');
  end if;
  return new;
end $$;

-- FUNCTION: trg_notice_payment()
CREATE FUNCTION public.trg_notice_payment() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if new.route_id is null or coalesce(current_setting('veltrix.cascade_delete', true), '') = '1' then return new; end if;
  if new.reverses_payment_id is null then
    perform route_activity_notice(new.route_id, 'registró un cobro de ' || money_txt(new.amount) || ' a ' || cust_name(new.customer_id) || '.');
  else
    perform route_activity_notice(new.route_id, 'borró un cobro de ' || money_txt(abs(new.amount)) || ' de ' || cust_name(new.customer_id) || '.');
  end if;
  return new;
end $$;

-- FUNCTION: trg_notice_permissions()
CREATE FUNCTION public.trg_notice_permissions() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if (old.permissions is distinct from new.permissions or old.custom_role_id is distinct from new.custom_role_id or old.role is distinct from new.role)
     and coalesce(auth.uid(), '00000000-0000-0000-0000-000000000001') <> new.user_id then
    insert into route_notices (org_id, route_id, kind, body, created_by)
    select r.org_id, r.id, 'permissions', 'El administrador cambió tus permisos', auth.uid()
      from collection_routes r where r.collector_id = new.user_id and r.deleted_at is null and r.branch_id = new.branch_id;
  end if;
  return null;
end $$;

-- FUNCTION: trg_notice_route_change()
CREATE FUNCTION public.trg_notice_route_change() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if coalesce(auth.uid(), '00000000-0000-0000-0000-000000000001') = coalesce(new.collector_id, '00000000-0000-0000-0000-000000000000') then return null; end if;
  if old.name is distinct from new.name then
    insert into route_notices (org_id, route_id, kind, body, created_by) values (new.org_id, new.id, 'route_renamed', 'La ruta ahora se llama ' || new.name, auth.uid());
  end if;
  if old.is_active is distinct from new.is_active then
    insert into route_notices (org_id, route_id, kind, body, created_by)
    values (new.org_id, new.id, 'route_active', case when new.is_active then 'La ruta fue activada' else 'La ruta fue desactivada' end, auth.uid());
  end if;
  return null;
end $$;

-- FUNCTION: trg_street_reconcile()
CREATE FUNCTION public.trg_street_reconcile() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if old.role = 'collector' and (tg_op = 'DELETE' or new.role <> 'collector' or not new.is_active or new.deleted_at is not null) then
    perform street_reconcile_supervisors(old.org_id);
  end if;
  return coalesce(new, old);
end $$;

-- FUNCTION: validate_route_staff()
CREATE FUNCTION public.validate_route_staff() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  perform assert_staff(new.collector_id,  new.branch_id, 'collector');
  perform assert_staff(new.supervisor_id, new.branch_id, 'supervisor');
  return new;
end $$;

-- ======================================================================
-- Triggers
-- ======================================================================

-- TRIGGER: collection_routes collection_routes_audit
CREATE TRIGGER collection_routes_audit AFTER INSERT OR DELETE OR UPDATE ON public.collection_routes FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: collection_routes collection_routes_scope
CREATE TRIGGER collection_routes_scope BEFORE INSERT OR UPDATE OF branch_id ON public.collection_routes FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: collection_routes collection_routes_updated_at
CREATE TRIGGER collection_routes_updated_at BEFORE UPDATE ON public.collection_routes FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- TRIGGER: commission_rules commission_rules_audit
CREATE TRIGGER commission_rules_audit AFTER INSERT OR DELETE OR UPDATE ON public.commission_rules FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: route_fund_moves notice_fund_move
CREATE TRIGGER notice_fund_move AFTER INSERT ON public.route_fund_moves FOR EACH ROW EXECUTE FUNCTION public.trg_notice_fund_move();

-- TRIGGER: route_liquidations notice_liquidation
CREATE TRIGGER notice_liquidation AFTER INSERT ON public.route_liquidations FOR EACH ROW EXECUTE FUNCTION public.trg_notice_liquidation();

-- TRIGGER: loans notice_loan
CREATE TRIGGER notice_loan AFTER INSERT OR UPDATE OF cancelled_at ON public.loans FOR EACH ROW EXECUTE FUNCTION public.trg_notice_loan();

-- TRIGGER: route_assignments route_assignments_audit
CREATE TRIGGER route_assignments_audit AFTER INSERT OR DELETE OR UPDATE ON public.route_assignments FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: route_assignments route_assignments_scope
CREATE TRIGGER route_assignments_scope BEFORE INSERT OR UPDATE OF branch_id ON public.route_assignments FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: route_settlements route_settlements_audit
CREATE TRIGGER route_settlements_audit AFTER INSERT OR DELETE OR UPDATE ON public.route_settlements FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: route_settlements route_settlements_scope
CREATE TRIGGER route_settlements_scope BEFORE INSERT OR UPDATE OF branch_id ON public.route_settlements FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: route_settlements route_settlements_updated_at
CREATE TRIGGER route_settlements_updated_at BEFORE UPDATE ON public.route_settlements FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- TRIGGER: collection_routes routes_notice_change
CREATE TRIGGER routes_notice_change AFTER UPDATE OF name, is_active ON public.collection_routes FOR EACH ROW EXECUTE FUNCTION public.trg_notice_route_change();

-- TRIGGER: collection_routes routes_staff
CREATE TRIGGER routes_staff BEFORE INSERT OR UPDATE OF collector_id, supervisor_id ON public.collection_routes FOR EACH ROW EXECUTE FUNCTION public.validate_route_staff();

-- TRIGGER: collection_routes street_route_limit
CREATE TRIGGER street_route_limit BEFORE INSERT OR UPDATE OF is_active, deleted_at ON public.collection_routes FOR EACH ROW EXECUTE FUNCTION public.street_route_limit();

-- TRIGGER: visits visits_audit
CREATE TRIGGER visits_audit AFTER INSERT OR DELETE OR UPDATE ON public.visits FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: visits visits_scope
CREATE TRIGGER visits_scope BEFORE INSERT OR UPDATE OF branch_id ON public.visits FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- ======================================================================
-- Seguridad por fila (RLS)
-- ======================================================================

-- POLICY: route_assignments assign_read
CREATE POLICY assign_read ON public.route_assignments FOR SELECT TO authenticated USING ((public.org_reader(org_id) OR public.is_branch_manager(branch_id) OR (EXISTS ( SELECT 1
   FROM public.collection_routes r
  WHERE ((r.id = route_assignments.route_id) AND (r.collector_id = ( SELECT auth.uid() AS uid))))) OR public.is_branch_manager(branch_id)));

-- POLICY: route_assignments assign_write_del
CREATE POLICY assign_write_del ON public.route_assignments FOR DELETE TO authenticated USING (public.is_branch_manager(branch_id));

-- POLICY: route_assignments assign_write_ins
CREATE POLICY assign_write_ins ON public.route_assignments FOR INSERT TO authenticated WITH CHECK ((public.is_branch_manager(branch_id) AND public.org_writable(org_id)));

-- POLICY: route_assignments assign_write_upd
CREATE POLICY assign_write_upd ON public.route_assignments FOR UPDATE TO authenticated USING (public.is_branch_manager(branch_id)) WITH CHECK ((public.is_branch_manager(branch_id) AND public.org_writable(org_id)));

-- ROW SECURITY: collection_routes
ALTER TABLE public.collection_routes ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: collector_ratings
ALTER TABLE public.collector_ratings ENABLE ROW LEVEL SECURITY;

-- POLICY: commission_rules comm_read
CREATE POLICY comm_read ON public.commission_rules FOR SELECT TO authenticated USING ((public.org_reader(org_id) OR (user_id = ( SELECT auth.uid() AS uid)) OR public.is_org_owner(org_id)));

-- POLICY: commission_rules comm_write_del
CREATE POLICY comm_write_del ON public.commission_rules FOR DELETE TO authenticated USING (public.is_org_owner(org_id));

-- POLICY: commission_rules comm_write_ins
CREATE POLICY comm_write_ins ON public.commission_rules FOR INSERT TO authenticated WITH CHECK ((public.is_org_owner(org_id) AND public.module_enabled(org_id, 'hr'::text)));

-- POLICY: commission_rules comm_write_upd
CREATE POLICY comm_write_upd ON public.commission_rules FOR UPDATE TO authenticated USING (public.is_org_owner(org_id)) WITH CHECK ((public.is_org_owner(org_id) AND public.module_enabled(org_id, 'hr'::text)));

-- ROW SECURITY: commission_rules
ALTER TABLE public.commission_rules ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: customer_sup_ratings
ALTER TABLE public.customer_sup_ratings ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: loans
ALTER TABLE public.loans ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: route_assignments
ALTER TABLE public.route_assignments ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: route_day_cuts
ALTER TABLE public.route_day_cuts ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: route_fund_moves
ALTER TABLE public.route_fund_moves ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: route_liquidations
ALTER TABLE public.route_liquidations ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: route_notices
ALTER TABLE public.route_notices ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: route_settlements
ALTER TABLE public.route_settlements ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: route_supervision_log
ALTER TABLE public.route_supervision_log ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: route_supervisions
ALTER TABLE public.route_supervisions ENABLE ROW LEVEL SECURITY;

-- POLICY: collection_routes routes_insert
CREATE POLICY routes_insert ON public.collection_routes FOR INSERT TO authenticated WITH CHECK ((public.is_org_owner(org_id) AND public.org_writable(org_id)));

-- POLICY: collection_routes routes_read
CREATE POLICY routes_read ON public.collection_routes FOR SELECT TO authenticated USING ((public.org_reader(org_id) OR public.is_branch_manager(branch_id) OR (collector_id = ( SELECT auth.uid() AS uid))));

-- POLICY: collection_routes routes_update
CREATE POLICY routes_update ON public.collection_routes FOR UPDATE TO authenticated USING (public.is_branch_manager(branch_id)) WITH CHECK (public.is_branch_manager(branch_id));

-- POLICY: route_settlements settlements_read
CREATE POLICY settlements_read ON public.route_settlements FOR SELECT TO authenticated USING ((public.org_reader(org_id) OR public.branch_reader(branch_id) OR (collector_id = ( SELECT auth.uid() AS uid))));

-- ROW SECURITY: street_plan
ALTER TABLE public.street_plan ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: street_requests
ALTER TABLE public.street_requests ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: visits
ALTER TABLE public.visits ENABLE ROW LEVEL SECURITY;

-- POLICY: visits visits_insert
CREATE POLICY visits_insert ON public.visits FOR INSERT TO authenticated WITH CHECK (((collector_id = ( SELECT auth.uid() AS uid)) AND (EXISTS ( SELECT 1
   FROM public.collection_routes r
  WHERE ((r.id = visits.route_id) AND (r.collector_id = ( SELECT auth.uid() AS uid)))))));

-- POLICY: visits visits_read
CREATE POLICY visits_read ON public.visits FOR SELECT TO authenticated USING ((public.org_reader(org_id) OR public.is_branch_manager(branch_id) OR (collector_id = ( SELECT auth.uid() AS uid))));

-- ======================================================================
-- Permisos (GRANT/REVOKE)
-- ======================================================================

-- ACL: TABLE collection_routes
GRANT ALL ON TABLE public.collection_routes TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.collection_routes TO authenticated;

-- ACL: FUNCTION _route_actor(p_route uuid)
REVOKE ALL ON FUNCTION public._route_actor(p_route uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._route_actor(p_route uuid) TO authenticated;
GRANT ALL ON FUNCTION public._route_actor(p_route uuid) TO service_role;

-- ACL: FUNCTION _sup_active(p_route uuid)
REVOKE ALL ON FUNCTION public._sup_active(p_route uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._sup_active(p_route uuid) TO service_role;

-- ACL: FUNCTION _sup_note(p_route uuid, p_text text)
REVOKE ALL ON FUNCTION public._sup_note(p_route uuid, p_text text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._sup_note(p_route uuid, p_text text) TO service_role;

-- ACL: FUNCTION _sup_open(p_route uuid)
REVOKE ALL ON FUNCTION public._sup_open(p_route uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._sup_open(p_route uuid) TO authenticated;
GRANT ALL ON FUNCTION public._sup_open(p_route uuid) TO service_role;

-- ACL: FUNCTION _sup_route(p_route uuid)
REVOKE ALL ON FUNCTION public._sup_route(p_route uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._sup_route(p_route uuid) TO authenticated;
GRANT ALL ON FUNCTION public._sup_route(p_route uuid) TO service_role;

-- ACL: FUNCTION admin_save_street_plan(p_base_bs numeric, p_collector_bs numeric, p_base_usd numeric, p_collector_usd numeric, p_collectors_per_supervisor integer, p_manager_after_collectors integer, p_manager_free boolean)
REVOKE ALL ON FUNCTION public.admin_save_street_plan(p_base_bs numeric, p_collector_bs numeric, p_base_usd numeric, p_collector_usd numeric, p_collectors_per_supervisor integer, p_manager_after_collectors integer, p_manager_free boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_save_street_plan(p_base_bs numeric, p_collector_bs numeric, p_base_usd numeric, p_collector_usd numeric, p_collectors_per_supervisor integer, p_manager_after_collectors integer, p_manager_free boolean) TO authenticated;
GRANT ALL ON FUNCTION public.admin_save_street_plan(p_base_bs numeric, p_collector_bs numeric, p_base_usd numeric, p_collector_usd numeric, p_collectors_per_supervisor integer, p_manager_after_collectors integer, p_manager_free boolean) TO service_role;

-- ACL: FUNCTION admin_street_requests()
REVOKE ALL ON FUNCTION public.admin_street_requests() FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_street_requests() TO authenticated;
GRANT ALL ON FUNCTION public.admin_street_requests() TO service_role;

-- ACL: FUNCTION assert_route_open(p_route uuid)
REVOKE ALL ON FUNCTION public.assert_route_open(p_route uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.assert_route_open(p_route uuid) TO authenticated;
GRANT ALL ON FUNCTION public.assert_route_open(p_route uuid) TO service_role;

-- ACL: FUNCTION audit_settlement(p_settlement uuid, p_notes text)
REVOKE ALL ON FUNCTION public.audit_settlement(p_settlement uuid, p_notes text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.audit_settlement(p_settlement uuid, p_notes text) TO authenticated;
GRANT ALL ON FUNCTION public.audit_settlement(p_settlement uuid, p_notes text) TO service_role;

-- ACL: FUNCTION auto_route_day_cuts()
REVOKE ALL ON FUNCTION public.auto_route_day_cuts() FROM PUBLIC;
GRANT ALL ON FUNCTION public.auto_route_day_cuts() TO service_role;

-- ACL: FUNCTION cancel_street_loan(p_order uuid, p_reason text)
REVOKE ALL ON FUNCTION public.cancel_street_loan(p_order uuid, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.cancel_street_loan(p_order uuid, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION public.cancel_street_loan(p_order uuid, p_reason text) TO service_role;

-- ACL: FUNCTION close_route(p_route uuid, p_deliver numeric)
REVOKE ALL ON FUNCTION public.close_route(p_route uuid, p_deliver numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.close_route(p_route uuid, p_deliver numeric) TO authenticated;
GRANT ALL ON FUNCTION public.close_route(p_route uuid, p_deliver numeric) TO service_role;

-- ACL: FUNCTION collector_credit_sale(p_route uuid, p_customer uuid, p_items jsonb, p_count integer, p_every_days integer, p_first_due date, p_notes text)
REVOKE ALL ON FUNCTION public.collector_credit_sale(p_route uuid, p_customer uuid, p_items jsonb, p_count integer, p_every_days integer, p_first_due date, p_notes text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.collector_credit_sale(p_route uuid, p_customer uuid, p_items jsonb, p_count integer, p_every_days integer, p_first_due date, p_notes text) TO authenticated;
GRANT ALL ON FUNCTION public.collector_credit_sale(p_route uuid, p_customer uuid, p_items jsonb, p_count integer, p_every_days integer, p_first_due date, p_notes text) TO service_role;

-- ACL: FUNCTION collector_credit_sale_v2(p_route uuid, p_customer uuid, p_items jsonb, p_count integer, p_every_days integer, p_first_due date, p_notes text, p_offline_uuid uuid)
REVOKE ALL ON FUNCTION public.collector_credit_sale_v2(p_route uuid, p_customer uuid, p_items jsonb, p_count integer, p_every_days integer, p_first_due date, p_notes text, p_offline_uuid uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.collector_credit_sale_v2(p_route uuid, p_customer uuid, p_items jsonb, p_count integer, p_every_days integer, p_first_due date, p_notes text, p_offline_uuid uuid) TO authenticated;
GRANT ALL ON FUNCTION public.collector_credit_sale_v2(p_route uuid, p_customer uuid, p_items jsonb, p_count integer, p_every_days integer, p_first_due date, p_notes text, p_offline_uuid uuid) TO service_role;

-- ACL: FUNCTION collector_customer_row(p_route uuid, p_customer uuid)
REVOKE ALL ON FUNCTION public.collector_customer_row(p_route uuid, p_customer uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.collector_customer_row(p_route uuid, p_customer uuid) TO authenticated;
GRANT ALL ON FUNCTION public.collector_customer_row(p_route uuid, p_customer uuid) TO service_role;

-- ACL: FUNCTION collector_day()
REVOKE ALL ON FUNCTION public.collector_day() FROM PUBLIC;
GRANT ALL ON FUNCTION public.collector_day() TO authenticated;
GRANT ALL ON FUNCTION public.collector_day() TO service_role;

-- ACL: FUNCTION collector_delete_credit(p_order uuid)
REVOKE ALL ON FUNCTION public.collector_delete_credit(p_order uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.collector_delete_credit(p_order uuid) TO authenticated;
GRANT ALL ON FUNCTION public.collector_delete_credit(p_order uuid) TO service_role;

-- ACL: FUNCTION collector_delete_customer(p_customer uuid)
REVOKE ALL ON FUNCTION public.collector_delete_customer(p_customer uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.collector_delete_customer(p_customer uuid) TO authenticated;
GRANT ALL ON FUNCTION public.collector_delete_customer(p_customer uuid) TO service_role;

-- ACL: FUNCTION collector_delete_installment(p_order uuid, p_n integer)
REVOKE ALL ON FUNCTION public.collector_delete_installment(p_order uuid, p_n integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.collector_delete_installment(p_order uuid, p_n integer) TO authenticated;
GRANT ALL ON FUNCTION public.collector_delete_installment(p_order uuid, p_n integer) TO service_role;

-- ACL: FUNCTION collector_delete_installments(p_order uuid, p_numbers integer[])
REVOKE ALL ON FUNCTION public.collector_delete_installments(p_order uuid, p_numbers integer[]) FROM PUBLIC;
GRANT ALL ON FUNCTION public.collector_delete_installments(p_order uuid, p_numbers integer[]) TO authenticated;
GRANT ALL ON FUNCTION public.collector_delete_installments(p_order uuid, p_numbers integer[]) TO service_role;

-- ACL: FUNCTION collector_expense(p_route uuid, p_amount numeric, p_description text, p_offline_uuid uuid)
REVOKE ALL ON FUNCTION public.collector_expense(p_route uuid, p_amount numeric, p_description text, p_offline_uuid uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.collector_expense(p_route uuid, p_amount numeric, p_description text, p_offline_uuid uuid) TO authenticated;
GRANT ALL ON FUNCTION public.collector_expense(p_route uuid, p_amount numeric, p_description text, p_offline_uuid uuid) TO service_role;

-- ACL: FUNCTION collector_info()
REVOKE ALL ON FUNCTION public.collector_info() FROM PUBLIC;
GRANT ALL ON FUNCTION public.collector_info() TO authenticated;
GRANT ALL ON FUNCTION public.collector_info() TO service_role;

-- ACL: FUNCTION collector_notices(p_route uuid)
REVOKE ALL ON FUNCTION public.collector_notices(p_route uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.collector_notices(p_route uuid) TO authenticated;
GRANT ALL ON FUNCTION public.collector_notices(p_route uuid) TO service_role;

-- ACL: FUNCTION collector_notices_read(p_route uuid)
REVOKE ALL ON FUNCTION public.collector_notices_read(p_route uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.collector_notices_read(p_route uuid) TO authenticated;
GRANT ALL ON FUNCTION public.collector_notices_read(p_route uuid) TO service_role;

-- ACL: FUNCTION collector_products(p_route uuid)
REVOKE ALL ON FUNCTION public.collector_products(p_route uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.collector_products(p_route uuid) TO authenticated;
GRANT ALL ON FUNCTION public.collector_products(p_route uuid) TO service_role;

-- ACL: FUNCTION collector_products_v2(p_route uuid)
REVOKE ALL ON FUNCTION public.collector_products_v2(p_route uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.collector_products_v2(p_route uuid) TO authenticated;
GRANT ALL ON FUNCTION public.collector_products_v2(p_route uuid) TO service_role;

-- ACL: FUNCTION collector_route_totals(p_route uuid)
REVOKE ALL ON FUNCTION public.collector_route_totals(p_route uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.collector_route_totals(p_route uuid) TO authenticated;
GRANT ALL ON FUNCTION public.collector_route_totals(p_route uuid) TO service_role;

-- ACL: FUNCTION collector_sale_mode(p_route uuid)
REVOKE ALL ON FUNCTION public.collector_sale_mode(p_route uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.collector_sale_mode(p_route uuid) TO authenticated;
GRANT ALL ON FUNCTION public.collector_sale_mode(p_route uuid) TO service_role;

-- ACL: FUNCTION collector_save_customer(p_route uuid, p_name text, p_phone text, p_address text, p_tax_id text, p_notes text, p_lat numeric, p_lng numeric, p_g_name text, p_g_phone text, p_g_address text, p_g_lat numeric, p_g_lng numeric, p_offline_uuid uuid, p_business text)
REVOKE ALL ON FUNCTION public.collector_save_customer(p_route uuid, p_name text, p_phone text, p_address text, p_tax_id text, p_notes text, p_lat numeric, p_lng numeric, p_g_name text, p_g_phone text, p_g_address text, p_g_lat numeric, p_g_lng numeric, p_offline_uuid uuid, p_business text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.collector_save_customer(p_route uuid, p_name text, p_phone text, p_address text, p_tax_id text, p_notes text, p_lat numeric, p_lng numeric, p_g_name text, p_g_phone text, p_g_address text, p_g_lat numeric, p_g_lng numeric, p_offline_uuid uuid, p_business text) TO authenticated;
GRANT ALL ON FUNCTION public.collector_save_customer(p_route uuid, p_name text, p_phone text, p_address text, p_tax_id text, p_notes text, p_lat numeric, p_lng numeric, p_g_name text, p_g_phone text, p_g_address text, p_g_lat numeric, p_g_lng numeric, p_offline_uuid uuid, p_business text) TO service_role;

-- ACL: FUNCTION collector_sees_customer(p_customer uuid)
REVOKE ALL ON FUNCTION public.collector_sees_customer(p_customer uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.collector_sees_customer(p_customer uuid) TO authenticated;
GRANT ALL ON FUNCTION public.collector_sees_customer(p_customer uuid) TO service_role;

-- ACL: FUNCTION collector_sees_installment(p_installment uuid)
REVOKE ALL ON FUNCTION public.collector_sees_installment(p_installment uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.collector_sees_installment(p_installment uuid) TO authenticated;
GRANT ALL ON FUNCTION public.collector_sees_installment(p_installment uuid) TO service_role;

-- ACL: FUNCTION collector_set_customer_files(p_customer uuid, p_doc_front text, p_doc_back text, p_photo text, p_g_photo text, p_consent boolean)
REVOKE ALL ON FUNCTION public.collector_set_customer_files(p_customer uuid, p_doc_front text, p_doc_back text, p_photo text, p_g_photo text, p_consent boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.collector_set_customer_files(p_customer uuid, p_doc_front text, p_doc_back text, p_photo text, p_g_photo text, p_consent boolean) TO authenticated;
GRANT ALL ON FUNCTION public.collector_set_customer_files(p_customer uuid, p_doc_front text, p_doc_back text, p_photo text, p_g_photo text, p_consent boolean) TO service_role;

-- ACL: FUNCTION collector_set_customer_location(p_route uuid, p_customer uuid, p_lat numeric, p_lng numeric)
REVOKE ALL ON FUNCTION public.collector_set_customer_location(p_route uuid, p_customer uuid, p_lat numeric, p_lng numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.collector_set_customer_location(p_route uuid, p_customer uuid, p_lat numeric, p_lng numeric) TO authenticated;
GRANT ALL ON FUNCTION public.collector_set_customer_location(p_route uuid, p_customer uuid, p_lat numeric, p_lng numeric) TO service_role;

-- ACL: FUNCTION collector_set_qr(p_route uuid, p_path text, p_note text)
REVOKE ALL ON FUNCTION public.collector_set_qr(p_route uuid, p_path text, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.collector_set_qr(p_route uuid, p_path text, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.collector_set_qr(p_route uuid, p_path text, p_note text) TO service_role;

-- ACL: FUNCTION collector_visit(p_route uuid, p_customer uuid, p_result public.visit_result, p_promise_date date, p_promise_amount numeric, p_notes text, p_lat numeric, p_lng numeric, p_offline_uuid uuid, p_visited_at timestamp with time zone)
REVOKE ALL ON FUNCTION public.collector_visit(p_route uuid, p_customer uuid, p_result public.visit_result, p_promise_date date, p_promise_amount numeric, p_notes text, p_lat numeric, p_lng numeric, p_offline_uuid uuid, p_visited_at timestamp with time zone) FROM PUBLIC;
GRANT ALL ON FUNCTION public.collector_visit(p_route uuid, p_customer uuid, p_result public.visit_result, p_promise_date date, p_promise_amount numeric, p_notes text, p_lat numeric, p_lng numeric, p_offline_uuid uuid, p_visited_at timestamp with time zone) TO authenticated;
GRANT ALL ON FUNCTION public.collector_visit(p_route uuid, p_customer uuid, p_result public.visit_result, p_promise_date date, p_promise_amount numeric, p_notes text, p_lat numeric, p_lng numeric, p_offline_uuid uuid, p_visited_at timestamp with time zone) TO service_role;

-- ACL: FUNCTION create_street_loan(p_route uuid, p_customer uuid, p_principal numeric, p_interest numeric, p_count integer, p_every_days integer, p_first_due date, p_notes text, p_loan_date date)
REVOKE ALL ON FUNCTION public.create_street_loan(p_route uuid, p_customer uuid, p_principal numeric, p_interest numeric, p_count integer, p_every_days integer, p_first_due date, p_notes text, p_loan_date date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.create_street_loan(p_route uuid, p_customer uuid, p_principal numeric, p_interest numeric, p_count integer, p_every_days integer, p_first_due date, p_notes text, p_loan_date date) TO authenticated;
GRANT ALL ON FUNCTION public.create_street_loan(p_route uuid, p_customer uuid, p_principal numeric, p_interest numeric, p_count integer, p_every_days integer, p_first_due date, p_notes text, p_loan_date date) TO service_role;

-- ACL: FUNCTION create_street_loan_v2(p_route uuid, p_customer uuid, p_principal numeric, p_interest numeric, p_count integer, p_every_days integer, p_first_due date, p_notes text, p_offline_uuid uuid, p_loan_date date)
REVOKE ALL ON FUNCTION public.create_street_loan_v2(p_route uuid, p_customer uuid, p_principal numeric, p_interest numeric, p_count integer, p_every_days integer, p_first_due date, p_notes text, p_offline_uuid uuid, p_loan_date date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.create_street_loan_v2(p_route uuid, p_customer uuid, p_principal numeric, p_interest numeric, p_count integer, p_every_days integer, p_first_due date, p_notes text, p_offline_uuid uuid, p_loan_date date) TO authenticated;
GRANT ALL ON FUNCTION public.create_street_loan_v2(p_route uuid, p_customer uuid, p_principal numeric, p_interest numeric, p_count integer, p_every_days integer, p_first_due date, p_notes text, p_offline_uuid uuid, p_loan_date date) TO service_role;

-- ACL: FUNCTION decide_street_loan(p_order uuid, p_approve boolean, p_reason text)
REVOKE ALL ON FUNCTION public.decide_street_loan(p_order uuid, p_approve boolean, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.decide_street_loan(p_order uuid, p_approve boolean, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION public.decide_street_loan(p_order uuid, p_approve boolean, p_reason text) TO service_role;

-- ACL: FUNCTION enforce_street_limits()
REVOKE ALL ON FUNCTION public.enforce_street_limits() FROM PUBLIC;
GRANT ALL ON FUNCTION public.enforce_street_limits() TO authenticated;
GRANT ALL ON FUNCTION public.enforce_street_limits() TO service_role;

-- ACL: FUNCTION get_pending_settlements()
REVOKE ALL ON FUNCTION public.get_pending_settlements() FROM PUBLIC;
GRANT ALL ON FUNCTION public.get_pending_settlements() TO authenticated;
GRANT ALL ON FUNCTION public.get_pending_settlements() TO service_role;

-- ACL: FUNCTION liquidate_route(p_route uuid, p_counted numeric, p_lines jsonb, p_notes text)
REVOKE ALL ON FUNCTION public.liquidate_route(p_route uuid, p_counted numeric, p_lines jsonb, p_notes text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.liquidate_route(p_route uuid, p_counted numeric, p_lines jsonb, p_notes text) TO authenticated;
GRANT ALL ON FUNCTION public.liquidate_route(p_route uuid, p_counted numeric, p_lines jsonb, p_notes text) TO service_role;

-- ACL: FUNCTION liquidated(p_route uuid, p_at timestamp with time zone)
REVOKE ALL ON FUNCTION public.liquidated(p_route uuid, p_at timestamp with time zone) FROM PUBLIC;
GRANT ALL ON FUNCTION public.liquidated(p_route uuid, p_at timestamp with time zone) TO authenticated;
GRANT ALL ON FUNCTION public.liquidated(p_route uuid, p_at timestamp with time zone) TO service_role;

-- ACL: FUNCTION liquidations_admin(p_org uuid)
REVOKE ALL ON FUNCTION public.liquidations_admin(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.liquidations_admin(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.liquidations_admin(p_org uuid) TO service_role;

-- ACL: FUNCTION loan_disburse()
REVOKE ALL ON FUNCTION public.loan_disburse() FROM PUBLIC;
GRANT ALL ON FUNCTION public.loan_disburse() TO service_role;

-- ACL: FUNCTION loan_policy(p_org uuid)
REVOKE ALL ON FUNCTION public.loan_policy(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.loan_policy(p_org uuid) TO service_role;

-- ACL: FUNCTION loans_admin(p_org uuid)
REVOKE ALL ON FUNCTION public.loans_admin(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.loans_admin(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.loans_admin(p_org uuid) TO service_role;

-- ACL: FUNCTION manager_street_default(p_key text)
GRANT ALL ON FUNCTION public.manager_street_default(p_key text) TO authenticated;
GRANT ALL ON FUNCTION public.manager_street_default(p_key text) TO service_role;

-- ACL: FUNCTION mark_street_org()
REVOKE ALL ON FUNCTION public.mark_street_org() FROM PUBLIC;
GRANT ALL ON FUNCTION public.mark_street_org() TO authenticated;
GRANT ALL ON FUNCTION public.mark_street_org() TO service_role;

-- ACL: FUNCTION my_street_state(p_org uuid)
REVOKE ALL ON FUNCTION public.my_street_state(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_street_state(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.my_street_state(p_org uuid) TO service_role;

-- ACL: FUNCTION owner_collector_ratings(p_org uuid)
REVOKE ALL ON FUNCTION public.owner_collector_ratings(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.owner_collector_ratings(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.owner_collector_ratings(p_org uuid) TO service_role;

-- ACL: FUNCTION owner_routes(p_org uuid)
REVOKE ALL ON FUNCTION public.owner_routes(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.owner_routes(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.owner_routes(p_org uuid) TO service_role;

-- ACL: FUNCTION owner_supervisors(p_org uuid)
REVOKE ALL ON FUNCTION public.owner_supervisors(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.owner_supervisors(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.owner_supervisors(p_org uuid) TO service_role;

-- ACL: FUNCTION public_street_plan()
GRANT ALL ON FUNCTION public.public_street_plan() TO authenticated;
GRANT ALL ON FUNCTION public.public_street_plan() TO service_role;
GRANT ALL ON FUNCTION public.public_street_plan() TO anon;

-- ACL: FUNCTION receive_settlement(p_settlement uuid, p_declared_cash numeric)
REVOKE ALL ON FUNCTION public.receive_settlement(p_settlement uuid, p_declared_cash numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.receive_settlement(p_settlement uuid, p_declared_cash numeric) TO authenticated;
GRANT ALL ON FUNCTION public.receive_settlement(p_settlement uuid, p_declared_cash numeric) TO service_role;

-- ACL: FUNCTION reschedule_loan(p_order uuid, p_days integer, p_from_number integer)
REVOKE ALL ON FUNCTION public.reschedule_loan(p_order uuid, p_days integer, p_from_number integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.reschedule_loan(p_order uuid, p_days integer, p_from_number integer) TO authenticated;
GRANT ALL ON FUNCTION public.reschedule_loan(p_order uuid, p_days integer, p_from_number integer) TO service_role;

-- ACL: FUNCTION route_activity_notice(p_route uuid, p_text text)
REVOKE ALL ON FUNCTION public.route_activity_notice(p_route uuid, p_text text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.route_activity_notice(p_route uuid, p_text text) TO service_role;

-- ACL: FUNCTION route_customers(p_route uuid)
REVOKE ALL ON FUNCTION public.route_customers(p_route uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.route_customers(p_route uuid) TO authenticated;
GRANT ALL ON FUNCTION public.route_customers(p_route uuid) TO service_role;

-- ACL: FUNCTION route_customers_admin(p_route uuid)
REVOKE ALL ON FUNCTION public.route_customers_admin(p_route uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.route_customers_admin(p_route uuid) TO authenticated;
GRANT ALL ON FUNCTION public.route_customers_admin(p_route uuid) TO service_role;

-- ACL: FUNCTION route_cut_perms(p_route uuid)
REVOKE ALL ON FUNCTION public.route_cut_perms(p_route uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.route_cut_perms(p_route uuid) TO authenticated;
GRANT ALL ON FUNCTION public.route_cut_perms(p_route uuid) TO service_role;

-- ACL: FUNCTION route_day_cut(p_route uuid)
REVOKE ALL ON FUNCTION public.route_day_cut(p_route uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.route_day_cut(p_route uuid) TO authenticated;
GRANT ALL ON FUNCTION public.route_day_cut(p_route uuid) TO service_role;

-- ACL: FUNCTION route_days(p_route uuid, p_limit integer)
REVOKE ALL ON FUNCTION public.route_days(p_route uuid, p_limit integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.route_days(p_route uuid, p_limit integer) TO service_role;

-- ACL: FUNCTION route_delete_expense(p_route uuid, p_id uuid)
REVOKE ALL ON FUNCTION public.route_delete_expense(p_route uuid, p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.route_delete_expense(p_route uuid, p_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.route_delete_expense(p_route uuid, p_id uuid) TO service_role;

-- ACL: FUNCTION route_expenses(p_route uuid)
REVOKE ALL ON FUNCTION public.route_expenses(p_route uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.route_expenses(p_route uuid) TO authenticated;
GRANT ALL ON FUNCTION public.route_expenses(p_route uuid) TO service_role;

-- ACL: FUNCTION route_freq_split(p_route uuid, p_collector uuid)
REVOKE ALL ON FUNCTION public.route_freq_split(p_route uuid, p_collector uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.route_freq_split(p_route uuid, p_collector uuid) TO service_role;

-- ACL: FUNCTION route_fund_balance(p_route uuid)
REVOKE ALL ON FUNCTION public.route_fund_balance(p_route uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.route_fund_balance(p_route uuid) TO service_role;

-- ACL: FUNCTION route_fund_move(p_route uuid, p_type text, p_amount numeric, p_note text)
REVOKE ALL ON FUNCTION public.route_fund_move(p_route uuid, p_type text, p_amount numeric, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.route_fund_move(p_route uuid, p_type text, p_amount numeric, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.route_fund_move(p_route uuid, p_type text, p_amount numeric, p_note text) TO service_role;

-- ACL: FUNCTION route_funds_admin(p_org uuid)
REVOKE ALL ON FUNCTION public.route_funds_admin(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.route_funds_admin(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.route_funds_admin(p_org uuid) TO service_role;

-- ACL: FUNCTION route_growth(p_org uuid)
REVOKE ALL ON FUNCTION public.route_growth(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.route_growth(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.route_growth(p_org uuid) TO service_role;

-- ACL: FUNCTION route_growth_periods(p_org uuid, p_n integer)
REVOKE ALL ON FUNCTION public.route_growth_periods(p_org uuid, p_n integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.route_growth_periods(p_org uuid, p_n integer) TO authenticated;
GRANT ALL ON FUNCTION public.route_growth_periods(p_org uuid, p_n integer) TO service_role;

-- ACL: FUNCTION route_liquidations_list(p_route uuid, p_limit integer)
REVOKE ALL ON FUNCTION public.route_liquidations_list(p_route uuid, p_limit integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.route_liquidations_list(p_route uuid, p_limit integer) TO authenticated;
GRANT ALL ON FUNCTION public.route_liquidations_list(p_route uuid, p_limit integer) TO service_role;

-- ACL: FUNCTION route_period(p_route uuid)
REVOKE ALL ON FUNCTION public.route_period(p_route uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.route_period(p_route uuid) TO service_role;

-- ACL: FUNCTION route_set_permissions(p_route uuid, p_perms jsonb)
REVOKE ALL ON FUNCTION public.route_set_permissions(p_route uuid, p_perms jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.route_set_permissions(p_route uuid, p_perms jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.route_set_permissions(p_route uuid, p_perms jsonb) TO service_role;

-- ACL: FUNCTION route_trail(p_route uuid, p_day date)
REVOKE ALL ON FUNCTION public.route_trail(p_route uuid, p_day date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.route_trail(p_route uuid, p_day date) TO authenticated;
GRANT ALL ON FUNCTION public.route_trail(p_route uuid, p_day date) TO service_role;

-- ACL: FUNCTION routes_admin(p_branch uuid)
REVOKE ALL ON FUNCTION public.routes_admin(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.routes_admin(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.routes_admin(p_branch uuid) TO service_role;

-- ACL: FUNCTION save_route(p_id uuid, p_branch uuid, p_name text, p_collector uuid, p_active boolean)
REVOKE ALL ON FUNCTION public.save_route(p_id uuid, p_branch uuid, p_name text, p_collector uuid, p_active boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.save_route(p_id uuid, p_branch uuid, p_name text, p_collector uuid, p_active boolean) TO authenticated;
GRANT ALL ON FUNCTION public.save_route(p_id uuid, p_branch uuid, p_name text, p_collector uuid, p_active boolean) TO service_role;

-- ACL: FUNCTION set_customer_route(p_customer uuid, p_route uuid)
REVOKE ALL ON FUNCTION public.set_customer_route(p_customer uuid, p_route uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_customer_route(p_customer uuid, p_route uuid) TO authenticated;
GRANT ALL ON FUNCTION public.set_customer_route(p_customer uuid, p_route uuid) TO service_role;

-- ACL: FUNCTION set_loan_policy(p_org uuid, p_policy jsonb)
REVOKE ALL ON FUNCTION public.set_loan_policy(p_org uuid, p_policy jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_loan_policy(p_org uuid, p_policy jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.set_loan_policy(p_org uuid, p_policy jsonb) TO service_role;

-- ACL: FUNCTION street_decide_request(p_id uuid, p_approve boolean, p_note text)
REVOKE ALL ON FUNCTION public.street_decide_request(p_id uuid, p_approve boolean, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.street_decide_request(p_id uuid, p_approve boolean, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.street_decide_request(p_id uuid, p_approve boolean, p_note text) TO service_role;

-- ACL: FUNCTION street_first_route(p_org uuid)
REVOKE ALL ON FUNCTION public.street_first_route(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.street_first_route(p_org uuid) TO service_role;

-- ACL: FUNCTION street_first_route_trg()
REVOKE ALL ON FUNCTION public.street_first_route_trg() FROM PUBLIC;
GRANT ALL ON FUNCTION public.street_first_route_trg() TO service_role;

-- ACL: FUNCTION street_org(p_org uuid)
REVOKE ALL ON FUNCTION public.street_org(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.street_org(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.street_org(p_org uuid) TO service_role;

-- ACL: FUNCTION street_reconcile_supervisors(p_org uuid)
REVOKE ALL ON FUNCTION public.street_reconcile_supervisors(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.street_reconcile_supervisors(p_org uuid) TO service_role;

-- ACL: FUNCTION street_request_collectors(p_org uuid, p_extra integer)
REVOKE ALL ON FUNCTION public.street_request_collectors(p_org uuid, p_extra integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.street_request_collectors(p_org uuid, p_extra integer) TO authenticated;
GRANT ALL ON FUNCTION public.street_request_collectors(p_org uuid, p_extra integer) TO service_role;

-- ACL: FUNCTION street_route_for_collector()
REVOKE ALL ON FUNCTION public.street_route_for_collector() FROM PUBLIC;
GRANT ALL ON FUNCTION public.street_route_for_collector() TO service_role;

-- ACL: FUNCTION street_route_limit()
REVOKE ALL ON FUNCTION public.street_route_limit() FROM PUBLIC;
GRANT ALL ON FUNCTION public.street_route_limit() TO service_role;

-- ACL: FUNCTION street_routes_used(p_org uuid, p_except uuid)
REVOKE ALL ON FUNCTION public.street_routes_used(p_org uuid, p_except uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.street_routes_used(p_org uuid, p_except uuid) TO authenticated;
GRANT ALL ON FUNCTION public.street_routes_used(p_org uuid, p_except uuid) TO service_role;

-- ACL: FUNCTION street_supervisors_allowed(p_org uuid)
REVOKE ALL ON FUNCTION public.street_supervisors_allowed(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.street_supervisors_allowed(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.street_supervisors_allowed(p_org uuid) TO service_role;

-- ACL: FUNCTION street_workers_in_branch(p_org uuid, p_branch uuid)
REVOKE ALL ON FUNCTION public.street_workers_in_branch(p_org uuid, p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.street_workers_in_branch(p_org uuid, p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.street_workers_in_branch(p_org uuid, p_branch uuid) TO service_role;

-- ACL: FUNCTION sup_collector_rated(p_route uuid)
REVOKE ALL ON FUNCTION public.sup_collector_rated(p_route uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.sup_collector_rated(p_route uuid) TO authenticated;
GRANT ALL ON FUNCTION public.sup_collector_rated(p_route uuid) TO service_role;

-- ACL: FUNCTION sup_create_loan(p_route uuid, p_customer uuid, p_principal numeric, p_interest numeric, p_count integer, p_every_days integer, p_first_due date, p_notes text, p_offline_uuid uuid)
REVOKE ALL ON FUNCTION public.sup_create_loan(p_route uuid, p_customer uuid, p_principal numeric, p_interest numeric, p_count integer, p_every_days integer, p_first_due date, p_notes text, p_offline_uuid uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.sup_create_loan(p_route uuid, p_customer uuid, p_principal numeric, p_interest numeric, p_count integer, p_every_days integer, p_first_due date, p_notes text, p_offline_uuid uuid) TO authenticated;
GRANT ALL ON FUNCTION public.sup_create_loan(p_route uuid, p_customer uuid, p_principal numeric, p_interest numeric, p_count integer, p_every_days integer, p_first_due date, p_notes text, p_offline_uuid uuid) TO service_role;

-- ACL: FUNCTION sup_delete_credit(p_route uuid, p_order uuid)
REVOKE ALL ON FUNCTION public.sup_delete_credit(p_route uuid, p_order uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.sup_delete_credit(p_route uuid, p_order uuid) TO authenticated;
GRANT ALL ON FUNCTION public.sup_delete_credit(p_route uuid, p_order uuid) TO service_role;

-- ACL: FUNCTION sup_delete_customer(p_route uuid, p_customer uuid)
REVOKE ALL ON FUNCTION public.sup_delete_customer(p_route uuid, p_customer uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.sup_delete_customer(p_route uuid, p_customer uuid) TO authenticated;
GRANT ALL ON FUNCTION public.sup_delete_customer(p_route uuid, p_customer uuid) TO service_role;

-- ACL: FUNCTION sup_expense(p_route uuid, p_amount numeric, p_description text, p_offline_uuid uuid)
REVOKE ALL ON FUNCTION public.sup_expense(p_route uuid, p_amount numeric, p_description text, p_offline_uuid uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.sup_expense(p_route uuid, p_amount numeric, p_description text, p_offline_uuid uuid) TO authenticated;
GRANT ALL ON FUNCTION public.sup_expense(p_route uuid, p_amount numeric, p_description text, p_offline_uuid uuid) TO service_role;

-- ACL: FUNCTION sup_finish(p_route uuid)
REVOKE ALL ON FUNCTION public.sup_finish(p_route uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.sup_finish(p_route uuid) TO authenticated;
GRANT ALL ON FUNCTION public.sup_finish(p_route uuid) TO service_role;

-- ACL: FUNCTION sup_fund_invest(p_route uuid, p_amount numeric, p_note text)
REVOKE ALL ON FUNCTION public.sup_fund_invest(p_route uuid, p_amount numeric, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.sup_fund_invest(p_route uuid, p_amount numeric, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.sup_fund_invest(p_route uuid, p_amount numeric, p_note text) TO service_role;

-- ACL: FUNCTION sup_log(p_route uuid, p_action text, p_detail jsonb)
REVOKE ALL ON FUNCTION public.sup_log(p_route uuid, p_action text, p_detail jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.sup_log(p_route uuid, p_action text, p_detail jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.sup_log(p_route uuid, p_action text, p_detail jsonb) TO service_role;

-- ACL: FUNCTION sup_my_routes()
REVOKE ALL ON FUNCTION public.sup_my_routes() FROM PUBLIC;
GRANT ALL ON FUNCTION public.sup_my_routes() TO authenticated;
GRANT ALL ON FUNCTION public.sup_my_routes() TO service_role;

-- ACL: FUNCTION sup_rate_collector(p_route uuid, p_scores jsonb, p_notes text)
REVOKE ALL ON FUNCTION public.sup_rate_collector(p_route uuid, p_scores jsonb, p_notes text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.sup_rate_collector(p_route uuid, p_scores jsonb, p_notes text) TO authenticated;
GRANT ALL ON FUNCTION public.sup_rate_collector(p_route uuid, p_scores jsonb, p_notes text) TO service_role;

-- ACL: FUNCTION sup_rate_customer(p_route uuid, p_customer uuid, p_rating text)
REVOKE ALL ON FUNCTION public.sup_rate_customer(p_route uuid, p_customer uuid, p_rating text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.sup_rate_customer(p_route uuid, p_customer uuid, p_rating text) TO authenticated;
GRANT ALL ON FUNCTION public.sup_rate_customer(p_route uuid, p_customer uuid, p_rating text) TO service_role;

-- ACL: FUNCTION sup_rating_label(p text)
REVOKE ALL ON FUNCTION public.sup_rating_label(p text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.sup_rating_label(p text) TO authenticated;
GRANT ALL ON FUNCTION public.sup_rating_label(p text) TO service_role;

-- ACL: FUNCTION sup_register_payment(p_route uuid, p_customer uuid, p_method public.payment_method, p_amount numeric, p_kind text, p_order uuid, p_offline_uuid uuid)
REVOKE ALL ON FUNCTION public.sup_register_payment(p_route uuid, p_customer uuid, p_method public.payment_method, p_amount numeric, p_kind text, p_order uuid, p_offline_uuid uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.sup_register_payment(p_route uuid, p_customer uuid, p_method public.payment_method, p_amount numeric, p_kind text, p_order uuid, p_offline_uuid uuid) TO authenticated;
GRANT ALL ON FUNCTION public.sup_register_payment(p_route uuid, p_customer uuid, p_method public.payment_method, p_amount numeric, p_kind text, p_order uuid, p_offline_uuid uuid) TO service_role;

-- ACL: FUNCTION sup_reports()
REVOKE ALL ON FUNCTION public.sup_reports() FROM PUBLIC;
GRANT ALL ON FUNCTION public.sup_reports() TO authenticated;
GRANT ALL ON FUNCTION public.sup_reports() TO service_role;

-- ACL: FUNCTION sup_reports_sent_today()
REVOKE ALL ON FUNCTION public.sup_reports_sent_today() FROM PUBLIC;
GRANT ALL ON FUNCTION public.sup_reports_sent_today() TO authenticated;
GRANT ALL ON FUNCTION public.sup_reports_sent_today() TO service_role;

-- ACL: FUNCTION sup_reports_team()
REVOKE ALL ON FUNCTION public.sup_reports_team() FROM PUBLIC;
GRANT ALL ON FUNCTION public.sup_reports_team() TO authenticated;
GRANT ALL ON FUNCTION public.sup_reports_team() TO service_role;

-- ACL: FUNCTION sup_route_detail(p_route uuid)
REVOKE ALL ON FUNCTION public.sup_route_detail(p_route uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.sup_route_detail(p_route uuid) TO authenticated;
GRANT ALL ON FUNCTION public.sup_route_detail(p_route uuid) TO service_role;

-- ACL: FUNCTION sup_route_info(p_route uuid)
REVOKE ALL ON FUNCTION public.sup_route_info(p_route uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.sup_route_info(p_route uuid) TO authenticated;
GRANT ALL ON FUNCTION public.sup_route_info(p_route uuid) TO service_role;

-- ACL: FUNCTION sup_set_lock(p_route uuid, p_lock boolean)
REVOKE ALL ON FUNCTION public.sup_set_lock(p_route uuid, p_lock boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.sup_set_lock(p_route uuid, p_lock boolean) TO authenticated;
GRANT ALL ON FUNCTION public.sup_set_lock(p_route uuid, p_lock boolean) TO service_role;

-- ACL: FUNCTION sup_update_customer(p_route uuid, p_customer uuid, p_phone text, p_lat numeric, p_lng numeric)
REVOKE ALL ON FUNCTION public.sup_update_customer(p_route uuid, p_customer uuid, p_phone text, p_lat numeric, p_lng numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.sup_update_customer(p_route uuid, p_customer uuid, p_phone text, p_lat numeric, p_lng numeric) TO authenticated;
GRANT ALL ON FUNCTION public.sup_update_customer(p_route uuid, p_customer uuid, p_phone text, p_lat numeric, p_lng numeric) TO service_role;

-- ACL: FUNCTION supervisor_board()
REVOKE ALL ON FUNCTION public.supervisor_board() FROM PUBLIC;
GRANT ALL ON FUNCTION public.supervisor_board() TO authenticated;
GRANT ALL ON FUNCTION public.supervisor_board() TO service_role;

-- ACL: FUNCTION supervisor_branch_default(p_branch uuid, p_key text)
REVOKE ALL ON FUNCTION public.supervisor_branch_default(p_branch uuid, p_key text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.supervisor_branch_default(p_branch uuid, p_key text) TO authenticated;
GRANT ALL ON FUNCTION public.supervisor_branch_default(p_branch uuid, p_key text) TO service_role;

-- ACL: FUNCTION supervisor_report(p_route uuid, p_body text)
REVOKE ALL ON FUNCTION public.supervisor_report(p_route uuid, p_body text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.supervisor_report(p_route uuid, p_body text) TO authenticated;
GRANT ALL ON FUNCTION public.supervisor_report(p_route uuid, p_body text) TO service_role;

-- ACL: FUNCTION supervisor_reports_admin(p_org uuid)
REVOKE ALL ON FUNCTION public.supervisor_reports_admin(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.supervisor_reports_admin(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.supervisor_reports_admin(p_org uuid) TO service_role;

-- ACL: FUNCTION supervisor_set_permission(p_membership uuid, p_key text, p_value boolean)
REVOKE ALL ON FUNCTION public.supervisor_set_permission(p_membership uuid, p_key text, p_value boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.supervisor_set_permission(p_membership uuid, p_key text, p_value boolean) TO authenticated;
GRANT ALL ON FUNCTION public.supervisor_set_permission(p_membership uuid, p_key text, p_value boolean) TO service_role;

-- ACL: FUNCTION supervisor_set_routes(p_membership uuid, p_routes uuid[])
REVOKE ALL ON FUNCTION public.supervisor_set_routes(p_membership uuid, p_routes uuid[]) FROM PUBLIC;
GRANT ALL ON FUNCTION public.supervisor_set_routes(p_membership uuid, p_routes uuid[]) TO authenticated;
GRANT ALL ON FUNCTION public.supervisor_set_routes(p_membership uuid, p_routes uuid[]) TO service_role;

-- ACL: FUNCTION transfer_worker_post(p_org uuid, p_from uuid, p_to uuid)
REVOKE ALL ON FUNCTION public.transfer_worker_post(p_org uuid, p_from uuid, p_to uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.transfer_worker_post(p_org uuid, p_from uuid, p_to uuid) TO authenticated;
GRANT ALL ON FUNCTION public.transfer_worker_post(p_org uuid, p_from uuid, p_to uuid) TO service_role;

-- ACL: FUNCTION trg_notice_customer()
REVOKE ALL ON FUNCTION public.trg_notice_customer() FROM PUBLIC;
GRANT ALL ON FUNCTION public.trg_notice_customer() TO authenticated;
GRANT ALL ON FUNCTION public.trg_notice_customer() TO service_role;

-- ACL: FUNCTION trg_notice_customer_route()
REVOKE ALL ON FUNCTION public.trg_notice_customer_route() FROM PUBLIC;
GRANT ALL ON FUNCTION public.trg_notice_customer_route() TO authenticated;
GRANT ALL ON FUNCTION public.trg_notice_customer_route() TO service_role;

-- ACL: FUNCTION trg_notice_expense()
REVOKE ALL ON FUNCTION public.trg_notice_expense() FROM PUBLIC;
GRANT ALL ON FUNCTION public.trg_notice_expense() TO authenticated;
GRANT ALL ON FUNCTION public.trg_notice_expense() TO service_role;

-- ACL: FUNCTION trg_notice_fund_move()
REVOKE ALL ON FUNCTION public.trg_notice_fund_move() FROM PUBLIC;
GRANT ALL ON FUNCTION public.trg_notice_fund_move() TO authenticated;
GRANT ALL ON FUNCTION public.trg_notice_fund_move() TO service_role;

-- ACL: FUNCTION trg_notice_liquidation()
REVOKE ALL ON FUNCTION public.trg_notice_liquidation() FROM PUBLIC;
GRANT ALL ON FUNCTION public.trg_notice_liquidation() TO authenticated;
GRANT ALL ON FUNCTION public.trg_notice_liquidation() TO service_role;

-- ACL: FUNCTION trg_notice_loan()
REVOKE ALL ON FUNCTION public.trg_notice_loan() FROM PUBLIC;
GRANT ALL ON FUNCTION public.trg_notice_loan() TO authenticated;
GRANT ALL ON FUNCTION public.trg_notice_loan() TO service_role;

-- ACL: FUNCTION trg_notice_payment()
REVOKE ALL ON FUNCTION public.trg_notice_payment() FROM PUBLIC;
GRANT ALL ON FUNCTION public.trg_notice_payment() TO authenticated;
GRANT ALL ON FUNCTION public.trg_notice_payment() TO service_role;

-- ACL: FUNCTION trg_notice_permissions()
REVOKE ALL ON FUNCTION public.trg_notice_permissions() FROM PUBLIC;
GRANT ALL ON FUNCTION public.trg_notice_permissions() TO authenticated;
GRANT ALL ON FUNCTION public.trg_notice_permissions() TO service_role;

-- ACL: FUNCTION trg_notice_route_change()
REVOKE ALL ON FUNCTION public.trg_notice_route_change() FROM PUBLIC;
GRANT ALL ON FUNCTION public.trg_notice_route_change() TO authenticated;
GRANT ALL ON FUNCTION public.trg_notice_route_change() TO service_role;

-- ACL: FUNCTION trg_street_reconcile()
REVOKE ALL ON FUNCTION public.trg_street_reconcile() FROM PUBLIC;
GRANT ALL ON FUNCTION public.trg_street_reconcile() TO authenticated;
GRANT ALL ON FUNCTION public.trg_street_reconcile() TO service_role;

-- ACL: FUNCTION validate_route_staff()
REVOKE ALL ON FUNCTION public.validate_route_staff() FROM PUBLIC;
GRANT ALL ON FUNCTION public.validate_route_staff() TO service_role;

-- ACL: TABLE collector_ratings
GRANT ALL ON TABLE public.collector_ratings TO authenticated;
GRANT ALL ON TABLE public.collector_ratings TO service_role;

-- ACL: TABLE commission_rules
GRANT ALL ON TABLE public.commission_rules TO authenticated;
GRANT ALL ON TABLE public.commission_rules TO service_role;

-- ACL: TABLE customer_sup_ratings
GRANT ALL ON TABLE public.customer_sup_ratings TO authenticated;
GRANT ALL ON TABLE public.customer_sup_ratings TO service_role;

-- ACL: TABLE loans
GRANT ALL ON TABLE public.loans TO authenticated;
GRANT ALL ON TABLE public.loans TO service_role;

-- ACL: TABLE route_assignments
GRANT ALL ON TABLE public.route_assignments TO service_role;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.route_assignments TO authenticated;

-- ACL: TABLE route_day_cuts
GRANT ALL ON TABLE public.route_day_cuts TO authenticated;
GRANT ALL ON TABLE public.route_day_cuts TO service_role;

-- ACL: TABLE route_fund_moves
GRANT ALL ON TABLE public.route_fund_moves TO authenticated;
GRANT ALL ON TABLE public.route_fund_moves TO service_role;

-- ACL: TABLE route_liquidations
GRANT ALL ON TABLE public.route_liquidations TO authenticated;
GRANT ALL ON TABLE public.route_liquidations TO service_role;

-- ACL: TABLE route_notices
GRANT ALL ON TABLE public.route_notices TO authenticated;
GRANT ALL ON TABLE public.route_notices TO service_role;

-- ACL: TABLE route_settlements
GRANT ALL ON TABLE public.route_settlements TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.route_settlements TO authenticated;

-- ACL: TABLE route_supervision_log
GRANT ALL ON TABLE public.route_supervision_log TO authenticated;
GRANT ALL ON TABLE public.route_supervision_log TO service_role;

-- ACL: SEQUENCE route_supervision_log_id_seq
GRANT ALL ON SEQUENCE public.route_supervision_log_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.route_supervision_log_id_seq TO service_role;

-- ACL: TABLE route_supervisions
GRANT ALL ON TABLE public.route_supervisions TO authenticated;
GRANT ALL ON TABLE public.route_supervisions TO service_role;

-- ACL: TABLE street_plan
GRANT ALL ON TABLE public.street_plan TO service_role;

-- ACL: TABLE street_requests
GRANT ALL ON TABLE public.street_requests TO service_role;

-- ACL: TABLE v_commissions
GRANT ALL ON TABLE public.v_commissions TO authenticated;
GRANT ALL ON TABLE public.v_commissions TO service_role;

-- ACL: TABLE v_my_route_today
GRANT ALL ON TABLE public.v_my_route_today TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.v_my_route_today TO authenticated;

-- ACL: TABLE visits
GRANT ALL ON TABLE public.visits TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.visits TO authenticated;
