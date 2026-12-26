-- Plataforma Veltrix: planes, cobro de suscripciones, referidos, soporte, borrado de cuentas
-- Generado desde la base de datos real por scripts/schema/dividir.py. No editar a mano:
-- los cambios se hacen con una migración nueva en supabase/migrations/.

-- ======================================================================
-- Tipos
-- ======================================================================

-- TYPE: subscription_status
CREATE TYPE public.subscription_status AS ENUM (
    'active',
    'past_due_grace',
    'suspended'
);

-- ======================================================================
-- Tablas
-- ======================================================================

-- TABLE: addon_plan_prices
CREATE TABLE public.addon_plan_prices (
    plan_code text NOT NULL,
    addon_code text NOT NULL,
    price_usd numeric(10,2) NOT NULL,
    price_global_usd numeric(10,2) NOT NULL,
    CONSTRAINT addon_plan_prices_price_global_usd_check CHECK ((price_global_usd >= (0)::numeric)),
    CONSTRAINT addon_plan_prices_price_usd_check CHECK ((price_usd >= (0)::numeric))
);

-- TABLE: addons
CREATE TABLE public.addons (
    code text NOT NULL,
    price_usd numeric(10,2) NOT NULL,
    price_global_usd numeric(10,2) NOT NULL,
    unit_mb integer DEFAULT 0 NOT NULL,
    max_units integer NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT addons_code_check CHECK ((code = ANY (ARRAY['user'::text, 'branch'::text, 'storage'::text]))),
    CONSTRAINT addons_max_units_check CHECK (((max_units >= 0) AND (max_units <= 500))),
    CONSTRAINT addons_price_global_usd_check CHECK ((price_global_usd >= (0)::numeric)),
    CONSTRAINT addons_price_usd_check CHECK ((price_usd >= (0)::numeric))
);

-- TABLE: payment_proofs
CREATE TABLE public.payment_proofs (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    months integer NOT NULL,
    amount numeric(12,2) NOT NULL,
    currency character(3) NOT NULL,
    reference text,
    file_path text NOT NULL,
    status text DEFAULT 'pending'::text NOT NULL,
    note text,
    created_by uuid DEFAULT auth.uid() NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    decided_by uuid,
    decided_at timestamp with time zone,
    method text DEFAULT 'transfer'::text NOT NULL,
    CONSTRAINT payment_proofs_amount_check CHECK ((amount > (0)::numeric)),
    CONSTRAINT payment_proofs_months_check CHECK (((months >= 1) AND (months <= 24))),
    CONSTRAINT payment_proofs_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text])))
);

-- TABLE: plans
CREATE TABLE public.plans (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    code text NOT NULL,
    name text NOT NULL,
    price_usd numeric(12,2) NOT NULL,
    max_companies integer,
    max_branches integer,
    max_users integer,
    features jsonb DEFAULT '{}'::jsonb NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    max_storage_mb integer,
    max_store_products integer,
    chat_retention_days integer,
    price_global_usd numeric(10,2),
    max_niches integer DEFAULT 99 NOT NULL,
    max_roles integer DEFAULT 9 NOT NULL,
    max_custom_roles integer DEFAULT 99 NOT NULL,
    max_role_combo integer DEFAULT 6 NOT NULL,
    max_total_roles integer,
    max_big_roles integer DEFAULT 0 NOT NULL,
    purge_after_days integer DEFAULT 30 NOT NULL,
    CONSTRAINT plans_price_usd_check CHECK ((price_usd >= (0)::numeric)),
    CONSTRAINT plans_purge_after_days_check CHECK ((purge_after_days >= 30))
);

-- TABLE: platform_account_notes
CREATE TABLE public.platform_account_notes (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    body text NOT NULL,
    promise_date date,
    promise_amount numeric(12,2),
    done_at timestamp with time zone,
    created_by uuid DEFAULT auth.uid() NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT platform_account_notes_body_check CHECK (((length(TRIM(BOTH FROM body)) >= 1) AND (length(TRIM(BOTH FROM body)) <= 2000))),
    CONSTRAINT platform_account_notes_promise_amount_check CHECK (((promise_amount IS NULL) OR (promise_amount > (0)::numeric)))
);

-- TABLE: platform_admins
CREATE TABLE public.platform_admins (
    user_id uuid NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: platform_churn_reasons
CREATE TABLE public.platform_churn_reasons (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    due_date date NOT NULL,
    kind text NOT NULL,
    reason text NOT NULL,
    note text,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT platform_churn_reasons_kind_check CHECK ((kind = ANY (ARRAY['paid'::text, 'trial'::text]))),
    CONSTRAINT platform_churn_reasons_note_check CHECK ((length(note) <= 1000)),
    CONSTRAINT platform_churn_reasons_reason_check CHECK ((reason = ANY (ARRAY['price'::text, 'low_use'::text, 'missing_features'::text, 'competitor'::text, 'closed'::text, 'technical'::text, 'no_answer'::text, 'other'::text])))
);

-- TABLE: platform_event_reads
CREATE TABLE public.platform_event_reads (
    event_id uuid NOT NULL,
    user_id uuid NOT NULL,
    read_at timestamp with time zone DEFAULT now() NOT NULL,
    archived_at timestamp with time zone
);

-- TABLE: platform_events
CREATE TABLE public.platform_events (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    kind text NOT NULL,
    ref_id uuid,
    title text NOT NULL,
    detail text,
    read_at timestamp with time zone,
    read_by uuid,
    CONSTRAINT platform_events_kind_check CHECK ((kind = ANY (ARRAY['lead'::text, 'company'::text, 'support_msg'::text, 'ai_request'::text, 'app_error'::text, 'error_review'::text])))
);

-- TABLE: platform_messages
CREATE TABLE public.platform_messages (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    from_id uuid DEFAULT auth.uid() NOT NULL,
    to_id uuid NOT NULL,
    body text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT platform_messages_body_check CHECK (((length(btrim(body)) >= 1) AND (length(btrim(body)) <= 2000)))
);

-- TABLE: platform_notices
CREATE TABLE public.platform_notices (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    user_id uuid NOT NULL,
    kind text NOT NULL,
    title text NOT NULL,
    body text NOT NULL,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    read_at timestamp with time zone,
    pushed_at timestamp with time zone,
    CONSTRAINT platform_notices_body_check CHECK (((btrim(body) <> ''::text) AND (length(body) <= 2000))),
    CONSTRAINT platform_notices_kind_check CHECK ((kind = 'payment_reminder'::text)),
    CONSTRAINT platform_notices_title_check CHECK (((btrim(title) <> ''::text) AND (length(title) <= 150)))
);

-- TABLE: platform_settings
CREATE TABLE public.platform_settings (
    key text NOT NULL,
    value jsonb DEFAULT '{}'::jsonb NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: platform_staff
CREATE TABLE public.platform_staff (
    user_id uuid NOT NULL,
    func text DEFAULT 'support'::text NOT NULL,
    can_reply boolean DEFAULT true NOT NULL,
    can_assign boolean DEFAULT false NOT NULL,
    can_see_orgs boolean DEFAULT true NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    can_approve_street boolean DEFAULT false NOT NULL,
    can_edit_knowledge boolean DEFAULT false NOT NULL,
    can_verify_knowledge boolean DEFAULT false NOT NULL,
    can_billing_view boolean DEFAULT false NOT NULL,
    can_billing_pay boolean DEFAULT false NOT NULL,
    can_billing_proofs boolean DEFAULT false NOT NULL,
    can_billing_void boolean DEFAULT false NOT NULL,
    can_billing_remind boolean DEFAULT false NOT NULL,
    can_billing_notes boolean DEFAULT false NOT NULL,
    can_errors_view boolean DEFAULT false NOT NULL,
    can_errors_review boolean DEFAULT false NOT NULL,
    can_billing_churn boolean DEFAULT false NOT NULL,
    CONSTRAINT platform_staff_func_check CHECK ((func = ANY (ARRAY['support'::text, 'technical'::text, 'billing'::text, 'sales'::text, 'accounting'::text])))
);

-- TABLE: public_holidays
CREATE TABLE public.public_holidays (
    country character(2) NOT NULL,
    day date NOT NULL,
    local_name text NOT NULL,
    name text
);

-- TABLE: purge_auto_settings
CREATE TABLE public.purge_auto_settings (
    id boolean DEFAULT true NOT NULL,
    enabled boolean DEFAULT false NOT NULL,
    days integer DEFAULT 120 NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT purge_auto_settings_days_check CHECK ((days >= 90)),
    CONSTRAINT purge_auto_settings_id_check CHECK (id)
);

-- TABLE: purge_key
CREATE TABLE public.purge_key (
    id boolean DEFAULT true NOT NULL,
    hash text,
    fail_count integer DEFAULT 0 NOT NULL,
    locked_until timestamp with time zone,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT purge_key_id_check CHECK (id)
);

-- TABLE: purge_log
CREATE TABLE public.purge_log (
    id bigint NOT NULL,
    at timestamp with time zone DEFAULT now() NOT NULL,
    actor uuid,
    org_id uuid,
    org_name text,
    action text NOT NULL,
    ok boolean NOT NULL,
    detail text
);

-- SEQUENCE: purge_log_id_seq
CREATE SEQUENCE public.purge_log_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

-- SEQUENCE OWNED BY: purge_log_id_seq
ALTER SEQUENCE public.purge_log_id_seq OWNED BY public.purge_log.id;

-- TABLE: purge_requests
CREATE TABLE public.purge_requests (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    org_name text NOT NULL,
    actor uuid NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    expires_at timestamp with time zone DEFAULT (now() + '00:10:00'::interval) NOT NULL,
    used boolean DEFAULT false NOT NULL
);

-- TABLE: referral_rewards
CREATE TABLE public.referral_rewards (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    referrer_org uuid NOT NULL,
    referred_org uuid NOT NULL,
    months integer DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    kind text DEFAULT 'discount'::text NOT NULL,
    value integer DEFAULT 0 NOT NULL,
    CONSTRAINT referral_rewards_kind_check CHECK ((kind = ANY (ARRAY['discount'::text, 'user'::text, 'month'::text, 'none'::text])))
);

-- TABLE: subscription_events
CREATE TABLE public.subscription_events (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    gateway text NOT NULL,
    gateway_ref text,
    amount_usd numeric(12,2) NOT NULL,
    status text NOT NULL,
    period_start date,
    period_end date,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    method text,
    currency character(3),
    amount_paid numeric(12,2),
    months integer,
    recorded_by uuid,
    note text,
    prev_state jsonb,
    routes integer,
    kind text DEFAULT 'period'::text NOT NULL,
    receipt_no integer,
    CONSTRAINT subscription_events_amount_paid_check CHECK (((amount_paid IS NULL) OR (amount_paid > (0)::numeric))),
    CONSTRAINT subscription_events_amount_usd_check CHECK ((amount_usd >= (0)::numeric)),
    CONSTRAINT subscription_events_gateway_check CHECK ((gateway = ANY (ARRAY['qr'::text, 'card'::text, 'manual'::text, 'lemonsqueezy'::text, 'paddle'::text]))),
    CONSTRAINT subscription_events_kind_check CHECK ((kind = ANY (ARRAY['period'::text, 'extra_routes'::text]))),
    CONSTRAINT subscription_events_method_check CHECK (((method IS NULL) OR ((length(method) >= 1) AND (length(method) <= 40)))),
    CONSTRAINT subscription_events_months_check CHECK (((months IS NULL) OR ((months >= 1) AND (months <= 24)))),
    CONSTRAINT subscription_events_routes_check CHECK (((routes IS NULL) OR (routes > 0))),
    CONSTRAINT subscription_events_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'paid'::text, 'failed'::text, 'refunded'::text])))
);

-- TABLE: support_access_grants
CREATE TABLE public.support_access_grants (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    granted_by uuid NOT NULL,
    reason text NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    revoked_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT support_access_grants_check CHECK ((expires_at <= (created_at + '72:00:00'::interval)))
);

-- TABLE: support_leads
CREATE TABLE public.support_leads (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    full_name text NOT NULL,
    phone text NOT NULL,
    email text NOT NULL,
    place text NOT NULL,
    note text,
    answers jsonb DEFAULT '{}'::jsonb NOT NULL,
    status text DEFAULT 'new'::text NOT NULL,
    handled_by uuid,
    handled_at timestamp with time zone,
    CONSTRAINT support_leads_status_check CHECK ((status = ANY (ARRAY['new'::text, 'contacted'::text, 'closed'::text])))
);

-- TABLE: support_messages
CREATE TABLE public.support_messages (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    ticket_id uuid NOT NULL,
    sender_id uuid DEFAULT auth.uid() NOT NULL,
    sender_kind text NOT NULL,
    body text NOT NULL,
    internal boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT support_messages_body_check CHECK (((length(btrim(body)) >= 1) AND (length(btrim(body)) <= 4000))),
    CONSTRAINT support_messages_sender_kind_check CHECK ((sender_kind = ANY (ARRAY['customer'::text, 'staff'::text])))
);

-- TABLE: support_tickets
CREATE TABLE public.support_tickets (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    opened_by uuid DEFAULT auth.uid() NOT NULL,
    subject text NOT NULL,
    status text DEFAULT 'open'::text NOT NULL,
    priority text DEFAULT 'normal'::text NOT NULL,
    assigned_to uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    closed_at timestamp with time zone,
    CONSTRAINT support_tickets_priority_check CHECK ((priority = ANY (ARRAY['low'::text, 'normal'::text, 'high'::text]))),
    CONSTRAINT support_tickets_status_check CHECK ((status = ANY (ARRAY['open'::text, 'answered'::text, 'closed'::text]))),
    CONSTRAINT support_tickets_subject_check CHECK (((length(btrim(subject)) >= 1) AND (length(btrim(subject)) <= 160)))
);

-- DEFAULT: purge_log id
ALTER TABLE ONLY public.purge_log ALTER COLUMN id SET DEFAULT nextval('public.purge_log_id_seq'::regclass);

-- ======================================================================
-- Restricciones e índices
-- ======================================================================

-- CONSTRAINT: addon_plan_prices addon_plan_prices_pkey
ALTER TABLE ONLY public.addon_plan_prices
    ADD CONSTRAINT addon_plan_prices_pkey PRIMARY KEY (plan_code, addon_code);

-- CONSTRAINT: addons addons_pkey
ALTER TABLE ONLY public.addons
    ADD CONSTRAINT addons_pkey PRIMARY KEY (code);

-- CONSTRAINT: payment_proofs payment_proofs_pkey
ALTER TABLE ONLY public.payment_proofs
    ADD CONSTRAINT payment_proofs_pkey PRIMARY KEY (id);

-- CONSTRAINT: plans plans_code_key
ALTER TABLE ONLY public.plans
    ADD CONSTRAINT plans_code_key UNIQUE (code);

-- CONSTRAINT: plans plans_pkey
ALTER TABLE ONLY public.plans
    ADD CONSTRAINT plans_pkey PRIMARY KEY (id);

-- CONSTRAINT: platform_account_notes platform_account_notes_pkey
ALTER TABLE ONLY public.platform_account_notes
    ADD CONSTRAINT platform_account_notes_pkey PRIMARY KEY (id);

-- CONSTRAINT: platform_admins platform_admins_pkey
ALTER TABLE ONLY public.platform_admins
    ADD CONSTRAINT platform_admins_pkey PRIMARY KEY (user_id);

-- CONSTRAINT: platform_churn_reasons platform_churn_reasons_org_id_due_date_key
ALTER TABLE ONLY public.platform_churn_reasons
    ADD CONSTRAINT platform_churn_reasons_org_id_due_date_key UNIQUE (org_id, due_date);

-- CONSTRAINT: platform_churn_reasons platform_churn_reasons_pkey
ALTER TABLE ONLY public.platform_churn_reasons
    ADD CONSTRAINT platform_churn_reasons_pkey PRIMARY KEY (id);

-- CONSTRAINT: platform_event_reads platform_event_reads_pkey
ALTER TABLE ONLY public.platform_event_reads
    ADD CONSTRAINT platform_event_reads_pkey PRIMARY KEY (event_id, user_id);

-- CONSTRAINT: platform_events platform_events_pkey
ALTER TABLE ONLY public.platform_events
    ADD CONSTRAINT platform_events_pkey PRIMARY KEY (id);

-- CONSTRAINT: platform_messages platform_messages_pkey
ALTER TABLE ONLY public.platform_messages
    ADD CONSTRAINT platform_messages_pkey PRIMARY KEY (id);

-- CONSTRAINT: platform_notices platform_notices_pkey
ALTER TABLE ONLY public.platform_notices
    ADD CONSTRAINT platform_notices_pkey PRIMARY KEY (id);

-- CONSTRAINT: platform_settings platform_settings_pkey
ALTER TABLE ONLY public.platform_settings
    ADD CONSTRAINT platform_settings_pkey PRIMARY KEY (key);

-- CONSTRAINT: platform_staff platform_staff_pkey
ALTER TABLE ONLY public.platform_staff
    ADD CONSTRAINT platform_staff_pkey PRIMARY KEY (user_id);

-- CONSTRAINT: public_holidays public_holidays_pkey
ALTER TABLE ONLY public.public_holidays
    ADD CONSTRAINT public_holidays_pkey PRIMARY KEY (country, day, local_name);

-- CONSTRAINT: purge_auto_settings purge_auto_settings_pkey
ALTER TABLE ONLY public.purge_auto_settings
    ADD CONSTRAINT purge_auto_settings_pkey PRIMARY KEY (id);

-- CONSTRAINT: purge_key purge_key_pkey
ALTER TABLE ONLY public.purge_key
    ADD CONSTRAINT purge_key_pkey PRIMARY KEY (id);

-- CONSTRAINT: purge_log purge_log_pkey
ALTER TABLE ONLY public.purge_log
    ADD CONSTRAINT purge_log_pkey PRIMARY KEY (id);

-- CONSTRAINT: purge_requests purge_requests_pkey
ALTER TABLE ONLY public.purge_requests
    ADD CONSTRAINT purge_requests_pkey PRIMARY KEY (id);

-- CONSTRAINT: referral_rewards referral_rewards_pkey
ALTER TABLE ONLY public.referral_rewards
    ADD CONSTRAINT referral_rewards_pkey PRIMARY KEY (id);

-- CONSTRAINT: referral_rewards referral_rewards_referred_org_key
ALTER TABLE ONLY public.referral_rewards
    ADD CONSTRAINT referral_rewards_referred_org_key UNIQUE (referred_org);

-- CONSTRAINT: subscription_events subscription_events_gateway_gateway_ref_key
ALTER TABLE ONLY public.subscription_events
    ADD CONSTRAINT subscription_events_gateway_gateway_ref_key UNIQUE (gateway, gateway_ref);

-- CONSTRAINT: subscription_events subscription_events_pkey
ALTER TABLE ONLY public.subscription_events
    ADD CONSTRAINT subscription_events_pkey PRIMARY KEY (id);

-- CONSTRAINT: subscription_events subscription_events_receipt_no_key
ALTER TABLE ONLY public.subscription_events
    ADD CONSTRAINT subscription_events_receipt_no_key UNIQUE (receipt_no);

-- CONSTRAINT: support_access_grants support_access_grants_pkey
ALTER TABLE ONLY public.support_access_grants
    ADD CONSTRAINT support_access_grants_pkey PRIMARY KEY (id);

-- CONSTRAINT: support_leads support_leads_pkey
ALTER TABLE ONLY public.support_leads
    ADD CONSTRAINT support_leads_pkey PRIMARY KEY (id);

-- CONSTRAINT: support_messages support_messages_pkey
ALTER TABLE ONLY public.support_messages
    ADD CONSTRAINT support_messages_pkey PRIMARY KEY (id);

-- CONSTRAINT: support_tickets support_tickets_pkey
ALTER TABLE ONLY public.support_tickets
    ADD CONSTRAINT support_tickets_pkey PRIMARY KEY (id);

-- INDEX: fk_referral_rewards_referrer_org
CREATE INDEX fk_referral_rewards_referrer_org ON public.referral_rewards USING btree (referrer_org);

-- INDEX: fk_subscription_events_org_id
CREATE INDEX fk_subscription_events_org_id ON public.subscription_events USING btree (org_id);

-- INDEX: fk_support_access_grants_granted_by
CREATE INDEX fk_support_access_grants_granted_by ON public.support_access_grants USING btree (granted_by);

-- INDEX: fk_support_access_grants_org_id
CREATE INDEX fk_support_access_grants_org_id ON public.support_access_grants USING btree (org_id);

-- INDEX: payment_proofs_org_idx
CREATE INDEX payment_proofs_org_idx ON public.payment_proofs USING btree (org_id, created_at DESC);

-- INDEX: payment_proofs_pending_idx
CREATE INDEX payment_proofs_pending_idx ON public.payment_proofs USING btree (created_at) WHERE (status = 'pending'::text);

-- INDEX: platform_account_notes_org
CREATE INDEX platform_account_notes_org ON public.platform_account_notes USING btree (org_id, created_at DESC);

-- INDEX: platform_events_unread
CREATE INDEX platform_events_unread ON public.platform_events USING btree (created_at DESC) WHERE (read_at IS NULL);

-- INDEX: platform_messages_idx
CREATE INDEX platform_messages_idx ON public.platform_messages USING btree (from_id, to_id, created_at DESC);

-- INDEX: platform_notices_user_idx
CREATE INDEX platform_notices_user_idx ON public.platform_notices USING btree (user_id, org_id, created_at DESC);

-- INDEX: support_messages_idx
CREATE INDEX support_messages_idx ON public.support_messages USING btree (ticket_id, created_at);

-- INDEX: support_tickets_idx
CREATE INDEX support_tickets_idx ON public.support_tickets USING btree (status, updated_at DESC);

-- INDEX: support_tickets_org_idx
CREATE INDEX support_tickets_org_idx ON public.support_tickets USING btree (org_id, updated_at DESC);

-- FK CONSTRAINT: payment_proofs payment_proofs_org_id_fkey
ALTER TABLE ONLY public.payment_proofs
    ADD CONSTRAINT payment_proofs_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: platform_account_notes platform_account_notes_org_id_fkey
ALTER TABLE ONLY public.platform_account_notes
    ADD CONSTRAINT platform_account_notes_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: platform_admins platform_admins_user_id_fkey
ALTER TABLE ONLY public.platform_admins
    ADD CONSTRAINT platform_admins_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

-- FK CONSTRAINT: platform_churn_reasons platform_churn_reasons_org_id_fkey
ALTER TABLE ONLY public.platform_churn_reasons
    ADD CONSTRAINT platform_churn_reasons_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: platform_event_reads platform_event_reads_event_id_fkey
ALTER TABLE ONLY public.platform_event_reads
    ADD CONSTRAINT platform_event_reads_event_id_fkey FOREIGN KEY (event_id) REFERENCES public.platform_events(id) ON DELETE CASCADE;

-- FK CONSTRAINT: platform_event_reads platform_event_reads_user_id_fkey
ALTER TABLE ONLY public.platform_event_reads
    ADD CONSTRAINT platform_event_reads_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

-- FK CONSTRAINT: platform_notices platform_notices_created_by_fkey
ALTER TABLE ONLY public.platform_notices
    ADD CONSTRAINT platform_notices_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;

-- FK CONSTRAINT: platform_notices platform_notices_org_id_fkey
ALTER TABLE ONLY public.platform_notices
    ADD CONSTRAINT platform_notices_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: platform_notices platform_notices_user_id_fkey
ALTER TABLE ONLY public.platform_notices
    ADD CONSTRAINT platform_notices_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

-- FK CONSTRAINT: platform_staff platform_staff_user_id_fkey
ALTER TABLE ONLY public.platform_staff
    ADD CONSTRAINT platform_staff_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

-- FK CONSTRAINT: referral_rewards referral_rewards_referred_org_fkey
ALTER TABLE ONLY public.referral_rewards
    ADD CONSTRAINT referral_rewards_referred_org_fkey FOREIGN KEY (referred_org) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: referral_rewards referral_rewards_referrer_org_fkey
ALTER TABLE ONLY public.referral_rewards
    ADD CONSTRAINT referral_rewards_referrer_org_fkey FOREIGN KEY (referrer_org) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: subscription_events subscription_events_org_id_fkey
ALTER TABLE ONLY public.subscription_events
    ADD CONSTRAINT subscription_events_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id);

-- FK CONSTRAINT: support_access_grants support_access_grants_granted_by_fkey
ALTER TABLE ONLY public.support_access_grants
    ADD CONSTRAINT support_access_grants_granted_by_fkey FOREIGN KEY (granted_by) REFERENCES auth.users(id);

-- FK CONSTRAINT: support_access_grants support_access_grants_org_id_fkey
ALTER TABLE ONLY public.support_access_grants
    ADD CONSTRAINT support_access_grants_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id);

-- FK CONSTRAINT: support_messages support_messages_ticket_id_fkey
ALTER TABLE ONLY public.support_messages
    ADD CONSTRAINT support_messages_ticket_id_fkey FOREIGN KEY (ticket_id) REFERENCES public.support_tickets(id) ON DELETE CASCADE;

-- FK CONSTRAINT: support_tickets support_tickets_org_id_fkey
ALTER TABLE ONLY public.support_tickets
    ADD CONSTRAINT support_tickets_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- ======================================================================
-- Funciones
-- ======================================================================

-- FUNCTION: addon_cap(uuid, text, integer)
CREATE FUNCTION public.addon_cap(p_org uuid, p_code text, p_default integer) RETURNS integer
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case when p_code = 'storage' then p_default
              else least(p_default, coalesce(plan_addon_cap(pl.code, p_code), 0)) end
  from organizations o left join plans pl on pl.id = o.plan_id where o.id = p_org;
$$;

-- FUNCTION: addon_price(uuid, text, boolean)
CREATE FUNCTION public.addon_price(p_org uuid, p_code text, p_latam boolean) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(
    (select plan_addon_price(pl.code, p_code, p_latam) from organizations o join plans pl on pl.id = o.plan_id where o.id = p_org),
    (select case when p_latam then a.price_usd else a.price_global_usd end from addons a where a.code = p_code));
$$;

-- FUNCTION: admin_account(uuid)
CREATE FUNCTION public.admin_account(p_org uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_row jsonb; v_last uuid; v_out jsonb;
begin
  if not staff_can('billing_view') then raise exception 'PERM_DENIED'; end if;
  v_row := admin_account_row(p_org);
  if v_row is null then raise exception 'Organización inexistente'; end if;
  -- Solo se puede anular el último pago válido, el que fijó el "pagado hasta" actual
  select e.id into v_last from subscription_events e join organizations o on o.id = e.org_id
   where e.org_id = p_org and e.status = 'paid' and e.gateway in ('manual', 'qr')
     and e.period_end is not distinct from o.next_billing_date
     and not exists (select 1 from subscription_voids v where v.event_id = e.id)
   order by e.created_at desc limit 1;
  v_out := jsonb_build_object(
    'account', v_row,
    'payments', coalesce((select jsonb_agg(jsonb_build_object(
        'id', e.id, 'at', e.created_at, 'status', e.status, 'gateway', e.gateway, 'ref', e.gateway_ref,
        'method', e.method, 'currency', e.currency, 'amount_paid', e.amount_paid, 'amount_usd', e.amount_usd,
        'months', e.months, 'routes', e.routes, 'kind', e.kind, 'period_start', e.period_start, 'period_end', e.period_end, 'note', e.note,
        'recorded_by', (select pr.full_name from profiles pr where pr.id = e.recorded_by),
        'can_void', e.id = v_last,
        'void', (select jsonb_build_object('reason', vd.reason, 'at', vd.voided_at,
                          'by', (select pr.full_name from profiles pr where pr.id = vd.voided_by))
                   from subscription_voids vd where vd.event_id = e.id))
        order by e.created_at desc) from subscription_events e where e.org_id = p_org), '[]'::jsonb),
    'proofs', coalesce((select jsonb_agg(jsonb_build_object(
        'id', pp.id, 'at', pp.created_at, 'months', pp.months, 'amount', pp.amount, 'currency', pp.currency,
        'method', pp.method, 'reference', pp.reference, 'path', pp.file_path, 'status', pp.status, 'note', pp.note,
        'decided_at', pp.decided_at, 'decided_by', (select pr.full_name from profiles pr where pr.id = pp.decided_by))
        order by pp.created_at desc) from payment_proofs pp where pp.org_id = p_org), '[]'::jsonb),
    'price', (select jsonb_build_object('list', org_base_price(o.id), 'currency', org_billing_currency(o.id),
                     'addons', round(org_addons_usd(o.id) * usd_rate(org_billing_currency(o.id)), 2),
                     'founder_pct', case when o.is_pilot and o.founder_until is not null and current_date < o.founder_until then o.founder_discount_pct else 0 end,
                     'referral_pct', o.referral_credit_pct, 'now', org_price_local(o.id), 'now_usd', org_price_usd(o.id),
                     'rate', usd_rate(org_billing_currency(o.id)),
                     'route_price', case when o.street_collectors is not null then
                        (select case when org_billing_currency(o.id) = 'BOB' then sp.collector_bs else sp.collector_usd end from street_plan sp where sp.id) end)
                from organizations o where o.id = p_org),
    -- Otras cuentas del mismo dueño, para no registrar un pago o un piloto en la cuenta equivocada
    'owner_accounts', coalesce((select jsonb_agg(jsonb_build_object('org_id', o2.id, 'name', o2.name,
                     'state', org_account_state(o2.id)->>'state') order by o2.created_at)
                from organizations o2
               where o2.id <> p_org and o2.deleted_at is null
                 and exists (select 1 from memberships m2 where m2.org_id = o2.id and m2.role = 'owner' and m2.deleted_at is null
                               and m2.user_id = (select m.user_id from memberships m where m.org_id = p_org and m.role = 'owner'
                                                   and m.deleted_at is null order by m.created_at limit 1))), '[]'::jsonb),
    'plans', coalesce((select jsonb_agg(jsonb_build_object('code', p.code, 'name', p.name, 'price_usd', p.price_usd,
                     'max_users', p.max_users, 'max_branches', p.max_branches, 'max_companies', p.max_companies) order by p.price_usd)
                from plans p where p.is_active), '[]'::jsonb),
    'modules', coalesce((select jsonb_agg(om.module order by om.module) from org_modules om
                where om.org_id = p_org and om.enabled), '[]'::jsonb),
    'companies', coalesce((select jsonb_agg(jsonb_build_object('name', c.legal_name, 'type', c.business_type,
                     'cats', coalesce(c.business_categories, '{}'),
                     'branches', (select count(*) from branches b where b.company_id = c.id and b.deleted_at is null))
                     order by c.created_at) from companies c where c.org_id = p_org and c.deleted_at is null), '[]'::jsonb),
    'team', coalesce((select jsonb_agg(t order by t->>'role', t->>'name') from (
        select jsonb_build_object('name', pr.full_name, 'role', string_agg(distinct m.role::text, ', '),
                                  'active', bool_or(coalesce(m.is_active, true)),
                                  'last_login', (select u.last_sign_in_at from auth.users u where u.id = m.user_id)) t
          from memberships m join profiles pr on pr.id = m.user_id
         where m.org_id = p_org and m.deleted_at is null
         group by m.user_id, pr.full_name) x), '[]'::jsonb),
    'notes', coalesce((select jsonb_agg(jsonb_build_object('id', n.id, 'at', n.created_at, 'body', n.body,
                     'promise_date', n.promise_date, 'promise_amount', n.promise_amount, 'done_at', n.done_at,
                     'by', (select pr.full_name from profiles pr where pr.id = n.created_by))
                     order by n.done_at is not null, n.created_at desc) from platform_account_notes n where n.org_id = p_org), '[]'::jsonb),
    -- Lo que se hizo sobre la cuenta: cambios del superadmin y movimientos de cobro
    'activity', coalesce((select jsonb_agg(jsonb_build_object('at', a.created_at, 'table', a.table_name, 'action', a.action,
                     'by', (select pr.full_name from profiles pr where pr.id = a.actor_id),
                     'data', case when a.action = 'UPDATE' then (
                                select jsonb_object_agg(k, jsonb_build_array(a.old_data->k, a.new_data->k))
                                  from unnest(array['plan_id','subscription_status','next_billing_date','trial_ends_at','grace_ends_at',
                                                    'is_pilot','founder_discount_pct','founder_until','referral_credit_pct','billing_email',
                                                    'street_collectors','status','done_at']) k
                                 where a.old_data->k is distinct from a.new_data->k)
                              when a.table_name = 'organizations' and a.action = 'INSERT' then null
                              else a.new_data - array['org_id','id','created_by','recorded_by','voided_by','file_path'] end)
                     order by a.created_at desc)
                from (select * from audit_log a
                       where a.org_id = p_org
                         and (a.table_name in ('subscription_events','subscription_voids','payment_proofs','platform_account_notes')
                              or (a.table_name = 'organizations' and a.action <> 'UPDATE')
                              or (a.table_name = 'organizations' and exists (select 1 from platform_admins pa where pa.user_id = a.actor_id union all select 1 from platform_staff ps where ps.user_id = a.actor_id)))
                       order by a.created_at desc limit 60) a
               where a.action <> 'UPDATE' or a.table_name <> 'organizations'
                  or exists (select 1 from unnest(array['plan_id','subscription_status','next_billing_date','trial_ends_at','grace_ends_at',
                                                        'is_pilot','founder_discount_pct','founder_until','referral_credit_pct','billing_email',
                                                        'street_collectors']) k
                              where a.old_data->k is distinct from a.new_data->k)), '[]'::jsonb)
  );
  if not is_platform_admin() then
    v_out := v_out || jsonb_build_object('plans', '[]'::jsonb, 'modules', '[]'::jsonb, 'companies', '[]'::jsonb, 'team', '[]'::jsonb);
  end if;
  return v_out;
end $$;

-- FUNCTION: admin_account_note_add(uuid, text, date, numeric)
CREATE FUNCTION public.admin_account_note_add(p_org uuid, p_body text, p_promise_date date DEFAULT NULL::date, p_promise_amount numeric DEFAULT NULL::numeric) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_id uuid;
begin
  if not staff_can('billing_notes') then raise exception 'PERM_DENIED'; end if;
  if length(trim(coalesce(p_body, ''))) = 0 then raise exception 'NOTE_EMPTY'; end if;
  if p_promise_amount is not null and p_promise_amount <= 0 then raise exception 'PAYMENT_AMOUNT_INVALID'; end if;
  if not exists (select 1 from organizations where id = p_org and deleted_at is null) then raise exception 'Organización inexistente'; end if;
  insert into platform_account_notes (org_id, body, promise_date, promise_amount)
  values (p_org, trim(p_body), p_promise_date, round(p_promise_amount, 2)) returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: admin_account_note_done(uuid)
CREATE FUNCTION public.admin_account_note_done(p_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not staff_can('billing_notes') then raise exception 'PERM_DENIED'; end if;
  update platform_account_notes set done_at = now() where id = p_id and done_at is null;
  if not found then raise exception 'NOTE_NOT_FOUND'; end if;
end $$;

-- FUNCTION: admin_account_row(uuid)
CREATE FUNCTION public.admin_account_row(p_org uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v jsonb;
begin
  if not staff_can('billing_view') then raise exception 'PERM_DENIED'; end if;
  select jsonb_build_object(
    'org_id', o.id, 'name', o.name, 'email', o.billing_email, 'created_at', o.created_at,
    'country', o.signup_country, 'city', o.signup_city,
    'plan_code', p.code, 'plan', p.name, 'list_price', org_base_price(o.id), 'currency', org_billing_currency(o.id),
    'routes', case when o.street_collectors is not null then
                jsonb_build_object('contracted', o.street_collectors, 'used', street_routes_used(o.id)) end,
    'owner', (select jsonb_build_object('user_id', m.user_id, 'name', pr.full_name, 'email', u.email)
                from memberships m join profiles pr on pr.id = m.user_id join auth.users u on u.id = m.user_id
               where m.org_id = o.id and m.role = 'owner' and m.deleted_at is null
               order by m.created_at limit 1),
    'is_pilot', o.is_pilot, 'trial_ends_at', o.trial_ends_at, 'next_billing_date', o.next_billing_date,
    'founder_discount_pct', o.founder_discount_pct, 'founder_until', o.founder_until, 'referral_credit_pct', o.referral_credit_pct,
    'cats', coalesce((select jsonb_agg(distinct cat) from companies c cross join lateral unnest(coalesce(c.business_categories, '{}')) cat
                       where c.org_id = o.id and c.deleted_at is null), '[]'::jsonb),
    'status', org_account_state(o.id),
    'last_payment', (select jsonb_build_object('at', e.created_at, 'amount_usd', e.amount_usd, 'method', coalesce(e.method, e.gateway),
                             'currency', e.currency, 'amount_paid', e.amount_paid, 'months', e.months)
                       from subscription_events e
                      where e.org_id = o.id and e.status = 'paid'
                        and not exists (select 1 from subscription_voids v where v.event_id = e.id)
                      order by e.created_at desc limit 1),
    'usage', (select jsonb_build_object('users', l.used_users, 'max_users', l.max_users,
                       'branches', l.used_branches, 'max_branches', l.max_branches,
                       'companies', l.used_companies, 'max_companies', l.max_companies,
                       'storage_mb', round(coalesce((select sum((so.metadata->>'size')::numeric) from storage.objects so
                                                      where (storage.foldername(so.name))[1] = o.id::text), 0) / 1048576.0, 2),
                       'max_storage_mb', l.max_storage_mb)
                from org_limits(o.id) l),
    'pending_proofs', (select count(*) from payment_proofs pp where pp.org_id = o.id and pp.status = 'pending'),
    'open_promise', (select jsonb_build_object('date', n.promise_date, 'amount', n.promise_amount)
                       from platform_account_notes n
                      where n.org_id = o.id and n.done_at is null and n.promise_date is not null
                      order by n.promise_date limit 1)
  ) into v
  from organizations o join plans p on p.id = o.plan_id
  where o.id = p_org and o.deleted_at is null;
  return v;
end $$;

-- FUNCTION: admin_accounts()
CREATE FUNCTION public.admin_accounts() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  return coalesce((select jsonb_agg(admin_account_row(o.id) order by o.created_at desc)
                     from organizations o where o.deleted_at is null), '[]'::jsonb);
end $$;

-- FUNCTION: admin_activity(integer)
CREATE FUNCTION public.admin_activity(p_limit integer DEFAULT 80) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  return coalesce((select jsonb_agg(x order by (x->>'at') desc) from (
    select jsonb_build_object(
      'at', l.created_at, 'org', o.name, 'table', l.table_name, 'action', l.action,
      'actor', coalesce(p.full_name, 'Sistema'),
      'changed', case when l.action = 'UPDATE' then coalesce((
          select jsonb_agg(k) from jsonb_object_keys(coalesce(l.new_data,'{}'::jsonb)) k
           where k not in ('updated_at','updated_by') and (l.old_data -> k) is distinct from (l.new_data -> k)), '[]'::jsonb) else '[]'::jsonb end,
      'what', coalesce(l.new_data->>'name', l.new_data->>'legal_name', l.new_data->>'module', l.old_data->>'name', l.old_data->>'legal_name')
    ) x
      from audit_log l
      left join organizations o on o.id = l.org_id
      left join profiles p on p.id = l.actor_id
     where l.table_name in ('organizations','companies','branches','memberships','org_modules')
        or l.action in ('set_role','add_team_role')
     order by l.created_at desc
     limit greatest(1, least(coalesce(p_limit,80), 300))) s), '[]'::jsonb);
end $$;

-- FUNCTION: admin_addons()
CREATE FUNCTION public.admin_addons() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  return (select coalesce(jsonb_agg(to_jsonb(a) order by array_position(array['user','branch','storage'], a.code)), '[]'::jsonb) from addons a);
end $$;

-- FUNCTION: admin_announce(text, text, uuid, integer)
CREATE FUNCTION public.admin_announce(p_title text, p_body text, p_org uuid, p_days integer) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v uuid;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  insert into platform_announcements(title, body, org_id, created_by, expires_at)
  values (btrim(p_title), btrim(p_body), p_org, auth.uid(), now() + make_interval(days => greatest(1, least(coalesce(p_days,7), 90))))
  returning id into v;
  return v;
end $$;

-- FUNCTION: admin_announcement_delete(uuid)
CREATE FUNCTION public.admin_announcement_delete(p_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  delete from platform_announcements where id = p_id;
end $$;

-- FUNCTION: admin_announcements()
CREATE FUNCTION public.admin_announcements() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
    'id', a.id, 'title', a.title, 'body', a.body, 'org_id', a.org_id, 'org_name', o.name,
    'created_at', a.created_at, 'expires_at', a.expires_at, 'active', a.expires_at > now(),
    'reads', (select count(*) from announcement_reads r where r.announcement_id = a.id)) order by a.created_at desc)
    from platform_announcements a left join organizations o on o.id = a.org_id), '[]'::jsonb);
end $$;

-- FUNCTION: admin_change_plan(uuid, text)
CREATE FUNCTION public.admin_change_plan(p_org uuid, p_plan text) RETURNS numeric
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare p plans%rowtype; l record;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  select * into p from plans where code = p_plan and is_active;
  if not found then raise exception 'Plan inexistente'; end if;
  update organizations set plan_id = p.id, updated_at = now() where id = p_org and deleted_at is null;
  if not found then raise exception 'Organización inexistente'; end if;
  select * into l from org_limits(p_org);
  if l.max_users is not null and l.used_users > l.max_users then raise exception 'PLAN_TOO_SMALL:users:%:%', l.used_users, l.max_users; end if;
  if l.max_branches is not null and l.used_branches > l.max_branches then raise exception 'PLAN_TOO_SMALL:branches:%:%', l.used_branches, l.max_branches; end if;
  if l.max_companies is not null and l.used_companies > l.max_companies then raise exception 'PLAN_TOO_SMALL:companies:%:%', l.used_companies, l.max_companies; end if;
  return org_price_usd(p_org);
end $$;

-- FUNCTION: admin_clear_pilot(uuid)
CREATE FUNCTION public.admin_clear_pilot(p_org uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_paid_until date;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  select max(e.period_end) into v_paid_until from subscription_events e
   where e.org_id = p_org and e.status = 'paid' and not exists (select 1 from subscription_voids v where v.event_id = e.id);
  update organizations
     set next_billing_date = case when is_pilot then greatest(coalesce(v_paid_until, current_date), current_date) else next_billing_date end,
         trial_ends_at = case when is_pilot then least(trial_ends_at, now()) else trial_ends_at end,
         is_pilot = false, founder_discount_pct = 0, founder_until = null
   where id = p_org and deleted_at is null;
end $$;

-- FUNCTION: admin_collections()
CREATE FUNCTION public.admin_collections() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v jsonb;
begin
  if not staff_can('billing_view') then raise exception 'PERM_DENIED'; end if;
  select coalesce(jsonb_agg(x.j || jsonb_build_object('bucket', x.bucket, 'last_reminder', x.rem)
                            order by x.ord, x.due nulls last, x.j->>'name'), '[]'::jsonb)
    into v
    from (
      select r.j, b.bucket, array_position(array['promise', 'overdue', 'due', 'ending', 'expired'], b.bucket) as ord,
             case when b.bucket = 'promise' then (r.j->'open_promise'->>'date')::date
                  when b.bucket = 'due' and r.j->'status'->>'state' = 'pilot' then (r.j->'status'->>'next_charge')::date
                  else (r.j->'status'->>'until')::date end as due,
             (select max(a.created_at) from audit_log a
               where a.org_id = o.id and a.table_name = 'organizations' and a.action = 'reminder_sent') as rem
        from organizations o
        cross join lateral (select admin_account_row(o.id) as j) r
        cross join lateral (select case
            when (r.j->'open_promise'->>'date')::date <= current_date then 'promise'
            when r.j->'status'->>'state' in ('overdue', 'grace') then 'overdue'
            when r.j->'status'->>'state' = 'due_soon'
              or (r.j->'status'->>'state' = 'pilot' and (r.j->'status'->>'next_charge')::date <= current_date + 7) then 'due'
            when r.j->'status'->>'state' in ('trial', 'pilot') and (r.j->'status'->>'days')::int <= 7 then 'ending'
            when r.j->'status'->>'state' = 'expired_trial' and (r.j->'status'->>'days')::int <= 30 then 'expired'
          end as bucket) b
       where o.deleted_at is null and not o.is_demo and b.bucket is not null
    ) x;
  return v;
end $$;

-- FUNCTION: admin_decide_payment_proof(uuid, boolean, numeric, text)
CREATE FUNCTION public.admin_decide_payment_proof(p_id uuid, p_approve boolean, p_amount_usd numeric, p_note text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r payment_proofs%rowtype; v_until date;
begin
  if not staff_can('billing_proofs') then raise exception 'PERM_DENIED'; end if;
  select * into r from payment_proofs where id = p_id for update;
  if not found or r.status <> 'pending' then raise exception 'Comprobante ya resuelto o inexistente'; end if;
  if p_approve then
    v_until := billing_record_payment(r.org_id, p_amount_usd, r.months, 'transfer:' || r.id::text,
                                    r.method, r.currency, r.amount, p_note);
  end if;
  update payment_proofs set status = case when p_approve then 'approved' else 'rejected' end,
         note = nullif(trim(coalesce(p_note, '')), ''), decided_by = auth.uid(), decided_at = now() where id = p_id;
  return jsonb_build_object('status', case when p_approve then 'approved' else 'rejected' end, 'until', v_until);
end $$;

-- FUNCTION: admin_demo_create(text, text, text, text[])
CREATE FUNCTION public.admin_demo_create(p_niche text, p_label text, p_kind text, p_modules text[]) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_org uuid; v_company uuid; v_branch uuid; v_plan uuid; m text; v_mods text[]; v_sc int;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  select id into v_org from organizations where is_demo and demo_niche = p_niche and deleted_at is null;
  if v_org is not null then
    if not exists (select 1 from customers where org_id = v_org) then perform admin_demo_seed(v_org); end if;
    perform admin_demo_seed_comida(v_org);
    return v_org;
  end if;

  if p_kind not in ('products', 'services') or coalesce(trim(p_label), '') = '' then raise exception 'Rubro de demostración inválido'; end if;
  v_mods := array(select distinct x from unnest(p_modules || array['finance']) x
                   where x in ('retail','inventory','purchasing','finance','restaurant','workshop','field_collection','distribution','transport','lodging','membership','salon','hr'));
  if array_length(v_mods, 1) is null then raise exception 'Rubro de demostración inválido'; end if;

  select id into v_plan from plans where is_active order by price_usd desc limit 1;
  if 'field_collection' = any(v_mods) and p_niche in ('collections', 'microfinance') then
    select manager_after_collectors + 1 into v_sc from street_plan where id;
  end if;

  insert into organizations (name, billing_email, plan_id, subscription_status, is_demo, demo_niche, street_collectors, uses_credit, onboarding)
  values ('Demo · ' || p_label, 'demo-' || p_niche || '@veltrix.invalid', v_plan, 'active', true, p_niche, v_sc, 'field_collection' = any(v_mods) or p_niche = 'credit_sales',
          jsonb_build_object('categories', jsonb_build_array(p_niche), 'sells', p_kind))
  returning id into v_org;
  insert into companies (org_id, legal_name, country_code, base_currency, business_type, business_categories, business_sector, created_by)
  values (v_org, 'Demo · ' || p_label, 'BO', 'BOB', p_kind, array[p_niche], 'standard', auth.uid()) returning id into v_company;
  foreach m in array v_mods loop insert into org_modules (org_id, module) values (v_org, m) on conflict do nothing; end loop;
  insert into branches (org_id, company_id, code, name) values (v_org, v_company, 'PRI', case when v_sc is not null then 'Sucursal Principal' else 'Casa matriz' end) returning id into v_branch;
  insert into cash_registers (org_id, company_id, branch_id, name) values (v_org, v_company, v_branch, 'Caja 01');
  if 'inventory' = any(v_mods) then
    insert into warehouses (org_id, company_id, branch_id, name, is_default) values (v_org, v_company, v_branch, 'Almacén principal', true);
  end if;
  perform admin_demo_seed(v_org);
  perform admin_demo_seed_comida(v_org);
  return v_org;
end $$;

-- FUNCTION: admin_demo_enter(text, text)
CREATE FUNCTION public.admin_demo_enter(p_niche text, p_role text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_org uuid; v_company uuid; v_branch uuid; v_uid uuid := auth.uid();
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  select id into v_org from organizations where is_demo and demo_niche = p_niche and deleted_at is null;
  if v_org is null then raise exception 'DEMO_NOT_CREATED'; end if;
  select id into v_company from companies where org_id = v_org and deleted_at is null order by created_at limit 1;
  select id into v_branch from branches where org_id = v_org and deleted_at is null order by created_at limit 1;

  delete from memberships
   where user_id = v_uid and org_id in (select id from organizations where is_demo)
     and not (org_id = v_org and role::text = p_role);
  insert into profiles (id, org_id, full_name) values (v_uid, v_org, 'Superadmin (prueba)')
  on conflict (id) do update set org_id = excluded.org_id, is_active = true;
  update memberships set is_active = true, deleted_at = null
   where user_id = v_uid and org_id = v_org and role::text = p_role;
  if not found then
    insert into memberships (org_id, user_id, company_id, branch_id, role, created_by)
    values (v_org, v_uid, case when p_role = 'owner' then null else v_company end, case when p_role = 'owner' then null else v_branch end, p_role::app_role, v_uid);
  end if;
  insert into audit_log (org_id, table_name, row_id, action, actor_id, new_data)
  values (v_org, 'organizations', v_org, 'demo_enter', v_uid, jsonb_build_object('niche', p_niche, 'role', p_role));
  return jsonb_build_object('org', v_org, 'role', p_role, 'niche', p_niche);
end $$;

-- FUNCTION: admin_demo_exit()
CREATE FUNCTION public.admin_demo_exit() RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_uid uuid := auth.uid(); v_org uuid;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  select org_id into v_org from profiles where id = v_uid;
  delete from memberships where user_id = v_uid and org_id in (select id from organizations where is_demo);
  update profiles set org_id = null where id = v_uid and org_id in (select id from organizations where is_demo);
  if v_org is not null then
    insert into audit_log (org_id, table_name, row_id, action, actor_id, new_data)
    select v_org, 'organizations', v_org, 'demo_exit', v_uid, '{}'::jsonb where exists (select 1 from organizations where id = v_org and is_demo);
  end if;
end $$;

-- FUNCTION: admin_demo_seed(uuid)
CREATE FUNCTION public.admin_demo_seed(p_org uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $_$
declare o organizations%rowtype; v_company uuid; v_branch uuid; v_wh uuid; v_cat uuid; r record; v_pid uuid; v_route uuid; v_n int := 0; blob text;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  select * into o from organizations where id = p_org and is_demo;
  if not found then raise exception 'Solo los negocios de demostración'; end if;
  select id into v_company from companies where org_id = p_org and deleted_at is null order by created_at limit 1;
  select id into v_branch from branches where org_id = p_org and deleted_at is null order by created_at limit 1;
  select id into v_wh from warehouses where branch_id = v_branch and deleted_at is null order by is_default desc limit 1;
  blob := $b$grocery|Arroz 1 kg|9|7|g
grocery|Aceite 1 L|16|13|g
grocery|Azúcar 1 kg|8|6.5|g
grocery|Leche 1 L|7.5|6|g
grocery|Fideo 400 g|5|3.8|g
grocery|Gaseosa 2 L|13|10|g
hardware|Cemento 50 kg|62|55|g
hardware|Clavos 1 kg|14|10|g
hardware|Martillo|35|25|g
hardware|Pintura látex 4 L|140|110|g
hardware|Cinta métrica|12|8|g
hardware|Foco LED 9 W|10|6|g
pharmacy|Paracetamol 500 mg x10|6|4|g
pharmacy|Alcohol 70° 500 ml|12|8|g
pharmacy|Barbijo caja x50|25|16|g
pharmacy|Vitamina C x30|28|19|g
pharmacy|Gasa estéril|4|2.5|g
pharmacy|Termómetro digital|30|20|g
clothing|Polera algodón|60|35|g
clothing|Jean clásico|160|95|g
clothing|Zapatilla deportiva|280|180|g
clothing|Gorra|40|22|g
clothing|Chompa|140|85|g
clothing|Medias x3|25|12|g
tech|Funda de celular|30|15|g
tech|Cargador rápido|60|35|g
tech|Audífonos|80|45|g
tech|Protector de pantalla|20|8|g
tech|Cable USB-C|25|12|g
tech|Power bank 10000 mAh|150|95|g
auto_parts|Filtro de aire|45|30|g
auto_parts|Pastillas de freno|120|80|g
auto_parts|Bujía|25|15|g
auto_parts|Aceite 20W50 1 L|55|40|g
auto_parts|Batería 12 V|520|400|g
auto_parts|Escobilla limpiaparabrisas|35|20|g
bakery|Pan francés|0.8|0.4|g
bakery|Torta mediana|90|55|g
bakery|Empanada|7|4|g
bakery|Pastel individual|12|6|g
bakery|Pan integral|1.2|0.7|g
bakery|Galletas bolsa|10|6|g
stationery|Cuaderno universitario|12|7|g
stationery|Bolígrafos x12|18|10|g
stationery|Resma papel carta|55|42|g
stationery|Mochila escolar|120|75|g
stationery|Caja de regalo|45|25|g
stationery|Pegamento|6|3|g
agro|Alimento balanceado 25 kg|190|150|g
agro|Vacuna 12 dosis|85|60|g
agro|Semilla de maíz 1 kg|30|20|g
agro|Fertilizante 10 kg|110|80|g
agro|Antiparasitario|45|30|g
agro|Collar para perro|35|20|g
wholesale|Caja de gaseosa x12|85|70|g
wholesale|Bolsa de arroz 50 kg|380|330|g
wholesale|Caja de aceite x12|190|160|g
wholesale|Bolsa de azúcar 50 kg|340|300|g
wholesale|Pack de fideo x20|60|48|g
wholesale|Caja de galletas x24|70|55|g
credit_sales|Refrigerador|2800|2200|g
credit_sales|Cocina 4 hornallas|1800|1400|g
credit_sales|Lavadora|2400|1900|g
credit_sales|Televisor 43 pulgadas|2600|2000|g
credit_sales|Colchón 2 plazas|1500|1100|g
credit_sales|Ventilador|220|150|g
restaurant|Silpancho|38|0|k
restaurant|Pique macho|55|0|k
restaurant|Sopa de maní|28|0|k
restaurant|Milanesa|40|0|k
restaurant|Jugo natural|15|0|b
restaurant|Café|10|0|b
fast_food|Hamburguesa clásica|25|0|k
fast_food|Hamburguesa doble|35|0|k
fast_food|Salchipapa|22|0|k
fast_food|Pollo broaster|30|0|k
fast_food|Gaseosa|10|0|b
fast_food|Papas fritas|12|0|k
mechanic|Cambio de aceite|120|0|s
mechanic|Alineación y balanceo|150|0|s
mechanic|Revisión de frenos|100|0|s
mechanic|Diagnóstico con scanner|80|0|s
mechanic|Filtro de aceite|35|22|g
mechanic|Aceite 20W50 1 L|55|40|g
tech_repair|Diagnóstico|30|0|s
tech_repair|Cambio de pantalla|250|0|s
tech_repair|Cambio de batería|120|0|s
tech_repair|Formateo de PC|80|0|s
tech_repair|Limpieza interna|60|0|s
tech_repair|Instalación de software|50|0|s
tech_repair|Funda de silicona|35|15|g
tech_repair|Vidrio templado|25|8|g
tech_repair|Cargador 20 W|80|45|g
tech_repair|Cable USB-C|30|12|g
tech_repair|Pantalla Samsung A52 (repuesto)|180|120|g
tech_repair|Batería iPhone 11 (repuesto)|90|55|g
beauty|Corte de cabello|40|0|s
beauty|Tinte|120|0|s
beauty|Manicure|50|0|s
beauty|Corte de barba|30|0|s
beauty|Peinado|70|0|s
beauty|Tratamiento capilar|90|0|s
health|Consulta general|100|0|s
health|Sesión de fisioterapia|120|0|s
health|Control de seguimiento|60|0|s
health|Limpieza dental|150|0|s
health|Certificado médico|50|0|s
health|Curación|40|0|s
gym|Mensualidad|200|0|s
gym|Pase diario|25|0|s
gym|Clase grupal|30|0|s
gym|Plan trimestral|540|0|s
gym|Inscripción|50|0|s
gym|Entrenador personal|80|0|s
education|Matrícula|100|0|s
education|Curso de inglés mensual|250|0|s
education|Taller de computación|180|0|s
education|Reforzamiento escolar|120|0|s
education|Certificado|40|0|s
education|Material de estudio|60|0|s
laundry|Lavado por kilo|12|0|s
laundry|Planchado por prenda|5|0|s
laundry|Tintorería por saco|60|0|s
laundry|Lavado de edredón|80|0|s
laundry|Teñido|40|0|s
laundry|Remiendo|15|0|s
lodging|Habitación simple|180|0|s
lodging|Habitación doble|280|0|s
lodging|Suite|450|0|s
lodging|Desayuno|35|0|s
lodging|Servicio de lavandería|30|0|s
lodging|Salida tardía|50|0|s
transport|Envío local|25|0|s
transport|Envío interdepartamental|60|0|s
transport|Flete en camioneta|150|0|s
transport|Mensajería express|40|0|s
transport|Embalaje|15|0|s
transport|Seguro de carga|30|0|s$b$;

  if module_enabled(p_org, 'retail') or module_enabled(p_org, 'inventory') or module_enabled(p_org, 'restaurant') or module_enabled(p_org, 'workshop') then
    insert into product_categories (org_id, company_id, name, position) values (p_org, v_company, 'General', 0) returning id into v_cat;
    for r in select split_part(l, '|', 1) niche, split_part(l, '|', 2) pname, split_part(l, '|', 3)::numeric price, split_part(l, '|', 4)::numeric cost, split_part(l, '|', 5) kind
               from regexp_split_to_table(blob, E'\n') l where split_part(l, '|', 1) = o.demo_niche loop
      v_n := v_n + 1;
      insert into products (org_id, company_id, sku, name, unit_price, currency, category_id, product_type, track_stock, unit, cost, kitchen_station, is_sellable, min_stock)
      values (p_org, v_company, 'DEMO-' || lpad(v_n::text, 3, '0'), r.pname, r.price, 'BOB', v_cat,
              case when r.kind = 's' then 'service' else 'good' end::product_type,
              r.kind = 'g' and v_wh is not null, case when r.kind = 's' then 'servicio' else 'unidad' end, r.cost,
              case r.kind when 'k' then 'kitchen' when 'b' then 'bar' end, true, case when r.kind = 'g' then 5 else 0 end)
      returning id into v_pid;
      if r.kind = 'g' and v_wh is not null then
        insert into stock_movements (org_id, company_id, branch_id, warehouse_id, product_id, movement_type, qty, unit_cost, note)
        values (p_org, v_company, v_branch, v_wh, v_pid, 'initial', 40, nullif(r.cost, 0), 'Existencia inicial de demostración');
      end if;
    end loop;
  end if;

  if module_enabled(p_org, 'restaurant') then
    for r in select g from generate_series(1, 6) g loop
      insert into dining_tables (org_id, company_id, branch_id, name, seats) values (p_org, v_company, v_branch, 'Mesa ' || r.g, 4);
    end loop;
  end if;

  if module_enabled(p_org, 'purchasing') then
    insert into suppliers (org_id, company_id, name, phone, payment_terms_days) values
      (p_org, v_company, 'Proveedor Demo 1', '000 00001', 0), (p_org, v_company, 'Proveedor Demo 2', '000 00002', 15);
  end if;

  -- Clientes de ejemplo (en cobranza se reparten en dos rutas)
  if module_enabled(p_org, 'field_collection') then
    insert into collection_routes (org_id, company_id, branch_id, name, zone_code) values
      (p_org, v_company, v_branch, 'Ruta Centro', 'C'), (p_org, v_company, v_branch, 'Ruta Norte', 'N');
  end if;
  for r in select * from (values (1, 'Juan Pérez', 'Av. Principal 120'), (2, 'María Gómez', 'Calle 6 de Agosto 45'), (3, 'Carlos Rojas', 'Zona Norte, Calle 3'),
                                 (4, 'Ana Quispe', 'Barrio Central 88'), (5, 'Luis Mamani', 'Av. Circunvalación 300'), (6, 'Rosa Flores', 'Calle Comercio 17')) c(n, nm, ad) loop
    v_route := null;
    if module_enabled(p_org, 'field_collection') then
      select id into v_route from collection_routes where org_id = p_org and name = case when r.n <= 3 then 'Ruta Centro' else 'Ruta Norte' end and deleted_at is null limit 1;
    end if;
    insert into customers (org_id, company_id, branch_id, route_id, name, phone, address, credit_status)
    values (p_org, v_company, v_branch, v_route, r.nm, '000 0000' || r.n, r.ad, 'approved');
  end loop;
end $_$;

-- FUNCTION: admin_demo_seed_comida(uuid)
CREATE FUNCTION public.admin_demo_seed_comida(p_org uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o organizations%rowtype;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  select * into o from organizations where id = p_org and is_demo;
  if not found then raise exception 'Solo los negocios de demostración'; end if;
  if o.demo_niche not in ('restaurant', 'fast_food') then return; end if;
  update organizations
     set services = services || jsonb_build_object('tips', true, 'reservations', true, 'split', true, 'mods', true, 'delivery', true)
   where id = p_org;
  update branches set delivery_enabled = true where org_id = p_org and deleted_at is null and is_active;
  perform admin_demo_seed_comida_datos(p_org);
end $$;

-- FUNCTION: admin_demo_seed_comida_datos(uuid)
CREATE FUNCTION public.admin_demo_seed_comida_datos(p_org uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $_$
declare o organizations%rowtype; v_company uuid; v_branch uuid; v_wh uuid; r record; v_pid uuid; v_g uuid; v_n int := 0; blob text; rec text;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  select * into o from organizations where id = p_org and is_demo;
  if not found then raise exception 'Solo los negocios de demostración'; end if;
  if o.demo_niche not in ('restaurant', 'fast_food') then return; end if;
  if exists (select 1 from products where org_id = p_org and product_type = 'ingredient' and deleted_at is null) then return; end if;
  select id into v_company from companies where org_id = p_org and deleted_at is null order by created_at limit 1;
  select id into v_branch from branches where org_id = p_org and deleted_at is null order by created_at limit 1;
  select id into v_wh from warehouses where branch_id = v_branch and deleted_at is null order by is_default desc limit 1;

  blob := case o.demo_niche
    when 'restaurant' then $b$Carne de res|kg|55
Arroz|kg|9
Papa|kg|5
Huevo|unidad|1.2
Maní molido|kg|30
Fruta para jugo|kg|12
Café molido|kg|90
Harina de trigo|kg|7$b$
    else $b$Carne molida|kg|45
Pan de hamburguesa|unidad|1.5
Queso laminado|kg|40
Papa|kg|5
Pollo|kg|22
Aceite|l|16
Gaseosa botella|unidad|6$b$ end;

  for r in select split_part(l, '|', 1) nm, split_part(l, '|', 2) un, split_part(l, '|', 3)::numeric cost
             from regexp_split_to_table(blob, E'\n') l loop
    v_n := v_n + 1;
    insert into products (org_id, company_id, sku, name, unit_price, currency, category_id, product_type, track_stock, unit, cost, is_sellable, min_stock)
    values (p_org, v_company, 'DEMO-I' || lpad(v_n::text, 2, '0'), r.nm, 0, 'BOB', null, 'ingredient', v_wh is not null, r.un, r.cost, false, 5)
    returning id into v_pid;
    if v_wh is not null then
      insert into stock_movements (org_id, company_id, branch_id, warehouse_id, product_id, movement_type, qty, unit_cost, note)
      values (p_org, v_company, v_branch, v_wh, v_pid, 'initial', 30, r.cost, 'Existencia inicial de demostración');
    end if;
  end loop;

  rec := case o.demo_niche
    when 'restaurant' then $b$Silpancho|Carne de res|0.15
Silpancho|Arroz|0.12
Silpancho|Papa|0.2
Silpancho|Huevo|1
Pique macho|Carne de res|0.25
Pique macho|Papa|0.25
Pique macho|Huevo|1
Sopa de maní|Maní molido|0.06
Sopa de maní|Papa|0.15
Milanesa|Carne de res|0.18
Milanesa|Harina de trigo|0.03
Milanesa|Arroz|0.12
Jugo natural|Fruta para jugo|0.25
Café|Café molido|0.02$b$
    else $b$Hamburguesa clásica|Carne molida|0.12
Hamburguesa clásica|Pan de hamburguesa|1
Hamburguesa clásica|Queso laminado|0.02
Hamburguesa doble|Carne molida|0.24
Hamburguesa doble|Pan de hamburguesa|1
Hamburguesa doble|Queso laminado|0.04
Salchipapa|Papa|0.3
Salchipapa|Aceite|0.05
Pollo broaster|Pollo|0.35
Pollo broaster|Aceite|0.05
Papas fritas|Papa|0.25
Papas fritas|Aceite|0.04
Gaseosa|Gaseosa botella|1$b$ end;
  insert into recipes (org_id, product_id, ingredient_id, qty)
  select p_org, d.id, i.id, split_part(l, '|', 3)::numeric
    from regexp_split_to_table(rec, E'\n') l
    join products d on d.org_id = p_org and d.deleted_at is null and d.product_type <> 'ingredient' and d.name = split_part(l, '|', 1)
    join products i on i.org_id = p_org and i.deleted_at is null and i.product_type = 'ingredient' and i.name = split_part(l, '|', 2)
  on conflict (product_id, ingredient_id) do nothing;

  if o.demo_niche = 'restaurant' then
    insert into modifier_groups (org_id, company_id, name, min_select, max_select, sort) values (p_org, v_company, 'Extras', 0, 0, 1) returning id into v_g;
    insert into modifier_options (org_id, group_id, name, price_delta, sort) values
      (p_org, v_g, 'Sin cebolla', 0, 1), (p_org, v_g, 'Huevo extra', 4, 2), (p_org, v_g, 'Porción de arroz extra', 5, 3);
    insert into product_modifier_groups (org_id, product_id, group_id)
    select p_org, id, v_g from products where org_id = p_org and deleted_at is null and name in ('Silpancho', 'Pique macho', 'Milanesa');
  else
    insert into modifier_groups (org_id, company_id, name, min_select, max_select, sort) values (p_org, v_company, 'Extras', 0, 0, 1) returning id into v_g;
    insert into modifier_options (org_id, group_id, name, price_delta, sort) values
      (p_org, v_g, 'Sin cebolla', 0, 1), (p_org, v_g, 'Queso extra', 3, 2), (p_org, v_g, 'Salsa picante', 0, 3);
    insert into product_modifier_groups (org_id, product_id, group_id)
    select p_org, id, v_g from products where org_id = p_org and deleted_at is null and name in ('Hamburguesa clásica', 'Hamburguesa doble', 'Salchipapa');
  end if;
end $_$;

-- FUNCTION: admin_demo_state()
CREATE FUNCTION public.admin_demo_state() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case when not is_platform_admin() then null else (
    select jsonb_build_object('org', m.org_id, 'role', m.role, 'niche', o.demo_niche, 'name', o.name)
      from memberships m join organizations o on o.id = m.org_id and o.is_demo
     where m.user_id = auth.uid() and m.is_active and m.deleted_at is null
     order by m.created_at desc limit 1) end;
$$;

-- FUNCTION: admin_extend_trial(uuid, integer)
CREATE FUNCTION public.admin_extend_trial(p_org uuid, p_days integer) RETURNS date
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o organizations%rowtype; v_end date;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  if p_days is null or p_days not between 1 and 60 then raise exception 'TRIAL_DAYS_INVALID'; end if;
  select * into o from organizations where id = p_org and deleted_at is null for update;
  if not found then raise exception 'Organización inexistente'; end if;
  if o.is_demo then raise exception 'TRIAL_DEMO'; end if;
  if exists (select 1 from subscription_events e where e.org_id = p_org and e.status = 'paid'
              and not exists (select 1 from subscription_voids v where v.event_id = e.id)) then
    raise exception 'TRIAL_ALREADY_PAID';
  end if;
  v_end := greatest(coalesce(o.next_billing_date, o.trial_ends_at::date, current_date), current_date) + p_days;
  update organizations
     set trial_ends_at = v_end::timestamp at time zone 'UTC', next_billing_date = v_end,
         subscription_status = 'active', grace_ends_at = null
   where id = p_org;
  return v_end;
end $$;

-- FUNCTION: admin_log_reminder(uuid, text)
CREATE FUNCTION public.admin_log_reminder(p_org uuid, p_subject text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  if not exists (select 1 from organizations where id = p_org and deleted_at is null) then raise exception 'Organización inexistente'; end if;
  insert into audit_log (org_id, table_name, row_id, action, actor_id, new_data)
  values (p_org, 'organizations', p_org, 'reminder_sent', auth.uid(), jsonb_build_object('subject', left(coalesce(p_subject, ''), 150)));
end $$;

-- FUNCTION: admin_org_overview()
CREATE FUNCTION public.admin_org_overview() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v jsonb;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'org_id', o.id,
    'signup_country', o.signup_country,
    'signup_city', o.signup_city,
    'companies', coalesce((select jsonb_agg(jsonb_build_object(
        'name', c.legal_name, 'type', c.business_type, 'cats', coalesce(c.business_categories,'{}'),
        'branches', coalesce((select jsonb_agg(b.name order by b.created_at) from branches b where b.company_id=c.id and b.deleted_at is null),'[]'::jsonb))
        order by c.created_at) from companies c where c.org_id=o.id and c.deleted_at is null),'[]'::jsonb),
    'modules', coalesce((select jsonb_agg(m.module order by m.module) from org_modules m where m.org_id=o.id and m.enabled),'[]'::jsonb),
    'roles', coalesce((select jsonb_object_agg(r.role, r.n) from (select mm.role::text role, count(distinct mm.user_id) n from memberships mm where mm.org_id=o.id and mm.deleted_at is null and coalesce(mm.is_active,true) group by mm.role) r),'{}'::jsonb),
    'users', (select count(distinct mm.user_id) from memberships mm where mm.org_id=o.id and mm.deleted_at is null and coalesce(mm.is_active,true)),
    'limits', (select jsonb_build_object('companies',p.max_companies,'branches',p.max_branches,'users',p.max_users) from plans p where p.id=o.plan_id)
  ) order by o.created_at desc),'[]'::jsonb) into v
  from organizations o where o.deleted_at is null;
  return v;
end $$;

-- FUNCTION: admin_org_usage()
CREATE FUNCTION public.admin_org_usage() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
      'org_id', o.id, 'name', o.name, 'plan', p.name,
      'users', l.used_users, 'max_users', l.max_users,
      'branches', l.used_branches, 'max_branches', l.max_branches,
      'companies', l.used_companies, 'max_companies', l.max_companies,
      'storage_mb', round(coalesce((select sum((so.metadata->>'size')::numeric) from storage.objects so where (storage.foldername(so.name))[1] = o.id::text),0) / 1048576.0, 2),
      'max_storage_mb', l.max_storage_mb,
      'ai_used', ai_used_this_month(o.id), 'ai_quota', o.ai_monthly_quota) order by o.name)
    from organizations o join plans p on p.id = o.plan_id
    cross join lateral org_limits(o.id) l
   where o.deleted_at is null), '[]'::jsonb);
end $$;

-- FUNCTION: admin_payment_methods()
CREATE FUNCTION public.admin_payment_methods() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  return coalesce((select value from platform_settings where key = 'payment_methods'), '{"card": true, "transfer": true, "others": []}'::jsonb);
end $$;

-- FUNCTION: admin_payment_proofs(text)
CREATE FUNCTION public.admin_payment_proofs(p_status text DEFAULT 'pending'::text) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not staff_can('billing_proofs') then raise exception 'PERM_DENIED'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', pp.id, 'at', pp.created_at, 'org_id', o.id, 'org', o.name,
            'email', o.billing_email, 'plan', pl.name, 'plan_usd', pl.price_usd, 'months', pp.months, 'amount', pp.amount,
            'currency', pp.currency, 'reference', pp.reference, 'path', pp.file_path, 'status', pp.status, 'note', pp.note, 'method', pp.method, 'method_name', (select o->>'name' from platform_settings ps, jsonb_array_elements(coalesce(ps.value->'others', '[]'::jsonb)) o where ps.key = 'payment_methods' and o->>'id' = pp.method limit 1)) order by pp.created_at)
     from payment_proofs pp join organizations o on o.id = pp.org_id left join plans pl on pl.id = o.plan_id
    where pp.status = coalesce(p_status, 'pending')), '[]'::jsonb);
end $$;

-- FUNCTION: admin_pilots()
CREATE FUNCTION public.admin_pilots() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'org_id', o.id, 'name', o.name, 'plan', p.name, 'price_usd', p.price_usd,
             'price_now', org_price_usd(o.id), 'is_pilot', o.is_pilot,
             'pilot_ends', case when o.is_pilot then o.founder_until end,
             'founder_discount_pct', o.founder_discount_pct,
             'founder_until', o.founder_until, 'referral_credit_pct', o.referral_credit_pct, 'next_billing_date', o.next_billing_date,
             'currency', org_billing_currency(o.id), 'price_local', org_price_local(o.id),
             'list_local', round(org_base_price(o.id) + org_addons_usd(o.id) * usd_rate(org_billing_currency(o.id)), 2),
             'status', o.subscription_status,
             'last_payment', (select max(created_at) from subscription_events e
                               where e.org_id = o.id and e.status = 'paid' and not exists (select 1 from subscription_voids v where v.event_id = e.id)))
           order by o.is_pilot desc, o.created_at desc)
      from organizations o join plans p on p.id = o.plan_id where o.deleted_at is null), '[]'::jsonb);
end $$;

-- FUNCTION: admin_plans()
CREATE FUNCTION public.admin_plans() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object(
            'code', p.code, 'name', p.name, 'price_usd', p.price_usd, 'price_global_usd', p.price_global_usd,
            'max_companies', p.max_companies, 'max_branches', p.max_branches, 'max_users', p.max_users,
            'max_storage_mb', p.max_storage_mb, 'max_store_products', p.max_store_products,
            'chat_retention_days', p.chat_retention_days,
            'orgs', (select count(*) from organizations o where o.plan_id = p.id and o.deleted_at is null))
            order by p.price_usd), '[]'::jsonb) from plans p where p.is_active);
end $$;

-- FUNCTION: admin_purge_org(uuid, text, uuid)
CREATE FUNCTION public.admin_purge_org(p_org uuid, p_confirm text, p_actor uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $_$
declare v_name text; v_users uuid[]; t record; v_left int; v_pass int := 0; v_progress boolean;
        v_n int; v_total int := 0; v_stuck text; v_files int := 0;
begin
  perform purge_assert(p_actor);
  select name into v_name from organizations where id = p_org;
  if v_name is null then raise exception 'Organización inexistente'; end if;
  if trim(coalesce(p_confirm, '')) <> v_name then raise exception 'PURGE_NAME_MISMATCH'; end if;
  if exists (select 1 from profiles where id = p_actor and org_id = p_org) then
    raise exception 'No puedes borrar tu propia organización';
  end if;

  select array_agg(id) into v_users from profiles
   where org_id = p_org and id not in (select user_id from platform_admins);

  perform set_config('veltrix.purge', 'on', true);

  delete from chat_reads where channel_id in (select id from chat_channels where org_id = p_org);
  delete from chat_members where channel_id in (select id from chat_channels where org_id = p_org);

  loop
    v_pass := v_pass + 1; v_progress := false; v_left := 0;
    for t in
      select c.table_name
        from information_schema.columns c
        join information_schema.tables tt on tt.table_schema = c.table_schema and tt.table_name = c.table_name
       where c.table_schema = 'public' and c.column_name = 'org_id' and tt.table_type = 'BASE TABLE'
         and c.table_name not in ('organizations', 'profiles')
    loop
      begin
        execute format('delete from %I where org_id = $1', t.table_name) using p_org;
        get diagnostics v_n = row_count;
        if v_n > 0 then v_progress := true; v_total := v_total + v_n; end if;
      exception when foreign_key_violation then
        v_left := v_left + 1; v_stuck := t.table_name;
      end;
    end loop;
    exit when v_left = 0;
    if not v_progress or v_pass > 20 then raise exception 'PURGE_STUCK %', v_stuck; end if;
  end loop;

  delete from profiles where org_id = p_org;
  delete from organizations where id = p_org;

  begin
    delete from auth.users where id = any(coalesce(v_users, '{}'));
  exception when others then null;
  end;
  begin
    delete from storage.objects where name like p_org::text || '/%';
  exception when others then
    select count(*) into v_files from storage.objects where name like p_org::text || '/%';
  end;

  return jsonb_build_object('name', v_name, 'rows', v_total, 'users', coalesce(array_length(v_users, 1), 0),
                            'files_left', v_files);
end $_$;

-- FUNCTION: admin_record_payment(uuid, numeric, integer, text, text, text, numeric, text)
CREATE FUNCTION public.admin_record_payment(p_org uuid, p_amount numeric, p_months integer DEFAULT 1, p_ref text DEFAULT NULL::text, p_method text DEFAULT NULL::text, p_currency text DEFAULT NULL::text, p_amount_paid numeric DEFAULT NULL::numeric, p_note text DEFAULT NULL::text) RETURNS date
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not staff_can('billing_pay') then raise exception 'PERM_DENIED'; end if;
  return billing_record_payment(p_org, p_amount, p_months, p_ref, p_method, p_currency, p_amount_paid, p_note);
end $$;

-- FUNCTION: admin_save_addon(text, numeric, numeric, integer)
CREATE FUNCTION public.admin_save_addon(p_code text, p_price_usd numeric, p_price_global_usd numeric, p_max_units integer) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  if p_price_usd < 0 or p_price_global_usd < 0 or p_max_units not between 0 and 500 then raise exception 'ADDON_INVALID'; end if;
  update addons set price_usd = round(p_price_usd, 2), price_global_usd = round(p_price_global_usd, 2),
         max_units = p_max_units, updated_at = now()
   where code = p_code;
  if not found then raise exception 'Extra inexistente'; end if;
end $$;

-- FUNCTION: admin_save_plan(text, text, numeric, numeric, integer, integer, integer, integer, integer, integer)
CREATE FUNCTION public.admin_save_plan(p_code text, p_name text, p_price_usd numeric, p_price_global_usd numeric, p_max_companies integer, p_max_branches integer, p_max_users integer, p_max_storage_mb integer, p_max_store_products integer, p_chat_retention_days integer) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'Indique el nombre'; end if;
  if p_price_usd is null or p_price_usd < 0 or p_price_global_usd is null or p_price_global_usd < 0 then
    raise exception 'PLAN_PRICE_INVALID';
  end if;
  if least(p_max_companies, p_max_branches, p_max_users, p_max_storage_mb, p_max_store_products, p_chat_retention_days) < 1 then
    raise exception 'PLAN_LIMIT_INVALID';
  end if;
  update plans set name = trim(p_name), price_usd = round(p_price_usd, 2), price_global_usd = round(p_price_global_usd, 2),
         max_companies = p_max_companies, max_branches = p_max_branches, max_users = p_max_users,
         max_storage_mb = p_max_storage_mb, max_store_products = p_max_store_products,
         chat_retention_days = p_chat_retention_days, updated_at = now()
   where code = p_code;
  if not found then raise exception 'Plan inexistente'; end if;
end $$;

-- FUNCTION: admin_send_reminder(uuid, text, text)
CREATE FUNCTION public.admin_send_reminder(p_org uuid, p_title text, p_body text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_ids uuid[];
begin
  if not staff_can('billing_remind') then raise exception 'PERM_DENIED'; end if;
  if not exists (select 1 from organizations where id = p_org and deleted_at is null) then raise exception 'Organización inexistente'; end if;
  if coalesce(btrim(p_title), '') = '' or coalesce(btrim(p_body), '') = '' then raise exception 'REMINDER_TEXT_REQUIRED'; end if;
  with ins as (
    insert into platform_notices (org_id, user_id, kind, title, body, created_by)
    select distinct on (m.user_id) p_org, m.user_id, 'payment_reminder', left(btrim(p_title), 150), left(btrim(p_body), 2000), auth.uid()
      from memberships m join profiles pr on pr.id = m.user_id
     where m.org_id = p_org and m.role = 'owner' and m.is_active and m.deleted_at is null and pr.is_active
    returning id)
  select array_agg(id) into v_ids from ins;
  if v_ids is null then raise exception 'REMINDER_NO_OWNER'; end if;
  insert into audit_log (org_id, table_name, row_id, action, actor_id, new_data)
  values (p_org, 'organizations', p_org, 'reminder_sent', auth.uid(),
          jsonb_build_object('subject', left(btrim(p_title), 150), 'channel', 'app', 'owners', cardinality(v_ids)));
  return jsonb_build_object('sent', cardinality(v_ids), 'ids', to_jsonb(v_ids));
end $$;

-- FUNCTION: admin_set_payment_methods(jsonb)
CREATE FUNCTION public.admin_set_payment_methods(p_value jsonb) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  if jsonb_typeof(coalesce(p_value, '{}')) <> 'object' or jsonb_typeof(coalesce(p_value->'others', '[]')) <> 'array'
     or jsonb_array_length(coalesce(p_value->'others', '[]')) > 12 then raise exception 'Datos inválidos'; end if;
  insert into platform_settings (key, value, updated_at) values ('payment_methods', p_value, now())
  on conflict (key) do update set value = excluded.value, updated_at = now();
end $$;

-- FUNCTION: admin_set_pilot(uuid, date, integer)
CREATE FUNCTION public.admin_set_pilot(p_org uuid, p_until date, p_discount_pct integer) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_paid_until date; v_next date;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  if p_until is null or p_until <= current_date or p_until > current_date + 730 then raise exception 'PILOT_UNTIL_INVALID'; end if;
  if p_discount_pct is null or p_discount_pct not between 0 and 100 then raise exception 'PILOT_DISCOUNT_INVALID'; end if;
  perform 1 from organizations where id = p_org and deleted_at is null for update;
  if not found then raise exception 'Organización inexistente'; end if;
  -- Hasta dónde cubren los pagos válidos de la cuenta
  select max(e.period_end) into v_paid_until from subscription_events e
   where e.org_id = p_org and e.status = 'paid' and not exists (select 1 from subscription_voids v where v.event_id = e.id);
  -- Al 100 % el próximo cobro es al terminar el piloto; con menos, desde hoy, salvo lo ya pagado
  v_next := case when p_discount_pct = 100 then greatest(p_until, coalesce(v_paid_until, p_until))
                 else greatest(coalesce(v_paid_until, current_date), current_date) end;
  update organizations
     set is_pilot = true,
         founder_discount_pct = p_discount_pct,
         founder_until = p_until,
         trial_ends_at = p_until::timestamp at time zone 'UTC',
         next_billing_date = v_next,
         subscription_status = 'active',
         grace_ends_at = null
   where id = p_org;
  return jsonb_build_object('pilot_until', p_until, 'discount_pct', p_discount_pct,
    'next_charge', case when p_discount_pct < 100 then v_next end,
    'price_now', org_price_local(p_org), 'currency', org_billing_currency(p_org));
end $$;

-- FUNCTION: admin_set_transfer_info(jsonb)
CREATE FUNCTION public.admin_set_transfer_info(p_value jsonb) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  insert into platform_settings (key, value, updated_at) values ('transfer', coalesce(p_value, '{}'::jsonb), now())
  on conflict (key) do update set value = excluded.value, updated_at = now();
end $$;

-- FUNCTION: admin_void_payment(uuid, text)
CREATE FUNCTION public.admin_void_payment(p_event uuid, p_reason text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare e subscription_events%rowtype; o organizations%rowtype; v_new date; v_other boolean; v_grace timestamptz; v_prev text;
        v_routes int;
begin
  if not staff_can('billing_void') then raise exception 'PERM_DENIED'; end if;
  if length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'VOID_REASON_REQUIRED'; end if;
  select * into e from subscription_events where id = p_event;
  if not found or e.status <> 'paid' or exists (select 1 from subscription_voids v where v.event_id = e.id) then
    raise exception 'VOID_NOT_ALLOWED';
  end if;
  if e.gateway not in ('manual', 'qr') then raise exception 'VOID_GATEWAY'; end if;
  select * into o from organizations where id = e.org_id and deleted_at is null for update;
  if not found then raise exception 'Organización inexistente'; end if;
  if e.period_end is distinct from o.next_billing_date
     or exists (select 1 from subscription_events x where x.org_id = e.org_id and x.status = 'paid' and x.created_at > e.created_at
                  and not exists (select 1 from subscription_voids v where v.event_id = x.id)) then
    raise exception 'VOID_ONLY_LAST';
  end if;
  -- Cobro de rutas extra: las rutas vuelven a las de antes, si la cuenta ya no las usa
  if e.kind = 'extra_routes' then
    v_routes := (e.prev_state->>'street_collectors')::int;
    if v_routes is not null and street_routes_used(e.org_id) > v_routes then raise exception 'VOID_ROUTES_IN_USE:%', v_routes; end if;
  end if;
  insert into subscription_voids (event_id, org_id, reason) values (e.id, e.org_id, trim(p_reason));
  -- Vuelve a como estaba antes del pago (prev_state); los pagos viejos sin ese dato vuelven al inicio de su periodo
  v_new := coalesce((e.prev_state->>'next_billing_date')::date, e.period_start, current_date);
  v_grace := (e.prev_state->>'grace_ends_at')::timestamptz;
  v_prev := e.prev_state->>'status';
  v_other := exists (select 1 from subscription_events x where x.org_id = e.org_id and x.status = 'paid' and x.id <> e.id
                       and not exists (select 1 from subscription_voids v where v.event_id = x.id));
  perform set_config('veltrix.billing', 'on', true);
  update organizations
     set next_billing_date = v_new,
         street_collectors = case when e.kind = 'extra_routes' and v_routes is not null then v_routes else street_collectors end,
         is_pilot = case when coalesce((e.prev_state->>'is_pilot')::boolean, false) and not v_other then true else is_pilot end,
         subscription_status = case when v_new >= current_date then 'active'
                                    when v_prev = 'past_due_grace' and v_grace > now() then 'past_due_grace'
                                    else 'suspended' end::subscription_status,
         grace_ends_at = case when v_new >= current_date then null
                              when v_prev in ('suspended', 'past_due_grace') and v_grace is not null then v_grace
                              else now() end
   where id = e.org_id;
  perform set_config('veltrix.billing', 'off', true);
  return jsonb_build_object('next_billing_date', v_new, 'read_only', v_new < current_date and v_prev is distinct from 'past_due_grace');
end $$;

-- FUNCTION: apply_referral(text)
CREATE FUNCTION public.apply_referral(p_code text) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_org uuid; v_ref uuid; o organizations%rowtype;
begin
  select org_id into v_org from profiles where id = auth.uid();
  if v_org is null or not is_org_owner(v_org) then return false; end if;
  select * into o from organizations where id = v_org;
  if o.referred_by is not null or o.created_at < now() - interval '2 days'
     or exists (select 1 from subscription_events e where e.org_id = v_org and e.status = 'paid' and not exists (select 1 from subscription_voids v where v.event_id = e.id)) then
    return false;
  end if;
  select id into v_ref from organizations
   where referral_code = upper(trim(coalesce(p_code, ''))) and deleted_at is null;
  if v_ref is null or v_ref = v_org then return false; end if;

  perform set_config('veltrix.billing', 'on', true);
  update organizations
     set referred_by = v_ref,
         trial_ends_at = greatest(coalesce(trial_ends_at, now()), created_at + interval '7 days'),
         next_billing_date = greatest(coalesce(next_billing_date, current_date), (created_at + interval '7 days')::date)
   where id = v_org;
  perform set_config('veltrix.billing', 'off', true);
  return true;
end $$;

-- FUNCTION: auto_purge_candidates(boolean)
CREATE FUNCTION public.auto_purge_candidates(p_all boolean DEFAULT false) RETURNS TABLE(org_id uuid, name text, suspended_since timestamp with time zone, delete_on timestamp with time zone)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare d int;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Solo el servidor'; end if;
  select days into d from purge_auto_settings;
  return query
    select x.id, x.name, x.s, x.s + make_interval(days => x.dias)
      from (
        select o.id, o.name, coalesce(o.grace_ends_at, o.updated_at) as s,
               -- Días en solo lectura antes del borrado: los de cobranza en calle o los del plan; sin plan, el general
               coalesce(case when module_enabled(o.id, 'field_collection') then (select sp.purge_after_days from street_plan sp where sp.id) end,
                        pl.purge_after_days, d) as dias
          from organizations o left join plans pl on pl.id = o.plan_id
         where o.subscription_status = 'suspended' and o.deleted_at is null and not o.is_pilot
           and not exists (select 1 from profiles p join platform_admins a on a.user_id = p.id where p.org_id = o.id)
      ) x
     where p_all or x.s + make_interval(days => x.dias) <= now()
     order by 3;
end $$;

-- FUNCTION: auto_purge_org(uuid)
CREATE FUNCTION public.auto_purge_org(p_org uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_name text; v_actor uuid; r jsonb;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Solo el servidor'; end if;
  if not (select enabled from purge_auto_settings) then raise exception 'AUTO_OFF'; end if;
  select c.name into v_name from auto_purge_candidates(false) c where c.org_id = p_org;
  if v_name is null then raise exception 'AUTO_NOT_DUE'; end if;
  select user_id into v_actor from platform_admins order by user_id limit 1;
  r := admin_purge_org(p_org, v_name, v_actor);
  insert into purge_log (actor, org_id, org_name, action, ok, detail) values (null, p_org, v_name, 'auto', true, 'registros ' || (r->>'rows'));
  return r;
end $$;

-- FUNCTION: auto_purge_settings_get()
CREATE FUNCTION public.auto_purge_settings_get() RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare s purge_auto_settings%rowtype;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Solo el servidor'; end if;
  select * into s from purge_auto_settings;
  return jsonb_build_object('enabled', s.enabled, 'days', s.days);
end $$;

-- FUNCTION: auto_purge_settings_set(uuid, boolean)
CREATE FUNCTION public.auto_purge_settings_set(p_actor uuid, p_enabled boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  perform purge_assert(p_actor);
  update purge_auto_settings set enabled = p_enabled, updated_at = now();
  insert into purge_log (actor, action, ok, detail) values (p_actor, 'auto_' || case when p_enabled then 'on' else 'off' end, true, null);
end $$;

-- FUNCTION: billing_apply(text, text, uuid, text, jsonb)
CREATE FUNCTION public.billing_apply(p_provider text, p_event text, p_org uuid, p_plan_code text, p_data jsonb) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_org uuid := p_org; v_status text := p_data->>'status'; v_plan uuid;
        v_renews date := nullif(p_data->>'renews_at', '')::timestamptz::date;
        v_ends timestamptz := nullif(p_data->>'ends_at', '')::timestamptz;
        v_sub text := nullif(p_data->>'subscription_id', '');
begin
  if v_org is null and v_sub is not null then
    select id into v_org from organizations where billing_subscription_id = v_sub;
  end if;
  if v_org is null or not exists (select 1 from organizations where id = v_org) then
    raise exception 'BILLING_ORG_NOT_FOUND';
  end if;
  if p_plan_code is not null then select id into v_plan from plans where code = p_plan_code; end if;

  if p_event like 'subscription\_%' and p_event not like 'subscription\_payment\_%' then
    update organizations
       set billing_provider = p_provider,
           billing_subscription_id = coalesce(v_sub, billing_subscription_id),
           billing_customer_id = coalesce(nullif(p_data->>'customer_id', ''), billing_customer_id),
           billing_portal_url = coalesce(nullif(p_data->>'portal_url', ''), billing_portal_url),
           plan_id = coalesce(v_plan, plan_id),
           billing_cancel_at = case when v_status = 'cancelled' then v_ends else null end
     where id = v_org;

    if v_status in ('active', 'on_trial') then
      update organizations set subscription_status = 'active', grace_ends_at = null,
             next_billing_date = coalesce(v_renews, next_billing_date)
       where id = v_org;
    elsif v_status = 'past_due' then
      update organizations set subscription_status = 'suspended', grace_ends_at = now()
       where id = v_org and subscription_status <> 'suspended';
    elsif v_status = 'cancelled' then
      update organizations set next_billing_date = coalesce(v_ends::date, next_billing_date) where id = v_org;
    elsif v_status in ('expired', 'unpaid', 'paused') then
      update organizations set subscription_status = 'suspended', grace_ends_at = coalesce(grace_ends_at, now())
       where id = v_org and subscription_status <> 'suspended';
    end if;

  elsif p_event in ('subscription_payment_success', 'subscription_payment_recovered') then
    -- vincula suscripción
    update organizations set billing_provider = p_provider,
           billing_subscription_id = coalesce(billing_subscription_id, v_sub)
     where id = v_org;
    insert into subscription_events (org_id, gateway, gateway_ref, amount_usd, status, period_start, period_end)
    values (v_org, p_provider, p_data->>'invoice_id', coalesce((p_data->>'amount_usd')::numeric, 0), 'paid',
            current_date,
            coalesce(v_renews, (select case when next_billing_date > current_date then next_billing_date
                                            else (current_date + interval '1 month')::date end
                                  from organizations where id = v_org)))
    on conflict (gateway, gateway_ref) do nothing;

  elsif p_event = 'subscription_payment_failed' then
    insert into subscription_events (org_id, gateway, gateway_ref, amount_usd, status)
    values (v_org, p_provider, p_data->>'invoice_id', coalesce((p_data->>'amount_usd')::numeric, 0), 'failed')
    on conflict (gateway, gateway_ref) do nothing;
    update organizations set subscription_status = 'suspended', grace_ends_at = now()
     where id = v_org and subscription_status = 'active';

  elsif p_event = 'subscription_payment_refunded' then
    insert into subscription_events (org_id, gateway, gateway_ref, amount_usd, status)
    values (v_org, p_provider, coalesce(p_data->>'invoice_id', '') || ':refund',
            coalesce((p_data->>'amount_usd')::numeric, 0), 'refunded')
    on conflict (gateway, gateway_ref) do nothing;
  end if;
  return v_org;
end $$;

-- FUNCTION: billing_my_access()
CREATE FUNCTION public.billing_my_access() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select jsonb_build_object('admin', is_platform_admin(), 'view', staff_can('billing_view'), 'pay', staff_can('billing_pay'),
    'proofs', staff_can('billing_proofs'), 'void', staff_can('billing_void'), 'remind', staff_can('billing_remind'),
    'notes', staff_can('billing_notes'), 'churn', staff_can('billing_churn'));
$$;

-- FUNCTION: billing_payment_methods()
CREATE FUNCTION public.billing_payment_methods() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  with m as (select coalesce((select value from platform_settings where key = 'payment_methods'), '{"card": true, "transfer": true, "others": []}'::jsonb) v),
       tr as (select coalesce((select value from platform_settings where key = 'transfer'), '{}'::jsonb) v)
  select jsonb_build_object(
    'card', coalesce((m.v->>'card')::boolean, true),
    'transfer', case when coalesce((m.v->>'transfer')::boolean, true) and (coalesce(tr.v->>'account', '') <> '' or coalesce(tr.v->>'qr_path', '') <> '') then tr.v end,
    'others', coalesce((select jsonb_agg(o) from jsonb_array_elements(coalesce(m.v->'others', '[]')) o where coalesce((o->>'enabled')::boolean, false)), '[]'::jsonb))
  from m, tr;
$$;

-- FUNCTION: billing_record_payment(uuid, numeric, integer, text, text, text, numeric, text)
CREATE FUNCTION public.billing_record_payment(p_org uuid, p_amount numeric, p_months integer DEFAULT 1, p_ref text DEFAULT NULL::text, p_method text DEFAULT NULL::text, p_currency text DEFAULT NULL::text, p_amount_paid numeric DEFAULT NULL::numeric, p_note text DEFAULT NULL::text) RETURNS date
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $_$
declare o organizations%rowtype; v_start date; v_end date; v_usd numeric; v_rate numeric;
        v_cur text := upper(coalesce(nullif(trim(p_currency), ''), 'USD'));
        v_method text := nullif(trim(coalesce(p_method, '')), '');
begin
  -- El permiso lo revisa quien la llama (admin_record_payment o admin_decide_payment_proof)
  if p_months is null or p_months < 1 or p_months > 24 then raise exception 'PAYMENT_MONTHS_INVALID'; end if;
  if v_cur !~ '^[A-Z]{3}$' then raise exception 'PAYMENT_CURRENCY_INVALID'; end if;
  if p_amount_paid is not null and p_amount_paid <= 0 then raise exception 'PAYMENT_AMOUNT_INVALID'; end if;
  if v_method is not null and length(v_method) > 40 then raise exception 'PAYMENT_METHOD_INVALID'; end if;
  -- Monto en dólares: el indicado, o el pagado en su moneda al cambio del día
  v_usd := p_amount;
  if v_usd is null and p_amount_paid is not null then
    v_rate := usd_rate(v_cur);
    if v_rate is null then raise exception 'PAYMENT_RATE_MISSING'; end if;
    v_usd := p_amount_paid / v_rate;
  end if;
  if v_usd is null or v_usd <= 0 then raise exception 'PAYMENT_AMOUNT_INVALID'; end if;
  select * into o from organizations where id = p_org and deleted_at is null for update;
  if not found then raise exception 'Organización inexistente'; end if;
  v_start := greatest(coalesce(o.next_billing_date, current_date), current_date);
  v_end := (v_start + make_interval(months => p_months))::date;
  insert into subscription_events (org_id, gateway, gateway_ref, amount_usd, status, period_start, period_end,
                                   method, currency, amount_paid, months, recorded_by, note, prev_state, routes)
  values (p_org, 'manual', coalesce(nullif(trim(p_ref), ''), gen_random_uuid()::text), round(v_usd, 2), 'paid', v_start, v_end,
          v_method, v_cur, round(coalesce(p_amount_paid, case when v_cur = 'USD' then v_usd end), 2), p_months, auth.uid(),
          nullif(trim(coalesce(p_note, '')), ''),
          jsonb_build_object('is_pilot', o.is_pilot, 'next_billing_date', o.next_billing_date,
                             'status', o.subscription_status, 'grace_ends_at', o.grace_ends_at,
                             'street_collectors', o.street_collectors),
          o.street_collectors);
  -- El piloto sigue hasta su fecha; un piloto ya vencido se cierra con el pago
  perform set_config('veltrix.billing', 'on', true);
  update organizations set is_pilot = is_pilot and founder_until is not null and founder_until > current_date
   where id = p_org;
  perform set_config('veltrix.billing', 'off', true);
  return v_end;
end $_$;

-- FUNCTION: billing_reminders_push()
CREATE FUNCTION public.billing_reminders_push() RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'extensions'
    AS $$
declare r record; v_id uuid; v_sent int; v_total int := 0; v_res record;
begin
  perform extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS', '10000');
  for r in select * from payment_reminder_runs where pushed is null and sent_at > now() - interval '9 minutes' loop
    v_sent := 0;
    foreach v_id in array r.notice_ids loop
      begin
        select status, content into v_res from extensions.http(('POST', 'https://veltrixsystem.app/api/push',
          array[extensions.http_header('Accept', 'application/json')], 'application/json',
          jsonb_build_object('request', v_id, 'event', 'notice')::text)::extensions.http_request);
        if v_res.status = 200 then v_sent := v_sent + coalesce((v_res.content::jsonb->>'sent')::int, 0); end if;
      exception when others then null;
      end;
    end loop;
    update payment_reminder_runs set pushed = v_sent
     where org_id = r.org_id and due_date = r.due_date and stage = r.stage;
    v_total := v_total + v_sent;
  end loop;
  return v_total;
end $$;

-- FUNCTION: billing_reminders_run()
CREATE FUNCTION public.billing_reminders_run() RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare
  o record; v_days int; v_stage text; v_paid boolean; v_cur text; v_amt text; v_date text;
  v_title text; v_body text; v_ids uuid[]; v_all uuid[] := '{}'; v_orgs int := 0;
begin
  for o in select g.* from organizations g
            where g.deleted_at is null and not g.is_demo and g.next_billing_date is not null
              and g.next_billing_date between current_date - 3 and current_date + 3
  loop
    -- Piloto al 100 % que sigue sin cobro en la fecha de cobro
    if o.is_pilot and o.founder_discount_pct = 100 and o.founder_until > o.next_billing_date then continue; end if;
    v_days := o.next_billing_date - current_date;
    v_stage := case when v_days > 0 then 'before' when v_days = 0 then 'due' else 'late' end;
    if not exists (select 1 from memberships m join profiles pr on pr.id = m.user_id
                    where m.org_id = o.id and m.role = 'owner' and m.is_active and m.deleted_at is null and pr.is_active) then
      continue;
    end if;
    insert into payment_reminder_runs (org_id, due_date, stage) values (o.id, o.next_billing_date, v_stage)
      on conflict do nothing;
    if not found then continue; end if;

    v_paid := exists (select 1 from subscription_events e where e.org_id = o.id and e.status = 'paid'
                       and not exists (select 1 from subscription_voids v where v.event_id = e.id));
    v_cur := org_billing_currency(o.id);
    v_amt := case when v_cur = 'BOB' then 'Bs ' else 'USD ' end
             || to_char(org_price_local_on(o.id, o.next_billing_date), 'FM999999990.00');
    v_date := to_char(o.next_billing_date, 'DD/MM/YYYY');

    if v_paid then
      v_title := case v_stage when 'before' then format('Tu mensualidad de Veltrix vence en %s día(s)', v_days)
                              when 'due' then 'Tu mensualidad de Veltrix vence hoy'
                              else format('Tu mensualidad de Veltrix está atrasada %s día(s)', -v_days) end;
      v_body := case v_stage when 'late'
                  then format('Tu mensualidad de %s venció el %s y la cuenta quedó en solo lectura. Paga desde Mi plan para volver a trabajar.', v_amt, v_date)
                  else format('Tu mensualidad de %s vence el %s. Paga desde Mi plan para seguir trabajando sin cortes.', v_amt, v_date) end;
    else
      v_title := case v_stage when 'before' then format('Tu prueba de Veltrix termina en %s día(s)', v_days)
                              when 'due' then 'Tu prueba de Veltrix termina hoy'
                              else 'Tu prueba de Veltrix terminó' end;
      v_body := case v_stage when 'late'
                  then format('Tu prueba terminó el %s y la cuenta quedó en solo lectura. Elige tu plan y paga %s desde Mi plan para volver a trabajar.', v_date, v_amt)
                  else format('Tu prueba termina el %s. Elige tu plan y paga %s desde Mi plan para seguir trabajando sin cortes.', v_date, v_amt) end;
    end if;

    with ins as (
      insert into platform_notices (org_id, user_id, kind, title, body, created_by)
      select distinct on (m.user_id) o.id, m.user_id, 'payment_reminder', v_title, v_body, null
        from memberships m join profiles pr on pr.id = m.user_id
       where m.org_id = o.id and m.role = 'owner' and m.is_active and m.deleted_at is null and pr.is_active
      returning id)
    select array_agg(id) into v_ids from ins;
    update payment_reminder_runs set notice_ids = v_ids
     where org_id = o.id and due_date = o.next_billing_date and stage = v_stage;

    insert into audit_log (org_id, table_name, row_id, action, actor_id, new_data)
    values (o.id, 'organizations', o.id, 'reminder_sent', null,
            jsonb_build_object('subject', v_title, 'channel', 'app', 'owners', cardinality(v_ids), 'auto', true));
    v_all := v_all || v_ids;
    v_orgs := v_orgs + 1;
  end loop;
  return jsonb_build_object('orgs', v_orgs, 'ids', to_jsonb(v_all));
end $$;

-- FUNCTION: billing_transfer_info()
CREATE FUNCTION public.billing_transfer_info() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce((select value from platform_settings where key = 'transfer'), '{}'::jsonb); $$;

-- FUNCTION: can_access_billing_file(text, boolean)
CREATE FUNCTION public.can_access_billing_file(p_name text, p_write boolean) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $_$
  select case
    when split_part(p_name, '/', 1) = 'platform' then (not p_write and auth.uid() is not null) or is_platform_admin()
    when split_part(p_name, '/', 1) ~ '^[0-9a-f-]{36}$' then is_org_owner(split_part(p_name, '/', 1)::uuid) or (not p_write and staff_can('billing_view'))
    else false end;
$_$;

-- FUNCTION: clear_referred_by()
CREATE FUNCTION public.clear_referred_by() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  perform set_config('veltrix.billing', 'on', true);
  update organizations set referred_by = null where referred_by = old.id;
  perform set_config('veltrix.billing', 'off', true);
  return old;
end $$;

-- FUNCTION: enforce_plan_limits()
CREATE FUNCTION public.enforce_plan_limits() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare l record;
begin
  if tg_op = 'UPDATE' then
    if tg_table_name = 'companies' then
      if not (old.deleted_at is not null and new.deleted_at is null) then return new; end if;
    else
      if not ((not old.is_active or old.deleted_at is not null) and new.is_active and new.deleted_at is null) then
        return new;
      end if;
    end if;
  end if;

  select * into l from org_limits(new.org_id);
  if not found then return new; end if;

  if tg_table_name = 'companies' and l.max_companies is not null and l.used_companies >= l.max_companies and not street_org(new.org_id) then
    raise exception 'PLAN_LIMIT_COMPANIES: tu plan permite % empresa(s). Mejora tu plan para agregar más.', l.max_companies
      using errcode = 'P0001';
  end if;

  if tg_table_name = 'branches' and l.max_branches is not null and l.used_branches >= l.max_branches and not street_org(new.org_id) then
    raise exception 'PLAN_LIMIT_BRANCHES: tu plan permite % sucursal(es). Compra una sucursal extra o mejora tu plan.', l.max_branches
      using errcode = 'P0001';
  end if;

  if tg_table_name = 'memberships' then
    if l.max_users is not null and l.used_users >= l.max_users and not street_org(new.org_id)
       and not exists (select 1 from memberships m
                        where m.org_id = new.org_id and m.user_id = new.user_id
                          and m.is_active and m.deleted_at is null and m.id <> new.id) then
      raise exception 'PLAN_LIMIT_USERS: tu plan permite % usuario(s). Compra usuarios extra o mejora tu plan.', l.max_users
        using errcode = 'P0001';
    end if;
  end if;

  return new;
end $$;

-- FUNCTION: ensure_referral_code(uuid)
CREATE FUNCTION public.ensure_referral_code(p_org uuid) RETURNS text
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v text; v_try int := 0; chars text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
begin
  select referral_code into v from organizations where id = p_org;
  if v is not null then return v; end if;
  loop
    v_try := v_try + 1;
    v := '';
    for i in 1..6 loop v := v || substr(chars, 1 + floor(random() * length(chars))::int, 1); end loop;
    begin
      perform set_config('veltrix.billing', 'on', true);
      update organizations set referral_code = v where id = p_org and referral_code is null;
      perform set_config('veltrix.billing', 'off', true);
      return (select referral_code from organizations where id = p_org);
    exception when unique_violation then
      if v_try > 10 then raise; end if;
    end;
  end loop;
end $$;

-- FUNCTION: ev_company()
CREATE FUNCTION public.ev_company() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  insert into platform_events(kind, ref_id, title, detail) values ('company', new.id, new.name, null);
  perform realtime.send('{}'::jsonb, 'ping', 'plat:inbox', false);
  return null;
end $$;

-- FUNCTION: ev_lead()
CREATE FUNCTION public.ev_lead() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  insert into platform_events(kind, ref_id, title, detail) values ('lead', new.id, new.full_name, new.place || ' · ' || new.phone);
  perform realtime.send('{}'::jsonb, 'ping', 'plat:inbox', false);
  return null;
end $$;

-- FUNCTION: ev_support_msg()
CREATE FUNCTION public.ev_support_msg() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare s text;
begin
  if new.sender_kind <> 'customer' or new.internal then return null; end if;
  select subject into s from support_tickets where id = new.ticket_id;
  insert into platform_events(kind, ref_id, title, detail) values ('support_msg', new.ticket_id, coalesce(s, 'Mensaje de un cliente'), left(new.body, 140));
  perform realtime.send('{}'::jsonb, 'ping', 'plat:inbox', false);
  return null;
end $$;

-- FUNCTION: has_support_grant(uuid)
CREATE FUNCTION public.has_support_grant(p_org uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$ select false $$;

-- FUNCTION: holidays_next(text, integer)
CREATE FUNCTION public.holidays_next(p_country text, p_limit integer DEFAULT 4) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object('day', day, 'local_name', local_name, 'name', name) order by day), '[]'::jsonb)
    from (select day, local_name, name from public_holidays
           where country = upper(p_country) and day >= (now() at time zone 'utc')::date - 1
           order by day limit least(greatest(p_limit, 1), 10)) h;
$$;

-- FUNCTION: holidays_sync(integer)
CREATE FUNCTION public.holidays_sync(p_year integer DEFAULT (EXTRACT(year FROM now()))::integer) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'extensions'
    AS $$
declare c text; r record; n int := 0; k int;
begin
  foreach c in array array['BO','US','MX','BR','CL','AR','CO','PE','ES','IT','FR','DE','RU','CN','JP','AE','EC','PY','UY','VE',
                           'GT','HN','SV','NI','CR','PA','DO','PR','CU','CA','GB','PT','IN','KR','SA'] loop
    begin
      select status, content into r from extensions.http_get(format('https://date.nager.at/api/v3/PublicHolidays/%s/%s', p_year, c));
      if r.status = 200 and left(ltrim(r.content), 1) = '[' then
        delete from public_holidays where country = c and extract(year from day) = p_year;
        insert into public_holidays (country, day, local_name, name)
        select distinct c, (h->>'date')::date, h->>'localName', h->>'name'
          from jsonb_array_elements(r.content::jsonb) h
         where coalesce((h->>'global')::boolean, true)
        on conflict do nothing;
        get diagnostics k = row_count; n := n + k;
      end if;
    exception when others then null;
    end;
  end loop;
  return n;
end $$;

-- FUNCTION: is_platform_admin()
CREATE FUNCTION public.is_platform_admin() RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (select 1 from platform_admins where user_id = auth.uid()) and platform_aal2();
$$;

-- FUNCTION: is_platform_staff()
CREATE FUNCTION public.is_platform_staff() RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select is_platform_admin()
      or (exists (select 1 from platform_staff s where s.user_id = auth.uid() and s.is_active) and platform_aal2());
$$;

-- FUNCTION: limits_admin(uuid)
CREATE FUNCTION public.limits_admin(p_org uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not (is_org_owner(p_org) or is_platform_admin()) then raise exception 'Sin permiso'; end if;
  return jsonb_build_object(
    'roles', (select role_limits from organizations where id = p_org),
    'users', (select coalesce(jsonb_object_agg(m.id, m.limits), '{}'::jsonb) from memberships m
               where m.org_id = p_org and m.is_active and m.deleted_at is null and m.limits <> '{}'::jsonb));
end $$;

-- FUNCTION: my_addons(uuid)
CREATE FUNCTION public.my_addons(p_org uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o organizations%rowtype; v_latam boolean; l record;
begin
  if not (is_org_owner(p_org) or is_platform_admin()) then raise exception 'Sin permiso'; end if;
  select * into o from organizations where id = p_org;
  select * into l from org_limits(p_org);
  v_latam := org_is_latam(p_org);
  return jsonb_build_object(
    'items', (select coalesce(jsonb_agg(jsonb_build_object(
                'code', a.code, 'price', addon_price(p_org, a.code, v_latam),
                'unit_mb', a.unit_mb, 'max', coalesce(addon_cap(p_org, a.code, a.max_units), 0),
                'qty', case a.code when 'user' then o.addon_users when 'branch' then o.addon_branches else o.addon_storage_units end)
                order by array_position(array['user','branch','storage'], a.code)), '[]'::jsonb)
                from addons a where a.is_active),
    'monthly', org_addons_usd(p_org),
    'used', jsonb_build_object('users', l.used_users, 'branches', l.used_branches, 'storage_mb', org_storage_mb(p_org)),
    'limits', jsonb_build_object('users', l.max_users, 'branches', l.max_branches, 'storage_mb', l.max_storage_mb)
  );
end $$;

-- FUNCTION: my_billing(uuid)
CREATE FUNCTION public.my_billing(p_org uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o organizations%rowtype; v_latam boolean;
begin
  if not (is_org_owner(p_org) or is_platform_admin()) then raise exception 'Sin permiso'; end if;
  select * into o from organizations where id = p_org;
  v_latam := org_is_latam(p_org);
  return jsonb_build_object(
    'plan_code', (select code from plans where id = o.plan_id),
    'status', o.subscription_status,
    'region', case when v_latam then 'latam' else 'global' end,
    'price_now', org_price_usd(p_org), 'addons_usd', org_addons_usd(p_org),
    'trial_ends_at', o.trial_ends_at,
    'next_billing_date', o.next_billing_date,
    'grace_ends_at', o.grace_ends_at,
    'is_pilot', o.is_pilot,
    'founder_discount_pct', o.founder_discount_pct,
    'founder_until', o.founder_until, 'referral_credit_pct', o.referral_credit_pct,
    'founder_active', o.is_pilot and o.founder_until is not null and current_date < o.founder_until,
    'subscribed', o.billing_subscription_id is not null,
    'portal_url', o.billing_portal_url,
    'cancel_at', o.billing_cancel_at,
    'billing_email', o.billing_email,
    'plans', (select coalesce(jsonb_agg(jsonb_build_object(
                'code', p.code, 'name', p.name,
                'price', case when v_latam then p.price_usd else coalesce(p.price_global_usd, p.price_usd) end,
                'max_branches', p.max_branches, 'max_users', p.max_users, 'max_companies', p.max_companies,
                'max_storage_mb', p.max_storage_mb, 'max_store_products', p.max_store_products)
                order by p.price_usd), '[]'::jsonb) from plans p where p.is_active),
    'history', (select coalesce(jsonb_agg(jsonb_build_object(
                  'id', e.id, 'receipt_no', e.receipt_no,
                  'at', e.created_at, 'amount', e.amount_usd, 'status', e.status, 'gateway', e.gateway,
                  'period_end', e.period_end) order by e.created_at desc), '[]'::jsonb)
                  from (select * from subscription_events e where e.org_id = p_org and not exists (select 1 from subscription_voids v where v.event_id = e.id) order by e.created_at desc limit 24) e)
  );
end $$;

-- FUNCTION: my_payment_proofs(uuid)
CREATE FUNCTION public.my_payment_proofs(p_org uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_org_owner(p_org) then raise exception 'Sin permiso'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', id, 'at', created_at, 'months', months, 'amount', amount,
            'currency', currency, 'reference', reference, 'status', status, 'note', note, 'method', method) order by created_at desc)
            from (select * from payment_proofs where org_id = p_org order by created_at desc limit 20) x), '[]'::jsonb);
end $$;

-- FUNCTION: my_referrals(uuid)
CREATE FUNCTION public.my_referrals(p_org uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_n int;
begin
  if not is_org_owner(p_org) then raise exception 'Sin permiso'; end if;
  select count(*) into v_n from referral_rewards where referrer_org = p_org and kind <> 'none';
  return jsonb_build_object(
    'code', ensure_referral_code(p_org),
    'invited', (select count(*) from organizations where referred_by = p_org),
    'paying', v_n,
    'pending_pct', (select referral_credit_pct from organizations where id = p_org),
    'bonus_users', (select referral_bonus_users from organizations where id = p_org),
    'next', case when v_n = 0 then 20 else 0 end,
    'list', (select coalesce(jsonb_agg(jsonb_build_object(
               'joined', o.created_at, 'paying', o.referral_rewarded_at is not null,
               'kind', r.kind, 'value', r.value)
               order by o.created_at desc), '[]'::jsonb)
               from organizations o left join referral_rewards r on r.referred_org = o.id
              where o.referred_by = p_org)
  );
end $$;

-- FUNCTION: on_subscription_paid()
CREATE FUNCTION public.on_subscription_paid() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if new.status = 'paid' then
    perform set_config('veltrix.billing', 'on', true);
    update organizations
       set subscription_status = 'active', grace_ends_at = null,
           next_billing_date = coalesce(new.period_end, (coalesce(next_billing_date, current_date) + interval '1 month')::date)
     where id = new.org_id;
    perform set_config('veltrix.billing', 'off', true);
  end if;
  return new;
end $$;

-- FUNCTION: plan_addon_cap(text, text)
CREATE FUNCTION public.plan_addon_cap(p_plan text, p_code text) RETURNS integer
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case p_code
    when 'user'   then case p_plan when 'starter' then 1 when 'pro' then 3 when 'enterprise' then 5 when 'enterprise_plus' then 25 else 0 end
    when 'branch' then case p_plan when 'enterprise' then 1 when 'enterprise_plus' then 2 else 0 end
    else null end;
$$;

-- FUNCTION: plan_addon_price(text, text, boolean)
CREATE FUNCTION public.plan_addon_price(p_plan text, p_code text, p_latam boolean) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case
    when p_code = 'user' and pl.max_users > 0
      then ceil(((case when p_latam then pl.price_usd else coalesce(pl.price_global_usd, pl.price_usd) end) / pl.max_users + 2) * 100) / 100
    when p_code = 'branch' and pl.max_branches > 0
      then ceil(((case when p_latam then pl.price_usd else coalesce(pl.price_global_usd, pl.price_usd) end) / pl.max_branches + 2) * 100) / 100
    else null end
  from plans pl where pl.code = p_plan;
$$;

-- FUNCTION: plan_price_for(uuid, uuid)
CREATE FUNCTION public.plan_price_for(p_plan uuid, p_org uuid) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case when org_is_latam(p_org) then p.price_usd else coalesce(p.price_global_usd, p.price_usd) end
    from plans p where p.id = p_plan;
$$;

-- FUNCTION: platform_aal2()
CREATE FUNCTION public.platform_aal2() RETURNS boolean
    LANGUAGE sql STABLE
    SET search_path TO 'public'
    AS $$
  select coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2';
$$;

-- FUNCTION: platform_access()
CREATE FUNCTION public.platform_access() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select jsonb_build_object(
    'admin', exists (select 1 from platform_admins where user_id = auth.uid()),
    'staff', exists (select 1 from platform_staff s where s.user_id = auth.uid() and s.is_active),
    'factor', exists (select 1 from auth.mfa_factors f where f.user_id = auth.uid() and f.status = 'verified'),
    'aal2', platform_aal2());
$$;

-- FUNCTION: platform_chat_contacts()
CREATE FUNCTION public.platform_chat_contacts() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_staff() then raise exception 'PERM_DENIED'; end if;
  if is_platform_admin() then
    return coalesce((select jsonb_agg(jsonb_build_object('id', s.user_id, 'name', p.full_name, 'func', s.func,
        'unread', (select count(*) from platform_messages m where m.from_id = s.user_id and m.to_id = auth.uid() and m.created_at > coalesce((select max(created_at) from platform_messages x where x.from_id = auth.uid() and x.to_id = s.user_id), 'epoch')))
        order by p.full_name) from platform_staff s join profiles p on p.id = s.user_id where s.is_active), '[]'::jsonb);
  end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', a.user_id, 'name', coalesce(p.full_name, 'Veltrix'), 'func', 'admin', 'unread', 0)) from platform_admins a left join profiles p on p.id = a.user_id), '[]'::jsonb);
end $$;

-- FUNCTION: platform_chat_list(uuid)
CREATE FUNCTION public.platform_chat_list(p_with uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_staff() then raise exception 'PERM_DENIED'; end if;
  if not ((is_platform_admin() and exists (select 1 from platform_staff where user_id = p_with))
       or (not is_platform_admin() and exists (select 1 from platform_admins where user_id = p_with))) then raise exception 'PERM_DENIED'; end if;
  return coalesce((select jsonb_agg(x order by x->>'at') from (
    select jsonb_build_object('id', m.id, 'mine', m.from_id = auth.uid(), 'body', m.body, 'at', m.created_at) x
      from platform_messages m
     where (m.from_id = auth.uid() and m.to_id = p_with) or (m.from_id = p_with and m.to_id = auth.uid())
     order by m.created_at desc limit 100) q), '[]'::jsonb);
end $$;

-- FUNCTION: platform_chat_send(uuid, text)
CREATE FUNCTION public.platform_chat_send(p_to uuid, p_body text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_staff() then raise exception 'PERM_DENIED'; end if;
  if not ((is_platform_admin() and exists (select 1 from platform_staff where user_id = p_to))
       or (not is_platform_admin() and exists (select 1 from platform_admins where user_id = p_to))) then raise exception 'PERM_DENIED'; end if;
  insert into platform_messages(to_id, body) values (p_to, btrim(p_body));
end $$;

-- FUNCTION: platform_event_group(text)
CREATE FUNCTION public.platform_event_group(p_kind text) RETURNS text
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case p_kind
    when 'lead' then 'sales' when 'company' then 'sales'
    when 'support_msg' then 'clients'
    when 'ai_request' then 'ai'
    when 'app_error' then 'errors' when 'error_review' then 'errors'
    else 'other' end;
$$;

-- FUNCTION: platform_event_visible(text)
CREATE FUNCTION public.platform_event_visible(p_kind text) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case p_kind
    when 'lead' then is_platform_staff()
    when 'support_msg' then is_platform_staff()
    when 'company' then staff_can('orgs')
    when 'ai_request' then staff_can('orgs')
    when 'app_error' then staff_can('errors_view')
    else is_platform_admin() end;
$$;

-- FUNCTION: platform_events_archive(uuid, boolean)
CREATE FUNCTION public.platform_events_archive(p_id uuid DEFAULT NULL::uuid, p_restore boolean DEFAULT false) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_staff() then raise exception 'PERM_DENIED'; end if;
  if coalesce(p_restore, false) then
    update platform_event_reads set archived_at = null where user_id = auth.uid() and event_id = p_id;
    return;
  end if;
  if p_id is not null then
    insert into platform_event_reads (event_id, user_id, archived_at)
    select e.id, auth.uid(), now() from platform_events e where e.id = p_id and platform_event_visible(e.kind)
    on conflict (event_id, user_id) do update set archived_at = now();
    if is_platform_admin() then
      update platform_events set read_at = now(), read_by = auth.uid() where id = p_id and read_at is null;
    end if;
    return;
  end if;
  -- Todos los leídos: los que ya leí y las solicitudes que ya atendió el superadmin
  update platform_event_reads r set archived_at = now()
    from platform_events e
   where r.event_id = e.id and r.user_id = auth.uid() and r.archived_at is null and platform_event_visible(e.kind);
  insert into platform_event_reads (event_id, user_id, archived_at)
  select e.id, auth.uid(), now() from platform_events e
   where e.kind = 'lead' and e.read_at is not null and platform_event_visible(e.kind)
  on conflict (event_id, user_id) do nothing;
end $$;

-- FUNCTION: platform_events_list(text, boolean)
CREATE FUNCTION public.platform_events_list(p_group text DEFAULT NULL::text, p_archived boolean DEFAULT false) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_staff() then raise exception 'PERM_DENIED'; end if;
  return (
    with mine as (
      select e.id, e.created_at, e.kind, e.ref_id, e.title, e.detail,
             coalesce(r.read_at, case when e.kind = 'lead' then e.read_at end) as read_at,
             r.archived_at, platform_event_group(e.kind) as grp
        from platform_events e
        left join platform_event_reads r on r.event_id = e.id and r.user_id = auth.uid()
       where platform_event_visible(e.kind))
    select jsonb_build_object(
      'unread', (select count(*) from mine where read_at is null and archived_at is null),
      'groups', (select coalesce(jsonb_object_agg(grp, n), '{}'::jsonb)
                   from (select grp, count(*) n from mine where read_at is null and archived_at is null group by grp) g),
      'items', coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at desc) from (
        select id, created_at, kind, ref_id, title, detail, read_at, archived_at from mine
         where (p_group is null or grp = p_group) and (archived_at is not null) = coalesce(p_archived, false)
         order by created_at desc limit 100) x), '[]'::jsonb)));
end $$;

-- FUNCTION: platform_events_read(uuid)
CREATE FUNCTION public.platform_events_read(p_id uuid DEFAULT NULL::uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_staff() then raise exception 'PERM_DENIED'; end if;
  insert into platform_event_reads (event_id, user_id)
  select e.id, auth.uid() from platform_events e
   where (p_id is null or e.id = p_id) and platform_event_visible(e.kind)
  on conflict do nothing;
  -- Atendido por el superadmin
  if is_platform_admin() then
    update platform_events set read_at = now(), read_by = auth.uid() where read_at is null and (p_id is null or id = p_id);
  end if;
end $$;

-- FUNCTION: platform_lead_set(uuid, text)
CREATE FUNCTION public.platform_lead_set(p_id uuid, p_status text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_staff() then raise exception 'PERM_DENIED'; end if;
  if p_status not in ('new','contacted','closed') then raise exception 'BAD_STATUS'; end if;
  update support_leads set status = p_status, handled_by = auth.uid(), handled_at = now() where id = p_id;
  if p_status <> 'new' then
    update platform_events set read_at = coalesce(read_at, now()), read_by = coalesce(read_by, auth.uid()) where kind = 'lead' and ref_id = p_id;
  end if;
end $$;

-- FUNCTION: platform_leads_list(text)
CREATE FUNCTION public.platform_leads_list(p_status text DEFAULT NULL::text) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_staff() then raise exception 'PERM_DENIED'; end if;
  return coalesce((select jsonb_agg(to_jsonb(l) order by l.created_at desc) from (
    select id, created_at, full_name, phone, email, place, note, answers, status, handled_at
      from support_leads where p_status is null or status = p_status order by created_at desc limit 200) l), '[]'::jsonb);
end $$;

-- FUNCTION: platform_metrics()
CREATE FUNCTION public.platform_metrics() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare
  v jsonb;
  v_m0 timestamptz := date_trunc('month', now());
  v_m1 timestamptz := date_trunc('month', now()) + interval '1 month';
  v_mrr numeric := platform_mrr_usd();
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;

  with pay as (
    -- Pagos válidos: los anulados no cuentan
    select e.org_id, e.amount_usd, e.created_at from subscription_events e
     where e.status = 'paid' and not exists (select 1 from subscription_voids x where x.event_id = e.id)
  ),
  o as (
    select o.id, o.name, o.street_collectors, org_billing_currency(o.id) as cur, o.billing_email, o.created_at, o.trial_ends_at, o.next_billing_date, o.is_demo,
           p.name as plan_name, p.price_usd, s.st, s.st->>'state' as state, (s.st->>'days')::int as days,
           coalesce((s.st->>'debt_usd')::numeric, 0) as debt, org_price_usd(o.id) as price_now,
           (select min(pay.created_at) from pay where pay.org_id = o.id) as first_paid,
           -- Descuento vigente de la cuenta (fundador y referidos), para valorar los cambios de plan y de rutas
           coalesce(org_discount_factor(o.id), 1) as factor
      from organizations o join plans p on p.id = o.plan_id
      cross join lateral (select org_account_state(o.id) as st) s
     where o.deleted_at is null
  ),
  c as (select * from o where not is_demo),
  -- Pasos a suspendida de cuentas que ya habían pagado: bajas reales
  churn as (
    select a.row_id as org_id, a.created_at, c.price_now
      from audit_log a join c on c.id = a.row_id
     where a.table_name = 'organizations' and a.old_data is not null
       and a.new_data->>'subscription_status' = 'suspended'
       and a.old_data->>'subscription_status' is distinct from 'suspended'
       and exists (select 1 from pay where pay.org_id = a.row_id and pay.created_at <= a.created_at)
  ),
  -- Pagos que vuelven a activar una cuenta que se había dado de baja
  react as (
    select pay.org_id, pay.created_at, c.price_now
      from pay join c on c.id = pay.org_id
     where exists (select 1 from churn ch where ch.org_id = pay.org_id and ch.created_at < pay.created_at
                     and not exists (select 1 from pay p2 where p2.org_id = pay.org_id
                                       and p2.created_at > ch.created_at and p2.created_at < pay.created_at))
  ),
  -- Cambios de plan (rubros con plan) y de rutas contratadas (cobranza) de cuentas que ya pagaban, a precios actuales
  plan_chg as (
    select a.row_id as org_id, a.created_at,
           round((plan_price_for((a.new_data->>'plan_id')::uuid, a.row_id) - plan_price_for((a.old_data->>'plan_id')::uuid, a.row_id)) * c.factor, 2) as delta
      from audit_log a join c on c.id = a.row_id
     where a.table_name = 'organizations' and a.old_data is not null and c.street_collectors is null
       and a.old_data->>'plan_id' is not null and a.new_data->>'plan_id' is not null
       and a.old_data->>'plan_id' <> a.new_data->>'plan_id'
       and exists (select 1 from pay where pay.org_id = a.row_id and pay.created_at < a.created_at)
    union all
    select a.row_id, a.created_at,
           round(((a.new_data->>'street_collectors')::int - (a.old_data->>'street_collectors')::int)
                 * (select case when c.cur = 'BOB' then sp.collector_bs else sp.collector_usd end from street_plan sp where sp.id)
                 * c.factor / usd_rate(c.cur), 2)
      from audit_log a join c on c.id = a.row_id
     where a.table_name = 'organizations' and a.old_data is not null and c.street_collectors is not null
       and a.old_data->>'street_collectors' is not null and a.new_data->>'street_collectors' is not null
       and a.old_data->>'street_collectors' <> a.new_data->>'street_collectors'
       and exists (select 1 from pay where pay.org_id = a.row_id and pay.created_at < a.created_at)
  ),
  mov_months as (
    select generate_series(date_trunc('month', now()) - interval '5 months', date_trunc('month', now()), interval '1 month') as m
  ),
  months as (
    select generate_series(date_trunc('month', now()) - interval '11 months', date_trunc('month', now()), interval '1 month') as m
  ),
  -- Cuentas que pagan: también los pilotos con menos de 100 % que ya pagaron
  paying as (select * from c where state in ('current', 'prepaid', 'due_soon', 'grace') or (state = 'pilot' and first_paid is not null and (st->>'pilot_pct')::int < 100)),
  debt as (select * from c where state in ('overdue', 'grace')),
  -- Cartera vencida: deuda con días de atraso, por antigüedad
  overdue as (select * from debt where days >= 1)
  select jsonb_build_object(
    'generated_at', now(),
    'funnel', jsonb_build_object(
      'total',   (select count(*) from c),
      'trial',   (select count(*) from c where state = 'trial'),
      'pilot',   (select count(*) from c where state = 'pilot'),
      'paid',    (select count(*) from c where state in ('current', 'prepaid', 'due_soon')),
      'debt',    (select count(*) from debt),
      'expired', (select count(*) from c where state = 'expired_trial'),
      'demo',    (select count(*) from o where is_demo)
    ),
    'mrr_usd', v_mrr,
    'arpu_usd', case when (select count(*) from paying) > 0 then round(v_mrr / (select count(*) from paying), 2) end,
    'paying_accounts', (select count(*) from paying),
    'mrr_movements', (
      select jsonb_agg(jsonb_build_object(
               'month', to_char(m, 'YYYY-MM'),
               -- Valor al primer pago: el precio de hoy menos los cambios de plan posteriores
               'new_usd',          (select coalesce(sum(price_now - coalesce((select sum(pc.delta) from plan_chg pc where pc.org_id = c.id), 0)), 0)
                                      from c where first_paid >= m and first_paid < m + interval '1 month'),
               'new_count',        (select count(*) from c where first_paid >= m and first_paid < m + interval '1 month'),
               'reactivation_usd', (select coalesce(sum(price_now), 0) from react where created_at >= m and created_at < m + interval '1 month'),
               'expansion_usd',    (select coalesce(sum(delta), 0) from plan_chg where delta > 0 and created_at >= m and created_at < m + interval '1 month'),
               'contraction_usd',  (select coalesce(-sum(delta), 0) from plan_chg where delta < 0 and created_at >= m and created_at < m + interval '1 month'),
               'churn_usd',        (select coalesce(sum(price_now), 0) from churn where created_at >= m and created_at < m + interval '1 month'),
               'churn_count',      (select count(distinct org_id) from churn where created_at >= m and created_at < m + interval '1 month'))
             order by m)
        from mov_months),
    'month_billing', jsonb_build_object(
      'collected_usd', (select coalesce(sum(amount_usd), 0) from pay where created_at >= v_m0 and created_at < v_m1),
      'payments',      (select count(*) from pay where created_at >= v_m0 and created_at < v_m1),
      'pending_usd',   (select coalesce(sum(price_now), 0) from c
                         where first_paid is not null and state in ('current', 'due_soon', 'prepaid')
                           and next_billing_date >= v_m0::date and next_billing_date < v_m1::date),
      'pending_count', (select count(*) from c
                         where first_paid is not null and state in ('current', 'due_soon', 'prepaid')
                           and next_billing_date >= v_m0::date and next_billing_date < v_m1::date)
    ),
    'receivables', jsonb_build_object(
      'total_usd', (select coalesce(sum(debt), 0) from overdue),
      'buckets', jsonb_build_array(
        jsonb_build_object('label', '1-30',  'count', (select count(*) from overdue where days between 1 and 30),  'usd', (select coalesce(sum(debt), 0) from overdue where days between 1 and 30)),
        jsonb_build_object('label', '31-60', 'count', (select count(*) from overdue where days between 31 and 60), 'usd', (select coalesce(sum(debt), 0) from overdue where days between 31 and 60)),
        jsonb_build_object('label', '61+',   'count', (select count(*) from overdue where days > 60),             'usd', (select coalesce(sum(debt), 0) from overdue where days > 60))
      ),
      'accounts', coalesce((
        select jsonb_agg(jsonb_build_object('org_id', id, 'name', name, 'email', billing_email, 'days', days, 'debt_usd', debt) order by days desc)
          from overdue), '[]'::jsonb)
    ),
    'conversion', jsonb_build_object(
      'trials_finished', (select count(*) from c where trial_ends_at <= now()),
      'converted',       (select count(*) from c where trial_ends_at <= now() and first_paid is not null)
    ),
    'churn_30d',          (select count(distinct org_id) from churn where created_at > now() - interval '30 days'),
    'churn_30d_usd',      (select coalesce(sum(price_now), 0) from (select distinct on (org_id) org_id, price_now from churn where created_at > now() - interval '30 days') x),
    'churn_rate_30d', (
      select case when start_n > 0 then round(100.0 * churned / start_n, 1) end
        from (select (select count(distinct org_id) from churn where created_at > now() - interval '30 days') as churned,
                     (select count(*) from paying)
                     + (select count(distinct org_id) from churn where created_at > now() - interval '30 days')
                     - (select count(*) from c where first_paid > now() - interval '30 days') as start_n) r),
    'expired_trials_30d', (select count(*) from c where first_paid is null and trial_ends_at > now() - interval '30 days' and trial_ends_at <= now()),
    'trials_expiring', coalesce((
      select jsonb_agg(jsonb_build_object(
               'org_id', id, 'name', name, 'email', billing_email, 'plan', plan_name,
               'trial_ends_at', trial_ends_at, 'days_left', greatest(0, days))
             order by days)
        from c where state = 'trial'), '[]'::jsonb),
    'organizations', coalesce((
      select jsonb_agg(jsonb_build_object(
               'org_id', id, 'name', name, 'email', billing_email, 'plan', plan_name,
               'price_usd', price_usd, 'state', state, 'created_at', created_at,
               'trial_ends_at', trial_ends_at, 'next_billing_date', next_billing_date)
             order by created_at desc)
        from o), '[]'::jsonb),
    'growth', (
      select jsonb_agg(jsonb_build_object(
               'month', to_char(m, 'YYYY-MM'),
               'new_orgs', (select count(*) from organizations x
                             where x.deleted_at is null and not x.is_demo and date_trunc('month', x.created_at) = m),
               'revenue_usd', (select coalesce(sum(amount_usd), 0) from pay where date_trunc('month', created_at) = m))
             order by m)
        from months)
  ) into v;
  return v;
end $$;

-- FUNCTION: platform_mrr_usd()
CREATE FUNCTION public.platform_mrr_usd() RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(sum(org_price_usd(o.id)), 0) from organizations o
   where o.deleted_at is null and o.subscription_status <> 'suspended'
     and exists (select 1 from subscription_events e where e.org_id = o.id and e.status = 'paid' and not exists (select 1 from subscription_voids v where v.event_id = e.id));
$$;

-- FUNCTION: process_subscriptions()
CREATE FUNCTION public.process_subscriptions() RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  -- Piloto que llegó a su fecha: termina y deja de tener descuento
  update organizations set is_pilot = false, founder_discount_pct = 0, founder_until = null
   where is_pilot and (founder_until is null or founder_until <= current_date) and deleted_at is null;
  -- Vence la prueba gratis o el periodo pagado sin pago: pasa directo a solo lectura.
  -- grace_ends_at guarda desde cuándo está en solo lectura (desde ahí corre el plazo de borrado definitivo).
  update organizations set subscription_status = 'suspended', grace_ends_at = now()
   where subscription_status = 'active' and next_billing_date < current_date and deleted_at is null
     and not (is_pilot and founder_discount_pct = 100 and founder_until > current_date);
  update organizations set subscription_status = 'suspended'
   where subscription_status = 'past_due_grace' and grace_ends_at < now();
end $$;

-- FUNCTION: public_addons()
CREATE FUNCTION public.public_addons() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object('code', code, 'price_usd', price_usd, 'price_global_usd', price_global_usd,
                                               'unit_mb', unit_mb)), '[]'::jsonb)
    from addons where is_active;
$$;

-- FUNCTION: public_plans()
CREATE FUNCTION public.public_plans() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'code', code, 'name', name, 'price_usd', price_usd, 'price_global_usd', coalesce(price_global_usd, price_usd),
           'max_companies', max_companies, 'max_branches', max_branches, 'max_users', max_users,
           'max_storage_mb', max_storage_mb,
           'extra_user', jsonb_build_object('max', plan_addon_cap(code, 'user'),
                           'price_usd', plan_addon_price(code, 'user', true), 'price_global_usd', plan_addon_price(code, 'user', false)),
           'extra_branch', jsonb_build_object('max', plan_addon_cap(code, 'branch'),
                           'price_usd', plan_addon_price(code, 'branch', true), 'price_global_usd', plan_addon_price(code, 'branch', false)))
         order by price_usd), '[]'::jsonb)
    from plans where is_active;
$$;

-- FUNCTION: public_submit_lead(text, text, text, text, text, jsonb)
CREATE FUNCTION public.public_submit_lead(p_name text, p_phone text, p_email text, p_place text, p_note text, p_answers jsonb) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $_$
declare n text := btrim(coalesce(p_name,'')); ph text := btrim(coalesce(p_phone,'')); em text := lower(btrim(coalesce(p_email,''))); pl text := btrim(coalesce(p_place,''));
begin
  if length(n) < 3 or length(n) > 120 then raise exception 'LEAD_NAME'; end if;
  if ph !~ '^[0-9+() .-]{6,25}$' then raise exception 'LEAD_PHONE'; end if;
  if em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or length(em) > 160 then raise exception 'LEAD_EMAIL'; end if;
  if length(pl) < 2 or length(pl) > 160 then raise exception 'LEAD_PLACE'; end if;
  -- Freno contra abuso: máximo 3 solicitudes por hora con el mismo correo o celular
  if (select count(*) from support_leads where created_at > now() - interval '1 hour' and (email = em or phone = ph)) >= 3 then raise exception 'LEAD_LIMIT'; end if;
  insert into support_leads(full_name, phone, email, place, note, answers)
  values (n, ph, em, pl, nullif(left(btrim(coalesce(p_note,'')), 1000), ''), coalesce(p_answers, '{}'::jsonb));
end $_$;

-- FUNCTION: purge_assert(uuid)
CREATE FUNCTION public.purge_assert(p_actor uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if auth.role() is distinct from 'service_role' or not exists (select 1 from platform_admins where user_id = p_actor) then
    raise exception 'Solo el superadmin';
  end if;
end $$;

-- FUNCTION: purge_attempt(uuid, boolean)
CREATE FUNCTION public.purge_attempt(p_actor uuid, p_ok boolean) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare k purge_key%rowtype;
begin
  perform purge_assert(p_actor);
  select * into k from purge_key for update;
  if p_ok then
    update purge_key set fail_count = 0, locked_until = null;
    return jsonb_build_object('left', 5);
  end if;
  update purge_key set
    locked_until = case when fail_count + 1 >= 5 then now() + interval '30 minutes' else locked_until end,
    fail_count = case when fail_count + 1 >= 5 then 0 else fail_count + 1 end;
  return jsonb_build_object('left', greatest(5 - (k.fail_count + 1), 0));
end $$;

-- FUNCTION: purge_consume(uuid, uuid, text)
CREATE FUNCTION public.purge_consume(p_actor uuid, p_request uuid, p_name text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r purge_requests%rowtype;
begin
  perform purge_assert(p_actor);
  select * into r from purge_requests where id = p_request and actor = p_actor for update;
  if not found or r.used or r.expires_at < now() then raise exception 'PURGE_REQUEST_INVALID'; end if;
  if r.created_at > now() - interval '5 seconds' then raise exception 'PURGE_TOO_FAST'; end if;
  if trim(coalesce(p_name, '')) <> r.org_name then raise exception 'PURGE_NAME_MISMATCH'; end if;
  update purge_requests set used = true where id = r.id;
  return jsonb_build_object('org', r.org_id, 'name', r.org_name);
end $$;

-- FUNCTION: purge_lock_state(uuid)
CREATE FUNCTION public.purge_lock_state(p_actor uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare k purge_key%rowtype;
begin
  perform purge_assert(p_actor);
  select * into k from purge_key;
  return jsonb_build_object('locked', coalesce(k.locked_until > now(), false), 'locked_until', k.locked_until, 'left', greatest(5 - coalesce(k.fail_count, 0), 0));
end $$;

-- FUNCTION: purge_log_add(uuid, uuid, text, text, boolean, text)
CREATE FUNCTION public.purge_log_add(p_actor uuid, p_org uuid, p_name text, p_action text, p_ok boolean, p_detail text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  perform purge_assert(p_actor);
  insert into purge_log (actor, org_id, org_name, action, ok, detail) values (p_actor, p_org, p_name, p_action, p_ok, left(p_detail, 500));
end $$;

-- FUNCTION: purge_start(uuid, uuid)
CREATE FUNCTION public.purge_start(p_actor uuid, p_org uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_name text; v_id uuid;
begin
  perform purge_assert(p_actor);
  select name into v_name from organizations where id = p_org;
  if v_name is null then raise exception 'Organización inexistente'; end if;
  if exists (select 1 from profiles where id = p_actor and org_id = p_org) then raise exception 'No puedes borrar tu propia organización'; end if;
  insert into purge_requests (org_id, org_name, actor) values (p_org, v_name, p_actor) returning id into v_id;
  return jsonb_build_object('request', v_id, 'name', v_name,
    'users', (select count(*) from profiles where org_id = p_org),
    'branches', (select count(*) from branches where org_id = p_org and deleted_at is null),
    'customers', (select count(*) from customers where org_id = p_org),
    'orders', (select count(*) from orders where org_id = p_org));
end $$;

-- FUNCTION: referral_valid(text)
CREATE FUNCTION public.referral_valid(p_code text) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (select 1 from organizations where referral_code = upper(trim(coalesce(p_code, ''))) and deleted_at is null);
$$;

-- FUNCTION: reward_referrer()
CREATE FUNCTION public.reward_referrer() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_ref uuid; v_n int; v_pct int; v_ref_price numeric; v_new_price numeric;
begin
  if new.status <> 'paid' or new.kind = 'extra_routes' then return new; end if;
  perform set_config('veltrix.billing', 'on', true);

  if new.gateway in ('manual', 'qr', 'card') then
    update organizations set referral_credit_pct = 0 where id = new.org_id and referral_credit_pct > 0;
  end if;

  select referred_by into v_ref from organizations where id = new.org_id and referral_rewarded_at is null;
  if v_ref is not null then
    update organizations set referral_rewarded_at = now() where id = new.org_id;
    select p.price_usd into v_ref_price from organizations o join plans p on p.id = o.plan_id where o.id = v_ref;
    select p.price_usd into v_new_price from organizations o join plans p on p.id = o.plan_id where o.id = new.org_id;

    if exists (select 1 from organizations where id = v_ref and street_collectors is not null) then
      if exists (select 1 from referral_rewards where referrer_org = v_ref and kind <> 'none') then
        insert into referral_rewards (referrer_org, referred_org, kind, value) values (v_ref, new.org_id, 'none', 0)
        on conflict (referred_org) do nothing;
      else
        update organizations set referral_credit_pct = greatest(referral_credit_pct, 20) where id = v_ref;
        insert into referral_rewards (referrer_org, referred_org, kind, value) values (v_ref, new.org_id, 'discount', 20)
        on conflict (referred_org) do nothing;
      end if;
    elsif coalesce(v_new_price, 0) < coalesce(v_ref_price, 0) then
      insert into referral_rewards (referrer_org, referred_org, kind, value) values (v_ref, new.org_id, 'none', 0)
      on conflict (referred_org) do nothing;
    else
      -- Premio único: 20 % una sola vez; los siguientes invitados ya no dan beneficio.
      if exists (select 1 from referral_rewards where referrer_org = v_ref and kind <> 'none') then
        insert into referral_rewards (referrer_org, referred_org, kind, value) values (v_ref, new.org_id, 'none', 0)
        on conflict (referred_org) do nothing;
      else
        update organizations set referral_credit_pct = greatest(referral_credit_pct, 20) where id = v_ref;
        insert into referral_rewards (referrer_org, referred_org, kind, value) values (v_ref, new.org_id, 'discount', 20)
        on conflict (referred_org) do nothing;
      end if;
    end if;
  end if;

  perform set_config('veltrix.billing', 'off', true);
  return new;
end $$;

-- FUNCTION: set_my_addons(uuid, integer, integer, integer)
CREATE FUNCTION public.set_my_addons(p_org uuid, p_users integer, p_branches integer, p_storage_units integer) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o organizations%rowtype; l record; v_max record;
begin
  if not is_org_owner(p_org) then raise exception 'Solo el administrador compra extras'; end if;
  if not org_writable(p_org) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  select * into o from organizations where id = p_org for update;
  select max(max_units) filter (where code = 'user') as u, max(max_units) filter (where code = 'branch') as b,
         max(max_units) filter (where code = 'storage') as s,
         max(unit_mb) filter (where code = 'storage') as mb
    into v_max from addons where is_active;
  if p_users not between 0 and coalesce(v_max.u, 0) or p_branches not between 0 and coalesce(v_max.b, 0)
     or p_storage_units not between 0 and coalesce(v_max.s, 0) then
    raise exception 'ADDON_LIMIT';
  end if; if p_users > coalesce(addon_cap(p_org, 'user', v_max.u), 0) or p_branches > coalesce(addon_cap(p_org, 'branch', v_max.b), 0) then raise exception 'ADDON_UPGRADE'; end if;

  perform set_config('veltrix.billing', 'on', true);
  update organizations
     set extra_users = greatest(extra_users - addon_users + p_users, 0),
         extra_branches = greatest(extra_branches - addon_branches + p_branches, 0),
         extra_storage_mb = greatest(extra_storage_mb + (p_storage_units - addon_storage_units) * coalesce(v_max.mb, 5120), 0),
         addon_users = p_users, addon_branches = p_branches, addon_storage_units = p_storage_units
   where id = p_org;
  perform set_config('veltrix.billing', 'off', true);

  select * into l from org_limits(p_org);
  if l.used_users > l.max_users then raise exception 'ADDON_IN_USE_USERS'; end if;
  if l.used_branches > l.max_branches then raise exception 'ADDON_IN_USE_BRANCHES'; end if;
  if org_storage_mb(p_org) > l.max_storage_mb then raise exception 'ADDON_IN_USE_STORAGE'; end if;

  insert into audit_log (org_id, table_name, row_id, action, actor_id, new_data)
  values (p_org, 'organizations', p_org, 'addons_changed', auth.uid(),
          jsonb_build_object('users', p_users, 'branches', p_branches, 'storage_units', p_storage_units));
  return my_addons(p_org);
end $$;

-- FUNCTION: set_trial_plan(uuid, text)
CREATE FUNCTION public.set_trial_plan(p_org uuid, p_plan text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o organizations%rowtype; p plans%rowtype; l record;
begin
  if not is_org_owner(p_org) then raise exception 'Sin permiso'; end if;
  select * into o from organizations where id = p_org for update;
  if o.billing_subscription_id is not null or o.trial_ends_at is null or o.trial_ends_at < now() or o.subscription_status <> 'active' then
    raise exception 'TRIAL_ONLY';
  end if;
  select * into p from plans where code = p_plan and is_active;
  if not found then raise exception 'Plan inexistente'; end if;
  perform set_config('veltrix.billing', 'on', true);
  update organizations set plan_id = p.id, updated_at = now() where id = p_org;
  perform set_config('veltrix.billing', '', true);
  select * into l from org_limits(p_org);
  if l.max_users is not null and l.used_users > l.max_users then raise exception 'PLAN_TOO_SMALL:users:%:%', l.used_users, l.max_users; end if;
  if l.max_branches is not null and l.used_branches > l.max_branches then raise exception 'PLAN_TOO_SMALL:branches:%:%', l.used_branches, l.max_branches; end if;
  if l.max_companies is not null and l.used_companies > l.max_companies then raise exception 'PLAN_TOO_SMALL:companies:%:%', l.used_companies, l.max_companies; end if;
  insert into audit_log (org_id, table_name, row_id, action, actor_id, new_data)
  values (p_org, 'organizations', p_org, 'trial_plan_change', auth.uid(), jsonb_build_object('plan', p.code));
end $$;

-- FUNCTION: storage_has_room(text)
CREATE FUNCTION public.storage_has_room(p_name text) RETURNS boolean
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_org uuid; v_max int;
begin
  begin v_org := split_part(p_name, '/', 1)::uuid; exception when others then return false; end;
  select max_storage_mb into v_max from org_limits(v_org);
  return v_max is null or org_storage_mb(v_org) < v_max;
end $$;

-- FUNCTION: submit_payment_proof(uuid, integer, numeric, text, text, text, text)
CREATE FUNCTION public.submit_payment_proof(p_org uuid, p_months integer, p_amount numeric, p_currency text, p_reference text, p_path text, p_method text DEFAULT 'transfer'::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_id uuid; v_m text := coalesce(nullif(trim(p_method), ''), 'transfer');
begin
  if not is_org_owner(p_org) then raise exception 'Sin permiso'; end if;
  if p_months is null or p_months not between 1 and 24 then raise exception 'PAYMENT_MONTHS_INVALID'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'PAYMENT_AMOUNT_INVALID'; end if;
  if p_path is null or split_part(p_path, '/', 1) <> p_org::text then raise exception 'Comprobante inválido'; end if;
  if v_m <> 'transfer' and not exists (select 1 from jsonb_array_elements(billing_payment_methods()->'others') o where o->>'id' = v_m) then
    raise exception 'PAYMENT_METHOD_OFF';
  end if;
  if (select count(*) from payment_proofs where org_id = p_org and status = 'pending') >= 3 then raise exception 'PROOF_TOO_MANY'; end if;
  insert into payment_proofs (org_id, months, amount, currency, reference, file_path, method)
  values (p_org, p_months, round(p_amount, 2), upper(coalesce(nullif(trim(p_currency), ''), 'USD')), nullif(trim(coalesce(p_reference, '')), ''), p_path, v_m)
  returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: support_inbox(text)
CREATE FUNCTION public.support_inbox(p_status text DEFAULT NULL::text) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare see boolean := staff_can('orgs');
begin
  if not is_platform_staff() then raise exception 'PERM_DENIED'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'subject', t.subject, 'status', t.status, 'priority', t.priority,
      'updated_at', t.updated_at, 'assigned_to', t.assigned_to, 'assigned_name', (select full_name from profiles where id = t.assigned_to),
      'org', case when see then o.name end, 'plan', case when see then p.name end, 'mine', t.assigned_to = auth.uid()) order by (t.status = 'closed'), t.updated_at desc)
    from support_tickets t join organizations o on o.id = t.org_id join plans p on p.id = o.plan_id
   where p_status is null or t.status = p_status), '[]'::jsonb);
end $$;

-- FUNCTION: support_my_tickets(uuid)
CREATE FUNCTION public.support_my_tickets(p_org uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_org_owner(p_org) then raise exception 'PERM_DENIED'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'subject', t.subject, 'status', t.status, 'updated_at', t.updated_at,
      'last', (select left(m.body, 120) from support_messages m where m.ticket_id = t.id and not m.internal order by m.created_at desc limit 1)) order by t.updated_at desc)
    from support_tickets t where t.org_id = p_org), '[]'::jsonb);
end $$;

-- FUNCTION: support_open(uuid, text, text, text)
CREATE FUNCTION public.support_open(p_org uuid, p_subject text, p_body text, p_priority text DEFAULT 'normal'::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v uuid;
begin
  if not is_org_owner(p_org) then raise exception 'PERM_DENIED'; end if;
  if (select count(*) from support_tickets where org_id = p_org and status <> 'closed') >= 10 then raise exception 'TICKETS_LIMIT'; end if;
  insert into support_tickets(org_id, subject, priority) values (p_org, btrim(p_subject), coalesce(nullif(p_priority,''),'normal')) returning id into v;
  insert into support_messages(ticket_id, sender_kind, body) values (v, 'customer', btrim(p_body));
  return v;
end $$;

-- FUNCTION: support_reply(uuid, text, boolean)
CREATE FUNCTION public.support_reply(p_id uuid, p_body text, p_internal boolean DEFAULT false) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare t support_tickets%rowtype;
begin
  select * into t from support_tickets where id = p_id;
  if not found then raise exception 'Ticket no encontrado'; end if;
  if is_platform_staff() then
    if not staff_can('reply') then raise exception 'PERM_DENIED'; end if;
    insert into support_messages(ticket_id, sender_kind, body, internal) values (p_id, 'staff', btrim(p_body), coalesce(p_internal,false));
    if not coalesce(p_internal,false) then update support_tickets set status = 'answered', updated_at = now(), closed_at = null where id = p_id; end if;
  elsif is_org_owner(t.org_id) then
    insert into support_messages(ticket_id, sender_kind, body, internal) values (p_id, 'customer', btrim(p_body), false);
    update support_tickets set status = 'open', updated_at = now(), closed_at = null where id = p_id;
  else raise exception 'PERM_DENIED'; end if;
end $$;

-- FUNCTION: support_set(uuid, text, uuid, boolean)
CREATE FUNCTION public.support_set(p_id uuid, p_status text DEFAULT NULL::text, p_assign uuid DEFAULT NULL::uuid, p_unassign boolean DEFAULT false) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_staff() then raise exception 'PERM_DENIED'; end if;
  if p_status is not null then
    if not staff_can('reply') then raise exception 'PERM_DENIED'; end if;
    if p_status not in ('open','answered','closed') then raise exception 'Estado inválido'; end if;
    update support_tickets set status = p_status, updated_at = now(), closed_at = case when p_status = 'closed' then now() end where id = p_id;
  end if;
  if p_assign is not null or p_unassign then
    if not staff_can('assign') then raise exception 'PERM_DENIED'; end if;
    update support_tickets set assigned_to = case when p_unassign then null else p_assign end, updated_at = now() where id = p_id;
  end if;
end $$;

-- FUNCTION: support_thread(uuid)
CREATE FUNCTION public.support_thread(p_id uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare t support_tickets%rowtype; staff boolean := is_platform_staff(); see boolean := staff_can('orgs');
begin
  select * into t from support_tickets where id = p_id;
  if not found then raise exception 'Ticket no encontrado'; end if;
  if not (staff or is_org_owner(t.org_id)) then raise exception 'PERM_DENIED'; end if;
  return jsonb_build_object(
    'ticket', jsonb_build_object('id', t.id, 'subject', t.subject, 'status', t.status, 'priority', t.priority, 'created_at', t.created_at,
        'assigned_to', t.assigned_to, 'assigned_name', (select full_name from profiles where id = t.assigned_to),
        'org', case when staff and see then (select o.name from organizations o where o.id = t.org_id) end,
        'plan', case when staff and see then (select p.name from organizations o join plans p on p.id = o.plan_id where o.id = t.org_id) end,
        'opener', (select full_name from profiles where id = t.opened_by)),
    'messages', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'kind', m.sender_kind, 'body', m.body, 'internal', m.internal,
        'at', m.created_at, 'by', (select full_name from profiles where id = m.sender_id)) order by m.created_at)
        from support_messages m where m.ticket_id = t.id and (staff or not m.internal)), '[]'::jsonb));
end $$;

-- ======================================================================
-- Triggers
-- ======================================================================

-- TRIGGER: support_leads ev_lead
CREATE TRIGGER ev_lead AFTER INSERT ON public.support_leads FOR EACH ROW EXECUTE FUNCTION public.ev_lead();

-- TRIGGER: support_messages ev_support_msg
CREATE TRIGGER ev_support_msg AFTER INSERT ON public.support_messages FOR EACH ROW EXECUTE FUNCTION public.ev_support_msg();

-- TRIGGER: platform_messages live_plat
CREATE TRIGGER live_plat AFTER INSERT ON public.platform_messages FOR EACH ROW EXECUTE FUNCTION public.live_ping_plat();

-- TRIGGER: plans plans_updated_at
CREATE TRIGGER plans_updated_at BEFORE UPDATE ON public.plans FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- TRIGGER: platform_account_notes platform_account_notes_audit
CREATE TRIGGER platform_account_notes_audit AFTER INSERT OR DELETE OR UPDATE ON public.platform_account_notes FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: platform_churn_reasons platform_churn_reasons_audit
CREATE TRIGGER platform_churn_reasons_audit AFTER INSERT OR DELETE OR UPDATE ON public.platform_churn_reasons FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: platform_notices platform_notices_live
CREATE TRIGGER platform_notices_live AFTER INSERT ON public.platform_notices FOR EACH ROW EXECUTE FUNCTION public.live_ping('notices');

-- TRIGGER: subscription_events subs_events_immutable
CREATE TRIGGER subs_events_immutable BEFORE DELETE OR UPDATE ON public.subscription_events FOR EACH ROW EXECUTE FUNCTION public.forbid_change();

-- TRIGGER: subscription_events subscription_events_audit
CREATE TRIGGER subscription_events_audit AFTER INSERT OR DELETE OR UPDATE ON public.subscription_events FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: subscription_events subscription_events_receipt_no
CREATE TRIGGER subscription_events_receipt_no BEFORE INSERT ON public.subscription_events FOR EACH ROW EXECUTE FUNCTION public.subscription_receipt_no();

-- TRIGGER: subscription_events subscription_events_referral
CREATE TRIGGER subscription_events_referral AFTER INSERT ON public.subscription_events FOR EACH ROW EXECUTE FUNCTION public.reward_referrer();

-- TRIGGER: subscription_events subscription_paid
CREATE TRIGGER subscription_paid AFTER INSERT ON public.subscription_events FOR EACH ROW EXECUTE FUNCTION public.on_subscription_paid();

-- TRIGGER: support_access_grants support_access_grants_audit
CREATE TRIGGER support_access_grants_audit AFTER INSERT OR DELETE OR UPDATE ON public.support_access_grants FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- ======================================================================
-- Seguridad por fila (RLS)
-- ======================================================================

-- ROW SECURITY: addon_plan_prices
ALTER TABLE public.addon_plan_prices ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: addons
ALTER TABLE public.addons ENABLE ROW LEVEL SECURITY;

-- POLICY: support_access_grants grants_insert
CREATE POLICY grants_insert ON public.support_access_grants FOR INSERT TO authenticated WITH CHECK ((public.is_org_owner(org_id) AND (granted_by = ( SELECT auth.uid() AS uid))));

-- POLICY: support_access_grants grants_read
CREATE POLICY grants_read ON public.support_access_grants FOR SELECT TO authenticated USING ((public.is_org_owner(org_id) OR public.is_platform_admin()));

-- POLICY: support_access_grants grants_update
CREATE POLICY grants_update ON public.support_access_grants FOR UPDATE TO authenticated USING (public.is_org_owner(org_id)) WITH CHECK (public.is_org_owner(org_id));

-- POLICY: platform_admins pa_read
CREATE POLICY pa_read ON public.platform_admins FOR SELECT TO authenticated USING (((user_id = ( SELECT auth.uid() AS uid)) OR public.is_platform_admin()));

-- ROW SECURITY: payment_proofs
ALTER TABLE public.payment_proofs ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: plans
ALTER TABLE public.plans ENABLE ROW LEVEL SECURITY;

-- POLICY: plans plans_admin_del
CREATE POLICY plans_admin_del ON public.plans FOR DELETE TO authenticated USING (public.is_platform_admin());

-- POLICY: plans plans_admin_ins
CREATE POLICY plans_admin_ins ON public.plans FOR INSERT TO authenticated WITH CHECK (public.is_platform_admin());

-- POLICY: plans plans_admin_upd
CREATE POLICY plans_admin_upd ON public.plans FOR UPDATE TO authenticated USING (public.is_platform_admin()) WITH CHECK (public.is_platform_admin());

-- POLICY: plans plans_read
CREATE POLICY plans_read ON public.plans FOR SELECT TO authenticated, anon USING (true);

-- ROW SECURITY: platform_account_notes
ALTER TABLE public.platform_account_notes ENABLE ROW LEVEL SECURITY;

-- POLICY: platform_account_notes platform_account_notes_admin
CREATE POLICY platform_account_notes_admin ON public.platform_account_notes FOR SELECT TO authenticated USING (public.is_platform_admin());

-- ROW SECURITY: platform_admins
ALTER TABLE public.platform_admins ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: platform_churn_reasons
ALTER TABLE public.platform_churn_reasons ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: platform_event_reads
ALTER TABLE public.platform_event_reads ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: platform_events
ALTER TABLE public.platform_events ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: platform_messages
ALTER TABLE public.platform_messages ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: platform_notices
ALTER TABLE public.platform_notices ENABLE ROW LEVEL SECURITY;

-- POLICY: platform_notices platform_notices_own
CREATE POLICY platform_notices_own ON public.platform_notices FOR SELECT TO authenticated USING ((user_id = auth.uid()));

-- ROW SECURITY: platform_settings
ALTER TABLE public.platform_settings ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: platform_staff
ALTER TABLE public.platform_staff ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: public_holidays
ALTER TABLE public.public_holidays ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: purge_auto_settings
ALTER TABLE public.purge_auto_settings ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: purge_key
ALTER TABLE public.purge_key ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: purge_log
ALTER TABLE public.purge_log ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: purge_requests
ALTER TABLE public.purge_requests ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: referral_rewards
ALTER TABLE public.referral_rewards ENABLE ROW LEVEL SECURITY;

-- POLICY: subscription_events subs_read
CREATE POLICY subs_read ON public.subscription_events FOR SELECT TO authenticated USING ((public.is_org_owner(org_id) OR public.is_platform_admin()));

-- ROW SECURITY: subscription_events
ALTER TABLE public.subscription_events ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: support_access_grants
ALTER TABLE public.support_access_grants ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: support_leads
ALTER TABLE public.support_leads ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: support_messages
ALTER TABLE public.support_messages ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: support_tickets
ALTER TABLE public.support_tickets ENABLE ROW LEVEL SECURITY;

-- ======================================================================
-- Permisos (GRANT/REVOKE)
-- ======================================================================

-- ACL: FUNCTION addon_cap(p_org uuid, p_code text, p_default integer)
REVOKE ALL ON FUNCTION public.addon_cap(p_org uuid, p_code text, p_default integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.addon_cap(p_org uuid, p_code text, p_default integer) TO service_role;

-- ACL: FUNCTION addon_price(p_org uuid, p_code text, p_latam boolean)
REVOKE ALL ON FUNCTION public.addon_price(p_org uuid, p_code text, p_latam boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.addon_price(p_org uuid, p_code text, p_latam boolean) TO service_role;

-- ACL: FUNCTION admin_account(p_org uuid)
REVOKE ALL ON FUNCTION public.admin_account(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_account(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.admin_account(p_org uuid) TO service_role;

-- ACL: FUNCTION admin_account_note_add(p_org uuid, p_body text, p_promise_date date, p_promise_amount numeric)
REVOKE ALL ON FUNCTION public.admin_account_note_add(p_org uuid, p_body text, p_promise_date date, p_promise_amount numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_account_note_add(p_org uuid, p_body text, p_promise_date date, p_promise_amount numeric) TO authenticated;
GRANT ALL ON FUNCTION public.admin_account_note_add(p_org uuid, p_body text, p_promise_date date, p_promise_amount numeric) TO service_role;

-- ACL: FUNCTION admin_account_note_done(p_id uuid)
REVOKE ALL ON FUNCTION public.admin_account_note_done(p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_account_note_done(p_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.admin_account_note_done(p_id uuid) TO service_role;

-- ACL: FUNCTION admin_account_row(p_org uuid)
REVOKE ALL ON FUNCTION public.admin_account_row(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_account_row(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.admin_account_row(p_org uuid) TO service_role;

-- ACL: FUNCTION admin_accounts()
REVOKE ALL ON FUNCTION public.admin_accounts() FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_accounts() TO authenticated;
GRANT ALL ON FUNCTION public.admin_accounts() TO service_role;

-- ACL: FUNCTION admin_activity(p_limit integer)
REVOKE ALL ON FUNCTION public.admin_activity(p_limit integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_activity(p_limit integer) TO authenticated;
GRANT ALL ON FUNCTION public.admin_activity(p_limit integer) TO service_role;

-- ACL: FUNCTION admin_addons()
REVOKE ALL ON FUNCTION public.admin_addons() FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_addons() TO authenticated;
GRANT ALL ON FUNCTION public.admin_addons() TO service_role;

-- ACL: FUNCTION admin_announce(p_title text, p_body text, p_org uuid, p_days integer)
REVOKE ALL ON FUNCTION public.admin_announce(p_title text, p_body text, p_org uuid, p_days integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_announce(p_title text, p_body text, p_org uuid, p_days integer) TO authenticated;
GRANT ALL ON FUNCTION public.admin_announce(p_title text, p_body text, p_org uuid, p_days integer) TO service_role;

-- ACL: FUNCTION admin_announcement_delete(p_id uuid)
REVOKE ALL ON FUNCTION public.admin_announcement_delete(p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_announcement_delete(p_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.admin_announcement_delete(p_id uuid) TO service_role;

-- ACL: FUNCTION admin_announcements()
REVOKE ALL ON FUNCTION public.admin_announcements() FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_announcements() TO authenticated;
GRANT ALL ON FUNCTION public.admin_announcements() TO service_role;

-- ACL: FUNCTION admin_change_plan(p_org uuid, p_plan text)
REVOKE ALL ON FUNCTION public.admin_change_plan(p_org uuid, p_plan text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_change_plan(p_org uuid, p_plan text) TO authenticated;
GRANT ALL ON FUNCTION public.admin_change_plan(p_org uuid, p_plan text) TO service_role;

-- ACL: FUNCTION admin_clear_pilot(p_org uuid)
REVOKE ALL ON FUNCTION public.admin_clear_pilot(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_clear_pilot(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.admin_clear_pilot(p_org uuid) TO service_role;

-- ACL: FUNCTION admin_collections()
REVOKE ALL ON FUNCTION public.admin_collections() FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_collections() TO authenticated;
GRANT ALL ON FUNCTION public.admin_collections() TO service_role;

-- ACL: FUNCTION admin_decide_payment_proof(p_id uuid, p_approve boolean, p_amount_usd numeric, p_note text)
REVOKE ALL ON FUNCTION public.admin_decide_payment_proof(p_id uuid, p_approve boolean, p_amount_usd numeric, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_decide_payment_proof(p_id uuid, p_approve boolean, p_amount_usd numeric, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.admin_decide_payment_proof(p_id uuid, p_approve boolean, p_amount_usd numeric, p_note text) TO service_role;

-- ACL: FUNCTION admin_demo_create(p_niche text, p_label text, p_kind text, p_modules text[])
REVOKE ALL ON FUNCTION public.admin_demo_create(p_niche text, p_label text, p_kind text, p_modules text[]) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_demo_create(p_niche text, p_label text, p_kind text, p_modules text[]) TO authenticated;
GRANT ALL ON FUNCTION public.admin_demo_create(p_niche text, p_label text, p_kind text, p_modules text[]) TO service_role;

-- ACL: FUNCTION admin_demo_enter(p_niche text, p_role text)
REVOKE ALL ON FUNCTION public.admin_demo_enter(p_niche text, p_role text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_demo_enter(p_niche text, p_role text) TO authenticated;
GRANT ALL ON FUNCTION public.admin_demo_enter(p_niche text, p_role text) TO service_role;

-- ACL: FUNCTION admin_demo_exit()
REVOKE ALL ON FUNCTION public.admin_demo_exit() FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_demo_exit() TO authenticated;
GRANT ALL ON FUNCTION public.admin_demo_exit() TO service_role;

-- ACL: FUNCTION admin_demo_seed(p_org uuid)
REVOKE ALL ON FUNCTION public.admin_demo_seed(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_demo_seed(p_org uuid) TO service_role;

-- ACL: FUNCTION admin_demo_seed_comida(p_org uuid)
REVOKE ALL ON FUNCTION public.admin_demo_seed_comida(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_demo_seed_comida(p_org uuid) TO service_role;

-- ACL: FUNCTION admin_demo_seed_comida_datos(p_org uuid)
REVOKE ALL ON FUNCTION public.admin_demo_seed_comida_datos(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_demo_seed_comida_datos(p_org uuid) TO service_role;

-- ACL: FUNCTION admin_demo_state()
REVOKE ALL ON FUNCTION public.admin_demo_state() FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_demo_state() TO authenticated;
GRANT ALL ON FUNCTION public.admin_demo_state() TO service_role;

-- ACL: FUNCTION admin_extend_trial(p_org uuid, p_days integer)
REVOKE ALL ON FUNCTION public.admin_extend_trial(p_org uuid, p_days integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_extend_trial(p_org uuid, p_days integer) TO authenticated;
GRANT ALL ON FUNCTION public.admin_extend_trial(p_org uuid, p_days integer) TO service_role;

-- ACL: FUNCTION admin_log_reminder(p_org uuid, p_subject text)
REVOKE ALL ON FUNCTION public.admin_log_reminder(p_org uuid, p_subject text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_log_reminder(p_org uuid, p_subject text) TO authenticated;
GRANT ALL ON FUNCTION public.admin_log_reminder(p_org uuid, p_subject text) TO service_role;

-- ACL: FUNCTION admin_org_overview()
REVOKE ALL ON FUNCTION public.admin_org_overview() FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_org_overview() TO authenticated;
GRANT ALL ON FUNCTION public.admin_org_overview() TO service_role;

-- ACL: FUNCTION admin_org_usage()
REVOKE ALL ON FUNCTION public.admin_org_usage() FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_org_usage() TO authenticated;
GRANT ALL ON FUNCTION public.admin_org_usage() TO service_role;

-- ACL: FUNCTION admin_payment_methods()
REVOKE ALL ON FUNCTION public.admin_payment_methods() FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_payment_methods() TO authenticated;
GRANT ALL ON FUNCTION public.admin_payment_methods() TO service_role;

-- ACL: FUNCTION admin_payment_proofs(p_status text)
REVOKE ALL ON FUNCTION public.admin_payment_proofs(p_status text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_payment_proofs(p_status text) TO authenticated;
GRANT ALL ON FUNCTION public.admin_payment_proofs(p_status text) TO service_role;

-- ACL: FUNCTION admin_pilots()
REVOKE ALL ON FUNCTION public.admin_pilots() FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_pilots() TO authenticated;
GRANT ALL ON FUNCTION public.admin_pilots() TO service_role;

-- ACL: FUNCTION admin_plans()
REVOKE ALL ON FUNCTION public.admin_plans() FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_plans() TO authenticated;
GRANT ALL ON FUNCTION public.admin_plans() TO service_role;

-- ACL: FUNCTION admin_purge_org(p_org uuid, p_confirm text, p_actor uuid)
REVOKE ALL ON FUNCTION public.admin_purge_org(p_org uuid, p_confirm text, p_actor uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_purge_org(p_org uuid, p_confirm text, p_actor uuid) TO service_role;

-- ACL: FUNCTION admin_record_payment(p_org uuid, p_amount numeric, p_months integer, p_ref text, p_method text, p_currency text, p_amount_paid numeric, p_note text)
REVOKE ALL ON FUNCTION public.admin_record_payment(p_org uuid, p_amount numeric, p_months integer, p_ref text, p_method text, p_currency text, p_amount_paid numeric, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_record_payment(p_org uuid, p_amount numeric, p_months integer, p_ref text, p_method text, p_currency text, p_amount_paid numeric, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.admin_record_payment(p_org uuid, p_amount numeric, p_months integer, p_ref text, p_method text, p_currency text, p_amount_paid numeric, p_note text) TO service_role;

-- ACL: FUNCTION admin_save_addon(p_code text, p_price_usd numeric, p_price_global_usd numeric, p_max_units integer)
REVOKE ALL ON FUNCTION public.admin_save_addon(p_code text, p_price_usd numeric, p_price_global_usd numeric, p_max_units integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_save_addon(p_code text, p_price_usd numeric, p_price_global_usd numeric, p_max_units integer) TO authenticated;
GRANT ALL ON FUNCTION public.admin_save_addon(p_code text, p_price_usd numeric, p_price_global_usd numeric, p_max_units integer) TO service_role;

-- ACL: FUNCTION admin_save_plan(p_code text, p_name text, p_price_usd numeric, p_price_global_usd numeric, p_max_companies integer, p_max_branches integer, p_max_users integer, p_max_storage_mb integer, p_max_store_products integer, p_chat_retention_days integer)
REVOKE ALL ON FUNCTION public.admin_save_plan(p_code text, p_name text, p_price_usd numeric, p_price_global_usd numeric, p_max_companies integer, p_max_branches integer, p_max_users integer, p_max_storage_mb integer, p_max_store_products integer, p_chat_retention_days integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_save_plan(p_code text, p_name text, p_price_usd numeric, p_price_global_usd numeric, p_max_companies integer, p_max_branches integer, p_max_users integer, p_max_storage_mb integer, p_max_store_products integer, p_chat_retention_days integer) TO authenticated;
GRANT ALL ON FUNCTION public.admin_save_plan(p_code text, p_name text, p_price_usd numeric, p_price_global_usd numeric, p_max_companies integer, p_max_branches integer, p_max_users integer, p_max_storage_mb integer, p_max_store_products integer, p_chat_retention_days integer) TO service_role;

-- ACL: FUNCTION admin_send_reminder(p_org uuid, p_title text, p_body text)
REVOKE ALL ON FUNCTION public.admin_send_reminder(p_org uuid, p_title text, p_body text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_send_reminder(p_org uuid, p_title text, p_body text) TO authenticated;
GRANT ALL ON FUNCTION public.admin_send_reminder(p_org uuid, p_title text, p_body text) TO service_role;

-- ACL: FUNCTION admin_set_payment_methods(p_value jsonb)
REVOKE ALL ON FUNCTION public.admin_set_payment_methods(p_value jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_set_payment_methods(p_value jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.admin_set_payment_methods(p_value jsonb) TO service_role;

-- ACL: FUNCTION admin_set_pilot(p_org uuid, p_until date, p_discount_pct integer)
REVOKE ALL ON FUNCTION public.admin_set_pilot(p_org uuid, p_until date, p_discount_pct integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_set_pilot(p_org uuid, p_until date, p_discount_pct integer) TO authenticated;
GRANT ALL ON FUNCTION public.admin_set_pilot(p_org uuid, p_until date, p_discount_pct integer) TO service_role;

-- ACL: FUNCTION admin_set_transfer_info(p_value jsonb)
REVOKE ALL ON FUNCTION public.admin_set_transfer_info(p_value jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_set_transfer_info(p_value jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.admin_set_transfer_info(p_value jsonb) TO service_role;

-- ACL: FUNCTION admin_void_payment(p_event uuid, p_reason text)
REVOKE ALL ON FUNCTION public.admin_void_payment(p_event uuid, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_void_payment(p_event uuid, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION public.admin_void_payment(p_event uuid, p_reason text) TO service_role;

-- ACL: FUNCTION apply_referral(p_code text)
REVOKE ALL ON FUNCTION public.apply_referral(p_code text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.apply_referral(p_code text) TO authenticated;
GRANT ALL ON FUNCTION public.apply_referral(p_code text) TO service_role;

-- ACL: FUNCTION auto_purge_candidates(p_all boolean)
REVOKE ALL ON FUNCTION public.auto_purge_candidates(p_all boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.auto_purge_candidates(p_all boolean) TO service_role;

-- ACL: FUNCTION auto_purge_org(p_org uuid)
REVOKE ALL ON FUNCTION public.auto_purge_org(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.auto_purge_org(p_org uuid) TO service_role;

-- ACL: FUNCTION auto_purge_settings_get()
REVOKE ALL ON FUNCTION public.auto_purge_settings_get() FROM PUBLIC;
GRANT ALL ON FUNCTION public.auto_purge_settings_get() TO service_role;

-- ACL: FUNCTION auto_purge_settings_set(p_actor uuid, p_enabled boolean)
REVOKE ALL ON FUNCTION public.auto_purge_settings_set(p_actor uuid, p_enabled boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.auto_purge_settings_set(p_actor uuid, p_enabled boolean) TO service_role;

-- ACL: FUNCTION billing_apply(p_provider text, p_event text, p_org uuid, p_plan_code text, p_data jsonb)
REVOKE ALL ON FUNCTION public.billing_apply(p_provider text, p_event text, p_org uuid, p_plan_code text, p_data jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.billing_apply(p_provider text, p_event text, p_org uuid, p_plan_code text, p_data jsonb) TO service_role;

-- ACL: FUNCTION billing_my_access()
REVOKE ALL ON FUNCTION public.billing_my_access() FROM PUBLIC;
GRANT ALL ON FUNCTION public.billing_my_access() TO authenticated;
GRANT ALL ON FUNCTION public.billing_my_access() TO service_role;

-- ACL: FUNCTION billing_payment_methods()
REVOKE ALL ON FUNCTION public.billing_payment_methods() FROM PUBLIC;
GRANT ALL ON FUNCTION public.billing_payment_methods() TO authenticated;
GRANT ALL ON FUNCTION public.billing_payment_methods() TO service_role;

-- ACL: FUNCTION billing_record_payment(p_org uuid, p_amount numeric, p_months integer, p_ref text, p_method text, p_currency text, p_amount_paid numeric, p_note text)
REVOKE ALL ON FUNCTION public.billing_record_payment(p_org uuid, p_amount numeric, p_months integer, p_ref text, p_method text, p_currency text, p_amount_paid numeric, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.billing_record_payment(p_org uuid, p_amount numeric, p_months integer, p_ref text, p_method text, p_currency text, p_amount_paid numeric, p_note text) TO service_role;

-- ACL: FUNCTION billing_reminders_push()
REVOKE ALL ON FUNCTION public.billing_reminders_push() FROM PUBLIC;
GRANT ALL ON FUNCTION public.billing_reminders_push() TO service_role;

-- ACL: FUNCTION billing_reminders_run()
REVOKE ALL ON FUNCTION public.billing_reminders_run() FROM PUBLIC;
GRANT ALL ON FUNCTION public.billing_reminders_run() TO service_role;

-- ACL: FUNCTION billing_transfer_info()
REVOKE ALL ON FUNCTION public.billing_transfer_info() FROM PUBLIC;
GRANT ALL ON FUNCTION public.billing_transfer_info() TO authenticated;
GRANT ALL ON FUNCTION public.billing_transfer_info() TO service_role;

-- ACL: FUNCTION can_access_billing_file(p_name text, p_write boolean)
REVOKE ALL ON FUNCTION public.can_access_billing_file(p_name text, p_write boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_access_billing_file(p_name text, p_write boolean) TO authenticated;
GRANT ALL ON FUNCTION public.can_access_billing_file(p_name text, p_write boolean) TO service_role;

-- ACL: FUNCTION clear_referred_by()
REVOKE ALL ON FUNCTION public.clear_referred_by() FROM PUBLIC;
GRANT ALL ON FUNCTION public.clear_referred_by() TO service_role;

-- ACL: FUNCTION enforce_plan_limits()
REVOKE ALL ON FUNCTION public.enforce_plan_limits() FROM PUBLIC;
GRANT ALL ON FUNCTION public.enforce_plan_limits() TO service_role;

-- ACL: FUNCTION ensure_referral_code(p_org uuid)
REVOKE ALL ON FUNCTION public.ensure_referral_code(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ensure_referral_code(p_org uuid) TO service_role;

-- ACL: FUNCTION ev_company()
REVOKE ALL ON FUNCTION public.ev_company() FROM PUBLIC;
GRANT ALL ON FUNCTION public.ev_company() TO service_role;

-- ACL: FUNCTION ev_lead()
REVOKE ALL ON FUNCTION public.ev_lead() FROM PUBLIC;
GRANT ALL ON FUNCTION public.ev_lead() TO service_role;

-- ACL: FUNCTION ev_support_msg()
REVOKE ALL ON FUNCTION public.ev_support_msg() FROM PUBLIC;
GRANT ALL ON FUNCTION public.ev_support_msg() TO service_role;

-- ACL: FUNCTION has_support_grant(p_org uuid)
REVOKE ALL ON FUNCTION public.has_support_grant(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.has_support_grant(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.has_support_grant(p_org uuid) TO service_role;

-- ACL: FUNCTION holidays_next(p_country text, p_limit integer)
REVOKE ALL ON FUNCTION public.holidays_next(p_country text, p_limit integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.holidays_next(p_country text, p_limit integer) TO authenticated;
GRANT ALL ON FUNCTION public.holidays_next(p_country text, p_limit integer) TO service_role;

-- ACL: FUNCTION holidays_sync(p_year integer)
REVOKE ALL ON FUNCTION public.holidays_sync(p_year integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.holidays_sync(p_year integer) TO service_role;

-- ACL: FUNCTION is_platform_admin()
REVOKE ALL ON FUNCTION public.is_platform_admin() FROM PUBLIC;
GRANT ALL ON FUNCTION public.is_platform_admin() TO authenticated;
GRANT ALL ON FUNCTION public.is_platform_admin() TO service_role;

-- ACL: FUNCTION is_platform_staff()
REVOKE ALL ON FUNCTION public.is_platform_staff() FROM PUBLIC;
GRANT ALL ON FUNCTION public.is_platform_staff() TO authenticated;
GRANT ALL ON FUNCTION public.is_platform_staff() TO service_role;

-- ACL: FUNCTION limits_admin(p_org uuid)
REVOKE ALL ON FUNCTION public.limits_admin(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.limits_admin(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.limits_admin(p_org uuid) TO service_role;

-- ACL: FUNCTION my_addons(p_org uuid)
REVOKE ALL ON FUNCTION public.my_addons(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_addons(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.my_addons(p_org uuid) TO service_role;

-- ACL: FUNCTION my_billing(p_org uuid)
REVOKE ALL ON FUNCTION public.my_billing(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_billing(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.my_billing(p_org uuid) TO service_role;

-- ACL: FUNCTION my_payment_proofs(p_org uuid)
REVOKE ALL ON FUNCTION public.my_payment_proofs(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_payment_proofs(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.my_payment_proofs(p_org uuid) TO service_role;

-- ACL: FUNCTION my_referrals(p_org uuid)
REVOKE ALL ON FUNCTION public.my_referrals(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_referrals(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.my_referrals(p_org uuid) TO service_role;

-- ACL: FUNCTION on_subscription_paid()
REVOKE ALL ON FUNCTION public.on_subscription_paid() FROM PUBLIC;
GRANT ALL ON FUNCTION public.on_subscription_paid() TO service_role;

-- ACL: FUNCTION plan_addon_cap(p_plan text, p_code text)
REVOKE ALL ON FUNCTION public.plan_addon_cap(p_plan text, p_code text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.plan_addon_cap(p_plan text, p_code text) TO authenticated;
GRANT ALL ON FUNCTION public.plan_addon_cap(p_plan text, p_code text) TO service_role;

-- ACL: FUNCTION plan_addon_price(p_plan text, p_code text, p_latam boolean)
REVOKE ALL ON FUNCTION public.plan_addon_price(p_plan text, p_code text, p_latam boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.plan_addon_price(p_plan text, p_code text, p_latam boolean) TO service_role;

-- ACL: FUNCTION plan_price_for(p_plan uuid, p_org uuid)
REVOKE ALL ON FUNCTION public.plan_price_for(p_plan uuid, p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.plan_price_for(p_plan uuid, p_org uuid) TO service_role;

-- ACL: FUNCTION platform_aal2()
GRANT ALL ON FUNCTION public.platform_aal2() TO authenticated;
GRANT ALL ON FUNCTION public.platform_aal2() TO service_role;

-- ACL: FUNCTION platform_access()
REVOKE ALL ON FUNCTION public.platform_access() FROM PUBLIC;
GRANT ALL ON FUNCTION public.platform_access() TO authenticated;
GRANT ALL ON FUNCTION public.platform_access() TO service_role;

-- ACL: FUNCTION platform_chat_contacts()
REVOKE ALL ON FUNCTION public.platform_chat_contacts() FROM PUBLIC;
GRANT ALL ON FUNCTION public.platform_chat_contacts() TO authenticated;
GRANT ALL ON FUNCTION public.platform_chat_contacts() TO service_role;

-- ACL: FUNCTION platform_chat_list(p_with uuid)
REVOKE ALL ON FUNCTION public.platform_chat_list(p_with uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.platform_chat_list(p_with uuid) TO authenticated;
GRANT ALL ON FUNCTION public.platform_chat_list(p_with uuid) TO service_role;

-- ACL: FUNCTION platform_chat_send(p_to uuid, p_body text)
REVOKE ALL ON FUNCTION public.platform_chat_send(p_to uuid, p_body text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.platform_chat_send(p_to uuid, p_body text) TO authenticated;
GRANT ALL ON FUNCTION public.platform_chat_send(p_to uuid, p_body text) TO service_role;

-- ACL: FUNCTION platform_event_group(p_kind text)
REVOKE ALL ON FUNCTION public.platform_event_group(p_kind text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.platform_event_group(p_kind text) TO service_role;

-- ACL: FUNCTION platform_event_visible(p_kind text)
REVOKE ALL ON FUNCTION public.platform_event_visible(p_kind text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.platform_event_visible(p_kind text) TO service_role;

-- ACL: FUNCTION platform_events_archive(p_id uuid, p_restore boolean)
REVOKE ALL ON FUNCTION public.platform_events_archive(p_id uuid, p_restore boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.platform_events_archive(p_id uuid, p_restore boolean) TO authenticated;
GRANT ALL ON FUNCTION public.platform_events_archive(p_id uuid, p_restore boolean) TO service_role;

-- ACL: FUNCTION platform_events_list(p_group text, p_archived boolean)
REVOKE ALL ON FUNCTION public.platform_events_list(p_group text, p_archived boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.platform_events_list(p_group text, p_archived boolean) TO authenticated;
GRANT ALL ON FUNCTION public.platform_events_list(p_group text, p_archived boolean) TO service_role;

-- ACL: FUNCTION platform_events_read(p_id uuid)
REVOKE ALL ON FUNCTION public.platform_events_read(p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.platform_events_read(p_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.platform_events_read(p_id uuid) TO service_role;

-- ACL: FUNCTION platform_lead_set(p_id uuid, p_status text)
REVOKE ALL ON FUNCTION public.platform_lead_set(p_id uuid, p_status text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.platform_lead_set(p_id uuid, p_status text) TO authenticated;
GRANT ALL ON FUNCTION public.platform_lead_set(p_id uuid, p_status text) TO service_role;

-- ACL: FUNCTION platform_leads_list(p_status text)
REVOKE ALL ON FUNCTION public.platform_leads_list(p_status text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.platform_leads_list(p_status text) TO authenticated;
GRANT ALL ON FUNCTION public.platform_leads_list(p_status text) TO service_role;

-- ACL: FUNCTION platform_metrics()
REVOKE ALL ON FUNCTION public.platform_metrics() FROM PUBLIC;
GRANT ALL ON FUNCTION public.platform_metrics() TO authenticated;
GRANT ALL ON FUNCTION public.platform_metrics() TO service_role;

-- ACL: FUNCTION platform_mrr_usd()
REVOKE ALL ON FUNCTION public.platform_mrr_usd() FROM PUBLIC;
GRANT ALL ON FUNCTION public.platform_mrr_usd() TO service_role;
GRANT ALL ON FUNCTION public.platform_mrr_usd() TO authenticated;

-- ACL: FUNCTION process_subscriptions()
REVOKE ALL ON FUNCTION public.process_subscriptions() FROM PUBLIC;
GRANT ALL ON FUNCTION public.process_subscriptions() TO service_role;

-- ACL: FUNCTION public_addons()
GRANT ALL ON FUNCTION public.public_addons() TO authenticated;
GRANT ALL ON FUNCTION public.public_addons() TO service_role;
GRANT ALL ON FUNCTION public.public_addons() TO anon;

-- ACL: FUNCTION public_plans()
GRANT ALL ON FUNCTION public.public_plans() TO authenticated;
GRANT ALL ON FUNCTION public.public_plans() TO service_role;
GRANT ALL ON FUNCTION public.public_plans() TO anon;

-- ACL: FUNCTION public_submit_lead(p_name text, p_phone text, p_email text, p_place text, p_note text, p_answers jsonb)
GRANT ALL ON FUNCTION public.public_submit_lead(p_name text, p_phone text, p_email text, p_place text, p_note text, p_answers jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.public_submit_lead(p_name text, p_phone text, p_email text, p_place text, p_note text, p_answers jsonb) TO service_role;
GRANT ALL ON FUNCTION public.public_submit_lead(p_name text, p_phone text, p_email text, p_place text, p_note text, p_answers jsonb) TO anon;

-- ACL: FUNCTION purge_assert(p_actor uuid)
REVOKE ALL ON FUNCTION public.purge_assert(p_actor uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.purge_assert(p_actor uuid) TO service_role;

-- ACL: FUNCTION purge_attempt(p_actor uuid, p_ok boolean)
REVOKE ALL ON FUNCTION public.purge_attempt(p_actor uuid, p_ok boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.purge_attempt(p_actor uuid, p_ok boolean) TO service_role;

-- ACL: FUNCTION purge_consume(p_actor uuid, p_request uuid, p_name text)
REVOKE ALL ON FUNCTION public.purge_consume(p_actor uuid, p_request uuid, p_name text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.purge_consume(p_actor uuid, p_request uuid, p_name text) TO service_role;

-- ACL: FUNCTION purge_lock_state(p_actor uuid)
REVOKE ALL ON FUNCTION public.purge_lock_state(p_actor uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.purge_lock_state(p_actor uuid) TO service_role;

-- ACL: FUNCTION purge_log_add(p_actor uuid, p_org uuid, p_name text, p_action text, p_ok boolean, p_detail text)
REVOKE ALL ON FUNCTION public.purge_log_add(p_actor uuid, p_org uuid, p_name text, p_action text, p_ok boolean, p_detail text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.purge_log_add(p_actor uuid, p_org uuid, p_name text, p_action text, p_ok boolean, p_detail text) TO service_role;

-- ACL: FUNCTION purge_start(p_actor uuid, p_org uuid)
REVOKE ALL ON FUNCTION public.purge_start(p_actor uuid, p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.purge_start(p_actor uuid, p_org uuid) TO service_role;

-- ACL: FUNCTION referral_valid(p_code text)
GRANT ALL ON FUNCTION public.referral_valid(p_code text) TO authenticated;
GRANT ALL ON FUNCTION public.referral_valid(p_code text) TO service_role;
GRANT ALL ON FUNCTION public.referral_valid(p_code text) TO anon;

-- ACL: FUNCTION reward_referrer()
REVOKE ALL ON FUNCTION public.reward_referrer() FROM PUBLIC;
GRANT ALL ON FUNCTION public.reward_referrer() TO service_role;

-- ACL: FUNCTION set_my_addons(p_org uuid, p_users integer, p_branches integer, p_storage_units integer)
REVOKE ALL ON FUNCTION public.set_my_addons(p_org uuid, p_users integer, p_branches integer, p_storage_units integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_my_addons(p_org uuid, p_users integer, p_branches integer, p_storage_units integer) TO authenticated;
GRANT ALL ON FUNCTION public.set_my_addons(p_org uuid, p_users integer, p_branches integer, p_storage_units integer) TO service_role;

-- ACL: FUNCTION set_trial_plan(p_org uuid, p_plan text)
REVOKE ALL ON FUNCTION public.set_trial_plan(p_org uuid, p_plan text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_trial_plan(p_org uuid, p_plan text) TO authenticated;
GRANT ALL ON FUNCTION public.set_trial_plan(p_org uuid, p_plan text) TO service_role;

-- ACL: FUNCTION storage_has_room(p_name text)
REVOKE ALL ON FUNCTION public.storage_has_room(p_name text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.storage_has_room(p_name text) TO authenticated;
GRANT ALL ON FUNCTION public.storage_has_room(p_name text) TO service_role;

-- ACL: FUNCTION submit_payment_proof(p_org uuid, p_months integer, p_amount numeric, p_currency text, p_reference text, p_path text, p_method text)
REVOKE ALL ON FUNCTION public.submit_payment_proof(p_org uuid, p_months integer, p_amount numeric, p_currency text, p_reference text, p_path text, p_method text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.submit_payment_proof(p_org uuid, p_months integer, p_amount numeric, p_currency text, p_reference text, p_path text, p_method text) TO authenticated;
GRANT ALL ON FUNCTION public.submit_payment_proof(p_org uuid, p_months integer, p_amount numeric, p_currency text, p_reference text, p_path text, p_method text) TO service_role;

-- ACL: FUNCTION support_inbox(p_status text)
REVOKE ALL ON FUNCTION public.support_inbox(p_status text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.support_inbox(p_status text) TO authenticated;
GRANT ALL ON FUNCTION public.support_inbox(p_status text) TO service_role;

-- ACL: FUNCTION support_my_tickets(p_org uuid)
REVOKE ALL ON FUNCTION public.support_my_tickets(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.support_my_tickets(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.support_my_tickets(p_org uuid) TO service_role;

-- ACL: FUNCTION support_open(p_org uuid, p_subject text, p_body text, p_priority text)
REVOKE ALL ON FUNCTION public.support_open(p_org uuid, p_subject text, p_body text, p_priority text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.support_open(p_org uuid, p_subject text, p_body text, p_priority text) TO authenticated;
GRANT ALL ON FUNCTION public.support_open(p_org uuid, p_subject text, p_body text, p_priority text) TO service_role;

-- ACL: FUNCTION support_reply(p_id uuid, p_body text, p_internal boolean)
REVOKE ALL ON FUNCTION public.support_reply(p_id uuid, p_body text, p_internal boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.support_reply(p_id uuid, p_body text, p_internal boolean) TO authenticated;
GRANT ALL ON FUNCTION public.support_reply(p_id uuid, p_body text, p_internal boolean) TO service_role;

-- ACL: FUNCTION support_set(p_id uuid, p_status text, p_assign uuid, p_unassign boolean)
REVOKE ALL ON FUNCTION public.support_set(p_id uuid, p_status text, p_assign uuid, p_unassign boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.support_set(p_id uuid, p_status text, p_assign uuid, p_unassign boolean) TO authenticated;
GRANT ALL ON FUNCTION public.support_set(p_id uuid, p_status text, p_assign uuid, p_unassign boolean) TO service_role;

-- ACL: FUNCTION support_thread(p_id uuid)
REVOKE ALL ON FUNCTION public.support_thread(p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.support_thread(p_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.support_thread(p_id uuid) TO service_role;

-- ACL: TABLE addon_plan_prices
GRANT ALL ON TABLE public.addon_plan_prices TO service_role;

-- ACL: TABLE addons
GRANT ALL ON TABLE public.addons TO authenticated;
GRANT ALL ON TABLE public.addons TO service_role;

-- ACL: TABLE payment_proofs
GRANT ALL ON TABLE public.payment_proofs TO service_role;

-- ACL: TABLE plans
GRANT ALL ON TABLE public.plans TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.plans TO authenticated;

-- ACL: TABLE platform_account_notes
GRANT ALL ON TABLE public.platform_account_notes TO authenticated;
GRANT ALL ON TABLE public.platform_account_notes TO service_role;

-- ACL: TABLE platform_admins
GRANT ALL ON TABLE public.platform_admins TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.platform_admins TO authenticated;

-- ACL: TABLE platform_churn_reasons
GRANT ALL ON TABLE public.platform_churn_reasons TO authenticated;
GRANT ALL ON TABLE public.platform_churn_reasons TO service_role;

-- ACL: TABLE platform_event_reads
GRANT ALL ON TABLE public.platform_event_reads TO service_role;

-- ACL: TABLE platform_events
GRANT ALL ON TABLE public.platform_events TO authenticated;
GRANT ALL ON TABLE public.platform_events TO service_role;

-- ACL: TABLE platform_messages
GRANT ALL ON TABLE public.platform_messages TO service_role;

-- ACL: TABLE platform_notices
GRANT ALL ON TABLE public.platform_notices TO authenticated;
GRANT ALL ON TABLE public.platform_notices TO service_role;

-- ACL: TABLE platform_settings
GRANT ALL ON TABLE public.platform_settings TO service_role;

-- ACL: TABLE platform_staff
GRANT ALL ON TABLE public.platform_staff TO service_role;

-- ACL: TABLE public_holidays
GRANT ALL ON TABLE public.public_holidays TO authenticated;
GRANT ALL ON TABLE public.public_holidays TO service_role;

-- ACL: TABLE purge_auto_settings
GRANT ALL ON TABLE public.purge_auto_settings TO service_role;

-- ACL: TABLE purge_key
GRANT ALL ON TABLE public.purge_key TO service_role;

-- ACL: TABLE purge_log
GRANT ALL ON TABLE public.purge_log TO service_role;

-- ACL: SEQUENCE purge_log_id_seq
GRANT ALL ON SEQUENCE public.purge_log_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.purge_log_id_seq TO service_role;

-- ACL: TABLE purge_requests
GRANT ALL ON TABLE public.purge_requests TO service_role;

-- ACL: TABLE referral_rewards
GRANT ALL ON TABLE public.referral_rewards TO authenticated;
GRANT ALL ON TABLE public.referral_rewards TO service_role;

-- ACL: TABLE subscription_events
GRANT ALL ON TABLE public.subscription_events TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.subscription_events TO authenticated;

-- ACL: TABLE support_access_grants
GRANT ALL ON TABLE public.support_access_grants TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.support_access_grants TO authenticated;

-- ACL: TABLE support_leads
GRANT ALL ON TABLE public.support_leads TO authenticated;
GRANT ALL ON TABLE public.support_leads TO service_role;

-- ACL: TABLE support_messages
GRANT ALL ON TABLE public.support_messages TO service_role;

-- ACL: TABLE support_tickets
GRANT ALL ON TABLE public.support_tickets TO service_role;

-- ======================================================================
-- Comentarios
-- ======================================================================

-- COMMENT: TABLE platform_account_notes
COMMENT ON TABLE public.platform_account_notes IS 'Notas internas de la plataforma por cuenta. Sin regla de solo lectura de la cuenta (como support_*).';

-- COMMENT: COLUMN subscription_events.routes
COMMENT ON COLUMN public.subscription_events.routes IS 'Rutas de cobranza que cubre el pago (null en los demás rubros)';

-- COMMENT: COLUMN subscription_events.kind
COMMENT ON COLUMN public.subscription_events.kind IS 'period: pago de meses; extra_routes: cobro proporcional de rutas agregadas';
