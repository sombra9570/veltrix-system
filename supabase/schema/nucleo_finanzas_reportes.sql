-- Núcleo: gastos, cuentas, reportes, aprobaciones y asistencia
-- Generado desde la base de datos real por scripts/schema/dividir.py. No editar a mano:
-- los cambios se hacen con una migración nueva en supabase/migrations/.

-- ======================================================================
-- Tipos
-- ======================================================================

-- TYPE: approval_status
CREATE TYPE public.approval_status AS ENUM (
    'auto_approved',
    'pending_supervisor',
    'approved',
    'rejected'
);

-- TYPE: asset_kind
CREATE TYPE public.asset_kind AS ENUM (
    'vehicle',
    'motorcycle',
    'equipment',
    'device',
    'other',
    'pickup',
    'suv',
    'truck',
    'dump_truck',
    'bus',
    'minibus'
);

-- TYPE: financial_account_type
CREATE TYPE public.financial_account_type AS ENUM (
    'cash',
    'bank',
    'wallet'
);

-- ======================================================================
-- Tablas
-- ======================================================================

-- TABLE: assets
CREATE TABLE public.assets (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    customer_id uuid NOT NULL,
    kind public.asset_kind NOT NULL,
    brand text,
    model text,
    identifier text,
    year integer,
    color text,
    notes text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    deleted_at timestamp with time zone
);

-- TABLE: approval_requests
CREATE TABLE public.approval_requests (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    kind text NOT NULL,
    ref_id uuid NOT NULL,
    amount numeric,
    reason text NOT NULL,
    status text DEFAULT 'pending'::text NOT NULL,
    requested_by uuid DEFAULT auth.uid() NOT NULL,
    requested_at timestamp with time zone DEFAULT now() NOT NULL,
    decided_by uuid,
    decided_at timestamp with time zone,
    decision_note text,
    CONSTRAINT approval_requests_kind_check CHECK ((kind = ANY (ARRAY['cancel_sale'::text, 'refund_sale'::text]))),
    CONSTRAINT approval_requests_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text])))
);

-- TABLE: attendance
CREATE TABLE public.attendance (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    user_id uuid NOT NULL,
    check_in timestamp with time zone DEFAULT now() NOT NULL,
    check_out timestamp with time zone,
    gps_lat numeric(9,6),
    gps_lng numeric(9,6),
    CONSTRAINT attendance_check CHECK (((check_out IS NULL) OR (check_out > check_in)))
);

-- TABLE: exchange_rates
CREATE TABLE public.exchange_rates (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    rate_date date NOT NULL,
    from_currency character(3) NOT NULL,
    to_currency character(3) NOT NULL,
    rate numeric(18,8) NOT NULL,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT exchange_rates_rate_check CHECK ((rate > (0)::numeric))
);

-- TABLE: expense_categories
CREATE TABLE public.expense_categories (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    name text NOT NULL
);

-- TABLE: expenses
CREATE TABLE public.expenses (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    category_id uuid NOT NULL,
    account_id uuid NOT NULL,
    amount numeric(14,2) NOT NULL,
    currency character(3) NOT NULL,
    description text NOT NULL,
    expense_date date DEFAULT CURRENT_DATE NOT NULL,
    created_by uuid NOT NULL,
    approved_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT expenses_amount_check CHECK ((amount > (0)::numeric))
);

-- TABLE: financial_accounts
CREATE TABLE public.financial_accounts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid,
    name text NOT NULL,
    type public.financial_account_type NOT NULL,
    currency character(3) NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: fx_rates
CREATE TABLE public.fx_rates (
    day date NOT NULL,
    currency character(3) NOT NULL,
    rate numeric(24,8) NOT NULL,
    source text NOT NULL,
    CONSTRAINT fx_rates_rate_check CHECK ((rate > (0)::numeric))
);

-- TABLE: reports
CREATE TABLE public.reports (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    kind text DEFAULT 'free'::text NOT NULL,
    title text NOT NULL,
    body text DEFAULT ''::text NOT NULL,
    data jsonb DEFAULT '{}'::jsonb NOT NULL,
    period_from date,
    period_to date,
    target text DEFAULT 'admin'::text NOT NULL,
    status text DEFAULT 'draft'::text NOT NULL,
    created_by uuid DEFAULT auth.uid() NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    submitted_at timestamp with time zone,
    reviewed_by uuid,
    reviewed_at timestamp with time zone,
    review_note text,
    CONSTRAINT reports_body_check CHECK ((length(body) <= 20000)),
    CONSTRAINT reports_kind_check CHECK ((kind = ANY (ARRAY['approvals'::text, 'period'::text, 'minutes'::text, 'free'::text]))),
    CONSTRAINT reports_status_check CHECK ((status = ANY (ARRAY['draft'::text, 'submitted'::text, 'approved'::text, 'observed'::text]))),
    CONSTRAINT reports_target_check CHECK ((target = ANY (ARRAY['admin'::text, 'board'::text]))),
    CONSTRAINT reports_title_check CHECK (((length(btrim(title)) >= 1) AND (length(btrim(title)) <= 160)))
);

-- VIEW: v_profit_and_loss
CREATE VIEW public.v_profit_and_loss WITH (security_invoker='true') AS
 WITH rev AS (
         SELECT orders.org_id,
            orders.branch_id,
            (date_trunc('month'::text, orders.confirmed_at))::date AS month,
            sum(orders.subtotal) AS revenue
           FROM public.orders
          WHERE ((orders.status = 'confirmed'::public.order_status) AND (orders.approval_status <> 'rejected'::public.approval_status))
          GROUP BY orders.org_id, orders.branch_id, ((date_trunc('month'::text, orders.confirmed_at))::date)
        ), cogs AS (
         SELECT stock_movements.org_id,
            stock_movements.branch_id,
            (date_trunc('month'::text, stock_movements.created_at))::date AS month,
            sum(((- stock_movements.qty) * stock_movements.unit_cost)) AS cogs
           FROM public.stock_movements
          WHERE (stock_movements.movement_type = ANY (ARRAY['sale'::public.stock_movement_type, 'sale_return'::public.stock_movement_type, 'recipe_consumption'::public.stock_movement_type, 'work_order'::public.stock_movement_type]))
          GROUP BY stock_movements.org_id, stock_movements.branch_id, ((date_trunc('month'::text, stock_movements.created_at))::date)
        ), exp AS (
         SELECT expenses.org_id,
            expenses.branch_id,
            (date_trunc('month'::text, (expenses.expense_date)::timestamp with time zone))::date AS month,
            sum(expenses.amount) AS expenses
           FROM public.expenses
          GROUP BY expenses.org_id, expenses.branch_id, ((date_trunc('month'::text, (expenses.expense_date)::timestamp with time zone))::date)
        UNION ALL
         SELECT cash_movements.org_id,
            cash_movements.branch_id,
            (date_trunc('month'::text, cash_movements.created_at))::date AS date_trunc,
            sum(cash_movements.amount) AS sum
           FROM public.cash_movements
          WHERE (cash_movements.type = 'expense'::public.cash_movement_type)
          GROUP BY cash_movements.org_id, cash_movements.branch_id, ((date_trunc('month'::text, cash_movements.created_at))::date)
        ), keys AS (
         SELECT rev.org_id,
            rev.branch_id,
            rev.month
           FROM rev
        UNION
         SELECT cogs.org_id,
            cogs.branch_id,
            cogs.month
           FROM cogs
        UNION
         SELECT exp.org_id,
            exp.branch_id,
            exp.month
           FROM exp
        )
 SELECT k.org_id,
    k.branch_id,
    k.month,
    COALESCE(r.revenue, (0)::numeric) AS revenue,
    round(COALESCE(c.cogs, (0)::numeric), 2) AS cost_of_sales,
    round((COALESCE(r.revenue, (0)::numeric) - COALESCE(c.cogs, (0)::numeric)), 2) AS gross_profit,
    COALESCE(( SELECT sum(e.expenses) AS sum
           FROM exp e
          WHERE ((e.org_id = k.org_id) AND (e.branch_id = k.branch_id) AND (e.month = k.month))), (0)::numeric) AS expenses,
    round(((COALESCE(r.revenue, (0)::numeric) - COALESCE(c.cogs, (0)::numeric)) - COALESCE(( SELECT sum(e.expenses) AS sum
           FROM exp e
          WHERE ((e.org_id = k.org_id) AND (e.branch_id = k.branch_id) AND (e.month = k.month))), (0)::numeric)), 2) AS net_profit
   FROM ((keys k
     LEFT JOIN rev r ON (((r.org_id = k.org_id) AND (r.branch_id = k.branch_id) AND (r.month = k.month))))
     LEFT JOIN cogs c ON (((c.org_id = k.org_id) AND (c.branch_id = k.branch_id) AND (c.month = k.month))));

-- ======================================================================
-- Restricciones e índices
-- ======================================================================

-- CONSTRAINT: approval_requests approval_requests_pkey
ALTER TABLE ONLY public.approval_requests
    ADD CONSTRAINT approval_requests_pkey PRIMARY KEY (id);

-- CONSTRAINT: assets assets_pkey
ALTER TABLE ONLY public.assets
    ADD CONSTRAINT assets_pkey PRIMARY KEY (id);

-- CONSTRAINT: attendance attendance_pkey
ALTER TABLE ONLY public.attendance
    ADD CONSTRAINT attendance_pkey PRIMARY KEY (id);

-- CONSTRAINT: exchange_rates exchange_rates_org_id_rate_date_from_currency_to_currency_key
ALTER TABLE ONLY public.exchange_rates
    ADD CONSTRAINT exchange_rates_org_id_rate_date_from_currency_to_currency_key UNIQUE (org_id, rate_date, from_currency, to_currency);

-- CONSTRAINT: exchange_rates exchange_rates_pkey
ALTER TABLE ONLY public.exchange_rates
    ADD CONSTRAINT exchange_rates_pkey PRIMARY KEY (id);

-- CONSTRAINT: expense_categories expense_categories_org_id_name_key
ALTER TABLE ONLY public.expense_categories
    ADD CONSTRAINT expense_categories_org_id_name_key UNIQUE (org_id, name);

-- CONSTRAINT: expense_categories expense_categories_pkey
ALTER TABLE ONLY public.expense_categories
    ADD CONSTRAINT expense_categories_pkey PRIMARY KEY (id);

-- CONSTRAINT: expenses expenses_pkey
ALTER TABLE ONLY public.expenses
    ADD CONSTRAINT expenses_pkey PRIMARY KEY (id);

-- CONSTRAINT: financial_accounts financial_accounts_pkey
ALTER TABLE ONLY public.financial_accounts
    ADD CONSTRAINT financial_accounts_pkey PRIMARY KEY (id);

-- CONSTRAINT: fx_rates fx_rates_pkey
ALTER TABLE ONLY public.fx_rates
    ADD CONSTRAINT fx_rates_pkey PRIMARY KEY (day, currency);

-- CONSTRAINT: reports reports_pkey
ALTER TABLE ONLY public.reports
    ADD CONSTRAINT reports_pkey PRIMARY KEY (id);

-- INDEX: approval_requests_pending_idx
CREATE INDEX approval_requests_pending_idx ON public.approval_requests USING btree (branch_id) WHERE (status = 'pending'::text);

-- INDEX: assets_identifier_idx
CREATE INDEX assets_identifier_idx ON public.assets USING btree (company_id, upper(identifier)) WHERE ((deleted_at IS NULL) AND (identifier IS NOT NULL));

-- INDEX: fk_assets_org_id_branch_id_customer_id
CREATE INDEX fk_assets_org_id_branch_id_customer_id ON public.assets USING btree (org_id, branch_id, customer_id);

-- INDEX: fk_assets_org_id_company_id_branch_id
CREATE INDEX fk_assets_org_id_company_id_branch_id ON public.assets USING btree (org_id, company_id, branch_id);

-- INDEX: fk_attendance_org_id_company_id_branch_id
CREATE INDEX fk_attendance_org_id_company_id_branch_id ON public.attendance USING btree (org_id, company_id, branch_id);

-- INDEX: fk_expenses_account_id
CREATE INDEX fk_expenses_account_id ON public.expenses USING btree (account_id);

-- INDEX: fk_expenses_approved_by
CREATE INDEX fk_expenses_approved_by ON public.expenses USING btree (approved_by);

-- INDEX: fk_expenses_category_id
CREATE INDEX fk_expenses_category_id ON public.expenses USING btree (category_id);

-- INDEX: fk_expenses_created_by
CREATE INDEX fk_expenses_created_by ON public.expenses USING btree (created_by);

-- INDEX: fk_expenses_org_id_company_id_branch_id
CREATE INDEX fk_expenses_org_id_company_id_branch_id ON public.expenses USING btree (org_id, company_id, branch_id);

-- INDEX: fk_financial_accounts_org_id_company_id
CREATE INDEX fk_financial_accounts_org_id_company_id ON public.financial_accounts USING btree (org_id, company_id);

-- INDEX: fk_financial_accounts_org_id_company_id_branch_id
CREATE INDEX fk_financial_accounts_org_id_company_id_branch_id ON public.financial_accounts USING btree (org_id, company_id, branch_id);

-- INDEX: one_open_attendance
CREATE UNIQUE INDEX one_open_attendance ON public.attendance USING btree (user_id) WHERE (check_out IS NULL);

-- INDEX: reports_org_idx
CREATE INDEX reports_org_idx ON public.reports USING btree (org_id, created_at DESC);

-- FK CONSTRAINT: approval_requests approval_requests_branch_id_fkey
ALTER TABLE ONLY public.approval_requests
    ADD CONSTRAINT approval_requests_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: assets assets_org_id_company_id_branch_id_fkey
ALTER TABLE ONLY public.assets
    ADD CONSTRAINT assets_org_id_company_id_branch_id_fkey FOREIGN KEY (org_id, company_id, branch_id) REFERENCES public.branches(org_id, company_id, id);

-- FK CONSTRAINT: assets assets_org_id_company_id_customer_id_fkey
ALTER TABLE ONLY public.assets
    ADD CONSTRAINT assets_org_id_company_id_customer_id_fkey FOREIGN KEY (org_id, company_id, customer_id) REFERENCES public.customers(org_id, company_id, id);

-- FK CONSTRAINT: attendance attendance_org_id_company_id_branch_id_fkey
ALTER TABLE ONLY public.attendance
    ADD CONSTRAINT attendance_org_id_company_id_branch_id_fkey FOREIGN KEY (org_id, company_id, branch_id) REFERENCES public.branches(org_id, company_id, id);

-- FK CONSTRAINT: attendance attendance_user_id_fkey
ALTER TABLE ONLY public.attendance
    ADD CONSTRAINT attendance_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id);

-- FK CONSTRAINT: exchange_rates exchange_rates_org_id_fkey
ALTER TABLE ONLY public.exchange_rates
    ADD CONSTRAINT exchange_rates_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id);

-- FK CONSTRAINT: expense_categories expense_categories_org_id_fkey
ALTER TABLE ONLY public.expense_categories
    ADD CONSTRAINT expense_categories_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id);

-- FK CONSTRAINT: expenses expenses_account_id_fkey
ALTER TABLE ONLY public.expenses
    ADD CONSTRAINT expenses_account_id_fkey FOREIGN KEY (account_id) REFERENCES public.financial_accounts(id);

-- FK CONSTRAINT: expenses expenses_approved_by_fkey
ALTER TABLE ONLY public.expenses
    ADD CONSTRAINT expenses_approved_by_fkey FOREIGN KEY (approved_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: expenses expenses_category_id_fkey
ALTER TABLE ONLY public.expenses
    ADD CONSTRAINT expenses_category_id_fkey FOREIGN KEY (category_id) REFERENCES public.expense_categories(id);

-- FK CONSTRAINT: expenses expenses_created_by_fkey
ALTER TABLE ONLY public.expenses
    ADD CONSTRAINT expenses_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: expenses expenses_org_id_company_id_branch_id_fkey
ALTER TABLE ONLY public.expenses
    ADD CONSTRAINT expenses_org_id_company_id_branch_id_fkey FOREIGN KEY (org_id, company_id, branch_id) REFERENCES public.branches(org_id, company_id, id);

-- FK CONSTRAINT: financial_accounts financial_accounts_org_id_company_id_branch_id_fkey
ALTER TABLE ONLY public.financial_accounts
    ADD CONSTRAINT financial_accounts_org_id_company_id_branch_id_fkey FOREIGN KEY (org_id, company_id, branch_id) REFERENCES public.branches(org_id, company_id, id);

-- FK CONSTRAINT: financial_accounts financial_accounts_org_id_company_id_fkey
ALTER TABLE ONLY public.financial_accounts
    ADD CONSTRAINT financial_accounts_org_id_company_id_fkey FOREIGN KEY (org_id, company_id) REFERENCES public.companies(org_id, id);

-- FK CONSTRAINT: reports reports_org_id_fkey
ALTER TABLE ONLY public.reports
    ADD CONSTRAINT reports_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- ======================================================================
-- Funciones
-- ======================================================================

-- FUNCTION: approvals_list()
CREATE FUNCTION public.approvals_list() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'kind', a.kind, 'ref', a.ref_id, 'amount', a.amount, 'reason', a.reason,
           'at', a.requested_at, 'by', p.full_name, 'branch', b.name, 'currency', o.currency, 'notes', o.notes) order by a.requested_at), '[]'::jsonb)
    from approval_requests a join branches b on b.id = a.branch_id
    left join profiles p on p.id = a.requested_by left join orders o on o.id = a.ref_id
   where a.status = 'pending' and is_branch_manager(a.branch_id);
$$;

-- FUNCTION: approvals_summary(uuid, date, date)
CREATE FUNCTION public.approvals_summary(p_org uuid, p_from date, p_to date) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not (is_org_owner(p_org) or my_org_role_in(p_org, '{secretary,director}')) then raise exception 'PERM_DENIED'; end if;
  return jsonb_build_object(
    'by_status', coalesce((select jsonb_agg(jsonb_build_object('status', s, 'n', n, 'amount', a)) from (
        select status s, count(*) n, coalesce(sum(amount),0) a from approval_requests
         where org_id = p_org and requested_at::date between p_from and p_to group by status) x), '[]'::jsonb),
    'by_kind', coalesce((select jsonb_agg(jsonb_build_object('kind', k, 'n', n, 'amount', a)) from (
        select kind k, count(*) n, coalesce(sum(amount),0) a from approval_requests
         where org_id = p_org and requested_at::date between p_from and p_to group by kind) y), '[]'::jsonb),
    'items', coalesce((select jsonb_agg(jsonb_build_object('kind', a.kind, 'amount', a.amount, 'reason', a.reason, 'status', a.status,
                'at', a.requested_at, 'by', pr.full_name, 'branch', b.name, 'note', a.decision_note) order by a.requested_at desc)
        from (select * from approval_requests where org_id = p_org and requested_at::date between p_from and p_to order by requested_at desc limit 200) a
        join branches b on b.id = a.branch_id left join profiles pr on pr.id = a.requested_by), '[]'::jsonb));
end $$;

-- FUNCTION: branch_today(uuid)
CREATE FUNCTION public.branch_today(p_branch uuid) RETURNS date
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select (now() at time zone (select timezone from branches where id = p_branch))::date;
$$;

-- FUNCTION: business_growth(uuid, text, integer)
CREATE FUNCTION public.business_growth(p_org uuid, p_gran text DEFAULT 'day'::text, p_n integer DEFAULT 14) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare
  g text := case when p_gran in ('day','week','month') then p_gran else 'day' end;
  n int := least(greatest(coalesce(p_n, 14), 2), 60);
  tz text; today date; step interval; first_d date; res jsonb;
begin
  if not (is_org_owner(p_org)) then return '[]'::jsonb; end if;
  select coalesce(min(b.timezone), 'UTC') into tz from branches b where b.org_id = p_org and b.deleted_at is null;
  today := (now() at time zone tz)::date;
  step := case g when 'day' then interval '1 day' when 'week' then interval '1 week' else interval '1 month' end;
  first_d := (date_trunc(g, today::timestamp) - (n - 1) * step)::date;
  with ev as (
    select 'sales' k, o.currency cur, (coalesce(o.confirmed_at, o.created_at) at time zone coalesce(b.timezone, tz))::date d, o.total_amount v
      from orders o left join branches b on b.id = o.branch_id
     where o.org_id = p_org and o.status = 'confirmed' and o.deleted_at is null and o.order_type <> 'loan'
    union all
    select 'orders', o.currency, (coalesce(o.confirmed_at, o.created_at) at time zone coalesce(b.timezone, tz))::date, 1
      from orders o left join branches b on b.id = o.branch_id
     where o.org_id = p_org and o.status = 'confirmed' and o.deleted_at is null and o.order_type <> 'loan'
    union all
    select 'collected', p.currency, (p.collected_at at time zone coalesce(b.timezone, tz))::date, p.amount
      from payments p left join branches b on b.id = p.branch_id where p.org_id = p_org
    union all
    select 'expenses', m.currency, (m.created_at at time zone coalesce(b.timezone, tz))::date, m.amount
      from cash_movements m left join branches b on b.id = m.branch_id where m.org_id = p_org and m.type = 'expense'
    union all
    select 'lent', m.currency, (m.created_at at time zone coalesce(b.timezone, tz))::date,
           case m.type when 'loan_disbursement' then m.amount else -m.amount end
      from cash_movements m left join branches b on b.id = m.branch_id where m.org_id = p_org and m.type in ('loan_disbursement','loan_return')
  ), cur as (select distinct cur from ev where cur is not null and d >= first_d),
  bk as (select (first_d + (i * step))::date as s from generate_series(0, n - 1) i),
  agg as (
    select cur, (date_trunc(g, d::timestamp))::date s, k, sum(v) v from ev where d >= first_d and cur is not null group by 1, 2, 3
  )
  select coalesce(jsonb_agg(jsonb_build_object('currency', c.cur, 'rows', (
    select jsonb_agg(jsonb_build_object('d', bk.s,
      'sales', coalesce((select v from agg a where a.cur = c.cur and a.s = bk.s and a.k = 'sales'), 0),
      'orders', coalesce((select v from agg a where a.cur = c.cur and a.s = bk.s and a.k = 'orders'), 0),
      'collected', coalesce((select v from agg a where a.cur = c.cur and a.s = bk.s and a.k = 'collected'), 0),
      'expenses', coalesce((select v from agg a where a.cur = c.cur and a.s = bk.s and a.k = 'expenses'), 0),
      'lent', coalesce((select v from agg a where a.cur = c.cur and a.s = bk.s and a.k = 'lent'), 0)) order by bk.s) from bk)
  ) order by c.cur), '[]'::jsonb) into res from cur c;
  return res;
end $$;

-- FUNCTION: decide_approval(uuid, boolean, text)
CREATE FUNCTION public.decide_approval(p_id uuid, p_approve boolean, p_note text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare a approval_requests%rowtype;
begin
  select * into a from approval_requests where id = p_id for update;
  if not found or not is_branch_manager(a.branch_id) then raise exception 'Sin permiso'; end if;
  if a.status <> 'pending' then raise exception 'Ya fue resuelta'; end if;
  if p_approve then
    if a.kind = 'refund_sale' then perform refund_sale(a.ref_id, a.reason);
    elsif a.kind = 'cancel_sale' then perform cancel_sale(a.ref_id, a.reason); end if;
  end if;
  update approval_requests set status = case when p_approve then 'approved' else 'rejected' end,
         decided_by = auth.uid(), decided_at = now(), decision_note = nullif(left(trim(coalesce(p_note, '')), 300), '')
   where id = p_id;
end $$;

-- FUNCTION: fin_accounts(uuid)
CREATE FUNCTION public.fin_accounts(p_company uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_org uuid;
begin
  select org_id into v_org from companies where id = p_company;
  if v_org is null or not (org_reader(v_org) or has_company_role(p_company, '{supervisor,accountant}')) then
    raise exception 'Sin permiso';
  end if;
  return (select coalesce(jsonb_agg(jsonb_build_object(
            'id', a.id, 'name', a.name, 'type', a.type, 'currency', a.currency, 'active', a.is_active,
            'paid', coalesce((select sum(sp.amount) from supplier_payments sp where sp.account_id = a.id), 0))
          order by a.is_active desc, a.name), '[]'::jsonb)
    from financial_accounts a where a.company_id = p_company);
end $$;

-- FUNCTION: fin_save_account(uuid, uuid, text, public.financial_account_type, boolean)
CREATE FUNCTION public.fin_save_account(p_id uuid, p_company uuid, p_name text, p_type public.financial_account_type, p_active boolean DEFAULT true) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c companies%rowtype; v_id uuid;
begin
  select * into c from companies where id = p_company and deleted_at is null;
  if not found or not is_org_owner(c.org_id) then raise exception 'Sin permiso'; end if;
  if p_name is null or length(trim(p_name)) = 0 then raise exception 'Falta el nombre'; end if;
  if p_id is null then
    insert into financial_accounts (org_id, company_id, name, type, currency, is_active)
    values (c.org_id, c.id, left(trim(p_name), 80), p_type, c.base_currency, true) returning id into v_id;
  else
    update financial_accounts set name = left(trim(p_name), 80), type = p_type, is_active = coalesce(p_active, true)
     where id = p_id and company_id = c.id returning id into v_id;
    if v_id is null then raise exception 'Cuenta inexistente'; end if;
  end if;
  return v_id;
end $$;

-- FUNCTION: fx_board(text[])
CREATE FUNCTION public.fx_board(p_currencies text[]) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'currency', c,
           'rate', (select rate from fx_rates where currency = c order by day desc limit 1),
           'day', (select day from fx_rates where currency = c order by day desc limit 1),
           'source', (select source from fx_rates where currency = c order by day desc limit 1),
           'prev', (select rate from fx_rates where currency = c order by day desc offset 1 limit 1),
           'series', (select coalesce(jsonb_agg(rate order by day), '[]'::jsonb)
                        from (select day, rate from fx_rates where currency = c order by day desc limit 14) s)
         ) order by ord), '[]'::jsonb)
    from unnest(p_currencies) with ordinality as u(c, ord);
$$;

-- FUNCTION: fx_sync()
CREATE FUNCTION public.fx_sync() RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'extensions'
    AS $$
declare r record; j jsonb; v_day date := (now() at time zone 'utc')::date; n int := 0; t text; v numeric;
begin
  begin
    select status, content into r from extensions.http_get('https://open.er-api.com/v6/latest/USD');
    if r.status = 200 then
      j := r.content::jsonb;
      if j->>'result' = 'success' then
        insert into fx_rates (day, currency, rate, source)
        select v_day, upper(k), x::numeric, 'open.er-api.com' from jsonb_each_text(j->'rates') as e(k, x)
         where length(k) = 3 and x::numeric > 0
        on conflict (day, currency) do update set rate = excluded.rate, source = excluded.source
          where fx_rates.source <> 'BCB';
        get diagnostics n = row_count;
      end if;
    end if;
  exception when others then null;
  end;
  begin
    select status, content into r from extensions.http_get('https://www.bcb.gob.bo/librerias/indicadores/otras/anteriores.php');
    if r.status = 200 then
      t := regexp_replace(regexp_replace(r.content, '<[^>]+>', ' ', 'g'), '(&nbsp;|\s)+', ' ', 'g');
      t := substr(t, position('Tipo de Cambio Oficial' in t), 300);
      v := replace(substring(t from 'USD ([0-9]+[.,][0-9]+)'), ',', '.')::numeric;
      if v between 1 and 1000 then
        insert into fx_rates (day, currency, rate, source) values (v_day, 'BOB', v, 'BCB')
        on conflict (day, currency) do update set rate = excluded.rate, source = excluded.source;
        n := n + 1;
      end if;
    end if;
  exception when others then null;
  end;
  delete from fx_rates where day < v_day - 120;
  return n;
end $$;

-- FUNCTION: money_txt(numeric)
CREATE FUNCTION public.money_txt(p numeric) RETURNS text
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$ select trim(trailing '.' from trim(trailing '0' from round(p, 2)::text)) $$;

-- FUNCTION: owner_overview(uuid)
CREATE FUNCTION public.owner_overview(p_org uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v jsonb; l record; sc int; uc int; us int;
begin
  if not (is_org_owner(p_org)) then raise exception 'Sin permiso'; end if;
  select * into l from org_limits(p_org);
  select street_collectors into sc from organizations where id = p_org;
  if sc is not null then
    uc := street_routes_used(p_org);
    select count(*) into us from memberships where org_id = p_org and role = 'supervisor' and is_active and deleted_at is null;
  end if;

  select jsonb_build_object(
    'org', (select jsonb_build_object(
               'name', o.name, 'plan_code', p.code, 'plan_name', p.name, 'price_usd', p.price_usd,
               'status', o.subscription_status, 'trial_ends_at', o.trial_ends_at,
               'next_billing_date', o.next_billing_date, 'grace_ends_at', o.grace_ends_at,
               'is_pilot', o.is_pilot, 'founder_discount_pct', o.founder_discount_pct,
               'founder_until', o.founder_until, 'price_now', org_price_usd(o.id),
               'price_local', org_price_local(o.id), 'currency', org_billing_currency(o.id),
               -- Precio original, el que paga al terminar el piloto
               'price_list_local', round(org_base_price(o.id) + org_addons_usd(o.id) * usd_rate(org_billing_currency(o.id)), 2))
              from organizations o join plans p on p.id = o.plan_id where o.id = p_org),
    'street', case when sc is null then null else jsonb_build_object(
               'collectors', jsonb_build_object('used', uc, 'max', sc),
               'supervisors', jsonb_build_object('used', us, 'max', street_supervisors_allowed(p_org)),
               'manager_min', (select manager_after_collectors + 1 from street_plan where id),
               'manager_ok', sc > (select manager_after_collectors from street_plan where id)) end,
    'usage', jsonb_build_object(
       'companies', jsonb_build_object('used', l.used_companies, 'max', l.max_companies),
       'branches',  jsonb_build_object('used', l.used_branches,  'max', l.max_branches),
       'users',     jsonb_build_object('used', l.used_users,     'max', l.max_users),
       'storage_mb', jsonb_build_object('used', org_storage_mb(p_org), 'max', l.max_storage_mb)),
    'today', coalesce((
       select jsonb_agg(jsonb_build_object('currency', x.currency, 'amount', x.amount, 'count', x.cnt))
         from (select pm.currency, sum(pm.amount) as amount, count(*) filter (where pm.amount > 0) as cnt
                 from payments pm join branches b on b.id = pm.branch_id
                where pm.org_id = p_org
                  and (pm.collected_at at time zone b.timezone)::date = (now() at time zone b.timezone)::date
                group by pm.currency) x), '[]'::jsonb),
    'open_shifts', (select count(*) from register_shifts s where s.org_id = p_org and s.status = 'open'),
    'pending_reversals', (select count(*) from payment_reversals r where r.org_id = p_org and r.status = 'pending'),
    'pending_settlements', (select count(*) from route_settlements st
                             where st.org_id = p_org and st.status = 'pending_delivery')
  ) into v;
  return v;
end $$;

-- FUNCTION: report_app_error(text, text, text, text, text)
CREATE FUNCTION public.report_app_error(p_source text, p_message text, p_detail text DEFAULT NULL::text, p_path text DEFAULT NULL::text, p_release text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare
  v_source text := case when p_source in ('pantalla', 'servidor', 'base') then p_source else 'pantalla' end;
  v_msg text := left(btrim(coalesce(p_message, '')), 500);
  -- Solo la dirección, sin lo que va después de '?' y sin códigos largos (enlaces de mesa, tienda o taller)
  v_path text := nullif(left(regexp_replace(split_part(btrim(coalesce(p_path, '')), '?', 1), '(?=[A-Za-z_-]*[0-9])[A-Za-z0-9_-]{16,}', ':codigo', 'g'), 300), '');
  v_key text;
  r app_errors%rowtype;
  v_where text;
begin
  if v_msg = '' then return; end if;
  -- Solo la clave de servicio (las rutas del servidor) informa errores del servidor
  if v_source = 'servidor' and coalesce(auth.role(), '') <> 'service_role' then v_source := 'pantalla'; end if;

  -- El mismo error con otros números o identificadores es el mismo tipo de error
  v_key := md5(v_source || '|'
    || regexp_replace(regexp_replace(v_msg, '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}', ':id', 'g'), '[0-9]+', '#', 'g')
    || '|' || regexp_replace(regexp_replace(coalesce(v_path, ''), '[0-9a-fA-F]{8}-[0-9a-fA-F-]{27}', ':id', 'g'), '[0-9]+', '#', 'g'));

  -- Tope: como mucho 100 tipos de error nuevos por hora (evita que alguien llene la tabla o la campana)
  if not exists (select 1 from app_errors where fingerprint = v_key)
     and (select count(*) from app_errors where first_seen > now() - interval '1 hour') >= 100 then
    return;
  end if;

  insert into app_errors (fingerprint, source, message, detail, path, user_id, release)
  values (v_key, v_source, v_msg, nullif(left(btrim(coalesce(p_detail, '')), 4000), ''), v_path, auth.uid(), nullif(left(btrim(coalesce(p_release, '')), 60), ''))
  on conflict (fingerprint) do update
    set hits = app_errors.hits + 1, last_seen = now(),
        message = excluded.message, detail = coalesce(excluded.detail, app_errors.detail),
        path = coalesce(excluded.path, app_errors.path), user_id = coalesce(excluded.user_id, app_errors.user_id),
        release = coalesce(excluded.release, app_errors.release),
        reviewed_at = null
  returning * into r;

  -- Aviso en la campana: la primera vez, y de nuevo si sigue pasando un día después del último aviso
  if r.notified_at is null or r.notified_at < now() - interval '1 day' then
    update app_errors set notified_at = now() where id = r.id;
    v_where := case r.source when 'servidor' then 'Servidor' when 'base' then 'Base de datos' else 'Pantalla' end;
    insert into platform_events (kind, ref_id, title, detail)
    values ('app_error', r.id, left(r.message, 140),
            concat_ws(' · ', v_where, r.path, r.hits || case when r.hits = 1 then ' vez' else ' veces' end));
    perform realtime.send('{}'::jsonb, 'ping', 'plat:inbox', false);
  end if;
end $$;

-- FUNCTION: report_review(uuid, boolean, text)
CREATE FUNCTION public.report_review(p_id uuid, p_approve boolean, p_note text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r reports%rowtype;
begin
  select * into r from reports where id = p_id;
  if not found then raise exception 'Informe no encontrado'; end if;
  if not (is_org_owner(r.org_id) or (r.target = 'board' and my_org_role_in(r.org_id, '{director}'))) then raise exception 'PERM_DENIED'; end if;
  if r.status <> 'submitted' then raise exception 'REPORT_NOT_PENDING'; end if;
  update reports set status = case when p_approve then 'approved' else 'observed' end, reviewed_by = auth.uid(), reviewed_at = now(), review_note = nullif(btrim(coalesce(p_note,'')),'')
   where id = p_id;
  insert into audit_log(org_id, table_name, row_id, action, actor_id, new_data)
    values (r.org_id, 'reports', p_id, 'review', auth.uid(), jsonb_build_object('approve', p_approve));
end $$;

-- FUNCTION: report_save(uuid, uuid, text, text, text, date, date, text, jsonb, boolean)
CREATE FUNCTION public.report_save(p_org uuid, p_id uuid, p_kind text, p_title text, p_body text, p_from date, p_to date, p_target text, p_data jsonb, p_submit boolean) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v uuid; r reports%rowtype;
begin
  if not (is_org_owner(p_org) or my_org_role_in(p_org, '{secretary}')) then raise exception 'PERM_DENIED'; end if;
  if p_id is null then
    insert into reports(org_id, kind, title, body, data, period_from, period_to, target, status, submitted_at)
    values (p_org, p_kind, btrim(p_title), coalesce(p_body,''), coalesce(p_data,'{}'), p_from, p_to, p_target,
            case when p_submit then 'submitted' else 'draft' end, case when p_submit then now() end) returning id into v;
  else
    select * into r from reports where id = p_id and org_id = p_org;
    if not found then raise exception 'Informe no encontrado'; end if;
    if r.status in ('submitted','approved') then raise exception 'REPORT_LOCKED'; end if;
    if r.created_by <> auth.uid() and not is_org_owner(p_org) then raise exception 'PERM_DENIED'; end if;
    update reports set kind = p_kind, title = btrim(p_title), body = coalesce(p_body,''), data = coalesce(p_data,'{}'),
           period_from = p_from, period_to = p_to, target = p_target,
           status = case when p_submit then 'submitted' else 'draft' end,
           submitted_at = case when p_submit then now() else submitted_at end,
           review_note = case when p_submit then null else review_note end
     where id = p_id returning id into v;
  end if;
  insert into audit_log(org_id, table_name, row_id, action, actor_id, new_data)
    values (p_org, 'reports', v, case when p_id is null then 'create' else 'update' end, auth.uid(),
            jsonb_build_object('title', btrim(p_title), 'target', p_target, 'submit', p_submit));
  return v;
end $$;

-- FUNCTION: report_summary(uuid, uuid, date, date)
CREATE FUNCTION public.report_summary(p_company uuid, p_branch uuid, p_from date, p_to date) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c companies%rowtype; v_tz text; v_from timestamptz; v_to timestamptz; v_branches uuid[];
begin
  select * into c from companies where id = p_company and deleted_at is null;
  if not found then raise exception 'Sin permiso'; end if;
  if p_branch is null then
    if not has_company_role(c.id, '{supervisor}') then raise exception 'Sin permiso'; end if;
    select array_agg(id) into v_branches from branches where company_id = c.id and deleted_at is null;
    select timezone into v_tz from branches where company_id = c.id and deleted_at is null order by code limit 1;
  else
    if not exists (select 1 from branches where id = p_branch and company_id = c.id) or not branch_reader(p_branch) then
      raise exception 'Sin permiso';
    end if;
    v_branches := array[p_branch];
    select timezone into v_tz from branches where id = p_branch;
  end if;
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'Rango de fechas inválido'; end if;
  v_tz := coalesce(v_tz, 'UTC');
  v_from := p_from::timestamp at time zone v_tz;
  v_to := (p_to + 1)::timestamp at time zone v_tz;
  v_branches := coalesce(v_branches, '{}');

  return (
    with ord as (
      select o.id, (o.total_amount - coalesce(l.principal, 0)) as total_amount, o.confirmed_at, o.vendor_id, o.payment_condition, o.order_type,
             o.tip_amount, o.table_id, o.guests, o.customer_id
        from orders o left join loans l on l.order_id = o.id
       where (l.order_id is null or l.disbursed_at is not null)
         and o.branch_id = any(v_branches) and o.status = 'confirmed' and o.deleted_at is null
         and o.approval_status is distinct from 'rejected'
         and o.confirmed_at >= v_from and o.confirmed_at < v_to
    ),
    pay as (
      select p.amount, p.method, p.collected_at from payments p
       where p.branch_id = any(v_branches) and p.collected_at >= v_from and p.collected_at < v_to
    ),
    cogs as (
      select coalesce(sum(-m.qty * m.unit_cost), 0) as v from stock_movements m
       where m.branch_id = any(v_branches) and m.created_at >= v_from and m.created_at < v_to
         and m.movement_type in ('sale', 'sale_return', 'recipe_consumption', 'work_order')
    ),
    exp as (
      select coalesce(sum(amount), 0) as v from cash_movements cm
       where cm.branch_id = any(v_branches) and cm.type = 'expense'
         and cm.created_at >= v_from and cm.created_at < v_to
    ),
    days as (select generate_series(p_from, p_to, interval '1 day')::date as d)
    select jsonb_build_object(
      'currency', c.base_currency,
      'totals', jsonb_build_object(
        'sales', (select coalesce(sum(total_amount), 0) from ord),
        'count', (select count(*) from ord),
        'avg_ticket', (select coalesce(round(avg(total_amount), 2), 0) from ord),
        'credit_sales', (select coalesce(sum(total_amount), 0) from ord where payment_condition = 'credit'),
        'collected', (select coalesce(sum(amount), 0) from pay),
        'cogs', (select round(v, 2) from cogs),
        'expenses', (select v from exp),
        'gross_profit', (select coalesce(sum(total_amount), 0) from ord) - (select round(v, 2) from cogs),
        'net_estimate', (select coalesce(sum(total_amount), 0) from ord) - (select round(v, 2) from cogs) - (select v from exp)),
      'daily', (select coalesce(jsonb_agg(jsonb_build_object(
                  'day', d,
                  'sales', (select coalesce(sum(total_amount), 0) from ord where (confirmed_at at time zone v_tz)::date = d),
                  'collected', (select coalesce(sum(amount), 0) from pay where (collected_at at time zone v_tz)::date = d))
                  order by d), '[]'::jsonb) from days),
      'by_hour', (select coalesce(jsonb_agg(jsonb_build_object('hour', h, 'sales', s, 'count', n) order by h), '[]'::jsonb)
                    from (select extract(hour from confirmed_at at time zone v_tz)::int as h,
                                 sum(total_amount) as s, count(*) as n from ord group by 1) x),
      'methods', (select coalesce(jsonb_agg(jsonb_build_object('method', method, 'amount', a) order by a desc), '[]'::jsonb)
                    from (select method, sum(amount) as a from pay group by method) x),
      'top_products', (select coalesce(jsonb_agg(x order by (x->>'total')::numeric desc), '[]'::jsonb) from (
                    select jsonb_build_object('name', min(oi.description), 'qty', sum(oi.qty), 'total', sum(oi.line_total)) as x
                      from order_items oi join ord on ord.id = oi.order_id and ord.order_type <> 'loan'
                     group by coalesce(oi.product_id::text, oi.description)
                     order by sum(oi.line_total) desc limit 10) t),
      'vendors', (select coalesce(jsonb_agg(jsonb_build_object('name', coalesce(pr.full_name, '—'), 'count', n, 'total', s)
                    order by s desc), '[]'::jsonb)
                    from (select vendor_id, count(*) as n, sum(total_amount) as s from ord group by vendor_id) x
                    left join profiles pr on pr.id = x.vendor_id),
      'credit', (
        select jsonb_build_object(
          'portfolio', coalesce(sum(greatest(i.amount - installment_paid(i.id), 0)), 0),
          'overdue', coalesce(sum(greatest(i.amount - installment_paid(i.id), 0)) filter (where i.due_date < current_date), 0),
          'customers_overdue', count(distinct o.customer_id) filter (
              where i.due_date < current_date and i.amount - installment_paid(i.id) > 0))
          from installments i join orders o on o.id = i.order_id left join loans l on l.order_id = o.id
         where (l.order_id is null or l.disbursed_at is not null) and o.branch_id = any(v_branches) and o.status = 'confirmed' and o.payment_condition = 'credit'
           and o.approval_status is distinct from 'rejected' and o.deleted_at is null),
      'restaurant', jsonb_build_object(
        'tips', (select coalesce(sum(tip_amount), 0) from ord),
        'customers', (select coalesce(jsonb_agg(jsonb_build_object('name', cu.name, 'phone', cu.phone, 'visits', x.n, 'total', x.s) order by x.n desc, x.s desc), '[]'::jsonb)
                        from (select customer_id, count(*) as n, sum(total_amount) as s from ord where customer_id is not null group by customer_id
                               order by count(*) desc, sum(total_amount) desc limit 10) x
                        join customers cu on cu.id = x.customer_id and not cu.is_walk_in),
        'covers', (select coalesce(sum(guests), 0) from ord where order_type = 'dine_in'),
        'per_cover', (select case when coalesce(sum(guests), 0) > 0 then round(sum(total_amount - tip_amount) / sum(guests), 2) end
                        from ord where order_type = 'dine_in'),
        'waiters', (select coalesce(jsonb_agg(jsonb_build_object('name', coalesce(pr.full_name, '—'), 'tables', n, 'total', s, 'tips', tp) order by s desc), '[]'::jsonb)
                      from (select vendor_id, count(*) as n, sum(total_amount) as s, sum(tip_amount) as tp from ord where order_type = 'dine_in' group by vendor_id) x
                      left join profiles pr on pr.id = x.vendor_id),
        'tables', (select coalesce(jsonb_agg(jsonb_build_object('name', coalesce(t.name, '—'), 'count', n, 'total', s, 'guests', g) order by s desc), '[]'::jsonb)
                     from (select table_id, count(*) as n, sum(total_amount) as s, coalesce(sum(guests), 0) as g from ord where table_id is not null group by table_id) x
                     left join dining_tables t on t.id = x.table_id),
        'bottom_products', (select coalesce(jsonb_agg(x order by (x->>'qty')::numeric), '[]'::jsonb) from (
                     select jsonb_build_object('name', min(oi.description), 'qty', sum(oi.qty), 'total', sum(oi.line_total)) as x
                       from order_items oi join ord on ord.id = oi.order_id and ord.order_type <> 'loan'
                      where oi.kitchen_status is distinct from 'cancelled'
                      group by coalesce(oi.product_id::text, oi.description)
                      order by sum(oi.qty) asc limit 5) t),
        'prep_minutes', (select round(avg(extract(epoch from oi.ready_at - oi.created_at)) / 60, 1)
                           from order_items oi join orders o on o.id = oi.order_id
                          where o.branch_id = any(v_branches) and oi.ready_at >= v_from and oi.ready_at < v_to and oi.ready_at > oi.created_at),
        'voids', (select jsonb_build_object('count', count(*), 'amount', coalesce(sum(oi.qty * oi.unit_price), 0))
                    from audit_log a left join order_items oi on oi.id = a.row_id
                   where a.action = 'item_void' and a.branch_id = any(v_branches) and a.created_at >= v_from and a.created_at < v_to),
        'discounts', (select coalesce(sum((a.new_data->>'amount')::numeric), 0) from audit_log a
                       where a.action = 'sale_discount' and a.branch_id = any(v_branches) and a.created_at >= v_from and a.created_at < v_to)),
      'branches', (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name,
                      'sales', (select coalesce(sum(o.total_amount - coalesce(l.principal, 0)), 0) from orders o left join loans l on l.order_id = o.id
                                 where (l.order_id is null or l.disbursed_at is not null) and o.branch_id = b.id and o.status = 'confirmed' and o.deleted_at is null
                                   and o.approval_status is distinct from 'rejected'
                                   and o.confirmed_at >= v_from and o.confirmed_at < v_to))
                      order by b.code), '[]'::jsonb)
                     from branches b where b.id = any(v_branches))
    )
  );
end $$;

-- FUNCTION: reports_feed(uuid, uuid)
CREATE FUNCTION public.reports_feed(p_route uuid DEFAULT NULL::uuid, p_org uuid DEFAULT NULL::uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_routes uuid[];
begin
  if p_route is not null then
    perform _sup_route(p_route);
    v_routes := array[p_route];
  elsif p_org is not null then
    if not (is_org_owner(p_org) or is_platform_admin() or org_delegate_can(p_org, 'reports.supervisors')) then return '[]'::jsonb; end if;
    select coalesce(array_agg(id), '{}') into v_routes from collection_routes where org_id = p_org and deleted_at is null;
  else
    select coalesce(array_agg(r.id), '{}') into v_routes from collection_routes r
     where r.deleted_at is null
       and (r.supervisor_id = auth.uid() or (is_org_manager(r.org_id) and org_delegate_can(r.org_id, 'reports.supervisors')));
  end if;
  return coalesce((
    select jsonb_agg(q.x order by q.at desc) from (
      (select l.created_at at, jsonb_build_object('id', l.id, 'kind', 'liquidation', 'route_id', r.id, 'route', r.name, 'at', l.created_at,
         'who', (select full_name from profiles where id = coalesce(l.collector_id, r.collector_id)),
         'currency', (select base_currency from companies where id = r.company_id),
         'data', jsonb_build_object('opening', l.opening, 'collected', l.collected_cash + l.collected_digital, 'lent', l.lent,
                                    'expenses', l.collector_expenses + l.op_expenses, 'expected', l.expected, 'counted', l.counted,
                                    'difference', l.difference, 'closing', l.closing, 'notes', l.notes)) x
         from route_liquidations l join collection_routes r on r.id = l.route_id
        where l.route_id = any(v_routes) order by l.created_at desc limit 150)
      union all
      (select n.created_at, jsonb_build_object('id', n.id, 'kind', 'supervision', 'route_id', r.id, 'route', r.name, 'at', n.created_at,
         'who', (select full_name from profiles where id = n.created_by), 'currency', null,
         'data', jsonb_build_object('body', n.body))
         from route_notices n join collection_routes r on r.id = n.route_id
        where n.kind = 'report' and n.route_id = any(v_routes) order by n.created_at desc limit 150)
    ) q), '[]'::jsonb);
end $$;

-- FUNCTION: reports_list(uuid)
CREATE FUNCTION public.reports_list(p_org uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v jsonb; owner_ boolean := is_org_owner(p_org);
begin
  if not (owner_ or my_org_role_in(p_org, '{secretary,director}')) then raise exception 'PERM_DENIED'; end if;
  select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'kind', r.kind, 'title', r.title, 'body', r.body, 'data', r.data,
           'from', r.period_from, 'to', r.period_to, 'target', r.target, 'status', r.status, 'created_at', r.created_at,
           'submitted_at', r.submitted_at, 'reviewed_at', r.reviewed_at, 'note', r.review_note,
           'author', (select full_name from profiles where id = r.created_by),
           'mine', r.created_by = auth.uid()) order by r.created_at desc), '[]'::jsonb) into v
    from reports r where r.org_id = p_org and (
      (owner_ and r.status <> 'draft')
      or r.created_by = auth.uid()
      or (my_org_role_in(p_org, '{director}') and r.target = 'board' and r.status <> 'draft'));
  return v;
end $$;

-- ======================================================================
-- Triggers
-- ======================================================================

-- TRIGGER: assets assets_audit
CREATE TRIGGER assets_audit AFTER INSERT OR DELETE OR UPDATE ON public.assets FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: assets assets_scope
CREATE TRIGGER assets_scope BEFORE INSERT OR UPDATE OF branch_id ON public.assets FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: assets assets_updated_at
CREATE TRIGGER assets_updated_at BEFORE UPDATE ON public.assets FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- TRIGGER: attendance attendance_audit
CREATE TRIGGER attendance_audit AFTER INSERT OR DELETE OR UPDATE ON public.attendance FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: attendance attendance_scope
CREATE TRIGGER attendance_scope BEFORE INSERT OR UPDATE OF branch_id ON public.attendance FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: approval_requests cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.approval_requests FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: assets cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.assets FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: attendance cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.attendance FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: exchange_rates cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.exchange_rates FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: expense_categories cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.expense_categories FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: expenses cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.expenses FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: financial_accounts cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.financial_accounts FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: reports cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.reports FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: exchange_rates exchange_rates_audit
CREATE TRIGGER exchange_rates_audit AFTER INSERT OR DELETE OR UPDATE ON public.exchange_rates FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: expenses expenses_audit
CREATE TRIGGER expenses_audit AFTER INSERT OR DELETE OR UPDATE ON public.expenses FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: expenses expenses_no_delete
CREATE TRIGGER expenses_no_delete BEFORE DELETE ON public.expenses FOR EACH ROW EXECUTE FUNCTION public.forbid_change();

-- TRIGGER: expenses expenses_scope
CREATE TRIGGER expenses_scope BEFORE INSERT OR UPDATE OF branch_id ON public.expenses FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: financial_accounts financial_accounts_audit
CREATE TRIGGER financial_accounts_audit AFTER INSERT OR DELETE OR UPDATE ON public.financial_accounts FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: approval_requests live_approvals
CREATE TRIGGER live_approvals AFTER INSERT OR UPDATE ON public.approval_requests FOR EACH ROW EXECUTE FUNCTION public.live_ping('approvals');

-- ======================================================================
-- Seguridad por fila (RLS)
-- ======================================================================

-- POLICY: financial_accounts accounts_insert
CREATE POLICY accounts_insert ON public.financial_accounts FOR INSERT TO authenticated WITH CHECK ((public.is_org_owner(org_id) AND public.module_enabled(org_id, 'finance'::text)));

-- POLICY: financial_accounts accounts_read
CREATE POLICY accounts_read ON public.financial_accounts FOR SELECT TO authenticated USING ((public.org_reader(org_id) OR public.has_company_role(company_id, '{supervisor,accountant}'::public.app_role[])));

-- POLICY: financial_accounts accounts_update
CREATE POLICY accounts_update ON public.financial_accounts FOR UPDATE TO authenticated USING (public.is_org_owner(org_id)) WITH CHECK (public.is_org_owner(org_id));

-- ROW SECURITY: approval_requests
ALTER TABLE public.approval_requests ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: assets
ALTER TABLE public.assets ENABLE ROW LEVEL SECURITY;

-- POLICY: assets assets_read
CREATE POLICY assets_read ON public.assets FOR SELECT TO authenticated USING ((public.org_reader(org_id) OR public.has_branch_role(branch_id, '{supervisor,technician,vendor,cashier}'::public.app_role[])));

-- POLICY: assets assets_update
CREATE POLICY assets_update ON public.assets FOR UPDATE TO authenticated USING (public.has_branch_role(branch_id, '{supervisor,technician,vendor}'::public.app_role[])) WITH CHECK (public.has_branch_role(branch_id, '{supervisor,technician,vendor}'::public.app_role[]));

-- POLICY: assets assets_write
CREATE POLICY assets_write ON public.assets FOR INSERT TO authenticated WITH CHECK ((public.has_branch_role(branch_id, '{supervisor,technician,vendor}'::public.app_role[]) AND public.module_enabled(org_id, 'workshop'::text)));

-- POLICY: attendance att_read
CREATE POLICY att_read ON public.attendance FOR SELECT TO authenticated USING (((user_id = ( SELECT auth.uid() AS uid)) OR public.org_reader(org_id) OR public.is_branch_manager(branch_id)));

-- ROW SECURITY: attendance
ALTER TABLE public.attendance ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: exchange_rates
ALTER TABLE public.exchange_rates ENABLE ROW LEVEL SECURITY;

-- POLICY: expense_categories expcat_read
CREATE POLICY expcat_read ON public.expense_categories FOR SELECT TO authenticated USING (public.is_org_member(org_id));

-- POLICY: expense_categories expcat_write
CREATE POLICY expcat_write ON public.expense_categories FOR INSERT TO authenticated WITH CHECK (public.is_org_owner(org_id));

-- ROW SECURITY: expense_categories
ALTER TABLE public.expense_categories ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: expenses
ALTER TABLE public.expenses ENABLE ROW LEVEL SECURITY;

-- POLICY: expenses expenses_insert
CREATE POLICY expenses_insert ON public.expenses FOR INSERT TO authenticated WITH CHECK (((created_by = ( SELECT auth.uid() AS uid)) AND public.branch_reader(branch_id) AND public.module_enabled(org_id, 'finance'::text)));

-- POLICY: expenses expenses_read
CREATE POLICY expenses_read ON public.expenses FOR SELECT TO authenticated USING ((public.org_reader(org_id) OR public.branch_reader(branch_id) OR (created_by = ( SELECT auth.uid() AS uid))));

-- ROW SECURITY: financial_accounts
ALTER TABLE public.financial_accounts ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: fx_rates
ALTER TABLE public.fx_rates ENABLE ROW LEVEL SECURITY;

-- POLICY: exchange_rates fx_read
CREATE POLICY fx_read ON public.exchange_rates FOR SELECT TO authenticated USING ((public.is_org_member(org_id) OR public.has_support_grant(org_id)));

-- POLICY: exchange_rates fx_write
CREATE POLICY fx_write ON public.exchange_rates FOR INSERT TO authenticated WITH CHECK (public.is_org_owner(org_id));

-- ROW SECURITY: reports
ALTER TABLE public.reports ENABLE ROW LEVEL SECURITY;

-- ======================================================================
-- Permisos (GRANT/REVOKE)
-- ======================================================================

-- ACL: TABLE assets
GRANT ALL ON TABLE public.assets TO authenticated;
GRANT ALL ON TABLE public.assets TO service_role;

-- ACL: FUNCTION approvals_list()
REVOKE ALL ON FUNCTION public.approvals_list() FROM PUBLIC;
GRANT ALL ON FUNCTION public.approvals_list() TO authenticated;
GRANT ALL ON FUNCTION public.approvals_list() TO service_role;

-- ACL: FUNCTION approvals_summary(p_org uuid, p_from date, p_to date)
REVOKE ALL ON FUNCTION public.approvals_summary(p_org uuid, p_from date, p_to date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.approvals_summary(p_org uuid, p_from date, p_to date) TO authenticated;
GRANT ALL ON FUNCTION public.approvals_summary(p_org uuid, p_from date, p_to date) TO service_role;

-- ACL: FUNCTION branch_today(p_branch uuid)
REVOKE ALL ON FUNCTION public.branch_today(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.branch_today(p_branch uuid) TO service_role;

-- ACL: FUNCTION business_growth(p_org uuid, p_gran text, p_n integer)
REVOKE ALL ON FUNCTION public.business_growth(p_org uuid, p_gran text, p_n integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.business_growth(p_org uuid, p_gran text, p_n integer) TO authenticated;
GRANT ALL ON FUNCTION public.business_growth(p_org uuid, p_gran text, p_n integer) TO service_role;

-- ACL: FUNCTION decide_approval(p_id uuid, p_approve boolean, p_note text)
REVOKE ALL ON FUNCTION public.decide_approval(p_id uuid, p_approve boolean, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.decide_approval(p_id uuid, p_approve boolean, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.decide_approval(p_id uuid, p_approve boolean, p_note text) TO service_role;

-- ACL: FUNCTION fin_accounts(p_company uuid)
REVOKE ALL ON FUNCTION public.fin_accounts(p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.fin_accounts(p_company uuid) TO authenticated;
GRANT ALL ON FUNCTION public.fin_accounts(p_company uuid) TO service_role;

-- ACL: FUNCTION fin_save_account(p_id uuid, p_company uuid, p_name text, p_type public.financial_account_type, p_active boolean)
REVOKE ALL ON FUNCTION public.fin_save_account(p_id uuid, p_company uuid, p_name text, p_type public.financial_account_type, p_active boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.fin_save_account(p_id uuid, p_company uuid, p_name text, p_type public.financial_account_type, p_active boolean) TO authenticated;
GRANT ALL ON FUNCTION public.fin_save_account(p_id uuid, p_company uuid, p_name text, p_type public.financial_account_type, p_active boolean) TO service_role;

-- ACL: FUNCTION fx_board(p_currencies text[])
REVOKE ALL ON FUNCTION public.fx_board(p_currencies text[]) FROM PUBLIC;
GRANT ALL ON FUNCTION public.fx_board(p_currencies text[]) TO authenticated;
GRANT ALL ON FUNCTION public.fx_board(p_currencies text[]) TO service_role;

-- ACL: FUNCTION fx_sync()
REVOKE ALL ON FUNCTION public.fx_sync() FROM PUBLIC;
GRANT ALL ON FUNCTION public.fx_sync() TO service_role;

-- ACL: FUNCTION money_txt(p numeric)
GRANT ALL ON FUNCTION public.money_txt(p numeric) TO authenticated;
GRANT ALL ON FUNCTION public.money_txt(p numeric) TO service_role;

-- ACL: FUNCTION owner_overview(p_org uuid)
REVOKE ALL ON FUNCTION public.owner_overview(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.owner_overview(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.owner_overview(p_org uuid) TO service_role;

-- ACL: FUNCTION report_app_error(p_source text, p_message text, p_detail text, p_path text, p_release text)
REVOKE ALL ON FUNCTION public.report_app_error(p_source text, p_message text, p_detail text, p_path text, p_release text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.report_app_error(p_source text, p_message text, p_detail text, p_path text, p_release text) TO authenticated;
GRANT ALL ON FUNCTION public.report_app_error(p_source text, p_message text, p_detail text, p_path text, p_release text) TO service_role;
GRANT ALL ON FUNCTION public.report_app_error(p_source text, p_message text, p_detail text, p_path text, p_release text) TO anon;

-- ACL: FUNCTION report_review(p_id uuid, p_approve boolean, p_note text)
REVOKE ALL ON FUNCTION public.report_review(p_id uuid, p_approve boolean, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.report_review(p_id uuid, p_approve boolean, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.report_review(p_id uuid, p_approve boolean, p_note text) TO service_role;

-- ACL: FUNCTION report_save(p_org uuid, p_id uuid, p_kind text, p_title text, p_body text, p_from date, p_to date, p_target text, p_data jsonb, p_submit boolean)
REVOKE ALL ON FUNCTION public.report_save(p_org uuid, p_id uuid, p_kind text, p_title text, p_body text, p_from date, p_to date, p_target text, p_data jsonb, p_submit boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.report_save(p_org uuid, p_id uuid, p_kind text, p_title text, p_body text, p_from date, p_to date, p_target text, p_data jsonb, p_submit boolean) TO authenticated;
GRANT ALL ON FUNCTION public.report_save(p_org uuid, p_id uuid, p_kind text, p_title text, p_body text, p_from date, p_to date, p_target text, p_data jsonb, p_submit boolean) TO service_role;

-- ACL: FUNCTION report_summary(p_company uuid, p_branch uuid, p_from date, p_to date)
REVOKE ALL ON FUNCTION public.report_summary(p_company uuid, p_branch uuid, p_from date, p_to date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.report_summary(p_company uuid, p_branch uuid, p_from date, p_to date) TO authenticated;
GRANT ALL ON FUNCTION public.report_summary(p_company uuid, p_branch uuid, p_from date, p_to date) TO service_role;

-- ACL: FUNCTION reports_feed(p_route uuid, p_org uuid)
REVOKE ALL ON FUNCTION public.reports_feed(p_route uuid, p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.reports_feed(p_route uuid, p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.reports_feed(p_route uuid, p_org uuid) TO service_role;

-- ACL: FUNCTION reports_list(p_org uuid)
REVOKE ALL ON FUNCTION public.reports_list(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.reports_list(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.reports_list(p_org uuid) TO service_role;

-- ACL: TABLE approval_requests
GRANT ALL ON TABLE public.approval_requests TO service_role;

-- ACL: TABLE attendance
GRANT ALL ON TABLE public.attendance TO authenticated;
GRANT ALL ON TABLE public.attendance TO service_role;

-- ACL: TABLE exchange_rates
GRANT ALL ON TABLE public.exchange_rates TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.exchange_rates TO authenticated;

-- ACL: TABLE expense_categories
GRANT ALL ON TABLE public.expense_categories TO authenticated;
GRANT ALL ON TABLE public.expense_categories TO service_role;

-- ACL: TABLE expenses
GRANT ALL ON TABLE public.expenses TO authenticated;
GRANT ALL ON TABLE public.expenses TO service_role;

-- ACL: TABLE financial_accounts
GRANT ALL ON TABLE public.financial_accounts TO authenticated;
GRANT ALL ON TABLE public.financial_accounts TO service_role;

-- ACL: TABLE fx_rates
GRANT ALL ON TABLE public.fx_rates TO authenticated;
GRANT ALL ON TABLE public.fx_rates TO service_role;

-- ACL: TABLE reports
GRANT ALL ON TABLE public.reports TO service_role;

-- ACL: TABLE v_profit_and_loss
GRANT ALL ON TABLE public.v_profit_and_loss TO authenticated;
GRANT ALL ON TABLE public.v_profit_and_loss TO service_role;
