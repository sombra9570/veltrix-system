-- Rubro restaurante: mesas, cocina, comanda, reservas, pantalla de pedidos
-- Generado desde la base de datos real por scripts/schema/dividir.py. No editar a mano:
-- los cambios se hacen con una migración nueva en supabase/migrations/.

-- ======================================================================
-- Tipos
-- ======================================================================

-- TYPE: kitchen_status
CREATE TYPE public.kitchen_status AS ENUM (
    'pending',
    'preparing',
    'ready',
    'served',
    'cancelled'
);

-- ======================================================================
-- Tablas
-- ======================================================================

-- TABLE: dining_areas
CREATE TABLE public.dining_areas (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    name text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: dining_tables
CREATE TABLE public.dining_tables (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    area_id uuid,
    name text NOT NULL,
    seats integer DEFAULT 4 NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    qr_token text DEFAULT replace(((gen_random_uuid())::text || (gen_random_uuid())::text), '-'::text, ''::text),
    CONSTRAINT dining_tables_seats_check CHECK ((seats > 0))
);

-- TABLE: modifier_groups
CREATE TABLE public.modifier_groups (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    name text NOT NULL,
    min_select integer DEFAULT 0 NOT NULL,
    max_select integer DEFAULT 1 NOT NULL,
    sort integer DEFAULT 0 NOT NULL,
    CONSTRAINT modifier_groups_check CHECK ((max_select >= min_select))
);

-- TABLE: modifier_options
CREATE TABLE public.modifier_options (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    group_id uuid NOT NULL,
    name text NOT NULL,
    price_delta numeric(14,2) DEFAULT 0 NOT NULL,
    sort integer DEFAULT 0 NOT NULL
);

-- TABLE: order_dispatches
CREATE TABLE public.order_dispatches (
    order_id uuid NOT NULL,
    org_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    delivered_by uuid,
    delivered_at timestamp with time zone DEFAULT now() NOT NULL,
    note text
);

-- TABLE: order_item_events
CREATE TABLE public.order_item_events (
    id bigint NOT NULL,
    org_id uuid NOT NULL,
    branch_id uuid,
    order_id uuid NOT NULL,
    item_id uuid NOT NULL,
    event text NOT NULL,
    from_status text,
    description text,
    qty numeric,
    actor_id uuid,
    detail jsonb,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- SEQUENCE: order_item_events_id_seq
ALTER TABLE public.order_item_events ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.order_item_events_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);

-- TABLE: order_item_modifiers
CREATE TABLE public.order_item_modifiers (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    order_item_id uuid NOT NULL,
    option_id uuid,
    name text NOT NULL,
    price_delta numeric(14,2) DEFAULT 0 NOT NULL
);

-- TABLE: product_modifier_groups
CREATE TABLE public.product_modifier_groups (
    org_id uuid NOT NULL,
    product_id uuid NOT NULL,
    group_id uuid NOT NULL
);

-- TABLE: recipes
CREATE TABLE public.recipes (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    product_id uuid NOT NULL,
    ingredient_id uuid NOT NULL,
    qty numeric(14,4) NOT NULL,
    CONSTRAINT recipes_check CHECK ((product_id <> ingredient_id)),
    CONSTRAINT recipes_qty_check CHECK ((qty > (0)::numeric))
);

-- TABLE: table_requests
CREATE TABLE public.table_requests (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    table_id uuid NOT NULL,
    items jsonb NOT NULL,
    notes text,
    customer_name text,
    pay_pref text DEFAULT 'cash'::text NOT NULL,
    status text DEFAULT 'pending'::text NOT NULL,
    pay_method text,
    reject_reason text,
    order_id uuid,
    resolved_by uuid,
    resolved_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT table_requests_pay_method_check CHECK ((pay_method = ANY (ARRAY['qr'::text, 'cash'::text]))),
    CONSTRAINT table_requests_pay_pref_check CHECK ((pay_pref = ANY (ARRAY['qr'::text, 'cash'::text]))),
    CONSTRAINT table_requests_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'accepted'::text, 'rejected'::text])))
);

-- TABLE: table_reservations
CREATE TABLE public.table_reservations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    table_id uuid,
    name text NOT NULL,
    phone text,
    guests integer DEFAULT 2 NOT NULL,
    at timestamp with time zone NOT NULL,
    notes text,
    status text DEFAULT 'booked'::text NOT NULL,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT table_reservations_guests_check CHECK (((guests >= 1) AND (guests <= 200))),
    CONSTRAINT table_reservations_name_check CHECK (((length(TRIM(BOTH FROM name)) >= 1) AND (length(TRIM(BOTH FROM name)) <= 80))),
    CONSTRAINT table_reservations_notes_check CHECK (((notes IS NULL) OR (length(notes) <= 300))),
    CONSTRAINT table_reservations_phone_check CHECK (((phone IS NULL) OR (length(phone) <= 30))),
    CONSTRAINT table_reservations_status_check CHECK ((status = ANY (ARRAY['booked'::text, 'seated'::text, 'cancelled'::text, 'no_show'::text])))
);

-- TABLE: table_send_batches
CREATE TABLE public.table_send_batches (
    client_id uuid NOT NULL,
    order_id uuid NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- ======================================================================
-- Restricciones e índices
-- ======================================================================

-- CONSTRAINT: dining_areas dining_areas_pkey
ALTER TABLE ONLY public.dining_areas
    ADD CONSTRAINT dining_areas_pkey PRIMARY KEY (id);

-- CONSTRAINT: dining_tables dining_tables_branch_id_name_key
ALTER TABLE ONLY public.dining_tables
    ADD CONSTRAINT dining_tables_branch_id_name_key UNIQUE (branch_id, name);

-- CONSTRAINT: dining_tables dining_tables_org_id_branch_id_id_key
ALTER TABLE ONLY public.dining_tables
    ADD CONSTRAINT dining_tables_org_id_branch_id_id_key UNIQUE (org_id, branch_id, id);

-- CONSTRAINT: dining_tables dining_tables_pkey
ALTER TABLE ONLY public.dining_tables
    ADD CONSTRAINT dining_tables_pkey PRIMARY KEY (id);

-- CONSTRAINT: dining_tables dining_tables_qr_token_key
ALTER TABLE ONLY public.dining_tables
    ADD CONSTRAINT dining_tables_qr_token_key UNIQUE (qr_token);

-- CONSTRAINT: modifier_groups modifier_groups_pkey
ALTER TABLE ONLY public.modifier_groups
    ADD CONSTRAINT modifier_groups_pkey PRIMARY KEY (id);

-- CONSTRAINT: modifier_options modifier_options_pkey
ALTER TABLE ONLY public.modifier_options
    ADD CONSTRAINT modifier_options_pkey PRIMARY KEY (id);

-- CONSTRAINT: order_dispatches order_dispatches_pkey
ALTER TABLE ONLY public.order_dispatches
    ADD CONSTRAINT order_dispatches_pkey PRIMARY KEY (order_id);

-- CONSTRAINT: order_item_events order_item_events_pkey
ALTER TABLE ONLY public.order_item_events
    ADD CONSTRAINT order_item_events_pkey PRIMARY KEY (id);

-- CONSTRAINT: order_item_modifiers order_item_modifiers_pkey
ALTER TABLE ONLY public.order_item_modifiers
    ADD CONSTRAINT order_item_modifiers_pkey PRIMARY KEY (id);

-- CONSTRAINT: product_modifier_groups product_modifier_groups_pkey
ALTER TABLE ONLY public.product_modifier_groups
    ADD CONSTRAINT product_modifier_groups_pkey PRIMARY KEY (product_id, group_id);

-- CONSTRAINT: recipes recipes_pkey
ALTER TABLE ONLY public.recipes
    ADD CONSTRAINT recipes_pkey PRIMARY KEY (id);

-- CONSTRAINT: recipes recipes_product_id_ingredient_id_key
ALTER TABLE ONLY public.recipes
    ADD CONSTRAINT recipes_product_id_ingredient_id_key UNIQUE (product_id, ingredient_id);

-- CONSTRAINT: table_requests table_requests_pkey
ALTER TABLE ONLY public.table_requests
    ADD CONSTRAINT table_requests_pkey PRIMARY KEY (id);

-- CONSTRAINT: table_reservations table_reservations_pkey
ALTER TABLE ONLY public.table_reservations
    ADD CONSTRAINT table_reservations_pkey PRIMARY KEY (id);

-- CONSTRAINT: table_send_batches table_send_batches_pkey
ALTER TABLE ONLY public.table_send_batches
    ADD CONSTRAINT table_send_batches_pkey PRIMARY KEY (client_id);

-- INDEX: fk_dining_areas_org_id_company_id_branch_id
CREATE INDEX fk_dining_areas_org_id_company_id_branch_id ON public.dining_areas USING btree (org_id, company_id, branch_id);

-- INDEX: fk_dining_tables_area_id
CREATE INDEX fk_dining_tables_area_id ON public.dining_tables USING btree (area_id);

-- INDEX: fk_dining_tables_org_id_company_id_branch_id
CREATE INDEX fk_dining_tables_org_id_company_id_branch_id ON public.dining_tables USING btree (org_id, company_id, branch_id);

-- INDEX: fk_modifier_groups_org_id_company_id
CREATE INDEX fk_modifier_groups_org_id_company_id ON public.modifier_groups USING btree (org_id, company_id);

-- INDEX: fk_modifier_options_group_id
CREATE INDEX fk_modifier_options_group_id ON public.modifier_options USING btree (group_id);

-- INDEX: fk_modifier_options_org_id
CREATE INDEX fk_modifier_options_org_id ON public.modifier_options USING btree (org_id);

-- INDEX: fk_order_item_modifiers_option_id
CREATE INDEX fk_order_item_modifiers_option_id ON public.order_item_modifiers USING btree (option_id);

-- INDEX: fk_order_item_modifiers_order_item_id
CREATE INDEX fk_order_item_modifiers_order_item_id ON public.order_item_modifiers USING btree (order_item_id);

-- INDEX: fk_order_item_modifiers_org_id
CREATE INDEX fk_order_item_modifiers_org_id ON public.order_item_modifiers USING btree (org_id);

-- INDEX: fk_product_modifier_groups_group_id
CREATE INDEX fk_product_modifier_groups_group_id ON public.product_modifier_groups USING btree (group_id);

-- INDEX: fk_product_modifier_groups_org_id
CREATE INDEX fk_product_modifier_groups_org_id ON public.product_modifier_groups USING btree (org_id);

-- INDEX: fk_recipes_ingredient_id
CREATE INDEX fk_recipes_ingredient_id ON public.recipes USING btree (ingredient_id);

-- INDEX: fk_recipes_org_id
CREATE INDEX fk_recipes_org_id ON public.recipes USING btree (org_id);

-- INDEX: fk_table_requests_order_id
CREATE INDEX fk_table_requests_order_id ON public.table_requests USING btree (order_id);

-- INDEX: fk_table_requests_org_id
CREATE INDEX fk_table_requests_org_id ON public.table_requests USING btree (org_id);

-- INDEX: order_dispatches_branch_idx
CREATE INDEX order_dispatches_branch_idx ON public.order_dispatches USING btree (branch_id, delivered_at DESC);

-- INDEX: order_item_events_item_idx
CREATE INDEX order_item_events_item_idx ON public.order_item_events USING btree (item_id);

-- INDEX: order_item_events_order_idx
CREATE INDEX order_item_events_order_idx ON public.order_item_events USING btree (order_id, created_at);

-- INDEX: product_modifier_groups_product_idx
CREATE INDEX product_modifier_groups_product_idx ON public.product_modifier_groups USING btree (product_id);

-- INDEX: table_requests_branch_idx
CREATE INDEX table_requests_branch_idx ON public.table_requests USING btree (branch_id, status, created_at DESC);

-- INDEX: table_requests_table_idx
CREATE INDEX table_requests_table_idx ON public.table_requests USING btree (table_id, created_at DESC);

-- INDEX: table_reservations_branch_at
CREATE INDEX table_reservations_branch_at ON public.table_reservations USING btree (branch_id, at);

-- INDEX: table_reservations_created_by_idx
CREATE INDEX table_reservations_created_by_idx ON public.table_reservations USING btree (created_by);

-- INDEX: table_reservations_org_idx
CREATE INDEX table_reservations_org_idx ON public.table_reservations USING btree (org_id);

-- INDEX: table_reservations_table_at
CREATE INDEX table_reservations_table_at ON public.table_reservations USING btree (table_id, at);

-- FK CONSTRAINT: dining_areas dining_areas_org_id_company_id_branch_id_fkey
ALTER TABLE ONLY public.dining_areas
    ADD CONSTRAINT dining_areas_org_id_company_id_branch_id_fkey FOREIGN KEY (org_id, company_id, branch_id) REFERENCES public.branches(org_id, company_id, id);

-- FK CONSTRAINT: dining_tables dining_tables_area_id_fkey
ALTER TABLE ONLY public.dining_tables
    ADD CONSTRAINT dining_tables_area_id_fkey FOREIGN KEY (area_id) REFERENCES public.dining_areas(id);

-- FK CONSTRAINT: dining_tables dining_tables_org_id_company_id_branch_id_fkey
ALTER TABLE ONLY public.dining_tables
    ADD CONSTRAINT dining_tables_org_id_company_id_branch_id_fkey FOREIGN KEY (org_id, company_id, branch_id) REFERENCES public.branches(org_id, company_id, id);

-- FK CONSTRAINT: modifier_groups modifier_groups_org_id_company_id_fkey
ALTER TABLE ONLY public.modifier_groups
    ADD CONSTRAINT modifier_groups_org_id_company_id_fkey FOREIGN KEY (org_id, company_id) REFERENCES public.companies(org_id, id);

-- FK CONSTRAINT: modifier_options modifier_options_group_id_fkey
ALTER TABLE ONLY public.modifier_options
    ADD CONSTRAINT modifier_options_group_id_fkey FOREIGN KEY (group_id) REFERENCES public.modifier_groups(id) ON DELETE CASCADE;

-- FK CONSTRAINT: modifier_options modifier_options_org_id_fkey
ALTER TABLE ONLY public.modifier_options
    ADD CONSTRAINT modifier_options_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id);

-- FK CONSTRAINT: order_dispatches order_dispatches_branch_id_fkey
ALTER TABLE ONLY public.order_dispatches
    ADD CONSTRAINT order_dispatches_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: order_dispatches order_dispatches_order_id_fkey
ALTER TABLE ONLY public.order_dispatches
    ADD CONSTRAINT order_dispatches_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE CASCADE;

-- FK CONSTRAINT: order_item_modifiers order_item_modifiers_option_id_fkey
ALTER TABLE ONLY public.order_item_modifiers
    ADD CONSTRAINT order_item_modifiers_option_id_fkey FOREIGN KEY (option_id) REFERENCES public.modifier_options(id);

-- FK CONSTRAINT: order_item_modifiers order_item_modifiers_order_item_id_fkey
ALTER TABLE ONLY public.order_item_modifiers
    ADD CONSTRAINT order_item_modifiers_order_item_id_fkey FOREIGN KEY (order_item_id) REFERENCES public.order_items(id) ON DELETE CASCADE;

-- FK CONSTRAINT: order_item_modifiers order_item_modifiers_org_id_fkey
ALTER TABLE ONLY public.order_item_modifiers
    ADD CONSTRAINT order_item_modifiers_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id);

-- FK CONSTRAINT: product_modifier_groups product_modifier_groups_group_id_fkey
ALTER TABLE ONLY public.product_modifier_groups
    ADD CONSTRAINT product_modifier_groups_group_id_fkey FOREIGN KEY (group_id) REFERENCES public.modifier_groups(id);

-- FK CONSTRAINT: product_modifier_groups product_modifier_groups_org_id_fkey
ALTER TABLE ONLY public.product_modifier_groups
    ADD CONSTRAINT product_modifier_groups_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id);

-- FK CONSTRAINT: product_modifier_groups product_modifier_groups_product_id_fkey
ALTER TABLE ONLY public.product_modifier_groups
    ADD CONSTRAINT product_modifier_groups_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.products(id);

-- FK CONSTRAINT: recipes recipes_ingredient_id_fkey
ALTER TABLE ONLY public.recipes
    ADD CONSTRAINT recipes_ingredient_id_fkey FOREIGN KEY (ingredient_id) REFERENCES public.products(id);

-- FK CONSTRAINT: recipes recipes_org_id_fkey
ALTER TABLE ONLY public.recipes
    ADD CONSTRAINT recipes_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id);

-- FK CONSTRAINT: recipes recipes_product_id_fkey
ALTER TABLE ONLY public.recipes
    ADD CONSTRAINT recipes_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.products(id);

-- FK CONSTRAINT: table_requests table_requests_branch_id_fkey
ALTER TABLE ONLY public.table_requests
    ADD CONSTRAINT table_requests_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: table_requests table_requests_order_id_fkey
ALTER TABLE ONLY public.table_requests
    ADD CONSTRAINT table_requests_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id);

-- FK CONSTRAINT: table_requests table_requests_org_id_fkey
ALTER TABLE ONLY public.table_requests
    ADD CONSTRAINT table_requests_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: table_requests table_requests_table_id_fkey
ALTER TABLE ONLY public.table_requests
    ADD CONSTRAINT table_requests_table_id_fkey FOREIGN KEY (table_id) REFERENCES public.dining_tables(id);

-- FK CONSTRAINT: table_reservations table_reservations_branch_id_fkey
ALTER TABLE ONLY public.table_reservations
    ADD CONSTRAINT table_reservations_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: table_reservations table_reservations_created_by_fkey
ALTER TABLE ONLY public.table_reservations
    ADD CONSTRAINT table_reservations_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id);

-- FK CONSTRAINT: table_reservations table_reservations_org_id_fkey
ALTER TABLE ONLY public.table_reservations
    ADD CONSTRAINT table_reservations_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id);

-- FK CONSTRAINT: table_reservations table_reservations_table_id_fkey
ALTER TABLE ONLY public.table_reservations
    ADD CONSTRAINT table_reservations_table_id_fkey FOREIGN KEY (table_id) REFERENCES public.dining_tables(id);

-- ======================================================================
-- Funciones
-- ======================================================================

-- FUNCTION: add_table_items(uuid, jsonb, uuid)
CREATE FUNCTION public.add_table_items(p_order uuid, p_items jsonb, p_client uuid DEFAULT NULL::uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o orders%rowtype; it jsonb; pr products%rowtype; v_qty numeric; v_new int; v_opt jsonb; v_item uuid; v_course smallint; v_courses boolean;
begin
  select * into o from orders where id = p_order for update;
  if not found or o.status <> 'draft' or o.order_type <> 'dine_in' then raise exception 'La cuenta ya está cerrada'; end if;
  perform table_check(o);
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'El pedido no tiene ítems';
  end if;
  if p_client is not null then
    insert into table_send_batches (client_id, order_id) values (p_client, o.id) on conflict (client_id) do nothing;
    get diagnostics v_new = row_count;
    if v_new = 0 then return; end if;
  end if;
  v_courses := org_service(o.org_id, 'courses');
  for it in select * from jsonb_array_elements(p_items) loop
    v_qty := (it->>'qty')::numeric;
    v_course := case when v_courses and it->>'course' in ('1', '2', '3') then (it->>'course')::smallint end;
    if v_qty is null or v_qty <= 0 or v_qty > 1000 then raise exception 'Cantidad inválida'; end if;
    select * into pr from products
     where id = (it->>'product_id')::uuid and company_id = o.company_id and is_active and is_sellable and deleted_at is null;
    if not found then raise exception 'Producto no disponible'; end if;
    if pr.sold_out then raise exception 'SOLD_OUT:%', pr.name; end if;
    v_opt := item_options_check(pr.id, it->'options');
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate, notes, course, held)
    values (o.org_id, o.id, pr.id, pr.name || coalesce(' · ' || (v_opt->>'label'), ''), v_qty,
            pr.unit_price + (v_opt->>'delta')::numeric, pr.tax_rate,
            nullif(left(trim(coalesce(it->>'notes', '')), 200), ''), v_course,
            coalesce(v_course, 1) > 1 and not exists (select 1 from order_items x where x.order_id = o.id and x.course = v_course and x.fired_at is not null))
    returning id into v_item;
    insert into order_item_modifiers (org_id, order_item_id, option_id, name, price_delta)
    select o.org_id, v_item, mo.id, mo.name, mo.price_delta from modifier_options mo
     where mo.id in (select x::uuid from jsonb_array_elements_text(v_opt->'ids') x);
  end loop;
end $$;

-- FUNCTION: can_charge_tables(uuid)
CREATE FUNCTION public.can_charge_tables(p_branch uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$ select has_branch_role(p_branch, '{waiter}') and has_perm('tables.charge', p_branch); $$;

-- FUNCTION: can_serve_tables(uuid)
CREATE FUNCTION public.can_serve_tables(p_branch uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select is_branch_manager(p_branch) or has_branch_role(p_branch, '{waiter,cashier}');
$$;

-- FUNCTION: can_supplies(uuid)
CREATE FUNCTION public.can_supplies(p_branch uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$ select is_branch_manager(p_branch) or has_branch_role(p_branch, '{storekeeper,kitchen}'); $$;

-- FUNCTION: close_table(uuid, numeric, numeric)
CREATE FUNCTION public.close_table(p_order uuid, p_tip numeric, p_discount numeric DEFAULT 0) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o orders%rowtype; v_pct numeric := coalesce(p_discount, 0); v_cap numeric; v_full numeric;
begin
  select * into o from orders where id = p_order for update;
  if not found or o.status <> 'draft' then raise exception 'La cuenta ya está cerrada'; end if;
  perform table_check(o, 'tables.close');
  if coalesce(p_tip, 0) < 0 then raise exception 'Propina inválida'; end if;
  if coalesce(p_tip, 0) > 0 and not org_service(o.org_id, 'tips') then raise exception 'SERVICE_OFF'; end if;
  if v_pct < 0 or v_pct >= 100 then raise exception 'Descuento inválido'; end if;
  if v_pct > 0 then
    if not has_perm('tables.discount', o.branch_id) then raise exception 'PERM_DENIED'; end if;
    v_cap := my_limit('discount_pct', o.branch_id);
    if v_cap is not null and v_pct > v_cap then raise exception 'DISCOUNT_OVER_LIMIT:%', v_cap; end if;
    select coalesce(sum(line_total), 0) into v_full from order_items where order_id = o.id and kitchen_status is distinct from 'cancelled';
    update order_items set unit_price = round(unit_price * (1 - v_pct / 100), 2) where order_id = o.id;
    update orders set notes = concat_ws(' · ', nullif(notes, ''), 'Descuento ' || v_pct || '%') where id = o.id;
    insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
    values (o.org_id, o.branch_id, 'orders', o.id, 'sale_discount', auth.uid(),
            jsonb_build_object('pct', v_pct, 'amount', round(v_full - (select coalesce(sum(line_total), 0) from order_items where order_id = o.id and kitchen_status is distinct from 'cancelled'), 2)));
  end if;
  update orders set tip_amount = round(coalesce(p_tip, 0), 2), status = 'confirmed' where id = o.id;
end $$;

-- FUNCTION: close_table_split(uuid, uuid[], numeric, numeric)
CREATE FUNCTION public.close_table_split(p_order uuid, p_items uuid[], p_tip numeric DEFAULT 0, p_discount numeric DEFAULT 0) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o orders%rowtype; v_new uuid; v_pct numeric := coalesce(p_discount, 0); v_cap numeric; v_full numeric; v_n int; v_left int;
begin
  select * into o from orders where id = p_order for update;
  if not found or o.status <> 'draft' or o.order_type <> 'dine_in' then raise exception 'La cuenta ya está cerrada'; end if;
  perform table_check(o, 'tables.split');
  if not org_service(o.org_id, 'split') then raise exception 'SERVICE_OFF'; end if;
  if not org_writable(o.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if coalesce(p_tip, 0) < 0 then raise exception 'Propina inválida'; end if;
  if coalesce(p_tip, 0) > 0 and not org_service(o.org_id, 'tips') then raise exception 'SERVICE_OFF'; end if;
  if v_pct < 0 or v_pct >= 100 then raise exception 'Descuento inválido'; end if;
  select count(*) into v_n from order_items where order_id = o.id and id = any(coalesce(p_items, '{}')) and kitchen_status is distinct from 'cancelled';
  if v_n = 0 or v_n <> coalesce(array_length(p_items, 1), 0) then raise exception 'SPLIT_ITEMS'; end if;
  select count(*) into v_left from order_items where order_id = o.id and kitchen_status is distinct from 'cancelled' and id <> all(p_items);
  if v_left = 0 then raise exception 'SPLIT_ALL'; end if;
  if v_pct > 0 then
    if not has_perm('tables.discount', o.branch_id) then raise exception 'PERM_DENIED'; end if;
    v_cap := my_limit('discount_pct', o.branch_id);
    if v_cap is not null and v_pct > v_cap then raise exception 'DISCOUNT_OVER_LIMIT:%', v_cap; end if;
  end if;
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, guests, notes)
  values (o.branch_id, o.customer_id, o.vendor_id, 'cash', o.currency, 'counter', null, o.notes)
  returning id into v_new;
  update order_items set order_id = v_new where order_id = o.id and id = any(p_items);
  if v_pct > 0 then
    select coalesce(sum(line_total), 0) into v_full from order_items where order_id = v_new and kitchen_status is distinct from 'cancelled';
    update order_items set unit_price = round(unit_price * (1 - v_pct / 100), 2) where order_id = v_new;
    update orders set notes = concat_ws(' · ', nullif(notes, ''), 'Descuento ' || v_pct || '%') where id = v_new;
    insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
    values (o.org_id, o.branch_id, 'orders', v_new, 'sale_discount', auth.uid(),
            jsonb_build_object('pct', v_pct, 'amount', round(v_full - (select coalesce(sum(line_total), 0) from order_items where order_id = v_new and kitchen_status is distinct from 'cancelled'), 2)));
  end if;
  update orders set tip_amount = round(coalesce(p_tip, 0), 2), status = 'confirmed', order_type = 'dine_in', table_id = o.table_id where id = v_new;
  insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
  values (o.org_id, o.branch_id, 'orders', v_new, 'table_split', auth.uid(), jsonb_build_object('from', o.id, 'items', v_n));
  return v_new;
end $$;

-- FUNCTION: delete_modifier_group(uuid)
CREATE FUNCTION public.delete_modifier_group(p_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare g modifier_groups%rowtype;
begin
  select * into g from modifier_groups where id = p_id;
  if not found or not can_manage_catalog(g.company_id) or not has_perm_company('products.edit', g.company_id) then raise exception 'PERM_DENIED'; end if;
  update order_item_modifiers set option_id = null where option_id in (select id from modifier_options where group_id = g.id);
  delete from product_modifier_groups where group_id = g.id;
  delete from modifier_groups where id = g.id;
end $$;

-- FUNCTION: dispatch_mark(uuid, text)
CREATE FUNCTION public.dispatch_mark(p_order uuid, p_note text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o orders%rowtype; v_since timestamptz;
begin
  select * into o from orders where id = p_order;
  if not found or o.status <> 'confirmed' then raise exception 'DISPATCH_INVALID'; end if;
  if not (can_stock(o.branch_id) or has_branch_role(o.branch_id, '{delivery}')) then raise exception 'PERM_DENIED'; end if;
  select dispatch_since into v_since from branches where id = o.branch_id;
  if v_since is null then raise exception 'DISPATCH_OFF'; end if;
  insert into order_dispatches (order_id, org_id, branch_id, delivered_by, note)
  values (o.id, o.org_id, o.branch_id, auth.uid(), nullif(left(trim(coalesce(p_note, '')), 200), ''))
  on conflict (order_id) do nothing;
end $$;

-- FUNCTION: dispatch_queue(uuid, boolean)
CREATE FUNCTION public.dispatch_queue(p_branch uuid, p_done boolean DEFAULT false) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_since timestamptz; v_sku boolean;
begin
  if not (can_stock(p_branch) or has_branch_role(p_branch, '{delivery}')) then raise exception 'PERM_DENIED'; end if;
  select dispatch_since into v_since from branches where id = p_branch; v_sku := has_perm('products.see_code', p_branch);
  return jsonb_build_object(
    'enabled', v_since is not null,
    'manager', is_branch_manager(p_branch),
    'orders', case when v_since is null then '[]'::jsonb else coalesce((
      select jsonb_agg(x order by (x->>'at') desc) from (
        select jsonb_build_object(
          'id', o.id, 'at', coalesce(o.confirmed_at, o.created_at), 'total', o.total_amount, 'currency', o.currency,
          'customer', case when c.is_walk_in then null else c.name end, 'phone', case when c.is_walk_in then null else c.phone end,
          'vendor', (select coalesce(p.full_name, '') from profiles p where p.id = o.vendor_id),
          'notes', o.notes,
          'items', (select coalesce(jsonb_agg(jsonb_build_object('description', i.description, 'qty', i.qty, 'sku', case when v_sku then pr.sku end) order by i.created_at), '[]'::jsonb)
                      from order_items i join products pr on pr.id = i.product_id
                     where i.order_id = o.id and pr.product_type in ('good', 'combo')),
          'delivered_at', d.delivered_at,
          'delivered_by', (select coalesce(p.full_name, '') from profiles p where p.id = d.delivered_by),
          'note', d.note) as x
          from orders o
          left join customers c on c.id = o.customer_id
          left join order_dispatches d on d.order_id = o.id
         where o.branch_id = p_branch and o.status = 'confirmed' and o.deleted_at is null
           and o.order_type in ('counter', 'takeaway')
           and o.approval_status in ('auto_approved', 'approved')
           and coalesce(o.confirmed_at, o.created_at) >= v_since
           and (d.order_id is not null) = p_done
           and exists (select 1 from order_items i join products pr on pr.id = i.product_id
                        where i.order_id = o.id and pr.product_type in ('good', 'combo'))
         order by coalesce(o.confirmed_at, o.created_at) desc
         limit case when p_done then 50 else 200 end) t), '[]'::jsonb) end);
end $$;

-- FUNCTION: dispatch_set(uuid, boolean)
CREATE FUNCTION public.dispatch_set(p_branch uuid, p_on boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_branch_manager(p_branch) then raise exception 'PERM_DENIED'; end if;
  update branches set dispatch_since = case when p_on then coalesce(dispatch_since, now()) else null end, updated_at = now()
   where id = p_branch;
end $$;

-- FUNCTION: fire_course(uuid, integer)
CREATE FUNCTION public.fire_course(p_order uuid, p_course integer) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o orders%rowtype; v_n int;
begin
  select * into o from orders where id = p_order for update;
  if not found or o.status <> 'draft' then raise exception 'La cuenta ya está cerrada'; end if;
  perform table_check(o, 'tables.fire');
  if p_course not in (2, 3) then raise exception 'COURSE_INVALID'; end if;
  update order_items set held = false, fired_at = now() where order_id = o.id and course = p_course and held;
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- FUNCTION: get_kitchen_queue(uuid, text)
CREATE FUNCTION public.get_kitchen_queue(p_branch uuid, p_station text DEFAULT NULL::text) RETURNS TABLE(item_id uuid, order_id uuid, order_type public.order_type, table_name text, description text, qty numeric, notes text, modifiers text, station text, kitchen_status public.kitchen_status, created_at timestamp with time zone, ticket_no integer, course smallint, waiter text, guests integer, order_notes text, order_at timestamp with time zone, cancelled_at timestamp with time zone)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select oi.id, o.id, o.order_type, coalesce(t.name, st.name), oi.description, oi.qty, oi.notes, null::text,
         coalesce(oi.station, p.kitchen_station), oi.kitchen_status, coalesce(oi.fired_at, oi.created_at), o.ticket_no, oi.course,
         nullif(trim(pr.full_name), ''), o.guests, nullif(trim(o.notes), ''), o.created_at, oi.cancelled_at
    from order_items oi
    join orders o on o.id = oi.order_id
    join products p on p.id = oi.product_id
    left join dining_tables t on t.id = o.table_id
    left join dining_tables st on st.id = o.service_table_id
    left join profiles pr on pr.id = o.vendor_id
   where o.branch_id = p_branch and not oi.held
     and ((o.status <> 'cancelled' and oi.kitchen_status in ('pending','preparing','ready'))
          or (oi.kitchen_status = 'cancelled' and oi.cancelled_at > now() - interval '15 minutes'))
     and (p_station is null or coalesce(oi.station, p.kitchen_station) = p_station)
     and (is_branch_manager(p_branch) or has_branch_role(p_branch, '{kitchen,waiter}'))
   order by coalesce(oi.fired_at, oi.created_at), o.id, oi.course nulls first, oi.description, oi.id;
$$;

-- FUNCTION: guard_draft_children()
CREATE FUNCTION public.guard_draft_children() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_order uuid := coalesce(new.order_id, old.order_id);
begin
  if current_setting('veltrix.purge', true) = 'on' then return coalesce(new, old); end if;
  if tg_op = 'UPDATE' and tg_table_name = 'installments' and current_setting('veltrix.reschedule', true) = 'on'
     and (to_jsonb(new) - 'due_date') = (to_jsonb(old) - 'due_date') then
    return new;
  end if;
  if tg_op = 'UPDATE' and tg_table_name = 'order_items'
     and (to_jsonb(new) - array['kitchen_status', 'line_total', 'ready_at', 'prep_at', 'cancelled_at', 'station']) = (to_jsonb(old) - array['kitchen_status', 'line_total', 'ready_at', 'prep_at', 'cancelled_at', 'station']) then
    return new;
  end if;
  if exists (select 1 from orders where id = v_order and status <> 'draft') then
    raise exception 'El pedido ya está confirmado: no se puede modificar';
  end if;
  return coalesce(new, old);
end $$;

-- FUNCTION: item_options_check(uuid, jsonb)
CREATE FUNCTION public.item_options_check(p_product uuid, p_options jsonb) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_ids uuid[] := '{}'; v_name text; g record; n int; v_bad int;
begin
  if not coalesce(org_service((select org_id from products where id = p_product), 'mods'), false) then
    return jsonb_build_object('delta', 0, 'label', null, 'ids', '[]'::jsonb);
  end if;
  if p_options is not null and jsonb_typeof(p_options) = 'array' then
    select coalesce(array_agg(distinct x::uuid), '{}') into v_ids from jsonb_array_elements_text(p_options) x;
  end if;
  select name into v_name from products where id = p_product;
  select count(*) into v_bad from unnest(v_ids) i
   where not exists (select 1 from modifier_options o join product_modifier_groups pg on pg.group_id = o.group_id
                      where o.id = i and pg.product_id = p_product);
  if v_bad > 0 then raise exception 'OPTIONS_INVALID:%', v_name; end if;
  for g in select mg.id, mg.name, mg.min_select, mg.max_select from product_modifier_groups pg
             join modifier_groups mg on mg.id = pg.group_id where pg.product_id = p_product loop
    select count(*) into n from modifier_options o where o.group_id = g.id and o.id = any(v_ids);
    if n < g.min_select then raise exception 'OPTIONS_REQUIRED:%', v_name; end if;
    if g.max_select > 0 and n > g.max_select then raise exception 'OPTIONS_INVALID:%', v_name; end if;
  end loop;
  return (select jsonb_build_object(
      'delta', coalesce(sum(o.price_delta), 0),
      'label', string_agg(o.name, ', ' order by mg.sort, mg.name, o.sort, o.name),
      'ids', coalesce(jsonb_agg(o.id), '[]'::jsonb))
    from modifier_options o join modifier_groups mg on mg.id = o.group_id where o.id = any(v_ids));
end $$;

-- FUNCTION: kitchen_item_codes(uuid, uuid[])
CREATE FUNCTION public.kitchen_item_codes(p_branch uuid, p_items uuid[]) RETURNS TABLE(item_id uuid, sku text)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select oi.id, pr.sku
    from order_items oi
    join orders o on o.id = oi.order_id
    join products pr on pr.id = oi.product_id
   where o.branch_id = p_branch and oi.id = any(p_items)
     and has_perm('products.see_code', p_branch)
     and (is_branch_manager(p_branch) or has_branch_role(p_branch, '{kitchen,waiter}'));
$$;

-- FUNCTION: kitchen_menu(uuid)
CREATE FUNCTION public.kitchen_menu(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_company uuid;
begin
  if not (is_branch_manager(p_branch) or has_branch_role(p_branch, '{kitchen,supervisor}')) then raise exception 'Sin permiso'; end if;
  select company_id into v_company from branches where id = p_branch;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'sold_out', p.sold_out, 'station', p.kitchen_station)
                                    order by p.kitchen_station is null, p.name), '[]'::jsonb)
            from products p
           where p.company_id = v_company and p.is_active and p.is_sellable and p.deleted_at is null
             and p.product_type in ('good', 'combo'));
end $$;

-- FUNCTION: kitchen_products(uuid)
CREATE FUNCTION public.kitchen_products(p_company uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not can_manage_catalog(p_company) then raise exception 'Sin permiso'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name', name, 'station', kitchen_station) order by name), '[]'::jsonb)
            from products where company_id = p_company and deleted_at is null and is_active and product_type in ('good','combo'));
end $$;

-- FUNCTION: log_order_item_event()
CREATE FUNCTION public.log_order_item_event() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r order_items%rowtype; v_ev text; v_from text; v_detail jsonb;
begin
  begin
    if tg_op = 'INSERT' then
      if new.kitchen_status is null then return null; end if;
      r := new; v_ev := case when new.held then 'held' else 'sent' end;
    elsif tg_op = 'DELETE' then
      if old.kitchen_status is null then return null; end if;
      r := old; v_ev := 'removed'; v_from := old.kitchen_status::text;
    else
      r := new;
      if new.order_id is distinct from old.order_id then
        v_ev := 'moved'; v_detail := jsonb_build_object('from_order', old.order_id);
      elsif old.held and not new.held then
        v_ev := 'fired';
      elsif new.kitchen_status is distinct from old.kitchen_status and new.kitchen_status is not null then
        v_ev := new.kitchen_status::text; v_from := old.kitchen_status::text;
      else
        return null;
      end if;
    end if;
    insert into order_item_events (org_id, branch_id, order_id, item_id, event, from_status, description, qty, actor_id, detail)
    select r.org_id, o.branch_id, r.order_id, r.id, v_ev, v_from, r.description, r.qty, auth.uid(), v_detail
      from orders o where o.id = r.order_id;
  exception when others then null;
  end;
  return null;
end $$;

-- FUNCTION: meal_window_now(uuid, uuid)
CREATE FUNCTION public.meal_window_now(p_company uuid, p_branch uuid, OUT k text, OUT started timestamp with time zone) RETURNS record
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w jsonb; v_tz text; v_now timestamp; v_t time; x text; v_from time; v_to time; v_start timestamp;
begin
  select meal_windows into w from companies where id = p_company;
  select coalesce(timezone, 'UTC') into v_tz from branches where id = p_branch;
  v_now := now() at time zone coalesce(v_tz, 'UTC');
  v_t := v_now::time;
  foreach x in array array['breakfast', 'lunch', 'dinner'] loop
    if coalesce((w->x->>'on')::boolean, false) and w->x->>'from' is not null and w->x->>'to' is not null then
      v_from := (w->x->>'from')::time; v_to := (w->x->>'to')::time;
      if (v_from < v_to and v_t >= v_from and v_t < v_to) or (v_from > v_to and (v_t >= v_from or v_t < v_to)) then
        v_start := date_trunc('day', v_now) + v_from;
        if v_from > v_to and v_t < v_to then v_start := v_start - interval '1 day'; end if;
        k := x; started := v_start at time zone coalesce(v_tz, 'UTC');
        return;
      end if;
    end if;
  end loop;
end $$;

-- FUNCTION: merge_tables(uuid, uuid)
CREATE FUNCTION public.merge_tables(p_order uuid, p_into uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare a orders%rowtype; b orders%rowtype; v_from text; v_to text;
begin
  if p_order = p_into then raise exception 'MERGE_SAME'; end if;
  perform 1 from orders where id in (p_order, p_into) order by id for update;
  select * into a from orders where id = p_order;
  select * into b from orders where id = p_into;
  if a.id is null or b.id is null or a.status <> 'draft' or b.status <> 'draft' or a.order_type <> 'dine_in' or b.order_type <> 'dine_in' then
    raise exception 'La cuenta ya está cerrada';
  end if;
  if a.branch_id <> b.branch_id then raise exception 'MERGE_BRANCH'; end if;
  perform table_check(a, 'tables.merge');
  perform table_check(b);
  if not org_writable(a.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  select name into v_from from dining_tables where id = a.table_id;
  select name into v_to from dining_tables where id = b.table_id;
  update order_items set order_id = b.id where order_id = a.id;
  update table_requests set order_id = b.id where order_id = a.id;
  update table_send_batches set order_id = b.id where order_id = a.id;
  update orders set guests = nullif(coalesce(b.guests, 0) + coalesce(a.guests, 0), 0),
                    notes = nullif(concat_ws(' · ', nullif(trim(coalesce(b.notes, '')), ''), nullif(trim(coalesce(a.notes, '')), '')), '')
   where id = b.id;
  update orders set status = 'cancelled' where id = a.id;
  insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
  values (a.org_id, a.branch_id, 'orders', b.id, 'table_merge', auth.uid(),
          jsonb_build_object('from_order', a.id, 'from_table', a.table_id, 'to_table', b.table_id, 'from_name', v_from, 'to_name', v_to));
end $$;

-- FUNCTION: modifier_groups_admin(uuid)
CREATE FUNCTION public.modifier_groups_admin(p_company uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not can_manage_catalog(p_company) then raise exception 'PERM_DENIED'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', mg.id, 'name', mg.name, 'min', mg.min_select, 'max', mg.max_select,
      'options', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'name', o.name, 'price', o.price_delta) order by o.sort, o.name), '[]'::jsonb)
                    from modifier_options o where o.group_id = mg.id),
      'products', (select coalesce(jsonb_agg(pg.product_id), '[]'::jsonb) from product_modifier_groups pg
                    join products p on p.id = pg.product_id and p.deleted_at is null where pg.group_id = mg.id))
    order by mg.sort, mg.name) from modifier_groups mg where mg.company_id = p_company), '[]'::jsonb);
end $$;

-- FUNCTION: my_can_charge_tables()
CREATE FUNCTION public.my_can_charge_tables() RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$ select exists (select 1 from memberships m where m.user_id = auth.uid() and m.is_active and m.deleted_at is null
                       and m.branch_id is not null and can_charge_tables(m.branch_id)); $$;

-- FUNCTION: my_service_alerts(timestamp with time zone)
CREATE FUNCTION public.my_service_alerts(p_since timestamp with time zone) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_now timestamptz := now(); v_since timestamptz; v_out jsonb := '[]'::jsonb; b record; v_owner boolean; v_waiter boolean;
  a_kn boolean; a_tn boolean; a_pr boolean; a_rd boolean; a_tg boolean; a_lt boolean; a_vd boolean; v_any boolean := false;
begin
  if auth.uid() is null then return null; end if;
  v_since := greatest(coalesce(p_since, v_now), v_now - interval '3 minutes');
  for b in select br.id, br.org_id from branches br join companies c on c.id = br.company_id
            where br.deleted_at is null and c.deleted_at is null and 'restaurant' = any(c.business_categories)
              and (is_org_owner(br.org_id) or exists (select 1 from memberships m where m.user_id = auth.uid() and m.is_active and m.deleted_at is null
                     and (m.branch_id = br.id or (m.branch_id is null and m.org_id = br.org_id and m.role in ('owner', 'manager')))))
  loop
    v_any := true;
    v_owner := is_org_owner(b.org_id);
    v_waiter := has_branch_role(b.id, '{waiter}') and not is_branch_manager(b.id);
    a_kn := has_perm('kitchen.alert_new', b.id); a_tn := has_perm('tables.alert_new', b.id);
    a_pr := has_perm('tables.alert_preparing', b.id); a_rd := has_perm('tables.alert_ready', b.id);
    a_tg := has_perm('tables.alert_togo', b.id); a_lt := has_perm('kitchen.alert_late', b.id); a_vd := has_perm('kitchen.alert_void', b.id);
    if p_since is null then continue; end if;
    v_out := v_out || coalesce((
      select jsonb_agg(e) from (
        select jsonb_build_object('k', case when o.order_type = 'dine_in' and a_tn and (not a_kn or v_owner) then 'table_new' else 'kitchen_new' end,
                 'id', o.id, 'title', coalesce(t.name, '#' || o.ticket_no::text), 'type', o.order_type, 'n', sum(oi.qty),
                 'opt', v_owner and not (o.order_type = 'dine_in' and a_tn), 'mine', o.vendor_id = auth.uid()) e
          from order_items oi join orders o on o.id = oi.order_id left join dining_tables t on t.id = o.table_id
         where o.branch_id = b.id and o.status <> 'cancelled' and o.created_at > v_now - interval '1 day'
           and oi.kitchen_status = 'pending' and not oi.held and coalesce(oi.fired_at, oi.created_at) > v_since
           and (a_kn or (a_tn and o.order_type = 'dine_in'))
         group by o.id, t.name
        union all
        select jsonb_build_object('k', x.k, 'id', o.id, 'title', coalesce(t.name, '#' || o.ticket_no::text), 'type', o.order_type,
                 'n', sum(oi.qty), 'items', string_agg(oi.description, ', '), 'opt', v_owner)
          from order_items oi join orders o on o.id = oi.order_id left join dining_tables t on t.id = o.table_id
          cross join lateral (select case when oi.ready_at > v_since and oi.kitchen_status in ('ready', 'served') then 'ready'
                                          when oi.prep_at > v_since and oi.kitchen_status = 'preparing' then 'preparing' end k) x
         where o.branch_id = b.id and o.status <> 'cancelled' and o.created_at > v_now - interval '1 day' and o.order_type = 'dine_in'
           and x.k is not null and ((x.k = 'ready' and a_rd) or (x.k = 'preparing' and a_pr))
           and (not v_waiter or o.vendor_id = auth.uid())
         group by o.id, t.name, x.k
        union all
        select jsonb_build_object('k', 'togo', 'id', o.id, 'title', coalesce('#' || o.ticket_no::text, ''), 'type', o.order_type, 'n', sum(oi.qty))
          from order_items oi join orders o on o.id = oi.order_id
         where a_tg and o.branch_id = b.id and o.status <> 'cancelled' and o.order_type <> 'dine_in' and o.created_at > v_now - interval '1 day'
           and oi.kitchen_status is not null and oi.kitchen_status <> 'cancelled'
         group by o.id
        having bool_and(oi.kitchen_status in ('ready', 'served')) and max(oi.ready_at) > v_since
        union all
        select jsonb_build_object('k', 'void', 'id', o.id, 'title', coalesce(t.name, '#' || o.ticket_no::text), 'type', o.order_type,
                 'n', sum(oi.qty), 'items', string_agg(oi.qty::int::text || '× ' || oi.description, ', '), 'opt', v_owner)
          from order_items oi join orders o on o.id = oi.order_id left join dining_tables t on t.id = o.table_id
         where a_vd and o.branch_id = b.id and o.created_at > v_now - interval '1 day'
           and oi.kitchen_status = 'cancelled' and not oi.held and oi.cancelled_at > v_since
         group by o.id, t.name
        union all
        select jsonb_build_object('k', 'late', 'id', o.id, 'title', coalesce(t.name, '#' || o.ticket_no::text), 'type', o.order_type, 'n', sum(oi.qty))
          from order_items oi join orders o on o.id = oi.order_id left join dining_tables t on t.id = o.table_id
         where a_lt and o.branch_id = b.id and o.status <> 'cancelled' and o.created_at > v_now - interval '1 day'
           and oi.kitchen_status in ('pending', 'preparing') and not oi.held
           and coalesce(oi.fired_at, oi.created_at) + interval '20 minutes' > v_since
           and coalesce(oi.fired_at, oi.created_at) + interval '20 minutes' <= v_now
         group by o.id, t.name
      ) s), '[]'::jsonb);
  end loop;
  return jsonb_build_object('now', v_now, 'on', v_any, 'events', v_out);
end $$;

-- FUNCTION: my_supplies_access()
CREATE FUNCTION public.my_supplies_access() RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (select 1 from memberships m where m.user_id = auth.uid() and m.is_active and m.deleted_at is null
                   and m.branch_id is not null and can_supplies(m.branch_id) and has_perm('supplies.view', m.branch_id));
$$;

-- FUNCTION: my_supplies_branches()
CREATE FUNCTION public.my_supplies_branches() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name) order by b.name), '[]'::jsonb)
    from branches b
   where b.deleted_at is null and b.org_id = (select org_id from profiles where id = auth.uid())
     and can_supplies(b.id) and has_perm('supplies.view', b.id);
$$;

-- FUNCTION: open_table(uuid, integer)
CREATE FUNCTION public.open_table(p_table uuid, p_guests integer DEFAULT NULL::integer) RETURNS uuid
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
declare t dining_tables%rowtype; v_id uuid; v_cur char(3);
begin
  select * into t from dining_tables where id = p_table and is_active;
  if not found then raise exception 'Mesa inexistente'; end if;
  select id into v_id from orders where table_id = p_table and status = 'draft';
  if v_id is not null then return v_id; end if;           -- ya estaba abierta
  select c.base_currency into v_cur from companies c where c.id = t.company_id;
  insert into orders (branch_id, org_id, company_id, customer_id, vendor_id, payment_condition,
                      currency, order_type, table_id, guests)
  values (t.branch_id, t.org_id, t.company_id, walk_in_customer(t.branch_id), auth.uid(), 'cash',
          v_cur, 'dine_in', p_table, p_guests)
  returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: open_table_order(uuid, integer)
CREATE FUNCTION public.open_table_order(p_table uuid, p_guests integer DEFAULT NULL::integer) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare t dining_tables%rowtype; v_id uuid; v_cur char(3);
begin
  select * into t from dining_tables where id = p_table and is_active;
  if not found then raise exception 'Mesa inexistente'; end if;
  if not can_serve_tables(t.branch_id) then raise exception 'Sin permiso'; end if;
  if not org_writable(t.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  select id into v_id from orders where table_id = p_table and status = 'draft';
  if v_id is not null then return v_id; end if;
  select base_currency into v_cur from companies where id = t.company_id;
  perform ensure_default_warehouse(t.branch_id);
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, table_id, guests)
  values (t.branch_id, walk_in_customer(t.branch_id), auth.uid(), 'cash', v_cur, 'dine_in', t.id,
          case when p_guests > 0 then p_guests end)
  returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: order_item_history(uuid)
CREATE FUNCTION public.order_item_history(p_order uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o orders%rowtype;
begin
  select * into o from orders where id = p_order;
  if not found then raise exception 'Pedido inexistente'; end if;
  if not has_perm('tables.history', o.branch_id) then raise exception 'PERM_DENIED'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('at', e.created_at, 'event', e.event, 'from', e.from_status, 'description', e.description,
             'qty', e.qty, 'by', coalesce(nullif(trim(pf.full_name), ''), null),
             'from_table', (select t.name from orders o2 join dining_tables t on t.id = o2.table_id where o2.id = (e.detail->>'from_order')::uuid))
           order by e.created_at, e.id)
      from order_item_events e left join profiles pf on pf.id = e.actor_id
     where e.order_id = p_order or e.item_id in (select id from order_items where order_id = p_order)), '[]'::jsonb);
end $$;

-- FUNCTION: order_items_portions()
CREATE FUNCTION public.order_items_portions() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_branch uuid; v_left int; v_need numeric;
begin
  if new.product_id is null or current_setting('veltrix.portions_skip', true) = 'on' then return new; end if;
  if not exists (select 1 from products where id = new.product_id and portions is not null) then return new; end if;
  if tg_op = 'UPDATE' and new.product_id = old.product_id and new.qty <= old.qty then return new; end if;
  select branch_id into v_branch from orders where id = new.order_id;
  v_left := portions_left(new.product_id, v_branch);
  if v_left is null then return new; end if;
  v_need := new.qty - case when tg_op = 'UPDATE' and new.product_id = old.product_id then old.qty else 0 end;
  if v_need > v_left then
    raise exception 'SOLD_OUT:%', (select name from products where id = new.product_id);
  end if;
  return new;
end $$;

-- FUNCTION: portions_admin(uuid)
CREATE FUNCTION public.portions_admin(p_company uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not exists (select 1 from companies where id = p_company and org_id = (select org_id from profiles where id = auth.uid())) then raise exception 'PERM_DENIED'; end if;
  return jsonb_build_object(
    'can', has_perm_company('store.portions', p_company),
    'windows', (select meal_windows from companies where id = p_company),
    'portions', (select coalesce(jsonb_object_agg(id, portions), '{}'::jsonb) from products
                  where company_id = p_company and portions is not null and deleted_at is null));
end $$;

-- FUNCTION: portions_left(uuid, uuid)
CREATE FUNCTION public.portions_left(p_product uuid, p_branch uuid) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare pr products%rowtype; v_tz text; v_now timestamp; v_cap int; v_start timestamptz; v_used numeric; wk text; ws timestamptz;
begin
  select * into pr from products where id = p_product;
  if not found or pr.portions is null or coalesce(pr.portions->>'mode', 'none') not in ('day', 'window') then return null; end if;
  if pr.portions->>'mode' = 'day' then
    select coalesce(timezone, 'UTC') into v_tz from branches where id = p_branch;
    v_now := now() at time zone coalesce(v_tz, 'UTC');
    v_cap := coalesce((pr.portions->>'day')::int, 0);
    v_start := date_trunc('day', v_now) at time zone coalesce(v_tz, 'UTC');
  else
    select k, started into wk, ws from meal_window_now(pr.company_id, p_branch);
    if wk is null then return 0; end if;
    v_cap := coalesce((pr.portions->>wk)::int, 0);
    v_start := ws;
  end if;
  if v_cap <= 0 then return 0; end if;
  select coalesce(sum(i.qty), 0) into v_used
    from order_items i join orders o on o.id = i.order_id
   where i.product_id = p_product and o.branch_id = p_branch and o.status <> 'cancelled'
     and i.kitchen_status is distinct from 'cancelled' and i.created_at >= v_start;
  return greatest(v_cap - floor(v_used)::int, 0);
end $$;

-- FUNCTION: pos_tables(uuid)
CREATE FUNCTION public.pos_tables(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not can_sell(p_branch) then raise exception 'Sin permiso para vender en esta sucursal'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name) order by length(t.name), t.name)
                     from dining_tables t where t.branch_id = p_branch and t.is_active), '[]'::jsonb);
end $$;

-- FUNCTION: product_mods_json(uuid)
CREATE FUNCTION public.product_mods_json(p_product uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object('id', mg.id, 'name', mg.name, 'min', mg.min_select, 'max', mg.max_select,
           'options', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'name', o.name, 'price', o.price_delta) order by o.sort, o.name), '[]'::jsonb)
                         from modifier_options o where o.group_id = mg.id))
         order by mg.sort, mg.name), '[]'::jsonb)
    from product_modifier_groups pg join modifier_groups mg on mg.id = pg.group_id
   where pg.product_id = p_product and org_service(pg.org_id, 'mods')
     and exists (select 1 from modifier_options o where o.group_id = mg.id);
$$;

-- FUNCTION: product_recipe(uuid)
CREATE FUNCTION public.product_recipe(p_product uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare p products%rowtype;
begin
  select * into p from products where id = p_product and deleted_at is null;
  if not found or not can_manage_catalog(p.company_id) then raise exception 'PERM_DENIED'; end if;
  return jsonb_build_object('price', p.unit_price,
    'items', (select coalesce(jsonb_agg(jsonb_build_object('ingredient_id', i.id, 'name', i.name, 'unit', i.unit, 'qty', r.qty, 'cost', i.cost) order by i.name), '[]'::jsonb)
                from recipes r join products i on i.id = r.ingredient_id where r.product_id = p.id));
end $$;

-- FUNCTION: public_ready_screen(text)
CREATE FUNCTION public.public_ready_screen(p_token text) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_company uuid;
begin
  if coalesce(length(p_token), 0) < 20 then return null; end if;
  select * into b from branches where screen_token = p_token and deleted_at is null;
  if not found or not org_writable(b.org_id) or not org_service(b.org_id, 'tickets') then return null; end if;
  v_company := b.company_id;
  return jsonb_build_object(
    'name', coalesce((select name from stores where branch_id = b.id order by is_published desc limit 1), (select legal_name from companies where id = b.company_id)),
    'currency', (select base_currency from companies where id = v_company),
    'brand', org_service(b.org_id, 'screen_brand'),
    'preparing', coalesce((select jsonb_agg(o.ticket_no order by o.ticket_no) from orders o
        where o.branch_id = b.id and o.status = 'confirmed' and o.ticket_no is not null and o.confirmed_at > now() - interval '12 hours'
          and exists (select 1 from order_items i where i.order_id = o.id and i.kitchen_status in ('pending', 'preparing'))), '[]'::jsonb),
    -- El último pedido terminado por cocina (mesa o con número): queda en pantalla hasta que se termina el siguiente
    'ready', coalesce((select jsonb_agg(x.label) from (
        select case when o.order_type = 'dine_in' then coalesce(t.name, '—') else coalesce(st.name, o.ticket_no::text) end as label
          from orders o left join dining_tables t on t.id = o.table_id left join dining_tables st on st.id = o.service_table_id
         where o.branch_id = b.id and o.status <> 'cancelled' and o.created_at > now() - interval '12 hours'
           and (o.order_type = 'dine_in' or o.ticket_no is not null or o.service_table_id is not null)
           and exists (select 1 from order_items i where i.order_id = o.id and i.kitchen_status in ('ready', 'served') and i.ready_at is not null)
           and not exists (select 1 from order_items i where i.order_id = o.id and i.kitchen_status in ('pending', 'preparing') and not i.held)
         order by (select max(i.ready_at) from order_items i where i.order_id = o.id) desc nulls last
         limit 1) x), '[]'::jsonb),
    'products', coalesce((select jsonb_agg(jsonb_build_object('name', x.name, 'price', x.unit_price, 'photo', x.photo_path) order by x.name)
        from (select p.name, p.unit_price, p.photo_path from products p
               where p.company_id = v_company and p.in_store and p.is_active and p.is_sellable and p.deleted_at is null
                 and p.photo_path is not null and not p.sold_out
                 and coalesce(portions_left(p.id, b.id), 1) > 0
                 and (not p.track_stock or exists (select 1 from stock_levels sl join warehouses w on w.id = sl.warehouse_id
                                                    where w.branch_id = b.id and sl.product_id = p.id and sl.qty > 0))
               order by p.name limit 60) x), '[]'::jsonb));
end $$;

-- FUNCTION: public_table_menu(text)
CREATE FUNCTION public.public_table_menu(p_token text) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare t dining_tables%rowtype; s stores%rowtype; v_wh uuid; v_cur char(3);
begin
  select * into t from dining_tables where qr_token = p_token and is_active;
  if not found or not org_writable(t.org_id) then return null; end if;
  if not org_service(t.org_id, 'qr_menu') then return null; end if;
  select * into s from stores where branch_id = t.branch_id order by is_published desc limit 1;
  v_wh := default_warehouse(t.branch_id);
  select base_currency into v_cur from companies where id = t.company_id;
  return jsonb_build_object(
    'table', t.name, 'name', coalesce(s.name, (select legal_name from companies where id = t.company_id)), 'logo', s.logo_path, 'page_bg', s.page_bg, 'carta_mode', coalesce(s.carta_mode, 'book'), 'currency', v_cur,
    'headings', case when store_uses_categories(t.company_id) then store_category_sections(t.company_id) else
                 (select coalesce(jsonb_agg(jsonb_build_object('id', h.id, 'level', h.level, 'text', h.text, 'bg', h.bg) order by h.position, h.created_at), '[]'::jsonb)
                   from store_headings h where h.company_id = t.company_id and h.deleted_at is null) end,
    'products', (select coalesce(jsonb_agg(jsonb_build_object(
                   'id', p.id, 'name', p.name, 'price', p.unit_price, 'type', p.product_type,
                   'description', p.store_description, 'photo', p.photo_path, 'unit', p.unit, 'mods', product_mods_json(p.id),
                   'left', portions_left(p.id, t.branch_id), 'heading', case when store_uses_categories(t.company_id) then p.category_id else p.store_heading_id end, 'available', coalesce(portions_left(p.id, t.branch_id), 1) > 0 and not p.sold_out and (not p.track_stock
                                or coalesce((select qty from stock_levels where warehouse_id = v_wh and product_id = p.id), 0) > 0))
                 order by p.name), '[]'::jsonb)
                   from products p
                  where p.company_id = t.company_id and p.in_store and p.is_active and p.is_sellable and p.deleted_at is null
                  limit 500));
end $$;

-- FUNCTION: public_table_order(text, jsonb, text, text, text)
CREATE FUNCTION public.public_table_order(p_token text, p_items jsonb, p_notes text, p_name text, p_pay text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare t dining_tables%rowtype; it jsonb; pr products%rowtype; v_qty numeric; v_clean jsonb := '[]'::jsonb;
        v_wh uuid; v_stock numeric; v_id uuid; v_opt jsonb;
begin
  select * into t from dining_tables where qr_token = p_token and is_active;
  if not found or not org_writable(t.org_id) then raise exception 'TABLE_INVALID'; end if;
  if not org_service(t.org_id, 'qr_menu') then raise exception 'TABLE_INVALID'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 or jsonb_array_length(p_items) > 30 then
    raise exception 'ITEMS_INVALID';
  end if;
  if (select count(*) from table_requests where table_id = t.id and status = 'pending') >= 3
     or (select count(*) from table_requests where table_id = t.id and created_at > now() - interval '10 minutes') >= 8 then
    raise exception 'TOO_MANY_REQUESTS';
  end if;
  v_wh := default_warehouse(t.branch_id);
  for it in select * from jsonb_array_elements(p_items) loop
    v_qty := (it->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 or v_qty > 20 or v_qty <> trunc(v_qty) then raise exception 'ITEMS_INVALID'; end if;
    select * into pr from products
     where id = (it->>'product_id')::uuid and company_id = t.company_id and in_store and is_active and is_sellable and deleted_at is null;
    if not found or pr.sold_out or coalesce(portions_left(pr.id, t.branch_id), v_qty::int) < v_qty then raise exception 'PRODUCT_UNAVAILABLE'; end if;
    if pr.track_stock then
      select coalesce(qty, 0) into v_stock from stock_levels where warehouse_id = v_wh and product_id = pr.id;
      if coalesce(v_stock, 0) < v_qty then raise exception 'PRODUCT_UNAVAILABLE'; end if;
    end if;
    v_opt := item_options_check(pr.id, it->'options');
    v_clean := v_clean || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
      'product_id', pr.id, 'qty', v_qty, 'notes', nullif(left(trim(coalesce(it->>'notes', '')), 200), ''),
      'options', case when jsonb_array_length(v_opt->'ids') > 0 then v_opt->'ids' end,
      'label', v_opt->>'label', 'delta', nullif((v_opt->>'delta')::numeric, 0))));
  end loop;
  select id into v_id from table_requests
   where table_id = t.id and status = 'pending' and items = v_clean
     and coalesce(customer_name, '') = coalesce(nullif(left(trim(coalesce(p_name, '')), 40), ''), '')
     and created_at > now() - interval '2 minutes'
   order by created_at desc limit 1;
  if v_id is not null then return v_id; end if;
  insert into table_requests (org_id, branch_id, table_id, items, notes, customer_name, pay_pref)
  values (t.org_id, t.branch_id, t.id, v_clean, nullif(left(trim(coalesce(p_notes, '')), 300), ''),
          nullif(left(trim(coalesce(p_name, '')), 40), ''), case when p_pay = 'qr' then 'qr' else 'cash' end)
  returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: public_table_pay_qr(text, uuid)
CREATE FUNCTION public.public_table_pay_qr(p_token text, p_request uuid) RETURNS text
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select b.pay_qr_path from table_requests r
    join dining_tables t on t.id = r.table_id and t.qr_token = p_token
    join branches b on b.id = r.branch_id
   where r.id = p_request and r.status = 'accepted' and r.pay_method = 'qr';
$$;

-- FUNCTION: public_table_status(text, uuid)
CREATE FUNCTION public.public_table_status(p_token text, p_request uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r table_requests%rowtype; t dining_tables%rowtype; b branches%rowtype; v_total numeric;
begin
  select * into t from dining_tables where qr_token = p_token;
  if not found then return null; end if;
  select * into r from table_requests where id = p_request and table_id = t.id;
  if not found then return null; end if;
  select * into b from branches where id = r.branch_id;
  select coalesce(sum((pr.unit_price + coalesce((i->>'delta')::numeric, 0)) * (i->>'qty')::numeric), 0) into v_total
    from jsonb_array_elements(r.items) i join products pr on pr.id = (i->>'product_id')::uuid;
  return jsonb_build_object('status', r.status, 'pay_method', r.pay_method, 'reject_reason', r.reject_reason,
    'total', v_total, 'has_qr', b.pay_qr_path is not null, 'qr_note', b.pay_qr_note);
end $$;

-- FUNCTION: push_claim_ready(uuid)
CREATE FUNCTION public.push_claim_ready(p_order uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o orders%rowtype; v_n int; v_ready int; v_open int; m record; v_ok boolean; v_subs jsonb := '[]'::jsonb; s record; v_title text; v_kind text; v_url text;
begin
  select * into o from orders where id = p_order;
  if not found or o.status = 'cancelled' then return null; end if;
  select count(*) filter (where kitchen_status in ('ready', 'served') and ready_at > now() - interval '5 minutes'),
         count(*) filter (where kitchen_status in ('pending', 'preparing'))
    into v_ready, v_open from order_items where order_id = p_order and kitchen_status is not null;
  if v_ready = 0 then return null; end if;
  v_kind := case when o.order_type = 'dine_in' then 'ready' else 'togo' end;
  if v_kind = 'togo' and v_open > 0 then return null; end if;
  insert into push_log (request_id, event, ref) values (o.id, 'ready', v_ready::text) on conflict do nothing;
  get diagnostics v_n = row_count;
  if v_n = 0 then return null; end if;
  select coalesce(t.name, '#' || o.ticket_no::text, '') into v_title from (select 1) x left join dining_tables t on t.id = o.table_id;
  for m in select distinct on (mm.user_id) mm.user_id, mm.role::text as role from memberships mm
            where mm.org_id = o.org_id and mm.is_active and mm.deleted_at is null and mm.role <> 'owner'
              and (mm.branch_id = o.branch_id or (mm.branch_id is null and mm.role = 'manager'))
            order by mm.user_id, mm.created_at
  loop
    perform set_config('request.jwt.claim.sub', m.user_id::text, true);
    if is_org_owner(o.org_id) then continue; end if;
    v_ok := case when v_kind = 'ready' then has_perm('tables.alert_ready', o.branch_id)
                    and (not (has_branch_role(o.branch_id, '{waiter}') and not is_branch_manager(o.branch_id)) or o.vendor_id = m.user_id)
                 else has_perm('tables.alert_togo', o.branch_id) end;
    if v_ok then
      v_url := case when m.role in ('supervisor', 'manager') then '/dashboard/supervisor/mesas'
                    when m.role = 'waiter' then '/dashboard/waiter'
                    when m.role in ('cashier', 'reception') then '/dashboard/cashier'
                    when m.role = 'vendor' then '/dashboard/vendor'
                    else '/dashboard' end;
      for s in select endpoint, p256dh, auth, lang from push_subscriptions where user_id = m.user_id loop
        v_subs := v_subs || jsonb_build_object('endpoint', s.endpoint, 'p256dh', s.p256dh, 'auth', s.auth, 'lang', s.lang, 'role', m.role, 'url', v_url);
      end loop;
    end if;
  end loop;
  perform set_config('request.jwt.claim.sub', '', true);
  return jsonb_build_object('customer', v_title, 'kind', v_kind, 'subs', v_subs);
end $$;

-- FUNCTION: push_claim_table(uuid, text)
CREATE FUNCTION public.push_claim_table(p_request uuid, p_event text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r table_requests%rowtype; v_n int; m record; v_ok boolean; v_subs jsonb := '[]'::jsonb; s record; v_table text; v_url text;
begin
  if p_event <> 'table' then return null; end if;
  select * into r from table_requests where id = p_request;
  if not found or r.status <> 'pending' or r.created_at < now() - interval '10 minutes' then return null; end if;
  insert into push_log (request_id, event, ref) values (r.id, 'table', 'new') on conflict do nothing;
  get diagnostics v_n = row_count;
  if v_n = 0 then return null; end if;
  select name into v_table from dining_tables where id = r.table_id;
  for m in select distinct on (mm.user_id) mm.user_id, mm.role::text as role, mm.branch_id from memberships mm
            where mm.org_id = r.org_id and mm.is_active and mm.deleted_at is null
              and (mm.branch_id = r.branch_id or mm.role in ('owner', 'manager') or mm.branch_id is null)
            order by mm.user_id, (mm.branch_id = r.branch_id) desc, mm.created_at
  loop
    perform set_config('request.jwt.claim.sub', m.user_id::text, true);
    v_ok := is_org_owner(r.org_id) or has_perm('tables.qr_alert', r.branch_id);
    if v_ok then
      v_url := case when is_org_owner(r.org_id) then '/dashboard/owner/mesas'
                    when m.role in ('supervisor', 'manager') then '/dashboard/supervisor/mesas'
                    when m.role = 'cashier' then '/dashboard/cashier'
                    when m.role = 'waiter' then '/dashboard/waiter'
                    else '/dashboard' end;
      for s in select endpoint, p256dh, auth, lang from push_subscriptions where user_id = m.user_id loop
        v_subs := v_subs || jsonb_build_object('endpoint', s.endpoint, 'p256dh', s.p256dh, 'auth', s.auth, 'lang', s.lang, 'role', m.role, 'url', v_url);
      end loop;
    end if;
  end loop;
  perform set_config('request.jwt.claim.sub', '', true);
  return jsonb_build_object('customer', concat_ws(' · ', v_table, nullif(trim(coalesce(r.customer_name, '')), '')), 'kind', 'table', 'subs', v_subs);
end $$;

-- FUNCTION: ready_orders(uuid)
CREATE FUNCTION public.ready_orders(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not can_sell(p_branch) then return '[]'::jsonb; end if;
  if not org_service((select org_id from branches where id = p_branch), 'tickets') then return '[]'::jsonb; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', o.id, 'no', o.ticket_no, 'type', o.order_type) order by o.confirmed_at)
      from orders o
     where o.branch_id = p_branch and o.status = 'confirmed' and o.order_type::text in ('counter', 'takeaway')
       and o.confirmed_at > now() - interval '1 day'
       and exists (select 1 from order_items i where i.order_id = o.id and i.kitchen_status = 'ready')
       and not exists (select 1 from order_items i where i.order_id = o.id and i.kitchen_status in ('pending', 'preparing'))), '[]'::jsonb);
end $$;

-- FUNCTION: ready_screen_info(uuid, boolean)
CREATE FUNCTION public.ready_screen_info(p_branch uuid, p_regenerate boolean DEFAULT false) RETURNS text
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_tok text;
begin
  if not is_branch_manager(p_branch) then raise exception 'PERM_DENIED'; end if;
  select screen_token into v_tok from branches where id = p_branch;
  if v_tok is null or p_regenerate then
    v_tok := replace(gen_random_uuid()::text, '-', '');
    update branches set screen_token = v_tok where id = p_branch;
  end if;
  return v_tok;
end $$;

-- FUNCTION: release_table(uuid)
CREATE FUNCTION public.release_table(p_order uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o orders%rowtype; i record;
begin
  select * into o from orders where id = p_order for update;
  if not found or o.status <> 'draft' or o.order_type <> 'dine_in' then raise exception 'La cuenta ya está cerrada'; end if;
  perform table_check(o, 'tables.release');
  if not org_writable(o.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  for i in select id from order_items where order_id = o.id and kitchen_status is distinct from 'cancelled' loop
    perform remove_table_item(i.id);
  end loop;
  update orders set status = 'cancelled' where id = o.id;
  insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
  values (o.org_id, o.branch_id, 'orders', o.id, 'table_release', auth.uid(), jsonb_build_object('table', o.table_id));
end $$;

-- FUNCTION: remove_table_item(uuid)
CREATE FUNCTION public.remove_table_item(p_item uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare i order_items%rowtype; o orders%rowtype;
begin
  select * into i from order_items where id = p_item;
  if not found then raise exception 'Ítem inexistente'; end if;
  select * into o from orders where id = i.order_id for update;
  if o.status <> 'draft' then raise exception 'La cuenta ya está cerrada'; end if;
  if i.kitchen_status = 'cancelled' then return; end if;
  if i.kitchen_status is null or i.kitchen_status = 'pending' then
    perform table_check(o, 'tables.remove_item');
    if i.kitchen_status = 'pending' and not i.held then
      update order_items set kitchen_status = 'cancelled' where id = i.id;
      insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
      values (o.org_id, o.branch_id, 'order_items', i.id, 'item_void', auth.uid(),
              jsonb_build_object('order', o.id, 'description', i.description, 'qty', i.qty, 'status', i.kitchen_status));
    else
      delete from order_items where id = i.id;
    end if;
  else
    perform table_check(o, 'tables.void_sent');
    update order_items set kitchen_status = 'cancelled' where id = i.id;
    insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
    values (o.org_id, o.branch_id, 'order_items', i.id, 'item_void', auth.uid(),
            jsonb_build_object('order', o.id, 'description', i.description, 'qty', i.qty, 'status', i.kitchen_status));
  end if;
end $$;

-- FUNCTION: reopen_table_order(uuid)
CREATE FUNCTION public.reopen_table_order(p_order uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o orders%rowtype; v_new uuid; v_pct numeric; it order_items%rowtype; v_item uuid;
begin
  perform set_config('veltrix.portions_skip', 'on', true);
  select * into o from orders where id = p_order for update;
  if not found or o.order_type <> 'dine_in' or o.table_id is null or o.status <> 'confirmed' then raise exception 'REOPEN_INVALID'; end if;
  if not has_perm('tables.reopen', o.branch_id) then raise exception 'PERM_DENIED'; end if;
  if not org_writable(o.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if exists (select 1 from installments i where i.order_id = o.id and installment_paid(i.id) <> 0) then raise exception 'REOPEN_PAID'; end if;
  if exists (select 1 from orders x where x.table_id = o.table_id and x.status = 'draft') then raise exception 'TABLE_BUSY'; end if;
  select (new_data->>'pct')::numeric into v_pct from audit_log
   where table_name = 'orders' and row_id = o.id and action = 'sale_discount' order by created_at desc limit 1;
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, table_id, guests, notes)
  values (o.branch_id, o.customer_id, o.vendor_id, 'cash', o.currency, 'dine_in', o.table_id, o.guests,
          nullif(regexp_replace(coalesce(o.notes, ''), '( · )?Descuento [0-9.]+%', '', 'g'), ''))
  returning id into v_new;
  for it in select * from order_items where order_id = o.id order by created_at loop
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate, notes, kitchen_status, item_kind)
    values (it.org_id, v_new, it.product_id, it.description, it.qty,
            case when coalesce(v_pct, 0) > 0 then round(it.unit_price / (1 - v_pct / 100), 2) else it.unit_price end,
            it.tax_rate, it.notes, it.kitchen_status, it.item_kind)
    returning id into v_item;
    insert into order_item_modifiers (org_id, order_item_id, option_id, name, price_delta)
    select m.org_id, v_item, m.option_id, m.name, m.price_delta from order_item_modifiers m where m.order_item_id = it.id;
  end loop;
  perform set_config('veltrix.loan_cancel', 'on', true);
  update orders set status = 'cancelled' where id = o.id;
  perform set_config('veltrix.loan_cancel', '', true);
  insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
  values (o.org_id, o.branch_id, 'orders', o.id, 'table_reopen', auth.uid(), jsonb_build_object('new_order', v_new, 'total', o.total_amount));
  return v_new;
end $$;

-- FUNCTION: reservations_list(uuid, date)
CREATE FUNCTION public.reservations_list(p_branch uuid, p_day date) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_tz text;
begin
  if not can_serve_tables(p_branch) then raise exception 'PERM_DENIED'; end if;
  select coalesce(timezone, 'UTC') into v_tz from branches where id = p_branch;
  return jsonb_build_object(
    'can', has_perm('tables.reservations', p_branch),
    'items', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'table_id', r.table_id, 'table', t.name, 'name', r.name, 'phone', r.phone,
                 'guests', r.guests, 'at', r.at, 'notes', r.notes, 'status', r.status) order by r.at)
       from table_reservations r left join dining_tables t on t.id = r.table_id
      where r.branch_id = p_branch and (r.at at time zone v_tz)::date = p_day), '[]'::jsonb));
end $$;

-- FUNCTION: save_modifier_group(uuid, uuid, text, integer, integer, jsonb, uuid[])
CREATE FUNCTION public.save_modifier_group(p_company uuid, p_id uuid, p_name text, p_min integer, p_max integer, p_options jsonb, p_products uuid[]) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c companies%rowtype; v_id uuid := p_id; o jsonb; v_keep uuid[] := '{}'; v_oid uuid; i int := 0;
begin
  select * into c from companies where id = p_company and deleted_at is null;
  if not found or not can_manage_catalog(c.id) then raise exception 'PERM_DENIED'; end if;
  if not has_perm_company('products.edit', c.id) then raise exception 'PERM_DENIED'; end if;
  if not org_writable(c.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'MODS_NAME'; end if;
  if p_options is null or jsonb_typeof(p_options) <> 'array' or jsonb_array_length(p_options) = 0 or jsonb_array_length(p_options) > 40 then
    raise exception 'MODS_OPTIONS';
  end if;
  if p_min is null or p_min < 0 or p_max is null or p_max < 0 or (p_max > 0 and p_min > p_max) or p_min > jsonb_array_length(p_options) then
    raise exception 'MODS_RANGE';
  end if;
  if v_id is null then
    insert into modifier_groups (org_id, company_id, name, min_select, max_select, sort)
    values (c.org_id, c.id, left(trim(p_name), 60), p_min, p_max,
            (select coalesce(max(sort), 0) + 1 from modifier_groups where company_id = c.id)) returning id into v_id;
  else
    update modifier_groups set name = left(trim(p_name), 60), min_select = p_min, max_select = p_max
     where id = v_id and company_id = c.id;
    if not found then raise exception 'PERM_DENIED'; end if;
  end if;
  for o in select * from jsonb_array_elements(p_options) loop
    i := i + 1;
    if coalesce(trim(o->>'name'), '') = '' then raise exception 'MODS_OPTIONS'; end if;
    v_oid := nullif(o->>'id', '')::uuid;
    if v_oid is not null and exists (select 1 from modifier_options where id = v_oid and group_id = v_id) then
      update modifier_options set name = left(trim(o->>'name'), 60), price_delta = greatest(coalesce((o->>'price')::numeric, 0), 0), sort = i
       where id = v_oid;
    else
      insert into modifier_options (org_id, group_id, name, price_delta, sort)
      values (c.org_id, v_id, left(trim(o->>'name'), 60), greatest(coalesce((o->>'price')::numeric, 0), 0), i) returning id into v_oid;
    end if;
    v_keep := v_keep || v_oid;
  end loop;
  update order_item_modifiers set option_id = null where option_id in (select id from modifier_options where group_id = v_id and id <> all(v_keep));
  delete from modifier_options where group_id = v_id and id <> all(v_keep);
  if p_products is not null then
    delete from product_modifier_groups where group_id = v_id and product_id <> all(p_products);
    insert into product_modifier_groups (org_id, product_id, group_id)
    select c.org_id, p.id, v_id from products p where p.id = any(p_products) and p.company_id = c.id and p.deleted_at is null
    on conflict (product_id, group_id) do nothing;
  end if;
  return v_id;
end $$;

-- FUNCTION: save_product_recipe(uuid, jsonb)
CREATE FUNCTION public.save_product_recipe(p_product uuid, p_items jsonb) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare p products%rowtype; it jsonb; v_ing uuid; v_qty numeric;
begin
  select * into p from products where id = p_product and deleted_at is null;
  if not found or not can_manage_catalog(p.company_id) or not has_perm_company('products.edit', p.company_id) then raise exception 'PERM_DENIED'; end if;
  if not org_writable(p.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) > 60 then raise exception 'RECIPE_INVALID'; end if;
  delete from recipes where product_id = p.id;
  for it in select * from jsonb_array_elements(p_items) loop
    v_ing := nullif(it->>'ingredient_id', '')::uuid;
    v_qty := (it->>'qty')::numeric;
    if v_ing is null or v_qty is null or v_qty <= 0 or v_qty > 100000 then raise exception 'RECIPE_INVALID'; end if;
    if v_ing = p.id or not exists (select 1 from products x where x.id = v_ing and x.company_id = p.company_id and x.deleted_at is null and x.track_stock) then
      raise exception 'RECIPE_INVALID';
    end if;
    insert into recipes (org_id, product_id, ingredient_id, qty) values (p.org_id, p.id, v_ing, v_qty)
    on conflict (product_id, ingredient_id) do update set qty = recipes.qty + excluded.qty;
  end loop;
end $$;

-- FUNCTION: save_reservation(uuid, uuid, uuid, text, text, integer, timestamp with time zone, text)
CREATE FUNCTION public.save_reservation(p_id uuid, p_branch uuid, p_table uuid, p_name text, p_phone text, p_guests integer, p_at timestamp with time zone, p_notes text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_id uuid := p_id;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_serve_tables(b.id) or not has_perm('tables.reservations', b.id) then raise exception 'PERM_DENIED'; end if;
  if not org_service(b.org_id, 'reservations') then raise exception 'SERVICE_OFF'; end if;
  if not org_writable(b.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'RES_NAME'; end if;
  if p_at is null or p_at < now() - interval '1 hour' then raise exception 'RES_TIME'; end if;
  if p_guests is null or p_guests < 1 or p_guests > 200 then raise exception 'RES_GUESTS'; end if;
  if p_table is not null and not exists (select 1 from dining_tables where id = p_table and branch_id = b.id) then raise exception 'PERM_DENIED'; end if;
  if p_table is not null and exists (select 1 from table_reservations r where r.table_id = p_table and r.status = 'booked'
       and r.id is distinct from v_id and abs(extract(epoch from (r.at - p_at))) < 90 * 60) then
    raise exception 'RES_CONFLICT';
  end if;
  if v_id is null then
    insert into table_reservations (org_id, branch_id, table_id, name, phone, guests, at, notes, created_by)
    values (b.org_id, b.id, p_table, left(trim(p_name), 80), nullif(left(trim(coalesce(p_phone, '')), 30), ''), p_guests, p_at,
            nullif(left(trim(coalesce(p_notes, '')), 300), ''), auth.uid())
    returning id into v_id;
  else
    update table_reservations set table_id = p_table, name = left(trim(p_name), 80), phone = nullif(left(trim(coalesce(p_phone, '')), 30), ''),
           guests = p_guests, at = p_at, notes = nullif(left(trim(coalesce(p_notes, '')), 300), ''), updated_at = now()
     where id = v_id and branch_id = b.id and status = 'booked';
    if not found then raise exception 'RES_CLOSED'; end if;
  end if;
  return v_id;
end $$;

-- FUNCTION: save_table(uuid, uuid, text, integer, text, boolean)
CREATE FUNCTION public.save_table(p_id uuid, p_branch uuid, p_name text, p_seats integer DEFAULT 4, p_area text DEFAULT NULL::text, p_active boolean DEFAULT true) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_area uuid; v_id uuid;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not is_branch_manager(b.id) then raise exception 'Sin permiso'; end if;
  if not org_writable(b.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'Indique el nombre'; end if;
  if nullif(trim(coalesce(p_area, '')), '') is not null then
    select id into v_area from dining_areas where branch_id = b.id and lower(name) = lower(trim(p_area));
    if v_area is null then
      insert into dining_areas (org_id, company_id, branch_id, name) values (b.org_id, b.company_id, b.id, trim(p_area))
      returning id into v_area;
    end if;
  end if;
  if p_id is null then
    insert into dining_tables (org_id, company_id, branch_id, area_id, name, seats, is_active)
    values (b.org_id, b.company_id, b.id, v_area, trim(p_name), greatest(coalesce(p_seats, 4), 1), p_active)
    returning id into v_id;
  else
    update dining_tables set name = trim(p_name), seats = greatest(coalesce(p_seats, 4), 1), area_id = v_area, is_active = p_active
     where id = p_id and branch_id = b.id returning id into v_id;
    if v_id is null then raise exception 'Mesa inexistente'; end if;
  end if;
  return v_id;
end $$;

-- FUNCTION: serve_order(uuid)
CREATE FUNCTION public.serve_order(p_order uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o orders%rowtype;
begin
  select * into o from orders where id = p_order;
  if not found or not can_sell(o.branch_id) then raise exception 'PERM_DENIED'; end if;
  update order_items set kitchen_status = 'served' where order_id = o.id and kitchen_status = 'ready';
end $$;

-- FUNCTION: set_item_ready_at()
CREATE FUNCTION public.set_item_ready_at() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
begin
  if new.kitchen_status = 'ready' and old.kitchen_status is distinct from 'ready' and new.ready_at is null then
    new.ready_at := now();
  end if;
  if new.kitchen_status = 'preparing' and old.kitchen_status is distinct from 'preparing' then
    new.prep_at := now();
  end if;
  if new.kitchen_status = 'cancelled' and old.kitchen_status is distinct from 'cancelled' then
    new.cancelled_at := now();
  end if;
  return new;
end $$;

-- FUNCTION: set_kitchen_item_status(uuid, public.kitchen_status)
CREATE FUNCTION public.set_kitchen_item_status(p_item uuid, p_status public.kitchen_status) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o orders%rowtype; v_cur kitchen_status;
begin
  select oi.kitchen_status into v_cur from order_items oi where oi.id = p_item;
  select o2.* into o from order_items oi join orders o2 on o2.id = oi.order_id where oi.id = p_item;
  if v_cur is null then raise exception 'Este ítem no pasa por cocina'; end if;
  if p_status = 'cancelled' then
    if o.status <> 'draft' then raise exception 'La cuenta ya se cerró: anule con un reverso'; end if;
    perform table_check(o, 'tables.void_sent');
  elsif p_status = 'served' then
    if not (is_branch_manager(o.branch_id) or has_branch_role(o.branch_id, '{waiter,kitchen,cashier}')) then
      raise exception 'Sin permiso';
    end if;
  elsif not (is_branch_manager(o.branch_id) or has_branch_role(o.branch_id, '{kitchen}')) then
    raise exception 'Solo cocina cambia este estado';
  end if;
  update order_items set kitchen_status = p_status where id = p_item;
end $$;

-- FUNCTION: set_kitchen_status()
CREATE FUNCTION public.set_kitchen_status() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if new.kitchen_status is null and new.product_id is not null and (
       exists (select 1 from products where id = new.product_id and kitchen_station is not null)
       or exists (select 1 from orders o join companies c on c.id = o.company_id
                   where o.id = new.order_id and 'restaurant' = any(c.business_categories)
                     and (o.table_id is not null or not ('retail' = any(c.business_categories))))) then
    new.kitchen_status := 'pending';
  end if;
  if new.station is null and new.product_id is not null then
    select kitchen_station into new.station from products where id = new.product_id;
  end if;
  return new;
end $$;

-- FUNCTION: set_meal_windows(uuid, jsonb)
CREATE FUNCTION public.set_meal_windows(p_company uuid, p_windows jsonb) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare x text; v jsonb := '{}'::jsonb;
begin
  if not has_perm_company('store.portions', p_company) then raise exception 'PERM_DENIED'; end if;
  foreach x in array array['breakfast', 'lunch', 'dinner'] loop
    if p_windows ? x then
      if (p_windows->x->>'from')::time is null or (p_windows->x->>'to')::time is null or (p_windows->x->>'from') = (p_windows->x->>'to') then
        raise exception 'WINDOW_INVALID';
      end if;
      v := v || jsonb_build_object(x, jsonb_build_object('on', coalesce((p_windows->x->>'on')::boolean, false),
                                                         'from', to_char((p_windows->x->>'from')::time, 'HH24:MI'),
                                                         'to', to_char((p_windows->x->>'to')::time, 'HH24:MI')));
    end if;
  end loop;
  update companies set meal_windows = v, updated_at = now() where id = p_company;
  return v;
end $$;

-- FUNCTION: set_product_portions(uuid, jsonb)
CREATE FUNCTION public.set_product_portions(p_product uuid, p_portions jsonb) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_company uuid; v jsonb; x text; q int;
begin
  select company_id into v_company from products where id = p_product and deleted_at is null;
  if v_company is null or not has_perm_company('store.portions', v_company) then raise exception 'PERM_DENIED'; end if;
  if p_portions is null or coalesce(p_portions->>'mode', 'none') = 'none' then
    update products set portions = null, updated_at = now() where id = p_product; return;
  end if;
  if p_portions->>'mode' = 'day' then
    q := (p_portions->>'day')::int;
    if q is null or q < 0 or q > 100000 then raise exception 'Cantidad inválida'; end if;
    v := jsonb_build_object('mode', 'day', 'day', q);
  elsif p_portions->>'mode' = 'window' then
    v := jsonb_build_object('mode', 'window');
    foreach x in array array['breakfast', 'lunch', 'dinner'] loop
      q := coalesce((p_portions->>x)::int, 0);
      if q < 0 or q > 100000 then raise exception 'Cantidad inválida'; end if;
      v := v || jsonb_build_object(x, q);
    end loop;
  else
    raise exception 'Cantidad inválida';
  end if;
  update products set portions = v, updated_at = now() where id = p_product;
end $$;

-- FUNCTION: set_product_sold_out(uuid, boolean)
CREATE FUNCTION public.set_product_sold_out(p_product uuid, p_value boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare pr products%rowtype;
begin
  select * into pr from products where id = p_product and deleted_at is null;
  if not found then raise exception 'Producto no disponible'; end if;
  if not (is_org_owner(pr.org_id) or exists (
      select 1 from branches b where b.company_id = pr.company_id and b.deleted_at is null
         and (is_branch_manager(b.id) or has_branch_role(b.id, '{kitchen,supervisor}'))
         and has_perm('kitchen.sold_out', b.id))) then
    raise exception 'PERM_DENIED';
  end if;
  update products set sold_out = coalesce(p_value, false) where id = pr.id;
end $$;

-- FUNCTION: set_product_station(uuid, text)
CREATE FUNCTION public.set_product_station(p_product uuid, p_station text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_company uuid;
begin
  select company_id into v_company from products where id = p_product and deleted_at is null;
  if v_company is null or not can_manage_catalog(v_company) then raise exception 'Sin permiso'; end if;
  if nullif(trim(coalesce(p_station, '')), '') is not null and trim(p_station) not in ('cocina', 'bar') then raise exception 'Estación inválida'; end if;
  update products set kitchen_station = nullif(trim(coalesce(p_station, '')), '') where id = p_product;
end $$;

-- FUNCTION: set_reservation_status(uuid, text)
CREATE FUNCTION public.set_reservation_status(p_id uuid, p_status text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r table_reservations%rowtype;
begin
  select * into r from table_reservations where id = p_id;
  if not found then raise exception 'PERM_DENIED'; end if;
  if p_status not in ('seated', 'cancelled', 'no_show') then raise exception 'RES_STATUS'; end if;
  if p_status = 'seated' then
    if not can_serve_tables(r.branch_id) then raise exception 'PERM_DENIED'; end if;
  elsif not has_perm('tables.reservations', r.branch_id) then raise exception 'PERM_DENIED'; end if;
  if r.status <> 'booked' then raise exception 'RES_CLOSED'; end if;
  update table_reservations set status = p_status, updated_at = now() where id = r.id;
end $$;

-- FUNCTION: set_table_customer(uuid, uuid, text, text)
CREATE FUNCTION public.set_table_customer(p_order uuid, p_customer uuid, p_name text, p_phone text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o orders%rowtype; v_id uuid; v_phone text := nullif(regexp_replace(coalesce(p_phone, ''), '[^0-9+]', '', 'g'), '');
begin
  select * into o from orders where id = p_order for update;
  if not found or o.status <> 'draft' then raise exception 'La cuenta ya está cerrada'; end if;
  perform table_check(o, 'tables.customer');
  if p_customer is not null then
    select id into v_id from customers where id = p_customer and company_id = o.company_id and deleted_at is null and not is_walk_in;
    if v_id is null then raise exception 'CUSTOMER_INVALID'; end if;
  elsif coalesce(trim(p_name), '') = '' and v_phone is null then
    v_id := walk_in_customer(o.branch_id);
  else
    if length(trim(coalesce(p_name, ''))) < 2 then raise exception 'CUSTOMER_INVALID'; end if;
    if v_phone is not null then
      select id into v_id from customers where company_id = o.company_id and deleted_at is null and not is_walk_in
        and regexp_replace(coalesce(phone, ''), '[^0-9+]', '', 'g') = v_phone limit 1;
    end if;
    if v_id is null then
      insert into customers (org_id, company_id, branch_id, name, phone, created_by)
      values (o.org_id, o.company_id, o.branch_id, left(trim(p_name), 120), v_phone, auth.uid())
      returning id into v_id;
    end if;
  end if;
  update orders set customer_id = v_id where id = o.id;
  return (select jsonb_build_object('id', c.id, 'name', c.name, 'phone', c.phone,
            'visits', (select count(*) from orders x where x.customer_id = c.id and x.status = 'confirmed'))
          from customers c where c.id = v_id and not c.is_walk_in);
end $$;

-- FUNCTION: supplies_create(uuid, text, text, numeric, numeric)
CREATE FUNCTION public.supplies_create(p_branch uuid, p_name text, p_unit text, p_cost numeric, p_min numeric) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; c companies%rowtype; v_sku text; v_id uuid;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_supplies(b.id) or not has_perm('supplies.create', b.id) then raise exception 'PERM_DENIED'; end if;
  if not org_writable(b.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  select * into c from companies where id = b.company_id;
  if coalesce(trim(p_name), '') = '' then raise exception 'Indique el nombre'; end if;
  if coalesce(p_cost, 0) < 0 or coalesce(p_min, 0) < 0 then raise exception 'Cantidad inválida'; end if;
  if exists (select 1 from products where company_id = c.id and deleted_at is null and product_type = 'ingredient' and lower(name) = lower(trim(p_name))) then
    raise exception 'SUPPLY_EXISTS';
  end if;
  v_sku := 'I' || lpad((select count(*) + 1 from products where company_id = c.id)::text, 5, '0');
  while exists (select 1 from products where company_id = c.id and sku = v_sku) loop
    v_sku := 'I' || lpad((floor(random() * 99999) + 1)::int::text, 5, '0');
  end loop;
  insert into products (org_id, company_id, sku, name, unit_price, currency, tax_rate, product_type, track_stock, unit,
                        is_active, created_by, is_sellable, cost, min_stock)
  values (c.org_id, c.id, v_sku, trim(p_name), 0, c.base_currency, 0, 'ingredient', true,
          coalesce(nullif(trim(p_unit), ''), 'unid'), true, auth.uid(), false,
          case when has_perm('inv.see_cost', b.id) then coalesce(p_cost, 0) else 0 end, coalesce(p_min, 0))
  returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: supplies_delete(uuid, uuid)
CREATE FUNCTION public.supplies_delete(p_branch uuid, p_product uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_supplies(b.id) or not has_perm('supplies.delete', b.id) then raise exception 'PERM_DENIED'; end if;
  if not exists (select 1 from products where id = p_product and company_id = b.company_id and deleted_at is null and product_type = 'ingredient') then
    raise exception 'PERM_DENIED';
  end if;
  if exists (select 1 from stock_levels s where s.product_id = p_product and s.qty > 0) then raise exception 'HAS_STOCK'; end if;
  update products set deleted_at = now(), is_active = false, in_store = false, updated_at = now() where id = p_product;
end $$;

-- FUNCTION: supplies_list(uuid)
CREATE FUNCTION public.supplies_list(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_wh uuid; v_cost boolean;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_supplies(b.id) or not has_perm('supplies.view', b.id) then raise exception 'PERM_DENIED'; end if;
  v_wh := default_warehouse(b.id);
  v_cost := has_perm('inv.see_cost', b.id);
  return jsonb_build_object(
    'currency', (select base_currency from companies where id = b.company_id),
    'can', jsonb_build_object('create', has_perm('supplies.create', b.id), 'receive', has_perm('supplies.receive', b.id),
                              'waste', has_perm('supplies.waste', b.id), 'delete', has_perm('supplies.delete', b.id), 'cost', v_cost),
    'items', (select coalesce(jsonb_agg(jsonb_build_object(
                 'id', p.id, 'name', p.name, 'unit', p.unit, 'min', p.min_stock,
                 'cost', case when v_cost then p.cost end,
                 'qty', coalesce((select s.qty from stock_levels s where s.warehouse_id = v_wh and s.product_id = p.id), 0))
               order by p.name), '[]'::jsonb)
                from products p
               where p.company_id = b.company_id and p.deleted_at is null and p.is_active and p.product_type = 'ingredient'));
end $$;

-- FUNCTION: supplies_receive(uuid, uuid, numeric, numeric)
CREATE FUNCTION public.supplies_receive(p_branch uuid, p_product uuid, p_qty numeric, p_cost numeric) RETURNS numeric
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_wh uuid; v_onhand numeric; v_old numeric; v_cost numeric := coalesce(p_cost, 0);
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_supplies(b.id) or not has_perm('supplies.receive', b.id) then raise exception 'PERM_DENIED'; end if;
  if not org_writable(b.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if p_qty is null or p_qty <= 0 or v_cost < 0 then raise exception 'Cantidad inválida'; end if;
  if not exists (select 1 from products where id = p_product and company_id = b.company_id and deleted_at is null and product_type = 'ingredient') then
    raise exception 'Producto inválido';
  end if;
  if not has_perm('inv.see_cost', b.id) then v_cost := 0; end if;
  v_wh := ensure_default_warehouse(b.id);
  select coalesce(sum(sl.qty), 0) into v_onhand
    from stock_levels sl join warehouses w on w.id = sl.warehouse_id
   where sl.product_id = p_product and w.company_id = b.company_id and sl.qty > 0;
  select cost into v_old from products where id = p_product;
  update products
     set cost = case when v_cost > 0 then round((v_onhand * coalesce(v_old, 0) + p_qty * v_cost) / (v_onhand + p_qty), 4) else cost end,
         updated_at = now()
   where id = p_product;
  perform post_stock(b.id, v_wh, p_product, p_qty, 'purchase', case when v_cost > 0 then v_cost else coalesce(v_old, 0) end, 'manual_entry', null, 'Ingreso de insumo');
  return coalesce((select qty from stock_levels where warehouse_id = v_wh and product_id = p_product), 0);
end $$;

-- FUNCTION: supplies_waste(uuid, uuid, numeric, text)
CREATE FUNCTION public.supplies_waste(p_branch uuid, p_product uuid, p_qty numeric, p_reason text) RETURNS numeric
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_wh uuid; v_have numeric; v_cost numeric;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_supplies(b.id) or not has_perm('supplies.waste', b.id) then raise exception 'PERM_DENIED'; end if;
  if not org_writable(b.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if p_qty is null or p_qty <= 0 then raise exception 'Cantidad inválida'; end if;
  if coalesce(trim(p_reason), '') = '' then raise exception 'Indique el motivo de la salida'; end if;
  select cost into v_cost from products where id = p_product and company_id = b.company_id and deleted_at is null and product_type = 'ingredient';
  if not found then raise exception 'Producto inválido'; end if;
  v_wh := ensure_default_warehouse(b.id);
  v_have := coalesce((select qty from stock_levels where warehouse_id = v_wh and product_id = p_product), 0);
  if p_qty > v_have then raise exception 'No hay suficiente stock'; end if;
  perform post_stock(b.id, v_wh, p_product, -p_qty, 'adjustment', v_cost, 'stock_out', null, left('Merma: ' || trim(p_reason), 200));
  return v_have - p_qty;
end $$;

-- FUNCTION: table_check(public.orders, text)
CREATE FUNCTION public.table_check(p_order public.orders, p_key text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not can_serve_tables(p_order.branch_id) then raise exception 'Sin permiso'; end if;
  if p_order.vendor_id is distinct from auth.uid() and not is_branch_manager(p_order.branch_id)
     and not has_perm('tables.others', p_order.branch_id) then
    raise exception 'TABLE_NOT_YOURS';
  end if;
  if p_key is not null and not has_perm(p_key, p_order.branch_id) then raise exception 'PERM_DENIED'; end if;
end $$;

-- FUNCTION: table_customer_search(uuid, text)
CREATE FUNCTION public.table_customer_search(p_order uuid, p_q text) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o orders%rowtype; v_q text := lower(trim(coalesce(p_q, '')));
begin
  select * into o from orders where id = p_order;
  if not found then raise exception 'PERM_DENIED'; end if;
  perform table_check(o, 'tables.customer');
  if length(v_q) < 2 then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'phone', c.phone) order by c.name)
    from (select * from customers c where c.company_id = o.company_id and c.deleted_at is null and not c.is_walk_in
            and (lower(c.name) like '%' || v_q || '%' or coalesce(c.phone, '') like '%' || v_q || '%') order by c.name limit 8) c), '[]'::jsonb);
end $$;

-- FUNCTION: table_order(uuid)
CREATE FUNCTION public.table_order(p_order uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o orders%rowtype;
begin
  select * into o from orders where id = p_order;
  if not found or not can_serve_tables(o.branch_id) then raise exception 'Sin permiso'; end if;
  return jsonb_build_object(
    'id', o.id, 'status', o.status, 'guests', o.guests, 'currency', o.currency,
    'table', (select name from dining_tables where id = o.table_id),
    'courses', org_service(o.org_id, 'courses'),
    'customer', (select jsonb_build_object('id', c.id, 'name', c.name, 'phone', c.phone,
                   'visits', (select count(*) from orders x where x.customer_id = c.id and x.status = 'confirmed'))
                   from customers c where c.id = o.customer_id and not c.is_walk_in),
    'items', (select coalesce(jsonb_agg(jsonb_build_object(
                'id', i.id, 'description', i.description, 'qty', i.qty, 'price', i.unit_price,
                'total', i.line_total, 'notes', i.notes, 'kitchen', i.kitchen_status, 'course', i.course, 'held', i.held) order by i.created_at), '[]'::jsonb)
                from order_items i where i.order_id = o.id and i.kitchen_status is distinct from 'cancelled'));
end $$;

-- FUNCTION: table_qr_info(uuid, uuid)
CREATE FUNCTION public.table_qr_info(p_branch uuid, p_regenerate uuid DEFAULT NULL::uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_branch_manager(p_branch) then raise exception 'PERM_DENIED'; end if;
  if p_regenerate is not null then
    update dining_tables set qr_token = replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '')
     where id = p_regenerate and branch_id = p_branch;
  end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'token', t.qr_token, 'active', t.is_active) order by t.name)
                     from dining_tables t where t.branch_id = p_branch), '[]'::jsonb);
end $$;

-- FUNCTION: table_reopen_info(uuid)
CREATE FUNCTION public.table_reopen_info(p_order uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o orders%rowtype;
begin
  select * into o from orders where id = p_order;
  if not found or o.order_type <> 'dine_in' or o.table_id is null or o.status <> 'confirmed' then return jsonb_build_object('can', false); end if;
  return jsonb_build_object('can',
    has_perm('tables.reopen', o.branch_id)
    and not exists (select 1 from installments i where i.order_id = o.id and installment_paid(i.id) <> 0),
    'table_busy', exists (select 1 from orders x where x.table_id = o.table_id and x.status = 'draft'));
end $$;

-- FUNCTION: table_request_resolve(uuid, boolean, text, text)
CREATE FUNCTION public.table_request_resolve(p_request uuid, p_accept boolean, p_pay text, p_reason text DEFAULT NULL::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r table_requests%rowtype; v_order uuid;
begin
  select * into r from table_requests where id = p_request for update;
  if not found then raise exception 'REQUEST_NOT_FOUND'; end if;
  if not can_serve_tables(r.branch_id) then raise exception 'PERM_DENIED'; end if;
  if r.status <> 'pending' then raise exception 'REQUEST_NOT_PENDING'; end if;
  if p_accept then
    v_order := open_table_order(r.table_id, null);
    perform add_table_items(v_order, r.items);
    if r.notes is not null or r.customer_name is not null then
      update orders set notes = concat_ws(' · ', nullif(notes, ''), 'QR' || coalesce(' ' || r.customer_name, ''), r.notes) where id = v_order;
    end if;
    update table_requests set status = 'accepted', order_id = v_order,
           pay_method = case when p_pay = 'qr' then 'qr' else 'cash' end, resolved_by = auth.uid(), resolved_at = now()
     where id = r.id;
    return v_order;
  end if;
  update table_requests set status = 'rejected', reject_reason = nullif(left(trim(coalesce(p_reason, '')), 200), ''),
         resolved_by = auth.uid(), resolved_at = now() where id = r.id;
  return null;
end $$;

-- FUNCTION: table_requests_list(uuid)
CREATE FUNCTION public.table_requests_list(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not can_serve_tables(p_branch) then raise exception 'PERM_DENIED'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', r.id, 'table', t.name, 'at', r.created_at, 'notes', r.notes, 'customer', r.customer_name, 'pay_pref', r.pay_pref,
      'items', (select coalesce(jsonb_agg(jsonb_build_object('name', pr.name || coalesce(' · ' || (i->>'label'), ''), 'qty', (i->>'qty')::numeric,
                         'price', pr.unit_price + coalesce((i->>'delta')::numeric, 0), 'notes', i->>'notes') order by pr.name), '[]'::jsonb)
                  from jsonb_array_elements(r.items) i join products pr on pr.id = (i->>'product_id')::uuid),
      'total', (select coalesce(sum((pr.unit_price + coalesce((i->>'delta')::numeric, 0)) * (i->>'qty')::numeric), 0)
                  from jsonb_array_elements(r.items) i join products pr on pr.id = (i->>'product_id')::uuid))
      order by r.created_at)
    from table_requests r join dining_tables t on t.id = r.table_id
   where r.branch_id = p_branch and r.status = 'pending'), '[]'::jsonb);
end $$;

-- FUNCTION: tables_board(uuid)
CREATE FUNCTION public.tables_board(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not can_serve_tables(p_branch) then raise exception 'Sin permiso'; end if;
  return (
    select coalesce(jsonb_agg(jsonb_build_object(
             'id', t.id, 'name', t.name, 'seats', t.seats, 'area', a.name, 'active', t.is_active,
             'order_id', o.id, 'guests', o.guests, 'opened_at', o.created_at,
             'mine', o.vendor_id = auth.uid(), 'waiter', (select full_name from profiles where id = o.vendor_id),
             'total', coalesce((select sum(line_total) from order_items where order_id = o.id and kitchen_status is distinct from 'cancelled'), 0),
             'ready', (select count(*) from order_items where order_id = o.id and kitchen_status = 'ready'),
             'cooking', (select count(*) from order_items where order_id = o.id and kitchen_status in ('pending','preparing')),
             'reservation', (select jsonb_build_object('id', r.id, 'at', r.at, 'name', r.name, 'guests', r.guests)
                               from table_reservations r
                              where r.table_id = t.id and r.status = 'booked' and org_service(t.org_id, 'reservations')
                                and r.at >= now() - interval '30 minutes' and r.at < now() + interval '18 hours'
                              order by r.at limit 1))
           order by a.name nulls first, t.name), '[]'::jsonb)
      from dining_tables t
      left join dining_areas a on a.id = t.area_id
      left join orders o on o.table_id = t.id and o.status = 'draft'
     where t.branch_id = p_branch);
end $$;

-- FUNCTION: transfer_table(uuid, uuid)
CREATE FUNCTION public.transfer_table(p_order uuid, p_table uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o orders%rowtype; t dining_tables%rowtype;
begin
  select * into o from orders where id = p_order for update;
  if not found or o.status <> 'draft' or o.order_type <> 'dine_in' then raise exception 'La cuenta ya está cerrada'; end if;
  perform table_check(o, 'tables.transfer');
  select * into t from dining_tables where id = p_table and is_active;
  if not found or t.branch_id <> o.branch_id then raise exception 'Mesa inexistente'; end if;
  if t.id = o.table_id then return; end if;
  if exists (select 1 from orders where table_id = t.id and status = 'draft') then raise exception 'TABLE_BUSY'; end if;
  insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
  values (o.org_id, o.branch_id, 'orders', o.id, 'table_transfer', auth.uid(), jsonb_build_object('from', o.table_id, 'to', t.id));
  update orders set table_id = t.id where id = o.id;
end $$;

-- ======================================================================
-- Triggers
-- ======================================================================

-- TRIGGER: dining_areas dining_areas_scope
CREATE TRIGGER dining_areas_scope BEFORE INSERT OR UPDATE OF branch_id ON public.dining_areas FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: dining_tables dining_tables_audit
CREATE TRIGGER dining_tables_audit AFTER INSERT OR DELETE OR UPDATE ON public.dining_tables FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: dining_tables dining_tables_scope
CREATE TRIGGER dining_tables_scope BEFORE INSERT OR UPDATE OF branch_id ON public.dining_tables FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: table_requests live_table_requests
CREATE TRIGGER live_table_requests AFTER INSERT OR UPDATE ON public.table_requests FOR EACH ROW EXECUTE FUNCTION public.live_ping_req('tables');

-- TRIGGER: table_reservations live_table_reservations
CREATE TRIGGER live_table_reservations AFTER INSERT OR UPDATE ON public.table_reservations FOR EACH ROW EXECUTE FUNCTION public.live_ping('tables');

-- TRIGGER: modifier_groups modifier_groups_audit
CREATE TRIGGER modifier_groups_audit AFTER INSERT OR DELETE OR UPDATE ON public.modifier_groups FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: modifier_options modifier_options_audit
CREATE TRIGGER modifier_options_audit AFTER INSERT OR DELETE OR UPDATE ON public.modifier_options FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: order_item_modifiers order_item_modifiers_audit
CREATE TRIGGER order_item_modifiers_audit AFTER INSERT OR DELETE OR UPDATE ON public.order_item_modifiers FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: order_item_modifiers order_item_modifiers_scope
CREATE TRIGGER order_item_modifiers_scope BEFORE INSERT ON public.order_item_modifiers FOR EACH ROW EXECUTE FUNCTION public.fill_org_from_item();

-- TRIGGER: recipes recipes_audit
CREATE TRIGGER recipes_audit AFTER INSERT OR DELETE OR UPDATE ON public.recipes FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: dining_areas zz_cuenta_solo_lectura
CREATE TRIGGER zz_cuenta_solo_lectura BEFORE INSERT OR DELETE OR UPDATE ON public.dining_areas FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: dining_tables zz_cuenta_solo_lectura
CREATE TRIGGER zz_cuenta_solo_lectura BEFORE INSERT OR DELETE OR UPDATE ON public.dining_tables FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: modifier_groups zz_cuenta_solo_lectura
CREATE TRIGGER zz_cuenta_solo_lectura BEFORE INSERT OR DELETE OR UPDATE ON public.modifier_groups FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: modifier_options zz_cuenta_solo_lectura
CREATE TRIGGER zz_cuenta_solo_lectura BEFORE INSERT OR DELETE OR UPDATE ON public.modifier_options FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: order_dispatches zz_cuenta_solo_lectura
CREATE TRIGGER zz_cuenta_solo_lectura BEFORE INSERT OR DELETE OR UPDATE ON public.order_dispatches FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: order_item_events zz_cuenta_solo_lectura
CREATE TRIGGER zz_cuenta_solo_lectura BEFORE INSERT OR DELETE OR UPDATE ON public.order_item_events FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: order_item_modifiers zz_cuenta_solo_lectura
CREATE TRIGGER zz_cuenta_solo_lectura BEFORE INSERT OR DELETE OR UPDATE ON public.order_item_modifiers FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: product_modifier_groups zz_cuenta_solo_lectura
CREATE TRIGGER zz_cuenta_solo_lectura BEFORE INSERT OR DELETE OR UPDATE ON public.product_modifier_groups FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: recipes zz_cuenta_solo_lectura
CREATE TRIGGER zz_cuenta_solo_lectura BEFORE INSERT OR DELETE OR UPDATE ON public.recipes FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: table_requests zz_cuenta_solo_lectura
CREATE TRIGGER zz_cuenta_solo_lectura BEFORE INSERT OR DELETE OR UPDATE ON public.table_requests FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: table_reservations zz_cuenta_solo_lectura
CREATE TRIGGER zz_cuenta_solo_lectura BEFORE INSERT OR DELETE OR UPDATE ON public.table_reservations FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- ======================================================================
-- Seguridad por fila (RLS)
-- ======================================================================

-- POLICY: dining_areas areas_read
CREATE POLICY areas_read ON public.dining_areas FOR SELECT TO authenticated USING ((public.org_reader(org_id) OR public.is_branch_member(branch_id) OR public.is_branch_manager(branch_id)));

-- POLICY: dining_areas areas_write_del
CREATE POLICY areas_write_del ON public.dining_areas FOR DELETE TO authenticated USING (public.is_branch_manager(branch_id));

-- POLICY: dining_areas areas_write_ins
CREATE POLICY areas_write_ins ON public.dining_areas FOR INSERT TO authenticated WITH CHECK ((public.is_branch_manager(branch_id) AND public.module_enabled(org_id, 'restaurant'::text)));

-- POLICY: dining_areas areas_write_upd
CREATE POLICY areas_write_upd ON public.dining_areas FOR UPDATE TO authenticated USING (public.is_branch_manager(branch_id)) WITH CHECK ((public.is_branch_manager(branch_id) AND public.module_enabled(org_id, 'restaurant'::text)));

-- ROW SECURITY: dining_areas
ALTER TABLE public.dining_areas ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: dining_tables
ALTER TABLE public.dining_tables ENABLE ROW LEVEL SECURITY;

-- POLICY: order_dispatches dispatch_read
CREATE POLICY dispatch_read ON public.order_dispatches FOR SELECT USING ((public.org_reader(org_id) OR public.is_branch_member(branch_id)));

-- POLICY: modifier_groups modgroups_read
CREATE POLICY modgroups_read ON public.modifier_groups FOR SELECT TO authenticated USING ((public.is_company_member(company_id) OR public.has_company_role(company_id, '{supervisor}'::public.app_role[])));

-- POLICY: modifier_groups modgroups_write_del
CREATE POLICY modgroups_write_del ON public.modifier_groups FOR DELETE TO authenticated USING (public.has_company_role(company_id, '{supervisor}'::public.app_role[]));

-- POLICY: modifier_groups modgroups_write_ins
CREATE POLICY modgroups_write_ins ON public.modifier_groups FOR INSERT TO authenticated WITH CHECK (public.has_company_role(company_id, '{supervisor}'::public.app_role[]));

-- POLICY: modifier_groups modgroups_write_upd
CREATE POLICY modgroups_write_upd ON public.modifier_groups FOR UPDATE TO authenticated USING (public.has_company_role(company_id, '{supervisor}'::public.app_role[])) WITH CHECK (public.has_company_role(company_id, '{supervisor}'::public.app_role[]));

-- ROW SECURITY: modifier_groups
ALTER TABLE public.modifier_groups ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: modifier_options
ALTER TABLE public.modifier_options ENABLE ROW LEVEL SECURITY;

-- POLICY: modifier_options modopts_read
CREATE POLICY modopts_read ON public.modifier_options FOR SELECT TO authenticated USING ((public.is_org_member(org_id) OR (EXISTS ( SELECT 1
   FROM public.modifier_groups g
  WHERE ((g.id = modifier_options.group_id) AND public.has_company_role(g.company_id, '{supervisor}'::public.app_role[]))))));

-- POLICY: modifier_options modopts_write_del
CREATE POLICY modopts_write_del ON public.modifier_options FOR DELETE TO authenticated USING ((EXISTS ( SELECT 1
   FROM public.modifier_groups g
  WHERE ((g.id = modifier_options.group_id) AND public.has_company_role(g.company_id, '{supervisor}'::public.app_role[])))));

-- POLICY: modifier_options modopts_write_ins
CREATE POLICY modopts_write_ins ON public.modifier_options FOR INSERT TO authenticated WITH CHECK ((EXISTS ( SELECT 1
   FROM public.modifier_groups g
  WHERE ((g.id = modifier_options.group_id) AND public.has_company_role(g.company_id, '{supervisor}'::public.app_role[])))));

-- POLICY: modifier_options modopts_write_upd
CREATE POLICY modopts_write_upd ON public.modifier_options FOR UPDATE TO authenticated USING ((EXISTS ( SELECT 1
   FROM public.modifier_groups g
  WHERE ((g.id = modifier_options.group_id) AND public.has_company_role(g.company_id, '{supervisor}'::public.app_role[]))))) WITH CHECK ((EXISTS ( SELECT 1
   FROM public.modifier_groups g
  WHERE ((g.id = modifier_options.group_id) AND public.has_company_role(g.company_id, '{supervisor}'::public.app_role[])))));

-- POLICY: order_item_modifiers oim_read
CREATE POLICY oim_read ON public.order_item_modifiers FOR SELECT TO authenticated USING (((EXISTS ( SELECT 1
   FROM public.order_items oi
  WHERE (oi.id = order_item_modifiers.order_item_id))) OR (EXISTS ( SELECT 1
   FROM public.order_items oi
  WHERE ((oi.id = order_item_modifiers.order_item_id) AND public.can_edit_order(oi.order_id))))));

-- POLICY: order_item_modifiers oim_write_del
CREATE POLICY oim_write_del ON public.order_item_modifiers FOR DELETE TO authenticated USING ((EXISTS ( SELECT 1
   FROM public.order_items oi
  WHERE ((oi.id = order_item_modifiers.order_item_id) AND public.can_edit_order(oi.order_id)))));

-- POLICY: order_item_modifiers oim_write_ins
CREATE POLICY oim_write_ins ON public.order_item_modifiers FOR INSERT TO authenticated WITH CHECK ((EXISTS ( SELECT 1
   FROM public.order_items oi
  WHERE ((oi.id = order_item_modifiers.order_item_id) AND public.can_edit_order(oi.order_id)))));

-- POLICY: order_item_modifiers oim_write_upd
CREATE POLICY oim_write_upd ON public.order_item_modifiers FOR UPDATE TO authenticated USING ((EXISTS ( SELECT 1
   FROM public.order_items oi
  WHERE ((oi.id = order_item_modifiers.order_item_id) AND public.can_edit_order(oi.order_id))))) WITH CHECK ((EXISTS ( SELECT 1
   FROM public.order_items oi
  WHERE ((oi.id = order_item_modifiers.order_item_id) AND public.can_edit_order(oi.order_id)))));

-- ROW SECURITY: order_dispatches
ALTER TABLE public.order_dispatches ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: order_item_events
ALTER TABLE public.order_item_events ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: order_item_modifiers
ALTER TABLE public.order_item_modifiers ENABLE ROW LEVEL SECURITY;

-- POLICY: product_modifier_groups pmg_read
CREATE POLICY pmg_read ON public.product_modifier_groups FOR SELECT TO authenticated USING ((public.is_org_member(org_id) OR (EXISTS ( SELECT 1
   FROM public.products p
  WHERE ((p.id = product_modifier_groups.product_id) AND public.has_company_role(p.company_id, '{supervisor}'::public.app_role[]))))));

-- POLICY: product_modifier_groups pmg_write_del
CREATE POLICY pmg_write_del ON public.product_modifier_groups FOR DELETE TO authenticated USING ((EXISTS ( SELECT 1
   FROM public.products p
  WHERE ((p.id = product_modifier_groups.product_id) AND public.has_company_role(p.company_id, '{supervisor}'::public.app_role[])))));

-- POLICY: product_modifier_groups pmg_write_ins
CREATE POLICY pmg_write_ins ON public.product_modifier_groups FOR INSERT TO authenticated WITH CHECK ((EXISTS ( SELECT 1
   FROM public.products p
  WHERE ((p.id = product_modifier_groups.product_id) AND public.has_company_role(p.company_id, '{supervisor}'::public.app_role[])))));

-- POLICY: product_modifier_groups pmg_write_upd
CREATE POLICY pmg_write_upd ON public.product_modifier_groups FOR UPDATE TO authenticated USING ((EXISTS ( SELECT 1
   FROM public.products p
  WHERE ((p.id = product_modifier_groups.product_id) AND public.has_company_role(p.company_id, '{supervisor}'::public.app_role[]))))) WITH CHECK ((EXISTS ( SELECT 1
   FROM public.products p
  WHERE ((p.id = product_modifier_groups.product_id) AND public.has_company_role(p.company_id, '{supervisor}'::public.app_role[])))));

-- ROW SECURITY: product_modifier_groups
ALTER TABLE public.product_modifier_groups ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: recipes
ALTER TABLE public.recipes ENABLE ROW LEVEL SECURITY;

-- POLICY: recipes recipes_read
CREATE POLICY recipes_read ON public.recipes FOR SELECT TO authenticated USING ((public.is_org_member(org_id) OR (public.is_org_owner(org_id) OR (EXISTS ( SELECT 1
   FROM public.products p
  WHERE ((p.id = recipes.product_id) AND public.has_company_role(p.company_id, '{supervisor,storekeeper}'::public.app_role[])))))));

-- POLICY: recipes recipes_write_del
CREATE POLICY recipes_write_del ON public.recipes FOR DELETE TO authenticated USING ((public.is_org_owner(org_id) OR (EXISTS ( SELECT 1
   FROM public.products p
  WHERE ((p.id = recipes.product_id) AND public.has_company_role(p.company_id, '{supervisor,storekeeper}'::public.app_role[]))))));

-- POLICY: recipes recipes_write_ins
CREATE POLICY recipes_write_ins ON public.recipes FOR INSERT TO authenticated WITH CHECK ((public.is_org_owner(org_id) OR (EXISTS ( SELECT 1
   FROM public.products p
  WHERE ((p.id = recipes.product_id) AND public.has_company_role(p.company_id, '{supervisor,storekeeper}'::public.app_role[]))))));

-- POLICY: recipes recipes_write_upd
CREATE POLICY recipes_write_upd ON public.recipes FOR UPDATE TO authenticated USING ((public.is_org_owner(org_id) OR (EXISTS ( SELECT 1
   FROM public.products p
  WHERE ((p.id = recipes.product_id) AND public.has_company_role(p.company_id, '{supervisor,storekeeper}'::public.app_role[])))))) WITH CHECK ((public.is_org_owner(org_id) OR (EXISTS ( SELECT 1
   FROM public.products p
  WHERE ((p.id = recipes.product_id) AND public.has_company_role(p.company_id, '{supervisor,storekeeper}'::public.app_role[]))))));

-- ROW SECURITY: table_requests
ALTER TABLE public.table_requests ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: table_reservations
ALTER TABLE public.table_reservations ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: table_send_batches
ALTER TABLE public.table_send_batches ENABLE ROW LEVEL SECURITY;

-- POLICY: dining_tables tables_read
CREATE POLICY tables_read ON public.dining_tables FOR SELECT TO authenticated USING ((public.org_reader(org_id) OR public.is_branch_member(branch_id) OR public.is_branch_manager(branch_id)));

-- POLICY: dining_tables tables_write_del
CREATE POLICY tables_write_del ON public.dining_tables FOR DELETE TO authenticated USING (public.is_branch_manager(branch_id));

-- POLICY: dining_tables tables_write_ins
CREATE POLICY tables_write_ins ON public.dining_tables FOR INSERT TO authenticated WITH CHECK ((public.is_branch_manager(branch_id) AND public.module_enabled(org_id, 'restaurant'::text)));

-- POLICY: dining_tables tables_write_upd
CREATE POLICY tables_write_upd ON public.dining_tables FOR UPDATE TO authenticated USING (public.is_branch_manager(branch_id)) WITH CHECK ((public.is_branch_manager(branch_id) AND public.module_enabled(org_id, 'restaurant'::text)));

-- ======================================================================
-- Permisos (GRANT/REVOKE)
-- ======================================================================

-- ACL: FUNCTION add_table_items(p_order uuid, p_items jsonb, p_client uuid)
REVOKE ALL ON FUNCTION public.add_table_items(p_order uuid, p_items jsonb, p_client uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.add_table_items(p_order uuid, p_items jsonb, p_client uuid) TO authenticated;
GRANT ALL ON FUNCTION public.add_table_items(p_order uuid, p_items jsonb, p_client uuid) TO service_role;

-- ACL: FUNCTION can_charge_tables(p_branch uuid)
REVOKE ALL ON FUNCTION public.can_charge_tables(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_charge_tables(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.can_charge_tables(p_branch uuid) TO service_role;

-- ACL: FUNCTION can_serve_tables(p_branch uuid)
REVOKE ALL ON FUNCTION public.can_serve_tables(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_serve_tables(p_branch uuid) TO service_role;

-- ACL: FUNCTION can_supplies(p_branch uuid)
REVOKE ALL ON FUNCTION public.can_supplies(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_supplies(p_branch uuid) TO service_role;

-- ACL: FUNCTION close_table(p_order uuid, p_tip numeric, p_discount numeric)
REVOKE ALL ON FUNCTION public.close_table(p_order uuid, p_tip numeric, p_discount numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.close_table(p_order uuid, p_tip numeric, p_discount numeric) TO authenticated;
GRANT ALL ON FUNCTION public.close_table(p_order uuid, p_tip numeric, p_discount numeric) TO service_role;

-- ACL: FUNCTION close_table_split(p_order uuid, p_items uuid[], p_tip numeric, p_discount numeric)
REVOKE ALL ON FUNCTION public.close_table_split(p_order uuid, p_items uuid[], p_tip numeric, p_discount numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.close_table_split(p_order uuid, p_items uuid[], p_tip numeric, p_discount numeric) TO authenticated;
GRANT ALL ON FUNCTION public.close_table_split(p_order uuid, p_items uuid[], p_tip numeric, p_discount numeric) TO service_role;

-- ACL: FUNCTION delete_modifier_group(p_id uuid)
REVOKE ALL ON FUNCTION public.delete_modifier_group(p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.delete_modifier_group(p_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.delete_modifier_group(p_id uuid) TO service_role;

-- ACL: FUNCTION dispatch_mark(p_order uuid, p_note text)
REVOKE ALL ON FUNCTION public.dispatch_mark(p_order uuid, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.dispatch_mark(p_order uuid, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.dispatch_mark(p_order uuid, p_note text) TO service_role;

-- ACL: FUNCTION dispatch_queue(p_branch uuid, p_done boolean)
REVOKE ALL ON FUNCTION public.dispatch_queue(p_branch uuid, p_done boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.dispatch_queue(p_branch uuid, p_done boolean) TO authenticated;
GRANT ALL ON FUNCTION public.dispatch_queue(p_branch uuid, p_done boolean) TO service_role;

-- ACL: FUNCTION dispatch_set(p_branch uuid, p_on boolean)
REVOKE ALL ON FUNCTION public.dispatch_set(p_branch uuid, p_on boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.dispatch_set(p_branch uuid, p_on boolean) TO authenticated;
GRANT ALL ON FUNCTION public.dispatch_set(p_branch uuid, p_on boolean) TO service_role;

-- ACL: FUNCTION fire_course(p_order uuid, p_course integer)
REVOKE ALL ON FUNCTION public.fire_course(p_order uuid, p_course integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.fire_course(p_order uuid, p_course integer) TO authenticated;
GRANT ALL ON FUNCTION public.fire_course(p_order uuid, p_course integer) TO service_role;

-- ACL: FUNCTION get_kitchen_queue(p_branch uuid, p_station text)
REVOKE ALL ON FUNCTION public.get_kitchen_queue(p_branch uuid, p_station text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.get_kitchen_queue(p_branch uuid, p_station text) TO authenticated;
GRANT ALL ON FUNCTION public.get_kitchen_queue(p_branch uuid, p_station text) TO service_role;

-- ACL: FUNCTION guard_draft_children()
REVOKE ALL ON FUNCTION public.guard_draft_children() FROM PUBLIC;
GRANT ALL ON FUNCTION public.guard_draft_children() TO service_role;

-- ACL: FUNCTION item_options_check(p_product uuid, p_options jsonb)
REVOKE ALL ON FUNCTION public.item_options_check(p_product uuid, p_options jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.item_options_check(p_product uuid, p_options jsonb) TO service_role;

-- ACL: FUNCTION kitchen_item_codes(p_branch uuid, p_items uuid[])
REVOKE ALL ON FUNCTION public.kitchen_item_codes(p_branch uuid, p_items uuid[]) FROM PUBLIC;
GRANT ALL ON FUNCTION public.kitchen_item_codes(p_branch uuid, p_items uuid[]) TO authenticated;
GRANT ALL ON FUNCTION public.kitchen_item_codes(p_branch uuid, p_items uuid[]) TO service_role;

-- ACL: FUNCTION kitchen_menu(p_branch uuid)
REVOKE ALL ON FUNCTION public.kitchen_menu(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.kitchen_menu(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.kitchen_menu(p_branch uuid) TO service_role;

-- ACL: FUNCTION kitchen_products(p_company uuid)
REVOKE ALL ON FUNCTION public.kitchen_products(p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.kitchen_products(p_company uuid) TO authenticated;
GRANT ALL ON FUNCTION public.kitchen_products(p_company uuid) TO service_role;

-- ACL: FUNCTION log_order_item_event()
REVOKE ALL ON FUNCTION public.log_order_item_event() FROM PUBLIC;
GRANT ALL ON FUNCTION public.log_order_item_event() TO service_role;

-- ACL: FUNCTION meal_window_now(p_company uuid, p_branch uuid, OUT k text, OUT started timestamp with time zone)
REVOKE ALL ON FUNCTION public.meal_window_now(p_company uuid, p_branch uuid, OUT k text, OUT started timestamp with time zone) FROM PUBLIC;
GRANT ALL ON FUNCTION public.meal_window_now(p_company uuid, p_branch uuid, OUT k text, OUT started timestamp with time zone) TO service_role;

-- ACL: FUNCTION merge_tables(p_order uuid, p_into uuid)
REVOKE ALL ON FUNCTION public.merge_tables(p_order uuid, p_into uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.merge_tables(p_order uuid, p_into uuid) TO authenticated;
GRANT ALL ON FUNCTION public.merge_tables(p_order uuid, p_into uuid) TO service_role;

-- ACL: FUNCTION modifier_groups_admin(p_company uuid)
REVOKE ALL ON FUNCTION public.modifier_groups_admin(p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.modifier_groups_admin(p_company uuid) TO authenticated;
GRANT ALL ON FUNCTION public.modifier_groups_admin(p_company uuid) TO service_role;

-- ACL: FUNCTION my_can_charge_tables()
REVOKE ALL ON FUNCTION public.my_can_charge_tables() FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_can_charge_tables() TO authenticated;
GRANT ALL ON FUNCTION public.my_can_charge_tables() TO service_role;

-- ACL: FUNCTION my_service_alerts(p_since timestamp with time zone)
REVOKE ALL ON FUNCTION public.my_service_alerts(p_since timestamp with time zone) FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_service_alerts(p_since timestamp with time zone) TO authenticated;
GRANT ALL ON FUNCTION public.my_service_alerts(p_since timestamp with time zone) TO service_role;

-- ACL: FUNCTION my_supplies_access()
REVOKE ALL ON FUNCTION public.my_supplies_access() FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_supplies_access() TO authenticated;
GRANT ALL ON FUNCTION public.my_supplies_access() TO service_role;

-- ACL: FUNCTION my_supplies_branches()
REVOKE ALL ON FUNCTION public.my_supplies_branches() FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_supplies_branches() TO authenticated;
GRANT ALL ON FUNCTION public.my_supplies_branches() TO service_role;

-- ACL: FUNCTION open_table(p_table uuid, p_guests integer)
REVOKE ALL ON FUNCTION public.open_table(p_table uuid, p_guests integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.open_table(p_table uuid, p_guests integer) TO authenticated;
GRANT ALL ON FUNCTION public.open_table(p_table uuid, p_guests integer) TO service_role;

-- ACL: FUNCTION open_table_order(p_table uuid, p_guests integer)
REVOKE ALL ON FUNCTION public.open_table_order(p_table uuid, p_guests integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.open_table_order(p_table uuid, p_guests integer) TO authenticated;
GRANT ALL ON FUNCTION public.open_table_order(p_table uuid, p_guests integer) TO service_role;

-- ACL: FUNCTION order_item_history(p_order uuid)
REVOKE ALL ON FUNCTION public.order_item_history(p_order uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.order_item_history(p_order uuid) TO authenticated;
GRANT ALL ON FUNCTION public.order_item_history(p_order uuid) TO service_role;

-- ACL: FUNCTION order_items_portions()
REVOKE ALL ON FUNCTION public.order_items_portions() FROM PUBLIC;
GRANT ALL ON FUNCTION public.order_items_portions() TO service_role;

-- ACL: FUNCTION portions_admin(p_company uuid)
REVOKE ALL ON FUNCTION public.portions_admin(p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.portions_admin(p_company uuid) TO authenticated;
GRANT ALL ON FUNCTION public.portions_admin(p_company uuid) TO service_role;

-- ACL: FUNCTION portions_left(p_product uuid, p_branch uuid)
REVOKE ALL ON FUNCTION public.portions_left(p_product uuid, p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.portions_left(p_product uuid, p_branch uuid) TO service_role;

-- ACL: FUNCTION pos_tables(p_branch uuid)
REVOKE ALL ON FUNCTION public.pos_tables(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.pos_tables(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.pos_tables(p_branch uuid) TO service_role;

-- ACL: FUNCTION product_mods_json(p_product uuid)
REVOKE ALL ON FUNCTION public.product_mods_json(p_product uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.product_mods_json(p_product uuid) TO service_role;

-- ACL: FUNCTION product_recipe(p_product uuid)
REVOKE ALL ON FUNCTION public.product_recipe(p_product uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.product_recipe(p_product uuid) TO authenticated;
GRANT ALL ON FUNCTION public.product_recipe(p_product uuid) TO service_role;

-- ACL: FUNCTION public_ready_screen(p_token text)
GRANT ALL ON FUNCTION public.public_ready_screen(p_token text) TO authenticated;
GRANT ALL ON FUNCTION public.public_ready_screen(p_token text) TO service_role;
GRANT ALL ON FUNCTION public.public_ready_screen(p_token text) TO anon;

-- ACL: FUNCTION public_table_menu(p_token text)
REVOKE ALL ON FUNCTION public.public_table_menu(p_token text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.public_table_menu(p_token text) TO authenticated;
GRANT ALL ON FUNCTION public.public_table_menu(p_token text) TO service_role;
GRANT ALL ON FUNCTION public.public_table_menu(p_token text) TO anon;

-- ACL: FUNCTION public_table_order(p_token text, p_items jsonb, p_notes text, p_name text, p_pay text)
REVOKE ALL ON FUNCTION public.public_table_order(p_token text, p_items jsonb, p_notes text, p_name text, p_pay text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.public_table_order(p_token text, p_items jsonb, p_notes text, p_name text, p_pay text) TO authenticated;
GRANT ALL ON FUNCTION public.public_table_order(p_token text, p_items jsonb, p_notes text, p_name text, p_pay text) TO service_role;
GRANT ALL ON FUNCTION public.public_table_order(p_token text, p_items jsonb, p_notes text, p_name text, p_pay text) TO anon;

-- ACL: FUNCTION public_table_pay_qr(p_token text, p_request uuid)
REVOKE ALL ON FUNCTION public.public_table_pay_qr(p_token text, p_request uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.public_table_pay_qr(p_token text, p_request uuid) TO authenticated;
GRANT ALL ON FUNCTION public.public_table_pay_qr(p_token text, p_request uuid) TO service_role;

-- ACL: FUNCTION public_table_status(p_token text, p_request uuid)
REVOKE ALL ON FUNCTION public.public_table_status(p_token text, p_request uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.public_table_status(p_token text, p_request uuid) TO authenticated;
GRANT ALL ON FUNCTION public.public_table_status(p_token text, p_request uuid) TO service_role;
GRANT ALL ON FUNCTION public.public_table_status(p_token text, p_request uuid) TO anon;

-- ACL: FUNCTION push_claim_ready(p_order uuid)
REVOKE ALL ON FUNCTION public.push_claim_ready(p_order uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.push_claim_ready(p_order uuid) TO service_role;

-- ACL: FUNCTION push_claim_table(p_request uuid, p_event text)
REVOKE ALL ON FUNCTION public.push_claim_table(p_request uuid, p_event text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.push_claim_table(p_request uuid, p_event text) TO service_role;

-- ACL: FUNCTION ready_orders(p_branch uuid)
REVOKE ALL ON FUNCTION public.ready_orders(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ready_orders(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.ready_orders(p_branch uuid) TO service_role;

-- ACL: FUNCTION ready_screen_info(p_branch uuid, p_regenerate boolean)
REVOKE ALL ON FUNCTION public.ready_screen_info(p_branch uuid, p_regenerate boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ready_screen_info(p_branch uuid, p_regenerate boolean) TO authenticated;
GRANT ALL ON FUNCTION public.ready_screen_info(p_branch uuid, p_regenerate boolean) TO service_role;

-- ACL: FUNCTION release_table(p_order uuid)
REVOKE ALL ON FUNCTION public.release_table(p_order uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.release_table(p_order uuid) TO authenticated;
GRANT ALL ON FUNCTION public.release_table(p_order uuid) TO service_role;

-- ACL: FUNCTION remove_table_item(p_item uuid)
REVOKE ALL ON FUNCTION public.remove_table_item(p_item uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.remove_table_item(p_item uuid) TO authenticated;
GRANT ALL ON FUNCTION public.remove_table_item(p_item uuid) TO service_role;

-- ACL: FUNCTION reopen_table_order(p_order uuid)
REVOKE ALL ON FUNCTION public.reopen_table_order(p_order uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.reopen_table_order(p_order uuid) TO authenticated;
GRANT ALL ON FUNCTION public.reopen_table_order(p_order uuid) TO service_role;

-- ACL: FUNCTION reservations_list(p_branch uuid, p_day date)
REVOKE ALL ON FUNCTION public.reservations_list(p_branch uuid, p_day date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.reservations_list(p_branch uuid, p_day date) TO authenticated;
GRANT ALL ON FUNCTION public.reservations_list(p_branch uuid, p_day date) TO service_role;

-- ACL: FUNCTION save_modifier_group(p_company uuid, p_id uuid, p_name text, p_min integer, p_max integer, p_options jsonb, p_products uuid[])
REVOKE ALL ON FUNCTION public.save_modifier_group(p_company uuid, p_id uuid, p_name text, p_min integer, p_max integer, p_options jsonb, p_products uuid[]) FROM PUBLIC;
GRANT ALL ON FUNCTION public.save_modifier_group(p_company uuid, p_id uuid, p_name text, p_min integer, p_max integer, p_options jsonb, p_products uuid[]) TO authenticated;
GRANT ALL ON FUNCTION public.save_modifier_group(p_company uuid, p_id uuid, p_name text, p_min integer, p_max integer, p_options jsonb, p_products uuid[]) TO service_role;

-- ACL: FUNCTION save_product_recipe(p_product uuid, p_items jsonb)
REVOKE ALL ON FUNCTION public.save_product_recipe(p_product uuid, p_items jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.save_product_recipe(p_product uuid, p_items jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.save_product_recipe(p_product uuid, p_items jsonb) TO service_role;

-- ACL: FUNCTION save_reservation(p_id uuid, p_branch uuid, p_table uuid, p_name text, p_phone text, p_guests integer, p_at timestamp with time zone, p_notes text)
REVOKE ALL ON FUNCTION public.save_reservation(p_id uuid, p_branch uuid, p_table uuid, p_name text, p_phone text, p_guests integer, p_at timestamp with time zone, p_notes text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.save_reservation(p_id uuid, p_branch uuid, p_table uuid, p_name text, p_phone text, p_guests integer, p_at timestamp with time zone, p_notes text) TO authenticated;
GRANT ALL ON FUNCTION public.save_reservation(p_id uuid, p_branch uuid, p_table uuid, p_name text, p_phone text, p_guests integer, p_at timestamp with time zone, p_notes text) TO service_role;

-- ACL: FUNCTION save_table(p_id uuid, p_branch uuid, p_name text, p_seats integer, p_area text, p_active boolean)
REVOKE ALL ON FUNCTION public.save_table(p_id uuid, p_branch uuid, p_name text, p_seats integer, p_area text, p_active boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.save_table(p_id uuid, p_branch uuid, p_name text, p_seats integer, p_area text, p_active boolean) TO authenticated;
GRANT ALL ON FUNCTION public.save_table(p_id uuid, p_branch uuid, p_name text, p_seats integer, p_area text, p_active boolean) TO service_role;

-- ACL: FUNCTION serve_order(p_order uuid)
REVOKE ALL ON FUNCTION public.serve_order(p_order uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.serve_order(p_order uuid) TO authenticated;
GRANT ALL ON FUNCTION public.serve_order(p_order uuid) TO service_role;

-- ACL: FUNCTION set_item_ready_at()
REVOKE ALL ON FUNCTION public.set_item_ready_at() FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_item_ready_at() TO service_role;

-- ACL: FUNCTION set_kitchen_item_status(p_item uuid, p_status public.kitchen_status)
REVOKE ALL ON FUNCTION public.set_kitchen_item_status(p_item uuid, p_status public.kitchen_status) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_kitchen_item_status(p_item uuid, p_status public.kitchen_status) TO authenticated;
GRANT ALL ON FUNCTION public.set_kitchen_item_status(p_item uuid, p_status public.kitchen_status) TO service_role;

-- ACL: FUNCTION set_kitchen_status()
REVOKE ALL ON FUNCTION public.set_kitchen_status() FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_kitchen_status() TO service_role;

-- ACL: FUNCTION set_meal_windows(p_company uuid, p_windows jsonb)
REVOKE ALL ON FUNCTION public.set_meal_windows(p_company uuid, p_windows jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_meal_windows(p_company uuid, p_windows jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.set_meal_windows(p_company uuid, p_windows jsonb) TO service_role;

-- ACL: FUNCTION set_product_portions(p_product uuid, p_portions jsonb)
REVOKE ALL ON FUNCTION public.set_product_portions(p_product uuid, p_portions jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_product_portions(p_product uuid, p_portions jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.set_product_portions(p_product uuid, p_portions jsonb) TO service_role;

-- ACL: FUNCTION set_product_sold_out(p_product uuid, p_value boolean)
REVOKE ALL ON FUNCTION public.set_product_sold_out(p_product uuid, p_value boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_product_sold_out(p_product uuid, p_value boolean) TO authenticated;
GRANT ALL ON FUNCTION public.set_product_sold_out(p_product uuid, p_value boolean) TO service_role;

-- ACL: FUNCTION set_product_station(p_product uuid, p_station text)
REVOKE ALL ON FUNCTION public.set_product_station(p_product uuid, p_station text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_product_station(p_product uuid, p_station text) TO authenticated;
GRANT ALL ON FUNCTION public.set_product_station(p_product uuid, p_station text) TO service_role;

-- ACL: FUNCTION set_reservation_status(p_id uuid, p_status text)
REVOKE ALL ON FUNCTION public.set_reservation_status(p_id uuid, p_status text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_reservation_status(p_id uuid, p_status text) TO authenticated;
GRANT ALL ON FUNCTION public.set_reservation_status(p_id uuid, p_status text) TO service_role;

-- ACL: FUNCTION set_table_customer(p_order uuid, p_customer uuid, p_name text, p_phone text)
REVOKE ALL ON FUNCTION public.set_table_customer(p_order uuid, p_customer uuid, p_name text, p_phone text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_table_customer(p_order uuid, p_customer uuid, p_name text, p_phone text) TO authenticated;
GRANT ALL ON FUNCTION public.set_table_customer(p_order uuid, p_customer uuid, p_name text, p_phone text) TO service_role;

-- ACL: FUNCTION supplies_create(p_branch uuid, p_name text, p_unit text, p_cost numeric, p_min numeric)
REVOKE ALL ON FUNCTION public.supplies_create(p_branch uuid, p_name text, p_unit text, p_cost numeric, p_min numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.supplies_create(p_branch uuid, p_name text, p_unit text, p_cost numeric, p_min numeric) TO authenticated;
GRANT ALL ON FUNCTION public.supplies_create(p_branch uuid, p_name text, p_unit text, p_cost numeric, p_min numeric) TO service_role;

-- ACL: FUNCTION supplies_delete(p_branch uuid, p_product uuid)
REVOKE ALL ON FUNCTION public.supplies_delete(p_branch uuid, p_product uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.supplies_delete(p_branch uuid, p_product uuid) TO authenticated;
GRANT ALL ON FUNCTION public.supplies_delete(p_branch uuid, p_product uuid) TO service_role;

-- ACL: FUNCTION supplies_list(p_branch uuid)
REVOKE ALL ON FUNCTION public.supplies_list(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.supplies_list(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.supplies_list(p_branch uuid) TO service_role;

-- ACL: FUNCTION supplies_receive(p_branch uuid, p_product uuid, p_qty numeric, p_cost numeric)
REVOKE ALL ON FUNCTION public.supplies_receive(p_branch uuid, p_product uuid, p_qty numeric, p_cost numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.supplies_receive(p_branch uuid, p_product uuid, p_qty numeric, p_cost numeric) TO authenticated;
GRANT ALL ON FUNCTION public.supplies_receive(p_branch uuid, p_product uuid, p_qty numeric, p_cost numeric) TO service_role;

-- ACL: FUNCTION supplies_waste(p_branch uuid, p_product uuid, p_qty numeric, p_reason text)
REVOKE ALL ON FUNCTION public.supplies_waste(p_branch uuid, p_product uuid, p_qty numeric, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.supplies_waste(p_branch uuid, p_product uuid, p_qty numeric, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION public.supplies_waste(p_branch uuid, p_product uuid, p_qty numeric, p_reason text) TO service_role;

-- ACL: FUNCTION table_check(p_order public.orders, p_key text)
REVOKE ALL ON FUNCTION public.table_check(p_order public.orders, p_key text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.table_check(p_order public.orders, p_key text) TO service_role;

-- ACL: FUNCTION table_customer_search(p_order uuid, p_q text)
REVOKE ALL ON FUNCTION public.table_customer_search(p_order uuid, p_q text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.table_customer_search(p_order uuid, p_q text) TO authenticated;
GRANT ALL ON FUNCTION public.table_customer_search(p_order uuid, p_q text) TO service_role;

-- ACL: FUNCTION table_order(p_order uuid)
REVOKE ALL ON FUNCTION public.table_order(p_order uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.table_order(p_order uuid) TO authenticated;
GRANT ALL ON FUNCTION public.table_order(p_order uuid) TO service_role;

-- ACL: FUNCTION table_qr_info(p_branch uuid, p_regenerate uuid)
REVOKE ALL ON FUNCTION public.table_qr_info(p_branch uuid, p_regenerate uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.table_qr_info(p_branch uuid, p_regenerate uuid) TO authenticated;
GRANT ALL ON FUNCTION public.table_qr_info(p_branch uuid, p_regenerate uuid) TO service_role;

-- ACL: FUNCTION table_reopen_info(p_order uuid)
REVOKE ALL ON FUNCTION public.table_reopen_info(p_order uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.table_reopen_info(p_order uuid) TO authenticated;
GRANT ALL ON FUNCTION public.table_reopen_info(p_order uuid) TO service_role;

-- ACL: FUNCTION table_request_resolve(p_request uuid, p_accept boolean, p_pay text, p_reason text)
REVOKE ALL ON FUNCTION public.table_request_resolve(p_request uuid, p_accept boolean, p_pay text, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.table_request_resolve(p_request uuid, p_accept boolean, p_pay text, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION public.table_request_resolve(p_request uuid, p_accept boolean, p_pay text, p_reason text) TO service_role;

-- ACL: FUNCTION table_requests_list(p_branch uuid)
REVOKE ALL ON FUNCTION public.table_requests_list(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.table_requests_list(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.table_requests_list(p_branch uuid) TO service_role;

-- ACL: FUNCTION tables_board(p_branch uuid)
REVOKE ALL ON FUNCTION public.tables_board(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.tables_board(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.tables_board(p_branch uuid) TO service_role;

-- ACL: FUNCTION transfer_table(p_order uuid, p_table uuid)
REVOKE ALL ON FUNCTION public.transfer_table(p_order uuid, p_table uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.transfer_table(p_order uuid, p_table uuid) TO authenticated;
GRANT ALL ON FUNCTION public.transfer_table(p_order uuid, p_table uuid) TO service_role;

-- ACL: TABLE dining_areas
GRANT ALL ON TABLE public.dining_areas TO authenticated;
GRANT ALL ON TABLE public.dining_areas TO service_role;

-- ACL: TABLE dining_tables
GRANT ALL ON TABLE public.dining_tables TO authenticated;
GRANT ALL ON TABLE public.dining_tables TO service_role;

-- ACL: TABLE modifier_groups
GRANT ALL ON TABLE public.modifier_groups TO authenticated;
GRANT ALL ON TABLE public.modifier_groups TO service_role;

-- ACL: TABLE modifier_options
GRANT ALL ON TABLE public.modifier_options TO authenticated;
GRANT ALL ON TABLE public.modifier_options TO service_role;

-- ACL: TABLE order_dispatches
GRANT ALL ON TABLE public.order_dispatches TO authenticated;
GRANT ALL ON TABLE public.order_dispatches TO service_role;

-- ACL: TABLE order_item_events
GRANT ALL ON TABLE public.order_item_events TO service_role;

-- ACL: TABLE order_item_modifiers
GRANT ALL ON TABLE public.order_item_modifiers TO authenticated;
GRANT ALL ON TABLE public.order_item_modifiers TO service_role;

-- ACL: TABLE product_modifier_groups
GRANT ALL ON TABLE public.product_modifier_groups TO authenticated;
GRANT ALL ON TABLE public.product_modifier_groups TO service_role;

-- ACL: TABLE recipes
GRANT ALL ON TABLE public.recipes TO authenticated;
GRANT ALL ON TABLE public.recipes TO service_role;

-- ACL: TABLE table_requests
GRANT ALL ON TABLE public.table_requests TO service_role;

-- ACL: TABLE table_reservations
GRANT ALL ON TABLE public.table_reservations TO authenticated;
GRANT ALL ON TABLE public.table_reservations TO service_role;

-- ACL: TABLE table_send_batches
GRANT ALL ON TABLE public.table_send_batches TO service_role;
