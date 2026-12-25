-- Sin tema asignado (agregar en scripts/schema/temas.py)
-- Generado desde la base de datos real por scripts/schema/dividir.py. No editar a mano:
-- los cambios se hacen con una migración nueva en supabase/migrations/.

-- ======================================================================
-- Tablas
-- ======================================================================

-- TABLE: hotel_rooms
CREATE TABLE public.hotel_rooms (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    room_type_id uuid NOT NULL,
    number text NOT NULL,
    floor text,
    hk_status text DEFAULT 'clean'::text NOT NULL,
    hk_note text,
    hk_at timestamp with time zone,
    hk_by uuid,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    deleted_at timestamp with time zone,
    CONSTRAINT hotel_rooms_floor_check CHECK (((floor IS NULL) OR (length(floor) <= 20))),
    CONSTRAINT hotel_rooms_hk_note_check CHECK (((hk_note IS NULL) OR (length(hk_note) <= 300))),
    CONSTRAINT hotel_rooms_hk_status_check CHECK ((hk_status = ANY (ARRAY['dirty'::text, 'clean'::text, 'inspected'::text, 'out_of_service'::text]))),
    CONSTRAINT hotel_rooms_number_check CHECK (((length(TRIM(BOTH FROM number)) >= 1) AND (length(TRIM(BOTH FROM number)) <= 12)))
);

-- TABLE: hotel_stays
CREATE TABLE public.hotel_stays (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    room_id uuid NOT NULL,
    customer_id uuid NOT NULL,
    order_id uuid NOT NULL,
    status text DEFAULT 'reserved'::text NOT NULL,
    arrival date NOT NULL,
    departure date NOT NULL,
    adults integer DEFAULT 1 NOT NULL,
    children integer DEFAULT 0 NOT NULL,
    rate numeric(12,2) NOT NULL,
    channel text DEFAULT 'phone'::text NOT NULL,
    notes text,
    checked_in_at timestamp with time zone,
    checked_in_by uuid,
    checked_out_at timestamp with time zone,
    checked_out_by uuid,
    cancelled_at timestamp with time zone,
    cancelled_by uuid,
    cancel_reason text,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT hotel_stays_adults_check CHECK (((adults >= 1) AND (adults <= 20))),
    CONSTRAINT hotel_stays_cancel_reason_check CHECK (((cancel_reason IS NULL) OR (length(cancel_reason) <= 200))),
    CONSTRAINT hotel_stays_channel_check CHECK ((channel = ANY (ARRAY['walk_in'::text, 'phone'::text, 'message'::text, 'web'::text, 'agency'::text]))),
    CONSTRAINT hotel_stays_check CHECK ((departure > arrival)),
    CONSTRAINT hotel_stays_check1 CHECK (((departure - arrival) <= 365)),
    CONSTRAINT hotel_stays_children_check CHECK (((children >= 0) AND (children <= 20))),
    CONSTRAINT hotel_stays_notes_check CHECK (((notes IS NULL) OR (length(notes) <= 500))),
    CONSTRAINT hotel_stays_rate_check CHECK ((rate >= (0)::numeric)),
    CONSTRAINT hotel_stays_status_check CHECK ((status = ANY (ARRAY['reserved'::text, 'in_house'::text, 'checked_out'::text, 'cancelled'::text, 'no_show'::text])))
);

-- TABLE: mb_memberships
CREATE TABLE public.mb_memberships (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    customer_id uuid NOT NULL,
    plan_id uuid NOT NULL,
    group_id uuid,
    trainer_id uuid,
    parent_id uuid,
    agreement_id uuid,
    status text DEFAULT 'active'::text NOT NULL,
    starts_on date NOT NULL,
    ends_on date NOT NULL,
    sessions_left integer,
    price numeric(12,2) NOT NULL,
    periods_issued integer DEFAULT 0 NOT NULL,
    frozen_from date,
    frozen_until date,
    freeze_note text,
    cancelled_at timestamp with time zone,
    cancelled_by uuid,
    cancel_reason text,
    final_score numeric(6,2),
    certificate_no integer,
    certified_at timestamp with time zone,
    certified_by uuid,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT mb_memberships_cancel_reason_check CHECK (((cancel_reason IS NULL) OR (length(cancel_reason) <= 200))),
    CONSTRAINT mb_memberships_check CHECK ((ends_on >= starts_on)),
    CONSTRAINT mb_memberships_check1 CHECK (((frozen_until IS NULL) OR (frozen_until >= frozen_from))),
    CONSTRAINT mb_memberships_freeze_note_check CHECK (((freeze_note IS NULL) OR (length(freeze_note) <= 200))),
    CONSTRAINT mb_memberships_price_check CHECK ((price >= (0)::numeric)),
    CONSTRAINT mb_memberships_sessions_left_check CHECK ((sessions_left >= 0)),
    CONSTRAINT mb_memberships_status_check CHECK ((status = ANY (ARRAY['active'::text, 'cancelled'::text])))
);

-- TABLE: mb_groups
CREATE TABLE public.mb_groups (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    name text NOT NULL,
    plan_id uuid,
    staff_id uuid,
    capacity integer NOT NULL,
    weekdays smallint[] NOT NULL,
    start_time time without time zone NOT NULL,
    end_time time without time zone NOT NULL,
    starts_on date NOT NULL,
    ends_on date,
    cancel_hours integer,
    penalty_days integer DEFAULT 0 NOT NULL,
    pay_per_class numeric(12,2) DEFAULT 0 NOT NULL,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    deleted_at timestamp with time zone,
    CONSTRAINT mb_groups_cancel_hours_check CHECK (((cancel_hours >= 1) AND (cancel_hours <= 72))),
    CONSTRAINT mb_groups_capacity_check CHECK (((capacity >= 1) AND (capacity <= 500))),
    CONSTRAINT mb_groups_check CHECK ((end_time > start_time)),
    CONSTRAINT mb_groups_check1 CHECK (((ends_on IS NULL) OR (ends_on >= starts_on))),
    CONSTRAINT mb_groups_name_check CHECK (((length(TRIM(BOTH FROM name)) >= 1) AND (length(TRIM(BOTH FROM name)) <= 60))),
    CONSTRAINT mb_groups_pay_per_class_check CHECK ((pay_per_class >= (0)::numeric)),
    CONSTRAINT mb_groups_penalty_days_check CHECK (((penalty_days >= 0) AND (penalty_days <= 30))),
    CONSTRAINT mb_groups_weekdays_check CHECK ((((array_length(weekdays, 1) >= 1) AND (array_length(weekdays, 1) <= 7)) AND (weekdays <@ ARRAY[(1)::smallint, (2)::smallint, (3)::smallint, (4)::smallint, (5)::smallint, (6)::smallint, (7)::smallint])))
);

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
    reviewed_at timestamp with time zone,
    reviewed_by uuid,
    review_note text,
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

-- TABLE: dispensations
CREATE TABLE public.dispensations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    order_id uuid NOT NULL,
    order_item_id uuid NOT NULL,
    product_id uuid NOT NULL,
    qty numeric(12,3) NOT NULL,
    controlled boolean DEFAULT false NOT NULL,
    rx_number text NOT NULL,
    doctor text NOT NULL,
    patient text,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT dispensations_doctor_check CHECK (((length(doctor) >= 1) AND (length(doctor) <= 120))),
    CONSTRAINT dispensations_patient_check CHECK (((patient IS NULL) OR (length(patient) <= 120))),
    CONSTRAINT dispensations_qty_check CHECK ((qty > (0)::numeric)),
    CONSTRAINT dispensations_rx_number_check CHECK (((length(rx_number) >= 1) AND (length(rx_number) <= 60)))
);

-- TABLE: hotel_guests
CREATE TABLE public.hotel_guests (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    stay_id uuid NOT NULL,
    is_primary boolean DEFAULT false NOT NULL,
    full_name text NOT NULL,
    doc_type text NOT NULL,
    doc_number text NOT NULL,
    nationality text NOT NULL,
    birth_date date,
    profession text,
    origin text,
    destination text,
    phone text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT hotel_guests_destination_check CHECK (((destination IS NULL) OR (length(destination) <= 80))),
    CONSTRAINT hotel_guests_doc_number_check CHECK (((length(TRIM(BOTH FROM doc_number)) >= 1) AND (length(TRIM(BOTH FROM doc_number)) <= 30))),
    CONSTRAINT hotel_guests_doc_type_check CHECK ((doc_type = ANY (ARRAY['ci'::text, 'passport'::text, 'dni'::text, 'other'::text]))),
    CONSTRAINT hotel_guests_full_name_check CHECK (((length(TRIM(BOTH FROM full_name)) >= 1) AND (length(TRIM(BOTH FROM full_name)) <= 120))),
    CONSTRAINT hotel_guests_nationality_check CHECK ((nationality ~ '^[A-Z]{2}$'::text)),
    CONSTRAINT hotel_guests_origin_check CHECK (((origin IS NULL) OR (length(origin) <= 80))),
    CONSTRAINT hotel_guests_phone_check CHECK (((phone IS NULL) OR (length(phone) <= 30))),
    CONSTRAINT hotel_guests_profession_check CHECK (((profession IS NULL) OR (length(profession) <= 60)))
);

-- TABLE: hotel_room_types
CREATE TABLE public.hotel_room_types (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    name text NOT NULL,
    capacity integer DEFAULT 2 NOT NULL,
    rate numeric(12,2) NOT NULL,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    deleted_at timestamp with time zone,
    CONSTRAINT hotel_room_types_capacity_check CHECK (((capacity >= 1) AND (capacity <= 20))),
    CONSTRAINT hotel_room_types_name_check CHECK (((length(TRIM(BOTH FROM name)) >= 1) AND (length(TRIM(BOTH FROM name)) <= 60))),
    CONSTRAINT hotel_room_types_rate_check CHECK ((rate >= (0)::numeric))
);

-- TABLE: hotel_stay_deposits
CREATE TABLE public.hotel_stay_deposits (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    stay_id uuid NOT NULL,
    payment_id uuid NOT NULL,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: hotel_stay_orders
CREATE TABLE public.hotel_stay_orders (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    stay_id uuid NOT NULL,
    order_id uuid NOT NULL,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: mb_agreements
CREATE TABLE public.mb_agreements (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    name text NOT NULL,
    discount_pct numeric(5,2) NOT NULL,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    deleted_at timestamp with time zone,
    CONSTRAINT mb_agreements_discount_pct_check CHECK (((discount_pct > (0)::numeric) AND (discount_pct <= (90)::numeric))),
    CONSTRAINT mb_agreements_name_check CHECK (((length(TRIM(BOTH FROM name)) >= 1) AND (length(TRIM(BOTH FROM name)) <= 80)))
);

-- TABLE: mb_attendance
CREATE TABLE public.mb_attendance (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    group_id uuid NOT NULL,
    session_date date NOT NULL,
    membership_id uuid NOT NULL,
    present boolean NOT NULL,
    created_by uuid DEFAULT auth.uid(),
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: mb_bookings
CREATE TABLE public.mb_bookings (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    group_id uuid NOT NULL,
    session_date date NOT NULL,
    membership_id uuid NOT NULL,
    status text DEFAULT 'booked'::text NOT NULL,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT mb_bookings_status_check CHECK ((status = ANY (ARRAY['booked'::text, 'cancelled'::text])))
);

-- TABLE: mb_checkins
CREATE TABLE public.mb_checkins (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    membership_id uuid NOT NULL,
    customer_id uuid NOT NULL,
    checked_in_on date NOT NULL,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: mb_consents
CREATE TABLE public.mb_consents (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    customer_id uuid NOT NULL,
    signer_name text NOT NULL,
    consent_text text NOT NULL,
    health jsonb DEFAULT '{}'::jsonb NOT NULL,
    health_flag boolean DEFAULT false NOT NULL,
    health_note text,
    signature text NOT NULL,
    signed_at timestamp with time zone DEFAULT now() NOT NULL,
    created_by uuid DEFAULT auth.uid(),
    CONSTRAINT mb_consents_health_note_check CHECK (((health_note IS NULL) OR (length(health_note) <= 500))),
    CONSTRAINT mb_consents_signature_check CHECK (((length(signature) >= 100) AND (length(signature) <= 300000))),
    CONSTRAINT mb_consents_signer_name_check CHECK (((length(TRIM(BOTH FROM signer_name)) >= 3) AND (length(TRIM(BOTH FROM signer_name)) <= 120)))
);

-- TABLE: mb_contacts
CREATE TABLE public.mb_contacts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    membership_id uuid NOT NULL,
    kind text NOT NULL,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT mb_contacts_kind_check CHECK ((kind = ANY (ARRAY['expiring'::text, 'expired'::text, 'inactive'::text, 'booked'::text, 'trial'::text, 'birthday'::text, 'milestone'::text, 'dropping'::text])))
);

-- TABLE: mb_dues
CREATE TABLE public.mb_dues (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    membership_id uuid NOT NULL,
    number integer NOT NULL,
    period_from date NOT NULL,
    period_to date NOT NULL,
    order_id uuid NOT NULL,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: mb_grades
CREATE TABLE public.mb_grades (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    membership_id uuid NOT NULL,
    label text NOT NULL,
    score numeric(7,2) NOT NULL,
    max_score numeric(7,2) NOT NULL,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT mb_grades_check CHECK (((score >= (0)::numeric) AND (score <= max_score))),
    CONSTRAINT mb_grades_label_check CHECK (((length(TRIM(BOTH FROM label)) >= 1) AND (length(TRIM(BOTH FROM label)) <= 60))),
    CONSTRAINT mb_grades_max_score_check CHECK (((max_score > (0)::numeric) AND (max_score <= (1000)::numeric)))
);

-- TABLE: mb_penalties
CREATE TABLE public.mb_penalties (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    membership_id uuid NOT NULL,
    group_id uuid NOT NULL,
    session_date date NOT NULL,
    kind text NOT NULL,
    block_until date,
    session_taken boolean DEFAULT false NOT NULL,
    waived_at timestamp with time zone,
    waived_by uuid,
    waive_note text,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT mb_penalties_kind_check CHECK ((kind = ANY (ARRAY['late_cancel'::text, 'no_show'::text]))),
    CONSTRAINT mb_penalties_waive_note_check CHECK (((waive_note IS NULL) OR (length(waive_note) <= 200)))
);

-- TABLE: mb_people
CREATE TABLE public.mb_people (
    customer_id uuid NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    birth_date date,
    card_code text,
    card_issued_at timestamp with time zone,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT mb_people_birth_date_check CHECK (((birth_date >= '1900-01-01'::date) AND (birth_date <= '2100-01-01'::date))),
    CONSTRAINT mb_people_card_code_check CHECK ((card_code ~ '^VX[0-9A-Z]{10}$'::text))
);

-- TABLE: mb_plan_changes
CREATE TABLE public.mb_plan_changes (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    membership_id uuid NOT NULL,
    from_plan uuid NOT NULL,
    to_plan uuid NOT NULL,
    days_left integer NOT NULL,
    credit numeric(12,2) NOT NULL,
    charge numeric(12,2) NOT NULL,
    days_added integer DEFAULT 0 NOT NULL,
    order_id uuid,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: mb_plans
CREATE TABLE public.mb_plans (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    name text NOT NULL,
    kind text NOT NULL,
    period_days integer NOT NULL,
    sessions integer,
    price numeric(12,2) NOT NULL,
    enrollment_fee numeric(12,2) DEFAULT 0 NOT NULL,
    periods integer,
    requires_group boolean DEFAULT false NOT NULL,
    trial boolean DEFAULT false NOT NULL,
    personal boolean DEFAULT false NOT NULL,
    commission_pct numeric(5,2) DEFAULT 0 NOT NULL,
    seats integer DEFAULT 1 NOT NULL,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    deleted_at timestamp with time zone,
    CONSTRAINT mb_plans_check CHECK (((kind = 'sessions'::text) = (sessions IS NOT NULL))),
    CONSTRAINT mb_plans_check1 CHECK (((kind = 'period'::text) OR (periods IS NULL))),
    CONSTRAINT mb_plans_check2 CHECK (((NOT personal) OR (kind = 'sessions'::text))),
    CONSTRAINT mb_plans_check3 CHECK ((NOT (trial AND personal))),
    CONSTRAINT mb_plans_check4 CHECK ((NOT (requires_group AND (trial OR personal)))),
    CONSTRAINT mb_plans_check5 CHECK ((personal OR (commission_pct = (0)::numeric))),
    CONSTRAINT mb_plans_check6 CHECK (((seats = 1) OR ((kind = 'period'::text) AND (NOT trial) AND (NOT personal) AND (NOT requires_group)))),
    CONSTRAINT mb_plans_commission_pct_check CHECK (((commission_pct >= (0)::numeric) AND (commission_pct <= (100)::numeric))),
    CONSTRAINT mb_plans_enrollment_fee_check CHECK ((enrollment_fee >= (0)::numeric)),
    CONSTRAINT mb_plans_kind_check CHECK ((kind = ANY (ARRAY['period'::text, 'sessions'::text]))),
    CONSTRAINT mb_plans_name_check CHECK (((length(TRIM(BOTH FROM name)) >= 1) AND (length(TRIM(BOTH FROM name)) <= 60))),
    CONSTRAINT mb_plans_period_days_check CHECK (((period_days >= 1) AND (period_days <= 366))),
    CONSTRAINT mb_plans_periods_check CHECK (((periods >= 1) AND (periods <= 60))),
    CONSTRAINT mb_plans_price_check CHECK ((price >= (0)::numeric)),
    CONSTRAINT mb_plans_seats_check CHECK (((seats >= 1) AND (seats <= 10))),
    CONSTRAINT mb_plans_sessions_check CHECK (((sessions >= 1) AND (sessions <= 500)))
);

-- TABLE: mb_progress
CREATE TABLE public.mb_progress (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    customer_id uuid NOT NULL,
    measured_on date NOT NULL,
    weight_kg numeric(5,1),
    body_fat_pct numeric(4,1),
    muscle_kg numeric(5,1),
    waist_cm numeric(5,1),
    goal text,
    note text,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT mb_progress_body_fat_pct_check CHECK (((body_fat_pct >= (1)::numeric) AND (body_fat_pct <= (80)::numeric))),
    CONSTRAINT mb_progress_check CHECK (((COALESCE(weight_kg, body_fat_pct, muscle_kg, waist_cm) IS NOT NULL) OR (goal IS NOT NULL) OR (note IS NOT NULL))),
    CONSTRAINT mb_progress_goal_check CHECK (((goal IS NULL) OR (length(goal) <= 120))),
    CONSTRAINT mb_progress_muscle_kg_check CHECK (((muscle_kg >= (1)::numeric) AND (muscle_kg <= (300)::numeric))),
    CONSTRAINT mb_progress_note_check CHECK (((note IS NULL) OR (length(note) <= 300))),
    CONSTRAINT mb_progress_waist_cm_check CHECK (((waist_cm >= (20)::numeric) AND (waist_cm <= (300)::numeric))),
    CONSTRAINT mb_progress_weight_kg_check CHECK (((weight_kg >= (1)::numeric) AND (weight_kg <= (500)::numeric)))
);

-- TABLE: mb_settings
CREATE TABLE public.mb_settings (
    branch_id uuid NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    consent_text text,
    consent_required boolean DEFAULT false NOT NULL,
    updated_by uuid DEFAULT auth.uid(),
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT mb_settings_consent_text_check CHECK (((consent_text IS NULL) OR (length(consent_text) <= 6000)))
);

-- TABLE: mb_training
CREATE TABLE public.mb_training (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    membership_id uuid NOT NULL,
    trainer_id uuid NOT NULL,
    session_on date NOT NULL,
    unit_price numeric(12,2) NOT NULL,
    commission numeric(12,2) NOT NULL,
    note text,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT mb_training_commission_check CHECK ((commission >= (0)::numeric)),
    CONSTRAINT mb_training_note_check CHECK (((note IS NULL) OR (length(note) <= 200))),
    CONSTRAINT mb_training_unit_price_check CHECK ((unit_price >= (0)::numeric))
);

-- TABLE: mb_waitlist
CREATE TABLE public.mb_waitlist (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    group_id uuid NOT NULL,
    session_date date NOT NULL,
    membership_id uuid NOT NULL,
    status text DEFAULT 'waiting'::text NOT NULL,
    booking_id uuid,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT mb_waitlist_status_check CHECK ((status = ANY (ARRAY['waiting'::text, 'booked'::text, 'left'::text, 'expired'::text])))
);

-- TABLE: quote_items
CREATE TABLE public.quote_items (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    quote_id uuid NOT NULL,
    product_id uuid NOT NULL,
    description text NOT NULL,
    qty numeric(12,3) NOT NULL,
    unit_price numeric(14,2) NOT NULL,
    tier text,
    "position" integer DEFAULT 0 NOT NULL,
    CONSTRAINT quote_items_qty_check CHECK ((qty > (0)::numeric)),
    CONSTRAINT quote_items_tier_check CHECK ((tier = 'wholesale'::text)),
    CONSTRAINT quote_items_unit_price_check CHECK ((unit_price >= (0)::numeric))
);

-- TABLE: quotes
CREATE TABLE public.quotes (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    number integer NOT NULL,
    customer_id uuid,
    currency character(3) NOT NULL,
    total numeric(14,2) DEFAULT 0 NOT NULL,
    valid_until date NOT NULL,
    notes text,
    status text DEFAULT 'open'::text NOT NULL,
    order_id uuid,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT quotes_status_check CHECK ((status = ANY (ARRAY['open'::text, 'converted'::text, 'cancelled'::text]))),
    CONSTRAINT quotes_total_check CHECK ((total >= (0)::numeric))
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

-- TABLE: shipments
CREATE TABLE public.shipments (
    order_id uuid NOT NULL,
    org_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    kind text NOT NULL,
    zone_id uuid,
    pickup_address text,
    recipient_name text NOT NULL,
    recipient_phone text,
    cargo text NOT NULL,
    vehicle_plate text,
    scheduled_on date,
    payer text NOT NULL,
    collect_on_delivery numeric(14,2) DEFAULT 0 NOT NULL,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT shipments_collect_on_delivery_check CHECK ((collect_on_delivery >= (0)::numeric)),
    CONSTRAINT shipments_kind_check CHECK ((kind = ANY (ARRAY['courier'::text, 'freight'::text]))),
    CONSTRAINT shipments_payer_check CHECK ((payer = ANY (ARRAY['sender'::text, 'recipient'::text, 'credit'::text])))
);

-- SEQUENCE: subscription_receipt_seq
CREATE SEQUENCE public.subscription_receipt_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

-- TABLE: subscription_voids
CREATE TABLE public.subscription_voids (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    event_id uuid NOT NULL,
    org_id uuid NOT NULL,
    reason text NOT NULL,
    voided_by uuid DEFAULT auth.uid() NOT NULL,
    voided_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT subscription_voids_reason_check CHECK (((length(TRIM(BOTH FROM reason)) >= 3) AND (length(TRIM(BOTH FROM reason)) <= 500)))
);

-- TABLE: used_purchases
CREATE TABLE public.used_purchases (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    unit_id uuid NOT NULL,
    product_id uuid NOT NULL,
    customer_id uuid NOT NULL,
    seller_doc text NOT NULL,
    doc_front_path text NOT NULL,
    doc_back_path text,
    consent_at timestamp with time zone DEFAULT now() NOT NULL,
    att_result text,
    att_checked_by uuid,
    att_checked_at timestamp with time zone,
    tests jsonb DEFAULT '{}'::jsonb NOT NULL,
    notes text,
    price numeric(14,2) NOT NULL,
    pay_method public.payment_method NOT NULL,
    cash_movement_id uuid,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    seller_photo_path text,
    CONSTRAINT used_purchases_att_result_check CHECK ((att_result = ANY (ARRAY['clear'::text, 'reported'::text]))),
    CONSTRAINT used_purchases_price_check CHECK ((price > (0)::numeric))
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

-- CONSTRAINT: dispensations dispensations_pkey
ALTER TABLE ONLY public.dispensations
    ADD CONSTRAINT dispensations_pkey PRIMARY KEY (id);

-- CONSTRAINT: hotel_guests hotel_guests_pkey
ALTER TABLE ONLY public.hotel_guests
    ADD CONSTRAINT hotel_guests_pkey PRIMARY KEY (id);

-- CONSTRAINT: hotel_room_types hotel_room_types_pkey
ALTER TABLE ONLY public.hotel_room_types
    ADD CONSTRAINT hotel_room_types_pkey PRIMARY KEY (id);

-- CONSTRAINT: hotel_rooms hotel_rooms_pkey
ALTER TABLE ONLY public.hotel_rooms
    ADD CONSTRAINT hotel_rooms_pkey PRIMARY KEY (id);

-- CONSTRAINT: hotel_stay_deposits hotel_stay_deposits_payment_id_key
ALTER TABLE ONLY public.hotel_stay_deposits
    ADD CONSTRAINT hotel_stay_deposits_payment_id_key UNIQUE (payment_id);

-- CONSTRAINT: hotel_stay_deposits hotel_stay_deposits_pkey
ALTER TABLE ONLY public.hotel_stay_deposits
    ADD CONSTRAINT hotel_stay_deposits_pkey PRIMARY KEY (id);

-- CONSTRAINT: hotel_stay_orders hotel_stay_orders_order_id_key
ALTER TABLE ONLY public.hotel_stay_orders
    ADD CONSTRAINT hotel_stay_orders_order_id_key UNIQUE (order_id);

-- CONSTRAINT: hotel_stay_orders hotel_stay_orders_pkey
ALTER TABLE ONLY public.hotel_stay_orders
    ADD CONSTRAINT hotel_stay_orders_pkey PRIMARY KEY (id);

-- CONSTRAINT: hotel_stays hotel_stays_order_id_key
ALTER TABLE ONLY public.hotel_stays
    ADD CONSTRAINT hotel_stays_order_id_key UNIQUE (order_id);

-- CONSTRAINT: hotel_stays hotel_stays_pkey
ALTER TABLE ONLY public.hotel_stays
    ADD CONSTRAINT hotel_stays_pkey PRIMARY KEY (id);

-- CONSTRAINT: mb_agreements mb_agreements_pkey
ALTER TABLE ONLY public.mb_agreements
    ADD CONSTRAINT mb_agreements_pkey PRIMARY KEY (id);

-- CONSTRAINT: mb_attendance mb_attendance_group_id_session_date_membership_id_key
ALTER TABLE ONLY public.mb_attendance
    ADD CONSTRAINT mb_attendance_group_id_session_date_membership_id_key UNIQUE (group_id, session_date, membership_id);

-- CONSTRAINT: mb_attendance mb_attendance_pkey
ALTER TABLE ONLY public.mb_attendance
    ADD CONSTRAINT mb_attendance_pkey PRIMARY KEY (id);

-- CONSTRAINT: mb_bookings mb_bookings_pkey
ALTER TABLE ONLY public.mb_bookings
    ADD CONSTRAINT mb_bookings_pkey PRIMARY KEY (id);

-- CONSTRAINT: mb_checkins mb_checkins_pkey
ALTER TABLE ONLY public.mb_checkins
    ADD CONSTRAINT mb_checkins_pkey PRIMARY KEY (id);

-- CONSTRAINT: mb_consents mb_consents_pkey
ALTER TABLE ONLY public.mb_consents
    ADD CONSTRAINT mb_consents_pkey PRIMARY KEY (id);

-- CONSTRAINT: mb_contacts mb_contacts_pkey
ALTER TABLE ONLY public.mb_contacts
    ADD CONSTRAINT mb_contacts_pkey PRIMARY KEY (id);

-- CONSTRAINT: mb_dues mb_dues_membership_id_number_key
ALTER TABLE ONLY public.mb_dues
    ADD CONSTRAINT mb_dues_membership_id_number_key UNIQUE (membership_id, number);

-- CONSTRAINT: mb_dues mb_dues_order_id_key
ALTER TABLE ONLY public.mb_dues
    ADD CONSTRAINT mb_dues_order_id_key UNIQUE (order_id);

-- CONSTRAINT: mb_dues mb_dues_pkey
ALTER TABLE ONLY public.mb_dues
    ADD CONSTRAINT mb_dues_pkey PRIMARY KEY (id);

-- CONSTRAINT: mb_grades mb_grades_pkey
ALTER TABLE ONLY public.mb_grades
    ADD CONSTRAINT mb_grades_pkey PRIMARY KEY (id);

-- CONSTRAINT: mb_groups mb_groups_pkey
ALTER TABLE ONLY public.mb_groups
    ADD CONSTRAINT mb_groups_pkey PRIMARY KEY (id);

-- CONSTRAINT: mb_memberships mb_memberships_pkey
ALTER TABLE ONLY public.mb_memberships
    ADD CONSTRAINT mb_memberships_pkey PRIMARY KEY (id);

-- CONSTRAINT: mb_penalties mb_penalties_membership_id_group_id_session_date_key
ALTER TABLE ONLY public.mb_penalties
    ADD CONSTRAINT mb_penalties_membership_id_group_id_session_date_key UNIQUE (membership_id, group_id, session_date);

-- CONSTRAINT: mb_penalties mb_penalties_pkey
ALTER TABLE ONLY public.mb_penalties
    ADD CONSTRAINT mb_penalties_pkey PRIMARY KEY (id);

-- CONSTRAINT: mb_people mb_people_card_code_key
ALTER TABLE ONLY public.mb_people
    ADD CONSTRAINT mb_people_card_code_key UNIQUE (card_code);

-- CONSTRAINT: mb_people mb_people_pkey
ALTER TABLE ONLY public.mb_people
    ADD CONSTRAINT mb_people_pkey PRIMARY KEY (customer_id);

-- CONSTRAINT: mb_plan_changes mb_plan_changes_pkey
ALTER TABLE ONLY public.mb_plan_changes
    ADD CONSTRAINT mb_plan_changes_pkey PRIMARY KEY (id);

-- CONSTRAINT: mb_plans mb_plans_pkey
ALTER TABLE ONLY public.mb_plans
    ADD CONSTRAINT mb_plans_pkey PRIMARY KEY (id);

-- CONSTRAINT: mb_progress mb_progress_customer_id_branch_id_measured_on_key
ALTER TABLE ONLY public.mb_progress
    ADD CONSTRAINT mb_progress_customer_id_branch_id_measured_on_key UNIQUE (customer_id, branch_id, measured_on);

-- CONSTRAINT: mb_progress mb_progress_pkey
ALTER TABLE ONLY public.mb_progress
    ADD CONSTRAINT mb_progress_pkey PRIMARY KEY (id);

-- CONSTRAINT: mb_settings mb_settings_pkey
ALTER TABLE ONLY public.mb_settings
    ADD CONSTRAINT mb_settings_pkey PRIMARY KEY (branch_id);

-- CONSTRAINT: mb_training mb_training_pkey
ALTER TABLE ONLY public.mb_training
    ADD CONSTRAINT mb_training_pkey PRIMARY KEY (id);

-- CONSTRAINT: mb_waitlist mb_waitlist_pkey
ALTER TABLE ONLY public.mb_waitlist
    ADD CONSTRAINT mb_waitlist_pkey PRIMARY KEY (id);

-- CONSTRAINT: quote_items quote_items_pkey
ALTER TABLE ONLY public.quote_items
    ADD CONSTRAINT quote_items_pkey PRIMARY KEY (id);

-- CONSTRAINT: quotes quotes_company_id_number_key
ALTER TABLE ONLY public.quotes
    ADD CONSTRAINT quotes_company_id_number_key UNIQUE (company_id, number);

-- CONSTRAINT: quotes quotes_pkey
ALTER TABLE ONLY public.quotes
    ADD CONSTRAINT quotes_pkey PRIMARY KEY (id);

-- CONSTRAINT: receipt_counters receipt_counters_pkey
ALTER TABLE ONLY public.receipt_counters
    ADD CONSTRAINT receipt_counters_pkey PRIMARY KEY (company_id, kind);

-- CONSTRAINT: sale_units sale_units_pkey
ALTER TABLE ONLY public.sale_units
    ADD CONSTRAINT sale_units_pkey PRIMARY KEY (id);

-- CONSTRAINT: shipments shipments_pkey
ALTER TABLE ONLY public.shipments
    ADD CONSTRAINT shipments_pkey PRIMARY KEY (order_id);

-- CONSTRAINT: subscription_voids subscription_voids_event_id_key
ALTER TABLE ONLY public.subscription_voids
    ADD CONSTRAINT subscription_voids_event_id_key UNIQUE (event_id);

-- CONSTRAINT: subscription_voids subscription_voids_pkey
ALTER TABLE ONLY public.subscription_voids
    ADD CONSTRAINT subscription_voids_pkey PRIMARY KEY (id);

-- CONSTRAINT: used_purchases used_purchases_pkey
ALTER TABLE ONLY public.used_purchases
    ADD CONSTRAINT used_purchases_pkey PRIMARY KEY (id);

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

-- INDEX: dispensations_book_idx
CREATE INDEX dispensations_book_idx ON public.dispensations USING btree (branch_id, created_at DESC) WHERE controlled;

-- INDEX: dispensations_item_idx
CREATE INDEX dispensations_item_idx ON public.dispensations USING btree (order_item_id);

-- INDEX: hotel_guests_stay_idx
CREATE INDEX hotel_guests_stay_idx ON public.hotel_guests USING btree (stay_id);

-- INDEX: hotel_room_types_name_uq
CREATE UNIQUE INDEX hotel_room_types_name_uq ON public.hotel_room_types USING btree (branch_id, lower(TRIM(BOTH FROM name))) WHERE (deleted_at IS NULL);

-- INDEX: hotel_rooms_number_uq
CREATE UNIQUE INDEX hotel_rooms_number_uq ON public.hotel_rooms USING btree (branch_id, lower(TRIM(BOTH FROM number))) WHERE (deleted_at IS NULL);

-- INDEX: hotel_stay_deposits_stay_idx
CREATE INDEX hotel_stay_deposits_stay_idx ON public.hotel_stay_deposits USING btree (stay_id);

-- INDEX: hotel_stay_orders_stay_idx
CREATE INDEX hotel_stay_orders_stay_idx ON public.hotel_stay_orders USING btree (stay_id);

-- INDEX: hotel_stays_branch_idx
CREATE INDEX hotel_stays_branch_idx ON public.hotel_stays USING btree (branch_id, arrival);

-- INDEX: hotel_stays_room_idx
CREATE INDEX hotel_stays_room_idx ON public.hotel_stays USING btree (room_id, arrival, departure) WHERE (status = ANY (ARRAY['reserved'::text, 'in_house'::text]));

-- INDEX: mb_agreements_name_uq
CREATE UNIQUE INDEX mb_agreements_name_uq ON public.mb_agreements USING btree (branch_id, lower(TRIM(BOTH FROM name))) WHERE (deleted_at IS NULL);

-- INDEX: mb_bookings_session_idx
CREATE INDEX mb_bookings_session_idx ON public.mb_bookings USING btree (group_id, session_date) WHERE (status = 'booked'::text);

-- INDEX: mb_bookings_uq
CREATE UNIQUE INDEX mb_bookings_uq ON public.mb_bookings USING btree (group_id, session_date, membership_id) WHERE (status = 'booked'::text);

-- INDEX: mb_checkins_branch_idx
CREATE INDEX mb_checkins_branch_idx ON public.mb_checkins USING btree (branch_id, checked_in_on);

-- INDEX: mb_checkins_day_uq
CREATE UNIQUE INDEX mb_checkins_day_uq ON public.mb_checkins USING btree (membership_id, checked_in_on);

-- INDEX: mb_consents_customer_idx
CREATE INDEX mb_consents_customer_idx ON public.mb_consents USING btree (customer_id, signed_at DESC);

-- INDEX: mb_contacts_membership_idx
CREATE INDEX mb_contacts_membership_idx ON public.mb_contacts USING btree (membership_id, kind, created_at);

-- INDEX: mb_grades_membership_idx
CREATE INDEX mb_grades_membership_idx ON public.mb_grades USING btree (membership_id);

-- INDEX: mb_groups_name_uq
CREATE UNIQUE INDEX mb_groups_name_uq ON public.mb_groups USING btree (branch_id, lower(TRIM(BOTH FROM name))) WHERE (deleted_at IS NULL);

-- INDEX: mb_memberships_branch_idx
CREATE INDEX mb_memberships_branch_idx ON public.mb_memberships USING btree (branch_id, status, ends_on);

-- INDEX: mb_memberships_cert_uq
CREATE UNIQUE INDEX mb_memberships_cert_uq ON public.mb_memberships USING btree (company_id, certificate_no) WHERE (certificate_no IS NOT NULL);

-- INDEX: mb_memberships_customer_idx
CREATE INDEX mb_memberships_customer_idx ON public.mb_memberships USING btree (customer_id);

-- INDEX: mb_memberships_group_idx
CREATE INDEX mb_memberships_group_idx ON public.mb_memberships USING btree (group_id) WHERE (group_id IS NOT NULL);

-- INDEX: mb_memberships_parent_idx
CREATE INDEX mb_memberships_parent_idx ON public.mb_memberships USING btree (parent_id) WHERE (parent_id IS NOT NULL);

-- INDEX: mb_memberships_trainer_idx
CREATE INDEX mb_memberships_trainer_idx ON public.mb_memberships USING btree (trainer_id) WHERE (trainer_id IS NOT NULL);

-- INDEX: mb_penalties_membership_idx
CREATE INDEX mb_penalties_membership_idx ON public.mb_penalties USING btree (membership_id, block_until) WHERE (waived_at IS NULL);

-- INDEX: mb_plans_name_uq
CREATE UNIQUE INDEX mb_plans_name_uq ON public.mb_plans USING btree (branch_id, lower(TRIM(BOTH FROM name))) WHERE (deleted_at IS NULL);

-- INDEX: mb_progress_customer_idx
CREATE INDEX mb_progress_customer_idx ON public.mb_progress USING btree (customer_id, measured_on);

-- INDEX: mb_training_branch_idx
CREATE INDEX mb_training_branch_idx ON public.mb_training USING btree (branch_id, session_on);

-- INDEX: mb_training_membership_idx
CREATE INDEX mb_training_membership_idx ON public.mb_training USING btree (membership_id);

-- INDEX: mb_training_trainer_idx
CREATE INDEX mb_training_trainer_idx ON public.mb_training USING btree (trainer_id, session_on);

-- INDEX: mb_waitlist_membership_idx
CREATE INDEX mb_waitlist_membership_idx ON public.mb_waitlist USING btree (membership_id);

-- INDEX: mb_waitlist_queue_idx
CREATE INDEX mb_waitlist_queue_idx ON public.mb_waitlist USING btree (group_id, session_date, created_at) WHERE (status = 'waiting'::text);

-- INDEX: mb_waitlist_uq
CREATE UNIQUE INDEX mb_waitlist_uq ON public.mb_waitlist USING btree (group_id, session_date, membership_id) WHERE (status = 'waiting'::text);

-- INDEX: quote_items_quote_idx
CREATE INDEX quote_items_quote_idx ON public.quote_items USING btree (quote_id);

-- INDEX: quotes_branch_idx
CREATE INDEX quotes_branch_idx ON public.quotes USING btree (branch_id, created_at DESC);

-- INDEX: sale_units_item
CREATE INDEX sale_units_item ON public.sale_units USING btree (order_item_id);

-- INDEX: sale_units_order
CREATE INDEX sale_units_order ON public.sale_units USING btree (order_id);

-- INDEX: sale_units_unit
CREATE INDEX sale_units_unit ON public.sale_units USING btree (unit_id, sold_at DESC);

-- INDEX: shipments_branch_idx
CREATE INDEX shipments_branch_idx ON public.shipments USING btree (branch_id, created_at DESC);

-- INDEX: subscription_voids_org
CREATE INDEX subscription_voids_org ON public.subscription_voids USING btree (org_id);

-- INDEX: used_purchases_branch
CREATE INDEX used_purchases_branch ON public.used_purchases USING btree (branch_id, created_at DESC);

-- INDEX: used_purchases_customer
CREATE INDEX used_purchases_customer ON public.used_purchases USING btree (customer_id);

-- INDEX: used_purchases_unit
CREATE INDEX used_purchases_unit ON public.used_purchases USING btree (unit_id, created_at DESC);

-- INDEX: workshop_appointments_day_idx
CREATE INDEX workshop_appointments_day_idx ON public.workshop_appointments USING btree (branch_id, scheduled_at);

-- INDEX: workshop_commission_payouts_idx
CREATE INDEX workshop_commission_payouts_idx ON public.workshop_commission_payouts USING btree (branch_id, user_id, period_from);

-- INDEX: workshop_packages_company_idx
CREATE INDEX workshop_packages_company_idx ON public.workshop_packages USING btree (company_id) WHERE is_active;

-- FK CONSTRAINT: app_errors app_errors_reviewed_by_fkey
ALTER TABLE ONLY public.app_errors
    ADD CONSTRAINT app_errors_reviewed_by_fkey FOREIGN KEY (reviewed_by) REFERENCES auth.users(id) ON DELETE SET NULL;

-- FK CONSTRAINT: dispensations dispensations_branch_id_fkey
ALTER TABLE ONLY public.dispensations
    ADD CONSTRAINT dispensations_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: dispensations dispensations_company_id_fkey
ALTER TABLE ONLY public.dispensations
    ADD CONSTRAINT dispensations_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: dispensations dispensations_order_id_fkey
ALTER TABLE ONLY public.dispensations
    ADD CONSTRAINT dispensations_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE CASCADE;

-- FK CONSTRAINT: dispensations dispensations_order_item_id_fkey
ALTER TABLE ONLY public.dispensations
    ADD CONSTRAINT dispensations_order_item_id_fkey FOREIGN KEY (order_item_id) REFERENCES public.order_items(id) ON DELETE CASCADE;

-- FK CONSTRAINT: dispensations dispensations_org_id_fkey
ALTER TABLE ONLY public.dispensations
    ADD CONSTRAINT dispensations_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: dispensations dispensations_product_id_fkey
ALTER TABLE ONLY public.dispensations
    ADD CONSTRAINT dispensations_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.products(id);

-- FK CONSTRAINT: hotel_guests hotel_guests_branch_id_fkey
ALTER TABLE ONLY public.hotel_guests
    ADD CONSTRAINT hotel_guests_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: hotel_guests hotel_guests_company_id_fkey
ALTER TABLE ONLY public.hotel_guests
    ADD CONSTRAINT hotel_guests_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: hotel_guests hotel_guests_org_id_fkey
ALTER TABLE ONLY public.hotel_guests
    ADD CONSTRAINT hotel_guests_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: hotel_guests hotel_guests_stay_id_fkey
ALTER TABLE ONLY public.hotel_guests
    ADD CONSTRAINT hotel_guests_stay_id_fkey FOREIGN KEY (stay_id) REFERENCES public.hotel_stays(id) ON DELETE CASCADE;

-- FK CONSTRAINT: hotel_room_types hotel_room_types_branch_id_fkey
ALTER TABLE ONLY public.hotel_room_types
    ADD CONSTRAINT hotel_room_types_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: hotel_room_types hotel_room_types_company_id_fkey
ALTER TABLE ONLY public.hotel_room_types
    ADD CONSTRAINT hotel_room_types_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: hotel_room_types hotel_room_types_org_id_fkey
ALTER TABLE ONLY public.hotel_room_types
    ADD CONSTRAINT hotel_room_types_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: hotel_rooms hotel_rooms_branch_id_fkey
ALTER TABLE ONLY public.hotel_rooms
    ADD CONSTRAINT hotel_rooms_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: hotel_rooms hotel_rooms_company_id_fkey
ALTER TABLE ONLY public.hotel_rooms
    ADD CONSTRAINT hotel_rooms_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: hotel_rooms hotel_rooms_org_id_fkey
ALTER TABLE ONLY public.hotel_rooms
    ADD CONSTRAINT hotel_rooms_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: hotel_rooms hotel_rooms_room_type_id_fkey
ALTER TABLE ONLY public.hotel_rooms
    ADD CONSTRAINT hotel_rooms_room_type_id_fkey FOREIGN KEY (room_type_id) REFERENCES public.hotel_room_types(id);

-- FK CONSTRAINT: hotel_stay_deposits hotel_stay_deposits_branch_id_fkey
ALTER TABLE ONLY public.hotel_stay_deposits
    ADD CONSTRAINT hotel_stay_deposits_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: hotel_stay_deposits hotel_stay_deposits_company_id_fkey
ALTER TABLE ONLY public.hotel_stay_deposits
    ADD CONSTRAINT hotel_stay_deposits_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: hotel_stay_deposits hotel_stay_deposits_org_id_fkey
ALTER TABLE ONLY public.hotel_stay_deposits
    ADD CONSTRAINT hotel_stay_deposits_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: hotel_stay_deposits hotel_stay_deposits_payment_id_fkey
ALTER TABLE ONLY public.hotel_stay_deposits
    ADD CONSTRAINT hotel_stay_deposits_payment_id_fkey FOREIGN KEY (payment_id) REFERENCES public.payments(id);

-- FK CONSTRAINT: hotel_stay_deposits hotel_stay_deposits_stay_id_fkey
ALTER TABLE ONLY public.hotel_stay_deposits
    ADD CONSTRAINT hotel_stay_deposits_stay_id_fkey FOREIGN KEY (stay_id) REFERENCES public.hotel_stays(id) ON DELETE CASCADE;

-- FK CONSTRAINT: hotel_stay_orders hotel_stay_orders_branch_id_fkey
ALTER TABLE ONLY public.hotel_stay_orders
    ADD CONSTRAINT hotel_stay_orders_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: hotel_stay_orders hotel_stay_orders_company_id_fkey
ALTER TABLE ONLY public.hotel_stay_orders
    ADD CONSTRAINT hotel_stay_orders_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: hotel_stay_orders hotel_stay_orders_order_id_fkey
ALTER TABLE ONLY public.hotel_stay_orders
    ADD CONSTRAINT hotel_stay_orders_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id);

-- FK CONSTRAINT: hotel_stay_orders hotel_stay_orders_org_id_fkey
ALTER TABLE ONLY public.hotel_stay_orders
    ADD CONSTRAINT hotel_stay_orders_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: hotel_stay_orders hotel_stay_orders_stay_id_fkey
ALTER TABLE ONLY public.hotel_stay_orders
    ADD CONSTRAINT hotel_stay_orders_stay_id_fkey FOREIGN KEY (stay_id) REFERENCES public.hotel_stays(id) ON DELETE CASCADE;

-- FK CONSTRAINT: hotel_stays hotel_stays_branch_id_fkey
ALTER TABLE ONLY public.hotel_stays
    ADD CONSTRAINT hotel_stays_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: hotel_stays hotel_stays_company_id_fkey
ALTER TABLE ONLY public.hotel_stays
    ADD CONSTRAINT hotel_stays_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: hotel_stays hotel_stays_customer_id_fkey
ALTER TABLE ONLY public.hotel_stays
    ADD CONSTRAINT hotel_stays_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES public.customers(id);

-- FK CONSTRAINT: hotel_stays hotel_stays_order_id_fkey
ALTER TABLE ONLY public.hotel_stays
    ADD CONSTRAINT hotel_stays_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id);

-- FK CONSTRAINT: hotel_stays hotel_stays_org_id_fkey
ALTER TABLE ONLY public.hotel_stays
    ADD CONSTRAINT hotel_stays_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: hotel_stays hotel_stays_room_id_fkey
ALTER TABLE ONLY public.hotel_stays
    ADD CONSTRAINT hotel_stays_room_id_fkey FOREIGN KEY (room_id) REFERENCES public.hotel_rooms(id);

-- FK CONSTRAINT: mb_agreements mb_agreements_branch_id_fkey
ALTER TABLE ONLY public.mb_agreements
    ADD CONSTRAINT mb_agreements_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: mb_agreements mb_agreements_company_id_fkey
ALTER TABLE ONLY public.mb_agreements
    ADD CONSTRAINT mb_agreements_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_agreements mb_agreements_org_id_fkey
ALTER TABLE ONLY public.mb_agreements
    ADD CONSTRAINT mb_agreements_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_attendance mb_attendance_branch_id_fkey
ALTER TABLE ONLY public.mb_attendance
    ADD CONSTRAINT mb_attendance_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: mb_attendance mb_attendance_company_id_fkey
ALTER TABLE ONLY public.mb_attendance
    ADD CONSTRAINT mb_attendance_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_attendance mb_attendance_group_id_fkey
ALTER TABLE ONLY public.mb_attendance
    ADD CONSTRAINT mb_attendance_group_id_fkey FOREIGN KEY (group_id) REFERENCES public.mb_groups(id);

-- FK CONSTRAINT: mb_attendance mb_attendance_membership_id_fkey
ALTER TABLE ONLY public.mb_attendance
    ADD CONSTRAINT mb_attendance_membership_id_fkey FOREIGN KEY (membership_id) REFERENCES public.mb_memberships(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_attendance mb_attendance_org_id_fkey
ALTER TABLE ONLY public.mb_attendance
    ADD CONSTRAINT mb_attendance_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_bookings mb_bookings_branch_id_fkey
ALTER TABLE ONLY public.mb_bookings
    ADD CONSTRAINT mb_bookings_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: mb_bookings mb_bookings_company_id_fkey
ALTER TABLE ONLY public.mb_bookings
    ADD CONSTRAINT mb_bookings_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_bookings mb_bookings_group_id_fkey
ALTER TABLE ONLY public.mb_bookings
    ADD CONSTRAINT mb_bookings_group_id_fkey FOREIGN KEY (group_id) REFERENCES public.mb_groups(id);

-- FK CONSTRAINT: mb_bookings mb_bookings_membership_id_fkey
ALTER TABLE ONLY public.mb_bookings
    ADD CONSTRAINT mb_bookings_membership_id_fkey FOREIGN KEY (membership_id) REFERENCES public.mb_memberships(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_bookings mb_bookings_org_id_fkey
ALTER TABLE ONLY public.mb_bookings
    ADD CONSTRAINT mb_bookings_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_checkins mb_checkins_branch_id_fkey
ALTER TABLE ONLY public.mb_checkins
    ADD CONSTRAINT mb_checkins_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: mb_checkins mb_checkins_company_id_fkey
ALTER TABLE ONLY public.mb_checkins
    ADD CONSTRAINT mb_checkins_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_checkins mb_checkins_customer_id_fkey
ALTER TABLE ONLY public.mb_checkins
    ADD CONSTRAINT mb_checkins_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES public.customers(id);

-- FK CONSTRAINT: mb_checkins mb_checkins_membership_id_fkey
ALTER TABLE ONLY public.mb_checkins
    ADD CONSTRAINT mb_checkins_membership_id_fkey FOREIGN KEY (membership_id) REFERENCES public.mb_memberships(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_checkins mb_checkins_org_id_fkey
ALTER TABLE ONLY public.mb_checkins
    ADD CONSTRAINT mb_checkins_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_consents mb_consents_branch_id_fkey
ALTER TABLE ONLY public.mb_consents
    ADD CONSTRAINT mb_consents_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: mb_consents mb_consents_company_id_fkey
ALTER TABLE ONLY public.mb_consents
    ADD CONSTRAINT mb_consents_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_consents mb_consents_customer_id_fkey
ALTER TABLE ONLY public.mb_consents
    ADD CONSTRAINT mb_consents_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES public.customers(id);

-- FK CONSTRAINT: mb_consents mb_consents_org_id_fkey
ALTER TABLE ONLY public.mb_consents
    ADD CONSTRAINT mb_consents_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_contacts mb_contacts_branch_id_fkey
ALTER TABLE ONLY public.mb_contacts
    ADD CONSTRAINT mb_contacts_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: mb_contacts mb_contacts_company_id_fkey
ALTER TABLE ONLY public.mb_contacts
    ADD CONSTRAINT mb_contacts_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_contacts mb_contacts_membership_id_fkey
ALTER TABLE ONLY public.mb_contacts
    ADD CONSTRAINT mb_contacts_membership_id_fkey FOREIGN KEY (membership_id) REFERENCES public.mb_memberships(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_contacts mb_contacts_org_id_fkey
ALTER TABLE ONLY public.mb_contacts
    ADD CONSTRAINT mb_contacts_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_dues mb_dues_branch_id_fkey
ALTER TABLE ONLY public.mb_dues
    ADD CONSTRAINT mb_dues_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: mb_dues mb_dues_company_id_fkey
ALTER TABLE ONLY public.mb_dues
    ADD CONSTRAINT mb_dues_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_dues mb_dues_membership_id_fkey
ALTER TABLE ONLY public.mb_dues
    ADD CONSTRAINT mb_dues_membership_id_fkey FOREIGN KEY (membership_id) REFERENCES public.mb_memberships(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_dues mb_dues_order_id_fkey
ALTER TABLE ONLY public.mb_dues
    ADD CONSTRAINT mb_dues_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id);

-- FK CONSTRAINT: mb_dues mb_dues_org_id_fkey
ALTER TABLE ONLY public.mb_dues
    ADD CONSTRAINT mb_dues_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_grades mb_grades_branch_id_fkey
ALTER TABLE ONLY public.mb_grades
    ADD CONSTRAINT mb_grades_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: mb_grades mb_grades_company_id_fkey
ALTER TABLE ONLY public.mb_grades
    ADD CONSTRAINT mb_grades_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_grades mb_grades_membership_id_fkey
ALTER TABLE ONLY public.mb_grades
    ADD CONSTRAINT mb_grades_membership_id_fkey FOREIGN KEY (membership_id) REFERENCES public.mb_memberships(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_grades mb_grades_org_id_fkey
ALTER TABLE ONLY public.mb_grades
    ADD CONSTRAINT mb_grades_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_groups mb_groups_branch_id_fkey
ALTER TABLE ONLY public.mb_groups
    ADD CONSTRAINT mb_groups_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: mb_groups mb_groups_company_id_fkey
ALTER TABLE ONLY public.mb_groups
    ADD CONSTRAINT mb_groups_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_groups mb_groups_org_id_fkey
ALTER TABLE ONLY public.mb_groups
    ADD CONSTRAINT mb_groups_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_groups mb_groups_plan_id_fkey
ALTER TABLE ONLY public.mb_groups
    ADD CONSTRAINT mb_groups_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES public.mb_plans(id);

-- FK CONSTRAINT: mb_groups mb_groups_staff_id_fkey
ALTER TABLE ONLY public.mb_groups
    ADD CONSTRAINT mb_groups_staff_id_fkey FOREIGN KEY (staff_id) REFERENCES public.profiles(id);

-- FK CONSTRAINT: mb_memberships mb_memberships_agreement_id_fkey
ALTER TABLE ONLY public.mb_memberships
    ADD CONSTRAINT mb_memberships_agreement_id_fkey FOREIGN KEY (agreement_id) REFERENCES public.mb_agreements(id);

-- FK CONSTRAINT: mb_memberships mb_memberships_branch_id_fkey
ALTER TABLE ONLY public.mb_memberships
    ADD CONSTRAINT mb_memberships_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: mb_memberships mb_memberships_company_id_fkey
ALTER TABLE ONLY public.mb_memberships
    ADD CONSTRAINT mb_memberships_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_memberships mb_memberships_customer_id_fkey
ALTER TABLE ONLY public.mb_memberships
    ADD CONSTRAINT mb_memberships_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES public.customers(id);

-- FK CONSTRAINT: mb_memberships mb_memberships_group_id_fkey
ALTER TABLE ONLY public.mb_memberships
    ADD CONSTRAINT mb_memberships_group_id_fkey FOREIGN KEY (group_id) REFERENCES public.mb_groups(id);

-- FK CONSTRAINT: mb_memberships mb_memberships_org_id_fkey
ALTER TABLE ONLY public.mb_memberships
    ADD CONSTRAINT mb_memberships_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_memberships mb_memberships_parent_id_fkey
ALTER TABLE ONLY public.mb_memberships
    ADD CONSTRAINT mb_memberships_parent_id_fkey FOREIGN KEY (parent_id) REFERENCES public.mb_memberships(id);

-- FK CONSTRAINT: mb_memberships mb_memberships_plan_id_fkey
ALTER TABLE ONLY public.mb_memberships
    ADD CONSTRAINT mb_memberships_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES public.mb_plans(id);

-- FK CONSTRAINT: mb_memberships mb_memberships_trainer_id_fkey
ALTER TABLE ONLY public.mb_memberships
    ADD CONSTRAINT mb_memberships_trainer_id_fkey FOREIGN KEY (trainer_id) REFERENCES public.profiles(id);

-- FK CONSTRAINT: mb_penalties mb_penalties_branch_id_fkey
ALTER TABLE ONLY public.mb_penalties
    ADD CONSTRAINT mb_penalties_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: mb_penalties mb_penalties_company_id_fkey
ALTER TABLE ONLY public.mb_penalties
    ADD CONSTRAINT mb_penalties_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_penalties mb_penalties_group_id_fkey
ALTER TABLE ONLY public.mb_penalties
    ADD CONSTRAINT mb_penalties_group_id_fkey FOREIGN KEY (group_id) REFERENCES public.mb_groups(id);

-- FK CONSTRAINT: mb_penalties mb_penalties_membership_id_fkey
ALTER TABLE ONLY public.mb_penalties
    ADD CONSTRAINT mb_penalties_membership_id_fkey FOREIGN KEY (membership_id) REFERENCES public.mb_memberships(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_penalties mb_penalties_org_id_fkey
ALTER TABLE ONLY public.mb_penalties
    ADD CONSTRAINT mb_penalties_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_people mb_people_branch_id_fkey
ALTER TABLE ONLY public.mb_people
    ADD CONSTRAINT mb_people_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: mb_people mb_people_company_id_fkey
ALTER TABLE ONLY public.mb_people
    ADD CONSTRAINT mb_people_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_people mb_people_customer_id_fkey
ALTER TABLE ONLY public.mb_people
    ADD CONSTRAINT mb_people_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES public.customers(id);

-- FK CONSTRAINT: mb_people mb_people_org_id_fkey
ALTER TABLE ONLY public.mb_people
    ADD CONSTRAINT mb_people_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_plan_changes mb_plan_changes_branch_id_fkey
ALTER TABLE ONLY public.mb_plan_changes
    ADD CONSTRAINT mb_plan_changes_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: mb_plan_changes mb_plan_changes_company_id_fkey
ALTER TABLE ONLY public.mb_plan_changes
    ADD CONSTRAINT mb_plan_changes_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_plan_changes mb_plan_changes_from_plan_fkey
ALTER TABLE ONLY public.mb_plan_changes
    ADD CONSTRAINT mb_plan_changes_from_plan_fkey FOREIGN KEY (from_plan) REFERENCES public.mb_plans(id);

-- FK CONSTRAINT: mb_plan_changes mb_plan_changes_membership_id_fkey
ALTER TABLE ONLY public.mb_plan_changes
    ADD CONSTRAINT mb_plan_changes_membership_id_fkey FOREIGN KEY (membership_id) REFERENCES public.mb_memberships(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_plan_changes mb_plan_changes_order_id_fkey
ALTER TABLE ONLY public.mb_plan_changes
    ADD CONSTRAINT mb_plan_changes_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id);

-- FK CONSTRAINT: mb_plan_changes mb_plan_changes_org_id_fkey
ALTER TABLE ONLY public.mb_plan_changes
    ADD CONSTRAINT mb_plan_changes_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_plan_changes mb_plan_changes_to_plan_fkey
ALTER TABLE ONLY public.mb_plan_changes
    ADD CONSTRAINT mb_plan_changes_to_plan_fkey FOREIGN KEY (to_plan) REFERENCES public.mb_plans(id);

-- FK CONSTRAINT: mb_plans mb_plans_branch_id_fkey
ALTER TABLE ONLY public.mb_plans
    ADD CONSTRAINT mb_plans_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: mb_plans mb_plans_company_id_fkey
ALTER TABLE ONLY public.mb_plans
    ADD CONSTRAINT mb_plans_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_plans mb_plans_org_id_fkey
ALTER TABLE ONLY public.mb_plans
    ADD CONSTRAINT mb_plans_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_progress mb_progress_branch_id_fkey
ALTER TABLE ONLY public.mb_progress
    ADD CONSTRAINT mb_progress_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: mb_progress mb_progress_company_id_fkey
ALTER TABLE ONLY public.mb_progress
    ADD CONSTRAINT mb_progress_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_progress mb_progress_customer_id_fkey
ALTER TABLE ONLY public.mb_progress
    ADD CONSTRAINT mb_progress_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES public.customers(id);

-- FK CONSTRAINT: mb_progress mb_progress_org_id_fkey
ALTER TABLE ONLY public.mb_progress
    ADD CONSTRAINT mb_progress_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_settings mb_settings_branch_id_fkey
ALTER TABLE ONLY public.mb_settings
    ADD CONSTRAINT mb_settings_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: mb_settings mb_settings_company_id_fkey
ALTER TABLE ONLY public.mb_settings
    ADD CONSTRAINT mb_settings_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_settings mb_settings_org_id_fkey
ALTER TABLE ONLY public.mb_settings
    ADD CONSTRAINT mb_settings_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_training mb_training_branch_id_fkey
ALTER TABLE ONLY public.mb_training
    ADD CONSTRAINT mb_training_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: mb_training mb_training_company_id_fkey
ALTER TABLE ONLY public.mb_training
    ADD CONSTRAINT mb_training_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_training mb_training_membership_id_fkey
ALTER TABLE ONLY public.mb_training
    ADD CONSTRAINT mb_training_membership_id_fkey FOREIGN KEY (membership_id) REFERENCES public.mb_memberships(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_training mb_training_org_id_fkey
ALTER TABLE ONLY public.mb_training
    ADD CONSTRAINT mb_training_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_training mb_training_trainer_id_fkey
ALTER TABLE ONLY public.mb_training
    ADD CONSTRAINT mb_training_trainer_id_fkey FOREIGN KEY (trainer_id) REFERENCES public.profiles(id);

-- FK CONSTRAINT: mb_waitlist mb_waitlist_booking_id_fkey
ALTER TABLE ONLY public.mb_waitlist
    ADD CONSTRAINT mb_waitlist_booking_id_fkey FOREIGN KEY (booking_id) REFERENCES public.mb_bookings(id);

-- FK CONSTRAINT: mb_waitlist mb_waitlist_branch_id_fkey
ALTER TABLE ONLY public.mb_waitlist
    ADD CONSTRAINT mb_waitlist_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: mb_waitlist mb_waitlist_company_id_fkey
ALTER TABLE ONLY public.mb_waitlist
    ADD CONSTRAINT mb_waitlist_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_waitlist mb_waitlist_group_id_fkey
ALTER TABLE ONLY public.mb_waitlist
    ADD CONSTRAINT mb_waitlist_group_id_fkey FOREIGN KEY (group_id) REFERENCES public.mb_groups(id);

-- FK CONSTRAINT: mb_waitlist mb_waitlist_membership_id_fkey
ALTER TABLE ONLY public.mb_waitlist
    ADD CONSTRAINT mb_waitlist_membership_id_fkey FOREIGN KEY (membership_id) REFERENCES public.mb_memberships(id) ON DELETE CASCADE;

-- FK CONSTRAINT: mb_waitlist mb_waitlist_org_id_fkey
ALTER TABLE ONLY public.mb_waitlist
    ADD CONSTRAINT mb_waitlist_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: quote_items quote_items_org_id_fkey
ALTER TABLE ONLY public.quote_items
    ADD CONSTRAINT quote_items_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: quote_items quote_items_product_id_fkey
ALTER TABLE ONLY public.quote_items
    ADD CONSTRAINT quote_items_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.products(id);

-- FK CONSTRAINT: quote_items quote_items_quote_id_fkey
ALTER TABLE ONLY public.quote_items
    ADD CONSTRAINT quote_items_quote_id_fkey FOREIGN KEY (quote_id) REFERENCES public.quotes(id) ON DELETE CASCADE;

-- FK CONSTRAINT: quotes quotes_branch_id_fkey
ALTER TABLE ONLY public.quotes
    ADD CONSTRAINT quotes_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: quotes quotes_company_id_fkey
ALTER TABLE ONLY public.quotes
    ADD CONSTRAINT quotes_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;

-- FK CONSTRAINT: quotes quotes_customer_id_fkey
ALTER TABLE ONLY public.quotes
    ADD CONSTRAINT quotes_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES public.customers(id) ON DELETE SET NULL;

-- FK CONSTRAINT: quotes quotes_order_id_fkey
ALTER TABLE ONLY public.quotes
    ADD CONSTRAINT quotes_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE SET NULL;

-- FK CONSTRAINT: quotes quotes_org_id_fkey
ALTER TABLE ONLY public.quotes
    ADD CONSTRAINT quotes_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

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

-- FK CONSTRAINT: shipments shipments_branch_id_fkey
ALTER TABLE ONLY public.shipments
    ADD CONSTRAINT shipments_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: shipments shipments_order_id_fkey
ALTER TABLE ONLY public.shipments
    ADD CONSTRAINT shipments_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE CASCADE;

-- FK CONSTRAINT: shipments shipments_org_id_fkey
ALTER TABLE ONLY public.shipments
    ADD CONSTRAINT shipments_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: shipments shipments_zone_id_fkey
ALTER TABLE ONLY public.shipments
    ADD CONSTRAINT shipments_zone_id_fkey FOREIGN KEY (zone_id) REFERENCES public.delivery_zones(id) ON DELETE SET NULL;

-- FK CONSTRAINT: subscription_voids subscription_voids_event_id_fkey
ALTER TABLE ONLY public.subscription_voids
    ADD CONSTRAINT subscription_voids_event_id_fkey FOREIGN KEY (event_id) REFERENCES public.subscription_events(id) ON DELETE CASCADE;

-- FK CONSTRAINT: subscription_voids subscription_voids_org_id_fkey
ALTER TABLE ONLY public.subscription_voids
    ADD CONSTRAINT subscription_voids_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: used_purchases used_purchases_att_checked_by_fkey
ALTER TABLE ONLY public.used_purchases
    ADD CONSTRAINT used_purchases_att_checked_by_fkey FOREIGN KEY (att_checked_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: used_purchases used_purchases_branch_id_fkey
ALTER TABLE ONLY public.used_purchases
    ADD CONSTRAINT used_purchases_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: used_purchases used_purchases_cash_movement_id_fkey
ALTER TABLE ONLY public.used_purchases
    ADD CONSTRAINT used_purchases_cash_movement_id_fkey FOREIGN KEY (cash_movement_id) REFERENCES public.cash_movements(id);

-- FK CONSTRAINT: used_purchases used_purchases_company_id_fkey
ALTER TABLE ONLY public.used_purchases
    ADD CONSTRAINT used_purchases_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id);

-- FK CONSTRAINT: used_purchases used_purchases_created_by_fkey
ALTER TABLE ONLY public.used_purchases
    ADD CONSTRAINT used_purchases_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: used_purchases used_purchases_customer_id_fkey
ALTER TABLE ONLY public.used_purchases
    ADD CONSTRAINT used_purchases_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES public.customers(id);

-- FK CONSTRAINT: used_purchases used_purchases_org_id_fkey
ALTER TABLE ONLY public.used_purchases
    ADD CONSTRAINT used_purchases_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id);

-- FK CONSTRAINT: used_purchases used_purchases_product_id_fkey
ALTER TABLE ONLY public.used_purchases
    ADD CONSTRAINT used_purchases_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.products(id);

-- FK CONSTRAINT: used_purchases used_purchases_unit_id_fkey
ALTER TABLE ONLY public.used_purchases
    ADD CONSTRAINT used_purchases_unit_id_fkey FOREIGN KEY (unit_id) REFERENCES public.stock_units(id);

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

-- FUNCTION: _hotel_allocate(uuid, uuid, numeric)
CREATE FUNCTION public._hotel_allocate(p_stay uuid, p_payment uuid, p_amount numeric) RETURNS numeric
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_left numeric := p_amount; v_take numeric; i record;
begin
  for i in select ins.id, ins.amount - installment_paid(ins.id) as bal
             from _hotel_folio_orders(p_stay) f
             join orders o on o.id = f.order_id and o.status = 'confirmed'
             join installments ins on ins.order_id = o.id
            where ins.customer_id = (select customer_id from payments where id = p_payment)
            order by f.pos, ins.number
              for update of ins loop
    exit when v_left <= 0;
    continue when i.bal <= 0;
    v_take := least(v_left, i.bal);
    insert into payment_allocations (payment_id, installment_id, amount) values (p_payment, i.id, v_take);
    v_left := v_left - v_take;
  end loop;
  return v_left;
end $$;


SET default_tablespace = '';

SET default_table_access_method = heap;

-- FUNCTION: _hotel_branch(uuid)
CREATE FUNCTION public._hotel_branch(p_branch uuid) RETURNS public.branches
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not 'lodging' = any(company_modules(b.company_id)) then raise exception 'HOTEL_OFF'; end if;
  return b;
end $$;

-- FUNCTION: _hotel_chargeable(public.products, uuid)
CREATE FUNCTION public._hotel_chargeable(pr public.products, p_company uuid) RETURNS boolean
    LANGUAGE sql STABLE
    SET search_path TO 'public'
    AS $$
  select pr.company_id = p_company and pr.is_active and pr.is_sellable and pr.deleted_at is null
     and not coalesce(pr.rx_required, false) and not coalesce(pr.controlled, false) and pr.product_type in ('good', 'service');
$$;

-- FUNCTION: _hotel_folio_orders(uuid)
CREATE FUNCTION public._hotel_folio_orders(p_stay uuid) RETURNS TABLE(order_id uuid, pos integer)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select s.order_id, 0 from hotel_stays s where s.id = p_stay
  union all
  select so.order_id, (row_number() over (order by so.created_at))::int from hotel_stay_orders so where so.stay_id = p_stay;
$$;

-- FUNCTION: _hotel_lock_room(uuid, uuid)
CREATE FUNCTION public._hotel_lock_room(p_room uuid, p_branch uuid) RETURNS public.hotel_rooms
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r hotel_rooms%rowtype;
begin
  select * into r from hotel_rooms where id = p_room and branch_id = p_branch and deleted_at is null for update;
  if not found then raise exception 'ROOM_NOT_FOUND'; end if;
  return r;
end $$;

-- FUNCTION: _hotel_need(uuid, text)
CREATE FUNCTION public._hotel_need(p_branch uuid, p_key text) RETURNS public.branches
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype;
begin
  b := _hotel_branch(p_branch);
  if not has_perm(p_key, b.id) then raise exception 'PERM_DENIED'; end if;
  return b;
end $$;

-- FUNCTION: _hotel_order_chargeable(public.orders)
CREATE FUNCTION public._hotel_order_chargeable(o public.orders) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select o.status = 'confirmed' and o.payment_condition = 'cash'
     and o.approval_status in ('auto_approved', 'approved')
     and o.order_type in ('counter', 'dine_in', 'takeaway', 'delivery')
     and not exists (select 1 from installments i where i.order_id = o.id and installment_paid(i.id) <> 0)
     and not exists (select 1 from hotel_stays hs where hs.order_id = o.id)
     and not exists (select 1 from hotel_stay_orders so where so.order_id = o.id)
     and (o.order_type <> 'delivery' or (o.delivery_status = 'delivered' and not exists (select 1 from delivery_cash dc where dc.order_id = o.id)));
$$;

-- FUNCTION: _hotel_perms(uuid)
CREATE FUNCTION public._hotel_perms(p_branch uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_object_agg(k, has_perm(k, p_branch)), '{}'::jsonb) from unnest(hotel_perm_keys()) k;
$$;

-- FUNCTION: _hotel_room_free(uuid, date, date, uuid)
CREATE FUNCTION public._hotel_room_free(p_room uuid, p_arrival date, p_departure date, p_except uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select not exists (select 1 from hotel_stays s
                      where s.room_id = p_room and s.status in ('reserved', 'in_house')
                        and s.id is distinct from p_except
                        and s.arrival < p_departure and p_arrival < s.departure);
$$;

-- FUNCTION: _hotel_see(uuid)
CREATE FUNCTION public._hotel_see(p_branch uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (select 1 from unnest(hotel_perm_keys()) k where has_perm(k, p_branch));
$$;

-- FUNCTION: _hotel_stay(uuid, text)
CREATE FUNCTION public._hotel_stay(p_stay uuid, p_key text) RETURNS public.hotel_stays
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare s hotel_stays%rowtype;
begin
  select * into s from hotel_stays where id = p_stay for update;
  if not found then raise exception 'STAY_NOT_FOUND'; end if;
  perform _hotel_need(s.branch_id, p_key);
  return s;
end $$;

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

-- FUNCTION: _lots_unsellable(uuid, uuid, date)
CREATE FUNCTION public._lots_unsellable(p_wh uuid, p_product uuid, p_today date) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(sum(qty_left), 0) from stock_lots
   where warehouse_id = p_wh and product_id = p_product and qty_left > 0
     and (blocked_at is not null or (p_today is not null and expires_on < p_today));
$$;

-- FUNCTION: _mb_birth(public.branches, uuid, date)
CREATE FUNCTION public._mb_birth(b public.branches, p_customer uuid, p_birth date) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if p_birth is null then return; end if;
  if p_birth < date '1900-01-01' or p_birth > branch_today(b.id) then raise exception 'MB_BIRTH'; end if;
  insert into mb_people (customer_id, branch_id, birth_date) values (p_customer, b.id, p_birth)
  on conflict (customer_id) do update set birth_date = excluded.birth_date, updated_at = now();
end $$;

-- FUNCTION: _mb_branch(uuid)
CREATE FUNCTION public._mb_branch(p_branch uuid) RETURNS public.branches
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not 'membership' = any(company_modules(b.company_id)) then raise exception 'MEMBERS_OFF'; end if;
  return b;
end $$;

-- FUNCTION: _mb_customer(public.branches, uuid, text, text, text)
CREATE FUNCTION public._mb_customer(b public.branches, p_customer uuid, p_name text, p_phone text, p_doc text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_doc text := _mb_doc(p_doc); v_cust uuid; c customers%rowtype;
begin
  if v_doc is not null and length(v_doc) not between 4 and 20 then raise exception 'MB_DOC'; end if;
  if p_customer is not null then
    select id into v_cust from customers where id = p_customer and company_id = b.company_id and deleted_at is null and not is_walk_in;
    if v_cust is null then raise exception 'Cliente inexistente'; end if;
  elsif v_doc is not null then
    select id into v_cust from customers where company_id = b.company_id and deleted_at is null and not is_walk_in and _mb_doc(tax_id) = v_doc
     order by created_at limit 1;
  end if;
  if v_cust is null then
    if v_doc is null then raise exception 'MB_DOC'; end if;
    if coalesce(trim(p_name), '') = '' then raise exception 'MB_NAME'; end if;
    if length(coalesce(phone_key(p_phone), '')) >= 7 then
      v_cust := customer_by_phone(b.id, p_name, p_phone, null);
    else
      insert into customers (branch_id, name, tax_id, created_by) values (b.id, left(trim(p_name), 120), v_doc, auth.uid()) returning id into v_cust;
    end if;
  end if;
  select * into c from customers where id = v_cust for update;
  if c.is_walk_in then raise exception 'MB_NAME'; end if;
  if v_doc is not null then
    if _mb_doc(c.tax_id) is not null and _mb_doc(c.tax_id) <> v_doc then raise exception 'MB_DOC_MISMATCH'; end if;
    if exists (select 1 from customers x where x.company_id = b.company_id and x.id <> c.id and x.deleted_at is null and _mb_doc(x.tax_id) = v_doc) then
      raise exception 'MB_DOC_TAKEN';
    end if;
    if c.tax_id is null then update customers set tax_id = v_doc where id = c.id; end if;
  elsif _mb_doc(c.tax_id) is null then
    raise exception 'MB_DOC';
  end if;
  return v_cust;
end $$;

-- FUNCTION: _mb_doc(text)
CREATE FUNCTION public._mb_doc(p_doc text) RETURNS text
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select nullif(upper(regexp_replace(coalesce(p_doc, ''), '[^0-9A-Za-z]', '', 'g')), '');
$$;

-- FUNCTION: _mb_due_balance(uuid)
CREATE FUNCTION public._mb_due_balance(p_order uuid) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(sum(i.amount - installment_paid(i.id)), 0) from installments i join orders o on o.id = i.order_id
   where i.order_id = p_order and o.status = 'confirmed';
$$;

-- FUNCTION: _mb_enter(uuid)
CREATE FUNCTION public._mb_enter(p_id uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m mb_memberships%rowtype; v_today date;
begin
  select * into m from mb_memberships where id = p_id for update;
  v_today := branch_today(m.branch_id);
  insert into mb_checkins (branch_id, membership_id, customer_id, checked_in_on) values (m.branch_id, m.id, m.customer_id, v_today);
  if m.sessions_left is not null and not (select personal from mb_plans where id = m.plan_id) then
    update mb_memberships set sessions_left = sessions_left - 1 where id = m.id returning * into m;
  end if;
  return jsonb_build_object('name', (select name from customers where id = m.customer_id),
                            'plan', (select name from mb_plans where id = m.plan_id),
                            'ends_on', m.ends_on, 'sessions_left', m.sessions_left);
end $$;

-- FUNCTION: _mb_entry_block(public.mb_memberships)
CREATE FUNCTION public._mb_entry_block(m public.mb_memberships) RETURNS text
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case when mb_state(m, branch_today(m.branch_id)) <> 'active' then _mb_state_error(mb_state(m, branch_today(m.branch_id)))
              when mb_debt(m.id) > 0.004 then 'MB_DEBT'
              when coalesce((select s.consent_required from mb_settings s where s.branch_id = m.branch_id), false)
                   and not exists (select 1 from mb_consents k where k.customer_id = m.customer_id and k.company_id = m.company_id) then 'MB_CONSENT' end;
$$;

-- FUNCTION: _mb_family_sync(uuid)
CREATE FUNCTION public._mb_family_sync(p_id uuid) RETURNS void
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  update mb_memberships c set ends_on = p.ends_on, frozen_from = p.frozen_from, frozen_until = p.frozen_until, freeze_note = p.freeze_note
    from mb_memberships p where p.id = p_id and c.parent_id = p.id and c.status = 'active';
$$;

-- FUNCTION: _mb_group_enrolled(uuid, date)
CREATE FUNCTION public._mb_group_enrolled(p_group uuid, p_day date) RETURNS integer
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select count(*)::int from mb_memberships m where m.group_id = p_group and m.status = 'active' and m.ends_on >= p_day;
$$;

-- FUNCTION: _mb_group_meets(public.mb_groups, date)
CREATE FUNCTION public._mb_group_meets(g public.mb_groups, p_day date) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select extract(isodow from p_day)::smallint = any(g.weekdays) and p_day >= g.starts_on and (g.ends_on is null or p_day <= g.ends_on);
$$;

-- FUNCTION: _mb_issue(public.mb_memberships, date, date, numeric, text)
CREATE FUNCTION public._mb_issue(p_m public.mb_memberships, p_from date, p_to date, p_fee numeric, p_label text DEFAULT NULL::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare pl mb_plans%rowtype; v_cur char(3); v_order uuid; v_no int;
begin
  select * into pl from mb_plans where id = p_m.plan_id;
  select base_currency into v_cur from companies where id = p_m.company_id;
  v_no := coalesce((select max(number) from mb_dues where membership_id = p_m.id), 0) + 1;
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, notes)
  values (p_m.branch_id, p_m.customer_id, auth.uid(), 'cash', v_cur, 'counter', left(pl.name, 60) || ' · ' || to_char(p_from, 'DD/MM/YYYY'))
  returning id into v_order;
  if coalesce(p_fee, 0) > 0 then
    insert into order_items (org_id, order_id, description, qty, unit_price, tax_rate, item_kind)
    values (p_m.org_id, v_order, 'Matrícula · ' || left(pl.name, 60), 1, p_fee, 0, 'service');
  end if;
  if p_m.price > 0 then
    insert into order_items (org_id, order_id, description, qty, unit_price, tax_rate, item_kind)
    values (p_m.org_id, v_order, coalesce(p_label, left(pl.name, 60)) || ' · ' || to_char(p_from, 'DD/MM') || '–' || to_char(p_to, 'DD/MM/YYYY'), 1, p_m.price, 0, 'service');
  end if;
  if coalesce(p_fee, 0) > 0 or p_m.price > 0 then
    update orders set status = 'confirmed' where id = v_order;
  else
    update orders set status = 'cancelled' where id = v_order;   -- plan sin costo: no queda nada que cobrar
  end if;
  insert into mb_dues (branch_id, membership_id, number, period_from, period_to, order_id)
  values (p_m.branch_id, p_m.id, v_no, p_from, p_to, v_order);
  return v_order;
end $$;

-- FUNCTION: _mb_membership(uuid, text)
CREATE FUNCTION public._mb_membership(p_id uuid, p_key text) RETURNS public.mb_memberships
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m mb_memberships%rowtype;
begin
  select * into m from mb_memberships where id = p_id for update;
  if not found then raise exception 'MB_NOT_FOUND'; end if;
  perform _mb_need(m.branch_id, p_key);
  return m;
end $$;

-- FUNCTION: _mb_need(uuid, text)
CREATE FUNCTION public._mb_need(p_branch uuid, p_key text) RETURNS public.branches
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype;
begin
  b := _mb_branch(p_branch);
  if not has_perm(p_key, b.id) then raise exception 'PERM_DENIED'; end if;
  return b;
end $$;

-- FUNCTION: _mb_next_period(uuid)
CREATE FUNCTION public._mb_next_period(p_id uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m mb_memberships%rowtype; pl mb_plans%rowtype; v_today date; v_from date; v_to date;
begin
  select * into m from mb_memberships where id = p_id for update;
  select * into pl from mb_plans where id = m.plan_id;
  if m.status <> 'active' then raise exception 'MB_CANCELLED'; end if;
  if m.parent_id is not null then raise exception 'MB_FAMILY_MEMBER'; end if;
  if pl.trial then raise exception 'MB_TRIAL_RENEW'; end if;
  if pl.periods is not null and m.periods_issued >= pl.periods then raise exception 'MB_COURSE_DONE'; end if;
  v_today := branch_today(m.branch_id);
  if pl.kind = 'sessions' then
    v_from := v_today; v_to := v_today + pl.period_days - 1;
    update mb_memberships set ends_on = greatest(ends_on, v_to), sessions_left = coalesce(sessions_left, 0) + pl.sessions,
           periods_issued = periods_issued + 1 where id = m.id returning * into m;
  else
    v_from := greatest(m.ends_on + 1, v_today); v_to := v_from + pl.period_days - 1;
    update mb_memberships set ends_on = v_to, periods_issued = periods_issued + 1 where id = m.id returning * into m;
    perform _mb_family_sync(m.id);
  end if;
  perform _mb_issue(m, v_from, v_to, 0);
  return m.id;
end $$;

-- FUNCTION: _mb_own_client(public.mb_memberships)
CREATE FUNCTION public._mb_own_client(m public.mb_memberships) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select m.trainer_id = auth.uid() or not _mb_staff_only(m.branch_id);
$$;

-- FUNCTION: _mb_own_group(public.mb_groups)
CREATE FUNCTION public._mb_own_group(p_group public.mb_groups) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select p_group.staff_id = auth.uid() or not _mb_staff_only(p_group.branch_id);
$$;

-- FUNCTION: _mb_penalize(public.mb_groups, uuid, date, text)
CREATE FUNCTION public._mb_penalize(g public.mb_groups, p_membership uuid, p_date date, p_kind text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m mb_memberships%rowtype; v_take boolean := false;
begin
  if g.cancel_hours is null or exists (select 1 from mb_penalties where membership_id = p_membership and group_id = g.id and session_date = p_date) then
    return;
  end if;
  select * into m from mb_memberships where id = p_membership for update;
  if m.sessions_left is not null and m.sessions_left > 0 and not (select personal from mb_plans where id = m.plan_id) then
    update mb_memberships set sessions_left = sessions_left - 1 where id = m.id;
    v_take := true;
  end if;
  insert into mb_penalties (branch_id, membership_id, group_id, session_date, kind, block_until, session_taken)
  values (g.branch_id, m.id, g.id, p_date, p_kind,
          case when g.penalty_days > 0 then branch_today(g.branch_id) + g.penalty_days - 1 end, v_take);
end $$;

-- FUNCTION: _mb_penalized(uuid, date)
CREATE FUNCTION public._mb_penalized(p_membership uuid, p_day date) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (select 1 from mb_penalties where membership_id = p_membership and waived_at is null and block_until >= p_day);
$$;

-- FUNCTION: _mb_perms(uuid)
CREATE FUNCTION public._mb_perms(p_branch uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_object_agg(k, has_perm(k, p_branch)), '{}'::jsonb) from unnest(members_perm_keys()) k;
$$;

-- FUNCTION: _mb_promote(uuid, date)
CREATE FUNCTION public._mb_promote(p_group uuid, p_date date) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare g mb_groups%rowtype; w mb_waitlist%rowtype; m mb_memberships%rowtype; v_booking uuid; n int := 0;
begin
  select * into g from mb_groups where id = p_group and deleted_at is null for update;
  if not found or g.plan_id is not null or p_date < branch_today(g.branch_id) then return 0; end if;
  for w in select * from mb_waitlist where group_id = g.id and session_date = p_date and status = 'waiting' order by created_at for update loop
    exit when (select count(*) from mb_bookings where group_id = g.id and session_date = p_date and status = 'booked') >= g.capacity;
    select * into m from mb_memberships where id = w.membership_id;
    if mb_state(m, p_date) <> 'active' or _mb_penalized(m.id, branch_today(g.branch_id))
       or exists (select 1 from mb_bookings where group_id = g.id and session_date = p_date and membership_id = m.id and status = 'booked') then
      update mb_waitlist set status = 'expired', updated_at = now() where id = w.id;
      continue;
    end if;
    insert into mb_bookings (branch_id, group_id, session_date, membership_id, created_by)
    values (g.branch_id, g.id, p_date, m.id, w.created_by) returning id into v_booking;
    update mb_waitlist set status = 'booked', booking_id = v_booking, updated_at = now() where id = w.id;
    n := n + 1;
  end loop;
  return n;
end $$;

-- FUNCTION: _mb_see(uuid)
CREATE FUNCTION public._mb_see(p_branch uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (select 1 from unnest(members_perm_keys()) k where has_perm(k, p_branch));
$$;

-- FUNCTION: _mb_staff_only(uuid)
CREATE FUNCTION public._mb_staff_only(p_branch uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select not (is_platform_admin() or owner_of_branch(p_branch) or is_branch_manager(p_branch))
     and exists (select 1 from memberships m join branches b on b.id = p_branch
                  where m.user_id = auth.uid() and m.is_active and m.deleted_at is null and m.org_id = b.org_id
                    and m.role::text in ('instructor', 'teacher')
                    and (m.branch_id = b.id or (m.branch_id is null and (m.company_id is null or m.company_id = b.company_id))));
$$;

-- FUNCTION: _mb_state_error(text)
CREATE FUNCTION public._mb_state_error(p_state text) RETURNS text
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case p_state when 'cancelled' then 'MB_CANCELLED' when 'frozen' then 'MB_FROZEN' when 'pending' then 'MB_NOT_STARTED'
                      when 'expired' then 'MB_EXPIRED' when 'no_sessions' then 'MB_NO_SESSIONS' else 'MB_INVALID' end;
$$;

-- FUNCTION: _mb_trainer_ok(uuid, uuid)
CREATE FUNCTION public._mb_trainer_ok(p_branch uuid, p_user uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (select 1 from memberships m join branches b on b.id = p_branch
                  where m.user_id = p_user and m.is_active and m.deleted_at is null and m.org_id = b.org_id
                    and (m.branch_id = b.id or m.branch_id is null)
                    and m.role::text in ('instructor', 'supervisor', 'manager', 'owner'));
$$;

-- FUNCTION: _norm_label(text)
CREATE FUNCTION public._norm_label(p text) RETURNS text
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select nullif(lower(regexp_replace(trim(coalesce(p, '')), '\s+', ' ', 'g')), '')
$$;

-- FUNCTION: _quotes_convert(uuid, jsonb)
CREATE FUNCTION public._quotes_convert(p_order uuid, p_items jsonb) RETURNS void
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  update quotes set status = 'converted', order_id = p_order
   where status = 'open' and id in (
     select qi.quote_id from quote_items qi
      where qi.id in (select (e->>'quote_line')::uuid from jsonb_array_elements(p_items) e where nullif(e->>'quote_line', '') is not null));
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

-- FUNCTION: _rx_record(public.branches, public.products, jsonb, uuid, uuid, numeric)
CREATE FUNCTION public._rx_record(b public.branches, pr public.products, p_item jsonb, p_order uuid, p_order_item uuid, p_units numeric) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_no text := left(trim(coalesce(p_item->'rx'->>'no', '')), 60); v_doc text := left(trim(coalesce(p_item->'rx'->>'doctor', '')), 120);
        v_pat text := left(trim(coalesce(p_item->'rx'->>'patient', '')), 120);
begin
  if not (pr.rx_required or pr.controlled) then return; end if;
  if pr.controlled and not has_perm('sales.controlled', b.id) then raise exception 'CONTROLLED_OFF'; end if;
  if v_no = '' or v_doc = '' then raise exception 'RX_NEEDED:%', pr.name; end if;
  if pr.controlled and v_pat = '' then raise exception 'RX_PATIENT:%', pr.name; end if;
  insert into dispensations (org_id, company_id, branch_id, order_id, order_item_id, product_id, qty, controlled, rx_number, doctor, patient)
  values (b.org_id, b.company_id, b.id, p_order, p_order_item, pr.id, p_units, pr.controlled, v_no, v_doc, nullif(v_pat, ''));
end $$;

-- FUNCTION: _sale_item_price(uuid, public.products, jsonb, timestamp with time zone, boolean)
CREATE FUNCTION public._sale_item_price(p_branch uuid, pr public.products, p_item jsonb, p_since timestamp with time zone, p_seen boolean) RETURNS numeric
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_seen numeric; q record;
begin
  if nullif(p_item->>'quote_line', '') is not null then
    select qi.unit_price, qi.product_id, qu.status, qu.valid_until, qu.branch_id, qu.company_id into q
      from quote_items qi join quotes qu on qu.id = qi.quote_id
     where qi.id = (p_item->>'quote_line')::uuid
       for update of qu;
    if not found or q.company_id <> pr.company_id or q.product_id <> pr.id then raise exception 'QUOTE_GONE'; end if;
    if q.status <> 'open' then raise exception 'QUOTE_CLOSED'; end if;
    if q.valid_until < branch_today(q.branch_id) then raise exception 'QUOTE_EXPIRED'; end if;
    return q.unit_price;
  end if;
  if p_item ? 'tier' and p_item->>'tier' not in ('wholesale', 'pack') then raise exception 'Precio inválido'; end if;
  -- Por caja: el precio de la caja que vio el cajero (si fue real), o el actual
  if p_item->>'tier' = 'pack' then
    if pr.pack_units is null or pr.pack_price is null then raise exception 'PACK_NONE:%', pr.name; end if;
    if p_seen and jsonb_typeof(p_item->'price') = 'number' then
      v_seen := (p_item->>'price')::numeric;
      if v_seen = any(price_seen_values(pr.org_id, 'products', pr.id, 'pack_price', pr.pack_price, p_since)) then return v_seen; end if;
    end if;
    return pr.pack_price;
  end if;
  if p_item->>'tier' = 'wholesale' then
    if not has_perm('sales.wholesale_price', p_branch) then raise exception 'WHOLESALE_OFF'; end if;
    if pr.wholesale_price is null then raise exception 'WHOLESALE_NONE:%', pr.name; end if;
    if jsonb_typeof(p_item->'price') = 'number' then
      v_seen := (p_item->>'price')::numeric;
      if v_seen = any(price_seen_values(pr.org_id, 'products', pr.id, 'wholesale_price', pr.wholesale_price, p_since)) then return v_seen; end if;
    end if;
    return pr.wholesale_price;
  end if;
  if p_seen and jsonb_typeof(p_item->'price') = 'number' then
    v_seen := (p_item->>'price')::numeric;
    if v_seen = any(price_seen_values(pr.org_id, 'products', pr.id, 'unit_price', pr.unit_price, p_since)) then return v_seen; end if;
  end if;
  return pr.unit_price;
end $$;

-- FUNCTION: _sale_pack(public.products, jsonb, numeric)
CREATE FUNCTION public._sale_pack(pr public.products, p_item jsonb, p_qty numeric) RETURNS integer
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
begin
  if p_item->>'tier' is distinct from 'pack' then
    perform _sale_qty_check(pr, p_qty);
    return null;
  end if;
  if pr.pack_units is null or pr.pack_price is null then raise exception 'PACK_NONE:%', pr.name; end if;
  if p_qty <> trunc(p_qty) then raise exception 'QTY_WHOLE:%', pr.name; end if;
  return pr.pack_units;
end $$;

-- FUNCTION: _sale_qty_check(public.products, numeric)
CREATE FUNCTION public._sale_qty_check(pr public.products, p_qty numeric) RETURNS void
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
begin
  if p_qty <> trunc(p_qty) and not pr.fractional then raise exception 'QTY_WHOLE:%', pr.name; end if;
end $$;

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
    if length(trim(coalesce(it->>'lot', ''))) > 40 then raise exception 'LOT_CODE_LONG'; end if;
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
    -- El vencimiento y el número de lote de cada producto viajan a los lotes que crea la recepción
    perform set_config('veltrix.lot_expiries',
      coalesce((select jsonb_object_agg(x->>'product_id', x->>'expires')::text
                  from jsonb_array_elements(p_items) x
                 where nullif(trim(coalesce(x->>'expires', '')), '') is not null), ''), true);
    perform set_config('veltrix.lot_codes',
      coalesce((select jsonb_object_agg(x->>'product_id', trim(x->>'lot'))::text
                  from jsonb_array_elements(p_items) x
                 where nullif(trim(coalesce(x->>'lot', '')), '') is not null), ''), true);
    perform _receive_purchase(v_purchase);
    perform set_config('veltrix.lot_expiries', '', true);
    perform set_config('veltrix.lot_codes', '', true);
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
    perform set_config('veltrix.lot_code', coalesce(nullif(trim(it->>'lot'), ''), ''), true);
    perform post_stock(b.id, v_wh, v_pid, v_qty, 'purchase', v_cost, 'manual_entry', v_ref,
                       nullif(left(trim(coalesce(p_doc_ref, '')), 120), ''));
    perform set_config('veltrix.lot_expiry', '', true);
    perform set_config('veltrix.lot_code', '', true);
    v_total := v_total + round(v_qty * v_cost, 2);
  end loop;
  return v_total;
end $$;

-- FUNCTION: _tests_valid(jsonb)
CREATE FUNCTION public._tests_valid(p_tests jsonb) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select jsonb_typeof(coalesce(p_tests, '{}'::jsonb)) = 'object'
     and not exists (select 1 from jsonb_each(coalesce(p_tests, '{}'::jsonb)) e where e.value not in ('"ok"', '"fail"', '"na"'));
$$;

-- FUNCTION: _unit_by_ident(uuid, text)
CREATE FUNCTION public._unit_by_ident(p_company uuid, p_ident text) RETURNS public.stock_units
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select * from stock_units where company_id = p_company and (identifier = p_ident or identifier2 = p_ident) limit 1;
$$;

-- FUNCTION: _unit_condition(text)
CREATE FUNCTION public._unit_condition(p text) RETURNS text
    LANGUAGE plpgsql IMMUTABLE
    SET search_path TO 'public'
    AS $$
begin
  if coalesce(p, '') not in ('new', 'refurbished', 'used_a', 'used_b', 'used_c') then raise exception 'UNIT_CONDITION'; end if;
  return p;
end $$;

-- FUNCTION: _unit_label(text)
CREATE FUNCTION public._unit_label(p_identifier text) RETURNS text
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case when _imei_valid(p_identifier) then 'IMEI ' else 'S/N ' end || p_identifier;
$$;

-- FUNCTION: _unit_stock_in(public.branches, uuid, text, text, numeric, text, text, text, uuid, text)
CREATE FUNCTION public._unit_stock_in(b public.branches, p_product uuid, p_ident text, p_ident2 text, p_cost numeric, p_condition text, p_color text, p_ref_table text, p_ref uuid, p_note text) RETURNS public.stock_units
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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

-- FUNCTION: _unit_text(public.stock_units)
CREATE FUNCTION public._unit_text(u public.stock_units) RETURNS text
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select _unit_label(u.identifier) || coalesce(' / ' || u.identifier2, '');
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
  select count(*), string_agg(_unit_text(u), ', ' order by u.identifier) into v_n, v_label
    from stock_units u where u.id = any(v_ids) and u.product_id = pr.id and u.warehouse_id = v_wh and u.status = 'in_stock';
  if v_n <> cardinality(v_ids) then raise exception 'UNIT_NOT_AVAILABLE'; end if;
  v_until := case when pr.warranty_days > 0 then branch_today(o.branch_id) + pr.warranty_days end;
  update stock_units set status = 'sold', updated_at = now() where id = any(v_ids);
  insert into sale_units (org_id, unit_id, order_id, order_item_id, warranty_until)
  select o.org_id, u, o.id, it.id, v_until from unnest(v_ids) u;
  update order_items set description = left(description || ' · ' || v_label, 1000) where id = it.id;
end $$;

-- FUNCTION: _used_doc_access(text)
CREATE FUNCTION public._used_doc_access(p_name text) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select split_part(p_name, '/', 3) like 'used-%' and exists (
    select 1 from customers c join branches b on b.company_id = c.company_id and b.deleted_at is null
     where c.id::text = split_part(p_name, '/', 2) and c.org_id::text = split_part(p_name, '/', 1) and c.deleted_at is null
       and can_work_shop(b.id) and has_perm('workshop.used_buy', b.id));
$$;

-- FUNCTION: _wo_abandon_ready(public.work_orders)
CREATE FUNCTION public._wo_abandon_ready(w public.work_orders) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select w.status = 'done' and w.abandoned_at is null and w.unclaimed_final_at is not null
     and coalesce(_wo_pickup_until(w) < branch_today(w.branch_id), false)
     and (w.unclaimed_final_at at time zone b.timezone)::date + coalesce(c.unclaimed_final_days, 0) <= branch_today(w.branch_id)
    from branches b join companies c on c.id = b.company_id where b.id = w.branch_id;
$$;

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

-- FUNCTION: _wo_notes_json(uuid)
CREATE FUNCTION public._wo_notes_json(p_wo uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object('id', n.id, 'body', n.body, 'at', n.created_at,
           'by', (select full_name from profiles where id = n.author_id)) order by n.created_at), '[]'::jsonb)
    from work_order_notes n where n.work_order_id = p_wo;
$$;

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

-- FUNCTION: _wo_pickup_until(public.work_orders)
CREATE FUNCTION public._wo_pickup_until(w public.work_orders) RETURNS date
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case when w.status = 'done' and c.unclaimed_limit_days is not null and _workshop_profile(c.id) = 'devices'
              then (_wo_ready_at(w) at time zone b.timezone)::date + c.unclaimed_limit_days end
    from branches b join companies c on c.id = b.company_id
   where b.id = w.branch_id;
$$;

-- FUNCTION: _wo_ready_at(public.work_orders)
CREATE FUNCTION public._wo_ready_at(w public.work_orders) RETURNS timestamp with time zone
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce((select max(e.at) from work_order_events e where e.work_order_id = w.id and e.to_status = 'done'), w.updated_at);
$$;

-- FUNCTION: _wo_repair_json(public.work_orders)
CREATE FUNCTION public._wo_repair_json(w public.work_orders) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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

-- FUNCTION: _wo_storage(public.work_orders)
CREATE FUNCTION public._wo_storage(w public.work_orders) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case when c.unclaimed_storage_fee is null or u.until is null or w.storage_waived_at is not null then null
              else jsonb_build_object('days', greatest(branch_today(w.branch_id) - u.until, 0), 'fee', c.unclaimed_storage_fee,
                     'due', greatest(round(greatest(branch_today(w.branch_id) - u.until, 0) * c.unclaimed_storage_fee, 2) - w.storage_charged, 0)) end
    from branches b join companies c on c.id = b.company_id cross join (select _wo_pickup_until(w) as until) u
   where b.id = w.branch_id;
$$;

-- FUNCTION: _wo_storage_due(public.work_orders)
CREATE FUNCTION public._wo_storage_due(w public.work_orders) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce((_wo_storage(w)->>'due')::numeric, 0);
$$;

-- FUNCTION: _wo_storage_line(public.work_orders)
CREATE FUNCTION public._wo_storage_line(w public.work_orders) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_due numeric := _wo_storage_due(w); s jsonb := _wo_storage(w);
begin
  if v_due <= 0 then return; end if;
  insert into order_items (org_id, order_id, description, qty, unit_price, tax_rate, item_kind)
  values (w.org_id, w.order_id, 'Almacenaje · ' || (s->>'days') || ' días', 1, v_due, 0, 'service');
  update work_orders set storage_charged = storage_charged + v_due, updated_at = now() where id = w.id;
end $$;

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

-- FUNCTION: app_error_review(uuid, text)
CREATE FUNCTION public.app_error_review(p_id uuid, p_note text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_note text := left(btrim(coalesce(p_note, '')), 1000); r app_errors%rowtype; v_name text;
begin
  if not staff_can('errors_review') then raise exception 'PERM_DENIED'; end if;
  if v_note = '' then raise exception 'ERROR_NOTE_REQUIRED'; end if;
  update app_errors set reviewed_at = now(), reviewed_by = auth.uid(), review_note = v_note
   where id = p_id and reviewed_at is null
  returning * into r;
  if not found then raise exception 'ERROR_NOT_OPEN'; end if;
  -- Lo revisó alguien del equipo: le avisa al superadmin
  if not is_platform_admin() then
    select coalesce(nullif(full_name, ''), email) into v_name from profiles where id = auth.uid();
    insert into platform_events (kind, ref_id, title, detail)
    values ('error_review', r.id, left(coalesce(v_name, 'Equipo') || ': ' || r.message, 140), left(v_note, 300));
    perform realtime.send('{}'::jsonb, 'ping', 'plat:inbox', false);
  end if;
end $$;

-- FUNCTION: app_errors_cleanup()
CREATE FUNCTION public.app_errors_cleanup() RETURNS void
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  delete from app_errors where last_seen < now() - interval '90 days';
$$;

-- FUNCTION: app_errors_list(text)
CREATE FUNCTION public.app_errors_list(p_status text DEFAULT 'open'::text) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not staff_can('errors_view') then raise exception 'PERM_DENIED'; end if;
  return coalesce((select jsonb_agg(to_jsonb(x) order by x.last_seen desc) from (
    select a.id, a.source, a.message, a.detail, a.path, a.release, a.hits, a.first_seen, a.last_seen,
           a.reviewed_at, a.review_note, p.full_name as reviewed_by_name
      from app_errors a left join profiles p on p.id = a.reviewed_by
     where case when p_status = 'reviewed' then a.reviewed_at is not null else a.reviewed_at is null end
     order by a.last_seen desc limit 100) x), '[]'::jsonb);
end $$;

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

-- FUNCTION: cancel_quote(uuid)
CREATE FUNCTION public.cancel_quote(p_quote uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare q quotes%rowtype;
begin
  select * into q from quotes where id = p_quote for update;
  if not found or not can_sell(q.branch_id) or not has_perm('sales.quote', q.branch_id) then raise exception 'QUOTE_OFF'; end if;
  if q.status <> 'open' then raise exception 'QUOTE_CLOSED'; end if;
  update quotes set status = 'cancelled' where id = q.id;
end $$;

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

-- FUNCTION: churn_reason_get(uuid)
CREATE FUNCTION public.churn_reason_get(p_org uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_state text; v_due date; r platform_churn_reasons%rowtype;
begin
  if not staff_can('billing_view') then raise exception 'PERM_DENIED'; end if;
  v_state := org_account_state(p_org) ->> 'state';
  select next_billing_date into v_due from organizations where id = p_org;
  select * into r from platform_churn_reasons where org_id = p_org and due_date = v_due;
  return jsonb_build_object(
    'applies', v_state in ('overdue', 'expired_trial'),
    'kind', case when v_state = 'expired_trial' then 'trial' when v_state = 'overdue' then 'paid' end,
    'due_date', v_due,
    'reason', r.reason, 'note', r.note, 'at', r.updated_at,
    'by', (select pr.full_name from profiles pr where pr.id = r.created_by));
end $$;

-- FUNCTION: churn_reason_set(uuid, text, text)
CREATE FUNCTION public.churn_reason_set(p_org uuid, p_reason text, p_note text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_state text; v_due date;
begin
  if not staff_can('billing_churn') then raise exception 'PERM_DENIED'; end if;
  v_state := org_account_state(p_org) ->> 'state';
  if v_state is null or v_state not in ('overdue', 'expired_trial') then raise exception 'CHURN_NOT_APPLICABLE'; end if;
  select next_billing_date into v_due from organizations where id = p_org;
  if v_due is null then raise exception 'CHURN_NOT_APPLICABLE'; end if;
  insert into platform_churn_reasons (org_id, due_date, kind, reason, note)
  values (p_org, v_due, case when v_state = 'overdue' then 'paid' else 'trial' end, p_reason, nullif(trim(coalesce(p_note, '')), ''))
  on conflict (org_id, due_date) do update
    set reason = excluded.reason, note = excluded.note, created_by = auth.uid(), updated_at = now();
end $$;

-- FUNCTION: churn_reasons_summary(integer)
CREATE FUNCTION public.churn_reasons_summary(p_days integer DEFAULT 90) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_pending jsonb;
begin
  if not staff_can('billing_view') then raise exception 'PERM_DENIED'; end if;
  select coalesce(jsonb_agg(jsonb_build_object('org_id', x.id, 'name', x.name, 'kind', x.kind, 'since', x.due) order by x.due), '[]'::jsonb)
    into v_pending
    from (select o.id, o.name, o.next_billing_date as due,
                 case when org_account_state(o.id) ->> 'state' = 'overdue' then 'paid' else 'trial' end as kind
            from organizations o
           where o.deleted_at is null and not o.is_demo and o.next_billing_date < current_date
             and org_account_state(o.id) ->> 'state' in ('overdue', 'expired_trial')
             and not exists (select 1 from platform_churn_reasons r where r.org_id = o.id and r.due_date = o.next_billing_date)) x;
  return jsonb_build_object(
    'days', p_days,
    'reasons', coalesce((select jsonb_agg(jsonb_build_object('reason', reason, 'paid', paid, 'trial', trial) order by paid + trial desc)
                           from (select reason, count(*) filter (where kind = 'paid') paid, count(*) filter (where kind = 'trial') trial
                                   from platform_churn_reasons where due_date >= current_date - p_days group by reason) g), '[]'::jsonb),
    'pending', v_pending);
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

-- FUNCTION: company_unclaimed(uuid)
CREATE FUNCTION public.company_unclaimed(p_org uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_org_owner(p_org) then raise exception 'Sin permiso'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.legal_name, 'currency', c.base_currency,
            'notice_days', c.unclaimed_notice_days, 'limit_days', c.unclaimed_limit_days,
            'final_days', c.unclaimed_final_days, 'storage_fee', c.unclaimed_storage_fee) order by c.created_at), '[]'::jsonb)
            from companies c where c.org_id = p_org and c.deleted_at is null and _workshop_profile(c.id) = 'devices');
end $$;

-- FUNCTION: controlled_book(uuid, date, date)
CREATE FUNCTION public.controlled_book(p_branch uuid, p_from date, p_to date) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_tz text;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not has_perm('inv.controlled_book', b.id) then raise exception 'PERM_DENIED'; end if;
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'Rango de fechas inválido'; end if;
  v_tz := coalesce(b.timezone, 'UTC');
  return coalesce((
    select jsonb_agg(jsonb_build_object('at', d.created_at, 'product', p.name, 'ingredient', p.active_ingredient, 'unit', p.unit,
             'qty', d.qty, 'rx', d.rx_number, 'doctor', d.doctor, 'patient', d.patient,
             'by', pf.full_name, 'receipt_no', o.receipt_no, 'order_id', o.id, 'status', o.status)
             order by d.created_at desc)
      from dispensations d
      join products p on p.id = d.product_id
      join orders o on o.id = d.order_id
      left join profiles pf on pf.id = d.created_by
     where d.branch_id = b.id and d.controlled
       and (d.created_at at time zone v_tz)::date between p_from and p_to
  ), '[]'::jsonb);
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

-- FUNCTION: errors_my_access()
CREATE FUNCTION public.errors_my_access() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select jsonb_build_object('view', staff_can('errors_view'), 'review', staff_can('errors_review'));
$$;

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

-- FUNCTION: hotel_add_charge(uuid, uuid, text, numeric, numeric)
CREATE FUNCTION public.hotel_add_charge(p_stay uuid, p_product uuid, p_description text, p_qty numeric, p_price numeric) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare s hotel_stays%rowtype; pr products%rowtype; v_id uuid;
begin
  s := _hotel_stay(p_stay, 'hotel.charge');
  if s.status <> 'in_house' then raise exception 'STAY_NOT_IN_HOUSE'; end if;
  if p_qty is null or p_qty <= 0 or p_qty > 1000 then raise exception 'Cantidad inválida'; end if;
  if p_product is not null then
    select * into pr from products p where p.id = p_product and _hotel_chargeable(p, s.company_id);
    if not found then raise exception 'Producto no disponible'; end if;
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate, item_kind)
    values (s.org_id, s.order_id, pr.id, pr.name, p_qty, pr.unit_price, pr.tax_rate,
            case when pr.product_type = 'service' then 'service' else 'product' end)
    returning id into v_id;
  else
    if coalesce(trim(p_description), '') = '' then raise exception 'CHARGE_DESCRIPTION'; end if;
    if p_price is null or p_price <= 0 then raise exception 'Precio inválido'; end if;
    insert into order_items (org_id, order_id, description, qty, unit_price, tax_rate, item_kind)
    values (s.org_id, s.order_id, left(trim(p_description), 200), p_qty, round(p_price, 2), 0, 'service')
    returning id into v_id;
  end if;
  return v_id;
end $$;

-- FUNCTION: hotel_board(uuid, date, integer)
CREATE FUNCTION public.hotel_board(p_branch uuid, p_from date, p_days integer) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_to date;
begin
  b := _hotel_branch(p_branch);
  if not _hotel_see(b.id) then raise exception 'PERM_DENIED'; end if;
  v_to := p_from + least(greatest(coalesce(p_days, 14), 1), 62);
  return coalesce((select jsonb_agg(jsonb_build_object(
           'id', s.id, 'room_id', s.room_id, 'status', s.status, 'arrival', s.arrival, 'departure', s.departure,
           'guest', c.name, 'adults', s.adults, 'children', s.children, 'channel', s.channel,
           'deposit', hotel_deposit_total(s.id)) order by s.arrival)
    from hotel_stays s join customers c on c.id = s.customer_id
   where s.branch_id = b.id and s.status in ('reserved', 'in_house', 'checked_out')
     and s.arrival < v_to and p_from < s.departure), '[]'::jsonb);
end $$;

-- FUNCTION: hotel_branches()
CREATE FUNCTION public.hotel_branches() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'company', c.legal_name, 'today', branch_today(b.id),
                                               'country', c.country_code, 'currency', c.base_currency,
                                               'perms', _hotel_perms(b.id)) order by c.legal_name, b.code), '[]'::jsonb)
    from branches b join companies c on c.id = b.company_id
   where b.deleted_at is null and b.is_active and c.deleted_at is null
     and 'lodging' = any(company_modules(b.company_id))
     and _hotel_see(b.id);
$$;

-- FUNCTION: hotel_cancel(uuid, boolean, boolean, text)
CREATE FUNCTION public.hotel_cancel(p_stay uuid, p_no_show boolean, p_keep_deposit boolean, p_reason text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare s hotel_stays%rowtype; p payments%rowtype; v_dep numeric; v_late boolean; v_left numeric;
begin
  s := _hotel_stay(p_stay, 'hotel.cancel');
  if s.status <> 'reserved' then raise exception 'STAY_NOT_RESERVED'; end if;
  if coalesce(p_no_show, false) and s.arrival > branch_today(s.branch_id) then raise exception 'STAY_NOT_TODAY'; end if;
  v_dep := hotel_deposit_total(s.id);
  if coalesce(p_keep_deposit, false) and v_dep > 0 then
    delete from order_items where order_id = s.order_id;
    insert into order_items (org_id, order_id, description, qty, unit_price, tax_rate, item_kind)
    values (s.org_id, s.order_id, case when coalesce(p_no_show, false) then 'No presentado' else 'Cancelación' end || ' · ' || to_char(s.arrival, 'DD/MM/YYYY'),
            1, v_dep, 0, 'service');
    update orders set status = 'confirmed' where id = s.order_id;
    for p in select py.* from hotel_stay_deposits sd join payments py on py.id = sd.payment_id
              where sd.stay_id = s.id and not exists (select 1 from payments r where r.reverses_payment_id = py.id) loop
      v_left := _hotel_allocate(s.id, p.id, p.amount);
    end loop;
  else
    for p in select py.* from hotel_stay_deposits sd join payments py on py.id = sd.payment_id
              where sd.stay_id = s.id and not exists (select 1 from payments r where r.reverses_payment_id = py.id) loop
      v_late := exists (select 1 from register_shifts where id = p.shift_id and status <> 'open');
      insert into payments (branch_id, customer_id, origin_type, shift_id, collected_by, method, amount, currency,
                            custody_status, reverses_payment_id, needs_review, review_note, collected_at)
      values (p.branch_id, p.customer_id, p.origin_type, p.shift_id, auth.uid(), p.method, -p.amount, p.currency,
              p.custody_status, p.id, v_late,
              case when v_late then 'Devolución de anticipo de hotel después del cierre de caja' end, now());
    end loop;
    update orders set status = 'cancelled' where id = s.order_id and status = 'draft';
  end if;
  update hotel_stays set status = case when coalesce(p_no_show, false) then 'no_show' else 'cancelled' end,
         cancelled_at = now(), cancelled_by = auth.uid(), cancel_reason = nullif(left(trim(coalesce(p_reason, '')), 200), '')
   where id = s.id;
end $$;

-- FUNCTION: hotel_charge_order(uuid, uuid)
CREATE FUNCTION public.hotel_charge_order(p_stay uuid, p_order uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare s hotel_stays%rowtype; o orders%rowtype;
begin
  s := _hotel_stay(p_stay, 'hotel.charge');
  if s.status <> 'in_house' then raise exception 'STAY_NOT_IN_HOUSE'; end if;
  select * into o from orders where id = p_order for update;
  if not found or o.branch_id <> s.branch_id or not _hotel_order_chargeable(o) then raise exception 'ORDER_NOT_CHARGEABLE'; end if;
  insert into hotel_stay_orders (branch_id, stay_id, order_id) values (s.branch_id, s.id, o.id);
end $$;

-- FUNCTION: hotel_charge_products(uuid)
CREATE FUNCTION public.hotel_charge_products(p_stay uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare s hotel_stays%rowtype;
begin
  s := _hotel_stay(p_stay, 'hotel.charge');
  return coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'price', p.unit_price) order by p.name)
                     from products p where _hotel_chargeable(p, s.company_id)), '[]'::jsonb);
end $$;

-- FUNCTION: hotel_chargeable_orders(uuid)
CREATE FUNCTION public.hotel_chargeable_orders(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype;
begin
  b := _hotel_need(p_branch, 'hotel.charge');
  return coalesce((select jsonb_agg(jsonb_build_object(
           'id', o.id, 'ticket_no', o.ticket_no, 'total', o.total_amount, 'at', o.created_at, 'type', o.order_type,
           'label', coalesce((select dt.name from dining_tables dt where dt.id = o.table_id), o.delivery_address, c.name))
         order by o.created_at desc)
    from orders o join customers c on c.id = o.customer_id
   where o.branch_id = b.id and o.created_at > now() - interval '3 days' and _hotel_order_chargeable(o)), '[]'::jsonb);
end $$;

-- FUNCTION: hotel_checkin(uuid, jsonb)
CREATE FUNCTION public.hotel_checkin(p_stay uuid, p_guests jsonb) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $_$
declare s hotel_stays%rowtype; r hotel_rooms%rowtype; g jsonb; v_today date; n int := 0;
begin
  s := _hotel_stay(p_stay, 'hotel.checkin');
  if s.status not in ('reserved', 'in_house') then raise exception 'STAY_CLOSED'; end if;
  if jsonb_typeof(p_guests) <> 'array' or jsonb_array_length(p_guests) = 0 then raise exception 'GUEST_REQUIRED'; end if;
  if jsonb_array_length(p_guests) > 20 then raise exception 'GUEST_REQUIRED'; end if;
  for g in select * from jsonb_array_elements(p_guests) loop
    if coalesce(trim(g->>'full_name'), '') = '' or coalesce(trim(g->>'doc_number'), '') = ''
       or coalesce(g->>'nationality', '') !~ '^[A-Za-z]{2}$' or coalesce(g->>'doc_type', '') not in ('ci', 'passport', 'dni', 'other') then
      raise exception 'GUEST_INCOMPLETE';
    end if;
  end loop;
  if s.status = 'reserved' then
    v_today := branch_today(s.branch_id);
    if s.arrival > v_today then raise exception 'STAY_NOT_TODAY'; end if;
    if s.departure <= v_today then raise exception 'STAY_DATES'; end if;
    r := _hotel_lock_room(s.room_id, s.branch_id);
    if r.hk_status not in ('clean', 'inspected') then raise exception 'ROOM_NOT_READY'; end if;
    if exists (select 1 from hotel_stays x where x.room_id = r.id and x.status = 'in_house' and x.id <> s.id) then raise exception 'ROOM_OCCUPIED'; end if;
    -- Llegó después de la fecha reservada: la estadía empieza hoy
    update hotel_stays set status = 'in_house', arrival = v_today, checked_in_at = now(), checked_in_by = auth.uid() where id = s.id;
  end if;
  delete from hotel_guests where stay_id = s.id;
  for g in select * from jsonb_array_elements(p_guests) loop
    n := n + 1;
    insert into hotel_guests (branch_id, stay_id, is_primary, full_name, doc_type, doc_number, nationality, birth_date, profession, origin, destination, phone)
    values (s.branch_id, s.id, n = 1, left(trim(g->>'full_name'), 120), g->>'doc_type', left(trim(g->>'doc_number'), 30), upper(g->>'nationality'),
            nullif(g->>'birth_date', '')::date, nullif(left(trim(coalesce(g->>'profession', '')), 60), ''),
            nullif(left(trim(coalesce(g->>'origin', '')), 80), ''), nullif(left(trim(coalesce(g->>'destination', '')), 80), ''),
            nullif(left(trim(coalesce(g->>'phone', '')), 30), ''));
  end loop;
end $_$;

-- FUNCTION: hotel_checkout(uuid)
CREATE FUNCTION public.hotel_checkout(p_stay uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare s hotel_stays%rowtype; r hotel_rooms%rowtype; v_today date; v_nights int; v_total numeric; d record; v_left numeric;
begin
  s := _hotel_stay(p_stay, 'hotel.checkout');
  if s.status <> 'in_house' then raise exception 'STAY_NOT_IN_HOUSE'; end if;
  select * into r from hotel_rooms where id = s.room_id;
  v_today := branch_today(s.branch_id);
  v_nights := greatest(1, v_today - s.arrival);
  if s.rate > 0 then
    insert into order_items (org_id, order_id, description, qty, unit_price, tax_rate, item_kind)
    values (s.org_id, s.order_id, 'Alojamiento · Hab. ' || r.number || ' · ' || to_char(s.arrival, 'DD/MM') || '–' || to_char(s.arrival + v_nights, 'DD/MM'),
            v_nights, s.rate, 0, 'service');
  end if;
  if not exists (select 1 from order_items where order_id = s.order_id and kitchen_status is distinct from 'cancelled') then raise exception 'FOLIO_EMPTY'; end if;
  -- Los anticipos se aplican a la cuenta de la estadía y no pueden pasar su total: el sobrante se devuelve antes (reverso del cobro)
  v_total := coalesce((select sum(i.line_total + round(i.line_total * i.tax_rate, 2)) from order_items i where i.order_id = s.order_id and i.kitchen_status is distinct from 'cancelled'), 0);
  if hotel_deposit_total(s.id) > v_total + 0.004 then raise exception 'DEPOSIT_EXCEEDS'; end if;
  update orders set status = 'confirmed' where id = s.order_id;
  for d in select p.id, p.amount - coalesce((select sum(x.amount) from payment_allocations x where x.payment_id = p.id), 0) as free
             from hotel_stay_deposits sd join payments p on p.id = sd.payment_id
            where sd.stay_id = s.id and not exists (select 1 from payments rv where rv.reverses_payment_id = p.id)
            order by p.collected_at loop
    continue when d.free <= 0;
    v_left := _hotel_allocate(s.id, d.id, d.free);
  end loop;
  update hotel_stays set status = 'checked_out', departure = s.arrival + v_nights, checked_out_at = now(), checked_out_by = auth.uid() where id = s.id;
  update hotel_rooms set hk_status = 'dirty', hk_note = null, hk_at = now(), hk_by = auth.uid() where id = s.room_id;
  return s.order_id;
end $$;

-- FUNCTION: hotel_deposit(uuid, public.payment_method, numeric, uuid)
CREATE FUNCTION public.hotel_deposit(p_stay uuid, p_method public.payment_method, p_amount numeric, p_uuid uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare s hotel_stays%rowtype; sh register_shifts%rowtype; v_pay uuid; v_cur char(3);
begin
  if p_uuid is not null then
    select id into v_pay from payments where offline_uuid = p_uuid;
    if v_pay is not null then return v_pay; end if;
  end if;
  s := _hotel_stay(p_stay, 'hotel.deposit');
  if s.status not in ('reserved', 'in_house') then raise exception 'STAY_CLOSED'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Monto inválido'; end if;
  sh := my_open_shift();
  if sh.id is null or sh.branch_id <> s.branch_id then raise exception 'Necesita un turno de caja abierto propio en esta sucursal'; end if;
  select base_currency into v_cur from companies where id = s.company_id;
  insert into payments (branch_id, customer_id, origin_type, shift_id, collected_by, method, amount, currency, custody_status, offline_uuid, collected_at)
  values (s.branch_id, s.customer_id, 'pos_counter', sh.id, auth.uid(), p_method, round(p_amount, 2), v_cur,
          (case when p_method <> 'cash' then 'direct_to_account' else 'in_register' end)::custody_status, p_uuid, now())
  returning id into v_pay;
  insert into hotel_stay_deposits (branch_id, stay_id, payment_id) values (s.branch_id, s.id, v_pay);
  return v_pay;
end $$;

-- FUNCTION: hotel_deposit_total(uuid)
CREATE FUNCTION public.hotel_deposit_total(p_stay uuid) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(sum(p.amount), 0) from hotel_stay_deposits d join payments p on p.id = d.payment_id
   where d.stay_id = p_stay and not exists (select 1 from payments r where r.reverses_payment_id = p.id);
$$;

-- FUNCTION: hotel_folio_balance(uuid)
CREATE FUNCTION public.hotel_folio_balance(p_stay uuid) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(sum(ins.amount - installment_paid(ins.id)), 0)
    from _hotel_folio_orders(p_stay) f
    join orders o on o.id = f.order_id and o.status = 'confirmed'
    join installments ins on ins.order_id = o.id;
$$;

-- FUNCTION: hotel_folio_pay(uuid, public.payment_method, numeric, uuid)
CREATE FUNCTION public.hotel_folio_pay(p_stay uuid, p_method public.payment_method, p_amount numeric, p_uuid uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare s hotel_stays%rowtype; sh register_shifts%rowtype; v_first uuid; v_pay uuid; v_cur char(3); v_left numeric; v_take numeric; c record;
begin
  if p_uuid is not null then
    select id into v_pay from payments where offline_uuid = p_uuid;
    if v_pay is not null then return v_pay; end if;
  end if;
  s := _hotel_stay(p_stay, 'hotel.checkout');
  if s.status <> 'checked_out' then raise exception 'STAY_NOT_CHECKED_OUT'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Monto inválido'; end if;
  v_left := round(p_amount, 2);
  if v_left > hotel_folio_balance(s.id) + 0.004 then raise exception 'El monto excede la deuda pendiente'; end if;
  sh := my_open_shift();
  if sh.id is null or sh.branch_id <> s.branch_id then raise exception 'Necesita un turno de caja abierto propio en esta sucursal'; end if;
  select base_currency into v_cur from companies where id = s.company_id;
  for c in select ins.customer_id, min(f.pos) as pos, sum(ins.amount - installment_paid(ins.id)) as bal
             from _hotel_folio_orders(s.id) f
             join orders o on o.id = f.order_id and o.status = 'confirmed'
             join installments ins on ins.order_id = o.id
            group by ins.customer_id
           having sum(ins.amount - installment_paid(ins.id)) > 0
            order by min(f.pos) loop
    exit when v_left <= 0;
    v_take := least(v_left, c.bal);
    insert into payments (branch_id, customer_id, origin_type, shift_id, collected_by, method, amount, currency, custody_status, offline_uuid, collected_at)
    values (s.branch_id, c.customer_id, 'pos_counter', sh.id, auth.uid(), p_method, v_take, v_cur,
            (case when p_method <> 'cash' then 'direct_to_account' else 'in_register' end)::custody_status,
            case when v_first is null then p_uuid end, now())
    returning id into v_pay;
    if _hotel_allocate(s.id, v_pay, v_take) > 0.004 then raise exception 'El monto excede la deuda pendiente'; end if;
    v_first := coalesce(v_first, v_pay);
    v_left := v_left - v_take;
  end loop;
  if v_left > 0.004 then raise exception 'El monto excede la deuda pendiente'; end if;
  return v_first;
end $$;

-- FUNCTION: hotel_guest_register(uuid, date, date, boolean)
CREATE FUNCTION public.hotel_guest_register(p_branch uuid, p_from date, p_to date, p_foreign_only boolean) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype;
begin
  b := _hotel_need(p_branch, 'hotel.guest_register');
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'Rango de fechas inválido'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
           'full_name', g.full_name, 'doc_type', g.doc_type, 'doc_number', g.doc_number, 'nationality', g.nationality,
           'birth_date', g.birth_date, 'profession', g.profession, 'origin', g.origin, 'destination', g.destination,
           'room', r.number, 'checked_in_at', s.checked_in_at, 'arrival', s.arrival, 'departure', s.departure,
           'checked_out_at', s.checked_out_at) order by s.checked_in_at, g.is_primary desc)
    from hotel_guests g join hotel_stays s on s.id = g.stay_id join hotel_rooms r on r.id = s.room_id
    join companies c on c.id = s.company_id
   where s.branch_id = b.id and s.status in ('in_house', 'checked_out')
     and s.arrival <= p_to and s.departure >= p_from
     and (not coalesce(p_foreign_only, false) or g.nationality <> c.country_code)), '[]'::jsonb);
end $$;

-- FUNCTION: hotel_offered_keys(text)
CREATE FUNCTION public.hotel_offered_keys(p_role text) RETURNS text[]
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case p_role
    when 'supervisor' then hotel_perm_keys()
    when 'manager' then hotel_perm_keys()
    when 'reception' then array['hotel.reserve', 'hotel.cancel', 'hotel.deposit', 'hotel.checkin', 'hotel.checkout', 'hotel.charge',
                                'hotel.charge_remove', 'hotel.rate', 'hotel.housekeeping', 'hotel.inspect', 'hotel.guest_register', 'hotel.reports']
    when 'cashier' then array['hotel.deposit', 'hotel.checkout', 'hotel.charge', 'hotel.charge_remove']
    when 'waiter' then array['hotel.charge']
    when 'housekeeping' then array['hotel.housekeeping', 'hotel.inspect', 'hotel.out_of_service']
    when 'technician' then array['hotel.housekeeping', 'hotel.out_of_service']
    when 'accountant' then array['hotel.reports', 'hotel.guest_register']
    when 'director' then array['hotel.reports', 'hotel.guest_register']
    when 'secretary' then array['hotel.reports']
    else '{}'::text[] end;
$$;

-- FUNCTION: hotel_perm_default(text, text)
CREATE FUNCTION public.hotel_perm_default(p_role text, p_key text) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case p_role
    when 'supervisor' then true
    when 'manager' then true
    when 'reception' then p_key in ('hotel.reserve', 'hotel.deposit', 'hotel.checkin', 'hotel.checkout', 'hotel.charge', 'hotel.housekeeping', 'hotel.guest_register')
    when 'cashier' then p_key in ('hotel.deposit', 'hotel.checkout', 'hotel.charge')
    when 'waiter' then p_key = 'hotel.charge'
    when 'housekeeping' then p_key in ('hotel.housekeeping', 'hotel.out_of_service')
    when 'technician' then p_key = 'hotel.out_of_service'
    when 'accountant' then p_key in ('hotel.reports', 'hotel.guest_register')
    when 'director' then p_key in ('hotel.reports', 'hotel.guest_register')
    when 'secretary' then p_key = 'hotel.reports'
    else false end;
$$;

-- FUNCTION: hotel_perm_keys()
CREATE FUNCTION public.hotel_perm_keys() RETURNS text[]
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select array['hotel.rooms', 'hotel.reserve', 'hotel.cancel', 'hotel.deposit', 'hotel.checkin', 'hotel.checkout',
               'hotel.charge', 'hotel.charge_remove', 'hotel.rate', 'hotel.housekeeping', 'hotel.inspect',
               'hotel.out_of_service', 'hotel.guest_register', 'hotel.reports'];
$$;

-- FUNCTION: hotel_remove_charge(uuid)
CREATE FUNCTION public.hotel_remove_charge(p_item uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_stay uuid; s hotel_stays%rowtype;
begin
  select hs.id into v_stay from order_items i join hotel_stays hs on hs.order_id = i.order_id where i.id = p_item;
  if v_stay is null then raise exception 'CHARGE_NOT_FOUND'; end if;
  s := _hotel_stay(v_stay, 'hotel.charge_remove');
  if s.status <> 'in_house' then raise exception 'STAY_NOT_IN_HOUSE'; end if;
  delete from order_items where id = p_item and order_id = s.order_id;
end $$;

-- FUNCTION: hotel_report(uuid, date, date)
CREATE FUNCTION public.hotel_report(p_branch uuid, p_from date, p_to date) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_days int; v_rooms int; v_sold numeric; v_rev numeric;
begin
  b := _hotel_need(p_branch, 'hotel.reports');
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'Rango de fechas inválido'; end if;
  v_days := p_to - p_from + 1;
  v_rooms := (select count(*) from hotel_rooms where branch_id = b.id and deleted_at is null and hk_status <> 'out_of_service');
  select coalesce(sum(n), 0), coalesce(sum(n * rate), 0) into v_sold, v_rev
    from (select s.rate, greatest(0, least(s.departure, p_to + 1) - greatest(s.arrival, p_from)) as n
            from hotel_stays s where s.branch_id = b.id and s.status in ('in_house', 'checked_out')
             and s.arrival <= p_to and s.departure > p_from) x;
  return jsonb_build_object(
    'rooms', v_rooms, 'days', v_days, 'available', v_rooms * v_days, 'sold', v_sold, 'revenue', v_rev,
    'occupancy', case when v_rooms * v_days > 0 then round(v_sold * 100 / (v_rooms * v_days), 1) end,
    'adr', case when v_sold > 0 then round(v_rev / v_sold, 2) end,
    'revpar', case when v_rooms * v_days > 0 then round(v_rev / (v_rooms * v_days), 2) end,
    'arrivals', (select count(*) from hotel_stays where branch_id = b.id and status in ('in_house', 'checked_out') and arrival between p_from and p_to),
    'departures', (select count(*) from hotel_stays where branch_id = b.id and status = 'checked_out' and departure between p_from and p_to),
    'cancelled', (select count(*) from hotel_stays where branch_id = b.id and status = 'cancelled' and arrival between p_from and p_to),
    'no_show', (select count(*) from hotel_stays where branch_id = b.id and status = 'no_show' and arrival between p_from and p_to),
    'guests', (select count(*) from hotel_guests g join hotel_stays s on s.id = g.stay_id
                where s.branch_id = b.id and s.status in ('in_house', 'checked_out') and s.arrival between p_from and p_to),
    'foreign', (select count(*) from hotel_guests g join hotel_stays s on s.id = g.stay_id join companies c on c.id = s.company_id
                 where s.branch_id = b.id and s.status in ('in_house', 'checked_out') and s.arrival between p_from and p_to
                   and g.nationality <> c.country_code),
    'channels', coalesce((select jsonb_object_agg(channel, n) from (select channel, count(*) n from hotel_stays
                            where branch_id = b.id and status in ('in_house', 'checked_out') and arrival between p_from and p_to group by channel) x), '{}'::jsonb));
end $$;

-- FUNCTION: hotel_reserve(uuid, uuid, date, date, text, text, integer, integer, text, text, numeric, uuid)
CREATE FUNCTION public.hotel_reserve(p_branch uuid, p_room uuid, p_arrival date, p_departure date, p_name text, p_phone text, p_adults integer DEFAULT 1, p_children integer DEFAULT 0, p_channel text DEFAULT 'phone'::text, p_notes text DEFAULT NULL::text, p_rate numeric DEFAULT NULL::numeric, p_customer uuid DEFAULT NULL::uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; r hotel_rooms%rowtype; v_type_rate numeric; v_rate numeric; v_cust uuid; v_order uuid; v_id uuid; v_cur char(3);
begin
  b := _hotel_need(p_branch, 'hotel.reserve');
  r := _hotel_lock_room(p_room, b.id);
  if r.hk_status = 'out_of_service' then raise exception 'ROOM_OUT_OF_SERVICE'; end if;
  if p_arrival is null or p_departure is null or p_departure <= p_arrival then raise exception 'STAY_DATES'; end if;
  if p_arrival < branch_today(b.id) then raise exception 'STAY_PAST'; end if;
  if p_departure - p_arrival > 365 then raise exception 'STAY_DATES'; end if;
  if not _hotel_room_free(r.id, p_arrival, p_departure, null) then raise exception 'ROOM_TAKEN'; end if;
  select rate into v_type_rate from hotel_room_types where id = r.room_type_id;
  v_rate := round(coalesce(p_rate, v_type_rate), 2);
  if v_rate < 0 then raise exception 'Precio inválido'; end if;
  if v_rate <> v_type_rate and not has_perm('hotel.rate', b.id) then raise exception 'PERM_DENIED'; end if;
  if p_customer is not null then
    select id into v_cust from customers where id = p_customer and company_id = b.company_id and deleted_at is null;
    if v_cust is null then raise exception 'Cliente inexistente'; end if;
  else
    if coalesce(trim(p_name), '') = '' then raise exception 'STAY_GUEST_NAME'; end if;
    v_cust := customer_by_phone(b.id, p_name, p_phone, null);
  end if;
  select base_currency into v_cur from companies where id = b.company_id;
  -- La cuenta de la habitación: un pedido en borrador que se confirma en el check-out
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, notes)
  values (b.id, v_cust, auth.uid(), 'cash', v_cur, 'counter', 'Hab. ' || r.number)
  returning id into v_order;
  insert into hotel_stays (branch_id, room_id, customer_id, order_id, arrival, departure, adults, children, rate, channel, notes)
  values (b.id, r.id, v_cust, v_order, p_arrival, p_departure, coalesce(p_adults, 1), coalesce(p_children, 0), v_rate,
          coalesce(p_channel, 'phone'), nullif(left(trim(coalesce(p_notes, '')), 500), ''))
  returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: hotel_room_remove(uuid)
CREATE FUNCTION public.hotel_room_remove(p_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r hotel_rooms%rowtype;
begin
  select * into r from hotel_rooms where id = p_id and deleted_at is null for update;
  if not found then raise exception 'ROOM_NOT_FOUND'; end if;
  perform _hotel_need(r.branch_id, 'hotel.rooms');
  if exists (select 1 from hotel_stays where room_id = r.id and status in ('reserved', 'in_house')) then raise exception 'ROOM_HAS_STAYS'; end if;
  update hotel_rooms set deleted_at = now() where id = r.id;
end $$;

-- FUNCTION: hotel_room_save(uuid, uuid, uuid, text, text)
CREATE FUNCTION public.hotel_room_save(p_id uuid, p_branch uuid, p_type uuid, p_number text, p_floor text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_id uuid := p_id; v_num text := nullif(trim(coalesce(p_number, '')), '');
begin
  b := _hotel_need(p_branch, 'hotel.rooms');
  if v_num is null or length(v_num) > 12 then raise exception 'ROOM_NUMBER'; end if;
  if not exists (select 1 from hotel_room_types where id = p_type and branch_id = b.id and deleted_at is null) then raise exception 'ROOM_TYPE_NOT_FOUND'; end if;
  if exists (select 1 from hotel_rooms where branch_id = b.id and deleted_at is null and lower(trim(number)) = lower(v_num) and id is distinct from p_id) then
    raise exception 'ROOM_EXISTS';
  end if;
  if v_id is null then
    insert into hotel_rooms (branch_id, room_type_id, number, floor) values (b.id, p_type, v_num, nullif(left(trim(coalesce(p_floor, '')), 20), ''))
    returning id into v_id;
  else
    update hotel_rooms set room_type_id = p_type, number = v_num, floor = nullif(left(trim(coalesce(p_floor, '')), 20), '')
     where id = v_id and branch_id = b.id and deleted_at is null;
    if not found then raise exception 'ROOM_NOT_FOUND'; end if;
  end if;
  return v_id;
end $$;

-- FUNCTION: hotel_room_status(uuid, text, text)
CREATE FUNCTION public.hotel_room_status(p_room uuid, p_status text, p_note text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r hotel_rooms%rowtype; v_key text;
begin
  select * into r from hotel_rooms where id = p_room and deleted_at is null for update;
  if not found then raise exception 'ROOM_NOT_FOUND'; end if;
  if p_status not in ('dirty', 'clean', 'inspected', 'out_of_service') then raise exception 'ROOM_STATUS'; end if;
  v_key := case when p_status = 'out_of_service' or r.hk_status = 'out_of_service' then 'hotel.out_of_service'
                when p_status = 'inspected' then 'hotel.inspect'
                else 'hotel.housekeeping' end;
  perform _hotel_need(r.branch_id, v_key);
  if p_status = 'inspected' and r.hk_status <> 'clean' then raise exception 'ROOM_NOT_CLEAN'; end if;
  if p_status = 'out_of_service' then
    if coalesce(trim(p_note), '') = '' then raise exception 'ROOM_OOS_NOTE'; end if;
    if exists (select 1 from hotel_stays where room_id = r.id and status = 'in_house') then raise exception 'ROOM_OCCUPIED'; end if;
  end if;
  update hotel_rooms set hk_status = p_status,
         hk_note = case when p_status = 'out_of_service' then left(trim(p_note), 300) else nullif(left(trim(coalesce(p_note, '')), 300), '') end,
         hk_at = now(), hk_by = auth.uid()
   where id = r.id;
end $$;

-- FUNCTION: hotel_room_type_remove(uuid)
CREATE FUNCTION public.hotel_room_type_remove(p_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare t hotel_room_types%rowtype;
begin
  select * into t from hotel_room_types where id = p_id and deleted_at is null;
  if not found then raise exception 'ROOM_TYPE_NOT_FOUND'; end if;
  perform _hotel_need(t.branch_id, 'hotel.rooms');
  if exists (select 1 from hotel_rooms where room_type_id = t.id and deleted_at is null) then raise exception 'ROOM_TYPE_IN_USE'; end if;
  update hotel_room_types set deleted_at = now() where id = t.id;
end $$;

-- FUNCTION: hotel_room_type_save(uuid, uuid, text, integer, numeric)
CREATE FUNCTION public.hotel_room_type_save(p_id uuid, p_branch uuid, p_name text, p_capacity integer, p_rate numeric) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_id uuid := p_id; v_name text := nullif(trim(coalesce(p_name, '')), '');
begin
  b := _hotel_need(p_branch, 'hotel.rooms');
  if v_name is null then raise exception 'ROOM_TYPE_NAME'; end if;
  if p_rate is null or p_rate < 0 then raise exception 'Precio inválido'; end if;
  if exists (select 1 from hotel_room_types where branch_id = b.id and deleted_at is null and lower(trim(name)) = lower(v_name) and id is distinct from p_id) then
    raise exception 'ROOM_TYPE_EXISTS';
  end if;
  if v_id is null then
    insert into hotel_room_types (branch_id, name, capacity, rate) values (b.id, left(v_name, 60), coalesce(p_capacity, 2), round(p_rate, 2))
    returning id into v_id;
  else
    update hotel_room_types set name = left(v_name, 60), capacity = coalesce(p_capacity, capacity), rate = round(p_rate, 2)
     where id = v_id and branch_id = b.id and deleted_at is null;
    if not found then raise exception 'ROOM_TYPE_NOT_FOUND'; end if;
  end if;
  return v_id;
end $$;

-- FUNCTION: hotel_set_rate(uuid, numeric)
CREATE FUNCTION public.hotel_set_rate(p_stay uuid, p_rate numeric) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare s hotel_stays%rowtype;
begin
  s := _hotel_stay(p_stay, 'hotel.rate');
  if s.status not in ('reserved', 'in_house') then raise exception 'STAY_CLOSED'; end if;
  if p_rate is null or p_rate < 0 then raise exception 'Precio inválido'; end if;
  update hotel_stays set rate = round(p_rate, 2) where id = s.id;
end $$;

-- FUNCTION: hotel_setup(uuid)
CREATE FUNCTION public.hotel_setup(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype;
begin
  b := _hotel_branch(p_branch);
  if not _hotel_see(b.id) then raise exception 'PERM_DENIED'; end if;
  return jsonb_build_object(
    'types', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'capacity', t.capacity, 'rate', t.rate,
                                  'rooms', (select count(*) from hotel_rooms r where r.room_type_id = t.id and r.deleted_at is null)) order by t.name)
                         from hotel_room_types t where t.branch_id = b.id and t.deleted_at is null), '[]'::jsonb),
    'rooms', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'number', r.number, 'floor', r.floor, 'type_id', r.room_type_id,
                                  'type', t.name, 'capacity', t.capacity, 'rate', t.rate, 'hk_status', r.hk_status, 'hk_note', r.hk_note,
                                  'hk_at', r.hk_at, 'hk_by', (select full_name from profiles where id = r.hk_by),
                                  'occupied', exists (select 1 from hotel_stays s where s.room_id = r.id and s.status = 'in_house'))
                                order by r.floor nulls first, r.number)
                         from hotel_rooms r join hotel_room_types t on t.id = r.room_type_id
                        where r.branch_id = b.id and r.deleted_at is null), '[]'::jsonb),
    'perms', _hotel_perms(b.id));
end $$;

-- FUNCTION: hotel_stay_detail(uuid)
CREATE FUNCTION public.hotel_stay_detail(p_stay uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare s hotel_stays%rowtype; o orders%rowtype; v_nights int; v_lines numeric; v_linked numeric;
begin
  select * into s from hotel_stays where id = p_stay;
  if not found then raise exception 'STAY_NOT_FOUND'; end if;
  perform _hotel_branch(s.branch_id);
  if not _hotel_see(s.branch_id) then raise exception 'PERM_DENIED'; end if;
  select * into o from orders where id = s.order_id;
  v_nights := case when s.status = 'in_house' then greatest(1, branch_today(s.branch_id) - s.arrival)
                   else s.departure - s.arrival end;
  v_lines := coalesce((select sum(i.line_total + round(i.line_total * i.tax_rate, 2)) from order_items i
                        where i.order_id = s.order_id and i.kitchen_status is distinct from 'cancelled'), 0);
  v_linked := coalesce((select sum(lo.total_amount) from hotel_stay_orders so join orders lo on lo.id = so.order_id where so.stay_id = s.id), 0);
  return jsonb_build_object(
    'stay', to_jsonb(s) - 'org_id' - 'company_id',
    'room', (select jsonb_build_object('id', r.id, 'number', r.number, 'type', t.name, 'hk_status', r.hk_status)
               from hotel_rooms r join hotel_room_types t on t.id = r.room_type_id where r.id = s.room_id),
    'customer', (select jsonb_build_object('id', c.id, 'name', c.name, 'phone', c.phone) from customers c where c.id = s.customer_id),
    'guests', coalesce((select jsonb_agg(to_jsonb(g) - 'org_id' - 'company_id' order by g.is_primary desc, g.created_at)
                          from hotel_guests g where g.stay_id = s.id), '[]'::jsonb),
    'deposits', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'method', p.method, 'amount', p.amount, 'at', p.collected_at,
                                   'receipt_no', p.receipt_no,
                                   'refunded', exists (select 1 from payments r where r.reverses_payment_id = p.id)) order by p.collected_at)
                            from hotel_stay_deposits d join payments p on p.id = d.payment_id where d.stay_id = s.id), '[]'::jsonb),
    'lines', coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'description', i.description, 'qty', i.qty, 'price', i.unit_price,
                                'total', i.line_total + round(i.line_total * i.tax_rate, 2), 'at', i.created_at) order by i.created_at)
                         from order_items i where i.order_id = s.order_id and i.kitchen_status is distinct from 'cancelled'), '[]'::jsonb),
    'orders', coalesce((select jsonb_agg(jsonb_build_object('id', lo.id, 'ticket_no', lo.ticket_no, 'type', lo.order_type,
                                 'total', lo.total_amount, 'at', lo.created_at, 'receipt_no', lo.receipt_no) order by so.created_at)
                          from hotel_stay_orders so join orders lo on lo.id = so.order_id where so.stay_id = s.id), '[]'::jsonb),
    'nights', v_nights,
    'lodging', case when s.status = 'in_house' then v_nights * s.rate else 0 end,
    'charges', v_lines + v_linked,
    'deposit', hotel_deposit_total(s.id),
    'balance', case when s.status = 'checked_out' then hotel_folio_balance(s.id) end,
    'order_status', o.status,
    'receipt_no', o.receipt_no,
    'currency', o.currency,
    'perms', _hotel_perms(s.branch_id));
end $$;

-- FUNCTION: hotel_stay_update(uuid, uuid, date, date, integer, integer, text)
CREATE FUNCTION public.hotel_stay_update(p_stay uuid, p_room uuid, p_arrival date, p_departure date, p_adults integer, p_children integer, p_notes text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare s hotel_stays%rowtype; r hotel_rooms%rowtype; v_arrival date;
begin
  s := _hotel_stay(p_stay, 'hotel.reserve');
  if s.status not in ('reserved', 'in_house') then raise exception 'STAY_CLOSED'; end if;
  v_arrival := case when s.status = 'in_house' then s.arrival else coalesce(p_arrival, s.arrival) end;
  if p_departure is null or p_departure <= v_arrival or p_departure - v_arrival > 365 then raise exception 'STAY_DATES'; end if;
  if s.status = 'reserved' and v_arrival < branch_today(s.branch_id) then raise exception 'STAY_PAST'; end if;
  if s.status = 'in_house' and p_departure < branch_today(s.branch_id) then raise exception 'STAY_DATES'; end if;
  r := _hotel_lock_room(coalesce(p_room, s.room_id), s.branch_id);
  if r.id <> s.room_id then
    perform _hotel_lock_room(s.room_id, s.branch_id);
    if r.hk_status = 'out_of_service' then raise exception 'ROOM_OUT_OF_SERVICE'; end if;
    if s.status = 'in_house' and r.hk_status not in ('clean', 'inspected') then raise exception 'ROOM_NOT_READY'; end if;
  end if;
  if not _hotel_room_free(r.id, v_arrival, p_departure, s.id) then raise exception 'ROOM_TAKEN'; end if;
  -- Cambio de habitación con el huésped adentro: la que deja queda para limpiar
  if r.id <> s.room_id and s.status = 'in_house' then
    update hotel_rooms set hk_status = 'dirty', hk_at = now(), hk_by = auth.uid() where id = s.room_id;
  end if;
  update hotel_stays set room_id = r.id, arrival = v_arrival, departure = p_departure,
         adults = coalesce(p_adults, adults), children = coalesce(p_children, children),
         notes = nullif(left(trim(coalesce(p_notes, '')), 500), '')
   where id = s.id;
  update orders set notes = 'Hab. ' || r.number where id = s.order_id and status = 'draft';
end $$;

-- FUNCTION: hotel_today(uuid)
CREATE FUNCTION public.hotel_today(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_today date;
begin
  b := _hotel_branch(p_branch);
  if not _hotel_see(b.id) then raise exception 'PERM_DENIED'; end if;
  v_today := branch_today(b.id);
  return coalesce((select jsonb_agg(jsonb_build_object(
           'id', s.id, 'room', r.number, 'room_id', r.id, 'hk_status', r.hk_status, 'status', s.status,
           'arrival', s.arrival, 'departure', s.departure, 'guest', c.name, 'phone', c.phone,
           'adults', s.adults, 'children', s.children, 'deposit', hotel_deposit_total(s.id),
           'balance', case when s.status = 'checked_out' then hotel_folio_balance(s.id) end)
         order by s.status, r.number)
    from hotel_stays s join hotel_rooms r on r.id = s.room_id join customers c on c.id = s.customer_id
   where s.branch_id = b.id
     and ((s.status = 'reserved' and s.arrival <= v_today)
          or s.status = 'in_house'
          or (s.status = 'checked_out' and s.checked_out_at > now() - interval '3 days' and hotel_folio_balance(s.id) > 0))), '[]'::jsonb);
end $$;

-- FUNCTION: hotel_uncharge_order(uuid, uuid)
CREATE FUNCTION public.hotel_uncharge_order(p_stay uuid, p_order uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare s hotel_stays%rowtype;
begin
  s := _hotel_stay(p_stay, 'hotel.charge_remove');
  if s.status <> 'in_house' then raise exception 'STAY_NOT_IN_HOUSE'; end if;
  delete from hotel_stay_orders where stay_id = s.id and order_id = p_order;
  if not found then raise exception 'CHARGE_NOT_FOUND'; end if;
end $$;

-- FUNCTION: mb_agreement_remove(uuid)
CREATE FUNCTION public.mb_agreement_remove(p_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare a mb_agreements%rowtype;
begin
  select * into a from mb_agreements where id = p_id and deleted_at is null for update;
  if not found then raise exception 'MB_AGREEMENT'; end if;
  perform _mb_need(a.branch_id, 'members.agreements');
  update mb_agreements set deleted_at = now() where id = a.id;   -- las membresías vendidas conservan su precio
end $$;

-- FUNCTION: mb_agreement_save(uuid, uuid, text, numeric)
CREATE FUNCTION public.mb_agreement_save(p_id uuid, p_branch uuid, p_name text, p_discount numeric) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_id uuid := p_id; v_name text := nullif(trim(coalesce(p_name, '')), '');
begin
  b := _mb_need(p_branch, 'members.agreements');
  if v_name is null then raise exception 'MB_AGREEMENT_NAME'; end if;
  if p_discount is null or p_discount <= 0 or p_discount > 90 then raise exception 'MB_AGREEMENT_DISCOUNT'; end if;
  if exists (select 1 from mb_agreements where branch_id = b.id and deleted_at is null and lower(trim(name)) = lower(v_name) and id is distinct from p_id) then
    raise exception 'MB_AGREEMENT_EXISTS';
  end if;
  if v_id is null then
    insert into mb_agreements (branch_id, name, discount_pct) values (b.id, left(v_name, 80), round(p_discount, 2)) returning id into v_id;
  else
    update mb_agreements set name = left(v_name, 80), discount_pct = round(p_discount, 2) where id = v_id and branch_id = b.id and deleted_at is null;
    if not found then raise exception 'MB_AGREEMENT'; end if;
  end if;
  return v_id;
end $$;

-- FUNCTION: mb_alert_done(uuid, text)
CREATE FUNCTION public.mb_alert_done(p_membership uuid, p_kind text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m mb_memberships%rowtype;
begin
  select * into m from mb_memberships where id = p_membership;
  if not found then raise exception 'MB_NOT_FOUND'; end if;
  perform _mb_need(m.branch_id, 'members.alerts');
  if p_kind not in ('expiring', 'expired', 'inactive', 'booked', 'trial', 'birthday', 'milestone', 'dropping') then raise exception 'err.invalidData'; end if;
  insert into mb_contacts (branch_id, membership_id, kind) values (m.branch_id, m.id, p_kind);
end $$;

-- FUNCTION: mb_alerts(uuid, integer, integer)
CREATE FUNCTION public.mb_alerts(p_branch uuid, p_expiring integer, p_inactive integer) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_today date; v_exp int := least(greatest(coalesce(p_expiring, 7), 1), 60);
        v_ina int := least(greatest(coalesce(p_inactive, 14), 3), 90);
begin
  b := _mb_need(p_branch, 'members.alerts');
  v_today := branch_today(b.id);
  return coalesce((select jsonb_agg(a order by a->>'sort', a->>'date', a->>'name') from (
    select jsonb_build_object('kind', 'expiring', 'sort', '1', 'membership_id', m.id, 'name', c.name, 'phone', c.phone, 'plan', pl.name,
                              'date', m.ends_on, 'sessions_left', m.sessions_left) a
      from mb_memberships m join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
     where m.branch_id = b.id and m.parent_id is null and mb_state(m, v_today) = 'active' and not pl.trial
       and (m.ends_on <= v_today + v_exp or (m.sessions_left is not null and m.sessions_left <= 2))
       and (pl.periods is null or m.periods_issued >= pl.periods)
       and not exists (select 1 from mb_memberships x where x.customer_id = m.customer_id and x.branch_id = b.id and x.id <> m.id
                          and x.status = 'active' and x.plan_id = m.plan_id and x.ends_on > m.ends_on)
       and not exists (select 1 from mb_contacts k where k.membership_id = m.id and k.kind = 'expiring' and k.created_at > now() - interval '7 days')
    union all
    select jsonb_build_object('kind', 'expired', 'sort', '2', 'membership_id', m.id, 'name', c.name, 'phone', c.phone, 'plan', pl.name,
                              'date', m.ends_on, 'sessions_left', m.sessions_left)
      from mb_memberships m join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
     where m.branch_id = b.id and m.parent_id is null and m.status = 'active' and not pl.trial and mb_state(m, v_today) in ('expired', 'no_sessions')
       and m.ends_on >= v_today - 30
       and not exists (select 1 from mb_memberships x where x.customer_id = m.customer_id and x.branch_id = b.id and x.id <> m.id
                          and mb_state(x, v_today) in ('active', 'frozen', 'pending'))
       and not exists (select 1 from mb_contacts k where k.membership_id = m.id and k.kind = 'expired' and k.created_at > now() - interval '7 days')
    union all
    select jsonb_build_object('kind', 'inactive', 'sort', '3', 'membership_id', s.id, 'name', s.name, 'phone', s.phone, 'plan', s.plan,
                              'date', s.last_visit, 'sessions_left', s.sessions_left)
      from (select m.id, c.name, c.phone, pl.name plan, m.sessions_left, m.starts_on,
                   greatest((select max(checked_in_on) from mb_checkins where membership_id = m.id),
                            (select max(session_date) from mb_attendance where membership_id = m.id and present),
                            (select max(session_on) from mb_training where membership_id = m.id)) last_visit
              from mb_memberships m join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
             where m.branch_id = b.id and mb_state(m, v_today) = 'active' and not pl.trial and m.starts_on <= v_today - v_ina
               and not exists (select 1 from mb_contacts k where k.membership_id = m.id and k.kind = 'inactive' and k.created_at > now() - interval '7 days')) s
     where s.last_visit is null or s.last_visit <= v_today - v_ina
    union all
    select jsonb_build_object('kind', 'booked', 'sort', '0', 'membership_id', m.id, 'name', c.name, 'phone', c.phone, 'plan', pl.name,
                              'date', w.session_date, 'group', g.name, 'start_time', to_char(g.start_time, 'HH24:MI'))
      from mb_waitlist w join mb_memberships m on m.id = w.membership_id join customers c on c.id = m.customer_id
      join mb_plans pl on pl.id = m.plan_id join mb_groups g on g.id = w.group_id
      join mb_bookings k on k.id = w.booking_id and k.status = 'booked'
     where w.branch_id = b.id and w.status = 'booked' and w.session_date >= v_today
       and not exists (select 1 from mb_contacts x where x.membership_id = m.id and x.kind = 'booked' and x.created_at >= w.updated_at)
    union all
    select jsonb_build_object('kind', 'trial', 'sort', '4', 'membership_id', m.id, 'name', c.name, 'phone', c.phone, 'plan', pl.name,
                              'date', m.ends_on)
      from mb_memberships m join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
     where m.branch_id = b.id and pl.trial and m.status = 'active'
       and (m.ends_on < v_today or m.sessions_left = 0) and m.ends_on >= v_today - 14
       and not exists (select 1 from mb_memberships x join mb_plans p2 on p2.id = x.plan_id
                        where x.customer_id = m.customer_id and x.company_id = m.company_id and not p2.trial)
       and not exists (select 1 from mb_contacts k where k.membership_id = m.id and k.kind = 'trial' and k.created_at > now() - interval '7 days')
    union all
    select jsonb_build_object('kind', 'birthday', 'sort', '5', 'membership_id', m.id, 'name', c.name, 'phone', c.phone, 'plan', pl.name,
                              'date', pe.birth_date)
      from mb_memberships m join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
      join mb_people pe on pe.customer_id = m.customer_id
     where m.branch_id = b.id and mb_state(m, v_today) in ('active', 'frozen')
       and to_char(pe.birth_date, 'MM-DD') = to_char(v_today, 'MM-DD')
       and not exists (select 1 from mb_contacts k where k.membership_id = m.id and k.kind = 'birthday' and k.created_at > now() - interval '7 days')
    union all
    select jsonb_build_object('kind', 'milestone', 'sort', '6', 'membership_id', v.id, 'name', v.name, 'phone', v.phone, 'plan', v.plan,
                              'date', v.last_visit, 'visits', v.visits)
      from (select m.id, c.name, c.phone, pl.name plan, max(ci.checked_in_on) last_visit,
                   (select count(*) from mb_checkins x where x.customer_id = m.customer_id and x.company_id = m.company_id) visits
              from mb_memberships m join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
              join mb_checkins ci on ci.membership_id = m.id
             where m.branch_id = b.id and mb_state(m, v_today) = 'active'
             group by m.id, c.name, c.phone, pl.name, m.customer_id, m.company_id) v
     where v.visits in (10, 25, 50, 100, 200, 300, 500) and v.last_visit >= v_today - 6
       and not exists (select 1 from mb_contacts k where k.membership_id = v.id and k.kind = 'milestone' and k.created_at > now() - interval '7 days')
    union all
    select jsonb_build_object('kind', 'dropping', 'sort', '3', 'membership_id', v.id, 'name', v.name, 'phone', v.phone, 'plan', v.plan,
                              'date', v.last_visit, 'visits', v.recent, 'before', v.before)
      from (select m.id, c.name, c.phone, pl.name plan,
                   (select max(checked_in_on) from mb_checkins where membership_id = m.id) last_visit,
                   (select count(*) from mb_checkins x where x.membership_id = m.id and x.checked_in_on > v_today - 30) recent,
                   (select count(*) from mb_checkins x where x.membership_id = m.id and x.checked_in_on between v_today - 59 and v_today - 30) before
              from mb_memberships m join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
             where m.branch_id = b.id and mb_state(m, v_today) = 'active' and not pl.trial
               and not exists (select 1 from mb_contacts k where k.membership_id = m.id and k.kind = 'dropping' and k.created_at > now() - interval '7 days')) v
     where v.before >= 4 and v.recent > 0 and v.recent * 2 < v.before
    limit 500) t), '[]'::jsonb);
end $$;

-- FUNCTION: mb_attendance_save(uuid, date, jsonb)
CREATE FUNCTION public.mb_attendance_save(p_group uuid, p_date date, p_marks jsonb) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare g mb_groups%rowtype; v_today date; x jsonb; v_m uuid; n int := 0;
begin
  select * into g from mb_groups where id = p_group and deleted_at is null;
  if not found then raise exception 'MB_GROUP_NOT_FOUND'; end if;
  perform _mb_need(g.branch_id, 'members.attendance');
  if not _mb_own_group(g) then raise exception 'MB_GROUP_NOT_YOURS'; end if;
  v_today := branch_today(g.branch_id);
  if p_date is null or p_date > v_today or p_date < v_today - 7 or not _mb_group_meets(g, p_date) then raise exception 'MB_NO_CLASS'; end if;
  if jsonb_typeof(p_marks) <> 'array' then raise exception 'err.invalidData'; end if;
  for x in select * from jsonb_array_elements(p_marks) loop
    v_m := (x->>'membership_id')::uuid;
    if not exists (select 1 from mb_memberships m
                    where m.id = v_m and m.branch_id = g.branch_id
                      and ((g.plan_id is not null and m.group_id = g.id)
                        or (g.plan_id is null and exists (select 1 from mb_bookings k where k.group_id = g.id and k.session_date = p_date
                                                            and k.membership_id = m.id and k.status = 'booked')))) then
      raise exception 'MB_NOT_IN_CLASS';
    end if;
    insert into mb_attendance (branch_id, group_id, session_date, membership_id, present, created_by)
    values (g.branch_id, g.id, p_date, v_m, coalesce((x->>'present')::boolean, false), auth.uid())
    on conflict (group_id, session_date, membership_id) do update set present = excluded.present, created_by = auth.uid(), updated_at = now();
    if g.plan_id is null and g.cancel_hours is not null then
      if coalesce((x->>'present')::boolean, false) then
        update mb_memberships set sessions_left = sessions_left + 1
         where id = v_m and exists (select 1 from mb_penalties p where p.membership_id = v_m and p.group_id = g.id and p.session_date = p_date
                                       and p.kind = 'no_show' and p.waived_at is null and p.session_taken);
        delete from mb_penalties where membership_id = v_m and group_id = g.id and session_date = p_date and kind = 'no_show' and waived_at is null;
      else
        perform _mb_penalize(g, v_m, p_date, 'no_show');
      end if;
    end if;
    n := n + 1;
  end loop;
  return n;
end $$;

-- FUNCTION: mb_book(uuid, date, uuid)
CREATE FUNCTION public.mb_book(p_group uuid, p_date date, p_membership uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare g mb_groups%rowtype; m mb_memberships%rowtype; v_today date; v_state text; v_id uuid;
begin
  select * into g from mb_groups where id = p_group and deleted_at is null for update;
  if not found then raise exception 'MB_GROUP_NOT_FOUND'; end if;
  perform _mb_need(g.branch_id, 'members.book');
  if g.plan_id is not null then raise exception 'MB_GROUP_COURSE'; end if;
  v_today := branch_today(g.branch_id);
  if p_date is null or p_date < v_today or p_date > v_today + 30 or not _mb_group_meets(g, p_date) then raise exception 'MB_NO_CLASS'; end if;
  select * into m from mb_memberships where id = p_membership and branch_id = g.branch_id;
  if not found then raise exception 'MB_NOT_FOUND'; end if;
  v_state := mb_state(m, p_date);
  if v_state <> 'active' then raise exception '%', _mb_state_error(v_state); end if;
  if _mb_penalized(m.id, v_today) then raise exception 'MB_PENALTY'; end if;
  if exists (select 1 from mb_bookings where group_id = g.id and session_date = p_date and membership_id = m.id and status = 'booked') then
    raise exception 'MB_ALREADY_BOOKED';
  end if;
  if (select count(*) from mb_bookings where group_id = g.id and session_date = p_date and status = 'booked') >= g.capacity then raise exception 'MB_FULL'; end if;
  insert into mb_bookings (branch_id, group_id, session_date, membership_id) values (g.branch_id, g.id, p_date, m.id) returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: mb_book_cancel(uuid)
CREATE FUNCTION public.mb_book_cancel(p_booking uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare k mb_bookings%rowtype; g mb_groups%rowtype; v_late boolean := false;
begin
  select * into k from mb_bookings where id = p_booking and status = 'booked' for update;
  if not found then raise exception 'MB_BOOKING_NOT_FOUND'; end if;
  perform _mb_need(k.branch_id, 'members.book');
  if k.session_date < branch_today(k.branch_id) then raise exception 'MB_NO_CLASS'; end if;
  select * into g from mb_groups where id = k.group_id;
  if g.cancel_hours is not null then
    v_late := now() > ((k.session_date + g.start_time) at time zone (select timezone from branches where id = k.branch_id))
                      - make_interval(hours => g.cancel_hours);
  end if;
  update mb_bookings set status = 'cancelled' where id = k.id;
  if v_late then perform _mb_penalize(g, k.membership_id, k.session_date, 'late_cancel'); end if;
  perform _mb_promote(k.group_id, k.session_date);
end $$;

-- FUNCTION: mb_branches()
CREATE FUNCTION public.mb_branches() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'company', c.legal_name, 'today', branch_today(b.id),
                                               'currency', c.base_currency,
                                               'kind', case when 'education' = any(c.business_categories) and not ('gym' = any(c.business_categories)) then 'education' else 'gym' end,
                                               'me', auth.uid(),
                                               'staff_only', _mb_staff_only(b.id),
                                               'perms', _mb_perms(b.id)) order by c.legal_name, b.code), '[]'::jsonb)
    from branches b join companies c on c.id = b.company_id
   where b.deleted_at is null and b.is_active and c.deleted_at is null
     and 'membership' = any(company_modules(b.company_id))
     and _mb_see(b.id);
$$;

-- FUNCTION: mb_cancel(uuid, text)
CREATE FUNCTION public.mb_cancel(p_membership uuid, p_reason text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m mb_memberships%rowtype; r record;
begin
  m := _mb_membership(p_membership, 'members.cancel');
  if m.status = 'cancelled' then raise exception 'MB_CANCELLED'; end if;
  update mb_memberships set status = 'cancelled', cancelled_at = now(), cancelled_by = auth.uid(),
         cancel_reason = nullif(left(trim(coalesce(p_reason, '')), 200), '')
   where (id = m.id or parent_id = m.id) and status = 'active';
  update mb_waitlist set status = 'left', updated_at = now()
   where membership_id in (select id from mb_memberships where id = m.id or parent_id = m.id) and status = 'waiting';
  for r in update mb_bookings set status = 'cancelled'
            where membership_id in (select id from mb_memberships where id = m.id or parent_id = m.id)
              and status = 'booked' and session_date >= branch_today(m.branch_id)
           returning group_id, session_date loop
    perform _mb_promote(r.group_id, r.session_date);
  end loop;
end $$;

-- FUNCTION: mb_card_issue(uuid, boolean)
CREATE FUNCTION public.mb_card_issue(p_membership uuid, p_new boolean) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m mb_memberships%rowtype; p mb_people%rowtype; v_code text;
begin
  m := _mb_membership(p_membership, 'members.card');
  select * into p from mb_people where customer_id = m.customer_id;
  v_code := p.card_code;
  if v_code is null or coalesce(p_new, false) then
    loop
      v_code := 'VX' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 10));
      exit when not exists (select 1 from mb_people where card_code = v_code);
    end loop;
    insert into mb_people (customer_id, branch_id, card_code, card_issued_at) values (m.customer_id, m.branch_id, v_code, now())
    on conflict (customer_id) do update set card_code = excluded.card_code, card_issued_at = now(), updated_at = now();
  end if;
  return (select jsonb_build_object('code', v_code, 'name', c.name, 'doc', c.tax_id, 'company', co.legal_name,
                                    'plan', (select name from mb_plans where id = m.plan_id), 'ends_on', m.ends_on)
            from customers c join companies co on co.id = c.company_id where c.id = m.customer_id);
end $$;

-- FUNCTION: mb_certificate(uuid)
CREATE FUNCTION public.mb_certificate(p_membership uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m mb_memberships%rowtype;
begin
  select * into m from mb_memberships where id = p_membership;
  if not found or m.certificate_no is null then raise exception 'MB_NOT_CERTIFIED'; end if;
  if not _mb_see(m.branch_id) then raise exception 'PERM_DENIED'; end if;
  return jsonb_build_object(
    'certificate_no', m.certificate_no, 'final_score', m.final_score, 'certified_at', m.certified_at,
    'student', (select name from customers where id = m.customer_id),
    'course', (select name from mb_plans where id = m.plan_id),
    'group', (select name from mb_groups where id = m.group_id),
    'teacher', (select p.full_name from mb_groups g join profiles p on p.id = g.staff_id where g.id = m.group_id),
    'starts_on', m.starts_on, 'ends_on', m.ends_on,
    'company', (select legal_name from companies where id = m.company_id),
    'attendance', (select jsonb_build_object('present', count(*) filter (where present), 'total', count(*))
                     from mb_attendance where membership_id = m.id));
end $$;

-- FUNCTION: mb_certify(uuid, numeric)
CREATE FUNCTION public.mb_certify(p_membership uuid, p_final numeric) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m mb_memberships%rowtype; v_no int;
begin
  m := _mb_membership(p_membership, 'members.certificate');
  if m.group_id is null then raise exception 'MB_NO_GROUP'; end if;
  if m.status <> 'active' then raise exception 'MB_CANCELLED'; end if;
  if m.certificate_no is not null then raise exception 'MB_CERTIFIED'; end if;
  if p_final is null or p_final < 0 or p_final > 1000 then raise exception 'MB_GRADE_SCORE'; end if;
  perform pg_advisory_xact_lock(hashtext('mb_cert:' || m.company_id::text));
  v_no := coalesce((select max(certificate_no) from mb_memberships where company_id = m.company_id), 0) + 1;
  update mb_memberships set certificate_no = v_no, final_score = round(p_final, 2), certified_at = now(), certified_by = auth.uid()
   where id = m.id;
  return mb_certificate(m.id);
end $$;

-- FUNCTION: mb_change_plan(uuid, uuid)
CREATE FUNCTION public.mb_change_plan(p_membership uuid, p_plan uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m mb_memberships%rowtype; old_pl mb_plans%rowtype; pl mb_plans%rowtype; v_today date; v_days int; v_credit numeric; v_charge numeric;
        v_diff numeric; v_add int := 0; v_order uuid; x mb_memberships%rowtype; v_price numeric;
begin
  m := _mb_membership(p_membership, 'members.change_plan');
  v_today := branch_today(m.branch_id);
  select * into old_pl from mb_plans where id = m.plan_id;
  select * into pl from mb_plans where id = p_plan and branch_id = m.branch_id and deleted_at is null;
  if not found then raise exception 'MB_PLAN_NOT_FOUND'; end if;
  if pl.id = old_pl.id then raise exception 'MB_CHANGE_PLAN'; end if;
  if m.parent_id is not null or m.group_id is not null
     or old_pl.kind <> 'period' or pl.kind <> 'period'
     or old_pl.trial or pl.trial or old_pl.periods is not null or pl.periods is not null or pl.requires_group
     or old_pl.seats > 1 or pl.seats > 1 then
    raise exception 'MB_CHANGE_PLAN';
  end if;
  if mb_state(m, v_today) not in ('active', 'pending') then raise exception '%', _mb_state_error(mb_state(m, v_today)); end if;
  if mb_debt(m.id) > 0.004 then raise exception 'MB_DEBT'; end if;
  v_price := round(pl.price * (1 - coalesce((select discount_pct from mb_agreements where id = m.agreement_id), 0) / 100), 2);
  v_days := m.ends_on - greatest(v_today, m.starts_on) + 1;
  v_credit := round(m.price * v_days / old_pl.period_days, 2);
  v_charge := round(v_price * v_days / pl.period_days, 2);
  v_diff := v_charge - v_credit;
  update mb_memberships set plan_id = pl.id, price = v_price where id = m.id returning * into m;
  if v_diff > 0.004 then
    x := m; x.price := v_diff;
    v_order := _mb_issue(x, greatest(v_today, m.starts_on), m.ends_on, 0, left('Cambio de plan · ' || pl.name, 60));
  elsif v_diff < -0.004 and v_price > 0 then
    v_add := floor(-v_diff / (v_price / pl.period_days));
    update mb_memberships set ends_on = ends_on + v_add where id = m.id;
  end if;
  insert into mb_plan_changes (branch_id, membership_id, from_plan, to_plan, days_left, credit, charge, days_added, order_id)
  values (m.branch_id, m.id, old_pl.id, pl.id, v_days, v_credit, v_charge, v_add, v_order);
  return jsonb_build_object('days_left', v_days, 'credit', v_credit, 'charge', v_charge, 'difference', greatest(v_diff, 0), 'days_added', v_add);
end $$;

-- FUNCTION: mb_checkin(uuid)
CREATE FUNCTION public.mb_checkin(p_membership uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m mb_memberships%rowtype; v_block text;
begin
  m := _mb_membership(p_membership, 'members.checkin');
  v_block := _mb_entry_block(m);
  if v_block is not null then raise exception '%', v_block; end if;
  if exists (select 1 from mb_checkins where membership_id = m.id and checked_in_on = branch_today(m.branch_id)) then raise exception 'MB_ALREADY_IN'; end if;
  return _mb_enter(m.id);
end $$;

-- FUNCTION: mb_commissions(uuid, date, date)
CREATE FUNCTION public.mb_commissions(p_branch uuid, p_from date, p_to date) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_mine boolean;
begin
  b := _mb_need(p_branch, 'members.commissions');
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'Rango de fechas inválido'; end if;
  v_mine := _mb_staff_only(b.id);
  return jsonb_build_object(
    'trainers', coalesce((select jsonb_agg(jsonb_build_object('trainer_id', x.trainer_id, 'name', p.full_name, 'sessions', x.n,
                                     'value', x.v, 'commission', x.c) order by p.full_name)
                            from (select trainer_id, count(*) n, sum(unit_price) v, sum(commission) c from mb_training
                                   where branch_id = b.id and session_on between p_from and p_to and (not v_mine or trainer_id = auth.uid())
                                   group by trainer_id) x
                            join profiles p on p.id = x.trainer_id), '[]'::jsonb),
    'sessions', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'date', t.session_on, 'client', c.name, 'plan', pl.name,
                                     'trainer', p.full_name, 'value', t.unit_price, 'commission', t.commission)
                                   order by t.session_on desc, t.created_at desc)
                            from (select * from mb_training where branch_id = b.id and session_on between p_from and p_to
                                     and (not v_mine or trainer_id = auth.uid()) order by session_on desc, created_at desc limit 500) t
                            join mb_memberships m on m.id = t.membership_id join customers c on c.id = m.customer_id
                            join mb_plans pl on pl.id = m.plan_id join profiles p on p.id = t.trainer_id), '[]'::jsonb),
    'classes', coalesce((select jsonb_agg(jsonb_build_object('staff_id', x.staff_id, 'name', p.full_name, 'classes', x.n, 'pay', x.pay) order by p.full_name)
                           from (select g.staff_id, count(*) n, sum(g.pay_per_class) pay
                                   from (select distinct a.group_id, a.session_date from mb_attendance a
                                          where a.branch_id = b.id and a.session_date between p_from and p_to) h
                                   join mb_groups g on g.id = h.group_id
                                  where g.staff_id is not null and g.pay_per_class > 0 and (not v_mine or g.staff_id = auth.uid())
                                  group by g.staff_id) x
                           join profiles p on p.id = x.staff_id), '[]'::jsonb));
end $$;

-- FUNCTION: mb_consent_get(uuid)
CREATE FUNCTION public.mb_consent_get(p_membership uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m mb_memberships%rowtype;
begin
  select * into m from mb_memberships where id = p_membership;
  if not found then raise exception 'MB_NOT_FOUND'; end if;
  perform _mb_need(m.branch_id, 'members.consent');
  return (select jsonb_build_object('id', k.id, 'signer', k.signer_name, 'text', k.consent_text, 'health', k.health, 'health_flag', k.health_flag,
                                    'health_note', k.health_note, 'signature', k.signature, 'signed_at', k.signed_at,
                                    'customer', c.name, 'doc', c.tax_id, 'company', co.legal_name)
            from mb_consents k join customers c on c.id = k.customer_id join companies co on co.id = k.company_id
           where k.customer_id = m.customer_id and k.company_id = m.company_id order by k.signed_at desc limit 1);
end $$;

-- FUNCTION: mb_consent_sign(uuid, text, jsonb, text, text, date)
CREATE FUNCTION public.mb_consent_sign(p_membership uuid, p_signer text, p_health jsonb, p_health_note text, p_signature text, p_birth date DEFAULT NULL::date) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $_$
declare m mb_memberships%rowtype; b branches%rowtype; v_text text; v_signer text := nullif(trim(coalesce(p_signer, '')), ''); v_id uuid;
        v_health jsonb;
begin
  m := _mb_membership(p_membership, 'members.consent');
  select * into b from branches where id = m.branch_id;
  select consent_text into v_text from mb_settings where branch_id = m.branch_id;
  if v_text is null then raise exception 'MB_CONSENT_TEXT'; end if;
  if v_signer is null or length(v_signer) < 3 then raise exception 'MB_SIGNER'; end if;
  if p_signature is null or p_signature !~ '^data:image/png;base64,[A-Za-z0-9+/=]+$' or length(p_signature) not between 100 and 300000 then
    raise exception 'MB_SIGNATURE';
  end if;
  select coalesce(jsonb_object_agg(k, coalesce((p_health->>k)::boolean, false)), '{}'::jsonb) into v_health
    from unnest(array['q1', 'q2', 'q3', 'q4', 'q5', 'q6', 'q7']) k;
  perform _mb_birth(b, m.customer_id, p_birth);
  insert into mb_consents (branch_id, customer_id, signer_name, consent_text, health, health_flag, health_note, signature)
  values (m.branch_id, m.customer_id, left(v_signer, 120), v_text, v_health,
          exists (select 1 from jsonb_each_text(v_health) e where e.value = 'true'),
          nullif(left(trim(coalesce(p_health_note, '')), 500), ''), p_signature)
  returning id into v_id;
  return v_id;
end $_$;

-- FUNCTION: mb_debt(uuid)
CREATE FUNCTION public.mb_debt(p_membership uuid) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(sum(_mb_due_balance(d.order_id)), 0) from mb_dues d join mb_memberships m on m.id = d.membership_id
   where d.membership_id = (select coalesce(x.parent_id, x.id) from mb_memberships x where x.id = p_membership)
     and d.period_from <= branch_today(m.branch_id);
$$;

-- FUNCTION: mb_debtors(uuid)
CREATE FUNCTION public.mb_debtors(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_today date;
begin
  b := _mb_branch(p_branch);
  if not (has_perm('members.dues', b.id) or has_perm('members.reports', b.id) or has_perm('members.renew', b.id)) then raise exception 'PERM_DENIED'; end if;
  v_today := branch_today(b.id);
  return coalesce((select jsonb_agg(jsonb_build_object('membership_id', m.id, 'name', c.name, 'phone', c.phone, 'plan', pl.name,
                                   'number', d.number, 'period_from', d.period_from, 'balance', _mb_due_balance(d.order_id),
                                   'days', v_today - d.period_from) order by d.period_from, c.name)
    from mb_dues d join mb_memberships m on m.id = d.membership_id join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
   where d.branch_id = b.id and d.period_from <= v_today and _mb_due_balance(d.order_id) > 0.004), '[]'::jsonb);
end $$;

-- FUNCTION: mb_family_add(uuid, text, text, text, date)
CREATE FUNCTION public.mb_family_add(p_membership uuid, p_name text, p_phone text, p_doc text, p_birth date DEFAULT NULL::date) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m mb_memberships%rowtype; pl mb_plans%rowtype; b branches%rowtype; v_cust uuid; v_id uuid;
begin
  m := _mb_membership(p_membership, 'members.family');
  select * into pl from mb_plans where id = m.plan_id;
  if pl.seats < 2 or m.parent_id is not null then raise exception 'MB_NOT_FAMILY'; end if;
  if m.status <> 'active' or mb_state(m, branch_today(m.branch_id)) in ('expired', 'cancelled') then raise exception '%', _mb_state_error(mb_state(m, branch_today(m.branch_id))); end if;
  if 1 + (select count(*) from mb_memberships where parent_id = m.id and status = 'active') >= pl.seats then raise exception 'MB_FAMILY_FULL'; end if;
  select * into b from branches where id = m.branch_id;
  v_cust := _mb_customer(b, null, p_name, p_phone, p_doc);
  if v_cust = m.customer_id or exists (select 1 from mb_memberships where parent_id = m.id and customer_id = v_cust and status = 'active') then
    raise exception 'MB_DUPLICATE';
  end if;
  perform _mb_birth(b, v_cust, p_birth);
  insert into mb_memberships (branch_id, customer_id, plan_id, parent_id, starts_on, ends_on, price, periods_issued, frozen_from, frozen_until, freeze_note)
  values (m.branch_id, v_cust, m.plan_id, m.id, m.starts_on, m.ends_on, 0, 0, m.frozen_from, m.frozen_until, m.freeze_note)
  returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: mb_family_remove(uuid)
CREATE FUNCTION public.mb_family_remove(p_membership uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m mb_memberships%rowtype;
begin
  m := _mb_membership(p_membership, 'members.family');
  if m.parent_id is null then raise exception 'MB_NOT_FAMILY'; end if;
  if m.status = 'cancelled' then raise exception 'MB_CANCELLED'; end if;
  update mb_memberships set status = 'cancelled', cancelled_at = now(), cancelled_by = auth.uid() where id = m.id;
  update mb_bookings set status = 'cancelled' where membership_id = m.id and status = 'booked' and session_date >= branch_today(m.branch_id);
  update mb_waitlist set status = 'left', updated_at = now() where membership_id = m.id and status = 'waiting';
end $$;

-- FUNCTION: mb_freeze(uuid, date, text)
CREATE FUNCTION public.mb_freeze(p_membership uuid, p_until date, p_note text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m mb_memberships%rowtype; v_today date; v_from date; r record;
begin
  m := _mb_membership(p_membership, 'members.freeze');
  if m.parent_id is not null then raise exception 'MB_FAMILY_MEMBER'; end if;
  v_today := branch_today(m.branch_id);
  if mb_state(m, v_today) not in ('active', 'pending') then raise exception '%', _mb_state_error(mb_state(m, v_today)); end if;
  if m.frozen_until is not null and m.frozen_until >= v_today then raise exception 'MB_FROZEN'; end if;
  v_from := greatest(v_today, m.starts_on);
  if p_until is null or p_until < v_from or p_until - v_from > 120 then raise exception 'MB_FREEZE_DATES'; end if;
  update mb_memberships set frozen_from = v_from, frozen_until = p_until, ends_on = ends_on + (p_until - v_from + 1),
         freeze_note = nullif(left(trim(coalesce(p_note, '')), 200), '')
   where id = m.id;
  perform _mb_family_sync(m.id);
  update mb_waitlist set status = 'expired', updated_at = now()
   where membership_id = m.id and status = 'waiting' and session_date between v_from and p_until;
  for r in update mb_bookings set status = 'cancelled' where membership_id = m.id and status = 'booked' and session_date between v_from and p_until
           returning group_id, session_date loop
    perform _mb_promote(r.group_id, r.session_date);
  end loop;
end $$;

-- FUNCTION: mb_grade_remove(uuid)
CREATE FUNCTION public.mb_grade_remove(p_grade uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_m uuid; m mb_memberships%rowtype; g mb_groups%rowtype;
begin
  select membership_id into v_m from mb_grades where id = p_grade;
  if v_m is null then raise exception 'MB_GRADE_NOT_FOUND'; end if;
  m := _mb_membership(v_m, 'members.grades');
  select * into g from mb_groups where id = m.group_id;
  if not _mb_own_group(g) then raise exception 'MB_GROUP_NOT_YOURS'; end if;
  if m.certificate_no is not null then raise exception 'MB_CERTIFIED'; end if;
  delete from mb_grades where id = p_grade;
end $$;

-- FUNCTION: mb_grade_save(uuid, text, numeric, numeric)
CREATE FUNCTION public.mb_grade_save(p_membership uuid, p_label text, p_score numeric, p_max numeric) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m mb_memberships%rowtype; g mb_groups%rowtype; v_id uuid;
begin
  m := _mb_membership(p_membership, 'members.grades');
  select * into g from mb_groups where id = m.group_id;
  if not found then raise exception 'MB_NO_GROUP'; end if;
  if not _mb_own_group(g) then raise exception 'MB_GROUP_NOT_YOURS'; end if;
  if m.certificate_no is not null then raise exception 'MB_CERTIFIED'; end if;
  if coalesce(trim(p_label), '') = '' then raise exception 'MB_GRADE_LABEL'; end if;
  if p_max is null or p_max <= 0 or p_max > 1000 or p_score is null or p_score < 0 or p_score > p_max then raise exception 'MB_GRADE_SCORE'; end if;
  insert into mb_grades (branch_id, membership_id, label, score, max_score) values (m.branch_id, m.id, left(trim(p_label), 60), p_score, p_max)
  returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: mb_group_remove(uuid)
CREATE FUNCTION public.mb_group_remove(p_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare g mb_groups%rowtype;
begin
  select * into g from mb_groups where id = p_id and deleted_at is null for update;
  if not found then raise exception 'MB_GROUP_NOT_FOUND'; end if;
  perform _mb_need(g.branch_id, 'members.groups');
  if _mb_group_enrolled(g.id, branch_today(g.branch_id)) > 0 then raise exception 'MB_GROUP_IN_USE'; end if;
  update mb_bookings set status = 'cancelled' where group_id = g.id and status = 'booked' and session_date >= branch_today(g.branch_id);
  update mb_waitlist set status = 'expired', updated_at = now() where group_id = g.id and status = 'waiting';
  update mb_groups set deleted_at = now() where id = g.id;
end $$;

-- FUNCTION: mb_group_save(uuid, uuid, text, uuid, uuid, integer, smallint[], time without time zone, time without time zone, date, date, integer, integer, numeric)
CREATE FUNCTION public.mb_group_save(p_id uuid, p_branch uuid, p_name text, p_plan uuid, p_staff uuid, p_capacity integer, p_weekdays smallint[], p_start time without time zone, p_end time without time zone, p_starts_on date, p_ends_on date, p_cancel_hours integer DEFAULT NULL::integer, p_penalty_days integer DEFAULT 0, p_pay_per_class numeric DEFAULT 0) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_id uuid := p_id; v_name text := nullif(trim(coalesce(p_name, '')), ''); v_wd smallint[];
begin
  b := _mb_need(p_branch, 'members.groups');
  if v_name is null then raise exception 'MB_GROUP_NAME'; end if;
  if p_plan is not null and not exists (select 1 from mb_plans where id = p_plan and branch_id = b.id and deleted_at is null) then raise exception 'MB_PLAN_NOT_FOUND'; end if;
  if p_staff is not null and not exists (select 1 from memberships m where m.user_id = p_staff and m.is_active and m.deleted_at is null
                                            and m.org_id = b.org_id and (m.branch_id = b.id or m.branch_id is null)) then
    raise exception 'MB_STAFF';
  end if;
  if p_capacity is null or p_capacity < 1 or p_capacity > 500 then raise exception 'MB_GROUP_CAPACITY'; end if;
  v_wd := array(select distinct d from unnest(coalesce(p_weekdays, '{}')) d order by d);
  if coalesce(array_length(v_wd, 1), 0) = 0 or not (v_wd <@ array[1,2,3,4,5,6,7]::smallint[]) then raise exception 'MB_GROUP_DAYS'; end if;
  if p_start is null or p_end is null or p_end <= p_start then raise exception 'MB_GROUP_TIME'; end if;
  if p_starts_on is null or (p_ends_on is not null and p_ends_on < p_starts_on) then raise exception 'MB_GROUP_DATES'; end if;
  if (p_cancel_hours is not null and (p_plan is not null or p_cancel_hours < 1 or p_cancel_hours > 72))
     or coalesce(p_penalty_days, 0) < 0 or coalesce(p_penalty_days, 0) > 30 or (coalesce(p_penalty_days, 0) > 0 and p_cancel_hours is null) then
    raise exception 'MB_GROUP_PENALTY';
  end if;
  if coalesce(p_pay_per_class, 0) < 0 then raise exception 'Precio inválido'; end if;
  if exists (select 1 from mb_groups where branch_id = b.id and deleted_at is null and lower(trim(name)) = lower(v_name) and id is distinct from p_id) then
    raise exception 'MB_GROUP_EXISTS';
  end if;
  if v_id is null then
    insert into mb_groups (branch_id, name, plan_id, staff_id, capacity, weekdays, start_time, end_time, starts_on, ends_on,
                           cancel_hours, penalty_days, pay_per_class)
    values (b.id, left(v_name, 60), p_plan, p_staff, p_capacity, v_wd, p_start, p_end, p_starts_on, p_ends_on,
            p_cancel_hours, coalesce(p_penalty_days, 0), round(coalesce(p_pay_per_class, 0), 2))
    returning id into v_id;
  else
    if p_capacity < _mb_group_enrolled(v_id, branch_today(b.id)) then raise exception 'MB_GROUP_CAPACITY'; end if;
    update mb_groups set name = left(v_name, 60), plan_id = p_plan, staff_id = p_staff, capacity = p_capacity, weekdays = v_wd,
           start_time = p_start, end_time = p_end, starts_on = p_starts_on, ends_on = p_ends_on,
           cancel_hours = p_cancel_hours, penalty_days = coalesce(p_penalty_days, 0), pay_per_class = round(coalesce(p_pay_per_class, 0), 2)
     where id = v_id and branch_id = b.id and deleted_at is null;
    if not found then raise exception 'MB_GROUP_NOT_FOUND'; end if;
    perform _mb_promote(v_id, w.session_date)
       from (select distinct session_date from mb_waitlist where group_id = v_id and status = 'waiting' and session_date >= branch_today(b.id)) w;
  end if;
  return v_id;
end $$;

-- FUNCTION: mb_issue_dues(uuid, date)
CREATE FUNCTION public.mb_issue_dues(p_branch uuid, p_until date) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_today date; r record; n int := 0;
begin
  b := _mb_need(p_branch, 'members.dues');
  v_today := branch_today(b.id);
  if p_until is null or p_until < v_today or p_until > v_today + 31 then raise exception 'MB_DUES_DATE'; end if;
  for r in select m.id from mb_memberships m join mb_plans pl on pl.id = m.plan_id
            where m.branch_id = b.id and m.status = 'active' and pl.kind = 'period' and not pl.trial and m.parent_id is null
              and m.ends_on < p_until and m.ends_on >= v_today - 31
              and (pl.periods is null or m.periods_issued < pl.periods)
            order by m.ends_on loop
    loop
      perform _mb_next_period(r.id);
      n := n + 1;
      exit when (select m.ends_on >= p_until or (pl.periods is not null and m.periods_issued >= pl.periods)
                   from mb_memberships m join mb_plans pl on pl.id = m.plan_id where m.id = r.id);
    end loop;
  end loop;
  return n;
end $$;

-- FUNCTION: mb_kiosk(uuid, text)
CREATE FUNCTION public.mb_kiosk(p_branch uuid, p_doc text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_doc text := _mb_doc(p_doc); v_cust uuid; m mb_memberships%rowtype; v_block text; v_first text; r jsonb;
begin
  b := _mb_need(p_branch, 'members.kiosk');
  if v_doc is null or length(v_doc) not between 4 and 20 then return jsonb_build_object('ok', false, 'reason', 'MB_DOC'); end if;
  select customer_id into v_cust from mb_people where card_code = v_doc and company_id = b.company_id;
  if v_cust is null then
    select id into v_cust from customers where company_id = b.company_id and deleted_at is null and not is_walk_in and _mb_doc(tax_id) = v_doc
     order by created_at limit 1;
  end if;
  if v_cust is null then return jsonb_build_object('ok', false, 'reason', 'MB_KIOSK_UNKNOWN'); end if;
  select * into m from mb_memberships x where x.customer_id = v_cust and x.branch_id = b.id and _mb_entry_block(x) is null
   order by (select p.personal from mb_plans p where p.id = x.plan_id), x.ends_on desc limit 1 for update;
  if not found then
    select * into m from mb_memberships x where x.customer_id = v_cust and x.branch_id = b.id order by x.status = 'active' desc, x.ends_on desc limit 1;
    if not found then return jsonb_build_object('ok', false, 'reason', 'MB_KIOSK_NO_PLAN'); end if;
    v_block := _mb_entry_block(m);
    return jsonb_build_object('ok', false, 'reason', case when v_block in ('MB_CANCELLED', 'MB_NOT_STARTED') then 'MB_KIOSK_NO_PLAN' else v_block end);
  end if;
  v_first := split_part(trim((select name from customers where id = v_cust)), ' ', 1);
  if exists (select 1 from mb_checkins where membership_id = m.id and checked_in_on = branch_today(b.id)) then
    return jsonb_build_object('ok', true, 'again', true, 'first_name', v_first, 'plan', (select name from mb_plans where id = m.plan_id),
                              'ends_on', m.ends_on, 'sessions_left', m.sessions_left);
  end if;
  r := _mb_enter(m.id);
  return jsonb_build_object('ok', true, 'again', false, 'first_name', v_first, 'plan', r->>'plan', 'ends_on', r->'ends_on', 'sessions_left', r->'sessions_left');
end $$;

-- FUNCTION: mb_member_detail(uuid)
CREATE FUNCTION public.mb_member_detail(p_membership uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m mb_memberships%rowtype; v_today date;
begin
  select * into m from mb_memberships where id = p_membership;
  if not found then raise exception 'MB_NOT_FOUND'; end if;
  perform _mb_branch(m.branch_id);
  if not _mb_see(m.branch_id) then raise exception 'PERM_DENIED'; end if;
  v_today := branch_today(m.branch_id);
  return jsonb_build_object(
    'membership', to_jsonb(m) - 'org_id' - 'company_id',
    'state', mb_state(m, v_today),
    'debt', mb_debt(m.id),
    'customer', (select jsonb_build_object('id', c.id, 'name', c.name, 'phone', c.phone, 'doc', c.tax_id) from customers c where c.id = m.customer_id),
    'plan', (select jsonb_build_object('id', p.id, 'name', p.name, 'kind', p.kind, 'period_days', p.period_days, 'sessions', p.sessions,
                                       'periods', p.periods, 'price', p.price, 'trial', p.trial, 'personal', p.personal)
               from mb_plans p where p.id = m.plan_id),
    'trainer', (select jsonb_build_object('id', pr.id, 'name', pr.full_name, 'mine', _mb_own_client(m)) from profiles pr where pr.id = m.trainer_id),
    'seats', (select seats from mb_plans where id = m.plan_id),
    'titular', (select jsonb_build_object('id', t.id, 'name', cc.name) from mb_memberships t join customers cc on cc.id = t.customer_id where t.id = m.parent_id),
    'family', coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'name', cc.name, 'doc', cc.tax_id) order by cc.name)
                          from mb_memberships f join customers cc on cc.id = f.customer_id where f.parent_id = m.id and f.status = 'active'), '[]'::jsonb),
    'agreement', (select jsonb_build_object('name', a.name, 'discount_pct', a.discount_pct) from mb_agreements a where a.id = m.agreement_id),
    'penalties', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'kind', p.kind, 'date', p.session_date, 'group', g.name,
                                     'block_until', p.block_until, 'session_taken', p.session_taken, 'waived', p.waived_at is not null,
                                     'active', p.waived_at is null and p.block_until >= v_today)
                                   order by p.session_date desc)
                            from mb_penalties p join mb_groups g on g.id = p.group_id
                           where p.membership_id = m.id and p.session_date >= v_today - 90), '[]'::jsonb),
    'consent', (select jsonb_build_object('signed_at', k.signed_at, 'signer', k.signer_name,
                                          'health_flag', case when has_perm('members.consent', m.branch_id) then k.health_flag end)
                  from mb_consents k where k.customer_id = m.customer_id and k.company_id = m.company_id order by k.signed_at desc limit 1),
    'consent_required', coalesce((select consent_required from mb_settings where branch_id = m.branch_id), false),
    'birth_date', (select birth_date from mb_people where customer_id = m.customer_id),
    'card', case when has_perm('members.card', m.branch_id) then (select card_code from mb_people where customer_id = m.customer_id) end,
    'plan_changes', coalesce((select jsonb_agg(jsonb_build_object('at', pc.created_at, 'from', p1.name, 'to', p2.name, 'charge', pc.charge - pc.credit,
                                       'days_added', pc.days_added) order by pc.created_at desc)
                                from mb_plan_changes pc join mb_plans p1 on p1.id = pc.from_plan join mb_plans p2 on p2.id = pc.to_plan
                               where pc.membership_id = m.id), '[]'::jsonb),
    'training', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'date', t.session_on, 'trainer', pr.full_name, 'note', t.note,
                                     'today', t.session_on = v_today) order by t.session_on desc, t.created_at desc)
                            from (select * from mb_training where membership_id = m.id order by session_on desc, created_at desc limit 30) t
                            join profiles pr on pr.id = t.trainer_id), '[]'::jsonb),
    'waitlist', coalesce((select jsonb_agg(jsonb_build_object('id', w.id, 'date', w.session_date, 'group', g.name, 'start_time', to_char(g.start_time, 'HH24:MI'),
                                     'position', (select count(*) from mb_waitlist x where x.group_id = w.group_id and x.session_date = w.session_date
                                                     and x.status = 'waiting' and x.created_at <= w.created_at))
                                   order by w.session_date, g.start_time)
                            from mb_waitlist w join mb_groups g on g.id = w.group_id
                           where w.membership_id = m.id and w.status = 'waiting' and w.session_date >= v_today), '[]'::jsonb),
    'progress', case when has_perm('members.progress', m.branch_id) then
                  coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'date', p.measured_on, 'weight_kg', p.weight_kg, 'body_fat_pct', p.body_fat_pct,
                                    'muscle_kg', p.muscle_kg, 'waist_cm', p.waist_cm, 'goal', p.goal, 'note', p.note) order by p.measured_on desc)
                              from (select * from mb_progress where customer_id = m.customer_id and company_id = m.company_id
                                     order by measured_on desc limit 50) p), '[]'::jsonb) end,
    'group', (select jsonb_build_object('id', g.id, 'name', g.name, 'staff', (select full_name from profiles where id = g.staff_id),
                                        'mine', _mb_own_group(g)) from mb_groups g where g.id = m.group_id),
    'dues', coalesce((select jsonb_agg(jsonb_build_object('id', d.id, 'number', d.number, 'period_from', d.period_from, 'period_to', d.period_to,
                                 'total', o.total_amount, 'balance', _mb_due_balance(o.id), 'status', o.status, 'receipt_no', o.receipt_no,
                                 'order_id', o.id) order by d.number desc)
                        from mb_dues d join orders o on o.id = d.order_id where d.membership_id = m.id), '[]'::jsonb),
    'checkins', coalesce((select jsonb_agg(ci.checked_in_on order by ci.checked_in_on desc)
                            from (select checked_in_on from mb_checkins where membership_id = m.id order by checked_in_on desc limit 30) ci), '[]'::jsonb),
    'bookings', coalesce((select jsonb_agg(jsonb_build_object('id', k.id, 'date', k.session_date, 'group', g.name,
                                     'start_time', to_char(g.start_time, 'HH24:MI')) order by k.session_date, g.start_time)
                            from mb_bookings k join mb_groups g on g.id = k.group_id
                           where k.membership_id = m.id and k.status = 'booked' and k.session_date >= v_today), '[]'::jsonb),
    'grades', coalesce((select jsonb_agg(jsonb_build_object('id', gr.id, 'label', gr.label, 'score', gr.score, 'max_score', gr.max_score,
                                   'at', gr.created_at) order by gr.created_at)
                          from mb_grades gr where gr.membership_id = m.id), '[]'::jsonb),
    'attendance', (select jsonb_build_object('present', count(*) filter (where present), 'total', count(*)) from mb_attendance where membership_id = m.id),
    'perms', _mb_perms(m.branch_id));
end $$;

-- FUNCTION: mb_members(uuid, text, text)
CREATE FUNCTION public.mb_members(p_branch uuid, p_q text, p_state text) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_today date; v_q text := nullif(trim(coalesce(p_q, '')), '');
begin
  b := _mb_branch(p_branch);
  if not _mb_see(b.id) then raise exception 'PERM_DENIED'; end if;
  v_today := branch_today(b.id);
  return coalesce((select jsonb_agg(x order by x->>'sort', x->>'name') from (
    select jsonb_build_object('id', m.id, 'name', c.name, 'phone', c.phone, 'doc', c.tax_id, 'plan', pl.name, 'plan_kind', pl.kind,
             'personal', pl.personal, 'trial', pl.trial, 'trainer', (select full_name from profiles where id = m.trainer_id),
             'titular', (select cc.name from mb_memberships t join customers cc on cc.id = t.customer_id where t.id = m.parent_id),
             'group', (select name from mb_groups where id = m.group_id), 'state', mb_state(m, v_today),
             'starts_on', m.starts_on, 'ends_on', m.ends_on, 'sessions_left', m.sessions_left, 'debt', mb_debt(m.id),
             'sort', case mb_state(m, v_today) when 'active' then '1' when 'frozen' then '2' when 'pending' then '3' else '9' end) x
      from mb_memberships m join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
     where m.branch_id = b.id
       and (v_q is null or c.name ilike '%' || v_q || '%' or c.phone ilike '%' || v_q || '%' or _mb_doc(c.tax_id) = _mb_doc(v_q))
       and (p_state is null or p_state = '' or mb_state(m, v_today) = p_state
            or (p_state = 'debt' and mb_debt(m.id) > 0.004))
       and (m.status = 'active' or m.cancelled_at > now() - interval '90 days' or v_q is not null)
     limit 300) s), '[]'::jsonb);
end $$;

-- FUNCTION: mb_penalty_waive(uuid, text)
CREATE FUNCTION public.mb_penalty_waive(p_penalty uuid, p_note text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare p mb_penalties%rowtype;
begin
  select * into p from mb_penalties where id = p_penalty and waived_at is null for update;
  if not found then raise exception 'MB_PENALTY_NOT_FOUND'; end if;
  perform _mb_need(p.branch_id, 'members.penalty_waive');
  update mb_penalties set waived_at = now(), waived_by = auth.uid(), waive_note = nullif(left(trim(coalesce(p_note, '')), 200), '') where id = p.id;
  if p.session_taken then update mb_memberships set sessions_left = sessions_left + 1 where id = p.membership_id; end if;
end $$;

-- FUNCTION: mb_plan_remove(uuid)
CREATE FUNCTION public.mb_plan_remove(p_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare pl mb_plans%rowtype;
begin
  select * into pl from mb_plans where id = p_id and deleted_at is null for update;
  if not found then raise exception 'MB_PLAN_NOT_FOUND'; end if;
  perform _mb_need(pl.branch_id, 'members.plans');
  if exists (select 1 from mb_memberships where plan_id = pl.id and status = 'active' and ends_on >= branch_today(pl.branch_id)) then
    raise exception 'MB_PLAN_IN_USE';
  end if;
  if exists (select 1 from mb_groups where plan_id = pl.id and deleted_at is null) then raise exception 'MB_PLAN_HAS_GROUPS'; end if;
  update mb_plans set deleted_at = now() where id = pl.id;
end $$;

-- FUNCTION: mb_plan_save(uuid, uuid, text, text, integer, integer, numeric, numeric, integer, boolean, boolean, boolean, numeric, integer)
CREATE FUNCTION public.mb_plan_save(p_id uuid, p_branch uuid, p_name text, p_kind text, p_period_days integer, p_sessions integer, p_price numeric, p_enrollment_fee numeric, p_periods integer, p_requires_group boolean, p_trial boolean DEFAULT false, p_personal boolean DEFAULT false, p_commission_pct numeric DEFAULT 0, p_seats integer DEFAULT 1) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_id uuid := p_id; v_name text := nullif(trim(coalesce(p_name, '')), '');
begin
  b := _mb_need(p_branch, 'members.plans');
  if v_name is null then raise exception 'MB_PLAN_NAME'; end if;
  if p_kind not in ('period', 'sessions') then raise exception 'MB_PLAN_KIND'; end if;
  if p_period_days is null or p_period_days < 1 or p_period_days > 366 then raise exception 'MB_PLAN_DAYS'; end if;
  if p_kind = 'sessions' and (p_sessions is null or p_sessions < 1 or p_sessions > 500) then raise exception 'MB_PLAN_SESSIONS'; end if;
  if p_periods is not null and (p_kind <> 'period' or p_periods < 1 or p_periods > 60) then raise exception 'MB_PLAN_PERIODS'; end if;
  if p_price is null or p_price < 0 or coalesce(p_enrollment_fee, 0) < 0 then raise exception 'Precio inválido'; end if;
  if coalesce(p_personal, false) and p_kind <> 'sessions' then raise exception 'MB_PLAN_PERSONAL'; end if;
  if (coalesce(p_trial, false) and coalesce(p_personal, false))
     or (coalesce(p_requires_group, false) and (coalesce(p_trial, false) or coalesce(p_personal, false))) then
    raise exception 'MB_PLAN_FLAGS';
  end if;
  if coalesce(p_seats, 1) < 1 or coalesce(p_seats, 1) > 10
     or (coalesce(p_seats, 1) > 1 and (p_kind <> 'period' or coalesce(p_trial, false) or coalesce(p_personal, false) or coalesce(p_requires_group, false))) then
    raise exception 'MB_PLAN_SEATS';
  end if;
  if coalesce(p_commission_pct, 0) < 0 or coalesce(p_commission_pct, 0) > 100 or (coalesce(p_commission_pct, 0) > 0 and not coalesce(p_personal, false)) then
    raise exception 'MB_PLAN_COMMISSION';
  end if;
  if exists (select 1 from mb_plans where branch_id = b.id and deleted_at is null and lower(trim(name)) = lower(v_name) and id is distinct from p_id) then
    raise exception 'MB_PLAN_EXISTS';
  end if;
  if v_id is null then
    insert into mb_plans (branch_id, name, kind, period_days, sessions, price, enrollment_fee, periods, requires_group, trial, personal, commission_pct, seats)
    values (b.id, left(v_name, 60), p_kind, p_period_days, case when p_kind = 'sessions' then p_sessions end, round(p_price, 2),
            round(coalesce(p_enrollment_fee, 0), 2), p_periods, coalesce(p_requires_group, false), coalesce(p_trial, false),
            coalesce(p_personal, false), round(coalesce(p_commission_pct, 0), 2), coalesce(p_seats, 1))
    returning id into v_id;
  else
    if exists (select 1 from mb_memberships where plan_id = v_id)
       and exists (select 1 from mb_plans where id = v_id and (kind <> p_kind or trial <> coalesce(p_trial, false) or personal <> coalesce(p_personal, false)
                                                         or (seats > 1) <> (coalesce(p_seats, 1) > 1))) then
      raise exception 'MB_PLAN_IN_USE';
    end if;
    update mb_plans set name = left(v_name, 60), kind = p_kind, period_days = p_period_days,
           sessions = case when p_kind = 'sessions' then p_sessions end, price = round(p_price, 2),
           enrollment_fee = round(coalesce(p_enrollment_fee, 0), 2), periods = p_periods, requires_group = coalesce(p_requires_group, false),
           trial = coalesce(p_trial, false), personal = coalesce(p_personal, false), commission_pct = round(coalesce(p_commission_pct, 0), 2),
           seats = coalesce(p_seats, 1)
     where id = v_id and branch_id = b.id and deleted_at is null;
    if not found then raise exception 'MB_PLAN_NOT_FOUND'; end if;
  end if;
  return v_id;
end $$;

-- FUNCTION: mb_progress_remove(uuid)
CREATE FUNCTION public.mb_progress_remove(p_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare p mb_progress%rowtype;
begin
  select * into p from mb_progress where id = p_id for update;
  if not found then raise exception 'MB_PROGRESS_NOT_FOUND'; end if;
  perform _mb_need(p.branch_id, 'members.progress');
  delete from mb_progress where id = p.id;
end $$;

-- FUNCTION: mb_progress_save(uuid, numeric, numeric, numeric, numeric, text, text)
CREATE FUNCTION public.mb_progress_save(p_membership uuid, p_weight numeric, p_body_fat numeric, p_muscle numeric, p_waist numeric, p_goal text, p_note text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m mb_memberships%rowtype; v_id uuid; v_goal text := nullif(left(trim(coalesce(p_goal, '')), 120), '');
        v_note text := nullif(left(trim(coalesce(p_note, '')), 300), '');
begin
  m := _mb_membership(p_membership, 'members.progress');
  if (p_weight is not null and (p_weight < 1 or p_weight > 500)) or (p_body_fat is not null and (p_body_fat < 1 or p_body_fat > 80))
     or (p_muscle is not null and (p_muscle < 1 or p_muscle > 300)) or (p_waist is not null and (p_waist < 20 or p_waist > 300)) then
    raise exception 'MB_PROGRESS_VALUE';
  end if;
  if coalesce(p_weight, p_body_fat, p_muscle, p_waist) is null and v_goal is null and v_note is null then raise exception 'MB_PROGRESS_EMPTY'; end if;
  insert into mb_progress (branch_id, customer_id, measured_on, weight_kg, body_fat_pct, muscle_kg, waist_cm, goal, note)
  values (m.branch_id, m.customer_id, branch_today(m.branch_id), round(p_weight, 1), round(p_body_fat, 1), round(p_muscle, 1), round(p_waist, 1), v_goal, v_note)
  on conflict (customer_id, branch_id, measured_on) do update
     set weight_kg = excluded.weight_kg, body_fat_pct = excluded.body_fat_pct, muscle_kg = excluded.muscle_kg, waist_cm = excluded.waist_cm,
         goal = excluded.goal, note = excluded.note, created_by = auth.uid(), updated_at = now()
  returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: mb_renew(uuid)
CREATE FUNCTION public.mb_renew(p_membership uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m mb_memberships%rowtype;
begin
  m := _mb_membership(p_membership, 'members.renew');
  return _mb_next_period(m.id);
end $$;

-- FUNCTION: mb_report(uuid, date, date)
CREATE FUNCTION public.mb_report(p_branch uuid, p_from date, p_to date) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_today date;
begin
  b := _mb_need(p_branch, 'members.reports');
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'Rango de fechas inválido'; end if;
  v_today := branch_today(b.id);
  return jsonb_build_object(
    'active', (select count(*) from mb_memberships m where m.branch_id = b.id and mb_state(m, v_today) = 'active'),
    'frozen', (select count(*) from mb_memberships m where m.branch_id = b.id and mb_state(m, v_today) = 'frozen'),
    'expired', (select count(*) from mb_memberships m where m.branch_id = b.id and mb_state(m, v_today) in ('expired', 'no_sessions')
                  and m.ends_on >= v_today - 60),
    'new', (select count(*) from mb_memberships m where m.branch_id = b.id and m.created_at::date between p_from and p_to),
    'cancelled', (select count(*) from mb_memberships m where m.branch_id = b.id and m.status = 'cancelled' and m.cancelled_at::date between p_from and p_to),
    'renewed', (select count(*) from mb_dues d where d.branch_id = b.id and d.number > 1 and d.created_at::date between p_from and p_to
                  and not exists (select 1 from mb_plan_changes c where c.order_id = d.order_id)),
    'checkins', (select count(*) from mb_checkins ci where ci.branch_id = b.id and ci.checked_in_on between p_from and p_to),
    'attendance', (select jsonb_build_object('present', count(*) filter (where present), 'total', count(*))
                     from mb_attendance a where a.branch_id = b.id and a.session_date between p_from and p_to),
    'billed', (select coalesce(sum(o.total_amount), 0) from mb_dues d join orders o on o.id = d.order_id
                where d.branch_id = b.id and o.status = 'confirmed' and d.created_at::date between p_from and p_to),
    'debt', (select coalesce(sum(_mb_due_balance(d.order_id)), 0) from mb_dues d where d.branch_id = b.id and d.period_from <= v_today),
    'debtors', (select count(distinct d.membership_id) from mb_dues d where d.branch_id = b.id and d.period_from <= v_today and _mb_due_balance(d.order_id) > 0.004),
    'trials', (select count(*) from mb_memberships m join mb_plans pl on pl.id = m.plan_id
                where m.branch_id = b.id and pl.trial and m.created_at::date between p_from and p_to),
    'trials_converted', (select count(*) from mb_memberships m join mb_plans pl on pl.id = m.plan_id
                          where m.branch_id = b.id and pl.trial and m.created_at::date between p_from and p_to
                            and exists (select 1 from mb_memberships x join mb_plans p2 on p2.id = x.plan_id
                                         where x.customer_id = m.customer_id and x.company_id = m.company_id and not p2.trial and x.created_at >= m.created_at)),
    'training', (select count(*) from mb_training t where t.branch_id = b.id and t.session_on between p_from and p_to),
    'churn', (select jsonb_build_object('base', count(*),
                       'lost', count(*) filter (where m.status = 'cancelled' and m.cancelled_at::date <= p_to
                                                   or (m.status = 'active' and m.ends_on < least(p_to, v_today)
                                                       and not exists (select 1 from mb_memberships x where x.customer_id = m.customer_id
                                                                          and x.branch_id = b.id and x.id <> m.id and x.created_at::date <= p_to
                                                                          and x.ends_on >= least(p_to, v_today)))))
                from mb_memberships m join mb_plans pl on pl.id = m.plan_id
               where m.branch_id = b.id and m.parent_id is null and not pl.trial
                 and m.starts_on <= p_from and m.ends_on >= p_from and (m.status = 'active' or m.cancelled_at::date >= p_from)),
    'tenure_days', (select coalesce(round(avg(v_today - f.first_day)), 0)
                      from (select m.customer_id, min(m.starts_on) first_day from mb_memberships m
                             where m.branch_id = b.id and m.customer_id in (select x.customer_id from mb_memberships x
                                                                            where x.branch_id = b.id and mb_state(x, v_today) = 'active')
                             group by m.customer_id) f),
    'family', (select count(*) from mb_memberships m where m.branch_id = b.id and m.parent_id is not null and mb_state(m, v_today) = 'active'),
    'agreements', coalesce((select jsonb_agg(jsonb_build_object('name', a.name,
                                     'active', (select count(*) from mb_memberships m where m.agreement_id = a.id and mb_state(m, v_today) = 'active'))
                                   order by a.name)
                              from mb_agreements a where a.branch_id = b.id and a.deleted_at is null), '[]'::jsonb),
    'penalties', (select count(*) from mb_penalties p where p.branch_id = b.id and p.session_date between p_from and p_to and p.waived_at is null),
    'waitlisted', (select count(*) from mb_waitlist w where w.branch_id = b.id and w.session_date between p_from and p_to),
    'waitlist_booked', (select count(*) from mb_waitlist w where w.branch_id = b.id and w.status = 'booked' and w.session_date between p_from and p_to),
    'plans', coalesce((select jsonb_agg(jsonb_build_object('name', pl.name,
                                  'active', (select count(*) from mb_memberships m where m.plan_id = pl.id and mb_state(m, v_today) = 'active')) order by pl.name)
                         from mb_plans pl where pl.branch_id = b.id and pl.deleted_at is null), '[]'::jsonb),
    'groups', coalesce((select jsonb_agg(jsonb_build_object('name', g.name, 'capacity', g.capacity,
                                  'present', (select count(*) filter (where present) from mb_attendance a where a.group_id = g.id and a.session_date between p_from and p_to),
                                  'total', (select count(*) from mb_attendance a where a.group_id = g.id and a.session_date between p_from and p_to)) order by g.name)
                          from mb_groups g where g.branch_id = b.id and g.deleted_at is null), '[]'::jsonb));
end $$;

-- FUNCTION: mb_roster(uuid, date)
CREATE FUNCTION public.mb_roster(p_group uuid, p_date date) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare g mb_groups%rowtype;
begin
  select * into g from mb_groups where id = p_group and deleted_at is null;
  if not found then raise exception 'MB_GROUP_NOT_FOUND'; end if;
  perform _mb_branch(g.branch_id);
  if not _mb_see(g.branch_id) then raise exception 'PERM_DENIED'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
           'membership_id', m.id, 'name', c.name, 'phone', c.phone, 'state', mb_state(m, p_date),
           'booking_id', k.id,
           'present', (select a.present from mb_attendance a where a.group_id = g.id and a.session_date = p_date and a.membership_id = m.id))
         order by c.name)
    from mb_memberships m join customers c on c.id = m.customer_id
    left join mb_bookings k on k.group_id = g.id and k.session_date = p_date and k.membership_id = m.id and k.status = 'booked'
   where (g.plan_id is not null and m.group_id = g.id and m.status = 'active' and m.starts_on <= p_date and m.ends_on >= p_date)
      or (g.plan_id is null and k.id is not null)), '[]'::jsonb)
      || coalesce((select jsonb_agg(jsonb_build_object('membership_id', m.id, 'name', c.name, 'phone', c.phone, 'state', mb_state(m, p_date),
                                     'waitlist_id', w.id, 'position', w.pos) order by w.pos)
                     from (select x.*, row_number() over (order by x.created_at) pos from mb_waitlist x
                            where x.group_id = g.id and x.session_date = p_date and x.status = 'waiting') w
                     join mb_memberships m on m.id = w.membership_id join customers c on c.id = m.customer_id), '[]'::jsonb);
end $$;

-- FUNCTION: mb_schedule(uuid, date, integer)
CREATE FUNCTION public.mb_schedule(p_branch uuid, p_from date, p_days integer) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_days int;
begin
  b := _mb_branch(p_branch);
  if not _mb_see(b.id) then raise exception 'PERM_DENIED'; end if;
  v_days := least(greatest(coalesce(p_days, 7), 1), 31);
  return coalesce((select jsonb_agg(jsonb_build_object(
           'date', d::date, 'group_id', g.id, 'name', g.name, 'course', g.plan_id is not null,
           'start_time', to_char(g.start_time, 'HH24:MI'), 'end_time', to_char(g.end_time, 'HH24:MI'),
           'staff', (select full_name from profiles where id = g.staff_id), 'capacity', g.capacity,
           'taken', case when g.plan_id is not null then _mb_group_enrolled(g.id, d::date)
                         else (select count(*) from mb_bookings k where k.group_id = g.id and k.session_date = d::date and k.status = 'booked') end,
           'waiting', case when g.plan_id is null then (select count(*) from mb_waitlist w where w.group_id = g.id and w.session_date = d::date and w.status = 'waiting') end,
           'marked', exists (select 1 from mb_attendance a where a.group_id = g.id and a.session_date = d::date),
           'mine', g.staff_id = auth.uid())
         order by d, g.start_time, g.name)
    from generate_series(p_from, p_from + v_days - 1, interval '1 day') d
    join mb_groups g on g.branch_id = b.id and g.deleted_at is null and _mb_group_meets(g, d::date)
   where _mb_own_group(g)), '[]'::jsonb);
end $$;

-- FUNCTION: mb_sell(uuid, uuid, uuid, date, text, text, text, uuid, numeric, uuid, uuid, date)
CREATE FUNCTION public.mb_sell(p_branch uuid, p_plan uuid, p_group uuid, p_starts date, p_name text, p_phone text, p_doc text, p_customer uuid DEFAULT NULL::uuid, p_price numeric DEFAULT NULL::numeric, p_trainer uuid DEFAULT NULL::uuid, p_agreement uuid DEFAULT NULL::uuid, p_birth date DEFAULT NULL::date) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; pl mb_plans%rowtype; g mb_groups%rowtype; a mb_agreements%rowtype; v_today date; v_cust uuid; v_base numeric;
        v_price numeric; m mb_memberships%rowtype; v_to date;
begin
  b := _mb_branch(p_branch);
  select * into pl from mb_plans where id = p_plan and branch_id = b.id and deleted_at is null;
  if not found then raise exception 'MB_PLAN_NOT_FOUND'; end if;
  if not has_perm(case when pl.trial then 'members.trial' else 'members.sell' end, b.id) then raise exception 'PERM_DENIED'; end if;
  if pl.personal then
    if p_trainer is null or not _mb_trainer_ok(b.id, p_trainer) then raise exception 'MB_TRAINER'; end if;
  elsif p_trainer is not null then
    raise exception 'MB_TRAINER';
  end if;
  v_today := branch_today(b.id);
  if p_starts is null or p_starts < v_today or p_starts > v_today + 90 then raise exception 'MB_START'; end if;
  if p_group is not null then
    select * into g from mb_groups where id = p_group and branch_id = b.id and deleted_at is null for update;
    if not found then raise exception 'MB_GROUP_NOT_FOUND'; end if;
    if g.plan_id is distinct from pl.id then raise exception 'MB_GROUP_PLAN'; end if;
    if g.ends_on is not null and g.ends_on < p_starts then raise exception 'MB_GROUP_DATES'; end if;
    if _mb_group_enrolled(g.id, v_today) >= g.capacity then raise exception 'MB_FULL'; end if;
  elsif pl.requires_group then
    raise exception 'MB_GROUP_REQUIRED';
  end if;
  v_base := pl.price;
  if p_agreement is not null then
    if pl.trial then raise exception 'MB_AGREEMENT'; end if;
    select * into a from mb_agreements where id = p_agreement and branch_id = b.id and deleted_at is null;
    if not found then raise exception 'MB_AGREEMENT'; end if;
    v_base := round(pl.price * (1 - a.discount_pct / 100), 2);
  end if;
  v_price := round(coalesce(p_price, v_base), 2);
  if v_price < 0 then raise exception 'Precio inválido'; end if;
  if v_price <> v_base and not has_perm('members.price', b.id) then raise exception 'PERM_DENIED'; end if;
  v_cust := _mb_customer(b, p_customer, p_name, p_phone, p_doc);
  if exists (select 1 from mb_memberships x where x.customer_id = v_cust and x.plan_id = pl.id and x.status = 'active' and x.ends_on >= v_today) then
    raise exception 'MB_DUPLICATE';
  end if;
  if pl.trial and exists (select 1 from mb_memberships x where x.customer_id = v_cust and x.company_id = b.company_id) then
    raise exception 'MB_TRIAL_USED';
  end if;
  perform _mb_birth(b, v_cust, p_birth);
  v_to := p_starts + pl.period_days - 1;
  insert into mb_memberships (branch_id, customer_id, plan_id, group_id, trainer_id, agreement_id, starts_on, ends_on, sessions_left, price, periods_issued)
  values (b.id, v_cust, pl.id, p_group, p_trainer, a.id, p_starts, v_to, pl.sessions, v_price, 1)
  returning * into m;
  perform _mb_issue(m, p_starts, v_to, pl.enrollment_fee);
  return m.id;
end $$;

-- FUNCTION: mb_settings_save(uuid, text, boolean)
CREATE FUNCTION public.mb_settings_save(p_branch uuid, p_consent_text text, p_consent_required boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_text text := nullif(trim(coalesce(p_consent_text, '')), '');
begin
  b := _mb_need(p_branch, 'members.consent_setup');
  if v_text is not null and length(v_text) > 6000 then raise exception 'MB_CONSENT_TEXT'; end if;
  if coalesce(p_consent_required, false) and v_text is null then raise exception 'MB_CONSENT_TEXT'; end if;
  insert into mb_settings (branch_id, consent_text, consent_required, updated_by, updated_at)
  values (b.id, v_text, coalesce(p_consent_required, false), auth.uid(), now())
  on conflict (branch_id) do update set consent_text = excluded.consent_text, consent_required = excluded.consent_required,
                                         updated_by = auth.uid(), updated_at = now();
end $$;

-- FUNCTION: mb_setup(uuid)
CREATE FUNCTION public.mb_setup(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_today date;
begin
  b := _mb_branch(p_branch);
  if not _mb_see(b.id) then raise exception 'PERM_DENIED'; end if;
  v_today := branch_today(b.id);
  return jsonb_build_object(
    'plans', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'kind', p.kind, 'period_days', p.period_days,
                                  'sessions', p.sessions, 'price', p.price, 'enrollment_fee', p.enrollment_fee, 'periods', p.periods,
                                  'requires_group', p.requires_group, 'trial', p.trial, 'personal', p.personal, 'commission_pct', p.commission_pct,
                                  'seats', p.seats,
                                  'active', (select count(*) from mb_memberships m where m.plan_id = p.id and m.status = 'active' and m.ends_on >= v_today))
                                order by p.name)
                         from mb_plans p where p.branch_id = b.id and p.deleted_at is null), '[]'::jsonb),
    'groups', coalesce((select jsonb_agg(jsonb_build_object('id', g.id, 'name', g.name, 'plan_id', g.plan_id, 'staff_id', g.staff_id,
                                  'staff', (select full_name from profiles where id = g.staff_id), 'capacity', g.capacity,
                                  'weekdays', g.weekdays, 'start_time', to_char(g.start_time, 'HH24:MI'), 'end_time', to_char(g.end_time, 'HH24:MI'),
                                  'starts_on', g.starts_on, 'ends_on', g.ends_on,
                                  'cancel_hours', g.cancel_hours, 'penalty_days', g.penalty_days, 'pay_per_class', g.pay_per_class,
                                  'enrolled', case when g.plan_id is not null then _mb_group_enrolled(g.id, v_today) end)
                                order by g.start_time, g.name)
                          from mb_groups g where g.branch_id = b.id and g.deleted_at is null), '[]'::jsonb),
    'staff', coalesce((select jsonb_agg(distinct jsonb_build_object('id', p.id, 'name', p.full_name, 'role', m.role))
                         from memberships m join profiles p on p.id = m.user_id
                        where m.org_id = b.org_id and m.is_active and m.deleted_at is null and (m.branch_id = b.id or m.branch_id is null)
                          and m.role::text in ('instructor', 'teacher', 'supervisor', 'manager', 'owner')), '[]'::jsonb),
    'agreements', coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'name', a.name, 'discount_pct', a.discount_pct) order by a.name)
                              from mb_agreements a where a.branch_id = b.id and a.deleted_at is null), '[]'::jsonb),
    'settings', (select jsonb_build_object('consent_text', s.consent_text, 'consent_required', s.consent_required) from mb_settings s where s.branch_id = b.id),
    'perms', _mb_perms(b.id));
end $$;

-- FUNCTION: mb_state(public.mb_memberships, date)
CREATE FUNCTION public.mb_state(m public.mb_memberships, p_day date) RETURNS text
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare p mb_memberships%rowtype;
begin
  if m.status = 'cancelled' then return 'cancelled'; end if;
  if m.parent_id is not null then
    select * into p from mb_memberships where id = m.parent_id;
    return mb_state(p, p_day);
  end if;
  return case
    when m.frozen_from is not null and p_day between m.frozen_from and m.frozen_until then 'frozen'
    when p_day < m.starts_on then 'pending'
    when p_day > m.ends_on then 'expired'
    when m.sessions_left is not null and m.sessions_left <= 0 then 'no_sessions'
    else 'active' end;
end $$;

-- FUNCTION: mb_trainer_set(uuid, uuid)
CREATE FUNCTION public.mb_trainer_set(p_membership uuid, p_trainer uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m mb_memberships%rowtype;
begin
  m := _mb_membership(p_membership, 'members.trainer');
  if not (select personal from mb_plans where id = m.plan_id) then raise exception 'MB_NOT_PERSONAL'; end if;
  if m.status <> 'active' then raise exception 'MB_CANCELLED'; end if;
  if p_trainer is null or not _mb_trainer_ok(m.branch_id, p_trainer) then raise exception 'MB_TRAINER'; end if;
  update mb_memberships set trainer_id = p_trainer where id = m.id;
end $$;

-- FUNCTION: mb_training_log(uuid, text)
CREATE FUNCTION public.mb_training_log(p_membership uuid, p_note text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m mb_memberships%rowtype; pl mb_plans%rowtype; v_block text; v_unit numeric; v_comm numeric;
begin
  m := _mb_membership(p_membership, 'members.training');
  select * into pl from mb_plans where id = m.plan_id;
  if not pl.personal then raise exception 'MB_NOT_PERSONAL'; end if;
  if not _mb_own_client(m) then raise exception 'MB_NOT_YOUR_CLIENT'; end if;
  v_block := _mb_entry_block(m);
  if v_block is not null then raise exception '%', v_block; end if;
  v_unit := round(m.price / pl.sessions, 2);
  v_comm := round(v_unit * pl.commission_pct / 100, 2);
  insert into mb_training (branch_id, membership_id, trainer_id, session_on, unit_price, commission, note)
  values (m.branch_id, m.id, m.trainer_id, branch_today(m.branch_id), v_unit, v_comm, nullif(left(trim(coalesce(p_note, '')), 200), ''));
  update mb_memberships set sessions_left = sessions_left - 1 where id = m.id returning * into m;
  return jsonb_build_object('sessions_left', m.sessions_left, 'unit_price', v_unit, 'commission', v_comm);
end $$;

-- FUNCTION: mb_training_undo(uuid)
CREATE FUNCTION public.mb_training_undo(p_training uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare t mb_training%rowtype; m mb_memberships%rowtype;
begin
  select * into t from mb_training where id = p_training for update;
  if not found then raise exception 'MB_TRAINING_NOT_FOUND'; end if;
  m := _mb_membership(t.membership_id, 'members.training');
  if not _mb_own_client(m) then raise exception 'MB_NOT_YOUR_CLIENT'; end if;
  if t.session_on <> branch_today(t.branch_id) then raise exception 'MB_TRAINING_LOCKED'; end if;
  delete from mb_training where id = t.id;
  update mb_memberships set sessions_left = sessions_left + 1 where id = m.id;
end $$;

-- FUNCTION: mb_unfreeze(uuid)
CREATE FUNCTION public.mb_unfreeze(p_membership uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m mb_memberships%rowtype; v_today date;
begin
  m := _mb_membership(p_membership, 'members.freeze');
  if m.parent_id is not null then raise exception 'MB_FAMILY_MEMBER'; end if;
  v_today := branch_today(m.branch_id);
  if m.frozen_until is null or m.frozen_until < v_today then raise exception 'MB_NOT_FROZEN'; end if;
  if m.frozen_from >= v_today then
    update mb_memberships set ends_on = ends_on - (frozen_until - frozen_from + 1), frozen_from = null, frozen_until = null, freeze_note = null where id = m.id;
  else
    update mb_memberships set ends_on = ends_on - (frozen_until - v_today + 1), frozen_until = v_today - 1 where id = m.id;
  end if;
  perform _mb_family_sync(m.id);
end $$;

-- FUNCTION: mb_waitlist_join(uuid, date, uuid)
CREATE FUNCTION public.mb_waitlist_join(p_group uuid, p_date date, p_membership uuid) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare g mb_groups%rowtype; m mb_memberships%rowtype; v_today date; v_state text;
begin
  select * into g from mb_groups where id = p_group and deleted_at is null for update;
  if not found then raise exception 'MB_GROUP_NOT_FOUND'; end if;
  perform _mb_need(g.branch_id, 'members.waitlist');
  if g.plan_id is not null then raise exception 'MB_GROUP_COURSE'; end if;
  v_today := branch_today(g.branch_id);
  if p_date is null or p_date < v_today or p_date > v_today + 30 or not _mb_group_meets(g, p_date) then raise exception 'MB_NO_CLASS'; end if;
  select * into m from mb_memberships where id = p_membership and branch_id = g.branch_id;
  if not found then raise exception 'MB_NOT_FOUND'; end if;
  v_state := mb_state(m, p_date);
  if v_state <> 'active' then raise exception '%', _mb_state_error(v_state); end if;
  if _mb_penalized(m.id, v_today) then raise exception 'MB_PENALTY'; end if;
  if exists (select 1 from mb_bookings where group_id = g.id and session_date = p_date and membership_id = m.id and status = 'booked') then
    raise exception 'MB_ALREADY_BOOKED';
  end if;
  if exists (select 1 from mb_waitlist where group_id = g.id and session_date = p_date and membership_id = m.id and status = 'waiting') then
    raise exception 'MB_ALREADY_WAITING';
  end if;
  if (select count(*) from mb_bookings where group_id = g.id and session_date = p_date and status = 'booked') < g.capacity then
    raise exception 'MB_NOT_FULL';
  end if;
  insert into mb_waitlist (branch_id, group_id, session_date, membership_id) values (g.branch_id, g.id, p_date, m.id);
  return (select count(*) from mb_waitlist where group_id = g.id and session_date = p_date and status = 'waiting');
end $$;

-- FUNCTION: mb_waitlist_leave(uuid)
CREATE FUNCTION public.mb_waitlist_leave(p_entry uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w mb_waitlist%rowtype;
begin
  select * into w from mb_waitlist where id = p_entry and status = 'waiting' for update;
  if not found then raise exception 'MB_WAITLIST_NOT_FOUND'; end if;
  perform _mb_need(w.branch_id, 'members.waitlist');
  update mb_waitlist set status = 'left', updated_at = now() where id = w.id;
end $$;

-- FUNCTION: members_offered_keys(text)
CREATE FUNCTION public.members_offered_keys(p_role text) RETURNS text[]
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case p_role
    when 'supervisor' then members_perm_keys()
    when 'manager' then members_perm_keys()
    when 'reception' then array['members.sell', 'members.price', 'members.renew', 'members.dues', 'members.freeze', 'members.cancel',
                                'members.checkin', 'members.kiosk', 'members.book', 'members.attendance', 'members.certificate', 'members.reports',
                                'members.waitlist', 'members.trial', 'members.trainer', 'members.alerts', 'members.progress',
                                'members.penalty_waive', 'members.family', 'members.consent', 'members.change_plan', 'members.card']
    when 'cashier' then array['members.sell', 'members.renew', 'members.dues', 'members.checkin', 'members.kiosk', 'members.book',
                              'members.waitlist', 'members.trial', 'members.family', 'members.consent', 'members.change_plan', 'members.card']
    when 'instructor' then array['members.checkin', 'members.kiosk', 'members.book', 'members.attendance', 'members.reports',
                                 'members.waitlist', 'members.training', 'members.commissions', 'members.alerts', 'members.progress',
                                 'members.consent']
    when 'teacher' then array['members.attendance', 'members.grades', 'members.certificate', 'members.reports', 'members.alerts']
    when 'accountant' then array['members.reports', 'members.commissions']
    when 'director' then array['members.reports', 'members.commissions', 'members.alerts']
    when 'secretary' then array['members.reports', 'members.sell', 'members.dues', 'members.alerts', 'members.consent', 'members.family',
                                'members.change_plan']
    else '{}'::text[] end;
$$;

-- FUNCTION: members_perm_default(text, text)
CREATE FUNCTION public.members_perm_default(p_role text, p_key text) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case
    when p_key in ('members.penalty_waive', 'members.family', 'members.agreements', 'members.consent', 'members.consent_setup',
                   'members.change_plan', 'members.card') then false
    else case p_role
    when 'supervisor' then true
    when 'manager' then true
    when 'reception' then p_key in ('members.sell', 'members.renew', 'members.dues', 'members.checkin', 'members.kiosk', 'members.book',
                                    'members.waitlist', 'members.trial', 'members.alerts')
    when 'cashier' then p_key in ('members.sell', 'members.renew', 'members.checkin', 'members.waitlist')
    when 'instructor' then p_key in ('members.checkin', 'members.book', 'members.attendance', 'members.waitlist', 'members.training',
                                     'members.commissions', 'members.progress')
    when 'teacher' then p_key in ('members.attendance', 'members.grades')
    when 'accountant' then p_key in ('members.reports', 'members.commissions')
    when 'director' then p_key = 'members.reports'
    when 'secretary' then p_key = 'members.reports'
    else false end end;
$$;

-- FUNCTION: members_perm_keys()
CREATE FUNCTION public.members_perm_keys() RETURNS text[]
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select array['members.plans', 'members.groups', 'members.sell', 'members.price', 'members.renew', 'members.dues',
               'members.freeze', 'members.cancel', 'members.checkin', 'members.kiosk', 'members.book', 'members.attendance',
               'members.grades', 'members.certificate', 'members.reports', 'members.waitlist', 'members.trial', 'members.trainer',
               'members.training', 'members.commissions', 'members.alerts', 'members.progress', 'members.penalty_waive', 'members.family',
               'members.agreements', 'members.consent', 'members.consent_setup', 'members.change_plan', 'members.card'];
$$;

-- FUNCTION: my_open_shift()
CREATE FUNCTION public.my_open_shift() RETURNS public.register_shifts
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select s.* from register_shifts s
   where s.cashier_id = auth.uid() and s.status = 'open'
     and s.org_id = (select p.org_id from profiles p where p.id = auth.uid());
$$;

-- FUNCTION: my_platform_notices()
CREATE FUNCTION public.my_platform_notices() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select jsonb_build_object(
    'eligible', is_org_owner(p.org_id),
    'unread', (select count(*) from platform_notices n where n.user_id = auth.uid() and n.org_id = p.org_id and n.read_at is null),
    'items', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'kind', x.kind, 'title', x.title, 'body', x.body,
                                                           'at', x.created_at, 'read', x.read_at is not null) order by x.created_at desc)
                         from (select * from platform_notices n where n.user_id = auth.uid() and n.org_id = p.org_id
                                order by n.created_at desc limit 30) x), '[]'::jsonb))
    from profiles p where p.id = auth.uid();
$$;

-- FUNCTION: my_platform_notices_read()
CREATE FUNCTION public.my_platform_notices_read() RETURNS void
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  update platform_notices set read_at = now()
   where user_id = auth.uid() and read_at is null
     and org_id = (select org_id from profiles where id = auth.uid());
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

-- FUNCTION: pharmacy_offered_keys(text)
CREATE FUNCTION public.pharmacy_offered_keys(p_role text) RETURNS text[]
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select (case when p_role in ('vendor', 'cashier', 'supervisor', 'manager') then array['sales.controlled'] else '{}'::text[] end)
      || (case when p_role in ('supervisor', 'manager', 'accountant', 'director', 'storekeeper') then array['inv.controlled_book'] else '{}'::text[] end)
      || (case when p_role in ('storekeeper', 'supervisor', 'manager') then array['inv.lot_block'] else '{}'::text[] end);
$$;

-- FUNCTION: pharmacy_perm_keys()
CREATE FUNCTION public.pharmacy_perm_keys() RETURNS text[]
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select array['sales.controlled', 'inv.controlled_book', 'inv.lot_block'];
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

-- FUNCTION: quote_receipt_data(uuid)
CREATE FUNCTION public.quote_receipt_data(p_quote uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare q quotes%rowtype;
begin
  select * into q from quotes where id = p_quote;
  if not found or not can_sell(q.branch_id) or not has_perm('sales.quote', q.branch_id) then raise exception 'QUOTE_OFF'; end if;
  return jsonb_build_object(
    'id', q.id, 'number', q.number, 'at', q.created_at, 'valid_until', q.valid_until, 'currency', q.currency, 'total', q.total,
    'notes', q.notes, 'status', case when q.status = 'open' and q.valid_until < branch_today(q.branch_id) then 'expired' else q.status end,
    'company', (select jsonb_build_object('name', c.legal_name, 'tax_id', c.tax_id) from companies c where c.id = q.company_id),
    'branch', (select jsonb_build_object('name', b.name, 'address', b.address, 'timezone', b.timezone) from branches b where b.id = q.branch_id),
    'customer', (select c.name from customers c where c.id = q.customer_id),
    'vendor', (select full_name from profiles where id = q.created_by),
    'items', (select coalesce(jsonb_agg(jsonb_build_object('description', i.description, 'qty', i.qty, 'price', i.unit_price,
                                                           'total', round(i.qty * i.unit_price, 2)) order by i.position), '[]'::jsonb)
                from quote_items i where i.quote_id = q.id));
end $$;

-- FUNCTION: quotes_list(uuid)
CREATE FUNCTION public.quotes_list(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_today date;
begin
  if not can_sell(p_branch) or not has_perm('sales.quote', p_branch) then raise exception 'QUOTE_OFF'; end if;
  v_today := branch_today(p_branch);
  return (
    select coalesce(jsonb_agg(jsonb_build_object(
             'id', q.id, 'number', q.number, 'at', q.created_at, 'valid_until', q.valid_until, 'total', q.total,
             'status', case when q.status = 'open' and q.valid_until < v_today then 'expired' else q.status end,
             'customer', (select jsonb_build_object('id', c.id, 'name', c.name, 'tax_id', c.tax_id, 'credit_status', c.credit_status,
                                                    'balance', 0, 'credit_limit', coalesce(c.credit_limit, 0))
                            from customers c where c.id = q.customer_id),
             'by', (select full_name from profiles where id = q.created_by),
             'items', (select coalesce(jsonb_agg(jsonb_build_object('id', i.id, 'product_id', i.product_id, 'name', i.description,
                                                                    'qty', i.qty, 'price', i.unit_price, 'tier', i.tier) order by i.position), '[]'::jsonb)
                         from quote_items i where i.quote_id = q.id))
           order by (q.status = 'open' and q.valid_until >= v_today) desc, q.created_at desc), '[]'::jsonb)
      from (select * from quotes where branch_id = p_branch and created_at > now() - interval '120 days'
             order by created_at desc limit 100) q);
end $$;

-- FUNCTION: retail_offered_keys(text)
CREATE FUNCTION public.retail_offered_keys(p_role text) RETURNS text[]
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case when p_role in ('vendor', 'cashier', 'supervisor', 'manager') then retail_perm_keys() else '{}'::text[] end;
$$;

-- FUNCTION: retail_perm_keys()
CREATE FUNCTION public.retail_perm_keys() RETURNS text[]
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select array['sales.quote', 'sales.wholesale_price'];
$$;

-- FUNCTION: save_quote(uuid, jsonb, uuid, integer, text)
CREATE FUNCTION public.save_quote(p_branch uuid, p_items jsonb, p_customer uuid DEFAULT NULL::uuid, p_valid_days integer DEFAULT 15, p_notes text DEFAULT NULL::text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_cur char(3); v_id uuid; v_no integer; it jsonb; pr products%rowtype; v_qty numeric; v_price numeric;
        v_total numeric := 0; v_pos integer := 0;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found then raise exception 'Sucursal inexistente'; end if;
  if not can_sell(b.id) then raise exception 'Sin permiso para vender en esta sucursal'; end if;
  if not has_perm('sales.quote', b.id) then raise exception 'QUOTE_OFF'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'El pedido no tiene ítems'; end if;
  if jsonb_array_length(p_items) > 200 then raise exception 'Demasiados ítems en un solo pedido'; end if;
  if p_valid_days is null or p_valid_days < 1 or p_valid_days > 90 then raise exception 'QUOTE_DAYS'; end if;
  if p_customer is not null and not exists (select 1 from customers where id = p_customer and company_id = b.company_id and not is_walk_in and deleted_at is null) then
    raise exception 'Cliente inexistente';
  end if;
  select base_currency into v_cur from companies where id = b.company_id;
  -- Número correlativo por empresa
  perform pg_advisory_xact_lock(hashtext('quote:' || b.company_id::text));
  select coalesce(max(number), 0) + 1 into v_no from quotes where company_id = b.company_id;
  insert into quotes (org_id, company_id, branch_id, number, customer_id, currency, valid_until, notes)
  values (b.org_id, b.company_id, b.id, v_no, p_customer, v_cur, branch_today(b.id) + p_valid_days, nullif(trim(coalesce(p_notes, '')), ''))
  returning id into v_id;
  for it in select * from jsonb_array_elements(p_items) loop
    if it ? 'quote_line' or it->>'tier' = 'pack' or jsonb_array_length(coalesce(it->'options', '[]'::jsonb)) > 0 or jsonb_array_length(coalesce(it->'units', '[]'::jsonb)) > 0 then
      raise exception 'QUOTE_ITEM';
    end if;
    v_qty := (it->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 or v_qty > 100000 then raise exception 'Cantidad inválida'; end if;
    select * into pr from products where id = (it->>'product_id')::uuid and company_id = b.company_id and is_active and is_sellable and deleted_at is null;
    if not found then raise exception 'Producto no disponible'; end if;
    perform _sale_qty_check(pr, v_qty);
    v_price := _sale_item_price(b.id, pr, it, now() - interval '7 days', true);
    v_pos := v_pos + 1;
    insert into quote_items (org_id, quote_id, product_id, description, qty, unit_price, tier, position)
    values (b.org_id, v_id, pr.id, pr.name, v_qty, v_price, case when it->>'tier' = 'wholesale' then 'wholesale' end, v_pos);
    v_total := v_total + round(v_qty * v_price, 2);
  end loop;
  update quotes set total = v_total where id = v_id;
  return jsonb_build_object('id', v_id, 'number', v_no, 'total', v_total);
end $$;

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

-- FUNCTION: set_company_unclaimed(uuid, integer, integer, integer, numeric)
CREATE FUNCTION public.set_company_unclaimed(p_company uuid, p_notice_days integer, p_limit_days integer, p_final_days integer, p_storage_fee numeric) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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
  -- Solo los cobros de caja y taller llevan número; los de ruta (cobranza en calle) no
  if new.receipt_no is null and new.reverses_payment_id is null
     and new.route_id is null and new.origin_type is distinct from 'field_route' then
    new.receipt_no := next_receipt_no((select company_id from branches where id = new.branch_id), 'payment');
  end if;
  return new;
end $$;

-- FUNCTION: subscription_receipt_data(uuid)
CREATE FUNCTION public.subscription_receipt_data(p_event uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare e subscription_events%rowtype; o organizations%rowtype;
begin
  select * into e from subscription_events where id = p_event;
  if not found then raise exception 'RECEIPT_NOT_FOUND'; end if;
  if not (is_org_owner(e.org_id) or staff_can('billing_view')) then raise exception 'PERM_DENIED'; end if;
  if e.status <> 'paid' or e.receipt_no is null then raise exception 'RECEIPT_PENDING'; end if;
  select * into o from organizations where id = e.org_id;
  return jsonb_build_object(
    'id', e.id, 'receipt_no', e.receipt_no, 'at', e.created_at,
    'account', o.name,
    'owner', (select pr.full_name from memberships m join profiles pr on pr.id = m.user_id
               where m.org_id = o.id and m.role = 'owner' and m.deleted_at is null order by m.created_at limit 1),
    'kind', e.kind,
    'plan', case when e.routes is null and o.street_collectors is null then (select p.name from plans p where p.id = o.plan_id) end,
    'routes', e.routes, 'months', e.months,
    'period_start', e.period_start, 'period_end', e.period_end,
    'currency', coalesce(case when e.amount_paid is not null then e.currency end, 'USD'),
    'amount', coalesce(e.amount_paid, e.amount_usd),
    'method', coalesce(e.method, e.gateway),
    'voided', exists (select 1 from subscription_voids v where v.event_id = e.id));
end $$;

-- FUNCTION: subscription_receipt_no()
CREATE FUNCTION public.subscription_receipt_no() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if new.status = 'paid' and new.receipt_no is null then new.receipt_no := nextval('subscription_receipt_seq'); end if;
  return new;
end $$;

-- FUNCTION: transport_branches()
CREATE FUNCTION public.transport_branches() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', b.id, 'name', b.name, 'company', c.legal_name, 'currency', c.base_currency)
         order by c.legal_name, b.code), '[]'::jsonb)
    from branches b join companies c on c.id = b.company_id
   where b.deleted_at is null and b.is_active and c.deleted_at is null
     and 'transport' = any(company_modules(b.company_id))
     and (can_delivery(b.id, 'transport.courier') or can_delivery(b.id, 'transport.freight'));
$$;

-- FUNCTION: transport_form(uuid)
CREATE FUNCTION public.transport_form(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not 'transport' = any(company_modules(b.company_id)) then raise exception 'TRANSPORT_OFF'; end if;
  if not (can_delivery(b.id, 'transport.courier') or can_delivery(b.id, 'transport.freight')) then raise exception 'PERM_DENIED'; end if;
  return jsonb_build_object(
    'delivery_on', b.delivery_enabled,
    'can', jsonb_build_object('courier', can_delivery(b.id, 'transport.courier'), 'freight', can_delivery(b.id, 'transport.freight'),
                              'credit', has_perm('sales.credit', b.id) and org_uses_credit(b.org_id)),
    'zones', coalesce((select jsonb_agg(jsonb_build_object('id', z.id, 'name', z.name, 'fee', delivery_zone_fee(z.id, null), 'eta_min', z.eta_min) order by z.name)
                         from delivery_zones z where z.branch_id = b.id and z.is_active), '[]'::jsonb));
end $$;

-- FUNCTION: transport_offered_keys(text)
CREATE FUNCTION public.transport_offered_keys(p_role text) RETURNS text[]
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case when p_role in ('reception', 'cashier', 'supervisor', 'manager') then transport_perm_keys() else '{}'::text[] end;
$$;

-- FUNCTION: transport_perm_keys()
CREATE FUNCTION public.transport_perm_keys() RETURNS text[]
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select array['transport.courier', 'transport.freight'];
$$;

-- FUNCTION: transport_shipment_create(uuid, jsonb, uuid, uuid, public.payment_method, uuid, uuid, jsonb)
CREATE FUNCTION public.transport_shipment_create(p_branch uuid, p_shipment jsonb, p_uuid uuid, p_customer uuid DEFAULT NULL::uuid, p_pay_method public.payment_method DEFAULT NULL::public.payment_method, p_shift uuid DEFAULT NULL::uuid, p_pay_uuid uuid DEFAULT NULL::uuid, p_credit jsonb DEFAULT NULL::jsonb) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $_$
declare b branches%rowtype; ex offline_sales%rowtype; v_zone uuid;
  v_kind text := p_shipment->>'kind'; v_payer text := p_shipment->>'payer';
  v_cargo text; v_name text; v_phone text; v_drop text; v_pickup text; v_plate text; v_date date; v_notes text;
  v_price numeric; v_cur char(3); v_customer uuid; v_walk boolean; v_prod uuid; v_order uuid; v_balance numeric;
  v_count int; v_every int; v_first date;
begin
  if p_uuid is null then raise exception 'Identificador de venta faltante'; end if;
  perform pg_advisory_xact_lock(hashtextextended(p_uuid::text, 0));
  select * into ex from offline_sales where uuid = p_uuid;
  if found then
    if ex.vendor_id <> auth.uid() then raise exception 'Sin permiso'; end if;
    return ex.order_id;  -- reintento: ya quedó registrado, con su cobro
  end if;

  select * into b from branches where id = p_branch and deleted_at is null;
  if not found then raise exception 'Sucursal inexistente'; end if;
  if not 'transport' = any(company_modules(b.company_id)) then raise exception 'TRANSPORT_OFF'; end if;
  if v_kind is null or v_kind not in ('courier', 'freight') then raise exception 'SHIPMENT_INVALID'; end if;
  if not can_delivery(b.id, 'transport.' || v_kind) then
    raise exception '%', case v_kind when 'courier' then 'COURIER_OFF' else 'FREIGHT_OFF' end;
  end if;
  if not b.delivery_enabled then raise exception 'DELIVERY_OFF'; end if;
  if v_payer is null or v_payer not in ('sender', 'recipient', 'credit') then raise exception 'SHIPMENT_INVALID'; end if;

  v_cargo  := nullif(left(trim(coalesce(p_shipment->>'cargo', '')), 200), '');
  v_name   := nullif(left(trim(coalesce(p_shipment->>'recipient', '')), 120), '');
  v_phone  := nullif(left(trim(coalesce(p_shipment->>'phone', '')), 40), '');
  v_drop   := nullif(left(trim(coalesce(p_shipment->>'drop', '')), 300), '');
  v_pickup := nullif(left(trim(coalesce(p_shipment->>'pickup', '')), 300), '');
  v_notes  := nullif(left(trim(coalesce(p_shipment->>'notes', '')), 200), '');
  if v_cargo is null or v_name is null or v_drop is null then raise exception 'SHIPMENT_INCOMPLETE'; end if;

  if v_kind = 'courier' then
    -- Mensajería: la tarifa es la de la zona de Delivery, en este momento
    if coalesce(p_shipment->>'zone_id', '') !~ '^[0-9a-fA-F-]{36}$' then raise exception 'ZONE_REQUIRED'; end if;
    select id into v_zone from delivery_zones where id = (p_shipment->>'zone_id')::uuid and branch_id = b.id and is_active;
    if v_zone is null then raise exception 'ZONE_REQUIRED'; end if;
    v_price := delivery_zone_fee(v_zone, null);
  else
    -- Carga por viaje: el precio se acuerda por viaje
    if coalesce(p_shipment->>'price', '') !~ '^[0-9]+(\.[0-9]+)?$' then raise exception 'PRICE_REQUIRED'; end if;
    v_price := round((p_shipment->>'price')::numeric, 2);
    v_plate := nullif(upper(left(trim(coalesce(p_shipment->>'plate', '')), 20)), '');
    if coalesce(p_shipment->>'date', '') ~ '^\d{4}-\d{2}-\d{2}$' then v_date := (p_shipment->>'date')::date; end if;
  end if;
  if v_price is null or v_price <= 0 or v_price > 100000000 then raise exception 'PRICE_REQUIRED'; end if;

  -- Cliente de la empresa (quien envía); sin cliente, Consumidor final
  if p_customer is not null then
    select id, is_walk_in into v_customer, v_walk from customers
     where id = p_customer and company_id = b.company_id and (not is_walk_in or branch_id = b.id) and deleted_at is null;
    if v_customer is null then raise exception 'Cliente inexistente'; end if;
  end if;
  if v_payer = 'credit' then
    if v_customer is null or v_walk then raise exception 'Elija un cliente registrado'; end if;
    if not has_perm('sales.credit', b.id) then raise exception 'Tu usuario no tiene permiso para vender a crédito'; end if;
    if not org_uses_credit(b.org_id) then raise exception 'CREDIT_OFF'; end if;
    v_count := coalesce((p_credit->>'count')::int, 1);
    v_every := coalesce((p_credit->>'every_days')::int, 30);
    v_first := (p_credit->>'first_due')::date;
    if v_count < 1 or v_count > 120 then raise exception 'Número de cuotas inválido'; end if;
    if v_every < 1 or v_every > 92 then raise exception 'Frecuencia inválida'; end if;
    if v_first is null or v_first < branch_today(b.id) then raise exception 'Fecha de primera cuota inválida'; end if;
  elsif v_payer = 'sender' then
    if p_pay_method is null or p_pay_uuid is null then raise exception 'PAY_REQUIRED'; end if;
  end if;
  if v_customer is null then v_customer := walk_in_customer(b.id); end if;

  -- El servicio que se cobra: Envío o Flete (uno por empresa, no se vende desde el catálogo)
  select base_currency into v_cur from companies where id = b.company_id;
  select id into v_prod from products
   where company_id = b.company_id and sku = case v_kind when 'courier' then 'TRANSPORTE-ENVIO' else 'TRANSPORTE-FLETE' end and deleted_at is null;
  if v_prod is null then
    insert into products (org_id, company_id, sku, name, unit_price, currency, product_type, is_sellable, in_store)
    values (b.org_id, b.company_id, case v_kind when 'courier' then 'TRANSPORTE-ENVIO' else 'TRANSPORTE-FLETE' end,
            case v_kind when 'courier' then 'Envío' else 'Flete' end, 0, v_cur, 'service', false, false)
    returning id into v_prod;
  end if;

  perform ensure_default_warehouse(b.id);
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, delivery_address, notes)
  values (b.id, v_customer, auth.uid(), (case when v_payer = 'credit' then 'credit' else 'cash' end)::payment_condition,
          v_cur, 'delivery', v_drop, v_notes)
  returning id into v_order;
  insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate)
  values (b.org_id, v_order, v_prod, (case v_kind when 'courier' then 'Envío' else 'Flete' end) || ' · ' || v_cargo, 1, v_price, 0);
  if v_payer = 'credit' then
    perform generate_installments(v_order, v_count, v_every, v_first, false);
  end if;
  update orders set status = 'confirmed' where id = v_order;

  insert into shipments (order_id, org_id, branch_id, kind, zone_id, pickup_address, recipient_name, recipient_phone, cargo,
                         vehicle_plate, scheduled_on, payer, collect_on_delivery, created_by)
  values (v_order, b.org_id, b.id, v_kind, v_zone, v_pickup, v_name, v_phone, v_cargo,
          v_plate, v_date, v_payer, case when v_payer = 'recipient' then v_price else 0 end, auth.uid());
  insert into offline_sales (uuid, org_id, order_id, vendor_id, client_at) values (p_uuid, b.org_id, v_order, auth.uid(), null);

  -- Paga quien envía: el cobro va en la misma operación, en la caja de quien registra
  if v_payer = 'sender' then
    select coalesce(sum(i.amount - installment_paid(i.id)), 0) into v_balance from installments i where i.order_id = v_order;
    if v_balance > 0 then
      perform register_payment(v_customer, 'pos_counter', p_pay_method, v_balance, p_shift, null, null, p_pay_uuid, now(), v_order);
    end if;
  end if;
  return v_order;
end $_$;

-- FUNCTION: units_list(uuid, text)
CREATE FUNCTION public.units_list(p_branch uuid, p_search text) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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
          'used', (select jsonb_build_object('at', up.created_at, 'seller', c.name, 'doc', up.seller_doc,
                     'att', up.att_result, 'att_at', up.att_checked_at, 'att_by', (select full_name from profiles where id = up.att_checked_by),
                     'tests', up.tests, 'notes', up.notes,
                     'doc_front', case when v_used then up.doc_front_path end, 'doc_back', case when v_used then up.doc_back_path end,
                     'seller_photo', case when v_used then up.seller_photo_path end)
                   from used_purchases up join customers c on c.id = up.customer_id
                  where up.unit_id = u.id
                  order by up.created_at desc limit 1),
          'abandoned', exists (select 1 from work_orders wa where wa.abandon_unit_id = u.id)) j
        from stock_units u join products p on p.id = u.product_id
       where u.branch_id = b.id
         and (q is null or u.identifier ilike '%' || v_q || '%' or coalesce(u.identifier2, '') ilike '%' || v_q || '%' or p.name ilike '%' || q || '%')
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

-- FUNCTION: units_receive(uuid, uuid, text[], numeric, text, text)
CREATE FUNCTION public.units_receive(p_branch uuid, p_product uuid, p_identifiers text[], p_cost numeric, p_condition text, p_color text) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; pr products%rowtype; x text; y text; parts text[]; v_seen text[] := '{}'; v text; n integer := 0;
begin
  b := _units_branch(p_branch, 'workshop.units_receive');
  select * into pr from products where id = p_product and company_id = b.company_id and is_active and deleted_at is null;
  if not found then raise exception 'Producto no disponible'; end if;
  if coalesce(cardinality(p_identifiers), 0) = 0 or cardinality(p_identifiers) > 100 then raise exception 'UNITS_COUNT'; end if;
  foreach x in array p_identifiers loop
    continue when coalesce(trim(x), '') = '';
    parts := regexp_split_to_array(trim(x), '\s*[/|]\s*');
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

-- FUNCTION: usd_rate(text)
CREATE FUNCTION public.usd_rate(p_currency text) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  -- Unidades de la moneda por 1 dólar, el último cambio guardado
  select case when upper(coalesce(p_currency, 'USD')) = 'USD' then 1::numeric
              else (select f.rate from fx_rates f where f.currency = upper(p_currency) order by f.day desc limit 1) end;
$$;

-- FUNCTION: used_purchase(uuid, uuid, uuid, text, text, text, text, text, text, text, text, boolean, jsonb, text, numeric, public.payment_method)
CREATE FUNCTION public.used_purchase(p_branch uuid, p_seller uuid, p_product uuid, p_identifier text, p_identifier2 text, p_condition text, p_color text, p_att text, p_doc_front text, p_doc_back text, p_seller_photo text, p_consent boolean, p_tests jsonb, p_notes text, p_price numeric, p_method public.payment_method) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; c customers%rowtype; v text; u stock_units%rowtype; s register_shifts%rowtype;
  v_id uuid := gen_random_uuid(); v_mov uuid; v_cur char(3); v_imei boolean; v_cond text;
begin
  b := _units_branch(p_branch, 'workshop.used_buy');
  select * into c from customers where id = p_seller and company_id = b.company_id and not is_walk_in and deleted_at is null;
  if not found or coalesce(trim(c.tax_id), '') = '' then raise exception 'USED_SELLER'; end if;
  v_cond := _unit_condition(p_condition);
  if v_cond = 'new' then raise exception 'UNIT_CONDITION'; end if;
  begin
    v := _wo_identifier(p_identifier, b.company_id, 'device');
  exception when raise_exception then
    if sqlerrm = 'WO_IMEI' then raise exception 'UNIT_IMEI:%', trim(p_identifier); end if;
    raise;
  end;
  if v is null then raise exception 'USED_IDENT'; end if;
  v_imei := _imei_valid(v);
  if v_imei and coalesce(p_att, '') not in ('clear', 'reported') then raise exception 'USED_ATT'; end if;
  if p_att = 'reported' then raise exception 'USED_ATT_REPORTED'; end if;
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

-- FUNCTION: used_seller(uuid, text, text, text)
CREATE FUNCTION public.used_seller(p_branch uuid, p_name text, p_tax_id text, p_phone text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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
      'workshop.view_all', 'workshop.remove_line', 'workshop.parts_order', 'workshop.tests', 'workshop.notes', 'workshop.label', 'workshop.location']
    when p_role = 'cashier' then array['workshop.invoice', 'workshop.deliver', 'workshop.deliver_unpaid', 'workshop.advance', 'workshop.invoice_credit',
      'workshop.units_view', 'workshop.used_buy', 'workshop.unclaimed', 'workshop.storage_waive', 'workshop.notes', 'workshop.label', 'workshop.location']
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
      'workshop.owner_change', 'workshop.units_view', 'workshop.unclaimed', 'workshop.notes', 'workshop.label', 'workshop.location')
    when p_role = 'technician' then p_key in ('workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor', 'workshop.progress', 'workshop.tests',
      'workshop.notes', 'workshop.location')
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
    'workshop.units_view', 'workshop.units_receive', 'workshop.units_setup', 'workshop.used_buy', 'workshop.unclaimed',
    'workshop.abandon', 'workshop.storage_waive', 'workshop.notes', 'workshop.label', 'workshop.location'];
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

-- TRIGGER: dispensations cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.dispensations FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: hotel_guests cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.hotel_guests FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: hotel_room_types cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.hotel_room_types FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: hotel_rooms cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.hotel_rooms FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: hotel_stay_deposits cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.hotel_stay_deposits FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: hotel_stay_orders cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.hotel_stay_orders FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: hotel_stays cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.hotel_stays FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: mb_agreements cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.mb_agreements FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: mb_attendance cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.mb_attendance FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: mb_bookings cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.mb_bookings FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: mb_checkins cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.mb_checkins FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: mb_consents cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.mb_consents FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: mb_contacts cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.mb_contacts FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: mb_dues cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.mb_dues FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: mb_grades cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.mb_grades FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: mb_groups cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.mb_groups FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: mb_memberships cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.mb_memberships FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: mb_penalties cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.mb_penalties FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: mb_people cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.mb_people FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: mb_plan_changes cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.mb_plan_changes FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: mb_plans cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.mb_plans FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: mb_progress cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.mb_progress FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: mb_settings cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.mb_settings FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: mb_training cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.mb_training FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: mb_waitlist cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.mb_waitlist FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: quote_items cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.quote_items FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: quotes cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.quotes FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: sale_units cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.sale_units FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: shipments cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.shipments FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: used_purchases cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.used_purchases FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: hotel_guests hotel_guests_scope
CREATE TRIGGER hotel_guests_scope BEFORE INSERT OR UPDATE OF branch_id ON public.hotel_guests FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: hotel_room_types hotel_room_types_audit
CREATE TRIGGER hotel_room_types_audit AFTER INSERT OR DELETE OR UPDATE ON public.hotel_room_types FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: hotel_room_types hotel_room_types_scope
CREATE TRIGGER hotel_room_types_scope BEFORE INSERT OR UPDATE OF branch_id ON public.hotel_room_types FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: hotel_rooms hotel_rooms_audit
CREATE TRIGGER hotel_rooms_audit AFTER INSERT OR DELETE OR UPDATE ON public.hotel_rooms FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: hotel_rooms hotel_rooms_scope
CREATE TRIGGER hotel_rooms_scope BEFORE INSERT OR UPDATE OF branch_id ON public.hotel_rooms FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: hotel_stay_deposits hotel_stay_deposits_scope
CREATE TRIGGER hotel_stay_deposits_scope BEFORE INSERT OR UPDATE OF branch_id ON public.hotel_stay_deposits FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: hotel_stay_orders hotel_stay_orders_scope
CREATE TRIGGER hotel_stay_orders_scope BEFORE INSERT OR UPDATE OF branch_id ON public.hotel_stay_orders FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: hotel_stays hotel_stays_audit
CREATE TRIGGER hotel_stays_audit AFTER INSERT OR DELETE OR UPDATE ON public.hotel_stays FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: hotel_stays hotel_stays_scope
CREATE TRIGGER hotel_stays_scope BEFORE INSERT OR UPDATE OF branch_id ON public.hotel_stays FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: mb_agreements mb_agreements_audit
CREATE TRIGGER mb_agreements_audit AFTER INSERT OR DELETE OR UPDATE ON public.mb_agreements FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: mb_agreements mb_agreements_scope
CREATE TRIGGER mb_agreements_scope BEFORE INSERT OR UPDATE OF branch_id ON public.mb_agreements FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: mb_attendance mb_attendance_scope
CREATE TRIGGER mb_attendance_scope BEFORE INSERT OR UPDATE OF branch_id ON public.mb_attendance FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: mb_bookings mb_bookings_scope
CREATE TRIGGER mb_bookings_scope BEFORE INSERT OR UPDATE OF branch_id ON public.mb_bookings FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: mb_checkins mb_checkins_scope
CREATE TRIGGER mb_checkins_scope BEFORE INSERT OR UPDATE OF branch_id ON public.mb_checkins FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: mb_consents mb_consents_scope
CREATE TRIGGER mb_consents_scope BEFORE INSERT OR UPDATE OF branch_id ON public.mb_consents FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: mb_contacts mb_contacts_scope
CREATE TRIGGER mb_contacts_scope BEFORE INSERT OR UPDATE OF branch_id ON public.mb_contacts FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: mb_dues mb_dues_scope
CREATE TRIGGER mb_dues_scope BEFORE INSERT OR UPDATE OF branch_id ON public.mb_dues FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: mb_grades mb_grades_audit
CREATE TRIGGER mb_grades_audit AFTER INSERT OR DELETE OR UPDATE ON public.mb_grades FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: mb_grades mb_grades_scope
CREATE TRIGGER mb_grades_scope BEFORE INSERT OR UPDATE OF branch_id ON public.mb_grades FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: mb_groups mb_groups_audit
CREATE TRIGGER mb_groups_audit AFTER INSERT OR DELETE OR UPDATE ON public.mb_groups FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: mb_groups mb_groups_scope
CREATE TRIGGER mb_groups_scope BEFORE INSERT OR UPDATE OF branch_id ON public.mb_groups FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: mb_memberships mb_memberships_audit
CREATE TRIGGER mb_memberships_audit AFTER INSERT OR DELETE OR UPDATE ON public.mb_memberships FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: mb_memberships mb_memberships_scope
CREATE TRIGGER mb_memberships_scope BEFORE INSERT OR UPDATE OF branch_id ON public.mb_memberships FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: mb_penalties mb_penalties_audit
CREATE TRIGGER mb_penalties_audit AFTER INSERT OR DELETE OR UPDATE ON public.mb_penalties FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: mb_penalties mb_penalties_scope
CREATE TRIGGER mb_penalties_scope BEFORE INSERT OR UPDATE OF branch_id ON public.mb_penalties FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: mb_people mb_people_scope
CREATE TRIGGER mb_people_scope BEFORE INSERT OR UPDATE OF branch_id ON public.mb_people FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: mb_plan_changes mb_plan_changes_audit
CREATE TRIGGER mb_plan_changes_audit AFTER INSERT OR DELETE OR UPDATE ON public.mb_plan_changes FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: mb_plan_changes mb_plan_changes_scope
CREATE TRIGGER mb_plan_changes_scope BEFORE INSERT OR UPDATE OF branch_id ON public.mb_plan_changes FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: mb_plans mb_plans_audit
CREATE TRIGGER mb_plans_audit AFTER INSERT OR DELETE OR UPDATE ON public.mb_plans FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: mb_plans mb_plans_scope
CREATE TRIGGER mb_plans_scope BEFORE INSERT OR UPDATE OF branch_id ON public.mb_plans FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: mb_progress mb_progress_audit
CREATE TRIGGER mb_progress_audit AFTER INSERT OR DELETE OR UPDATE ON public.mb_progress FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: mb_progress mb_progress_scope
CREATE TRIGGER mb_progress_scope BEFORE INSERT OR UPDATE OF branch_id ON public.mb_progress FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: mb_settings mb_settings_scope
CREATE TRIGGER mb_settings_scope BEFORE INSERT OR UPDATE OF branch_id ON public.mb_settings FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: mb_training mb_training_audit
CREATE TRIGGER mb_training_audit AFTER INSERT OR DELETE OR UPDATE ON public.mb_training FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: mb_training mb_training_scope
CREATE TRIGGER mb_training_scope BEFORE INSERT OR UPDATE OF branch_id ON public.mb_training FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: mb_waitlist mb_waitlist_scope
CREATE TRIGGER mb_waitlist_scope BEFORE INSERT OR UPDATE OF branch_id ON public.mb_waitlist FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: subscription_voids subscription_voids_audit
CREATE TRIGGER subscription_voids_audit AFTER INSERT OR DELETE OR UPDATE ON public.subscription_voids FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: subscription_voids subscription_voids_immutable
CREATE TRIGGER subscription_voids_immutable BEFORE DELETE OR UPDATE ON public.subscription_voids FOR EACH ROW EXECUTE FUNCTION public.forbid_change();

-- TRIGGER: used_purchases used_purchases_audit
CREATE TRIGGER used_purchases_audit AFTER INSERT OR DELETE OR UPDATE ON public.used_purchases FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- ======================================================================
-- Seguridad por fila (RLS)
-- ======================================================================

-- ROW SECURITY: app_errors
ALTER TABLE public.app_errors ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: business_events
ALTER TABLE public.business_events ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: dispensations
ALTER TABLE public.dispensations ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: hotel_guests
ALTER TABLE public.hotel_guests ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: hotel_room_types
ALTER TABLE public.hotel_room_types ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: hotel_rooms
ALTER TABLE public.hotel_rooms ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: hotel_stay_deposits
ALTER TABLE public.hotel_stay_deposits ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: hotel_stay_orders
ALTER TABLE public.hotel_stay_orders ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: hotel_stays
ALTER TABLE public.hotel_stays ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: mb_agreements
ALTER TABLE public.mb_agreements ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: mb_attendance
ALTER TABLE public.mb_attendance ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: mb_bookings
ALTER TABLE public.mb_bookings ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: mb_checkins
ALTER TABLE public.mb_checkins ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: mb_consents
ALTER TABLE public.mb_consents ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: mb_contacts
ALTER TABLE public.mb_contacts ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: mb_dues
ALTER TABLE public.mb_dues ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: mb_grades
ALTER TABLE public.mb_grades ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: mb_groups
ALTER TABLE public.mb_groups ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: mb_memberships
ALTER TABLE public.mb_memberships ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: mb_penalties
ALTER TABLE public.mb_penalties ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: mb_people
ALTER TABLE public.mb_people ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: mb_plan_changes
ALTER TABLE public.mb_plan_changes ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: mb_plans
ALTER TABLE public.mb_plans ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: mb_progress
ALTER TABLE public.mb_progress ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: mb_settings
ALTER TABLE public.mb_settings ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: mb_training
ALTER TABLE public.mb_training ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: mb_waitlist
ALTER TABLE public.mb_waitlist ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: quote_items
ALTER TABLE public.quote_items ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: quotes
ALTER TABLE public.quotes ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: receipt_counters
ALTER TABLE public.receipt_counters ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: sale_units
ALTER TABLE public.sale_units ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: shipments
ALTER TABLE public.shipments ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: subscription_voids
ALTER TABLE public.subscription_voids ENABLE ROW LEVEL SECURITY;

-- POLICY: subscription_voids subscription_voids_read
CREATE POLICY subscription_voids_read ON public.subscription_voids FOR SELECT TO authenticated USING ((public.is_org_owner(org_id) OR public.is_platform_admin()));

-- ROW SECURITY: used_purchases
ALTER TABLE public.used_purchases ENABLE ROW LEVEL SECURITY;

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

-- ACL: FUNCTION _hotel_allocate(p_stay uuid, p_payment uuid, p_amount numeric)
REVOKE ALL ON FUNCTION public._hotel_allocate(p_stay uuid, p_payment uuid, p_amount numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public._hotel_allocate(p_stay uuid, p_payment uuid, p_amount numeric) TO service_role;

-- ACL: FUNCTION _hotel_branch(p_branch uuid)
REVOKE ALL ON FUNCTION public._hotel_branch(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._hotel_branch(p_branch uuid) TO service_role;

-- ACL: FUNCTION _hotel_chargeable(pr public.products, p_company uuid)
REVOKE ALL ON FUNCTION public._hotel_chargeable(pr public.products, p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._hotel_chargeable(pr public.products, p_company uuid) TO service_role;

-- ACL: FUNCTION _hotel_folio_orders(p_stay uuid)
REVOKE ALL ON FUNCTION public._hotel_folio_orders(p_stay uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._hotel_folio_orders(p_stay uuid) TO service_role;

-- ACL: TABLE hotel_rooms
GRANT ALL ON TABLE public.hotel_rooms TO authenticated;
GRANT ALL ON TABLE public.hotel_rooms TO service_role;

-- ACL: FUNCTION _hotel_lock_room(p_room uuid, p_branch uuid)
REVOKE ALL ON FUNCTION public._hotel_lock_room(p_room uuid, p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._hotel_lock_room(p_room uuid, p_branch uuid) TO service_role;

-- ACL: FUNCTION _hotel_need(p_branch uuid, p_key text)
REVOKE ALL ON FUNCTION public._hotel_need(p_branch uuid, p_key text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._hotel_need(p_branch uuid, p_key text) TO service_role;

-- ACL: FUNCTION _hotel_order_chargeable(o public.orders)
REVOKE ALL ON FUNCTION public._hotel_order_chargeable(o public.orders) FROM PUBLIC;
GRANT ALL ON FUNCTION public._hotel_order_chargeable(o public.orders) TO service_role;

-- ACL: FUNCTION _hotel_perms(p_branch uuid)
REVOKE ALL ON FUNCTION public._hotel_perms(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._hotel_perms(p_branch uuid) TO service_role;

-- ACL: FUNCTION _hotel_room_free(p_room uuid, p_arrival date, p_departure date, p_except uuid)
REVOKE ALL ON FUNCTION public._hotel_room_free(p_room uuid, p_arrival date, p_departure date, p_except uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._hotel_room_free(p_room uuid, p_arrival date, p_departure date, p_except uuid) TO service_role;

-- ACL: FUNCTION _hotel_see(p_branch uuid)
REVOKE ALL ON FUNCTION public._hotel_see(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._hotel_see(p_branch uuid) TO service_role;

-- ACL: TABLE hotel_stays
GRANT ALL ON TABLE public.hotel_stays TO authenticated;
GRANT ALL ON TABLE public.hotel_stays TO service_role;

-- ACL: FUNCTION _hotel_stay(p_stay uuid, p_key text)
REVOKE ALL ON FUNCTION public._hotel_stay(p_stay uuid, p_key text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._hotel_stay(p_stay uuid, p_key text) TO service_role;

-- ACL: FUNCTION _imei_valid(p text)
REVOKE ALL ON FUNCTION public._imei_valid(p text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._imei_valid(p text) TO service_role;

-- ACL: FUNCTION _item_warranty(p_item uuid)
REVOKE ALL ON FUNCTION public._item_warranty(p_item uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._item_warranty(p_item uuid) TO service_role;

-- ACL: FUNCTION _lots_unsellable(p_wh uuid, p_product uuid, p_today date)
REVOKE ALL ON FUNCTION public._lots_unsellable(p_wh uuid, p_product uuid, p_today date) FROM PUBLIC;
GRANT ALL ON FUNCTION public._lots_unsellable(p_wh uuid, p_product uuid, p_today date) TO service_role;

-- ACL: FUNCTION _mb_birth(b public.branches, p_customer uuid, p_birth date)
REVOKE ALL ON FUNCTION public._mb_birth(b public.branches, p_customer uuid, p_birth date) FROM PUBLIC;
GRANT ALL ON FUNCTION public._mb_birth(b public.branches, p_customer uuid, p_birth date) TO service_role;

-- ACL: FUNCTION _mb_branch(p_branch uuid)
REVOKE ALL ON FUNCTION public._mb_branch(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._mb_branch(p_branch uuid) TO service_role;

-- ACL: FUNCTION _mb_customer(b public.branches, p_customer uuid, p_name text, p_phone text, p_doc text)
REVOKE ALL ON FUNCTION public._mb_customer(b public.branches, p_customer uuid, p_name text, p_phone text, p_doc text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._mb_customer(b public.branches, p_customer uuid, p_name text, p_phone text, p_doc text) TO service_role;

-- ACL: FUNCTION _mb_doc(p_doc text)
REVOKE ALL ON FUNCTION public._mb_doc(p_doc text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._mb_doc(p_doc text) TO service_role;

-- ACL: FUNCTION _mb_due_balance(p_order uuid)
REVOKE ALL ON FUNCTION public._mb_due_balance(p_order uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._mb_due_balance(p_order uuid) TO service_role;

-- ACL: FUNCTION _mb_enter(p_id uuid)
REVOKE ALL ON FUNCTION public._mb_enter(p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._mb_enter(p_id uuid) TO service_role;

-- ACL: TABLE mb_memberships
GRANT ALL ON TABLE public.mb_memberships TO authenticated;
GRANT ALL ON TABLE public.mb_memberships TO service_role;

-- ACL: FUNCTION _mb_entry_block(m public.mb_memberships)
REVOKE ALL ON FUNCTION public._mb_entry_block(m public.mb_memberships) FROM PUBLIC;
GRANT ALL ON FUNCTION public._mb_entry_block(m public.mb_memberships) TO service_role;

-- ACL: FUNCTION _mb_family_sync(p_id uuid)
REVOKE ALL ON FUNCTION public._mb_family_sync(p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._mb_family_sync(p_id uuid) TO service_role;

-- ACL: FUNCTION _mb_group_enrolled(p_group uuid, p_day date)
REVOKE ALL ON FUNCTION public._mb_group_enrolled(p_group uuid, p_day date) FROM PUBLIC;
GRANT ALL ON FUNCTION public._mb_group_enrolled(p_group uuid, p_day date) TO service_role;

-- ACL: TABLE mb_groups
GRANT ALL ON TABLE public.mb_groups TO authenticated;
GRANT ALL ON TABLE public.mb_groups TO service_role;

-- ACL: FUNCTION _mb_group_meets(g public.mb_groups, p_day date)
REVOKE ALL ON FUNCTION public._mb_group_meets(g public.mb_groups, p_day date) FROM PUBLIC;
GRANT ALL ON FUNCTION public._mb_group_meets(g public.mb_groups, p_day date) TO service_role;

-- ACL: FUNCTION _mb_issue(p_m public.mb_memberships, p_from date, p_to date, p_fee numeric, p_label text)
REVOKE ALL ON FUNCTION public._mb_issue(p_m public.mb_memberships, p_from date, p_to date, p_fee numeric, p_label text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._mb_issue(p_m public.mb_memberships, p_from date, p_to date, p_fee numeric, p_label text) TO service_role;

-- ACL: FUNCTION _mb_membership(p_id uuid, p_key text)
REVOKE ALL ON FUNCTION public._mb_membership(p_id uuid, p_key text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._mb_membership(p_id uuid, p_key text) TO service_role;

-- ACL: FUNCTION _mb_need(p_branch uuid, p_key text)
REVOKE ALL ON FUNCTION public._mb_need(p_branch uuid, p_key text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._mb_need(p_branch uuid, p_key text) TO service_role;

-- ACL: FUNCTION _mb_next_period(p_id uuid)
REVOKE ALL ON FUNCTION public._mb_next_period(p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._mb_next_period(p_id uuid) TO service_role;

-- ACL: FUNCTION _mb_own_client(m public.mb_memberships)
REVOKE ALL ON FUNCTION public._mb_own_client(m public.mb_memberships) FROM PUBLIC;
GRANT ALL ON FUNCTION public._mb_own_client(m public.mb_memberships) TO service_role;

-- ACL: FUNCTION _mb_own_group(p_group public.mb_groups)
REVOKE ALL ON FUNCTION public._mb_own_group(p_group public.mb_groups) FROM PUBLIC;
GRANT ALL ON FUNCTION public._mb_own_group(p_group public.mb_groups) TO service_role;

-- ACL: FUNCTION _mb_penalize(g public.mb_groups, p_membership uuid, p_date date, p_kind text)
REVOKE ALL ON FUNCTION public._mb_penalize(g public.mb_groups, p_membership uuid, p_date date, p_kind text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._mb_penalize(g public.mb_groups, p_membership uuid, p_date date, p_kind text) TO service_role;

-- ACL: FUNCTION _mb_penalized(p_membership uuid, p_day date)
REVOKE ALL ON FUNCTION public._mb_penalized(p_membership uuid, p_day date) FROM PUBLIC;
GRANT ALL ON FUNCTION public._mb_penalized(p_membership uuid, p_day date) TO service_role;

-- ACL: FUNCTION _mb_perms(p_branch uuid)
REVOKE ALL ON FUNCTION public._mb_perms(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._mb_perms(p_branch uuid) TO service_role;

-- ACL: FUNCTION _mb_promote(p_group uuid, p_date date)
REVOKE ALL ON FUNCTION public._mb_promote(p_group uuid, p_date date) FROM PUBLIC;
GRANT ALL ON FUNCTION public._mb_promote(p_group uuid, p_date date) TO service_role;

-- ACL: FUNCTION _mb_see(p_branch uuid)
REVOKE ALL ON FUNCTION public._mb_see(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._mb_see(p_branch uuid) TO service_role;

-- ACL: FUNCTION _mb_staff_only(p_branch uuid)
REVOKE ALL ON FUNCTION public._mb_staff_only(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._mb_staff_only(p_branch uuid) TO service_role;

-- ACL: FUNCTION _mb_state_error(p_state text)
REVOKE ALL ON FUNCTION public._mb_state_error(p_state text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._mb_state_error(p_state text) TO service_role;

-- ACL: FUNCTION _mb_trainer_ok(p_branch uuid, p_user uuid)
REVOKE ALL ON FUNCTION public._mb_trainer_ok(p_branch uuid, p_user uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._mb_trainer_ok(p_branch uuid, p_user uuid) TO service_role;

-- ACL: FUNCTION _norm_label(p text)
REVOKE ALL ON FUNCTION public._norm_label(p text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._norm_label(p text) TO service_role;

-- ACL: FUNCTION _quotes_convert(p_order uuid, p_items jsonb)
REVOKE ALL ON FUNCTION public._quotes_convert(p_order uuid, p_items jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public._quotes_convert(p_order uuid, p_items jsonb) TO service_role;

-- ACL: FUNCTION _receive_purchase(p_purchase uuid)
REVOKE ALL ON FUNCTION public._receive_purchase(p_purchase uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._receive_purchase(p_purchase uuid) TO service_role;

-- ACL: FUNCTION _rx_record(b public.branches, pr public.products, p_item jsonb, p_order uuid, p_order_item uuid, p_units numeric)
REVOKE ALL ON FUNCTION public._rx_record(b public.branches, pr public.products, p_item jsonb, p_order uuid, p_order_item uuid, p_units numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public._rx_record(b public.branches, pr public.products, p_item jsonb, p_order uuid, p_order_item uuid, p_units numeric) TO service_role;

-- ACL: FUNCTION _sale_item_price(p_branch uuid, pr public.products, p_item jsonb, p_since timestamp with time zone, p_seen boolean)
REVOKE ALL ON FUNCTION public._sale_item_price(p_branch uuid, pr public.products, p_item jsonb, p_since timestamp with time zone, p_seen boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public._sale_item_price(p_branch uuid, pr public.products, p_item jsonb, p_since timestamp with time zone, p_seen boolean) TO service_role;

-- ACL: FUNCTION _sale_pack(pr public.products, p_item jsonb, p_qty numeric)
REVOKE ALL ON FUNCTION public._sale_pack(pr public.products, p_item jsonb, p_qty numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public._sale_pack(pr public.products, p_item jsonb, p_qty numeric) TO service_role;

-- ACL: FUNCTION _sale_qty_check(pr public.products, p_qty numeric)
REVOKE ALL ON FUNCTION public._sale_qty_check(pr public.products, p_qty numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public._sale_qty_check(pr public.products, p_qty numeric) TO service_role;

-- ACL: FUNCTION _stock_receive(p_branch uuid, p_supplier uuid, p_items jsonb, p_doc_ref text, p_due_days integer)
REVOKE ALL ON FUNCTION public._stock_receive(p_branch uuid, p_supplier uuid, p_items jsonb, p_doc_ref text, p_due_days integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public._stock_receive(p_branch uuid, p_supplier uuid, p_items jsonb, p_doc_ref text, p_due_days integer) TO service_role;

-- ACL: FUNCTION _tests_valid(p_tests jsonb)
REVOKE ALL ON FUNCTION public._tests_valid(p_tests jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tests_valid(p_tests jsonb) TO service_role;

-- ACL: FUNCTION _unit_by_ident(p_company uuid, p_ident text)
REVOKE ALL ON FUNCTION public._unit_by_ident(p_company uuid, p_ident text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._unit_by_ident(p_company uuid, p_ident text) TO service_role;

-- ACL: FUNCTION _unit_condition(p text)
REVOKE ALL ON FUNCTION public._unit_condition(p text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._unit_condition(p text) TO service_role;

-- ACL: FUNCTION _unit_label(p_identifier text)
REVOKE ALL ON FUNCTION public._unit_label(p_identifier text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._unit_label(p_identifier text) TO service_role;

-- ACL: FUNCTION _unit_stock_in(b public.branches, p_product uuid, p_ident text, p_ident2 text, p_cost numeric, p_condition text, p_color text, p_ref_table text, p_ref uuid, p_note text)
REVOKE ALL ON FUNCTION public._unit_stock_in(b public.branches, p_product uuid, p_ident text, p_ident2 text, p_cost numeric, p_condition text, p_color text, p_ref_table text, p_ref uuid, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._unit_stock_in(b public.branches, p_product uuid, p_ident text, p_ident2 text, p_cost numeric, p_condition text, p_color text, p_ref_table text, p_ref uuid, p_note text) TO service_role;

-- ACL: FUNCTION _unit_text(u public.stock_units)
REVOKE ALL ON FUNCTION public._unit_text(u public.stock_units) FROM PUBLIC;
GRANT ALL ON FUNCTION public._unit_text(u public.stock_units) TO service_role;

-- ACL: FUNCTION _units_branch(p_branch uuid, p_perm text)
REVOKE ALL ON FUNCTION public._units_branch(p_branch uuid, p_perm text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._units_branch(p_branch uuid, p_perm text) TO service_role;

-- ACL: FUNCTION _units_match()
REVOKE ALL ON FUNCTION public._units_match() FROM PUBLIC;
GRANT ALL ON FUNCTION public._units_match() TO service_role;

-- ACL: FUNCTION _units_sell(p_item uuid, p_units jsonb)
REVOKE ALL ON FUNCTION public._units_sell(p_item uuid, p_units jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public._units_sell(p_item uuid, p_units jsonb) TO service_role;

-- ACL: FUNCTION _used_doc_access(p_name text)
REVOKE ALL ON FUNCTION public._used_doc_access(p_name text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._used_doc_access(p_name text) TO service_role;

-- ACL: FUNCTION _wo_abandon_ready(w public.work_orders)
REVOKE ALL ON FUNCTION public._wo_abandon_ready(w public.work_orders) FROM PUBLIC;
GRANT ALL ON FUNCTION public._wo_abandon_ready(w public.work_orders) TO service_role;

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

-- ACL: FUNCTION _wo_notes_json(p_wo uuid)
REVOKE ALL ON FUNCTION public._wo_notes_json(p_wo uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._wo_notes_json(p_wo uuid) TO service_role;

-- ACL: TABLE workshop_packages
GRANT ALL ON TABLE public.workshop_packages TO authenticated;
GRANT ALL ON TABLE public.workshop_packages TO service_role;

-- ACL: FUNCTION _wo_package_fit(k public.workshop_packages, a public.assets)
REVOKE ALL ON FUNCTION public._wo_package_fit(k public.workshop_packages, a public.assets) FROM PUBLIC;
GRANT ALL ON FUNCTION public._wo_package_fit(k public.workshop_packages, a public.assets) TO service_role;

-- ACL: FUNCTION _wo_package_json(k public.workshop_packages)
REVOKE ALL ON FUNCTION public._wo_package_json(k public.workshop_packages) FROM PUBLIC;
GRANT ALL ON FUNCTION public._wo_package_json(k public.workshop_packages) TO service_role;

-- ACL: FUNCTION _wo_pickup_until(w public.work_orders)
REVOKE ALL ON FUNCTION public._wo_pickup_until(w public.work_orders) FROM PUBLIC;
GRANT ALL ON FUNCTION public._wo_pickup_until(w public.work_orders) TO service_role;

-- ACL: FUNCTION _wo_ready_at(w public.work_orders)
REVOKE ALL ON FUNCTION public._wo_ready_at(w public.work_orders) FROM PUBLIC;
GRANT ALL ON FUNCTION public._wo_ready_at(w public.work_orders) TO service_role;

-- ACL: FUNCTION _wo_repair_json(w public.work_orders)
REVOKE ALL ON FUNCTION public._wo_repair_json(w public.work_orders) FROM PUBLIC;
GRANT ALL ON FUNCTION public._wo_repair_json(w public.work_orders) TO service_role;

-- ACL: FUNCTION _wo_storage(w public.work_orders)
REVOKE ALL ON FUNCTION public._wo_storage(w public.work_orders) FROM PUBLIC;
GRANT ALL ON FUNCTION public._wo_storage(w public.work_orders) TO service_role;

-- ACL: FUNCTION _wo_storage_due(w public.work_orders)
REVOKE ALL ON FUNCTION public._wo_storage_due(w public.work_orders) FROM PUBLIC;
GRANT ALL ON FUNCTION public._wo_storage_due(w public.work_orders) TO service_role;

-- ACL: FUNCTION _wo_storage_line(w public.work_orders)
REVOKE ALL ON FUNCTION public._wo_storage_line(w public.work_orders) FROM PUBLIC;
GRANT ALL ON FUNCTION public._wo_storage_line(w public.work_orders) TO service_role;

-- ACL: FUNCTION _workshop_kinds(p_company uuid)
REVOKE ALL ON FUNCTION public._workshop_kinds(p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._workshop_kinds(p_company uuid) TO service_role;

-- ACL: FUNCTION _workshop_profile(p_company uuid)
REVOKE ALL ON FUNCTION public._workshop_profile(p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._workshop_profile(p_company uuid) TO service_role;

-- ACL: FUNCTION app_error_review(p_id uuid, p_note text)
REVOKE ALL ON FUNCTION public.app_error_review(p_id uuid, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.app_error_review(p_id uuid, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.app_error_review(p_id uuid, p_note text) TO service_role;

-- ACL: FUNCTION app_errors_cleanup()
REVOKE ALL ON FUNCTION public.app_errors_cleanup() FROM PUBLIC;
GRANT ALL ON FUNCTION public.app_errors_cleanup() TO service_role;

-- ACL: FUNCTION app_errors_list(p_status text)
REVOKE ALL ON FUNCTION public.app_errors_list(p_status text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.app_errors_list(p_status text) TO authenticated;
GRANT ALL ON FUNCTION public.app_errors_list(p_status text) TO service_role;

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

-- ACL: FUNCTION cancel_quote(p_quote uuid)
REVOKE ALL ON FUNCTION public.cancel_quote(p_quote uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.cancel_quote(p_quote uuid) TO authenticated;
GRANT ALL ON FUNCTION public.cancel_quote(p_quote uuid) TO service_role;

-- ACL: FUNCTION check_sale_type(p_branch uuid, p_type public.order_type, p_customer uuid)
REVOKE ALL ON FUNCTION public.check_sale_type(p_branch uuid, p_type public.order_type, p_customer uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.check_sale_type(p_branch uuid, p_type public.order_type, p_customer uuid) TO service_role;

-- ACL: FUNCTION churn_reason_get(p_org uuid)
REVOKE ALL ON FUNCTION public.churn_reason_get(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.churn_reason_get(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.churn_reason_get(p_org uuid) TO service_role;

-- ACL: FUNCTION churn_reason_set(p_org uuid, p_reason text, p_note text)
REVOKE ALL ON FUNCTION public.churn_reason_set(p_org uuid, p_reason text, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.churn_reason_set(p_org uuid, p_reason text, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.churn_reason_set(p_org uuid, p_reason text, p_note text) TO service_role;

-- ACL: FUNCTION churn_reasons_summary(p_days integer)
REVOKE ALL ON FUNCTION public.churn_reasons_summary(p_days integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.churn_reasons_summary(p_days integer) TO authenticated;
GRANT ALL ON FUNCTION public.churn_reasons_summary(p_days integer) TO service_role;

-- ACL: FUNCTION companies_inv_format()
GRANT ALL ON FUNCTION public.companies_inv_format() TO authenticated;
GRANT ALL ON FUNCTION public.companies_inv_format() TO service_role;

-- ACL: FUNCTION company_invoicing(p_org uuid)
REVOKE ALL ON FUNCTION public.company_invoicing(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.company_invoicing(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.company_invoicing(p_org uuid) TO service_role;

-- ACL: FUNCTION company_unclaimed(p_org uuid)
REVOKE ALL ON FUNCTION public.company_unclaimed(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.company_unclaimed(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.company_unclaimed(p_org uuid) TO service_role;

-- ACL: FUNCTION controlled_book(p_branch uuid, p_from date, p_to date)
REVOKE ALL ON FUNCTION public.controlled_book(p_branch uuid, p_from date, p_to date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.controlled_book(p_branch uuid, p_from date, p_to date) TO authenticated;
GRANT ALL ON FUNCTION public.controlled_book(p_branch uuid, p_from date, p_to date) TO service_role;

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

-- ACL: FUNCTION errors_my_access()
REVOKE ALL ON FUNCTION public.errors_my_access() FROM PUBLIC;
GRANT ALL ON FUNCTION public.errors_my_access() TO authenticated;
GRANT ALL ON FUNCTION public.errors_my_access() TO service_role;

-- ACL: FUNCTION fits_whole_installments(p_customer uuid, p_order uuid, p_amount numeric)
REVOKE ALL ON FUNCTION public.fits_whole_installments(p_customer uuid, p_order uuid, p_amount numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.fits_whole_installments(p_customer uuid, p_order uuid, p_amount numeric) TO service_role;

-- ACL: TABLE business_events
GRANT ALL ON TABLE public.business_events TO service_role;

-- ACL: FUNCTION handle_business_event(e public.business_events)
REVOKE ALL ON FUNCTION public.handle_business_event(e public.business_events) FROM PUBLIC;
GRANT ALL ON FUNCTION public.handle_business_event(e public.business_events) TO service_role;

-- ACL: FUNCTION hotel_add_charge(p_stay uuid, p_product uuid, p_description text, p_qty numeric, p_price numeric)
REVOKE ALL ON FUNCTION public.hotel_add_charge(p_stay uuid, p_product uuid, p_description text, p_qty numeric, p_price numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_add_charge(p_stay uuid, p_product uuid, p_description text, p_qty numeric, p_price numeric) TO authenticated;
GRANT ALL ON FUNCTION public.hotel_add_charge(p_stay uuid, p_product uuid, p_description text, p_qty numeric, p_price numeric) TO service_role;

-- ACL: FUNCTION hotel_board(p_branch uuid, p_from date, p_days integer)
REVOKE ALL ON FUNCTION public.hotel_board(p_branch uuid, p_from date, p_days integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_board(p_branch uuid, p_from date, p_days integer) TO authenticated;
GRANT ALL ON FUNCTION public.hotel_board(p_branch uuid, p_from date, p_days integer) TO service_role;

-- ACL: FUNCTION hotel_branches()
REVOKE ALL ON FUNCTION public.hotel_branches() FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_branches() TO authenticated;
GRANT ALL ON FUNCTION public.hotel_branches() TO service_role;

-- ACL: FUNCTION hotel_cancel(p_stay uuid, p_no_show boolean, p_keep_deposit boolean, p_reason text)
REVOKE ALL ON FUNCTION public.hotel_cancel(p_stay uuid, p_no_show boolean, p_keep_deposit boolean, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_cancel(p_stay uuid, p_no_show boolean, p_keep_deposit boolean, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION public.hotel_cancel(p_stay uuid, p_no_show boolean, p_keep_deposit boolean, p_reason text) TO service_role;

-- ACL: FUNCTION hotel_charge_order(p_stay uuid, p_order uuid)
REVOKE ALL ON FUNCTION public.hotel_charge_order(p_stay uuid, p_order uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_charge_order(p_stay uuid, p_order uuid) TO authenticated;
GRANT ALL ON FUNCTION public.hotel_charge_order(p_stay uuid, p_order uuid) TO service_role;

-- ACL: FUNCTION hotel_charge_products(p_stay uuid)
REVOKE ALL ON FUNCTION public.hotel_charge_products(p_stay uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_charge_products(p_stay uuid) TO authenticated;
GRANT ALL ON FUNCTION public.hotel_charge_products(p_stay uuid) TO service_role;

-- ACL: FUNCTION hotel_chargeable_orders(p_branch uuid)
REVOKE ALL ON FUNCTION public.hotel_chargeable_orders(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_chargeable_orders(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.hotel_chargeable_orders(p_branch uuid) TO service_role;

-- ACL: FUNCTION hotel_checkin(p_stay uuid, p_guests jsonb)
REVOKE ALL ON FUNCTION public.hotel_checkin(p_stay uuid, p_guests jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_checkin(p_stay uuid, p_guests jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.hotel_checkin(p_stay uuid, p_guests jsonb) TO service_role;

-- ACL: FUNCTION hotel_checkout(p_stay uuid)
REVOKE ALL ON FUNCTION public.hotel_checkout(p_stay uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_checkout(p_stay uuid) TO authenticated;
GRANT ALL ON FUNCTION public.hotel_checkout(p_stay uuid) TO service_role;

-- ACL: FUNCTION hotel_deposit(p_stay uuid, p_method public.payment_method, p_amount numeric, p_uuid uuid)
REVOKE ALL ON FUNCTION public.hotel_deposit(p_stay uuid, p_method public.payment_method, p_amount numeric, p_uuid uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_deposit(p_stay uuid, p_method public.payment_method, p_amount numeric, p_uuid uuid) TO authenticated;
GRANT ALL ON FUNCTION public.hotel_deposit(p_stay uuid, p_method public.payment_method, p_amount numeric, p_uuid uuid) TO service_role;

-- ACL: FUNCTION hotel_deposit_total(p_stay uuid)
REVOKE ALL ON FUNCTION public.hotel_deposit_total(p_stay uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_deposit_total(p_stay uuid) TO service_role;

-- ACL: FUNCTION hotel_folio_balance(p_stay uuid)
REVOKE ALL ON FUNCTION public.hotel_folio_balance(p_stay uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_folio_balance(p_stay uuid) TO service_role;

-- ACL: FUNCTION hotel_folio_pay(p_stay uuid, p_method public.payment_method, p_amount numeric, p_uuid uuid)
REVOKE ALL ON FUNCTION public.hotel_folio_pay(p_stay uuid, p_method public.payment_method, p_amount numeric, p_uuid uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_folio_pay(p_stay uuid, p_method public.payment_method, p_amount numeric, p_uuid uuid) TO authenticated;
GRANT ALL ON FUNCTION public.hotel_folio_pay(p_stay uuid, p_method public.payment_method, p_amount numeric, p_uuid uuid) TO service_role;

-- ACL: FUNCTION hotel_guest_register(p_branch uuid, p_from date, p_to date, p_foreign_only boolean)
REVOKE ALL ON FUNCTION public.hotel_guest_register(p_branch uuid, p_from date, p_to date, p_foreign_only boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_guest_register(p_branch uuid, p_from date, p_to date, p_foreign_only boolean) TO authenticated;
GRANT ALL ON FUNCTION public.hotel_guest_register(p_branch uuid, p_from date, p_to date, p_foreign_only boolean) TO service_role;

-- ACL: FUNCTION hotel_offered_keys(p_role text)
REVOKE ALL ON FUNCTION public.hotel_offered_keys(p_role text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_offered_keys(p_role text) TO service_role;

-- ACL: FUNCTION hotel_perm_default(p_role text, p_key text)
REVOKE ALL ON FUNCTION public.hotel_perm_default(p_role text, p_key text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_perm_default(p_role text, p_key text) TO service_role;

-- ACL: FUNCTION hotel_perm_keys()
REVOKE ALL ON FUNCTION public.hotel_perm_keys() FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_perm_keys() TO service_role;

-- ACL: FUNCTION hotel_remove_charge(p_item uuid)
REVOKE ALL ON FUNCTION public.hotel_remove_charge(p_item uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_remove_charge(p_item uuid) TO authenticated;
GRANT ALL ON FUNCTION public.hotel_remove_charge(p_item uuid) TO service_role;

-- ACL: FUNCTION hotel_report(p_branch uuid, p_from date, p_to date)
REVOKE ALL ON FUNCTION public.hotel_report(p_branch uuid, p_from date, p_to date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_report(p_branch uuid, p_from date, p_to date) TO authenticated;
GRANT ALL ON FUNCTION public.hotel_report(p_branch uuid, p_from date, p_to date) TO service_role;

-- ACL: FUNCTION hotel_reserve(p_branch uuid, p_room uuid, p_arrival date, p_departure date, p_name text, p_phone text, p_adults integer, p_children integer, p_channel text, p_notes text, p_rate numeric, p_customer uuid)
REVOKE ALL ON FUNCTION public.hotel_reserve(p_branch uuid, p_room uuid, p_arrival date, p_departure date, p_name text, p_phone text, p_adults integer, p_children integer, p_channel text, p_notes text, p_rate numeric, p_customer uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_reserve(p_branch uuid, p_room uuid, p_arrival date, p_departure date, p_name text, p_phone text, p_adults integer, p_children integer, p_channel text, p_notes text, p_rate numeric, p_customer uuid) TO authenticated;
GRANT ALL ON FUNCTION public.hotel_reserve(p_branch uuid, p_room uuid, p_arrival date, p_departure date, p_name text, p_phone text, p_adults integer, p_children integer, p_channel text, p_notes text, p_rate numeric, p_customer uuid) TO service_role;

-- ACL: FUNCTION hotel_room_remove(p_id uuid)
REVOKE ALL ON FUNCTION public.hotel_room_remove(p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_room_remove(p_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.hotel_room_remove(p_id uuid) TO service_role;

-- ACL: FUNCTION hotel_room_save(p_id uuid, p_branch uuid, p_type uuid, p_number text, p_floor text)
REVOKE ALL ON FUNCTION public.hotel_room_save(p_id uuid, p_branch uuid, p_type uuid, p_number text, p_floor text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_room_save(p_id uuid, p_branch uuid, p_type uuid, p_number text, p_floor text) TO authenticated;
GRANT ALL ON FUNCTION public.hotel_room_save(p_id uuid, p_branch uuid, p_type uuid, p_number text, p_floor text) TO service_role;

-- ACL: FUNCTION hotel_room_status(p_room uuid, p_status text, p_note text)
REVOKE ALL ON FUNCTION public.hotel_room_status(p_room uuid, p_status text, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_room_status(p_room uuid, p_status text, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.hotel_room_status(p_room uuid, p_status text, p_note text) TO service_role;

-- ACL: FUNCTION hotel_room_type_remove(p_id uuid)
REVOKE ALL ON FUNCTION public.hotel_room_type_remove(p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_room_type_remove(p_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.hotel_room_type_remove(p_id uuid) TO service_role;

-- ACL: FUNCTION hotel_room_type_save(p_id uuid, p_branch uuid, p_name text, p_capacity integer, p_rate numeric)
REVOKE ALL ON FUNCTION public.hotel_room_type_save(p_id uuid, p_branch uuid, p_name text, p_capacity integer, p_rate numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_room_type_save(p_id uuid, p_branch uuid, p_name text, p_capacity integer, p_rate numeric) TO authenticated;
GRANT ALL ON FUNCTION public.hotel_room_type_save(p_id uuid, p_branch uuid, p_name text, p_capacity integer, p_rate numeric) TO service_role;

-- ACL: FUNCTION hotel_set_rate(p_stay uuid, p_rate numeric)
REVOKE ALL ON FUNCTION public.hotel_set_rate(p_stay uuid, p_rate numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_set_rate(p_stay uuid, p_rate numeric) TO authenticated;
GRANT ALL ON FUNCTION public.hotel_set_rate(p_stay uuid, p_rate numeric) TO service_role;

-- ACL: FUNCTION hotel_setup(p_branch uuid)
REVOKE ALL ON FUNCTION public.hotel_setup(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_setup(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.hotel_setup(p_branch uuid) TO service_role;

-- ACL: FUNCTION hotel_stay_detail(p_stay uuid)
REVOKE ALL ON FUNCTION public.hotel_stay_detail(p_stay uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_stay_detail(p_stay uuid) TO authenticated;
GRANT ALL ON FUNCTION public.hotel_stay_detail(p_stay uuid) TO service_role;

-- ACL: FUNCTION hotel_stay_update(p_stay uuid, p_room uuid, p_arrival date, p_departure date, p_adults integer, p_children integer, p_notes text)
REVOKE ALL ON FUNCTION public.hotel_stay_update(p_stay uuid, p_room uuid, p_arrival date, p_departure date, p_adults integer, p_children integer, p_notes text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_stay_update(p_stay uuid, p_room uuid, p_arrival date, p_departure date, p_adults integer, p_children integer, p_notes text) TO authenticated;
GRANT ALL ON FUNCTION public.hotel_stay_update(p_stay uuid, p_room uuid, p_arrival date, p_departure date, p_adults integer, p_children integer, p_notes text) TO service_role;

-- ACL: FUNCTION hotel_today(p_branch uuid)
REVOKE ALL ON FUNCTION public.hotel_today(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_today(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.hotel_today(p_branch uuid) TO service_role;

-- ACL: FUNCTION hotel_uncharge_order(p_stay uuid, p_order uuid)
REVOKE ALL ON FUNCTION public.hotel_uncharge_order(p_stay uuid, p_order uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.hotel_uncharge_order(p_stay uuid, p_order uuid) TO authenticated;
GRANT ALL ON FUNCTION public.hotel_uncharge_order(p_stay uuid, p_order uuid) TO service_role;

-- ACL: FUNCTION mb_agreement_remove(p_id uuid)
REVOKE ALL ON FUNCTION public.mb_agreement_remove(p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_agreement_remove(p_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.mb_agreement_remove(p_id uuid) TO service_role;

-- ACL: FUNCTION mb_agreement_save(p_id uuid, p_branch uuid, p_name text, p_discount numeric)
REVOKE ALL ON FUNCTION public.mb_agreement_save(p_id uuid, p_branch uuid, p_name text, p_discount numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_agreement_save(p_id uuid, p_branch uuid, p_name text, p_discount numeric) TO authenticated;
GRANT ALL ON FUNCTION public.mb_agreement_save(p_id uuid, p_branch uuid, p_name text, p_discount numeric) TO service_role;

-- ACL: FUNCTION mb_alert_done(p_membership uuid, p_kind text)
REVOKE ALL ON FUNCTION public.mb_alert_done(p_membership uuid, p_kind text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_alert_done(p_membership uuid, p_kind text) TO authenticated;
GRANT ALL ON FUNCTION public.mb_alert_done(p_membership uuid, p_kind text) TO service_role;

-- ACL: FUNCTION mb_alerts(p_branch uuid, p_expiring integer, p_inactive integer)
REVOKE ALL ON FUNCTION public.mb_alerts(p_branch uuid, p_expiring integer, p_inactive integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_alerts(p_branch uuid, p_expiring integer, p_inactive integer) TO authenticated;
GRANT ALL ON FUNCTION public.mb_alerts(p_branch uuid, p_expiring integer, p_inactive integer) TO service_role;

-- ACL: FUNCTION mb_attendance_save(p_group uuid, p_date date, p_marks jsonb)
REVOKE ALL ON FUNCTION public.mb_attendance_save(p_group uuid, p_date date, p_marks jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_attendance_save(p_group uuid, p_date date, p_marks jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.mb_attendance_save(p_group uuid, p_date date, p_marks jsonb) TO service_role;

-- ACL: FUNCTION mb_book(p_group uuid, p_date date, p_membership uuid)
REVOKE ALL ON FUNCTION public.mb_book(p_group uuid, p_date date, p_membership uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_book(p_group uuid, p_date date, p_membership uuid) TO authenticated;
GRANT ALL ON FUNCTION public.mb_book(p_group uuid, p_date date, p_membership uuid) TO service_role;

-- ACL: FUNCTION mb_book_cancel(p_booking uuid)
REVOKE ALL ON FUNCTION public.mb_book_cancel(p_booking uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_book_cancel(p_booking uuid) TO authenticated;
GRANT ALL ON FUNCTION public.mb_book_cancel(p_booking uuid) TO service_role;

-- ACL: FUNCTION mb_branches()
REVOKE ALL ON FUNCTION public.mb_branches() FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_branches() TO authenticated;
GRANT ALL ON FUNCTION public.mb_branches() TO service_role;

-- ACL: FUNCTION mb_cancel(p_membership uuid, p_reason text)
REVOKE ALL ON FUNCTION public.mb_cancel(p_membership uuid, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_cancel(p_membership uuid, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION public.mb_cancel(p_membership uuid, p_reason text) TO service_role;

-- ACL: FUNCTION mb_card_issue(p_membership uuid, p_new boolean)
REVOKE ALL ON FUNCTION public.mb_card_issue(p_membership uuid, p_new boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_card_issue(p_membership uuid, p_new boolean) TO authenticated;
GRANT ALL ON FUNCTION public.mb_card_issue(p_membership uuid, p_new boolean) TO service_role;

-- ACL: FUNCTION mb_certificate(p_membership uuid)
REVOKE ALL ON FUNCTION public.mb_certificate(p_membership uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_certificate(p_membership uuid) TO authenticated;
GRANT ALL ON FUNCTION public.mb_certificate(p_membership uuid) TO service_role;

-- ACL: FUNCTION mb_certify(p_membership uuid, p_final numeric)
REVOKE ALL ON FUNCTION public.mb_certify(p_membership uuid, p_final numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_certify(p_membership uuid, p_final numeric) TO authenticated;
GRANT ALL ON FUNCTION public.mb_certify(p_membership uuid, p_final numeric) TO service_role;

-- ACL: FUNCTION mb_change_plan(p_membership uuid, p_plan uuid)
REVOKE ALL ON FUNCTION public.mb_change_plan(p_membership uuid, p_plan uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_change_plan(p_membership uuid, p_plan uuid) TO authenticated;
GRANT ALL ON FUNCTION public.mb_change_plan(p_membership uuid, p_plan uuid) TO service_role;

-- ACL: FUNCTION mb_checkin(p_membership uuid)
REVOKE ALL ON FUNCTION public.mb_checkin(p_membership uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_checkin(p_membership uuid) TO authenticated;
GRANT ALL ON FUNCTION public.mb_checkin(p_membership uuid) TO service_role;

-- ACL: FUNCTION mb_commissions(p_branch uuid, p_from date, p_to date)
REVOKE ALL ON FUNCTION public.mb_commissions(p_branch uuid, p_from date, p_to date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_commissions(p_branch uuid, p_from date, p_to date) TO authenticated;
GRANT ALL ON FUNCTION public.mb_commissions(p_branch uuid, p_from date, p_to date) TO service_role;

-- ACL: FUNCTION mb_consent_get(p_membership uuid)
REVOKE ALL ON FUNCTION public.mb_consent_get(p_membership uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_consent_get(p_membership uuid) TO authenticated;
GRANT ALL ON FUNCTION public.mb_consent_get(p_membership uuid) TO service_role;

-- ACL: FUNCTION mb_consent_sign(p_membership uuid, p_signer text, p_health jsonb, p_health_note text, p_signature text, p_birth date)
REVOKE ALL ON FUNCTION public.mb_consent_sign(p_membership uuid, p_signer text, p_health jsonb, p_health_note text, p_signature text, p_birth date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_consent_sign(p_membership uuid, p_signer text, p_health jsonb, p_health_note text, p_signature text, p_birth date) TO authenticated;
GRANT ALL ON FUNCTION public.mb_consent_sign(p_membership uuid, p_signer text, p_health jsonb, p_health_note text, p_signature text, p_birth date) TO service_role;

-- ACL: FUNCTION mb_debt(p_membership uuid)
REVOKE ALL ON FUNCTION public.mb_debt(p_membership uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_debt(p_membership uuid) TO service_role;

-- ACL: FUNCTION mb_debtors(p_branch uuid)
REVOKE ALL ON FUNCTION public.mb_debtors(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_debtors(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.mb_debtors(p_branch uuid) TO service_role;

-- ACL: FUNCTION mb_family_add(p_membership uuid, p_name text, p_phone text, p_doc text, p_birth date)
REVOKE ALL ON FUNCTION public.mb_family_add(p_membership uuid, p_name text, p_phone text, p_doc text, p_birth date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_family_add(p_membership uuid, p_name text, p_phone text, p_doc text, p_birth date) TO authenticated;
GRANT ALL ON FUNCTION public.mb_family_add(p_membership uuid, p_name text, p_phone text, p_doc text, p_birth date) TO service_role;

-- ACL: FUNCTION mb_family_remove(p_membership uuid)
REVOKE ALL ON FUNCTION public.mb_family_remove(p_membership uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_family_remove(p_membership uuid) TO authenticated;
GRANT ALL ON FUNCTION public.mb_family_remove(p_membership uuid) TO service_role;

-- ACL: FUNCTION mb_freeze(p_membership uuid, p_until date, p_note text)
REVOKE ALL ON FUNCTION public.mb_freeze(p_membership uuid, p_until date, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_freeze(p_membership uuid, p_until date, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.mb_freeze(p_membership uuid, p_until date, p_note text) TO service_role;

-- ACL: FUNCTION mb_grade_remove(p_grade uuid)
REVOKE ALL ON FUNCTION public.mb_grade_remove(p_grade uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_grade_remove(p_grade uuid) TO authenticated;
GRANT ALL ON FUNCTION public.mb_grade_remove(p_grade uuid) TO service_role;

-- ACL: FUNCTION mb_grade_save(p_membership uuid, p_label text, p_score numeric, p_max numeric)
REVOKE ALL ON FUNCTION public.mb_grade_save(p_membership uuid, p_label text, p_score numeric, p_max numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_grade_save(p_membership uuid, p_label text, p_score numeric, p_max numeric) TO authenticated;
GRANT ALL ON FUNCTION public.mb_grade_save(p_membership uuid, p_label text, p_score numeric, p_max numeric) TO service_role;

-- ACL: FUNCTION mb_group_remove(p_id uuid)
REVOKE ALL ON FUNCTION public.mb_group_remove(p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_group_remove(p_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.mb_group_remove(p_id uuid) TO service_role;

-- ACL: FUNCTION mb_group_save(p_id uuid, p_branch uuid, p_name text, p_plan uuid, p_staff uuid, p_capacity integer, p_weekdays smallint[], p_start time without time zone, p_end time without time zone, p_starts_on date, p_ends_on date, p_cancel_hours integer, p_penalty_days integer, p_pay_per_class numeric)
REVOKE ALL ON FUNCTION public.mb_group_save(p_id uuid, p_branch uuid, p_name text, p_plan uuid, p_staff uuid, p_capacity integer, p_weekdays smallint[], p_start time without time zone, p_end time without time zone, p_starts_on date, p_ends_on date, p_cancel_hours integer, p_penalty_days integer, p_pay_per_class numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_group_save(p_id uuid, p_branch uuid, p_name text, p_plan uuid, p_staff uuid, p_capacity integer, p_weekdays smallint[], p_start time without time zone, p_end time without time zone, p_starts_on date, p_ends_on date, p_cancel_hours integer, p_penalty_days integer, p_pay_per_class numeric) TO authenticated;
GRANT ALL ON FUNCTION public.mb_group_save(p_id uuid, p_branch uuid, p_name text, p_plan uuid, p_staff uuid, p_capacity integer, p_weekdays smallint[], p_start time without time zone, p_end time without time zone, p_starts_on date, p_ends_on date, p_cancel_hours integer, p_penalty_days integer, p_pay_per_class numeric) TO service_role;

-- ACL: FUNCTION mb_issue_dues(p_branch uuid, p_until date)
REVOKE ALL ON FUNCTION public.mb_issue_dues(p_branch uuid, p_until date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_issue_dues(p_branch uuid, p_until date) TO authenticated;
GRANT ALL ON FUNCTION public.mb_issue_dues(p_branch uuid, p_until date) TO service_role;

-- ACL: FUNCTION mb_kiosk(p_branch uuid, p_doc text)
REVOKE ALL ON FUNCTION public.mb_kiosk(p_branch uuid, p_doc text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_kiosk(p_branch uuid, p_doc text) TO authenticated;
GRANT ALL ON FUNCTION public.mb_kiosk(p_branch uuid, p_doc text) TO service_role;

-- ACL: FUNCTION mb_member_detail(p_membership uuid)
REVOKE ALL ON FUNCTION public.mb_member_detail(p_membership uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_member_detail(p_membership uuid) TO authenticated;
GRANT ALL ON FUNCTION public.mb_member_detail(p_membership uuid) TO service_role;

-- ACL: FUNCTION mb_members(p_branch uuid, p_q text, p_state text)
REVOKE ALL ON FUNCTION public.mb_members(p_branch uuid, p_q text, p_state text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_members(p_branch uuid, p_q text, p_state text) TO authenticated;
GRANT ALL ON FUNCTION public.mb_members(p_branch uuid, p_q text, p_state text) TO service_role;

-- ACL: FUNCTION mb_penalty_waive(p_penalty uuid, p_note text)
REVOKE ALL ON FUNCTION public.mb_penalty_waive(p_penalty uuid, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_penalty_waive(p_penalty uuid, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.mb_penalty_waive(p_penalty uuid, p_note text) TO service_role;

-- ACL: FUNCTION mb_plan_remove(p_id uuid)
REVOKE ALL ON FUNCTION public.mb_plan_remove(p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_plan_remove(p_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.mb_plan_remove(p_id uuid) TO service_role;

-- ACL: FUNCTION mb_plan_save(p_id uuid, p_branch uuid, p_name text, p_kind text, p_period_days integer, p_sessions integer, p_price numeric, p_enrollment_fee numeric, p_periods integer, p_requires_group boolean, p_trial boolean, p_personal boolean, p_commission_pct numeric, p_seats integer)
REVOKE ALL ON FUNCTION public.mb_plan_save(p_id uuid, p_branch uuid, p_name text, p_kind text, p_period_days integer, p_sessions integer, p_price numeric, p_enrollment_fee numeric, p_periods integer, p_requires_group boolean, p_trial boolean, p_personal boolean, p_commission_pct numeric, p_seats integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_plan_save(p_id uuid, p_branch uuid, p_name text, p_kind text, p_period_days integer, p_sessions integer, p_price numeric, p_enrollment_fee numeric, p_periods integer, p_requires_group boolean, p_trial boolean, p_personal boolean, p_commission_pct numeric, p_seats integer) TO authenticated;
GRANT ALL ON FUNCTION public.mb_plan_save(p_id uuid, p_branch uuid, p_name text, p_kind text, p_period_days integer, p_sessions integer, p_price numeric, p_enrollment_fee numeric, p_periods integer, p_requires_group boolean, p_trial boolean, p_personal boolean, p_commission_pct numeric, p_seats integer) TO service_role;

-- ACL: FUNCTION mb_progress_remove(p_id uuid)
REVOKE ALL ON FUNCTION public.mb_progress_remove(p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_progress_remove(p_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.mb_progress_remove(p_id uuid) TO service_role;

-- ACL: FUNCTION mb_progress_save(p_membership uuid, p_weight numeric, p_body_fat numeric, p_muscle numeric, p_waist numeric, p_goal text, p_note text)
REVOKE ALL ON FUNCTION public.mb_progress_save(p_membership uuid, p_weight numeric, p_body_fat numeric, p_muscle numeric, p_waist numeric, p_goal text, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_progress_save(p_membership uuid, p_weight numeric, p_body_fat numeric, p_muscle numeric, p_waist numeric, p_goal text, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.mb_progress_save(p_membership uuid, p_weight numeric, p_body_fat numeric, p_muscle numeric, p_waist numeric, p_goal text, p_note text) TO service_role;

-- ACL: FUNCTION mb_renew(p_membership uuid)
REVOKE ALL ON FUNCTION public.mb_renew(p_membership uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_renew(p_membership uuid) TO authenticated;
GRANT ALL ON FUNCTION public.mb_renew(p_membership uuid) TO service_role;

-- ACL: FUNCTION mb_report(p_branch uuid, p_from date, p_to date)
REVOKE ALL ON FUNCTION public.mb_report(p_branch uuid, p_from date, p_to date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_report(p_branch uuid, p_from date, p_to date) TO authenticated;
GRANT ALL ON FUNCTION public.mb_report(p_branch uuid, p_from date, p_to date) TO service_role;

-- ACL: FUNCTION mb_roster(p_group uuid, p_date date)
REVOKE ALL ON FUNCTION public.mb_roster(p_group uuid, p_date date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_roster(p_group uuid, p_date date) TO authenticated;
GRANT ALL ON FUNCTION public.mb_roster(p_group uuid, p_date date) TO service_role;

-- ACL: FUNCTION mb_schedule(p_branch uuid, p_from date, p_days integer)
REVOKE ALL ON FUNCTION public.mb_schedule(p_branch uuid, p_from date, p_days integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_schedule(p_branch uuid, p_from date, p_days integer) TO authenticated;
GRANT ALL ON FUNCTION public.mb_schedule(p_branch uuid, p_from date, p_days integer) TO service_role;

-- ACL: FUNCTION mb_sell(p_branch uuid, p_plan uuid, p_group uuid, p_starts date, p_name text, p_phone text, p_doc text, p_customer uuid, p_price numeric, p_trainer uuid, p_agreement uuid, p_birth date)
REVOKE ALL ON FUNCTION public.mb_sell(p_branch uuid, p_plan uuid, p_group uuid, p_starts date, p_name text, p_phone text, p_doc text, p_customer uuid, p_price numeric, p_trainer uuid, p_agreement uuid, p_birth date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_sell(p_branch uuid, p_plan uuid, p_group uuid, p_starts date, p_name text, p_phone text, p_doc text, p_customer uuid, p_price numeric, p_trainer uuid, p_agreement uuid, p_birth date) TO authenticated;
GRANT ALL ON FUNCTION public.mb_sell(p_branch uuid, p_plan uuid, p_group uuid, p_starts date, p_name text, p_phone text, p_doc text, p_customer uuid, p_price numeric, p_trainer uuid, p_agreement uuid, p_birth date) TO service_role;

-- ACL: FUNCTION mb_settings_save(p_branch uuid, p_consent_text text, p_consent_required boolean)
REVOKE ALL ON FUNCTION public.mb_settings_save(p_branch uuid, p_consent_text text, p_consent_required boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_settings_save(p_branch uuid, p_consent_text text, p_consent_required boolean) TO authenticated;
GRANT ALL ON FUNCTION public.mb_settings_save(p_branch uuid, p_consent_text text, p_consent_required boolean) TO service_role;

-- ACL: FUNCTION mb_setup(p_branch uuid)
REVOKE ALL ON FUNCTION public.mb_setup(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_setup(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.mb_setup(p_branch uuid) TO service_role;

-- ACL: FUNCTION mb_state(m public.mb_memberships, p_day date)
REVOKE ALL ON FUNCTION public.mb_state(m public.mb_memberships, p_day date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_state(m public.mb_memberships, p_day date) TO service_role;

-- ACL: FUNCTION mb_trainer_set(p_membership uuid, p_trainer uuid)
REVOKE ALL ON FUNCTION public.mb_trainer_set(p_membership uuid, p_trainer uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_trainer_set(p_membership uuid, p_trainer uuid) TO authenticated;
GRANT ALL ON FUNCTION public.mb_trainer_set(p_membership uuid, p_trainer uuid) TO service_role;

-- ACL: FUNCTION mb_training_log(p_membership uuid, p_note text)
REVOKE ALL ON FUNCTION public.mb_training_log(p_membership uuid, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_training_log(p_membership uuid, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.mb_training_log(p_membership uuid, p_note text) TO service_role;

-- ACL: FUNCTION mb_training_undo(p_training uuid)
REVOKE ALL ON FUNCTION public.mb_training_undo(p_training uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_training_undo(p_training uuid) TO authenticated;
GRANT ALL ON FUNCTION public.mb_training_undo(p_training uuid) TO service_role;

-- ACL: FUNCTION mb_unfreeze(p_membership uuid)
REVOKE ALL ON FUNCTION public.mb_unfreeze(p_membership uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_unfreeze(p_membership uuid) TO authenticated;
GRANT ALL ON FUNCTION public.mb_unfreeze(p_membership uuid) TO service_role;

-- ACL: FUNCTION mb_waitlist_join(p_group uuid, p_date date, p_membership uuid)
REVOKE ALL ON FUNCTION public.mb_waitlist_join(p_group uuid, p_date date, p_membership uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_waitlist_join(p_group uuid, p_date date, p_membership uuid) TO authenticated;
GRANT ALL ON FUNCTION public.mb_waitlist_join(p_group uuid, p_date date, p_membership uuid) TO service_role;

-- ACL: FUNCTION mb_waitlist_leave(p_entry uuid)
REVOKE ALL ON FUNCTION public.mb_waitlist_leave(p_entry uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.mb_waitlist_leave(p_entry uuid) TO authenticated;
GRANT ALL ON FUNCTION public.mb_waitlist_leave(p_entry uuid) TO service_role;

-- ACL: FUNCTION members_offered_keys(p_role text)
REVOKE ALL ON FUNCTION public.members_offered_keys(p_role text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.members_offered_keys(p_role text) TO service_role;

-- ACL: FUNCTION members_perm_default(p_role text, p_key text)
REVOKE ALL ON FUNCTION public.members_perm_default(p_role text, p_key text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.members_perm_default(p_role text, p_key text) TO service_role;

-- ACL: FUNCTION members_perm_keys()
REVOKE ALL ON FUNCTION public.members_perm_keys() FROM PUBLIC;
GRANT ALL ON FUNCTION public.members_perm_keys() TO service_role;

-- ACL: FUNCTION my_open_shift()
REVOKE ALL ON FUNCTION public.my_open_shift() FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_open_shift() TO authenticated;
GRANT ALL ON FUNCTION public.my_open_shift() TO service_role;

-- ACL: FUNCTION my_platform_notices()
REVOKE ALL ON FUNCTION public.my_platform_notices() FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_platform_notices() TO authenticated;
GRANT ALL ON FUNCTION public.my_platform_notices() TO service_role;

-- ACL: FUNCTION my_platform_notices_read()
REVOKE ALL ON FUNCTION public.my_platform_notices_read() FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_platform_notices_read() TO authenticated;
GRANT ALL ON FUNCTION public.my_platform_notices_read() TO service_role;

-- ACL: FUNCTION my_workshop_profile()
REVOKE ALL ON FUNCTION public.my_workshop_profile() FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_workshop_profile() TO authenticated;
GRANT ALL ON FUNCTION public.my_workshop_profile() TO service_role;

-- ACL: FUNCTION next_receipt_no(p_company uuid, p_kind text)
REVOKE ALL ON FUNCTION public.next_receipt_no(p_company uuid, p_kind text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.next_receipt_no(p_company uuid, p_kind text) TO service_role;

-- ACL: FUNCTION pharmacy_offered_keys(p_role text)
REVOKE ALL ON FUNCTION public.pharmacy_offered_keys(p_role text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.pharmacy_offered_keys(p_role text) TO service_role;

-- ACL: FUNCTION pharmacy_perm_keys()
REVOKE ALL ON FUNCTION public.pharmacy_perm_keys() FROM PUBLIC;
GRANT ALL ON FUNCTION public.pharmacy_perm_keys() TO service_role;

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

-- ACL: FUNCTION quote_receipt_data(p_quote uuid)
REVOKE ALL ON FUNCTION public.quote_receipt_data(p_quote uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.quote_receipt_data(p_quote uuid) TO authenticated;
GRANT ALL ON FUNCTION public.quote_receipt_data(p_quote uuid) TO service_role;

-- ACL: FUNCTION quotes_list(p_branch uuid)
REVOKE ALL ON FUNCTION public.quotes_list(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.quotes_list(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.quotes_list(p_branch uuid) TO service_role;

-- ACL: FUNCTION retail_offered_keys(p_role text)
REVOKE ALL ON FUNCTION public.retail_offered_keys(p_role text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.retail_offered_keys(p_role text) TO service_role;

-- ACL: FUNCTION retail_perm_keys()
REVOKE ALL ON FUNCTION public.retail_perm_keys() FROM PUBLIC;
GRANT ALL ON FUNCTION public.retail_perm_keys() TO service_role;

-- ACL: FUNCTION save_quote(p_branch uuid, p_items jsonb, p_customer uuid, p_valid_days integer, p_notes text)
REVOKE ALL ON FUNCTION public.save_quote(p_branch uuid, p_items jsonb, p_customer uuid, p_valid_days integer, p_notes text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.save_quote(p_branch uuid, p_items jsonb, p_customer uuid, p_valid_days integer, p_notes text) TO authenticated;
GRANT ALL ON FUNCTION public.save_quote(p_branch uuid, p_items jsonb, p_customer uuid, p_valid_days integer, p_notes text) TO service_role;

-- ACL: FUNCTION set_company_invoicing(p_company uuid, p_on boolean)
REVOKE ALL ON FUNCTION public.set_company_invoicing(p_company uuid, p_on boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_company_invoicing(p_company uuid, p_on boolean) TO authenticated;
GRANT ALL ON FUNCTION public.set_company_invoicing(p_company uuid, p_on boolean) TO service_role;

-- ACL: FUNCTION set_company_unclaimed(p_company uuid, p_notice_days integer, p_limit_days integer, p_final_days integer, p_storage_fee numeric)
REVOKE ALL ON FUNCTION public.set_company_unclaimed(p_company uuid, p_notice_days integer, p_limit_days integer, p_final_days integer, p_storage_fee numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_company_unclaimed(p_company uuid, p_notice_days integer, p_limit_days integer, p_final_days integer, p_storage_fee numeric) TO authenticated;
GRANT ALL ON FUNCTION public.set_company_unclaimed(p_company uuid, p_notice_days integer, p_limit_days integer, p_final_days integer, p_storage_fee numeric) TO service_role;

-- ACL: FUNCTION set_order_receipt_no()
REVOKE ALL ON FUNCTION public.set_order_receipt_no() FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_order_receipt_no() TO service_role;

-- ACL: FUNCTION set_payment_receipt_no()
REVOKE ALL ON FUNCTION public.set_payment_receipt_no() FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_payment_receipt_no() TO service_role;

-- ACL: FUNCTION subscription_receipt_data(p_event uuid)
REVOKE ALL ON FUNCTION public.subscription_receipt_data(p_event uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.subscription_receipt_data(p_event uuid) TO authenticated;
GRANT ALL ON FUNCTION public.subscription_receipt_data(p_event uuid) TO service_role;

-- ACL: FUNCTION subscription_receipt_no()
REVOKE ALL ON FUNCTION public.subscription_receipt_no() FROM PUBLIC;
GRANT ALL ON FUNCTION public.subscription_receipt_no() TO service_role;

-- ACL: FUNCTION transport_branches()
REVOKE ALL ON FUNCTION public.transport_branches() FROM PUBLIC;
GRANT ALL ON FUNCTION public.transport_branches() TO authenticated;
GRANT ALL ON FUNCTION public.transport_branches() TO service_role;

-- ACL: FUNCTION transport_form(p_branch uuid)
REVOKE ALL ON FUNCTION public.transport_form(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.transport_form(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.transport_form(p_branch uuid) TO service_role;

-- ACL: FUNCTION transport_offered_keys(p_role text)
REVOKE ALL ON FUNCTION public.transport_offered_keys(p_role text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.transport_offered_keys(p_role text) TO service_role;

-- ACL: FUNCTION transport_perm_keys()
REVOKE ALL ON FUNCTION public.transport_perm_keys() FROM PUBLIC;
GRANT ALL ON FUNCTION public.transport_perm_keys() TO service_role;

-- ACL: FUNCTION transport_shipment_create(p_branch uuid, p_shipment jsonb, p_uuid uuid, p_customer uuid, p_pay_method public.payment_method, p_shift uuid, p_pay_uuid uuid, p_credit jsonb)
REVOKE ALL ON FUNCTION public.transport_shipment_create(p_branch uuid, p_shipment jsonb, p_uuid uuid, p_customer uuid, p_pay_method public.payment_method, p_shift uuid, p_pay_uuid uuid, p_credit jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.transport_shipment_create(p_branch uuid, p_shipment jsonb, p_uuid uuid, p_customer uuid, p_pay_method public.payment_method, p_shift uuid, p_pay_uuid uuid, p_credit jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.transport_shipment_create(p_branch uuid, p_shipment jsonb, p_uuid uuid, p_customer uuid, p_pay_method public.payment_method, p_shift uuid, p_pay_uuid uuid, p_credit jsonb) TO service_role;

-- ACL: FUNCTION units_list(p_branch uuid, p_search text)
REVOKE ALL ON FUNCTION public.units_list(p_branch uuid, p_search text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.units_list(p_branch uuid, p_search text) TO authenticated;
GRANT ALL ON FUNCTION public.units_list(p_branch uuid, p_search text) TO service_role;

-- ACL: FUNCTION units_product_setup(p_branch uuid, p_product uuid, p_serialized boolean, p_warranty_days integer)
REVOKE ALL ON FUNCTION public.units_product_setup(p_branch uuid, p_product uuid, p_serialized boolean, p_warranty_days integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.units_product_setup(p_branch uuid, p_product uuid, p_serialized boolean, p_warranty_days integer) TO authenticated;
GRANT ALL ON FUNCTION public.units_product_setup(p_branch uuid, p_product uuid, p_serialized boolean, p_warranty_days integer) TO service_role;

-- ACL: FUNCTION units_receive(p_branch uuid, p_product uuid, p_identifiers text[], p_cost numeric, p_condition text, p_color text)
REVOKE ALL ON FUNCTION public.units_receive(p_branch uuid, p_product uuid, p_identifiers text[], p_cost numeric, p_condition text, p_color text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.units_receive(p_branch uuid, p_product uuid, p_identifiers text[], p_cost numeric, p_condition text, p_color text) TO authenticated;
GRANT ALL ON FUNCTION public.units_receive(p_branch uuid, p_product uuid, p_identifiers text[], p_cost numeric, p_condition text, p_color text) TO service_role;

-- ACL: FUNCTION usd_rate(p_currency text)
REVOKE ALL ON FUNCTION public.usd_rate(p_currency text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.usd_rate(p_currency text) TO authenticated;
GRANT ALL ON FUNCTION public.usd_rate(p_currency text) TO service_role;

-- ACL: FUNCTION used_purchase(p_branch uuid, p_seller uuid, p_product uuid, p_identifier text, p_identifier2 text, p_condition text, p_color text, p_att text, p_doc_front text, p_doc_back text, p_seller_photo text, p_consent boolean, p_tests jsonb, p_notes text, p_price numeric, p_method public.payment_method)
REVOKE ALL ON FUNCTION public.used_purchase(p_branch uuid, p_seller uuid, p_product uuid, p_identifier text, p_identifier2 text, p_condition text, p_color text, p_att text, p_doc_front text, p_doc_back text, p_seller_photo text, p_consent boolean, p_tests jsonb, p_notes text, p_price numeric, p_method public.payment_method) FROM PUBLIC;
GRANT ALL ON FUNCTION public.used_purchase(p_branch uuid, p_seller uuid, p_product uuid, p_identifier text, p_identifier2 text, p_condition text, p_color text, p_att text, p_doc_front text, p_doc_back text, p_seller_photo text, p_consent boolean, p_tests jsonb, p_notes text, p_price numeric, p_method public.payment_method) TO authenticated;
GRANT ALL ON FUNCTION public.used_purchase(p_branch uuid, p_seller uuid, p_product uuid, p_identifier text, p_identifier2 text, p_condition text, p_color text, p_att text, p_doc_front text, p_doc_back text, p_seller_photo text, p_consent boolean, p_tests jsonb, p_notes text, p_price numeric, p_method public.payment_method) TO service_role;

-- ACL: FUNCTION used_seller(p_branch uuid, p_name text, p_tax_id text, p_phone text)
REVOKE ALL ON FUNCTION public.used_seller(p_branch uuid, p_name text, p_tax_id text, p_phone text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.used_seller(p_branch uuid, p_name text, p_tax_id text, p_phone text) TO authenticated;
GRANT ALL ON FUNCTION public.used_seller(p_branch uuid, p_name text, p_tax_id text, p_phone text) TO service_role;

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

-- ACL: TABLE dispensations
GRANT ALL ON TABLE public.dispensations TO authenticated;
GRANT ALL ON TABLE public.dispensations TO service_role;

-- ACL: TABLE hotel_guests
GRANT ALL ON TABLE public.hotel_guests TO authenticated;
GRANT ALL ON TABLE public.hotel_guests TO service_role;

-- ACL: TABLE hotel_room_types
GRANT ALL ON TABLE public.hotel_room_types TO authenticated;
GRANT ALL ON TABLE public.hotel_room_types TO service_role;

-- ACL: TABLE hotel_stay_deposits
GRANT ALL ON TABLE public.hotel_stay_deposits TO authenticated;
GRANT ALL ON TABLE public.hotel_stay_deposits TO service_role;

-- ACL: TABLE hotel_stay_orders
GRANT ALL ON TABLE public.hotel_stay_orders TO authenticated;
GRANT ALL ON TABLE public.hotel_stay_orders TO service_role;

-- ACL: TABLE mb_agreements
GRANT ALL ON TABLE public.mb_agreements TO authenticated;
GRANT ALL ON TABLE public.mb_agreements TO service_role;

-- ACL: TABLE mb_attendance
GRANT ALL ON TABLE public.mb_attendance TO authenticated;
GRANT ALL ON TABLE public.mb_attendance TO service_role;

-- ACL: TABLE mb_bookings
GRANT ALL ON TABLE public.mb_bookings TO authenticated;
GRANT ALL ON TABLE public.mb_bookings TO service_role;

-- ACL: TABLE mb_checkins
GRANT ALL ON TABLE public.mb_checkins TO authenticated;
GRANT ALL ON TABLE public.mb_checkins TO service_role;

-- ACL: TABLE mb_consents
GRANT ALL ON TABLE public.mb_consents TO authenticated;
GRANT ALL ON TABLE public.mb_consents TO service_role;

-- ACL: TABLE mb_contacts
GRANT ALL ON TABLE public.mb_contacts TO authenticated;
GRANT ALL ON TABLE public.mb_contacts TO service_role;

-- ACL: TABLE mb_dues
GRANT ALL ON TABLE public.mb_dues TO authenticated;
GRANT ALL ON TABLE public.mb_dues TO service_role;

-- ACL: TABLE mb_grades
GRANT ALL ON TABLE public.mb_grades TO authenticated;
GRANT ALL ON TABLE public.mb_grades TO service_role;

-- ACL: TABLE mb_penalties
GRANT ALL ON TABLE public.mb_penalties TO authenticated;
GRANT ALL ON TABLE public.mb_penalties TO service_role;

-- ACL: TABLE mb_people
GRANT ALL ON TABLE public.mb_people TO authenticated;
GRANT ALL ON TABLE public.mb_people TO service_role;

-- ACL: TABLE mb_plan_changes
GRANT ALL ON TABLE public.mb_plan_changes TO authenticated;
GRANT ALL ON TABLE public.mb_plan_changes TO service_role;

-- ACL: TABLE mb_plans
GRANT ALL ON TABLE public.mb_plans TO authenticated;
GRANT ALL ON TABLE public.mb_plans TO service_role;

-- ACL: TABLE mb_progress
GRANT ALL ON TABLE public.mb_progress TO authenticated;
GRANT ALL ON TABLE public.mb_progress TO service_role;

-- ACL: TABLE mb_settings
GRANT ALL ON TABLE public.mb_settings TO authenticated;
GRANT ALL ON TABLE public.mb_settings TO service_role;

-- ACL: TABLE mb_training
GRANT ALL ON TABLE public.mb_training TO authenticated;
GRANT ALL ON TABLE public.mb_training TO service_role;

-- ACL: TABLE mb_waitlist
GRANT ALL ON TABLE public.mb_waitlist TO authenticated;
GRANT ALL ON TABLE public.mb_waitlist TO service_role;

-- ACL: TABLE quote_items
GRANT ALL ON TABLE public.quote_items TO authenticated;
GRANT ALL ON TABLE public.quote_items TO service_role;

-- ACL: TABLE quotes
GRANT ALL ON TABLE public.quotes TO authenticated;
GRANT ALL ON TABLE public.quotes TO service_role;

-- ACL: TABLE receipt_counters
GRANT ALL ON TABLE public.receipt_counters TO service_role;

-- ACL: TABLE sale_units
GRANT ALL ON TABLE public.sale_units TO service_role;

-- ACL: TABLE shipments
GRANT ALL ON TABLE public.shipments TO authenticated;
GRANT ALL ON TABLE public.shipments TO service_role;

-- ACL: SEQUENCE subscription_receipt_seq
GRANT ALL ON SEQUENCE public.subscription_receipt_seq TO authenticated;
GRANT ALL ON SEQUENCE public.subscription_receipt_seq TO service_role;

-- ACL: TABLE subscription_voids
GRANT ALL ON TABLE public.subscription_voids TO authenticated;
GRANT ALL ON TABLE public.subscription_voids TO service_role;

-- ACL: TABLE used_purchases
GRANT ALL ON TABLE public.used_purchases TO service_role;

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

-- COMMENT: TABLE subscription_voids
COMMENT ON TABLE public.subscription_voids IS 'Pagos anulados. Tabla de la plataforma: sin regla de solo lectura de la cuenta (como subscription_events).';
