-- Sin tema asignado (agregar en scripts/schema/temas.py)
-- Generado desde la base de datos real por scripts/schema/dividir.py. No editar a mano:
-- los cambios se hacen con una migración nueva en supabase/migrations/.

-- ======================================================================
-- Tipos
-- ======================================================================

-- TYPE: app_role
CREATE TYPE public.app_role AS ENUM (
    'owner',
    'supervisor',
    'cashier',
    'vendor',
    'collector',
    'waiter',
    'kitchen',
    'technician',
    'storekeeper',
    'accountant',
    'director',
    'secretary',
    'reception',
    'delivery',
    'manager'
);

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
    'other'
);

-- TYPE: custody_status
CREATE TYPE public.custody_status AS ENUM (
    'in_collector_hands',
    'in_register',
    'direct_to_account'
);

-- TYPE: financial_account_type
CREATE TYPE public.financial_account_type AS ENUM (
    'cash',
    'bank',
    'wallet'
);

-- TYPE: product_type
CREATE TYPE public.product_type AS ENUM (
    'good',
    'service',
    'ingredient',
    'combo'
);

-- TYPE: purchase_status
CREATE TYPE public.purchase_status AS ENUM (
    'draft',
    'received',
    'cancelled'
);

-- TYPE: reversal_status
CREATE TYPE public.reversal_status AS ENUM (
    'pending',
    'approved',
    'rejected'
);

-- TYPE: settlement_status
CREATE TYPE public.settlement_status AS ENUM (
    'pending_delivery',
    'received_in_pos',
    'audited'
);

-- TYPE: subscription_status
CREATE TYPE public.subscription_status AS ENUM (
    'active',
    'past_due_grace',
    'suspended'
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

-- VIEW: v_customer_balance
CREATE VIEW public.v_customer_balance WITH (security_invoker='true') AS
 SELECT id,
    org_id,
    branch_id,
    name,
    credit_limit,
    credit_status,
    public.customer_open_balance(id) AS open_balance,
    (credit_limit - public.customer_open_balance(id)) AS available_credit
   FROM public.customers c
  WHERE (deleted_at IS NULL);

-- VIEW: v_installment_balance
CREATE VIEW public.v_installment_balance WITH (security_invoker='true') AS
 SELECT id,
    org_id,
    branch_id,
    order_id,
    number,
    due_date,
    amount,
    currency,
    public.installment_paid(id) AS paid,
    (amount - public.installment_paid(id)) AS balance,
    (((amount - public.installment_paid(id)) > (0)::numeric) AND (due_date < public.branch_today(branch_id))) AS is_overdue
   FROM public.installments i;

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

-- VIEW: v_order_balance
CREATE VIEW public.v_order_balance AS
SELECT
    NULL::uuid AS id,
    NULL::uuid AS org_id,
    NULL::uuid AS branch_id,
    NULL::uuid AS customer_id,
    NULL::numeric(14,2) AS total_amount,
    NULL::character(3) AS currency,
    NULL::numeric AS paid,
    NULL::numeric AS balance,
    NULL::text AS payment_status;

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

-- VIEW: v_purchase_balance
CREATE VIEW public.v_purchase_balance WITH (security_invoker='true') AS
 SELECT pu.id,
    pu.org_id,
    pu.branch_id,
    pu.supplier_id,
    s.name AS supplier,
    pu.total_amount,
    pu.currency,
    pu.due_date,
    COALESCE(( SELECT sum(sp.amount) AS sum
           FROM public.supplier_payments sp
          WHERE (sp.purchase_id = pu.id)), (0)::numeric) AS paid,
    (pu.total_amount - COALESCE(( SELECT sum(sp.amount) AS sum
           FROM public.supplier_payments sp
          WHERE (sp.purchase_id = pu.id)), (0)::numeric)) AS balance
   FROM (public.purchases pu
     JOIN public.suppliers s ON ((s.id = pu.supplier_id)))
  WHERE (pu.status = 'received'::public.purchase_status);

-- VIEW: v_stock
CREATE VIEW public.v_stock WITH (security_invoker='true') AS
 SELECT sl.org_id,
    sl.branch_id,
    sl.warehouse_id,
    w.name AS warehouse,
    p.id AS product_id,
    p.sku,
    p.barcode,
    p.name AS product,
    p.unit,
    sl.qty,
    p.cost,
    round((sl.qty * p.cost), 2) AS stock_value
   FROM ((public.stock_levels sl
     JOIN public.warehouses w ON ((w.id = sl.warehouse_id)))
     JOIN public.products p ON ((p.id = sl.product_id)));

-- ======================================================================
-- Permisos (GRANT/REVOKE)
-- ======================================================================

-- ACL: TABLE v_commissions
GRANT ALL ON TABLE public.v_commissions TO authenticated;
GRANT ALL ON TABLE public.v_commissions TO service_role;

-- ACL: TABLE v_customer_balance
GRANT ALL ON TABLE public.v_customer_balance TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.v_customer_balance TO authenticated;

-- ACL: TABLE v_installment_balance
GRANT ALL ON TABLE public.v_installment_balance TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.v_installment_balance TO authenticated;

-- ACL: TABLE v_my_route_today
GRANT ALL ON TABLE public.v_my_route_today TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.v_my_route_today TO authenticated;

-- ACL: TABLE v_order_balance
GRANT ALL ON TABLE public.v_order_balance TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.v_order_balance TO authenticated;

-- ACL: TABLE v_profit_and_loss
GRANT ALL ON TABLE public.v_profit_and_loss TO authenticated;
GRANT ALL ON TABLE public.v_profit_and_loss TO service_role;

-- ACL: TABLE v_purchase_balance
GRANT ALL ON TABLE public.v_purchase_balance TO authenticated;
GRANT ALL ON TABLE public.v_purchase_balance TO service_role;

-- ACL: TABLE v_stock
GRANT ALL ON TABLE public.v_stock TO authenticated;
GRANT ALL ON TABLE public.v_stock TO service_role;

-- DEFAULT ACL: DEFAULT PRIVILEGES FOR SEQUENCES
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON SEQUENCES TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON SEQUENCES TO authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON SEQUENCES TO service_role;

-- DEFAULT ACL: DEFAULT PRIVILEGES FOR SEQUENCES
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON SEQUENCES TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON SEQUENCES TO anon;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON SEQUENCES TO authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON SEQUENCES TO service_role;

-- DEFAULT ACL: DEFAULT PRIVILEGES FOR FUNCTIONS
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON FUNCTIONS TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON FUNCTIONS TO authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON FUNCTIONS TO service_role;

-- DEFAULT ACL: DEFAULT PRIVILEGES FOR FUNCTIONS
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON FUNCTIONS TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON FUNCTIONS TO anon;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON FUNCTIONS TO authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON FUNCTIONS TO service_role;

-- DEFAULT ACL: DEFAULT PRIVILEGES FOR TABLES
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON TABLES TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON TABLES TO authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON TABLES TO service_role;

-- DEFAULT ACL: DEFAULT PRIVILEGES FOR TABLES
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON TABLES TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON TABLES TO anon;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON TABLES TO authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON TABLES TO service_role;

-- ======================================================================
-- Comentarios
-- ======================================================================

-- COMMENT: COLUMN organizations.signup_country
COMMENT ON COLUMN public.organizations.signup_country IS 'País (código ISO) detectado por la conexión al registrarse; solo para soporte y administración de la plataforma.';

-- COMMENT: COLUMN organizations.signup_city
COMMENT ON COLUMN public.organizations.signup_city IS 'Ciudad aproximada detectada por la conexión al registrarse; solo para soporte y administración de la plataforma.';

-- COMMENT: COLUMN organizations.uses_credit
COMMENT ON COLUMN public.organizations.uses_credit IS 'Ventas a crédito encendidas (null = según la respuesta del registro)';

-- ======================================================================
-- Otros
-- ======================================================================

-- RULE: v_order_balance _RETURN
CREATE OR REPLACE VIEW public.v_order_balance WITH (security_invoker='true') AS
 SELECT o.id,
    o.org_id,
    o.branch_id,
    o.customer_id,
    o.total_amount,
    o.currency,
    COALESCE(sum(public.installment_paid(i.id)), (0)::numeric) AS paid,
    (o.total_amount - COALESCE(sum(public.installment_paid(i.id)), (0)::numeric)) AS balance,
        CASE
            WHEN (COALESCE(sum(public.installment_paid(i.id)), (0)::numeric) = (0)::numeric) THEN 'unpaid'::text
            WHEN (COALESCE(sum(public.installment_paid(i.id)), (0)::numeric) >= o.total_amount) THEN 'paid'::text
            ELSE 'partial'::text
        END AS payment_status
   FROM (public.orders o
     LEFT JOIN public.installments i ON ((i.order_id = o.id)))
  WHERE (o.status = 'confirmed'::public.order_status)
  GROUP BY o.id;
