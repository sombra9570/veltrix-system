-- Núcleo: inventario, compras y proveedores
-- Generado desde la base de datos real por scripts/schema/dividir.py. No editar a mano:
-- los cambios se hacen con una migración nueva en supabase/migrations/.

-- ======================================================================
-- Tipos
-- ======================================================================

-- TYPE: purchase_status
CREATE TYPE public.purchase_status AS ENUM (
    'draft',
    'received',
    'cancelled'
);

-- TYPE: stock_movement_type
CREATE TYPE public.stock_movement_type AS ENUM (
    'initial',
    'purchase',
    'sale',
    'sale_return',
    'recipe_consumption',
    'work_order',
    'adjustment',
    'transfer_out',
    'transfer_in',
    'production'
);

-- ======================================================================
-- Tablas
-- ======================================================================

-- TABLE: stock_units
CREATE TABLE public.stock_units (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    warehouse_id uuid NOT NULL,
    product_id uuid NOT NULL,
    identifier text NOT NULL,
    status text DEFAULT 'in_stock'::text NOT NULL,
    cost numeric(14,2) DEFAULT 0 NOT NULL,
    received_at timestamp with time zone DEFAULT now() NOT NULL,
    received_by uuid,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    identifier2 text,
    condition text DEFAULT 'new'::text NOT NULL,
    color text,
    CONSTRAINT stock_units_condition_check CHECK ((condition = ANY (ARRAY['new'::text, 'refurbished'::text, 'used_a'::text, 'used_b'::text, 'used_c'::text]))),
    CONSTRAINT stock_units_cost_check CHECK ((cost >= (0)::numeric)),
    CONSTRAINT stock_units_status_check CHECK ((status = ANY (ARRAY['in_stock'::text, 'sold'::text])))
);

-- TABLE: inventory_evidence
CREATE TABLE public.inventory_evidence (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    kind text NOT NULL,
    condition text DEFAULT 'ok'::text NOT NULL,
    summary text,
    note text,
    photo_path text,
    created_by uuid DEFAULT auth.uid() NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT inventory_evidence_condition_check CHECK ((condition = ANY (ARRAY['ok'::text, 'damaged'::text, 'incomplete'::text, 'expired'::text, 'returned'::text]))),
    CONSTRAINT inventory_evidence_kind_check CHECK ((kind = ANY (ARRAY['in'::text, 'out'::text, 'adjust'::text, 'transfer'::text])))
);

-- TABLE: purchase_items
CREATE TABLE public.purchase_items (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    purchase_id uuid NOT NULL,
    product_id uuid NOT NULL,
    qty numeric(14,3) NOT NULL,
    unit_cost numeric(14,4) NOT NULL,
    line_total numeric(14,2) GENERATED ALWAYS AS (round((qty * unit_cost), 2)) STORED,
    CONSTRAINT purchase_items_qty_check CHECK ((qty > (0)::numeric)),
    CONSTRAINT purchase_items_unit_cost_check CHECK ((unit_cost >= (0)::numeric))
);

-- TABLE: purchases
CREATE TABLE public.purchases (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    supplier_id uuid NOT NULL,
    warehouse_id uuid NOT NULL,
    status public.purchase_status DEFAULT 'draft'::public.purchase_status NOT NULL,
    currency character(3) NOT NULL,
    total_amount numeric(14,2) DEFAULT 0 NOT NULL,
    supplier_doc_ref text,
    due_date date,
    received_at timestamp with time zone,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: stock_levels
CREATE TABLE public.stock_levels (
    org_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    warehouse_id uuid NOT NULL,
    product_id uuid NOT NULL,
    qty numeric(14,3) DEFAULT 0 NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: stock_lots
CREATE TABLE public.stock_lots (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    warehouse_id uuid NOT NULL,
    product_id uuid NOT NULL,
    qty_in numeric NOT NULL,
    qty_left numeric NOT NULL,
    unit_cost numeric DEFAULT 0 NOT NULL,
    expires_on date,
    received_at timestamp with time zone DEFAULT now() NOT NULL,
    lot_code text,
    blocked_at timestamp with time zone,
    blocked_by uuid,
    blocked_note text,
    CONSTRAINT stock_lots_blocked_note_check CHECK (((blocked_note IS NULL) OR (length(blocked_note) <= 200))),
    CONSTRAINT stock_lots_lot_code_check CHECK (((lot_code IS NULL) OR (length(lot_code) <= 40))),
    CONSTRAINT stock_lots_qty_in_check CHECK ((qty_in > (0)::numeric)),
    CONSTRAINT stock_lots_qty_left_check CHECK ((qty_left >= (0)::numeric)),
    CONSTRAINT stock_lots_unit_cost_check CHECK ((unit_cost >= (0)::numeric))
);

-- TABLE: stock_movements
CREATE TABLE public.stock_movements (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    warehouse_id uuid NOT NULL,
    product_id uuid NOT NULL,
    movement_type public.stock_movement_type NOT NULL,
    qty numeric(14,3) NOT NULL,
    unit_cost numeric(14,4) DEFAULT 0 NOT NULL,
    ref_table text,
    ref_id uuid,
    note text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT stock_movements_qty_check CHECK ((qty <> (0)::numeric))
);

-- TABLE: supplier_payments
CREATE TABLE public.supplier_payments (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    purchase_id uuid NOT NULL,
    account_id uuid NOT NULL,
    amount numeric(14,2) NOT NULL,
    currency character(3) NOT NULL,
    paid_at timestamp with time zone DEFAULT now() NOT NULL,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT supplier_payments_amount_check CHECK ((amount > (0)::numeric))
);

-- TABLE: suppliers
CREATE TABLE public.suppliers (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    name text NOT NULL,
    tax_id text,
    phone text,
    email text,
    payment_terms_days integer DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    deleted_at timestamp with time zone,
    CONSTRAINT suppliers_payment_terms_days_check CHECK ((payment_terms_days >= 0))
);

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

-- TABLE: warehouses
CREATE TABLE public.warehouses (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    name text NOT NULL,
    is_default boolean DEFAULT false NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    deleted_at timestamp with time zone
);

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
-- Restricciones e índices
-- ======================================================================

-- CONSTRAINT: inventory_evidence inventory_evidence_pkey
ALTER TABLE ONLY public.inventory_evidence
    ADD CONSTRAINT inventory_evidence_pkey PRIMARY KEY (id);

-- CONSTRAINT: purchase_items purchase_items_pkey
ALTER TABLE ONLY public.purchase_items
    ADD CONSTRAINT purchase_items_pkey PRIMARY KEY (id);

-- CONSTRAINT: purchases purchases_pkey
ALTER TABLE ONLY public.purchases
    ADD CONSTRAINT purchases_pkey PRIMARY KEY (id);

-- CONSTRAINT: stock_levels stock_levels_pkey
ALTER TABLE ONLY public.stock_levels
    ADD CONSTRAINT stock_levels_pkey PRIMARY KEY (warehouse_id, product_id);

-- CONSTRAINT: stock_lots stock_lots_pkey
ALTER TABLE ONLY public.stock_lots
    ADD CONSTRAINT stock_lots_pkey PRIMARY KEY (id);

-- CONSTRAINT: stock_movements stock_movements_pkey
ALTER TABLE ONLY public.stock_movements
    ADD CONSTRAINT stock_movements_pkey PRIMARY KEY (id);

-- CONSTRAINT: stock_units stock_units_pkey
ALTER TABLE ONLY public.stock_units
    ADD CONSTRAINT stock_units_pkey PRIMARY KEY (id);

-- CONSTRAINT: supplier_payments supplier_payments_pkey
ALTER TABLE ONLY public.supplier_payments
    ADD CONSTRAINT supplier_payments_pkey PRIMARY KEY (id);

-- CONSTRAINT: suppliers suppliers_pkey
ALTER TABLE ONLY public.suppliers
    ADD CONSTRAINT suppliers_pkey PRIMARY KEY (id);

-- CONSTRAINT: warehouses warehouses_org_id_branch_id_id_key
ALTER TABLE ONLY public.warehouses
    ADD CONSTRAINT warehouses_org_id_branch_id_id_key UNIQUE (org_id, branch_id, id);

-- CONSTRAINT: warehouses warehouses_pkey
ALTER TABLE ONLY public.warehouses
    ADD CONSTRAINT warehouses_pkey PRIMARY KEY (id);

-- INDEX: fk_purchases_created_by
CREATE INDEX fk_purchases_created_by ON public.purchases USING btree (created_by);

-- INDEX: fk_purchases_org_id_branch_id_warehouse_id
CREATE INDEX fk_purchases_org_id_branch_id_warehouse_id ON public.purchases USING btree (org_id, branch_id, warehouse_id);

-- INDEX: fk_purchases_org_id_company_id_branch_id
CREATE INDEX fk_purchases_org_id_company_id_branch_id ON public.purchases USING btree (org_id, company_id, branch_id);

-- INDEX: fk_purchases_supplier_id
CREATE INDEX fk_purchases_supplier_id ON public.purchases USING btree (supplier_id);

-- INDEX: fk_supplier_payments_account_id
CREATE INDEX fk_supplier_payments_account_id ON public.supplier_payments USING btree (account_id);

-- INDEX: fk_supplier_payments_created_by
CREATE INDEX fk_supplier_payments_created_by ON public.supplier_payments USING btree (created_by);

-- INDEX: fk_supplier_payments_org_id_company_id_branch_id
CREATE INDEX fk_supplier_payments_org_id_company_id_branch_id ON public.supplier_payments USING btree (org_id, company_id, branch_id);

-- INDEX: fk_supplier_payments_purchase_id
CREATE INDEX fk_supplier_payments_purchase_id ON public.supplier_payments USING btree (purchase_id);

-- INDEX: fk_suppliers_org_id_company_id
CREATE INDEX fk_suppliers_org_id_company_id ON public.suppliers USING btree (org_id, company_id);

-- INDEX: fk_warehouses_org_id_company_id_branch_id
CREATE INDEX fk_warehouses_org_id_company_id_branch_id ON public.warehouses USING btree (org_id, company_id, branch_id);

-- INDEX: inventory_evidence_branch_idx
CREATE INDEX inventory_evidence_branch_idx ON public.inventory_evidence USING btree (branch_id, created_at DESC);

-- INDEX: one_default_warehouse
CREATE UNIQUE INDEX one_default_warehouse ON public.warehouses USING btree (branch_id) WHERE (is_default AND (deleted_at IS NULL));

-- INDEX: purchase_items_product_idx
CREATE INDEX purchase_items_product_idx ON public.purchase_items USING btree (product_id);

-- INDEX: purchase_items_purchase_idx
CREATE INDEX purchase_items_purchase_idx ON public.purchase_items USING btree (purchase_id);

-- INDEX: stock_levels_product_idx
CREATE INDEX stock_levels_product_idx ON public.stock_levels USING btree (product_id);

-- INDEX: stock_lots_company
CREATE INDEX stock_lots_company ON public.stock_lots USING btree (company_id);

-- INDEX: stock_lots_pick
CREATE INDEX stock_lots_pick ON public.stock_lots USING btree (warehouse_id, product_id, expires_on, received_at) WHERE (qty_left > (0)::numeric);

-- INDEX: stock_lots_product_idx
CREATE INDEX stock_lots_product_idx ON public.stock_lots USING btree (product_id);

-- INDEX: stock_mov_wh_idx
CREATE INDEX stock_mov_wh_idx ON public.stock_movements USING btree (org_id, branch_id, warehouse_id);

-- INDEX: stock_movements_product
CREATE INDEX stock_movements_product ON public.stock_movements USING btree (product_id, created_at);

-- INDEX: stock_movements_ref
CREATE INDEX stock_movements_ref ON public.stock_movements USING btree (ref_table, ref_id);

-- INDEX: stock_units_branch
CREATE INDEX stock_units_branch ON public.stock_units USING btree (branch_id, received_at DESC);

-- INDEX: stock_units_identifier
CREATE UNIQUE INDEX stock_units_identifier ON public.stock_units USING btree (company_id, identifier);

-- INDEX: stock_units_identifier2
CREATE UNIQUE INDEX stock_units_identifier2 ON public.stock_units USING btree (company_id, identifier2) WHERE (identifier2 IS NOT NULL);

-- INDEX: stock_units_in_stock
CREATE INDEX stock_units_in_stock ON public.stock_units USING btree (warehouse_id, product_id) WHERE (status = 'in_stock'::text);

-- FK CONSTRAINT: inventory_evidence inventory_evidence_branch_id_fkey
ALTER TABLE ONLY public.inventory_evidence
    ADD CONSTRAINT inventory_evidence_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: purchase_items purchase_items_product_id_fkey
ALTER TABLE ONLY public.purchase_items
    ADD CONSTRAINT purchase_items_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.products(id);

-- FK CONSTRAINT: purchase_items purchase_items_purchase_id_fkey
ALTER TABLE ONLY public.purchase_items
    ADD CONSTRAINT purchase_items_purchase_id_fkey FOREIGN KEY (purchase_id) REFERENCES public.purchases(id) ON DELETE CASCADE;

-- FK CONSTRAINT: purchases purchases_created_by_fkey
ALTER TABLE ONLY public.purchases
    ADD CONSTRAINT purchases_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: purchases purchases_org_id_branch_id_warehouse_id_fkey
ALTER TABLE ONLY public.purchases
    ADD CONSTRAINT purchases_org_id_branch_id_warehouse_id_fkey FOREIGN KEY (org_id, branch_id, warehouse_id) REFERENCES public.warehouses(org_id, branch_id, id);

-- FK CONSTRAINT: purchases purchases_org_id_company_id_branch_id_fkey
ALTER TABLE ONLY public.purchases
    ADD CONSTRAINT purchases_org_id_company_id_branch_id_fkey FOREIGN KEY (org_id, company_id, branch_id) REFERENCES public.branches(org_id, company_id, id);

-- FK CONSTRAINT: purchases purchases_supplier_id_fkey
ALTER TABLE ONLY public.purchases
    ADD CONSTRAINT purchases_supplier_id_fkey FOREIGN KEY (supplier_id) REFERENCES public.suppliers(id);

-- FK CONSTRAINT: stock_levels stock_levels_product_id_fkey
ALTER TABLE ONLY public.stock_levels
    ADD CONSTRAINT stock_levels_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.products(id);

-- FK CONSTRAINT: stock_levels stock_levels_warehouse_id_fkey
ALTER TABLE ONLY public.stock_levels
    ADD CONSTRAINT stock_levels_warehouse_id_fkey FOREIGN KEY (warehouse_id) REFERENCES public.warehouses(id);

-- FK CONSTRAINT: stock_lots stock_lots_product_id_fkey
ALTER TABLE ONLY public.stock_lots
    ADD CONSTRAINT stock_lots_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.products(id);

-- FK CONSTRAINT: stock_movements stock_movements_org_id_branch_id_warehouse_id_fkey
ALTER TABLE ONLY public.stock_movements
    ADD CONSTRAINT stock_movements_org_id_branch_id_warehouse_id_fkey FOREIGN KEY (org_id, branch_id, warehouse_id) REFERENCES public.warehouses(org_id, branch_id, id);

-- FK CONSTRAINT: stock_movements stock_movements_product_id_fkey
ALTER TABLE ONLY public.stock_movements
    ADD CONSTRAINT stock_movements_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.products(id);

-- FK CONSTRAINT: stock_units stock_units_branch_id_fkey
ALTER TABLE ONLY public.stock_units
    ADD CONSTRAINT stock_units_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: stock_units stock_units_company_id_fkey
ALTER TABLE ONLY public.stock_units
    ADD CONSTRAINT stock_units_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id);

-- FK CONSTRAINT: stock_units stock_units_org_id_fkey
ALTER TABLE ONLY public.stock_units
    ADD CONSTRAINT stock_units_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id);

-- FK CONSTRAINT: stock_units stock_units_product_id_fkey
ALTER TABLE ONLY public.stock_units
    ADD CONSTRAINT stock_units_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.products(id);

-- FK CONSTRAINT: stock_units stock_units_received_by_fkey
ALTER TABLE ONLY public.stock_units
    ADD CONSTRAINT stock_units_received_by_fkey FOREIGN KEY (received_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: stock_units stock_units_warehouse_id_fkey
ALTER TABLE ONLY public.stock_units
    ADD CONSTRAINT stock_units_warehouse_id_fkey FOREIGN KEY (warehouse_id) REFERENCES public.warehouses(id);

-- FK CONSTRAINT: supplier_payments supplier_payments_account_id_fkey
ALTER TABLE ONLY public.supplier_payments
    ADD CONSTRAINT supplier_payments_account_id_fkey FOREIGN KEY (account_id) REFERENCES public.financial_accounts(id);

-- FK CONSTRAINT: supplier_payments supplier_payments_created_by_fkey
ALTER TABLE ONLY public.supplier_payments
    ADD CONSTRAINT supplier_payments_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: supplier_payments supplier_payments_org_id_company_id_branch_id_fkey
ALTER TABLE ONLY public.supplier_payments
    ADD CONSTRAINT supplier_payments_org_id_company_id_branch_id_fkey FOREIGN KEY (org_id, company_id, branch_id) REFERENCES public.branches(org_id, company_id, id);

-- FK CONSTRAINT: supplier_payments supplier_payments_purchase_id_fkey
ALTER TABLE ONLY public.supplier_payments
    ADD CONSTRAINT supplier_payments_purchase_id_fkey FOREIGN KEY (purchase_id) REFERENCES public.purchases(id);

-- FK CONSTRAINT: suppliers suppliers_org_id_company_id_fkey
ALTER TABLE ONLY public.suppliers
    ADD CONSTRAINT suppliers_org_id_company_id_fkey FOREIGN KEY (org_id, company_id) REFERENCES public.companies(org_id, id);

-- FK CONSTRAINT: warehouses warehouses_org_id_company_id_branch_id_fkey
ALTER TABLE ONLY public.warehouses
    ADD CONSTRAINT warehouses_org_id_company_id_branch_id_fkey FOREIGN KEY (org_id, company_id, branch_id) REFERENCES public.branches(org_id, company_id, id);

-- ======================================================================
-- Funciones
-- ======================================================================

-- FUNCTION: _inv_overview_full(uuid)
CREATE FUNCTION public._inv_overview_full(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_wh uuid; v_cur char(3);
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_view_stock(b.id) then raise exception 'Sin permiso'; end if;
  select base_currency into v_cur from companies where id = b.company_id;
  v_wh := default_warehouse(b.id);

  return (
    with items as (
      select p.id, p.name, p.sku, p.unit, p.product_type, p.cost, p.unit_price, p.min_stock,
             coalesce((select s.qty from stock_levels s where s.warehouse_id = v_wh and s.product_id = p.id), 0) as qty
        from products p
       where p.company_id = b.company_id and p.deleted_at is null and p.is_active and p.track_stock
         and p.product_type in ('good', 'ingredient')
    )
    select jsonb_build_object(
      'currency', v_cur,
      'purchasing', org_has_module(b.org_id, 'purchasing'),
      'summary', jsonb_build_object(
        'products', (select count(*) from items),
        'value', (select coalesce(round(sum(greatest(qty, 0) * cost), 2), 0) from items),
        'retail_value', (select coalesce(round(sum(greatest(qty, 0) * unit_price), 2), 0) from items),
        'low', (select count(*) from items where qty > 0 and qty <= min_stock),
        'out', (select count(*) from items where qty <= 0)),
      'items', (select coalesce(jsonb_agg(jsonb_build_object(
                  'id', id, 'name', name, 'sku', sku, 'unit', unit, 'type', product_type, 'qty', qty,
                  'min', min_stock, 'cost', cost, 'price', unit_price,
                  'value', round(greatest(qty, 0) * cost, 2))
                  order by (qty <= min_stock) desc, name), '[]'::jsonb) from items),
      'untracked', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name) order by p.name), '[]'::jsonb)
                      from products p
                     where p.company_id = b.company_id and p.deleted_at is null and p.is_active
                       and not p.track_stock and p.product_type in ('good', 'ingredient')),
      'suppliers', (select coalesce(jsonb_agg(jsonb_build_object(
                      'id', s.id, 'name', s.name, 'phone', s.phone, 'email', s.email, 'tax_id', s.tax_id,
                      'terms', s.payment_terms_days) order by s.name), '[]'::jsonb)
                      from suppliers s where s.company_id = b.company_id and s.deleted_at is null)
    )
  );
end $$;

-- FUNCTION: adjust_stock(uuid, uuid, numeric, text)
CREATE FUNCTION public.adjust_stock(p_warehouse uuid, p_product uuid, p_counted numeric, p_note text) RETURNS numeric
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w warehouses%rowtype; v_cur numeric; v_cost numeric;
begin
  select * into w from warehouses where id = p_warehouse;
  if not (is_branch_manager(w.branch_id) or has_branch_role(w.branch_id, '{storekeeper}')) then
    raise exception 'Sin permiso para ajustar inventario';
  end if; if not has_perm('inv.adjust', w.branch_id) then raise exception 'PERM_DENIED'; end if;
  if coalesce(trim(p_note), '') = '' then raise exception 'Indique el motivo del ajuste'; end if;
  select coalesce((select qty from stock_levels where warehouse_id = p_warehouse and product_id = p_product), 0) into v_cur;
  select cost into v_cost from products where id = p_product;
  perform post_stock(w.branch_id, p_warehouse, p_product, p_counted - v_cur, 'adjustment', v_cost, null, null, p_note);
  return p_counted - v_cur;
end $$;

-- FUNCTION: apply_order_stock(uuid, uuid, uuid, text, integer)
CREATE FUNCTION public.apply_order_stock(p_order uuid, p_branch uuid, p_warehouse uuid, p_type text, p_sign integer) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_wh uuid := coalesce(p_warehouse, default_warehouse(p_branch)); it record; rc record;
        v_type stock_movement_type;
begin
  v_type := case when p_sign < 0 then 'sale_return'
                 when p_type = 'work_order' then 'work_order' else 'sale' end;
  -- Venta anulada o devuelta: sus equipos (IMEI) vuelven al inventario
  if p_sign < 0 then
    update stock_units u set status = 'in_stock', updated_at = now()
      from sale_units s where s.unit_id = u.id and s.order_id = p_order and s.returned_at is null and u.status = 'sold';
    update sale_units set returned_at = now() where order_id = p_order and returned_at is null;
  end if;
  for it in
    select oi.product_id, oi.qty * coalesce(oi.pack_units, 1) as qty, p.track_stock, p.cost
      from order_items oi join products p on p.id = oi.product_id
     where oi.order_id = p_order and oi.kitchen_status is distinct from 'cancelled'
  loop
    if it.track_stock then
      if v_wh is null then raise exception 'La sucursal no tiene almacén por defecto'; end if;
      perform post_stock(p_branch, v_wh, it.product_id, -it.qty * p_sign, v_type, it.cost, 'orders', p_order);
    end if;
    for rc in
      select r.ingredient_id, r.qty, p2.track_stock, p2.cost
        from recipes r join products p2 on p2.id = r.ingredient_id
       where r.product_id = it.product_id
    loop
      if rc.track_stock then
        if v_wh is null then raise exception 'La sucursal no tiene almacén por defecto'; end if;
        perform post_stock(p_branch, v_wh, rc.ingredient_id, -it.qty * rc.qty * p_sign,
                           case when p_sign < 0 then 'sale_return' else 'recipe_consumption' end::stock_movement_type,
                           rc.cost, 'orders', p_order);
      end if;
    end loop;
  end loop;
end $$;

-- FUNCTION: apply_stock_level()
CREATE FUNCTION public.apply_stock_level() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_qty numeric; v_allow boolean; v_name text;
begin
  insert into stock_levels (org_id, branch_id, warehouse_id, product_id, qty)
  values (new.org_id, new.branch_id, new.warehouse_id, new.product_id, new.qty)
  on conflict (warehouse_id, product_id)
  do update set qty = stock_levels.qty + excluded.qty, updated_at = now()
  returning qty into v_qty;

  select allow_negative_stock into v_allow from branches where id = new.branch_id;
  if v_qty < 0 and not v_allow then
    select name into v_name from products where id = new.product_id;
    raise exception 'Stock insuficiente de "%" (quedaría en %)', v_name, v_qty;
  end if;
  return new;
end $$;

-- FUNCTION: can_access_inventory_file(text)
CREATE FUNCTION public.can_access_inventory_file(p_name text) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (select 1 from branches b where b.id::text = split_part(p_name, '/', 2) and b.org_id::text = split_part(p_name, '/', 1)
                  and b.deleted_at is null and (can_stock(b.id) or branch_reader(b.id)));
$$;

-- FUNCTION: can_stock(uuid)
CREATE FUNCTION public.can_stock(p_branch uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select is_branch_manager(p_branch) or has_branch_role(p_branch, '{storekeeper}');
$$;

-- FUNCTION: can_view_stock(uuid)
CREATE FUNCTION public.can_view_stock(p_branch uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select can_stock(p_branch) or has_branch_role(p_branch, '{accountant}');
$$;

-- FUNCTION: default_warehouse(uuid)
CREATE FUNCTION public.default_warehouse(p_branch uuid) RETURNS uuid
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select id from warehouses where branch_id = p_branch and is_default and is_active and deleted_at is null;
$$;

-- FUNCTION: ensure_default_warehouse(uuid)
CREATE FUNCTION public.ensure_default_warehouse(p_branch uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_id uuid; b branches%rowtype;
begin
  v_id := default_warehouse(p_branch);
  if v_id is not null then return v_id; end if;
  select * into b from branches where id = p_branch;
  if not found then raise exception 'Sucursal inexistente'; end if;
  insert into warehouses (org_id, company_id, branch_id, name, is_default)
  values (b.org_id, b.company_id, b.id, 'Almacén principal', true)
  returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: inv_adjust(uuid, uuid, numeric, text)
CREATE FUNCTION public.inv_adjust(p_branch uuid, p_product uuid, p_counted numeric, p_note text) RETURNS numeric
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_stock(b.id) then raise exception 'Sin permiso'; end if; if not has_perm('inv.adjust', b.id) then raise exception 'PERM_DENIED'; end if;
  if p_counted is null or p_counted < 0 then raise exception 'Cantidad inválida'; end if;
  if not exists (select 1 from products where id = p_product and company_id = b.company_id and track_stock) then
    raise exception 'Este producto no controla stock';
  end if;
  return adjust_stock(ensure_default_warehouse(b.id), p_product, p_counted, left(trim(coalesce(p_note, '')), 200));
end $$;

-- FUNCTION: inv_count(uuid, jsonb, text)
CREATE FUNCTION public.inv_count(p_branch uuid, p_items jsonb, p_note text) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; it jsonb; v_wh uuid; v_have numeric; v_new numeric; v_pid uuid; n int := 0;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_stock(b.id) then raise exception 'Sin permiso'; end if;
  if not has_perm('inv.adjust', b.id) then raise exception 'PERM_DENIED'; end if;
  if coalesce(trim(p_note), '') = '' then raise exception 'Indique el motivo del ajuste'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'Agregue productos'; end if;
  if jsonb_array_length(p_items) > 500 then raise exception 'Demasiados ítems'; end if;
  v_wh := ensure_default_warehouse(b.id);
  for it in select * from jsonb_array_elements(p_items) loop
    v_pid := (it->>'product_id')::uuid; v_new := (it->>'counted')::numeric;
    if v_new is null or v_new < 0 then raise exception 'Cantidad inválida'; end if;
    if not exists (select 1 from products where id = v_pid and company_id = b.company_id and track_stock and deleted_at is null) then
      raise exception 'Este producto no controla stock';
    end if;
    select coalesce((select qty from stock_levels where warehouse_id = v_wh and product_id = v_pid), 0) into v_have;
    if v_new <> v_have then
      perform adjust_stock(v_wh, v_pid, v_new, left(trim(p_note), 200));
      n := n + 1;
    end if;
  end loop;
  return n;
end $$;

-- FUNCTION: inv_evidence_add(uuid, text, text, text, text, text)
CREATE FUNCTION public.inv_evidence_add(p_branch uuid, p_kind text, p_condition text, p_summary text, p_note text, p_photo text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_id uuid;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_stock(b.id) then raise exception 'Sin permiso'; end if;
  if p_photo is not null and split_part(p_photo, '/', 2) <> b.id::text then raise exception 'Ruta inválida'; end if;
  insert into inventory_evidence (org_id, company_id, branch_id, kind, condition, summary, note, photo_path)
  values (b.org_id, b.company_id, b.id, p_kind, coalesce(nullif(p_condition, ''), 'ok'),
          nullif(left(trim(coalesce(p_summary, '')), 300), ''), nullif(left(trim(coalesce(p_note, '')), 500), ''), p_photo)
  returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: inv_evidence_list(uuid)
CREATE FUNCTION public.inv_evidence_list(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not (can_stock(p_branch) or branch_reader(p_branch)) then raise exception 'Sin permiso'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'at', e.created_at, 'kind', e.kind, 'condition', e.condition,
           'summary', e.summary, 'note', e.note, 'photo', e.photo_path, 'by', p.full_name) order by e.created_at desc)
    from (select * from inventory_evidence where branch_id = p_branch order by created_at desc limit 100) e
    left join profiles p on p.id = e.created_by), '[]'::jsonb);
end $$;

-- FUNCTION: inv_lot_block(uuid, boolean, text)
CREATE FUNCTION public.inv_lot_block(p_lot uuid, p_block boolean, p_note text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare l stock_lots%rowtype; v_note text := nullif(left(trim(coalesce(p_note, '')), 200), '');
begin
  select * into l from stock_lots where id = p_lot for update;
  if not found then raise exception 'Lote inexistente'; end if;
  if not can_stock(l.branch_id) or not has_perm('inv.lot_block', l.branch_id) then raise exception 'PERM_DENIED'; end if;
  if p_block and v_note is null then raise exception 'LOT_BLOCK_REASON'; end if;
  if p_block then
    update stock_lots set blocked_at = now(), blocked_by = auth.uid(), blocked_note = v_note where id = l.id;
  else
    update stock_lots set blocked_at = null, blocked_by = null, blocked_note = null where id = l.id;
  end if;
  insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, old_data, new_data)
  values (l.org_id, l.branch_id, 'stock_lots', l.id, case when p_block then 'lot_block' else 'lot_release' end, auth.uid(),
          jsonb_build_object('blocked', l.blocked_at is not null, 'note', l.blocked_note),
          jsonb_build_object('blocked', p_block, 'note', v_note, 'lot', l.lot_code, 'qty', l.qty_left));
end $$;

-- FUNCTION: inv_lots_list(uuid)
CREATE FUNCTION public.inv_lots_list(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_cost boolean;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_stock(b.id) then raise exception 'Sin permiso'; end if;
  v_cost := has_perm('inv.see_cost', b.id);
  return coalesce((
    select jsonb_agg(x order by (x->>'expires_on') nulls last, x->>'received_at')
      from (
        select jsonb_build_object('id', l.id, 'product', p.name, 'unit', p.unit, 'qty', l.qty_left,
                 'cost', case when v_cost then l.unit_cost end, 'expires_on', l.expires_on, 'received_at', l.received_at,
                 'lot', l.lot_code, 'blocked', l.blocked_at is not null, 'blocked_note', l.blocked_note) x
          from stock_lots l join products p on p.id = l.product_id
         where l.branch_id = b.id and l.qty_left > 0
         limit 500
      ) s
  ), '[]'::jsonb);
end $$;

-- FUNCTION: inv_movements(uuid, uuid)
CREATE FUNCTION public.inv_movements(p_branch uuid, p_product uuid DEFAULT NULL::uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not can_view_stock(p_branch) then raise exception 'Sin permiso'; end if;
  return (select coalesce(jsonb_agg(x order by x->>'at' desc), '[]'::jsonb) from (
    select jsonb_build_object('at', m.created_at, 'product', p.name, 'unit', p.unit, 'type', m.movement_type,
             'qty', m.qty, 'cost', m.unit_cost, 'by', pr.full_name, 'note', m.note) as x
      from stock_movements m
      join products p on p.id = m.product_id
      left join profiles pr on pr.id = m.created_by
     where m.branch_id = p_branch and (p_product is null or m.product_id = p_product)
     order by m.created_at desc limit 200) t);
end $$;

-- FUNCTION: inv_out(uuid, uuid, numeric, text, text)
CREATE FUNCTION public.inv_out(p_branch uuid, p_product uuid, p_qty numeric, p_reason text, p_kind text DEFAULT 'other'::text) RETURNS numeric
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_wh uuid; v_have numeric; v_cost numeric;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_stock(b.id) then raise exception 'Sin permiso'; end if; if not has_perm('inv.out_' || case when p_kind in ('waste','damaged','expired','internal','supplier_return') then p_kind else 'other' end, b.id) then raise exception 'PERM_DENIED'; end if;
  if p_qty is null or p_qty <= 0 then raise exception 'Cantidad inválida'; end if;
  if coalesce(trim(p_reason), '') = '' then raise exception 'Indique el motivo de la salida'; end if;
  v_wh := ensure_default_warehouse(b.id);
  select coalesce((select qty from stock_levels where warehouse_id = v_wh and product_id = p_product), 0) into v_have;
  if p_qty > v_have then raise exception 'No hay suficiente stock'; end if;
  select cost into v_cost from products where id = p_product and company_id = b.company_id and deleted_at is null;
  if not found then raise exception 'Producto inválido'; end if;
  perform set_config('veltrix.lot_bad_first', case when p_kind in ('expired', 'supplier_return') then '1' else '' end, true);
  perform post_stock(b.id, v_wh, p_product, -p_qty, 'adjustment', v_cost, 'stock_out', null, left(trim(p_reason), 200));
  perform set_config('veltrix.lot_bad_first', '', true);
  return v_have - p_qty;
end $$;

-- FUNCTION: inv_overview(uuid)
CREATE FUNCTION public.inv_overview(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r jsonb;
begin
  r := _inv_overview_full(p_branch);
  if not has_perm('inv.see_cost', p_branch) then
    r := jsonb_set(r, '{summary}', (r->'summary') - 'value');
    r := jsonb_set(r, '{items}', coalesce((select jsonb_agg(e - array['cost', 'value'] order by i)
            from jsonb_array_elements(r->'items') with ordinality t(e, i)), '[]'::jsonb));
    r := r || jsonb_build_object('hide_cost', true);
  end if;
  r := jsonb_set(r, '{items}', coalesce((select jsonb_agg(e || jsonb_build_object('model', p.model, 'size', p.size, 'color', p.color, 'photo_path', p.photo_path, 'org_id', p.org_id, 'company_id', p.company_id) order by i)
            from jsonb_array_elements(r->'items') with ordinality t(e, i) left join products p on p.id = (e->>'id')::uuid), '[]'::jsonb));
  r := r || jsonb_build_object('can_photo', has_perm('inv.photo', p_branch));
  return r;
end $$;

-- FUNCTION: inv_perishable(text)
CREATE FUNCTION public.inv_perishable(p_cat text) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select p_cat in ('grocery','pharmacy','bakery','restaurant','fast_food') and 'inventory' = any(category_modules(p_cat));
$$;

-- FUNCTION: inv_purchases(uuid)
CREATE FUNCTION public.inv_purchases(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not can_view_stock(p_branch) then raise exception 'Sin permiso'; end if;
  return (select coalesce(jsonb_agg(x order by x->>'at' desc), '[]'::jsonb) from (
    select jsonb_build_object('id', pu.id, 'at', coalesce(pu.received_at, pu.created_at), 'supplier', s.name,
             'total', pu.total_amount, 'doc', pu.supplier_doc_ref, 'due', pu.due_date, 'status', pu.status,
             'items', (select count(*) from purchase_items i where i.purchase_id = pu.id),
             'paid', coalesce((select sum(amount) from supplier_payments sp where sp.purchase_id = pu.id), 0)) as x
      from purchases pu join suppliers s on s.id = pu.supplier_id
     where pu.branch_id = p_branch
     order by pu.created_at desc limit 50) t);
end $$;

-- FUNCTION: inv_receive(uuid, uuid, jsonb, text, integer)
CREATE FUNCTION public.inv_receive(p_branch uuid, p_supplier uuid, p_items jsonb, p_doc_ref text DEFAULT NULL::text, p_due_days integer DEFAULT NULL::integer) RETURNS numeric
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not exists (select 1 from branches where id = p_branch and deleted_at is null) or not can_stock(p_branch) then raise exception 'Sin permiso'; end if;
  if not has_perm(case when p_supplier is null then 'inv.receive' else 'inv.purchase' end, p_branch) then raise exception 'PERM_DENIED'; end if;
  return _stock_receive(p_branch, p_supplier, p_items, p_doc_ref, p_due_days);
end $$;

-- FUNCTION: inv_set_min(uuid, numeric)
CREATE FUNCTION public.inv_set_min(p_product uuid, p_min numeric) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_company uuid;
begin
  select company_id into v_company from products where id = p_product and deleted_at is null;
  if v_company is null or not can_manage_catalog(v_company) then raise exception 'Sin permiso'; end if;
  if p_min is null or p_min < 0 then raise exception 'Cantidad inválida'; end if;
  update products set min_stock = p_min, updated_at = now() where id = p_product;
end $$;

-- FUNCTION: inv_settings(uuid)
CREATE FUNCTION public.inv_settings(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; c companies%rowtype;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_stock(b.id) then raise exception 'Sin permiso'; end if;
  select * into c from companies where id = b.company_id;
  return jsonb_build_object('costing', c.inv_costing, 'lots', c.inv_lots, 'can_edit', is_org_owner(b.org_id));
end $$;

-- FUNCTION: inv_settings_set(uuid, text, boolean)
CREATE FUNCTION public.inv_settings_set(p_branch uuid, p_costing text, p_lots boolean) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; c companies%rowtype; v_old boolean; v_new boolean;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not is_org_owner(b.org_id) then raise exception 'PERM_DENIED'; end if;
  if p_costing not in ('avg', 'fifo', 'last') or p_lots is null then raise exception 'Formato inválido'; end if;
  select * into c from companies where id = b.company_id for update;
  v_old := c.inv_costing = 'fifo' or c.inv_lots;
  v_new := p_costing = 'fifo' or p_lots;
  update companies set inv_costing = p_costing, inv_lots = p_lots, updated_at = now() where id = c.id;
  if v_new and not v_old then
    insert into stock_lots (org_id, company_id, branch_id, warehouse_id, product_id, qty_in, qty_left, unit_cost)
    select sl.org_id, c.id, sl.branch_id, sl.warehouse_id, sl.product_id, sl.qty, sl.qty, coalesce(p.cost, 0)
      from stock_levels sl
      join warehouses w on w.id = sl.warehouse_id and w.company_id = c.id
      join products p on p.id = sl.product_id
     where sl.qty > 0;
  elsif v_old and not v_new then
    delete from stock_lots where company_id = c.id;
  end if;
  return jsonb_build_object('costing', p_costing, 'lots', p_lots, 'can_edit', true);
end $$;

-- FUNCTION: inv_transfer(uuid, uuid, jsonb, text)
CREATE FUNCTION public.inv_transfer(p_from_branch uuid, p_to_branch uuid, p_items jsonb, p_note text DEFAULT NULL::text) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare wa uuid; wb uuid; it jsonb; n int := 0; v_qty numeric;
begin
  if not can_stock(p_from_branch) or not has_perm('inv.transfer', p_from_branch) then raise exception 'Sin permiso'; end if;
  if not exists (select 1 from jsonb_array_elements(inv_transfer_targets(p_from_branch)) e where (e->>'id')::uuid = p_to_branch) then
    raise exception 'TRANSFER_TARGET';
  end if;
  select id into wa from warehouses where branch_id = p_from_branch and is_active and deleted_at is null order by is_default desc, created_at limit 1;
  select id into wb from warehouses where branch_id = p_to_branch and is_active and deleted_at is null order by is_default desc, created_at limit 1;
  if wa is null or wb is null then raise exception 'TRANSFER_TARGET'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'Transferencia inválida'; end if;
  for it in select * from jsonb_array_elements(p_items) loop
    v_qty := (it->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 then raise exception 'Transferencia inválida'; end if;
    perform transfer_stock(wa, wb, (it->>'product_id')::uuid, v_qty, nullif(left(trim(coalesce(p_note, '')), 200), ''));
    n := n + 1;
  end loop;
  return n;
end $$;

-- FUNCTION: inv_transfer_targets(uuid)
CREATE FUNCTION public.inv_transfer_targets(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare src record;
begin
  if not can_stock(p_branch) then raise exception 'Sin permiso'; end if;
  select b.org_id, b.company_id, c.base_currency into src
    from branches b join companies c on c.id = b.company_id where b.id = p_branch;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'company', c.legal_name)
                                    order by c.legal_name, b.code), '[]'::jsonb)
            from branches b join companies c on c.id = b.company_id
           where b.org_id = src.org_id and b.id <> p_branch
             and b.deleted_at is null and b.is_active and c.deleted_at is null
             and c.base_currency = src.base_currency
             and (is_org_owner(src.org_id) or b.company_id = src.company_id)
             and exists (select 1 from warehouses w where w.branch_id = b.id and w.is_active and w.deleted_at is null));
end $$;

-- FUNCTION: pay_supplier(uuid, uuid, numeric)
CREATE FUNCTION public.pay_supplier(p_purchase uuid, p_account uuid, p_amount numeric) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare pu purchases%rowtype; v_paid numeric; v_id uuid; a financial_accounts%rowtype;
begin
  select * into pu from purchases where id = p_purchase for update;
  if not found or pu.status <> 'received' then raise exception 'Solo se pagan compras recibidas'; end if;
  if not (is_branch_manager(pu.branch_id) or has_branch_role(pu.branch_id, '{accountant}')) then
    raise exception 'Sin permiso para pagar proveedores';
  end if;
  select * into a from financial_accounts where id = p_account and company_id = pu.company_id and is_active;
  if not found then raise exception 'Cuenta de pago inválida'; end if;
  if a.currency <> pu.currency then raise exception 'La cuenta está en otra moneda'; end if;
  select coalesce(sum(amount), 0) into v_paid from supplier_payments where purchase_id = pu.id;
  if p_amount is null or p_amount <= 0 or v_paid + p_amount > pu.total_amount then
    raise exception 'El pago excede el saldo (% pendiente)', pu.total_amount - v_paid;
  end if;
  insert into supplier_payments (branch_id, purchase_id, account_id, amount, currency, created_by)
  values (pu.branch_id, pu.id, p_account, p_amount, pu.currency, auth.uid()) returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: post_stock(uuid, uuid, uuid, numeric, public.stock_movement_type, numeric, text, uuid, text)
CREATE FUNCTION public.post_stock(p_branch uuid, p_warehouse uuid, p_product uuid, p_qty numeric, p_type public.stock_movement_type, p_cost numeric, p_ref_table text DEFAULT NULL::text, p_ref_id uuid DEFAULT NULL::uuid, p_note text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if p_qty = 0 then return; end if;
  insert into stock_movements (branch_id, warehouse_id, product_id, movement_type, qty, unit_cost,
                               ref_table, ref_id, note, created_by)
  values (p_branch, p_warehouse, p_product, p_type, p_qty, coalesce(p_cost, 0),
          p_ref_table, p_ref_id, p_note, auth.uid());
end $$;

-- FUNCTION: receive_purchase(uuid)
CREATE FUNCTION public.receive_purchase(p_purchase uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_branch uuid;
begin
  select branch_id into v_branch from purchases where id = p_purchase;
  if v_branch is null then raise exception 'Compra inexistente o ya recibida'; end if;
  if not (is_branch_manager(v_branch) or has_branch_role(v_branch, '{storekeeper}')) then
    raise exception 'Sin permiso para recibir mercadería';
  end if;
  perform _receive_purchase(p_purchase);
end $$;

-- FUNCTION: save_supplier(uuid, uuid, text, text, text, text, integer)
CREATE FUNCTION public.save_supplier(p_id uuid, p_company uuid, p_name text, p_phone text DEFAULT NULL::text, p_email text DEFAULT NULL::text, p_tax_id text DEFAULT NULL::text, p_terms integer DEFAULT 0) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c companies%rowtype; v_id uuid; v_name text := trim(coalesce(p_name, ''));
begin
  select * into c from companies where id = p_company and deleted_at is null;
  if not found or not can_manage_catalog(c.id) then raise exception 'Sin permiso'; end if;
  if v_name = '' or length(v_name) > 120 then raise exception 'Indique el nombre'; end if;
  if coalesce(p_terms, 0) not between 0 and 365 then raise exception 'Plazo inválido'; end if;
  if p_id is null then
    insert into suppliers (org_id, company_id, name, phone, email, tax_id, payment_terms_days)
    values (c.org_id, c.id, v_name, nullif(trim(coalesce(p_phone, '')), ''), nullif(trim(coalesce(p_email, '')), ''),
            nullif(trim(coalesce(p_tax_id, '')), ''), coalesce(p_terms, 0))
    returning id into v_id;
  else
    update suppliers set name = v_name, phone = nullif(trim(coalesce(p_phone, '')), ''),
           email = nullif(trim(coalesce(p_email, '')), ''), tax_id = nullif(trim(coalesce(p_tax_id, '')), ''),
           payment_terms_days = coalesce(p_terms, 0), updated_at = now()
     where id = p_id and company_id = c.id and deleted_at is null returning id into v_id;
    if v_id is null then raise exception 'Proveedor inexistente'; end if;
  end if;
  return v_id;
end $$;

-- FUNCTION: stock_lots_apply()
CREATE FUNCTION public.stock_lots_apply() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c record; v_use boolean; v_left numeric; l record; v_take numeric; v_cost numeric := 0; v_took numeric := 0;
        v_exp date; v_code text; v_next numeric; v_xfer jsonb; v_el jsonb; v_trail jsonb := '[]'::jsonb; v_q numeric;
        v_today date; v_sale boolean; v_bad_first boolean; v_blk numeric; v_expd numeric; v_level numeric;
begin
  select inv_costing, inv_lots into c from companies where id = new.company_id;
  if not found then return new; end if;
  if c.inv_costing = 'last' and new.qty > 0 and new.unit_cost > 0 and new.movement_type = 'purchase' then
    update products set cost = new.unit_cost where id = new.product_id;
  end if;
  v_use := c.inv_costing = 'fifo' or c.inv_lots;
  if not v_use then return new; end if;

  if new.qty > 0 then
    -- Vencimiento y número de lote: los de la entrada manual o, en compras a proveedor, los de cada producto
    v_exp := coalesce(nullif(current_setting('veltrix.lot_expiry', true), '')::date,
                      nullif((nullif(current_setting('veltrix.lot_expiries', true), '')::jsonb) ->> new.product_id::text, '')::date);
    v_code := left(coalesce(nullif(current_setting('veltrix.lot_code', true), ''),
                            nullif((nullif(current_setting('veltrix.lot_codes', true), '')::jsonb) ->> new.product_id::text, '')), 40);
    v_left := new.qty;
    if new.movement_type = 'transfer_in' then
      v_xfer := nullif(current_setting('veltrix.xfer', true), '')::jsonb;
      if v_xfer is not null then
        for v_el in select * from jsonb_array_elements(v_xfer) loop
          exit when v_left <= 0;
          v_q := least((v_el->>'q')::numeric, v_left);
          insert into stock_lots (org_id, company_id, branch_id, warehouse_id, product_id, qty_in, qty_left, unit_cost, expires_on, received_at,
                                  lot_code, blocked_at, blocked_by, blocked_note)
          values (new.org_id, new.company_id, new.branch_id, new.warehouse_id, new.product_id, v_q, v_q, (v_el->>'c')::numeric,
                  nullif(v_el->>'e', '')::date, coalesce(nullif(v_el->>'r', '')::timestamptz, now()),
                  nullif(v_el->>'l', ''), nullif(v_el->>'k', '')::timestamptz, nullif(v_el->>'kb', '')::uuid, nullif(v_el->>'kn', ''));
          v_left := v_left - v_q;
        end loop;
        perform set_config('veltrix.xfer', '', true);
      end if;
    end if;
    if v_left > 0 then
      insert into stock_lots (org_id, company_id, branch_id, warehouse_id, product_id, qty_in, qty_left, unit_cost, expires_on, lot_code)
      values (new.org_id, new.company_id, new.branch_id, new.warehouse_id, new.product_id, v_left, v_left, new.unit_cost, v_exp, v_code);
    end if;
  else
    v_left := -new.qty;
    v_sale := new.movement_type = 'sale';
    v_bad_first := current_setting('veltrix.lot_bad_first', true) = '1';
    if c.inv_lots then v_today := branch_today(new.branch_id); end if;
    if v_sale then
      select coalesce(sum(qty_left) filter (where blocked_at is not null), 0),
             coalesce(sum(qty_left) filter (where blocked_at is null and expires_on < v_today), 0)
        into v_blk, v_expd
        from stock_lots where warehouse_id = new.warehouse_id and product_id = new.product_id and qty_left > 0;
      if v_blk + v_expd > 0 then
        -- El stock de la sucursal todavía no tiene esta venta: lo que se puede vender es el stock sin esos lotes
        select coalesce((select qty from stock_levels where warehouse_id = new.warehouse_id and product_id = new.product_id), 0) into v_level;
        if v_left > v_level - v_blk - v_expd then
          raise exception '%:%', case when v_expd > 0 then 'LOT_EXPIRED' else 'LOT_BLOCKED' end,
            (select name from products where id = new.product_id);
        end if;
      end if;
    end if;
    for l in select id, qty_left, unit_cost, expires_on, received_at, lot_code, blocked_at, blocked_by, blocked_note from stock_lots
              where warehouse_id = new.warehouse_id and product_id = new.product_id and qty_left > 0
                and (not v_sale or (blocked_at is null and (v_today is null or expires_on is null or expires_on >= v_today)))
              order by (case when v_bad_first and (blocked_at is not null or expires_on < v_today) then 0 else 1 end),
                       (case when c.inv_lots then expires_on end) nulls last, received_at, id for update loop
      exit when v_left <= 0;
      v_take := least(l.qty_left, v_left);
      update stock_lots set qty_left = qty_left - v_take where id = l.id;
      v_cost := v_cost + v_take * l.unit_cost; v_took := v_took + v_take; v_left := v_left - v_take;
      v_trail := v_trail || jsonb_build_object('q', v_take, 'c', l.unit_cost, 'e', l.expires_on, 'r', l.received_at,
                                               'l', l.lot_code, 'k', l.blocked_at, 'kb', l.blocked_by, 'kn', l.blocked_note);
    end loop;
    if new.movement_type = 'transfer_out' then
      perform set_config('veltrix.xfer', v_trail::text, true);
    end if;
    if c.inv_costing = 'fifo' and v_took > 0 then
      new.unit_cost := round((v_cost + v_left * new.unit_cost) / (v_took + v_left), 4);
    end if;
  end if;

  if c.inv_costing = 'fifo' then
    select unit_cost into v_next from stock_lots
     where company_id = new.company_id and product_id = new.product_id and qty_left > 0
     order by received_at, id limit 1;
    if found then update products set cost = v_next where id = new.product_id; end if;
  end if;
  return new;
end $$;

-- FUNCTION: transfer_stock(uuid, uuid, uuid, numeric, text)
CREATE FUNCTION public.transfer_stock(p_from uuid, p_to uuid, p_product uuid, p_qty numeric, p_note text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare a warehouses%rowtype; b warehouses%rowtype; v_cost numeric; v_ref uuid := gen_random_uuid();
begin
  select * into a from warehouses where id = p_from;
  select * into b from warehouses where id = p_to;
  if a.org_id <> b.org_id or p_from = p_to or p_qty <= 0 then raise exception 'Transferencia inválida'; end if; if not has_perm('inv.transfer', a.branch_id) then raise exception 'PERM_DENIED'; end if;
  if not (is_branch_manager(a.branch_id) or has_branch_role(a.branch_id, '{storekeeper}')) then
    raise exception 'Sin permiso en el almacén de origen';
  end if;
  select cost into v_cost from products where id = p_product;
  perform post_stock(a.branch_id, p_from, p_product, -p_qty, 'transfer_out', v_cost, 'transfer', v_ref, p_note);
  perform post_stock(b.branch_id, p_to,   p_product,  p_qty, 'transfer_in',  v_cost, 'transfer', v_ref, p_note);
end $$;

-- ======================================================================
-- Triggers
-- ======================================================================

-- TRIGGER: inventory_evidence cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.inventory_evidence FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: purchase_items cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.purchase_items FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: purchases cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.purchases FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: stock_levels cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.stock_levels FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: stock_lots cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.stock_lots FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: stock_movements cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.stock_movements FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: stock_units cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.stock_units FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: supplier_payments cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.supplier_payments FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: suppliers cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.suppliers FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: warehouses cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.warehouses FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: purchase_items purchase_items_audit
CREATE TRIGGER purchase_items_audit AFTER INSERT OR DELETE OR UPDATE ON public.purchase_items FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: purchase_items purchase_items_scope
CREATE TRIGGER purchase_items_scope BEFORE INSERT OR UPDATE ON public.purchase_items FOR EACH ROW EXECUTE FUNCTION public.fill_org_from_purchase();

-- TRIGGER: purchases purchases_audit
CREATE TRIGGER purchases_audit AFTER INSERT OR DELETE OR UPDATE ON public.purchases FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: purchases purchases_scope
CREATE TRIGGER purchases_scope BEFORE INSERT OR UPDATE OF branch_id ON public.purchases FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: purchases purchases_updated_at
CREATE TRIGGER purchases_updated_at BEFORE UPDATE ON public.purchases FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- TRIGGER: stock_movements stock_movements_audit
CREATE TRIGGER stock_movements_audit AFTER INSERT OR DELETE OR UPDATE ON public.stock_movements FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: stock_movements stock_movements_immut
CREATE TRIGGER stock_movements_immut BEFORE DELETE OR UPDATE ON public.stock_movements FOR EACH ROW EXECUTE FUNCTION public.forbid_change();

-- TRIGGER: stock_movements stock_movements_level
CREATE TRIGGER stock_movements_level AFTER INSERT ON public.stock_movements FOR EACH ROW EXECUTE FUNCTION public.apply_stock_level();

-- TRIGGER: stock_movements stock_movements_scope
CREATE TRIGGER stock_movements_scope BEFORE INSERT OR UPDATE OF branch_id ON public.stock_movements FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: stock_movements stock_movements_units
CREATE CONSTRAINT TRIGGER stock_movements_units AFTER INSERT ON public.stock_movements DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public._units_match();

-- TRIGGER: stock_movements stock_movements_zlots
CREATE TRIGGER stock_movements_zlots BEFORE INSERT ON public.stock_movements FOR EACH ROW EXECUTE FUNCTION public.stock_lots_apply();

-- TRIGGER: stock_units stock_units_audit
CREATE TRIGGER stock_units_audit AFTER INSERT OR DELETE OR UPDATE ON public.stock_units FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: supplier_payments supplier_payments_audit
CREATE TRIGGER supplier_payments_audit AFTER INSERT OR DELETE OR UPDATE ON public.supplier_payments FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: supplier_payments supplier_payments_immut
CREATE TRIGGER supplier_payments_immut BEFORE DELETE OR UPDATE ON public.supplier_payments FOR EACH ROW EXECUTE FUNCTION public.forbid_change();

-- TRIGGER: supplier_payments supplier_payments_scope
CREATE TRIGGER supplier_payments_scope BEFORE INSERT OR UPDATE OF branch_id ON public.supplier_payments FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: suppliers suppliers_audit
CREATE TRIGGER suppliers_audit AFTER INSERT OR DELETE OR UPDATE ON public.suppliers FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: suppliers suppliers_updated_at
CREATE TRIGGER suppliers_updated_at BEFORE UPDATE ON public.suppliers FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- TRIGGER: warehouses warehouses_audit
CREATE TRIGGER warehouses_audit AFTER INSERT OR DELETE OR UPDATE ON public.warehouses FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: warehouses warehouses_scope
CREATE TRIGGER warehouses_scope BEFORE INSERT OR UPDATE OF branch_id ON public.warehouses FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: warehouses warehouses_updated_at
CREATE TRIGGER warehouses_updated_at BEFORE UPDATE ON public.warehouses FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ======================================================================
-- Seguridad por fila (RLS)
-- ======================================================================

-- ROW SECURITY: inventory_evidence
ALTER TABLE public.inventory_evidence ENABLE ROW LEVEL SECURITY;

-- POLICY: stock_movements kardex_read
CREATE POLICY kardex_read ON public.stock_movements FOR SELECT TO authenticated USING ((public.org_reader(org_id) OR public.branch_reader(branch_id) OR public.has_branch_role(branch_id, '{storekeeper}'::public.app_role[])));

-- POLICY: purchase_items pitems_read
CREATE POLICY pitems_read ON public.purchase_items FOR SELECT TO authenticated USING (((EXISTS ( SELECT 1
   FROM public.purchases p
  WHERE (p.id = purchase_items.purchase_id))) OR (EXISTS ( SELECT 1
   FROM public.purchases p
  WHERE ((p.id = purchase_items.purchase_id) AND (p.status = 'draft'::public.purchase_status) AND (public.is_branch_manager(p.branch_id) OR public.has_branch_role(p.branch_id, '{storekeeper}'::public.app_role[])))))));

-- POLICY: purchase_items pitems_write_del
CREATE POLICY pitems_write_del ON public.purchase_items FOR DELETE TO authenticated USING ((EXISTS ( SELECT 1
   FROM public.purchases p
  WHERE ((p.id = purchase_items.purchase_id) AND (p.status = 'draft'::public.purchase_status) AND (public.is_branch_manager(p.branch_id) OR public.has_branch_role(p.branch_id, '{storekeeper}'::public.app_role[]))))));

-- POLICY: purchase_items pitems_write_ins
CREATE POLICY pitems_write_ins ON public.purchase_items FOR INSERT TO authenticated WITH CHECK ((EXISTS ( SELECT 1
   FROM public.purchases p
  WHERE ((p.id = purchase_items.purchase_id) AND (p.status = 'draft'::public.purchase_status) AND (public.is_branch_manager(p.branch_id) OR public.has_branch_role(p.branch_id, '{storekeeper}'::public.app_role[]))))));

-- POLICY: purchase_items pitems_write_upd
CREATE POLICY pitems_write_upd ON public.purchase_items FOR UPDATE TO authenticated USING ((EXISTS ( SELECT 1
   FROM public.purchases p
  WHERE ((p.id = purchase_items.purchase_id) AND (p.status = 'draft'::public.purchase_status) AND (public.is_branch_manager(p.branch_id) OR public.has_branch_role(p.branch_id, '{storekeeper}'::public.app_role[])))))) WITH CHECK ((EXISTS ( SELECT 1
   FROM public.purchases p
  WHERE ((p.id = purchase_items.purchase_id) AND (p.status = 'draft'::public.purchase_status) AND (public.is_branch_manager(p.branch_id) OR public.has_branch_role(p.branch_id, '{storekeeper}'::public.app_role[]))))));

-- ROW SECURITY: purchase_items
ALTER TABLE public.purchase_items ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: purchases
ALTER TABLE public.purchases ENABLE ROW LEVEL SECURITY;

-- POLICY: purchases purchases_insert
CREATE POLICY purchases_insert ON public.purchases FOR INSERT TO authenticated WITH CHECK (((public.is_branch_manager(branch_id) OR public.has_branch_role(branch_id, '{storekeeper}'::public.app_role[])) AND (status = 'draft'::public.purchase_status) AND public.module_enabled(org_id, 'purchasing'::text)));

-- POLICY: purchases purchases_read
CREATE POLICY purchases_read ON public.purchases FOR SELECT TO authenticated USING ((public.org_reader(org_id) OR public.branch_reader(branch_id) OR public.has_branch_role(branch_id, '{storekeeper}'::public.app_role[])));

-- POLICY: purchases purchases_update
CREATE POLICY purchases_update ON public.purchases FOR UPDATE TO authenticated USING (((status = 'draft'::public.purchase_status) AND (public.is_branch_manager(branch_id) OR public.has_branch_role(branch_id, '{storekeeper}'::public.app_role[])))) WITH CHECK ((status = ANY (ARRAY['draft'::public.purchase_status, 'cancelled'::public.purchase_status])));

-- POLICY: supplier_payments spay_read
CREATE POLICY spay_read ON public.supplier_payments FOR SELECT TO authenticated USING ((public.org_reader(org_id) OR public.branch_reader(branch_id)));

-- ROW SECURITY: stock_levels
ALTER TABLE public.stock_levels ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: stock_lots
ALTER TABLE public.stock_lots ENABLE ROW LEVEL SECURITY;

-- POLICY: stock_lots stock_lots_read
CREATE POLICY stock_lots_read ON public.stock_lots FOR SELECT USING ((public.org_reader(org_id) OR public.is_branch_member(branch_id)));

-- ROW SECURITY: stock_movements
ALTER TABLE public.stock_movements ENABLE ROW LEVEL SECURITY;

-- POLICY: stock_levels stock_read
CREATE POLICY stock_read ON public.stock_levels FOR SELECT TO authenticated USING ((public.org_reader(org_id) OR public.is_branch_member(branch_id)));

-- ROW SECURITY: stock_units
ALTER TABLE public.stock_units ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: supplier_payments
ALTER TABLE public.supplier_payments ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: suppliers
ALTER TABLE public.suppliers ENABLE ROW LEVEL SECURITY;

-- POLICY: suppliers suppliers_insert
CREATE POLICY suppliers_insert ON public.suppliers FOR INSERT TO authenticated WITH CHECK ((public.has_company_role(company_id, '{supervisor,storekeeper,accountant}'::public.app_role[]) AND public.module_enabled(org_id, 'purchasing'::text)));

-- POLICY: suppliers suppliers_read
CREATE POLICY suppliers_read ON public.suppliers FOR SELECT TO authenticated USING ((public.has_company_role(company_id, '{supervisor,storekeeper,accountant}'::public.app_role[]) OR public.has_support_grant(org_id)));

-- POLICY: suppliers suppliers_update
CREATE POLICY suppliers_update ON public.suppliers FOR UPDATE TO authenticated USING (public.has_company_role(company_id, '{supervisor,storekeeper,accountant}'::public.app_role[])) WITH CHECK (public.has_company_role(company_id, '{supervisor,storekeeper,accountant}'::public.app_role[]));

-- ROW SECURITY: warehouses
ALTER TABLE public.warehouses ENABLE ROW LEVEL SECURITY;

-- POLICY: warehouses warehouses_insert
CREATE POLICY warehouses_insert ON public.warehouses FOR INSERT TO authenticated WITH CHECK ((public.is_org_owner(org_id) AND public.module_enabled(org_id, 'inventory'::text)));

-- POLICY: warehouses warehouses_read
CREATE POLICY warehouses_read ON public.warehouses FOR SELECT TO authenticated USING ((public.org_reader(org_id) OR public.is_branch_member(branch_id)));

-- POLICY: warehouses warehouses_update
CREATE POLICY warehouses_update ON public.warehouses FOR UPDATE TO authenticated USING (public.is_org_owner(org_id)) WITH CHECK (public.is_org_owner(org_id));

-- ======================================================================
-- Permisos (GRANT/REVOKE)
-- ======================================================================

-- ACL: FUNCTION _inv_overview_full(p_branch uuid)
REVOKE ALL ON FUNCTION public._inv_overview_full(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._inv_overview_full(p_branch uuid) TO service_role;

-- ACL: TABLE stock_units
GRANT ALL ON TABLE public.stock_units TO service_role;

-- ACL: FUNCTION adjust_stock(p_warehouse uuid, p_product uuid, p_counted numeric, p_note text)
REVOKE ALL ON FUNCTION public.adjust_stock(p_warehouse uuid, p_product uuid, p_counted numeric, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.adjust_stock(p_warehouse uuid, p_product uuid, p_counted numeric, p_note text) TO service_role;

-- ACL: FUNCTION apply_order_stock(p_order uuid, p_branch uuid, p_warehouse uuid, p_type text, p_sign integer)
REVOKE ALL ON FUNCTION public.apply_order_stock(p_order uuid, p_branch uuid, p_warehouse uuid, p_type text, p_sign integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.apply_order_stock(p_order uuid, p_branch uuid, p_warehouse uuid, p_type text, p_sign integer) TO service_role;

-- ACL: FUNCTION apply_stock_level()
REVOKE ALL ON FUNCTION public.apply_stock_level() FROM PUBLIC;
GRANT ALL ON FUNCTION public.apply_stock_level() TO service_role;

-- ACL: FUNCTION can_access_inventory_file(p_name text)
REVOKE ALL ON FUNCTION public.can_access_inventory_file(p_name text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_access_inventory_file(p_name text) TO authenticated;
GRANT ALL ON FUNCTION public.can_access_inventory_file(p_name text) TO service_role;

-- ACL: FUNCTION can_stock(p_branch uuid)
REVOKE ALL ON FUNCTION public.can_stock(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_stock(p_branch uuid) TO service_role;

-- ACL: FUNCTION can_view_stock(p_branch uuid)
REVOKE ALL ON FUNCTION public.can_view_stock(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_view_stock(p_branch uuid) TO service_role;

-- ACL: FUNCTION default_warehouse(p_branch uuid)
REVOKE ALL ON FUNCTION public.default_warehouse(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.default_warehouse(p_branch uuid) TO service_role;

-- ACL: FUNCTION ensure_default_warehouse(p_branch uuid)
REVOKE ALL ON FUNCTION public.ensure_default_warehouse(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ensure_default_warehouse(p_branch uuid) TO service_role;

-- ACL: FUNCTION inv_adjust(p_branch uuid, p_product uuid, p_counted numeric, p_note text)
REVOKE ALL ON FUNCTION public.inv_adjust(p_branch uuid, p_product uuid, p_counted numeric, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.inv_adjust(p_branch uuid, p_product uuid, p_counted numeric, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.inv_adjust(p_branch uuid, p_product uuid, p_counted numeric, p_note text) TO service_role;

-- ACL: FUNCTION inv_count(p_branch uuid, p_items jsonb, p_note text)
REVOKE ALL ON FUNCTION public.inv_count(p_branch uuid, p_items jsonb, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.inv_count(p_branch uuid, p_items jsonb, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.inv_count(p_branch uuid, p_items jsonb, p_note text) TO service_role;

-- ACL: FUNCTION inv_evidence_add(p_branch uuid, p_kind text, p_condition text, p_summary text, p_note text, p_photo text)
REVOKE ALL ON FUNCTION public.inv_evidence_add(p_branch uuid, p_kind text, p_condition text, p_summary text, p_note text, p_photo text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.inv_evidence_add(p_branch uuid, p_kind text, p_condition text, p_summary text, p_note text, p_photo text) TO authenticated;
GRANT ALL ON FUNCTION public.inv_evidence_add(p_branch uuid, p_kind text, p_condition text, p_summary text, p_note text, p_photo text) TO service_role;

-- ACL: FUNCTION inv_evidence_list(p_branch uuid)
REVOKE ALL ON FUNCTION public.inv_evidence_list(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.inv_evidence_list(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.inv_evidence_list(p_branch uuid) TO service_role;

-- ACL: FUNCTION inv_lot_block(p_lot uuid, p_block boolean, p_note text)
REVOKE ALL ON FUNCTION public.inv_lot_block(p_lot uuid, p_block boolean, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.inv_lot_block(p_lot uuid, p_block boolean, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.inv_lot_block(p_lot uuid, p_block boolean, p_note text) TO service_role;

-- ACL: FUNCTION inv_lots_list(p_branch uuid)
REVOKE ALL ON FUNCTION public.inv_lots_list(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.inv_lots_list(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.inv_lots_list(p_branch uuid) TO service_role;

-- ACL: FUNCTION inv_movements(p_branch uuid, p_product uuid)
REVOKE ALL ON FUNCTION public.inv_movements(p_branch uuid, p_product uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.inv_movements(p_branch uuid, p_product uuid) TO authenticated;
GRANT ALL ON FUNCTION public.inv_movements(p_branch uuid, p_product uuid) TO service_role;

-- ACL: FUNCTION inv_out(p_branch uuid, p_product uuid, p_qty numeric, p_reason text, p_kind text)
REVOKE ALL ON FUNCTION public.inv_out(p_branch uuid, p_product uuid, p_qty numeric, p_reason text, p_kind text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.inv_out(p_branch uuid, p_product uuid, p_qty numeric, p_reason text, p_kind text) TO authenticated;
GRANT ALL ON FUNCTION public.inv_out(p_branch uuid, p_product uuid, p_qty numeric, p_reason text, p_kind text) TO service_role;

-- ACL: FUNCTION inv_overview(p_branch uuid)
REVOKE ALL ON FUNCTION public.inv_overview(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.inv_overview(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.inv_overview(p_branch uuid) TO service_role;

-- ACL: FUNCTION inv_perishable(p_cat text)
GRANT ALL ON FUNCTION public.inv_perishable(p_cat text) TO authenticated;
GRANT ALL ON FUNCTION public.inv_perishable(p_cat text) TO service_role;

-- ACL: FUNCTION inv_purchases(p_branch uuid)
REVOKE ALL ON FUNCTION public.inv_purchases(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.inv_purchases(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.inv_purchases(p_branch uuid) TO service_role;

-- ACL: FUNCTION inv_receive(p_branch uuid, p_supplier uuid, p_items jsonb, p_doc_ref text, p_due_days integer)
REVOKE ALL ON FUNCTION public.inv_receive(p_branch uuid, p_supplier uuid, p_items jsonb, p_doc_ref text, p_due_days integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.inv_receive(p_branch uuid, p_supplier uuid, p_items jsonb, p_doc_ref text, p_due_days integer) TO authenticated;
GRANT ALL ON FUNCTION public.inv_receive(p_branch uuid, p_supplier uuid, p_items jsonb, p_doc_ref text, p_due_days integer) TO service_role;

-- ACL: FUNCTION inv_set_min(p_product uuid, p_min numeric)
REVOKE ALL ON FUNCTION public.inv_set_min(p_product uuid, p_min numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.inv_set_min(p_product uuid, p_min numeric) TO authenticated;
GRANT ALL ON FUNCTION public.inv_set_min(p_product uuid, p_min numeric) TO service_role;

-- ACL: FUNCTION inv_settings(p_branch uuid)
REVOKE ALL ON FUNCTION public.inv_settings(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.inv_settings(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.inv_settings(p_branch uuid) TO service_role;

-- ACL: FUNCTION inv_settings_set(p_branch uuid, p_costing text, p_lots boolean)
REVOKE ALL ON FUNCTION public.inv_settings_set(p_branch uuid, p_costing text, p_lots boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.inv_settings_set(p_branch uuid, p_costing text, p_lots boolean) TO authenticated;
GRANT ALL ON FUNCTION public.inv_settings_set(p_branch uuid, p_costing text, p_lots boolean) TO service_role;

-- ACL: FUNCTION inv_transfer(p_from_branch uuid, p_to_branch uuid, p_items jsonb, p_note text)
REVOKE ALL ON FUNCTION public.inv_transfer(p_from_branch uuid, p_to_branch uuid, p_items jsonb, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.inv_transfer(p_from_branch uuid, p_to_branch uuid, p_items jsonb, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.inv_transfer(p_from_branch uuid, p_to_branch uuid, p_items jsonb, p_note text) TO service_role;

-- ACL: FUNCTION inv_transfer_targets(p_branch uuid)
REVOKE ALL ON FUNCTION public.inv_transfer_targets(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.inv_transfer_targets(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.inv_transfer_targets(p_branch uuid) TO service_role;

-- ACL: FUNCTION pay_supplier(p_purchase uuid, p_account uuid, p_amount numeric)
REVOKE ALL ON FUNCTION public.pay_supplier(p_purchase uuid, p_account uuid, p_amount numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.pay_supplier(p_purchase uuid, p_account uuid, p_amount numeric) TO authenticated;
GRANT ALL ON FUNCTION public.pay_supplier(p_purchase uuid, p_account uuid, p_amount numeric) TO service_role;

-- ACL: FUNCTION post_stock(p_branch uuid, p_warehouse uuid, p_product uuid, p_qty numeric, p_type public.stock_movement_type, p_cost numeric, p_ref_table text, p_ref_id uuid, p_note text)
REVOKE ALL ON FUNCTION public.post_stock(p_branch uuid, p_warehouse uuid, p_product uuid, p_qty numeric, p_type public.stock_movement_type, p_cost numeric, p_ref_table text, p_ref_id uuid, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.post_stock(p_branch uuid, p_warehouse uuid, p_product uuid, p_qty numeric, p_type public.stock_movement_type, p_cost numeric, p_ref_table text, p_ref_id uuid, p_note text) TO service_role;

-- ACL: FUNCTION receive_purchase(p_purchase uuid)
REVOKE ALL ON FUNCTION public.receive_purchase(p_purchase uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.receive_purchase(p_purchase uuid) TO service_role;

-- ACL: FUNCTION save_supplier(p_id uuid, p_company uuid, p_name text, p_phone text, p_email text, p_tax_id text, p_terms integer)
REVOKE ALL ON FUNCTION public.save_supplier(p_id uuid, p_company uuid, p_name text, p_phone text, p_email text, p_tax_id text, p_terms integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.save_supplier(p_id uuid, p_company uuid, p_name text, p_phone text, p_email text, p_tax_id text, p_terms integer) TO authenticated;
GRANT ALL ON FUNCTION public.save_supplier(p_id uuid, p_company uuid, p_name text, p_phone text, p_email text, p_tax_id text, p_terms integer) TO service_role;

-- ACL: FUNCTION stock_lots_apply()
REVOKE ALL ON FUNCTION public.stock_lots_apply() FROM PUBLIC;
GRANT ALL ON FUNCTION public.stock_lots_apply() TO service_role;

-- ACL: FUNCTION transfer_stock(p_from uuid, p_to uuid, p_product uuid, p_qty numeric, p_note text)
REVOKE ALL ON FUNCTION public.transfer_stock(p_from uuid, p_to uuid, p_product uuid, p_qty numeric, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.transfer_stock(p_from uuid, p_to uuid, p_product uuid, p_qty numeric, p_note text) TO service_role;

-- ACL: TABLE inventory_evidence
GRANT ALL ON TABLE public.inventory_evidence TO service_role;

-- ACL: TABLE purchase_items
GRANT ALL ON TABLE public.purchase_items TO authenticated;
GRANT ALL ON TABLE public.purchase_items TO service_role;

-- ACL: TABLE purchases
GRANT ALL ON TABLE public.purchases TO authenticated;
GRANT ALL ON TABLE public.purchases TO service_role;

-- ACL: TABLE stock_levels
GRANT ALL ON TABLE public.stock_levels TO authenticated;
GRANT ALL ON TABLE public.stock_levels TO service_role;

-- ACL: TABLE stock_lots
GRANT SELECT,REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE public.stock_lots TO authenticated;
GRANT ALL ON TABLE public.stock_lots TO service_role;

-- ACL: TABLE stock_movements
GRANT ALL ON TABLE public.stock_movements TO authenticated;
GRANT ALL ON TABLE public.stock_movements TO service_role;

-- ACL: TABLE supplier_payments
GRANT ALL ON TABLE public.supplier_payments TO authenticated;
GRANT ALL ON TABLE public.supplier_payments TO service_role;

-- ACL: TABLE suppliers
GRANT ALL ON TABLE public.suppliers TO authenticated;
GRANT ALL ON TABLE public.suppliers TO service_role;

-- ACL: TABLE v_purchase_balance
GRANT ALL ON TABLE public.v_purchase_balance TO authenticated;
GRANT ALL ON TABLE public.v_purchase_balance TO service_role;

-- ACL: TABLE warehouses
GRANT ALL ON TABLE public.warehouses TO authenticated;
GRANT ALL ON TABLE public.warehouses TO service_role;

-- ACL: TABLE v_stock
GRANT ALL ON TABLE public.v_stock TO authenticated;
GRANT ALL ON TABLE public.v_stock TO service_role;
