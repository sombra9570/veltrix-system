-- Núcleo: organizaciones, empresas, sucursales, usuarios y dispositivos
-- Generado desde la base de datos real por scripts/schema/dividir.py. No editar a mano:
-- los cambios se hacen con una migración nueva en supabase/migrations/.

-- ======================================================================
-- Tablas
-- ======================================================================

-- TABLE: branches
CREATE TABLE public.branches (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    code text NOT NULL,
    name text NOT NULL,
    timezone text DEFAULT 'America/La_Paz'::text NOT NULL,
    address text,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    created_by uuid,
    deleted_at timestamp with time zone,
    allow_negative_stock boolean DEFAULT false NOT NULL,
    lang text,
    dispatch_since timestamp with time zone,
    pay_qr_path text,
    pay_qr_note text,
    delivery_enabled boolean DEFAULT false NOT NULL,
    delivery_cash_mode text DEFAULT 'none'::text NOT NULL,
    delivery_cash_limit numeric,
    screen_token text,
    CONSTRAINT branches_delivery_cash_limit_check CHECK (((delivery_cash_limit IS NULL) OR (delivery_cash_limit > (0)::numeric))),
    CONSTRAINT branches_delivery_cash_mode_check CHECK ((delivery_cash_mode = ANY (ARRAY['none'::text, 'fee'::text, 'full'::text]))),
    CONSTRAINT branches_lang_check CHECK ((lang = ANY (ARRAY['es'::text, 'en'::text, 'pt'::text, 'it'::text, 'fr'::text, 'de'::text, 'zh'::text, 'ja'::text, 'ru'::text, 'ar'::text, 'ko'::text, 'hi'::text])))
);

-- TABLE: audit_log
CREATE TABLE public.audit_log (
    id bigint NOT NULL,
    org_id uuid,
    branch_id uuid,
    table_name text NOT NULL,
    row_id uuid,
    action text NOT NULL,
    actor_id uuid,
    old_data jsonb,
    new_data jsonb,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- SEQUENCE: audit_log_id_seq
ALTER TABLE public.audit_log ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.audit_log_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);

-- TABLE: companies
CREATE TABLE public.companies (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    legal_name text NOT NULL,
    tax_id text,
    country_code character(2) NOT NULL,
    base_currency character(3) NOT NULL,
    tax_regime text,
    tax_rate numeric(6,4) DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    created_by uuid,
    deleted_at timestamp with time zone,
    business_type text,
    business_sector text DEFAULT 'standard'::text NOT NULL,
    business_categories text[] DEFAULT '{}'::text[] NOT NULL,
    meal_windows jsonb DEFAULT '{}'::jsonb NOT NULL,
    inv_costing text DEFAULT 'avg'::text NOT NULL,
    inv_lots boolean DEFAULT false NOT NULL,
    invoicing_enabled boolean DEFAULT false NOT NULL,
    unclaimed_notice_days smallint,
    unclaimed_limit_days smallint,
    unclaimed_final_days smallint,
    unclaimed_storage_fee numeric(14,2),
    review_url text,
    CONSTRAINT companies_business_sector_check CHECK ((business_sector = ANY (ARRAY['standard'::text, 'essential'::text, 'special'::text]))),
    CONSTRAINT companies_inv_costing_check CHECK ((inv_costing = ANY (ARRAY['avg'::text, 'fifo'::text, 'last'::text]))),
    CONSTRAINT companies_review_url_check CHECK (((review_url IS NULL) OR ((review_url ~ '^https://'::text) AND (length(review_url) <= 300)))),
    CONSTRAINT companies_tax_rate_check CHECK (((tax_rate >= (0)::numeric) AND (tax_rate <= (1)::numeric))),
    CONSTRAINT companies_unclaimed_final_days_check CHECK (((unclaimed_final_days >= 1) AND (unclaimed_final_days <= 60))),
    CONSTRAINT companies_unclaimed_limit_days_check CHECK (((unclaimed_limit_days >= 1) AND (unclaimed_limit_days <= 365))),
    CONSTRAINT companies_unclaimed_notice_days_check CHECK (((unclaimed_notice_days >= 1) AND (unclaimed_notice_days <= 60))),
    CONSTRAINT companies_unclaimed_storage_fee_check CHECK ((unclaimed_storage_fee > (0)::numeric))
);

-- TABLE: memberships
CREATE TABLE public.memberships (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    user_id uuid NOT NULL,
    company_id uuid,
    branch_id uuid,
    role public.app_role NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    created_by uuid,
    deleted_at timestamp with time zone,
    permissions jsonb DEFAULT '{}'::jsonb NOT NULL,
    limits jsonb DEFAULT '{}'::jsonb NOT NULL,
    custom_role_id uuid,
    extra_roles public.app_role[] DEFAULT '{}'::public.app_role[] NOT NULL,
    CONSTRAINT memberships_check CHECK ((((role = 'owner'::public.app_role) AND (company_id IS NULL) AND (branch_id IS NULL)) OR ((role <> 'owner'::public.app_role) AND (company_id IS NOT NULL) AND (branch_id IS NOT NULL))))
);

-- TABLE: niche_modules
CREATE TABLE public.niche_modules (
    category text NOT NULL,
    module text NOT NULL
);

-- TABLE: org_modules
CREATE TABLE public.org_modules (
    org_id uuid NOT NULL,
    module text NOT NULL,
    enabled boolean DEFAULT true NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT org_modules_module_check CHECK ((module = ANY (ARRAY['inventory'::text, 'purchasing'::text, 'finance'::text, 'retail'::text, 'restaurant'::text, 'workshop'::text, 'field_collection'::text, 'distribution'::text, 'transport'::text, 'lodging'::text, 'membership'::text, 'salon'::text, 'hr'::text])))
);

-- TABLE: organizations
CREATE TABLE public.organizations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    name text NOT NULL,
    billing_email text NOT NULL,
    plan_id uuid NOT NULL,
    subscription_status public.subscription_status DEFAULT 'active'::public.subscription_status NOT NULL,
    next_billing_date date,
    grace_ends_at timestamp with time zone,
    payment_method_token text,
    reporting_currency character(3) DEFAULT 'USD'::bpchar NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    deleted_at timestamp with time zone,
    trial_ends_at timestamp with time zone,
    extra_branches integer DEFAULT 0 NOT NULL,
    extra_users integer DEFAULT 0 NOT NULL,
    extra_storage_mb integer DEFAULT 0 NOT NULL,
    ai_monthly_quota integer DEFAULT 0 NOT NULL,
    is_pilot boolean DEFAULT false NOT NULL,
    founder_discount_pct integer DEFAULT 0 NOT NULL,
    founder_until date,
    billing_provider text,
    billing_customer_id text,
    billing_subscription_id text,
    billing_portal_url text,
    billing_cancel_at timestamp with time zone,
    role_permissions jsonb DEFAULT '{}'::jsonb NOT NULL,
    referral_code text,
    referred_by uuid,
    referral_rewarded_at timestamp with time zone,
    referral_credit_pct integer DEFAULT 0 NOT NULL,
    referral_bonus_users integer DEFAULT 0 NOT NULL,
    addon_users integer DEFAULT 0 NOT NULL,
    addon_branches integer DEFAULT 0 NOT NULL,
    addon_storage_units integer DEFAULT 0 NOT NULL,
    loan_policy jsonb DEFAULT '{}'::jsonb NOT NULL,
    role_limits jsonb DEFAULT '{}'::jsonb NOT NULL,
    onboarding jsonb DEFAULT '{}'::jsonb NOT NULL,
    accepted_terms_at timestamp with time zone,
    terms_version text,
    street_collectors integer,
    signup_country text,
    signup_city text,
    logo_path text,
    logo_dark_path text,
    uses_credit boolean,
    services jsonb DEFAULT '{}'::jsonb NOT NULL,
    is_demo boolean DEFAULT false NOT NULL,
    demo_niche text,
    brand_display text DEFAULT 'logo_name'::text NOT NULL,
    CONSTRAINT organizations_addon_branches_check CHECK ((addon_branches >= 0)),
    CONSTRAINT organizations_addon_storage_units_check CHECK ((addon_storage_units >= 0)),
    CONSTRAINT organizations_addon_users_check CHECK ((addon_users >= 0)),
    CONSTRAINT organizations_ai_monthly_quota_check CHECK ((ai_monthly_quota >= 0)),
    CONSTRAINT organizations_brand_display_check CHECK ((brand_display = ANY (ARRAY['logo_name'::text, 'logo'::text, 'name'::text]))),
    CONSTRAINT organizations_extra_branches_check CHECK ((extra_branches >= 0)),
    CONSTRAINT organizations_extra_storage_mb_check CHECK ((extra_storage_mb >= 0)),
    CONSTRAINT organizations_extra_users_check CHECK ((extra_users >= 0)),
    CONSTRAINT organizations_founder_discount_pct_check CHECK (((founder_discount_pct >= 0) AND (founder_discount_pct <= 100))),
    CONSTRAINT organizations_referral_bonus_users_check CHECK (((referral_bonus_users >= 0) AND (referral_bonus_users <= 5))),
    CONSTRAINT organizations_referral_credit_pct_check CHECK (((referral_credit_pct >= 0) AND (referral_credit_pct <= 90))),
    CONSTRAINT organizations_street_collectors_check CHECK (((street_collectors IS NULL) OR (street_collectors >= 1)))
);

-- TABLE: profiles
CREATE TABLE public.profiles (
    id uuid NOT NULL,
    org_id uuid,
    full_name text NOT NULL,
    phone text,
    preferred_lang text DEFAULT 'es'::text NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    email text,
    pay_qr_path text,
    pay_qr_note text
);

-- TABLE: user_devices
CREATE TABLE public.user_devices (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    device_id text NOT NULL,
    label text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    last_seen_at timestamp with time zone DEFAULT now() NOT NULL,
    released_at timestamp with time zone
);

-- ======================================================================
-- Restricciones e índices
-- ======================================================================

-- CONSTRAINT: audit_log audit_log_pkey
ALTER TABLE ONLY public.audit_log
    ADD CONSTRAINT audit_log_pkey PRIMARY KEY (id);

-- CONSTRAINT: branches branches_company_id_code_key
ALTER TABLE ONLY public.branches
    ADD CONSTRAINT branches_company_id_code_key UNIQUE (company_id, code);

-- CONSTRAINT: branches branches_org_id_company_id_id_key
ALTER TABLE ONLY public.branches
    ADD CONSTRAINT branches_org_id_company_id_id_key UNIQUE (org_id, company_id, id);

-- CONSTRAINT: branches branches_pkey
ALTER TABLE ONLY public.branches
    ADD CONSTRAINT branches_pkey PRIMARY KEY (id);

-- CONSTRAINT: branches branches_screen_token_key
ALTER TABLE ONLY public.branches
    ADD CONSTRAINT branches_screen_token_key UNIQUE (screen_token);

-- CONSTRAINT: companies companies_org_id_id_key
ALTER TABLE ONLY public.companies
    ADD CONSTRAINT companies_org_id_id_key UNIQUE (org_id, id);

-- CONSTRAINT: companies companies_pkey
ALTER TABLE ONLY public.companies
    ADD CONSTRAINT companies_pkey PRIMARY KEY (id);

-- CONSTRAINT: memberships memberships_pkey
ALTER TABLE ONLY public.memberships
    ADD CONSTRAINT memberships_pkey PRIMARY KEY (id);

-- CONSTRAINT: memberships memberships_user_id_branch_id_role_key
ALTER TABLE ONLY public.memberships
    ADD CONSTRAINT memberships_user_id_branch_id_role_key UNIQUE NULLS NOT DISTINCT (user_id, branch_id, role);

-- CONSTRAINT: niche_modules niche_modules_pkey
ALTER TABLE ONLY public.niche_modules
    ADD CONSTRAINT niche_modules_pkey PRIMARY KEY (category, module);

-- CONSTRAINT: org_modules org_modules_pkey
ALTER TABLE ONLY public.org_modules
    ADD CONSTRAINT org_modules_pkey PRIMARY KEY (org_id, module);

-- CONSTRAINT: organizations organizations_pkey
ALTER TABLE ONLY public.organizations
    ADD CONSTRAINT organizations_pkey PRIMARY KEY (id);

-- CONSTRAINT: profiles profiles_org_id_id_key
ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_org_id_id_key UNIQUE (org_id, id);

-- CONSTRAINT: profiles profiles_pkey
ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_pkey PRIMARY KEY (id);

-- CONSTRAINT: user_devices user_devices_pkey
ALTER TABLE ONLY public.user_devices
    ADD CONSTRAINT user_devices_pkey PRIMARY KEY (id);

-- CONSTRAINT: user_devices user_devices_user_id_device_id_key
ALTER TABLE ONLY public.user_devices
    ADD CONSTRAINT user_devices_user_id_device_id_key UNIQUE (user_id, device_id);

-- INDEX: audit_log_org
CREATE INDEX audit_log_org ON public.audit_log USING btree (org_id, created_at DESC);

-- INDEX: fk_memberships_org_id_company_id_branch_id
CREATE INDEX fk_memberships_org_id_company_id_branch_id ON public.memberships USING btree (org_id, company_id, branch_id);

-- INDEX: fk_organizations_plan_id
CREATE INDEX fk_organizations_plan_id ON public.organizations USING btree (plan_id);

-- INDEX: fk_organizations_referred_by
CREATE INDEX fk_organizations_referred_by ON public.organizations USING btree (referred_by);

-- INDEX: memberships_branch_idx
CREATE INDEX memberships_branch_idx ON public.memberships USING btree (branch_id) WHERE (branch_id IS NOT NULL);

-- INDEX: memberships_custom_role_idx
CREATE INDEX memberships_custom_role_idx ON public.memberships USING btree (custom_role_id);

-- INDEX: memberships_org_idx
CREATE INDEX memberships_org_idx ON public.memberships USING btree (org_id);

-- INDEX: memberships_org_user_idx
CREATE INDEX memberships_org_user_idx ON public.memberships USING btree (org_id, user_id);

-- INDEX: organizations_billing_sub
CREATE UNIQUE INDEX organizations_billing_sub ON public.organizations USING btree (billing_subscription_id) WHERE (billing_subscription_id IS NOT NULL);

-- INDEX: organizations_demo_niche_uq
CREATE UNIQUE INDEX organizations_demo_niche_uq ON public.organizations USING btree (demo_niche) WHERE is_demo;

-- INDEX: organizations_referral_code
CREATE UNIQUE INDEX organizations_referral_code ON public.organizations USING btree (referral_code) WHERE (referral_code IS NOT NULL);

-- INDEX: user_devices_active_idx
CREATE INDEX user_devices_active_idx ON public.user_devices USING btree (user_id) WHERE (released_at IS NULL);

-- FK CONSTRAINT: branches branches_org_id_company_id_fkey
ALTER TABLE ONLY public.branches
    ADD CONSTRAINT branches_org_id_company_id_fkey FOREIGN KEY (org_id, company_id) REFERENCES public.companies(org_id, id);

-- FK CONSTRAINT: companies companies_org_id_fkey
ALTER TABLE ONLY public.companies
    ADD CONSTRAINT companies_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id);

-- FK CONSTRAINT: memberships memberships_custom_role_id_fkey
ALTER TABLE ONLY public.memberships
    ADD CONSTRAINT memberships_custom_role_id_fkey FOREIGN KEY (custom_role_id) REFERENCES public.custom_roles(id) ON DELETE SET NULL;

-- FK CONSTRAINT: memberships memberships_org_id_company_id_branch_id_fkey
ALTER TABLE ONLY public.memberships
    ADD CONSTRAINT memberships_org_id_company_id_branch_id_fkey FOREIGN KEY (org_id, company_id, branch_id) REFERENCES public.branches(org_id, company_id, id);

-- FK CONSTRAINT: memberships memberships_org_id_user_id_fkey
ALTER TABLE ONLY public.memberships
    ADD CONSTRAINT memberships_org_id_user_id_fkey FOREIGN KEY (org_id, user_id) REFERENCES public.profiles(org_id, id);

-- FK CONSTRAINT: org_modules org_modules_org_id_fkey
ALTER TABLE ONLY public.org_modules
    ADD CONSTRAINT org_modules_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id);

-- FK CONSTRAINT: organizations organizations_plan_id_fkey
ALTER TABLE ONLY public.organizations
    ADD CONSTRAINT organizations_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES public.plans(id);

-- FK CONSTRAINT: organizations organizations_referred_by_fkey
ALTER TABLE ONLY public.organizations
    ADD CONSTRAINT organizations_referred_by_fkey FOREIGN KEY (referred_by) REFERENCES public.organizations(id);

-- FK CONSTRAINT: profiles profiles_id_fkey
ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE;

-- FK CONSTRAINT: profiles profiles_org_id_fkey
ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id);

-- FK CONSTRAINT: user_devices user_devices_user_id_fkey
ALTER TABLE ONLY public.user_devices
    ADD CONSTRAINT user_devices_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

-- ======================================================================
-- Funciones
-- ======================================================================

-- FUNCTION: accept_terms(text)
CREATE FUNCTION public.accept_terms(p_version text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_org uuid;
begin
  select m.org_id into v_org from memberships m where m.user_id = auth.uid() and m.role = 'owner' and m.deleted_at is null limit 1;
  if v_org is null then raise exception 'Solo el administrador acepta los términos'; end if;
  if p_version is null or length(p_version) > 20 then raise exception 'Versión inválida'; end if;
  update organizations set accepted_terms_at = now(), terms_version = p_version, updated_at = now() where id = v_org and accepted_terms_at is null;
end $$;

-- FUNCTION: audit_row()
CREATE FUNCTION public.audit_row() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare
  v_new jsonb := case when tg_op <> 'DELETE' then to_jsonb(new) end;
  v_old jsonb := case when tg_op <> 'INSERT' then to_jsonb(old) end;
  v_row jsonb := coalesce(v_new, v_old);
  v_route uuid; v_collector uuid;
begin
  if current_setting('veltrix.purge', true) = 'on' then return coalesce(new, old); end if;
  insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, old_data, new_data)
  values ((v_row->>'org_id')::uuid,
          (v_row->>'branch_id')::uuid,
          tg_table_name, (v_row->>'id')::uuid, tg_op, auth.uid(), v_old, v_new);

  v_route := (v_row->>'route_id')::uuid;
  if v_route is not null and auth.uid() is not null then
    select collector_id into v_collector from collection_routes where id = v_route;
    if v_collector is not null and v_collector <> auth.uid() then
      insert into notifications (org_id, user_id, kind, data)
      values ((v_row->>'org_id')::uuid, v_collector,
              tg_table_name || '.' || lower(tg_op),
              jsonb_build_object('row_id', v_row->>'id', 'by', auth.uid(), 'old', v_old, 'new', v_new));
    end if;
  end if;
  return coalesce(new, old);
end $$;

-- FUNCTION: bootstrap_company(uuid, text[])
CREATE FUNCTION public.bootstrap_company(p_company uuid, p_modules text[] DEFAULT NULL::text[]) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c companies%rowtype; v_branch uuid; m text;
begin
  select * into c from companies where id = p_company;
  if not found or not is_org_owner(c.org_id) then raise exception 'Sin permiso'; end if;

  for m in select unnest(array['inventory','purchasing','finance','retail','restaurant',
                               'workshop','field_collection','distribution','transport','lodging','membership','salon','hr']) loop
    continue when p_modules is not null and not (m = any(p_modules));
    begin
      insert into org_modules (org_id, module) values (c.org_id, m) on conflict do nothing;
    exception when others then null;
    end;
  end loop;

  select id into v_branch from branches where company_id = c.id and deleted_at is null order by created_at limit 1;
  if v_branch is null then
    insert into branches (org_id, company_id, code, name)
    values (c.org_id, c.id, 'PRI', case when exists (select 1 from org_modules om where om.org_id = c.org_id and om.module = 'field_collection') then 'Sucursal Principal' else 'Casa matriz' end) returning id into v_branch;
  end if;
  if not exists (select 1 from cash_registers where branch_id = v_branch) then
    insert into cash_registers (org_id, company_id, branch_id, name) values (c.org_id, c.id, v_branch, 'Caja 01');
  end if;
  if module_enabled(c.org_id, 'inventory') and not exists (select 1 from warehouses where branch_id = v_branch) then
    insert into warehouses (org_id, company_id, branch_id, name, is_default)
    values (c.org_id, c.id, v_branch, 'Almacén principal', true);
  end if;
  return v_branch;
end $$;

-- FUNCTION: branch_reader(uuid)
CREATE FUNCTION public.branch_reader(p_branch uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select is_branch_manager(p_branch) or has_branch_role(p_branch, '{accountant,director,secretary}');
$$;

-- FUNCTION: can_brand(uuid)
CREATE FUNCTION public.can_brand(p_org uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select is_org_owner(p_org) or exists (
    select 1 from memberships m join organizations o on o.id = m.org_id
     where m.org_id = p_org and m.user_id = auth.uid() and m.role = 'manager' and m.is_active and m.deleted_at is null
       and coalesce((m.permissions->>'org.branding')::boolean, (o.role_permissions->'manager'->>'org.branding')::boolean, true));
$$;

-- FUNCTION: can_write_org_logo(text)
CREATE FUNCTION public.can_write_org_logo(p_name text) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $_$
  select split_part(p_name, '/', 1) ~ '^[0-9a-f-]{36}$' and public.can_brand(split_part(p_name, '/', 1)::uuid);
$_$;

-- FUNCTION: check_device(text)
CREATE FUNCTION public.check_device(p_device text) RETURNS text
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare uid uuid := auth.uid(); cur record;
begin
  if uid is null then return 'revoked'; end if;
  select * into cur from user_devices where user_id = uid and device_id = p_device;
  if not found then return 'new'; end if;
  if cur.released_at is not null then return 'revoked'; end if;
  if cur.last_seen_at < now() - interval '1 minute' then update user_devices set last_seen_at = now() where id = cur.id; end if;
  return 'ok';
end $$;

-- FUNCTION: check_module_allowed()
CREATE FUNCTION public.check_module_allowed() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if new.enabled and not exists (
      select 1 from organizations o join plans p on p.id = o.plan_id
       where o.id = new.org_id
         and (coalesce((p.features->>'all_modules')::boolean, false) or p.features->'modules' ? new.module))
     and not exists (
      select 1 from companies c join niche_modules nm on nm.category = any(c.business_categories)
       where c.org_id = new.org_id and nm.module = new.module and c.deleted_at is null) then
    raise exception 'Tu plan no incluye el módulo %', new.module;
  end if;
  return new;
end $$;

-- FUNCTION: company_allows_withdrawals(uuid)
CREATE FUNCTION public.company_allows_withdrawals(p_company uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select company_modules(p_company) && array['retail','distribution','transport','restaurant','workshop'];
$$;

-- FUNCTION: company_modules(uuid)
CREATE FUNCTION public.company_modules(p_company uuid) RETURNS text[]
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(array(select distinct unnest(category_modules(c)) from companies co, unnest(co.business_categories) as c where co.id = p_company), '{}'::text[]);
$$;

-- FUNCTION: create_branch(uuid, text, text, text)
CREATE FUNCTION public.create_branch(p_company uuid, p_name text, p_timezone text DEFAULT NULL::text, p_address text DEFAULT NULL::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c companies%rowtype; v_branch uuid; v_code text; v_tz text;
begin
  select * into c from companies where id = p_company and deleted_at is null;
  if not found or not is_org_owner(c.org_id) then raise exception 'Sin permiso'; end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'Escribe el nombre de la sucursal'; end if;

  v_tz := coalesce(nullif(trim(p_timezone), ''),
                   (select timezone from branches where company_id = c.id and deleted_at is null order by created_at limit 1),
                   'America/La_Paz');
  if not exists (select 1 from pg_timezone_names where name = v_tz) then raise exception 'Zona horaria inválida'; end if;

  v_code := 'S' || lpad(((select count(*) from branches where company_id = c.id) + 1)::text, 2, '0');
  insert into branches (org_id, company_id, code, name, timezone, address, created_by)
  values (c.org_id, c.id, v_code, trim(p_name), v_tz, nullif(trim(p_address), ''), auth.uid())
  returning id into v_branch;

  insert into cash_registers (org_id, company_id, branch_id, name) values (c.org_id, c.id, v_branch, 'Caja 01');
  if module_enabled(c.org_id, 'inventory') then
    insert into warehouses (org_id, company_id, branch_id, name, is_default)
    values (c.org_id, c.id, v_branch, 'Almacén principal', true);
  end if;
  return v_branch;
end $$;

-- FUNCTION: create_company(text, character, character, text, numeric, text)
CREATE FUNCTION public.create_company(p_legal_name text, p_country character, p_currency character, p_tax_id text DEFAULT NULL::text, p_tax_rate numeric DEFAULT 0, p_timezone text DEFAULT NULL::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_org uuid; v_company uuid;
begin
  select org_id into v_org from profiles where id = auth.uid();
  if v_org is null or not is_org_owner(v_org) then raise exception 'Sin permiso'; end if;
  if coalesce(trim(p_legal_name), '') = '' then raise exception 'Escribe el nombre de la empresa'; end if;
  if p_tax_rate < 0 or p_tax_rate > 1 then raise exception 'Impuesto inválido'; end if;

  insert into companies (org_id, legal_name, tax_id, country_code, base_currency, tax_rate, created_by)
  values (v_org, trim(p_legal_name), nullif(trim(p_tax_id), ''), upper(p_country), upper(p_currency), p_tax_rate, auth.uid())
  returning id into v_company;

  perform create_branch(v_company, case when exists (select 1 from org_modules om where om.org_id = v_org and om.module = 'field_collection') then 'Sucursal Principal' else 'Casa matriz' end, p_timezone, null);
  return v_company;
end $$;

-- FUNCTION: create_organization(text, text, text, text, text, character, character, text)
CREATE FUNCTION public.create_organization(p_org_name text, p_billing_email text, p_plan_code text, p_full_name text, p_legal_name text, p_country character, p_currency character, p_tax_id text DEFAULT NULL::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_org uuid; v_plan uuid;
begin
  if auth.uid() is null then raise exception 'Debe iniciar sesión'; end if;
  if exists (select 1 from profiles where id = auth.uid() and org_id is not null) then
    raise exception 'Este usuario ya pertenece a una organización';
  end if;
  -- El piloto de 14 días corre solo en los planes chicos; los grandes se contratan después
  if p_plan_code not in ('basic','starter','pro') then raise exception 'El piloto solo está disponible en Básico, Startup o Empresa'; end if;
  select id into v_plan from plans where code = p_plan_code and is_active;
  if v_plan is null then raise exception 'Plan inexistente'; end if;

  insert into organizations (name, billing_email, plan_id, trial_ends_at, next_billing_date)
  values (p_org_name, p_billing_email, v_plan, now() + interval '7 days', (current_date + 7))
  returning id into v_org;

  insert into profiles (id, org_id, full_name) values (auth.uid(), v_org, p_full_name)
  on conflict (id) do update set org_id = excluded.org_id, full_name = excluded.full_name;

  insert into memberships (org_id, user_id, role, created_by) values (v_org, auth.uid(), 'owner', auth.uid());
  insert into companies (org_id, legal_name, tax_id, country_code, base_currency, created_by)
  values (v_org, p_legal_name, p_tax_id, p_country, p_currency, auth.uid());
  return v_org;
end $$;

-- FUNCTION: device_limit_for(uuid)
CREATE FUNCTION public.device_limit_for(p_user uuid) RETURNS integer
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case when exists (select 1 from platform_admins a where a.user_id = p_user)
                or exists (select 1 from memberships m where m.user_id = p_user and m.role = 'owner' and m.is_active and m.deleted_at is null)
              then 2 else 1 end
$$;

-- FUNCTION: fill_org_from_item()
CREATE FUNCTION public.fill_org_from_item() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  select org_id into new.org_id from order_items where id = new.order_item_id;
  return new;
end $$;

-- FUNCTION: fill_org_from_purchase()
CREATE FUNCTION public.fill_org_from_purchase() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  select org_id into new.org_id from purchases where id = new.purchase_id;
  if exists (select 1 from purchases where id = new.purchase_id and status <> 'draft') then
    raise exception 'La compra ya fue recibida: no se puede modificar';
  end if;
  return new;
end $$;

-- FUNCTION: fill_scope_from_branch()
CREATE FUNCTION public.fill_scope_from_branch() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b record;
begin
  select org_id, company_id into b from branches where id = new.branch_id;
  if not found then raise exception 'Sucursal inexistente'; end if;
  new := jsonb_populate_record(new, jsonb_build_object('org_id', b.org_id, 'company_id', b.company_id));
  return new;
end $$;

-- FUNCTION: fill_scope_from_order()
CREATE FUNCTION public.fill_scope_from_order() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o record;
begin
  select org_id, company_id, branch_id, currency, customer_id into o from orders where id = new.order_id;
  if not found then raise exception 'Pedido inexistente'; end if;
  new := jsonb_populate_record(new, jsonb_build_object(
           'org_id', o.org_id, 'company_id', o.company_id,
           'branch_id', o.branch_id, 'currency', o.currency, 'customer_id', o.customer_id));
  return new;
end $$;

-- FUNCTION: forbid_change()
CREATE FUNCTION public.forbid_change() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
begin
  if current_setting('veltrix.purge', true) = 'on' then return coalesce(new, old); end if;
  raise exception 'Los registros de % no se pueden % (son históricos)', tg_table_name, lower(tg_op);
end $$;

-- FUNCTION: force_logout_user(uuid)
CREATE FUNCTION public.force_logout_user(p_user uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'auth'
    AS $$
begin
  update public.user_devices set released_at = now() where user_id = p_user and released_at is null;
  delete from auth.refresh_tokens where user_id = p_user::text;
  delete from auth.sessions where user_id = p_user;
end $$;

-- FUNCTION: guard_org_update()
CREATE FUNCTION public.guard_org_update() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if current_setting('veltrix.billing', true) = 'on' then return new; end if;
  if auth.uid() is not null and not is_platform_admin() and
     (new.subscription_status, new.plan_id, new.next_billing_date, new.grace_ends_at,
      new.payment_method_token, new.trial_ends_at,
      new.extra_branches, new.extra_users, new.extra_storage_mb, new.ai_monthly_quota,
      new.is_pilot, new.founder_discount_pct, new.founder_until,
      new.billing_provider, new.billing_customer_id, new.billing_subscription_id, new.billing_portal_url,
      new.billing_cancel_at, new.referral_code, new.referred_by, new.referral_rewarded_at,
      new.referral_credit_pct, new.referral_bonus_users,
      new.addon_users, new.addon_branches, new.addon_storage_units)
     is distinct from
     (old.subscription_status, old.plan_id, old.next_billing_date, old.grace_ends_at,
      old.payment_method_token, old.trial_ends_at,
      old.extra_branches, old.extra_users, old.extra_storage_mb, old.ai_monthly_quota,
      old.is_pilot, old.founder_discount_pct, old.founder_until,
      old.billing_provider, old.billing_customer_id, old.billing_subscription_id, old.billing_portal_url,
      old.billing_cancel_at, old.referral_code, old.referred_by, old.referral_rewarded_at,
      old.referral_credit_pct, old.referral_bonus_users,
      old.addon_users, old.addon_branches, old.addon_storage_units) then
    raise exception 'Los datos de suscripción solo los cambia la pasarela de pago';
  end if;
  return new;
end $$;

-- FUNCTION: guard_profile_org()
CREATE FUNCTION public.guard_profile_org() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
begin
  if current_user in ('authenticated', 'anon')
     and new.org_id is not null
     and (tg_op = 'INSERT' or new.org_id is distinct from old.org_id)
     and not exists (select 1 from memberships m where m.user_id = new.id and m.org_id = new.org_id and m.deleted_at is null)
     and not is_org_owner(new.org_id) then
    raise exception 'Un usuario no puede asignarse a una organización ajena';
  end if;
  return new;
end $$;

-- FUNCTION: guard_profile_update()
CREATE FUNCTION public.guard_profile_update() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if old.org_id is not null and new.org_id is distinct from old.org_id
     and not (old.id = auth.uid() and is_platform_admin()
              and exists (select 1 from organizations o where o.id = old.org_id and o.is_demo)
              and (new.org_id is null or exists (select 1 from organizations o where o.id = new.org_id and o.is_demo))) then
    raise exception 'Un usuario no puede cambiar de organización';
  end if;
  if new.is_active is distinct from old.is_active and auth.uid() is not null
     and not is_org_owner(old.org_id) then
    raise exception 'Solo el Owner puede activar o desactivar usuarios';
  end if;
  return new;
end $$;

-- FUNCTION: has_branch_role(uuid, public.app_role[])
CREATE FUNCTION public.has_branch_role(p_branch uuid, p_roles public.app_role[]) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  with r as (
    select p_roles
      || case when 'cashier'::app_role = any(p_roles) then array['reception']::app_role[] else '{}'::app_role[] end
      || case when 'collector'::app_role = any(p_roles) then array['delivery']::app_role[] else '{}'::app_role[] end
      || case when 'supervisor'::app_role = any(p_roles) then array['manager']::app_role[] else '{}'::app_role[] end as x
  )
  select exists (
    select 1 from r, memberships m
      join profiles p on p.id = m.user_id
      left join custom_roles cr on cr.id = m.custom_role_id and cr.deleted_at is null
    where m.user_id = auth.uid() and m.branch_id = p_branch
      and (m.role = any(r.x) or (cr.id is not null and (cr.base_role = any(r.x) or cr.also_roles && r.x)))
      and m.is_active and m.deleted_at is null and p.is_active);
$$;

-- FUNCTION: has_company_role(uuid, public.app_role[])
CREATE FUNCTION public.has_company_role(p_company uuid, p_roles public.app_role[]) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (select 1 from companies c where c.id = p_company and is_org_owner(c.org_id))
      or exists (select 1 from memberships m join profiles p on p.id = m.user_id
                  where m.user_id = auth.uid() and m.company_id = p_company
                    and m.role = any(p_roles || case when 'supervisor'::app_role = any(p_roles) then array['manager']::app_role[] else '{}'::app_role[] end)
                    and m.is_active and m.deleted_at is null and p.is_active);
$$;

-- FUNCTION: is_branch_manager(uuid)
CREATE FUNCTION public.is_branch_manager(p_branch uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (select 1 from branches b where b.id = p_branch and is_org_owner(b.org_id))
      or has_branch_role(p_branch, '{supervisor}');
$$;

-- FUNCTION: is_branch_member(uuid)
CREATE FUNCTION public.is_branch_member(p_branch uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (select 1 from branches b where b.id = p_branch and is_org_owner(b.org_id))
      or has_branch_role(p_branch, '{supervisor,cashier,vendor,collector,waiter,kitchen,technician,storekeeper,accountant}');
$$;

-- FUNCTION: is_company_member(uuid)
CREATE FUNCTION public.is_company_member(p_company uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (select 1 from companies c where c.id = p_company and is_org_owner(c.org_id))
      or exists (
        select 1 from memberships m join profiles p on p.id = m.user_id
        where m.user_id = auth.uid() and m.company_id = p_company
          and m.is_active and m.deleted_at is null and p.is_active);
$$;

-- FUNCTION: is_org_manager(uuid)
CREATE FUNCTION public.is_org_manager(p_org uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$ select exists (select 1 from memberships m where m.org_id = p_org and m.user_id = auth.uid() and m.role = 'manager' and m.is_active and m.deleted_at is null); $$;

-- FUNCTION: is_org_member(uuid)
CREATE FUNCTION public.is_org_member(p_org uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (
    select 1 from memberships m join profiles p on p.id = m.user_id
    where m.user_id = auth.uid() and m.org_id = p_org
      and m.is_active and m.deleted_at is null and p.is_active);
$$;

-- FUNCTION: is_org_owner(uuid)
CREATE FUNCTION public.is_org_owner(p_org uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (
    select 1 from memberships m join profiles p on p.id = m.user_id
    where m.user_id = auth.uid() and m.org_id = p_org and m.role = 'owner'
      and m.is_active and m.deleted_at is null and p.is_active);
$$;

-- FUNCTION: manager_branches()
CREATE FUNCTION public.manager_branches() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', b.id, 'name', b.name, 'company_id', c.id, 'company', c.legal_name, 'currency', c.base_currency,
           'company_wide', has_company_role(c.id, '{supervisor}'))
         order by c.legal_name, b.code), '[]'::jsonb)
    from branches b join companies c on c.id = b.company_id
   where b.deleted_at is null and b.is_active and c.deleted_at is null and can_stock(b.id);
$$;

-- FUNCTION: module_enabled(uuid, text)
CREATE FUNCTION public.module_enabled(p_org uuid, p_module text) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce((select enabled from org_modules where org_id = p_org and module = p_module), false);
$$;

-- FUNCTION: my_can_brand()
CREATE FUNCTION public.my_can_brand() RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$ select coalesce(can_brand((select org_id from profiles where id = auth.uid())), false); $$;

-- FUNCTION: my_lang()
CREATE FUNCTION public.my_lang() RETURNS text
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(
    (select preferred_lang from profiles where id = auth.uid() and preferred_lang is not null),
    (select b.lang from memberships m join branches b on b.id = m.branch_id
      where m.user_id = auth.uid() and m.is_active and m.deleted_at is null and b.lang is not null
      order by m.created_at limit 1));
$$;

-- FUNCTION: my_limit(text, uuid)
CREATE FUNCTION public.my_limit(p_key text, p_branch uuid) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case
    when is_platform_admin() or is_branch_manager(p_branch)
      or exists (select 1 from branches b where b.id = p_branch and is_org_owner(b.org_id)) then null
    else coalesce(
      (select max((m.limits->>p_key)::numeric) from memberships m
        where m.user_id = auth.uid() and m.branch_id = p_branch and m.is_active and m.deleted_at is null and m.limits ? p_key),
      (select max((o.role_limits->(m.role::text)->>p_key)::numeric) from memberships m join organizations o on o.id = m.org_id
        where m.user_id = auth.uid() and m.branch_id = p_branch and m.is_active and m.deleted_at is null
          and (o.role_limits->(m.role::text)) ? p_key),
      0) end;
$$;

-- FUNCTION: my_modules()
CREATE FUNCTION public.my_modules() RETURNS text[]
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  with me as (select org_id from profiles where id = auth.uid()),
  scope as (
    select
      exists (select 1 from memberships m where m.user_id = auth.uid() and m.is_active and m.deleted_at is null and (m.role = 'owner' or m.branch_id is null)) as all_access,
      coalesce((select array_agg(distinct cm) from memberships m
                  join branches b on b.id = m.branch_id join companies c on c.id = b.company_id
                  cross join lateral unnest(coalesce(c.business_categories::text[], '{}')) cat
                  cross join lateral unnest(category_modules(cat)) cm
                 where m.user_id = auth.uid() and m.is_active and m.deleted_at is null), '{}') as mods
  )
  select coalesce(array_agg(m.module order by m.module), '{}')
    from org_modules m, me, scope
   where m.enabled and m.org_id = me.org_id
     and (scope.all_access or cardinality(scope.mods) = 0 or m.module in ('finance','hr') or m.module = any(scope.mods));
$$;

-- FUNCTION: my_org_branch_count()
CREATE FUNCTION public.my_org_branch_count() RETURNS integer
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select count(*)::int from branches b
   where b.org_id = (select org_id from profiles where id = auth.uid()) and b.deleted_at is null and b.is_active;
$$;

-- FUNCTION: my_org_role_in(uuid, public.app_role[])
CREATE FUNCTION public.my_org_role_in(p_org uuid, p_roles public.app_role[]) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (select 1 from memberships m where m.user_id = auth.uid() and m.org_id = p_org
    and m.is_active and m.deleted_at is null and m.role = any(p_roles));
$$;

-- FUNCTION: my_org_services()
CREATE FUNCTION public.my_org_services() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select jsonb_object_agg(k, coalesce(org_service(p.org_id, k), false))
    from profiles p, unnest(array['tips', 'reservations', 'split', 'qr_menu', 'mods', 'tickets', 'delivery', 'courses', 'card', 'screen_brand', 'room_service']) k
   where p.id = auth.uid()
   group by p.org_id;
$$;

-- FUNCTION: my_settings()
CREATE FUNCTION public.my_settings() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select jsonb_build_object('name', p.full_name, 'phone', p.phone, 'email', p.email, 'pay_qr', p.pay_qr_path, 'pay_qr_note', p.pay_qr_note,
    'org_id', (select m.org_id from memberships m where m.user_id = auth.uid() and m.is_active and m.deleted_at is null and m.branch_id is not null limit 1),
    'branch_id', (select m.branch_id from memberships m where m.user_id = auth.uid() and m.is_active and m.deleted_at is null and m.branch_id is not null limit 1))
  from profiles p where p.id = auth.uid();
$$;

-- FUNCTION: org_account_state(uuid)
CREATE FUNCTION public.org_account_state(p_org uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare
  o organizations%rowtype; pl plans%rowtype;
  v_paid boolean; v_state text; v_until date; v_days int; v_months int; v_debt numeric;
  v_ro timestamptz; v_purge_days int; v_price numeric; v_local numeric; v_cur text; v_change timestamptz; v_login timestamptz; v_active timestamptz;
begin
  if not staff_can('billing_view') then raise exception 'PERM_DENIED'; end if;
  select * into o from organizations where id = p_org;
  if not found then return null; end if;
  select * into pl from plans where id = o.plan_id;
  v_price := org_price_usd(p_org);
  v_local := org_price_local(p_org);
  v_cur := org_billing_currency(p_org);
  v_paid := exists (select 1 from subscription_events e where e.org_id = p_org and e.status = 'paid'
                     and not exists (select 1 from subscription_voids v where v.event_id = e.id));
  -- Días en solo lectura antes del borrado: la misma regla que auto_purge_candidates
  v_purge_days := coalesce(case when module_enabled(p_org, 'field_collection') then (select sp.purge_after_days from street_plan sp where sp.id) end,
                           pl.purge_after_days, (select s.days from purge_auto_settings s));

  if o.is_demo then
    v_state := 'demo';
  elsif o.subscription_status = 'suspended' then
    v_state := case when v_paid then 'overdue' else 'expired_trial' end;
    v_until := o.next_billing_date;
    v_days := current_date - o.next_billing_date;
    v_ro := coalesce(o.grace_ends_at, o.updated_at);
  elsif o.subscription_status = 'past_due_grace' then
    -- Una cuenta que nunca pagó no debe nada: su prueba venció
    v_state := case when v_paid then 'grace' else 'expired_trial' end;
    v_until := o.next_billing_date;
    v_days := current_date - o.next_billing_date;
    v_ro := o.grace_ends_at;
  elsif o.next_billing_date is not null and o.next_billing_date < current_date then
    -- Vencida, todavía sin pasar por el proceso de cada hora
    v_state := case when v_paid then 'overdue' else 'expired_trial' end;
    v_until := o.next_billing_date;
    v_days := current_date - o.next_billing_date;
  elsif o.is_pilot and o.founder_until > current_date then
    -- Piloto: hasta la fecha que fijó el superadmin, con su descuento (100 % = sin cobro)
    v_state := 'pilot';
    v_until := o.founder_until;
    v_days := v_until - current_date;
  elsif not v_paid then
    v_state := 'trial';
    v_until := coalesce(o.next_billing_date, o.trial_ends_at::date);
    v_days := v_until - current_date;
  else
    v_until := o.next_billing_date;
    v_days := v_until - current_date;
    if v_days <= 7 then
      v_state := 'due_soon';
    elsif v_until > (current_date + interval '1 month')::date then
      v_state := 'prepaid';
      v_months := (extract(year from age(v_until, current_date)) * 12 + extract(month from age(v_until, current_date)))::int;
    else
      v_state := 'current';
    end if;
  end if;

  if v_state in ('overdue', 'grace') and v_days is not null then
    v_debt := greatest(1, ceil(v_days / 30.0)) * v_price;
  end if;

  select max(a.created_at) into v_change from audit_log a
   where a.org_id = p_org and a.actor_id is not null
     and not exists (select 1 from platform_admins pa where pa.user_id = a.actor_id);
  select max(u.last_sign_in_at) into v_login from memberships m join auth.users u on u.id = m.user_id
   where m.org_id = p_org and m.deleted_at is null
     and not exists (select 1 from platform_admins pa where pa.user_id = m.user_id);
  v_active := greatest(v_change, v_login);

  return jsonb_build_object(
    'state', v_state,
    'until', v_until,
    'pilot_pct', case when v_state = 'pilot' then o.founder_discount_pct end,
    'next_charge', case when v_state = 'pilot' and o.founder_discount_pct < 100 then o.next_billing_date end,
    'days', v_days,
    'months_ahead', v_months,
    'debt_usd', round(v_debt, 2),
    'price_now', v_price,
    'currency', v_cur,
    'price_local', v_local,
    'debt_local', round(case when v_debt is not null then greatest(1, ceil(v_days / 30.0)) * v_local end, 2),
    'ever_paid', v_paid,
    'read_only_since', v_ro,
    'purge_on', case when v_ro is not null then (v_ro + make_interval(days => v_purge_days))::date end,
    'purge_days', v_purge_days,
    'purge_auto', (select s.enabled from purge_auto_settings s),
    'last_change', v_change,
    'last_login', v_login,
    'last_active', v_active,
    'health', case
      when v_state = 'demo' then 'none'
      when v_state in ('overdue', 'grace', 'expired_trial') then 'red'
      when v_active is null or v_active < now() - interval '7 days' then 'red'
      when v_state = 'pilot' and o.founder_discount_pct < 100 and o.next_billing_date - current_date <= 7 then 'yellow'
      when v_state in ('due_soon', 'trial', 'pilot') and v_days <= 7 then 'yellow'
      else 'green' end
  );
end $$;

-- FUNCTION: org_addons_usd(uuid)
CREATE FUNCTION public.org_addons_usd(p_org uuid) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(sum(case a.code when 'user' then o.addon_users when 'branch' then o.addon_branches
                                  else o.addon_storage_units end
                      * addon_price(o.id, a.code, org_is_latam(o.id))), 0)
    from organizations o cross join addons a where o.id = p_org;
$$;

-- FUNCTION: org_base_price(uuid)
CREATE FUNCTION public.org_base_price(p_org uuid) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  -- Precio de lista en la moneda de la cuenta, sin descuentos ni adicionales
  select case when o.street_collectors is null then plan_price_for(o.plan_id, o.id)
              when org_billing_currency(o.id) = 'BOB' then sp.base_bs + sp.collector_bs * (greatest(o.street_collectors, 1) - 1)
              else sp.base_usd + sp.collector_usd * (greatest(o.street_collectors, 1) - 1) end
    from organizations o cross join street_plan sp
   where o.id = p_org and sp.id;
$$;

-- FUNCTION: org_billing_currency(uuid)
CREATE FUNCTION public.org_billing_currency(p_org uuid) RETURNS text
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case when o.street_collectors is not null
               and (select c.country_code from companies c where c.org_id = o.id and c.deleted_at is null
                     order by c.created_at limit 1) = 'BO'
               and usd_rate('BOB') is not null
              then 'BOB' else 'USD' end
    from organizations o where o.id = p_org;
$$;

-- FUNCTION: org_branding(uuid)
CREATE FUNCTION public.org_branding(p_org uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case when public.is_org_member(p_org) then
    (select jsonb_build_object('name', o.name, 'logo', o.logo_path, 'logo_dark', o.logo_dark_path, 'display', o.brand_display)
       from organizations o where o.id = p_org) end;
$$;

-- FUNCTION: org_discount_factor(uuid)
CREATE FUNCTION public.org_discount_factor(p_org uuid) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  -- Descuento del piloto (mientras dure) y por invitar, como factor sobre el precio de lista
  select case when o.is_pilot and o.founder_until is not null and current_date < o.founder_until
              then (100 - o.founder_discount_pct) / 100.0 else 1 end
         * (100 - o.referral_credit_pct) / 100.0
    from organizations o where o.id = p_org;
$$;

-- FUNCTION: org_has_module(uuid, text)
CREATE FUNCTION public.org_has_module(p_org uuid, p_module text) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (select 1 from org_modules where org_id = p_org and module = p_module and enabled);
$$;

-- FUNCTION: org_is_latam(uuid)
CREATE FUNCTION public.org_is_latam(p_org uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce((
    select c.country_code in ('BO','MX','CO','AR','CL','PE','BR','EC','PY','UY','VE','GT','HN','SV','NI',
                              'CR','PA','DO','PR','CU')
      from companies c where c.org_id = p_org and c.deleted_at is null order by c.created_at limit 1), true);
$$;

-- FUNCTION: org_limits(uuid)
CREATE FUNCTION public.org_limits(p_org uuid) RETURNS TABLE(max_companies integer, max_branches integer, max_users integer, max_storage_mb integer, used_companies integer, used_branches integer, used_users integer)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select p.max_companies,
         p.max_branches + o.extra_branches,
         p.max_users + o.extra_users,
         p.max_storage_mb + o.extra_storage_mb,
         (select count(*)::int from companies c where c.org_id = o.id and c.deleted_at is null),
         (select count(*)::int from branches b where b.org_id = o.id and b.deleted_at is null and b.is_active),
         (select coalesce(sum(case when x.is_owner then 1 else user_slots(o.id, x.user_id) end), 0)::int from (
            select m.user_id, bool_or(m.role = 'owner') is_owner from memberships m
             where m.org_id = o.id and m.is_active and m.deleted_at is null group by m.user_id) x)
    from organizations o join plans p on p.id = o.plan_id
   where o.id = p_org;
$$;

-- FUNCTION: org_price_local(uuid)
CREATE FUNCTION public.org_price_local(p_org uuid) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  -- Mensualidad de hoy en la moneda de la cuenta
  select round(org_base_price(p_org) * org_discount_factor(p_org)
               + org_addons_usd(p_org) * usd_rate(org_billing_currency(p_org)), 2);
$$;

-- FUNCTION: org_price_local_on(uuid, date)
CREATE FUNCTION public.org_price_local_on(p_org uuid, p_day date) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select round(org_base_price(o.id)
               * case when o.is_pilot and o.founder_until is not null and p_day < o.founder_until
                      then (100 - o.founder_discount_pct) / 100.0 else 1 end
               * (100 - o.referral_credit_pct) / 100.0
               + org_addons_usd(o.id) * usd_rate(org_billing_currency(o.id)), 2)
    from organizations o where o.id = p_org;
$$;

-- FUNCTION: org_price_usd(uuid)
CREATE FUNCTION public.org_price_usd(p_org uuid) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  -- Mensualidad de hoy en dólares: la de la moneda de la cuenta al cambio del día
  select round(org_price_local(p_org) / usd_rate(org_billing_currency(p_org)), 2);
$$;

-- FUNCTION: org_reader(uuid)
CREATE FUNCTION public.org_reader(p_org uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select is_org_owner(p_org) or has_support_grant(p_org);
$$;

-- FUNCTION: org_service(uuid, text)
CREATE FUNCTION public.org_service(p_org uuid, p_key text) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce((o.services->>p_key)::boolean,
                  case when p_key = 'delivery' then exists (select 1 from branches b where b.org_id = o.id and b.delivery_enabled)
                       else p_key in ('qr_menu', 'tickets', 'screen_brand') end)
    from organizations o where o.id = p_org;
$$;

-- FUNCTION: org_solo_lectura()
CREATE FUNCTION public.org_solo_lectura() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare
  v_rol text := coalesce(nullif(current_setting('request.jwt.claim.role', true), ''),
                         nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role');
  v_antes uuid;
  v_despues uuid;
begin
  if v_rol is null or v_rol = 'service_role' then
    return null;
  end if;
  if tg_op in ('UPDATE', 'DELETE') then v_antes := old.org_id; end if;
  if tg_op in ('INSERT', 'UPDATE') then v_despues := new.org_id; end if;
  if (v_antes is not null and not org_writable(v_antes)) or (v_despues is not null and not org_writable(v_despues)) then
    if not is_platform_admin() then
      raise exception 'Cuenta suspendida: solo lectura';
    end if;
  end if;
  return null;
end;
$$;

-- FUNCTION: org_storage_mb(uuid)
CREATE FUNCTION public.org_storage_mb(p_org uuid) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'storage'
    AS $$
  select round(coalesce(sum((o.metadata->>'size')::bigint), 0) / 1048576.0, 1)
    from storage.objects o where o.name like p_org::text || '/%';
$$;

-- FUNCTION: org_writable(uuid)
CREATE FUNCTION public.org_writable(p_org uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce((select subscription_status <> 'suspended' from organizations where id = p_org), false);
$$;

-- FUNCTION: owner_of_branch(uuid)
CREATE FUNCTION public.owner_of_branch(p_branch uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (select 1 from branches b where b.id = p_branch and is_org_owner(b.org_id));
$$;

-- FUNCTION: owner_release_devices(uuid, uuid)
CREATE FUNCTION public.owner_release_devices(p_org uuid, p_user uuid) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare n int;
begin
  if not is_org_owner(p_org) then raise exception 'Sin permiso'; end if;
  if not exists (select 1 from memberships m where m.org_id = p_org and m.user_id = p_user and m.deleted_at is null and m.role <> 'owner') then
    raise exception 'Usuario inválido';
  end if;
  update user_devices set released_at = now() where user_id = p_user and released_at is null;
  get diagnostics n = row_count;
  return n;
end $$;

-- FUNCTION: owner_team_devices(uuid)
CREATE FUNCTION public.owner_team_devices(p_org uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_org_owner(p_org) then raise exception 'Sin permiso'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('user_id', d.user_id, 'n', d.n, 'last', d.last))
    from (select u.user_id, count(*) n, max(u.last_seen_at) last
            from user_devices u
           where u.released_at is null
             and u.user_id in (select m.user_id from memberships m where m.org_id = p_org and m.deleted_at is null and m.role <> 'owner')
           group by u.user_id) d), '[]'::jsonb);
end $$;

-- FUNCTION: reader_branches()
CREATE FUNCTION public.reader_branches() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', b.id, 'name', b.name, 'company_id', c.id, 'company', c.legal_name, 'currency', c.base_currency,
           'company_wide', has_company_role(c.id, '{supervisor}')) order by c.legal_name, b.code), '[]'::jsonb)
    from branches b join companies c on c.id = b.company_id
   where b.deleted_at is null and b.is_active and c.deleted_at is null and branch_reader(b.id);
$$;

-- FUNCTION: register_device(text, text)
CREATE FUNCTION public.register_device(p_device text, p_label text DEFAULT NULL::text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare uid uuid := auth.uid(); lim int; n int; cur record;
begin
  if uid is null then raise exception 'Sin sesión'; end if;
  if coalesce(length(trim(p_device)),0) < 8 then raise exception 'Dispositivo inválido'; end if;
  perform pg_advisory_xact_lock(hashtext(uid::text));
  select * into cur from user_devices where user_id = uid and device_id = p_device;
  if found and cur.released_at is null then
    update user_devices set last_seen_at = now() where id = cur.id;
    return jsonb_build_object('ok', true);
  end if;
  lim := device_limit_for(uid);
  select count(*) into n from user_devices where user_id = uid and released_at is null;
  if n >= lim then
    if lim = 1 then raise exception 'DEVICE_LIMIT'; end if;
    update user_devices set released_at = now()
     where id in (select id from user_devices where user_id = uid and released_at is null order by last_seen_at asc limit (n - lim + 1));
  end if;
  if found then
    update user_devices set released_at = null, last_seen_at = now(), label = coalesce(p_label, label) where id = cur.id;
  else
    insert into user_devices (user_id, device_id, label) values (uid, p_device, left(p_label, 80));
  end if;
  return jsonb_build_object('ok', true);
end $$;

-- FUNCTION: release_device(text)
CREATE FUNCTION public.release_device(p_device text) RETURNS void
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  update user_devices set released_at = now() where user_id = auth.uid() and device_id = p_device and released_at is null;
$$;

-- FUNCTION: save_onboarding(jsonb)
CREATE FUNCTION public.save_onboarding(p_data jsonb) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_org uuid; clean jsonb; ok_roles jsonb;
begin
  select m.org_id into v_org from memberships m where m.user_id = auth.uid() and m.role = 'owner' and m.deleted_at is null limit 1;
  if v_org is null then raise exception 'Solo el administrador guarda esto'; end if;
  if jsonb_typeof(p_data) <> 'object' or length(p_data::text) > 4000 then raise exception 'Datos inválidos'; end if;
  clean := jsonb_strip_nulls(p_data);
  if jsonb_typeof(clean->'roles') = 'array' then
    select coalesce(jsonb_agg(r), '[]'::jsonb) into ok_roles
      from jsonb_array_elements_text(clean->'roles') r
      where role_in_org_rubros(v_org, r);
    clean := jsonb_set(clean, '{roles}', ok_roles);
  end if;
  update organizations set onboarding = clean, updated_at = now() where id = v_org;
end $$;

-- FUNCTION: set_branch_lang(uuid, text)
CREATE FUNCTION public.set_branch_lang(p_branch uuid, p_lang text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_org uuid;
begin
  select org_id into v_org from branches where id = p_branch and deleted_at is null;
  if v_org is null or not is_org_owner(v_org) then raise exception 'Sin permiso'; end if;
  if p_lang is not null and p_lang not in ('es','en','pt','it','fr','de','zh','ja','ru','ar','ko','hi') then raise exception 'LANG_INVALID'; end if;
  update branches set lang = p_lang, updated_at = now() where id = p_branch;
end $$;

-- FUNCTION: set_my_lang(text)
CREATE FUNCTION public.set_my_lang(p_lang text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if p_lang not in ('es','en','pt','it','fr','de','zh','ja','ru','ar','ko','hi') then raise exception 'LANG_INVALID'; end if;
  update profiles set preferred_lang = p_lang, updated_at = now() where id = auth.uid();
end $$;

-- FUNCTION: set_my_settings(text, text, text, text)
CREATE FUNCTION public.set_my_settings(p_name text, p_phone text, p_qr_path text, p_qr_note text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare ok boolean;
begin
  if auth.uid() is null then raise exception 'PERM_DENIED'; end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'Indique el nombre'; end if;
  if coalesce(p_qr_path, '') <> '' then
    select exists (select 1 from memberships m where m.user_id = auth.uid() and m.is_active and m.deleted_at is null
                    and split_part(p_qr_path, '/', 1) = m.org_id::text and split_part(p_qr_path, '/', 2) = m.branch_id::text) into ok;
    if not ok then raise exception 'Ruta inválida'; end if;
  end if;
  update profiles set full_name = trim(p_name), phone = nullif(trim(coalesce(p_phone, '')), ''),
         pay_qr_path = nullif(p_qr_path, ''), pay_qr_note = nullif(left(trim(coalesce(p_qr_note, '')), 120), ''), updated_at = now()
   where id = auth.uid();
end $$;

-- FUNCTION: set_org_branding(uuid, text, boolean, boolean, text)
CREATE FUNCTION public.set_org_branding(p_org uuid, p_logo text DEFAULT NULL::text, p_clear boolean DEFAULT false, p_dark boolean DEFAULT false, p_display text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not public.can_brand(p_org) then raise exception 'forbidden'; end if;
  if p_display is not null then
    if p_display not in ('logo_name', 'logo', 'name') then raise exception 'BRAND_DISPLAY_INVALID'; end if;
    update organizations set brand_display = p_display where id = p_org;
  end if;
  if p_dark then
    if p_clear then update organizations set logo_dark_path = null where id = p_org;
    elsif p_logo is not null then update organizations set logo_dark_path = p_logo where id = p_org; end if;
  else
    if p_clear then update organizations set logo_path = null where id = p_org;
    elsif p_logo is not null then update organizations set logo_path = p_logo where id = p_org; end if;
  end if;
end $$;

-- FUNCTION: set_org_service(uuid, text, boolean)
CREATE FUNCTION public.set_org_service(p_org uuid, p_key text, p_on boolean) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare
  v_keys constant text[] := array['tips', 'reservations', 'split', 'qr_menu', 'mods', 'tickets', 'delivery', 'courses', 'card', 'screen_brand', 'room_service'];
  v_on boolean := coalesce(p_on, false);
  v_canal boolean;  -- este cambio toca el canal de entregas
begin
  if not is_org_owner(p_org) then raise exception 'PERM_DENIED'; end if;
  if p_key <> all (v_keys) then raise exception 'PERM_DENIED'; end if;

  update organizations
     set services = services || jsonb_build_object(p_key, v_on)
                             || case when p_key = 'room_service' then jsonb_build_object('delivery', v_on) else '{}'::jsonb end,
         updated_at = now()
   where id = p_org;

  v_canal := p_key in ('delivery', 'room_service');
  -- Una sola sucursal: encender el canal lo enciende en esa sucursal
  if v_canal and v_on and (select count(*) from branches where org_id = p_org and deleted_at is null and is_active) = 1 then
    update branches set delivery_enabled = true where org_id = p_org and deleted_at is null and is_active;
  end if;
  -- Apagarlo lo apaga en todas
  if v_canal and not v_on then
    update branches set delivery_enabled = false where org_id = p_org and delivery_enabled;
  end if;

  return (select jsonb_object_agg(k, org_service(p_org, k)) from unnest(v_keys) k);
end $$;

-- FUNCTION: set_updated_at()
CREATE FUNCTION public.set_updated_at() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
begin new.updated_at := now(); return new; end $$;

-- ======================================================================
-- Triggers
-- ======================================================================

-- TRIGGER: audit_log audit_immutable
CREATE TRIGGER audit_immutable BEFORE DELETE OR UPDATE ON public.audit_log FOR EACH ROW EXECUTE FUNCTION public.forbid_change();

-- TRIGGER: branches branches_audit
CREATE TRIGGER branches_audit AFTER INSERT OR DELETE OR UPDATE ON public.branches FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: branches branches_plan_limit
CREATE TRIGGER branches_plan_limit BEFORE INSERT OR UPDATE ON public.branches FOR EACH ROW EXECUTE FUNCTION public.enforce_plan_limits();

-- TRIGGER: branches branches_updated_at
CREATE TRIGGER branches_updated_at BEFORE UPDATE ON public.branches FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- TRIGGER: companies companies_audit
CREATE TRIGGER companies_audit AFTER INSERT OR DELETE OR UPDATE ON public.companies FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: companies companies_inv_format_trg
CREATE TRIGGER companies_inv_format_trg BEFORE INSERT OR UPDATE OF business_categories ON public.companies FOR EACH ROW EXECUTE FUNCTION public.companies_inv_format();

-- TRIGGER: companies companies_plan_limit
CREATE TRIGGER companies_plan_limit BEFORE INSERT OR UPDATE ON public.companies FOR EACH ROW EXECUTE FUNCTION public.enforce_plan_limits();

-- TRIGGER: companies companies_updated_at
CREATE TRIGGER companies_updated_at BEFORE UPDATE ON public.companies FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- TRIGGER: branches cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.branches FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: companies cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.companies FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: memberships cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.memberships FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: org_modules cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.org_modules FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: organizations ev_company
CREATE TRIGGER ev_company AFTER INSERT ON public.organizations FOR EACH ROW EXECUTE FUNCTION public.ev_company();

-- TRIGGER: memberships memberships_audit
CREATE TRIGGER memberships_audit AFTER INSERT OR DELETE OR UPDATE ON public.memberships FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: memberships memberships_delivery_role
CREATE TRIGGER memberships_delivery_role BEFORE INSERT OR UPDATE OF role ON public.memberships FOR EACH ROW EXECUTE FUNCTION public.guard_delivery_role();

-- TRIGGER: memberships memberships_notice_permissions
CREATE TRIGGER memberships_notice_permissions AFTER UPDATE OF permissions, custom_role_id, role ON public.memberships FOR EACH ROW EXECUTE FUNCTION public.trg_notice_permissions();

-- TRIGGER: memberships memberships_plan_limit
CREATE TRIGGER memberships_plan_limit BEFORE INSERT OR UPDATE ON public.memberships FOR EACH ROW EXECUTE FUNCTION public.enforce_plan_limits();

-- TRIGGER: memberships memberships_updated_at
CREATE TRIGGER memberships_updated_at BEFORE UPDATE ON public.memberships FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- TRIGGER: org_modules org_modules_audit
CREATE TRIGGER org_modules_audit AFTER INSERT OR DELETE OR UPDATE ON public.org_modules FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: org_modules org_modules_plan
CREATE TRIGGER org_modules_plan BEFORE INSERT OR UPDATE ON public.org_modules FOR EACH ROW EXECUTE FUNCTION public.check_module_allowed();

-- TRIGGER: organizations organizations_audit
CREATE TRIGGER organizations_audit AFTER INSERT OR DELETE OR UPDATE ON public.organizations FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: organizations organizations_clear_referred
CREATE TRIGGER organizations_clear_referred BEFORE DELETE ON public.organizations FOR EACH ROW EXECUTE FUNCTION public.clear_referred_by();

-- TRIGGER: organizations organizations_guard
CREATE TRIGGER organizations_guard BEFORE UPDATE ON public.organizations FOR EACH ROW EXECUTE FUNCTION public.guard_org_update();

-- TRIGGER: organizations organizations_updated_at
CREATE TRIGGER organizations_updated_at BEFORE UPDATE ON public.organizations FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- TRIGGER: profiles profiles_audit
CREATE TRIGGER profiles_audit AFTER INSERT OR DELETE OR UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: profiles profiles_guard
CREATE TRIGGER profiles_guard BEFORE UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION public.guard_profile_update();

-- TRIGGER: profiles profiles_org_guard
CREATE TRIGGER profiles_org_guard BEFORE INSERT OR UPDATE OF org_id ON public.profiles FOR EACH ROW EXECUTE FUNCTION public.guard_profile_org();

-- TRIGGER: profiles profiles_updated_at
CREATE TRIGGER profiles_updated_at BEFORE UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- TRIGGER: branches street_first_route_branch
CREATE TRIGGER street_first_route_branch AFTER INSERT ON public.branches FOR EACH ROW EXECUTE FUNCTION public.street_first_route_trg();

-- TRIGGER: memberships street_first_route_membership
CREATE TRIGGER street_first_route_membership AFTER INSERT ON public.memberships FOR EACH ROW EXECUTE FUNCTION public.street_first_route_trg();

-- TRIGGER: memberships street_reconcile
CREATE TRIGGER street_reconcile AFTER DELETE OR UPDATE ON public.memberships FOR EACH ROW EXECUTE FUNCTION public.trg_street_reconcile();

-- TRIGGER: memberships street_route_for_collector
CREATE TRIGGER street_route_for_collector AFTER INSERT OR UPDATE OF role, is_active, deleted_at ON public.memberships FOR EACH ROW EXECUTE FUNCTION public.street_route_for_collector();

-- TRIGGER: memberships trg_enforce_plan_roles
CREATE TRIGGER trg_enforce_plan_roles BEFORE INSERT OR UPDATE OF role, custom_role_id, is_active ON public.memberships FOR EACH ROW EXECUTE FUNCTION public.enforce_plan_roles();

-- TRIGGER: memberships trg_enforce_street_limits
CREATE TRIGGER trg_enforce_street_limits BEFORE INSERT OR UPDATE ON public.memberships FOR EACH ROW EXECUTE FUNCTION public.enforce_street_limits();

-- TRIGGER: memberships trg_enforce_worker_slots
CREATE TRIGGER trg_enforce_worker_slots BEFORE INSERT OR UPDATE OF role, custom_role_id, is_active, deleted_at ON public.memberships FOR EACH ROW EXECUTE FUNCTION public.enforce_worker_slots();

-- TRIGGER: companies trg_mark_street_org
CREATE TRIGGER trg_mark_street_org AFTER INSERT OR UPDATE OF business_categories ON public.companies FOR EACH ROW EXECUTE FUNCTION public.mark_street_org();

-- ======================================================================
-- Seguridad por fila (RLS)
-- ======================================================================

-- ROW SECURITY: audit_log
ALTER TABLE public.audit_log ENABLE ROW LEVEL SECURITY;

-- POLICY: audit_log audit_read
CREATE POLICY audit_read ON public.audit_log FOR SELECT TO authenticated USING ((((org_id IS NOT NULL) AND public.org_reader(org_id)) OR ((branch_id IS NOT NULL) AND public.has_branch_role(branch_id, '{supervisor}'::public.app_role[]))));

-- ROW SECURITY: branches
ALTER TABLE public.branches ENABLE ROW LEVEL SECURITY;

-- POLICY: branches branches_insert
CREATE POLICY branches_insert ON public.branches FOR INSERT TO authenticated WITH CHECK (public.is_org_owner(org_id));

-- POLICY: branches branches_read
CREATE POLICY branches_read ON public.branches FOR SELECT TO authenticated USING ((public.is_org_member(org_id) OR public.has_support_grant(org_id)));

-- POLICY: branches branches_update
CREATE POLICY branches_update ON public.branches FOR UPDATE TO authenticated USING (public.is_org_owner(org_id)) WITH CHECK (public.is_org_owner(org_id));

-- ROW SECURITY: companies
ALTER TABLE public.companies ENABLE ROW LEVEL SECURITY;

-- POLICY: companies companies_insert
CREATE POLICY companies_insert ON public.companies FOR INSERT TO authenticated WITH CHECK (public.is_org_owner(org_id));

-- POLICY: companies companies_read
CREATE POLICY companies_read ON public.companies FOR SELECT TO authenticated USING ((public.is_org_member(org_id) OR public.has_support_grant(org_id)));

-- POLICY: companies companies_update
CREATE POLICY companies_update ON public.companies FOR UPDATE TO authenticated USING (public.is_org_owner(org_id)) WITH CHECK (public.is_org_owner(org_id));

-- ROW SECURITY: memberships
ALTER TABLE public.memberships ENABLE ROW LEVEL SECURITY;

-- POLICY: memberships memberships_insert
CREATE POLICY memberships_insert ON public.memberships FOR INSERT TO authenticated WITH CHECK (public.is_org_owner(org_id));

-- POLICY: memberships memberships_read
CREATE POLICY memberships_read ON public.memberships FOR SELECT TO authenticated USING (((user_id = ( SELECT auth.uid() AS uid)) OR public.org_reader(org_id) OR ((branch_id IS NOT NULL) AND public.is_branch_manager(branch_id))));

-- POLICY: memberships memberships_update
CREATE POLICY memberships_update ON public.memberships FOR UPDATE TO authenticated USING (public.is_org_owner(org_id)) WITH CHECK (public.is_org_owner(org_id));

-- POLICY: org_modules modules_read
CREATE POLICY modules_read ON public.org_modules FOR SELECT TO authenticated USING ((public.is_org_member(org_id) OR public.has_support_grant(org_id) OR public.is_platform_admin()));

-- POLICY: org_modules modules_update
CREATE POLICY modules_update ON public.org_modules FOR UPDATE TO authenticated USING (public.is_org_owner(org_id)) WITH CHECK (public.is_org_owner(org_id));

-- POLICY: org_modules modules_write
CREATE POLICY modules_write ON public.org_modules FOR INSERT TO authenticated WITH CHECK (public.is_org_owner(org_id));

-- ROW SECURITY: niche_modules
ALTER TABLE public.niche_modules ENABLE ROW LEVEL SECURITY;

-- POLICY: niche_modules niche_modules_read
CREATE POLICY niche_modules_read ON public.niche_modules FOR SELECT TO authenticated USING (true);

-- ROW SECURITY: org_modules
ALTER TABLE public.org_modules ENABLE ROW LEVEL SECURITY;

-- POLICY: organizations org_read
CREATE POLICY org_read ON public.organizations FOR SELECT TO authenticated USING ((public.is_org_member(id) OR public.is_platform_admin()));

-- POLICY: organizations org_update
CREATE POLICY org_update ON public.organizations FOR UPDATE TO authenticated USING ((public.is_org_owner(id) OR public.is_platform_admin())) WITH CHECK ((public.is_org_owner(id) OR public.is_platform_admin()));

-- ROW SECURITY: organizations
ALTER TABLE public.organizations ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: profiles
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

-- POLICY: profiles profiles_insert
CREATE POLICY profiles_insert ON public.profiles FOR INSERT TO authenticated WITH CHECK (((id = ( SELECT auth.uid() AS uid)) OR public.is_org_owner(org_id)));

-- POLICY: profiles profiles_read
CREATE POLICY profiles_read ON public.profiles FOR SELECT TO authenticated USING (((id = ( SELECT auth.uid() AS uid)) OR ((org_id IS NOT NULL) AND (public.is_org_member(org_id) OR public.has_support_grant(org_id)))));

-- POLICY: profiles profiles_update
CREATE POLICY profiles_update ON public.profiles FOR UPDATE TO authenticated USING (((id = ( SELECT auth.uid() AS uid)) OR public.is_org_owner(org_id))) WITH CHECK (((id = ( SELECT auth.uid() AS uid)) OR public.is_org_owner(org_id)));

-- ROW SECURITY: user_devices
ALTER TABLE public.user_devices ENABLE ROW LEVEL SECURITY;

-- ======================================================================
-- Permisos (GRANT/REVOKE)
-- ======================================================================

-- ACL: TABLE branches
GRANT ALL ON TABLE public.branches TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.branches TO authenticated;

-- ACL: FUNCTION accept_terms(p_version text)
REVOKE ALL ON FUNCTION public.accept_terms(p_version text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.accept_terms(p_version text) TO authenticated;
GRANT ALL ON FUNCTION public.accept_terms(p_version text) TO service_role;

-- ACL: FUNCTION audit_row()
REVOKE ALL ON FUNCTION public.audit_row() FROM PUBLIC;
GRANT ALL ON FUNCTION public.audit_row() TO service_role;

-- ACL: FUNCTION bootstrap_company(p_company uuid, p_modules text[])
REVOKE ALL ON FUNCTION public.bootstrap_company(p_company uuid, p_modules text[]) FROM PUBLIC;
GRANT ALL ON FUNCTION public.bootstrap_company(p_company uuid, p_modules text[]) TO authenticated;
GRANT ALL ON FUNCTION public.bootstrap_company(p_company uuid, p_modules text[]) TO service_role;

-- ACL: FUNCTION branch_reader(p_branch uuid)
REVOKE ALL ON FUNCTION public.branch_reader(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.branch_reader(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.branch_reader(p_branch uuid) TO service_role;

-- ACL: FUNCTION can_brand(p_org uuid)
REVOKE ALL ON FUNCTION public.can_brand(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_brand(p_org uuid) TO service_role;

-- ACL: FUNCTION can_write_org_logo(p_name text)
REVOKE ALL ON FUNCTION public.can_write_org_logo(p_name text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_write_org_logo(p_name text) TO authenticated;
GRANT ALL ON FUNCTION public.can_write_org_logo(p_name text) TO service_role;

-- ACL: FUNCTION check_device(p_device text)
REVOKE ALL ON FUNCTION public.check_device(p_device text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.check_device(p_device text) TO authenticated;
GRANT ALL ON FUNCTION public.check_device(p_device text) TO service_role;

-- ACL: FUNCTION check_module_allowed()
REVOKE ALL ON FUNCTION public.check_module_allowed() FROM PUBLIC;
GRANT ALL ON FUNCTION public.check_module_allowed() TO service_role;

-- ACL: FUNCTION company_allows_withdrawals(p_company uuid)
REVOKE ALL ON FUNCTION public.company_allows_withdrawals(p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.company_allows_withdrawals(p_company uuid) TO service_role;

-- ACL: FUNCTION company_modules(p_company uuid)
REVOKE ALL ON FUNCTION public.company_modules(p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.company_modules(p_company uuid) TO service_role;

-- ACL: FUNCTION create_branch(p_company uuid, p_name text, p_timezone text, p_address text)
REVOKE ALL ON FUNCTION public.create_branch(p_company uuid, p_name text, p_timezone text, p_address text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.create_branch(p_company uuid, p_name text, p_timezone text, p_address text) TO authenticated;
GRANT ALL ON FUNCTION public.create_branch(p_company uuid, p_name text, p_timezone text, p_address text) TO service_role;

-- ACL: FUNCTION create_company(p_legal_name text, p_country character, p_currency character, p_tax_id text, p_tax_rate numeric, p_timezone text)
REVOKE ALL ON FUNCTION public.create_company(p_legal_name text, p_country character, p_currency character, p_tax_id text, p_tax_rate numeric, p_timezone text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.create_company(p_legal_name text, p_country character, p_currency character, p_tax_id text, p_tax_rate numeric, p_timezone text) TO authenticated;
GRANT ALL ON FUNCTION public.create_company(p_legal_name text, p_country character, p_currency character, p_tax_id text, p_tax_rate numeric, p_timezone text) TO service_role;

-- ACL: FUNCTION create_organization(p_org_name text, p_billing_email text, p_plan_code text, p_full_name text, p_legal_name text, p_country character, p_currency character, p_tax_id text)
REVOKE ALL ON FUNCTION public.create_organization(p_org_name text, p_billing_email text, p_plan_code text, p_full_name text, p_legal_name text, p_country character, p_currency character, p_tax_id text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.create_organization(p_org_name text, p_billing_email text, p_plan_code text, p_full_name text, p_legal_name text, p_country character, p_currency character, p_tax_id text) TO authenticated;
GRANT ALL ON FUNCTION public.create_organization(p_org_name text, p_billing_email text, p_plan_code text, p_full_name text, p_legal_name text, p_country character, p_currency character, p_tax_id text) TO service_role;

-- ACL: FUNCTION device_limit_for(p_user uuid)
REVOKE ALL ON FUNCTION public.device_limit_for(p_user uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.device_limit_for(p_user uuid) TO service_role;

-- ACL: FUNCTION fill_org_from_item()
REVOKE ALL ON FUNCTION public.fill_org_from_item() FROM PUBLIC;
GRANT ALL ON FUNCTION public.fill_org_from_item() TO service_role;

-- ACL: FUNCTION fill_org_from_purchase()
REVOKE ALL ON FUNCTION public.fill_org_from_purchase() FROM PUBLIC;
GRANT ALL ON FUNCTION public.fill_org_from_purchase() TO service_role;

-- ACL: FUNCTION fill_scope_from_branch()
REVOKE ALL ON FUNCTION public.fill_scope_from_branch() FROM PUBLIC;
GRANT ALL ON FUNCTION public.fill_scope_from_branch() TO service_role;

-- ACL: FUNCTION fill_scope_from_order()
REVOKE ALL ON FUNCTION public.fill_scope_from_order() FROM PUBLIC;
GRANT ALL ON FUNCTION public.fill_scope_from_order() TO service_role;

-- ACL: FUNCTION forbid_change()
REVOKE ALL ON FUNCTION public.forbid_change() FROM PUBLIC;
GRANT ALL ON FUNCTION public.forbid_change() TO service_role;

-- ACL: FUNCTION force_logout_user(p_user uuid)
REVOKE ALL ON FUNCTION public.force_logout_user(p_user uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.force_logout_user(p_user uuid) TO service_role;

-- ACL: FUNCTION guard_org_update()
REVOKE ALL ON FUNCTION public.guard_org_update() FROM PUBLIC;
GRANT ALL ON FUNCTION public.guard_org_update() TO service_role;

-- ACL: FUNCTION guard_profile_org()
REVOKE ALL ON FUNCTION public.guard_profile_org() FROM PUBLIC;
GRANT ALL ON FUNCTION public.guard_profile_org() TO authenticated;
GRANT ALL ON FUNCTION public.guard_profile_org() TO service_role;

-- ACL: FUNCTION guard_profile_update()
REVOKE ALL ON FUNCTION public.guard_profile_update() FROM PUBLIC;
GRANT ALL ON FUNCTION public.guard_profile_update() TO service_role;

-- ACL: FUNCTION has_branch_role(p_branch uuid, p_roles public.app_role[])
REVOKE ALL ON FUNCTION public.has_branch_role(p_branch uuid, p_roles public.app_role[]) FROM PUBLIC;
GRANT ALL ON FUNCTION public.has_branch_role(p_branch uuid, p_roles public.app_role[]) TO authenticated;
GRANT ALL ON FUNCTION public.has_branch_role(p_branch uuid, p_roles public.app_role[]) TO service_role;

-- ACL: FUNCTION has_company_role(p_company uuid, p_roles public.app_role[])
REVOKE ALL ON FUNCTION public.has_company_role(p_company uuid, p_roles public.app_role[]) FROM PUBLIC;
GRANT ALL ON FUNCTION public.has_company_role(p_company uuid, p_roles public.app_role[]) TO authenticated;
GRANT ALL ON FUNCTION public.has_company_role(p_company uuid, p_roles public.app_role[]) TO service_role;

-- ACL: FUNCTION is_branch_manager(p_branch uuid)
REVOKE ALL ON FUNCTION public.is_branch_manager(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.is_branch_manager(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.is_branch_manager(p_branch uuid) TO service_role;

-- ACL: FUNCTION is_branch_member(p_branch uuid)
REVOKE ALL ON FUNCTION public.is_branch_member(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.is_branch_member(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.is_branch_member(p_branch uuid) TO service_role;

-- ACL: FUNCTION is_company_member(p_company uuid)
REVOKE ALL ON FUNCTION public.is_company_member(p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.is_company_member(p_company uuid) TO authenticated;
GRANT ALL ON FUNCTION public.is_company_member(p_company uuid) TO service_role;

-- ACL: FUNCTION is_org_manager(p_org uuid)
REVOKE ALL ON FUNCTION public.is_org_manager(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.is_org_manager(p_org uuid) TO service_role;

-- ACL: FUNCTION is_org_member(p_org uuid)
REVOKE ALL ON FUNCTION public.is_org_member(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.is_org_member(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.is_org_member(p_org uuid) TO service_role;

-- ACL: FUNCTION is_org_owner(p_org uuid)
REVOKE ALL ON FUNCTION public.is_org_owner(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.is_org_owner(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.is_org_owner(p_org uuid) TO service_role;

-- ACL: FUNCTION manager_branches()
REVOKE ALL ON FUNCTION public.manager_branches() FROM PUBLIC;
GRANT ALL ON FUNCTION public.manager_branches() TO authenticated;
GRANT ALL ON FUNCTION public.manager_branches() TO service_role;

-- ACL: FUNCTION module_enabled(p_org uuid, p_module text)
REVOKE ALL ON FUNCTION public.module_enabled(p_org uuid, p_module text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.module_enabled(p_org uuid, p_module text) TO authenticated;
GRANT ALL ON FUNCTION public.module_enabled(p_org uuid, p_module text) TO service_role;

-- ACL: FUNCTION my_can_brand()
REVOKE ALL ON FUNCTION public.my_can_brand() FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_can_brand() TO authenticated;
GRANT ALL ON FUNCTION public.my_can_brand() TO service_role;

-- ACL: FUNCTION my_lang()
REVOKE ALL ON FUNCTION public.my_lang() FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_lang() TO authenticated;
GRANT ALL ON FUNCTION public.my_lang() TO service_role;

-- ACL: FUNCTION my_limit(p_key text, p_branch uuid)
REVOKE ALL ON FUNCTION public.my_limit(p_key text, p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_limit(p_key text, p_branch uuid) TO service_role;

-- ACL: FUNCTION my_modules()
REVOKE ALL ON FUNCTION public.my_modules() FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_modules() TO authenticated;
GRANT ALL ON FUNCTION public.my_modules() TO service_role;

-- ACL: FUNCTION my_org_branch_count()
REVOKE ALL ON FUNCTION public.my_org_branch_count() FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_org_branch_count() TO authenticated;
GRANT ALL ON FUNCTION public.my_org_branch_count() TO service_role;

-- ACL: FUNCTION my_org_role_in(p_org uuid, p_roles public.app_role[])
REVOKE ALL ON FUNCTION public.my_org_role_in(p_org uuid, p_roles public.app_role[]) FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_org_role_in(p_org uuid, p_roles public.app_role[]) TO service_role;

-- ACL: FUNCTION my_org_services()
REVOKE ALL ON FUNCTION public.my_org_services() FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_org_services() TO authenticated;
GRANT ALL ON FUNCTION public.my_org_services() TO service_role;

-- ACL: FUNCTION my_settings()
REVOKE ALL ON FUNCTION public.my_settings() FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_settings() TO authenticated;
GRANT ALL ON FUNCTION public.my_settings() TO service_role;

-- ACL: FUNCTION org_account_state(p_org uuid)
REVOKE ALL ON FUNCTION public.org_account_state(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.org_account_state(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.org_account_state(p_org uuid) TO service_role;

-- ACL: FUNCTION org_addons_usd(p_org uuid)
REVOKE ALL ON FUNCTION public.org_addons_usd(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.org_addons_usd(p_org uuid) TO service_role;

-- ACL: FUNCTION org_base_price(p_org uuid)
REVOKE ALL ON FUNCTION public.org_base_price(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.org_base_price(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.org_base_price(p_org uuid) TO service_role;

-- ACL: FUNCTION org_billing_currency(p_org uuid)
REVOKE ALL ON FUNCTION public.org_billing_currency(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.org_billing_currency(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.org_billing_currency(p_org uuid) TO service_role;

-- ACL: FUNCTION org_branding(p_org uuid)
REVOKE ALL ON FUNCTION public.org_branding(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.org_branding(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.org_branding(p_org uuid) TO service_role;

-- ACL: FUNCTION org_discount_factor(p_org uuid)
REVOKE ALL ON FUNCTION public.org_discount_factor(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.org_discount_factor(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.org_discount_factor(p_org uuid) TO service_role;

-- ACL: FUNCTION org_has_module(p_org uuid, p_module text)
REVOKE ALL ON FUNCTION public.org_has_module(p_org uuid, p_module text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.org_has_module(p_org uuid, p_module text) TO service_role;

-- ACL: FUNCTION org_is_latam(p_org uuid)
REVOKE ALL ON FUNCTION public.org_is_latam(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.org_is_latam(p_org uuid) TO service_role;

-- ACL: FUNCTION org_limits(p_org uuid)
REVOKE ALL ON FUNCTION public.org_limits(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.org_limits(p_org uuid) TO service_role;

-- ACL: FUNCTION org_price_local(p_org uuid)
REVOKE ALL ON FUNCTION public.org_price_local(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.org_price_local(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.org_price_local(p_org uuid) TO service_role;

-- ACL: FUNCTION org_price_local_on(p_org uuid, p_day date)
REVOKE ALL ON FUNCTION public.org_price_local_on(p_org uuid, p_day date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.org_price_local_on(p_org uuid, p_day date) TO service_role;

-- ACL: FUNCTION org_price_usd(p_org uuid)
REVOKE ALL ON FUNCTION public.org_price_usd(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.org_price_usd(p_org uuid) TO service_role;
GRANT ALL ON FUNCTION public.org_price_usd(p_org uuid) TO authenticated;

-- ACL: FUNCTION org_reader(p_org uuid)
REVOKE ALL ON FUNCTION public.org_reader(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.org_reader(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.org_reader(p_org uuid) TO service_role;

-- ACL: FUNCTION org_service(p_org uuid, p_key text)
REVOKE ALL ON FUNCTION public.org_service(p_org uuid, p_key text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.org_service(p_org uuid, p_key text) TO service_role;

-- ACL: FUNCTION org_solo_lectura()
REVOKE ALL ON FUNCTION public.org_solo_lectura() FROM PUBLIC;
GRANT ALL ON FUNCTION public.org_solo_lectura() TO service_role;

-- ACL: FUNCTION org_storage_mb(p_org uuid)
REVOKE ALL ON FUNCTION public.org_storage_mb(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.org_storage_mb(p_org uuid) TO service_role;

-- ACL: FUNCTION org_writable(p_org uuid)
REVOKE ALL ON FUNCTION public.org_writable(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.org_writable(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.org_writable(p_org uuid) TO service_role;

-- ACL: FUNCTION owner_of_branch(p_branch uuid)
REVOKE ALL ON FUNCTION public.owner_of_branch(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.owner_of_branch(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.owner_of_branch(p_branch uuid) TO service_role;

-- ACL: FUNCTION owner_release_devices(p_org uuid, p_user uuid)
REVOKE ALL ON FUNCTION public.owner_release_devices(p_org uuid, p_user uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.owner_release_devices(p_org uuid, p_user uuid) TO authenticated;
GRANT ALL ON FUNCTION public.owner_release_devices(p_org uuid, p_user uuid) TO service_role;

-- ACL: FUNCTION owner_team_devices(p_org uuid)
REVOKE ALL ON FUNCTION public.owner_team_devices(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.owner_team_devices(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.owner_team_devices(p_org uuid) TO service_role;

-- ACL: FUNCTION reader_branches()
REVOKE ALL ON FUNCTION public.reader_branches() FROM PUBLIC;
GRANT ALL ON FUNCTION public.reader_branches() TO authenticated;
GRANT ALL ON FUNCTION public.reader_branches() TO service_role;

-- ACL: FUNCTION register_device(p_device text, p_label text)
REVOKE ALL ON FUNCTION public.register_device(p_device text, p_label text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.register_device(p_device text, p_label text) TO authenticated;
GRANT ALL ON FUNCTION public.register_device(p_device text, p_label text) TO service_role;

-- ACL: FUNCTION release_device(p_device text)
REVOKE ALL ON FUNCTION public.release_device(p_device text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.release_device(p_device text) TO authenticated;
GRANT ALL ON FUNCTION public.release_device(p_device text) TO service_role;

-- ACL: FUNCTION save_onboarding(p_data jsonb)
REVOKE ALL ON FUNCTION public.save_onboarding(p_data jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.save_onboarding(p_data jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.save_onboarding(p_data jsonb) TO service_role;

-- ACL: FUNCTION set_branch_lang(p_branch uuid, p_lang text)
REVOKE ALL ON FUNCTION public.set_branch_lang(p_branch uuid, p_lang text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_branch_lang(p_branch uuid, p_lang text) TO authenticated;
GRANT ALL ON FUNCTION public.set_branch_lang(p_branch uuid, p_lang text) TO service_role;

-- ACL: FUNCTION set_my_lang(p_lang text)
REVOKE ALL ON FUNCTION public.set_my_lang(p_lang text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_my_lang(p_lang text) TO authenticated;
GRANT ALL ON FUNCTION public.set_my_lang(p_lang text) TO service_role;

-- ACL: FUNCTION set_my_settings(p_name text, p_phone text, p_qr_path text, p_qr_note text)
REVOKE ALL ON FUNCTION public.set_my_settings(p_name text, p_phone text, p_qr_path text, p_qr_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_my_settings(p_name text, p_phone text, p_qr_path text, p_qr_note text) TO authenticated;
GRANT ALL ON FUNCTION public.set_my_settings(p_name text, p_phone text, p_qr_path text, p_qr_note text) TO service_role;

-- ACL: FUNCTION set_org_branding(p_org uuid, p_logo text, p_clear boolean, p_dark boolean, p_display text)
REVOKE ALL ON FUNCTION public.set_org_branding(p_org uuid, p_logo text, p_clear boolean, p_dark boolean, p_display text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_org_branding(p_org uuid, p_logo text, p_clear boolean, p_dark boolean, p_display text) TO authenticated;
GRANT ALL ON FUNCTION public.set_org_branding(p_org uuid, p_logo text, p_clear boolean, p_dark boolean, p_display text) TO service_role;

-- ACL: FUNCTION set_org_service(p_org uuid, p_key text, p_on boolean)
REVOKE ALL ON FUNCTION public.set_org_service(p_org uuid, p_key text, p_on boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_org_service(p_org uuid, p_key text, p_on boolean) TO authenticated;
GRANT ALL ON FUNCTION public.set_org_service(p_org uuid, p_key text, p_on boolean) TO service_role;

-- ACL: FUNCTION set_updated_at()
REVOKE ALL ON FUNCTION public.set_updated_at() FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_updated_at() TO service_role;

-- ACL: TABLE audit_log
GRANT ALL ON TABLE public.audit_log TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.audit_log TO authenticated;

-- ACL: SEQUENCE audit_log_id_seq
GRANT ALL ON SEQUENCE public.audit_log_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.audit_log_id_seq TO service_role;

-- ACL: TABLE companies
GRANT ALL ON TABLE public.companies TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.companies TO authenticated;

-- ACL: TABLE memberships
GRANT ALL ON TABLE public.memberships TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.memberships TO authenticated;

-- ACL: TABLE niche_modules
GRANT ALL ON TABLE public.niche_modules TO authenticated;
GRANT ALL ON TABLE public.niche_modules TO service_role;

-- ACL: TABLE org_modules
GRANT ALL ON TABLE public.org_modules TO authenticated;
GRANT ALL ON TABLE public.org_modules TO service_role;

-- ACL: TABLE organizations
GRANT ALL ON TABLE public.organizations TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.organizations TO authenticated;

-- ACL: TABLE profiles
GRANT ALL ON TABLE public.profiles TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.profiles TO authenticated;

-- ACL: TABLE user_devices
GRANT ALL ON TABLE public.user_devices TO authenticated;
GRANT ALL ON TABLE public.user_devices TO service_role;

-- ======================================================================
-- Comentarios
-- ======================================================================

-- COMMENT: COLUMN companies.invoicing_enabled
COMMENT ON COLUMN public.companies.invoicing_enabled IS 'La empresa emite facturas. Apagado: sus ventas solo llevan recibo.';

-- COMMENT: COLUMN organizations.signup_country
COMMENT ON COLUMN public.organizations.signup_country IS 'País (código ISO) detectado por la conexión al registrarse; solo para soporte y administración de la plataforma.';

-- COMMENT: COLUMN organizations.signup_city
COMMENT ON COLUMN public.organizations.signup_city IS 'Ciudad aproximada detectada por la conexión al registrarse; solo para soporte y administración de la plataforma.';

-- COMMENT: COLUMN organizations.uses_credit
COMMENT ON COLUMN public.organizations.uses_credit IS 'Ventas a crédito encendidas (null = según la respuesta del registro)';
