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
    CONSTRAINT work_orders_warranty_days_check CHECK ((warranty_days >= 0))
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
    CONSTRAINT work_order_files_kind_check CHECK ((kind = ANY (ARRAY['photo'::text, 'signature'::text])))
);

-- ======================================================================
-- Restricciones e índices
-- ======================================================================

-- CONSTRAINT: work_order_files work_order_files_pkey
ALTER TABLE ONLY public.work_order_files
    ADD CONSTRAINT work_order_files_pkey PRIMARY KEY (id);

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

-- INDEX: work_order_files_wo_idx
CREATE INDEX work_order_files_wo_idx ON public.work_order_files USING btree (work_order_id, created_at);

-- INDEX: work_orders_order_idx
CREATE INDEX work_orders_order_idx ON public.work_orders USING btree (org_id, branch_id, order_id);

-- FK CONSTRAINT: work_order_files work_order_files_branch_id_fkey
ALTER TABLE ONLY public.work_order_files
    ADD CONSTRAINT work_order_files_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: work_order_files work_order_files_work_order_id_fkey
ALTER TABLE ONLY public.work_order_files
    ADD CONSTRAINT work_order_files_work_order_id_fkey FOREIGN KEY (work_order_id) REFERENCES public.work_orders(id) ON DELETE CASCADE;

-- FK CONSTRAINT: work_orders work_orders_asset_id_fkey
ALTER TABLE ONLY public.work_orders
    ADD CONSTRAINT work_orders_asset_id_fkey FOREIGN KEY (asset_id) REFERENCES public.assets(id);

-- FK CONSTRAINT: work_orders work_orders_org_id_branch_id_order_id_fkey
ALTER TABLE ONLY public.work_orders
    ADD CONSTRAINT work_orders_org_id_branch_id_order_id_fkey FOREIGN KEY (org_id, branch_id, order_id) REFERENCES public.orders(org_id, branch_id, id);

-- FK CONSTRAINT: work_orders work_orders_org_id_company_id_branch_id_fkey
ALTER TABLE ONLY public.work_orders
    ADD CONSTRAINT work_orders_org_id_company_id_branch_id_fkey FOREIGN KEY (org_id, company_id, branch_id) REFERENCES public.branches(org_id, company_id, id);

-- FK CONSTRAINT: work_orders work_orders_technician_id_fkey
ALTER TABLE ONLY public.work_orders
    ADD CONSTRAINT work_orders_technician_id_fkey FOREIGN KEY (technician_id) REFERENCES public.profiles(id);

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
      or (has_branch_role(p_branch, '{reception}')
          and 'workshop' = any(company_modules((select b.company_id from branches b where b.id = p_branch))));
$$;

-- FUNCTION: create_work_order(uuid, uuid, text, uuid, timestamp with time zone)
CREATE FUNCTION public.create_work_order(p_customer uuid, p_asset uuid, p_problem text, p_technician uuid DEFAULT NULL::uuid, p_promised_at timestamp with time zone DEFAULT NULL::timestamp with time zone) RETURNS uuid
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
declare c customers%rowtype; v_order uuid; v_wo uuid; v_cur char(3);
begin
  select * into c from customers where id = p_customer;
  if not found then raise exception 'Cliente inexistente'; end if;
  select base_currency into v_cur from companies where id = c.company_id;
  insert into orders (branch_id, org_id, company_id, customer_id, vendor_id, payment_condition, currency, order_type)
  values (c.branch_id, c.org_id, c.company_id, c.id, auth.uid(), 'cash', v_cur, 'work_order')
  returning id into v_order;
  insert into work_orders (branch_id, order_id, asset_id, technician_id, problem_reported, promised_at)
  values (c.branch_id, v_order, p_asset, p_technician, p_problem, p_promised_at)
  returning id into v_wo;
  return v_wo;
end $$;

-- FUNCTION: set_work_order_status(uuid, public.work_order_status, text)
CREATE FUNCTION public.set_work_order_status(p_wo uuid, p_status public.work_order_status, p_diagnosis text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype; v_order_status order_status;
begin
  select * into w from work_orders where id = p_wo for update;
  if not found then raise exception 'Orden inexistente'; end if;
  if not can_work_shop(w.branch_id) then
    raise exception 'Sin permiso';
  end if;
  if p_status = 'delivered' then
    select status into v_order_status from orders where id = w.order_id;
    if v_order_status <> 'confirmed' then raise exception 'Primero se factura (confirma) la orden'; end if;
  end if;
  update work_orders set status = p_status, diagnosis = coalesce(p_diagnosis, diagnosis),
         delivered_at = case when p_status = 'delivered' then now() else delivered_at end,
         updated_at = now()
   where id = p_wo;
end $$;

-- FUNCTION: wo_add_line(uuid, uuid, text, numeric, numeric)
CREATE FUNCTION public.wo_add_line(p_wo uuid, p_product uuid, p_description text, p_qty numeric, p_price numeric) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype; o orders%rowtype; pr products%rowtype;
begin
  select * into w from work_orders where id = p_wo;
  if not found or not can_work_shop(w.branch_id) then raise exception 'Sin permiso'; end if;
  select * into o from orders where id = w.order_id;
  if o.status <> 'draft' then raise exception 'La orden ya fue facturada'; end if;
  if p_qty is null or p_qty <= 0 or p_qty > 10000 then raise exception 'Cantidad inválida'; end if;
  if p_product is not null then
    select * into pr from products where id = p_product and company_id = o.company_id and is_active and deleted_at is null;
    if not found then raise exception 'Producto no disponible'; end if;
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate, item_kind)
    values (o.org_id, o.id, pr.id, pr.name, p_qty, coalesce(p_price, pr.unit_price), pr.tax_rate,
            case when pr.product_type = 'service' then 'service' else 'product' end);
  else
    if coalesce(trim(p_description), '') = '' then raise exception 'Describa el trabajo'; end if;
    if p_price is null or p_price < 0 then raise exception 'Precio inválido'; end if;
    insert into order_items (org_id, order_id, description, qty, unit_price, tax_rate, item_kind, technician_id)
    values (o.org_id, o.id, left(trim(p_description), 200), p_qty, round(p_price, 2), 0, 'labor', w.technician_id);
  end if;
end $$;

-- FUNCTION: wo_create(uuid, uuid, text, text, public.asset_kind, text, text, text, text, uuid, timestamp with time zone)
CREATE FUNCTION public.wo_create(p_branch uuid, p_customer uuid, p_customer_name text, p_customer_phone text, p_kind public.asset_kind, p_brand text, p_model text, p_identifier text, p_problem text, p_technician uuid DEFAULT NULL::uuid, p_promised_at timestamp with time zone DEFAULT NULL::timestamp with time zone) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_cust uuid; v_asset uuid; v_order uuid; v_wo uuid; v_cur char(3);
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_work_shop(b.id) then raise exception 'Sin permiso'; end if;
  if not org_writable(b.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if coalesce(trim(p_problem), '') = '' then raise exception 'Describa el problema'; end if;
  if p_technician is not null then perform assert_staff(p_technician, b.id, 'technician'); end if;

  if p_customer is not null then
    select id into v_cust from customers where id = p_customer and branch_id = b.id and not is_walk_in and deleted_at is null;
    if v_cust is null then raise exception 'Cliente inexistente'; end if;
  else
    if coalesce(trim(p_customer_name), '') = '' then raise exception 'Indique el cliente'; end if;
    insert into customers (branch_id, name, phone, created_by)
    values (b.id, trim(p_customer_name), nullif(trim(coalesce(p_customer_phone, '')), ''), auth.uid())
    returning id into v_cust;
  end if;

  if coalesce(trim(p_brand), '') <> '' or coalesce(trim(p_model), '') <> '' or coalesce(trim(p_identifier), '') <> '' then
    insert into assets (org_id, company_id, branch_id, customer_id, kind, brand, model, identifier)
    values (b.org_id, b.company_id, b.id, v_cust, coalesce(p_kind, 'other'),
            nullif(trim(coalesce(p_brand, '')), ''), nullif(trim(coalesce(p_model, '')), ''),
            nullif(upper(trim(coalesce(p_identifier, ''))), ''))
    returning id into v_asset;
  end if;

  select base_currency into v_cur from companies where id = b.company_id;
  perform ensure_default_warehouse(b.id);
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type)
  values (b.id, v_cust, auth.uid(), 'cash', v_cur, 'work_order') returning id into v_order;
  insert into work_orders (branch_id, order_id, asset_id, technician_id, problem_reported, promised_at)
  values (b.id, v_order, v_asset, p_technician, trim(p_problem), p_promised_at) returning id into v_wo;
  return v_wo;
end $$;

-- FUNCTION: wo_detail(uuid)
CREATE FUNCTION public.wo_detail(p_wo uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype; o orders%rowtype;
begin
  select * into w from work_orders where id = p_wo;
  if not found or not can_work_shop(w.branch_id) then raise exception 'Sin permiso'; end if;
  select * into o from orders where id = w.order_id;
  return jsonb_build_object(
    'id', w.id, 'branch_id', w.branch_id, 'status', w.status, 'problem', w.problem_reported, 'diagnosis', w.diagnosis,
    'received_at', w.received_at, 'promised_at', w.promised_at, 'delivered_at', w.delivered_at,
    'technician_id', w.technician_id, 'currency', o.currency, 'invoiced', o.status = 'confirmed',
    'total', case when o.status = 'confirmed' then o.total_amount
                  else coalesce((select sum(line_total) from order_items where order_id = o.id), 0) end,
    'paid', o.status = 'confirmed' and o.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0) <= 0,
    'customer', (select jsonb_build_object('name', c.name, 'phone', c.phone) from customers c where c.id = o.customer_id),
    'asset', (select jsonb_build_object('kind', a.kind, 'brand', a.brand, 'model', a.model, 'identifier', a.identifier) from assets a where a.id = w.asset_id),
    'lines', (select coalesce(jsonb_agg(jsonb_build_object(
                'id', i.id, 'kind', i.item_kind, 'description', i.description, 'qty', i.qty,
                'price', i.unit_price, 'total', i.line_total) order by i.created_at), '[]'::jsonb)
                from order_items i where i.order_id = o.id));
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
  if not can_work_shop(w.branch_id) then raise exception 'PERM_DENIED'; end if;
  if p_kind not in ('photo', 'signature') then raise exception 'Tipo inválido'; end if;
  if split_part(p_path, '/', 1) <> w.org_id::text or split_part(p_path, '/', 2) <> w.branch_id::text then raise exception 'Ruta inválida'; end if;
  select count(*) into n from work_order_files where work_order_id = w.id and kind = 'photo';
  if p_kind = 'photo' and n >= 8 then raise exception 'WO_PHOTO_LIMIT'; end if;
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

-- FUNCTION: wo_invoice(uuid)
CREATE FUNCTION public.wo_invoice(p_wo uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype;
begin
  select * into w from work_orders where id = p_wo;
  if not found or not can_work_shop(w.branch_id) then raise exception 'Sin permiso'; end if;
  if not has_perm('workshop.invoice', w.branch_id) then raise exception 'PERM_DENIED'; end if;
  update orders set status = 'confirmed' where id = w.order_id and status = 'draft';
  if not found then raise exception 'La orden ya fue facturada'; end if;
  if w.status not in ('done','delivered') then
    update work_orders set status = 'done', updated_at = now() where id = w.id;
  end if;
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
  select * into w from work_orders where order_id = i.order_id;
  if not found or not can_work_shop(w.branch_id) then raise exception 'Sin permiso'; end if;
  if not has_perm('workshop.remove_line', w.branch_id) then raise exception 'PERM_DENIED'; end if;
  delete from order_items where id = i.id;
end $$;

-- FUNCTION: wo_update(uuid, public.work_order_status, text, uuid)
CREATE FUNCTION public.wo_update(p_wo uuid, p_status public.work_order_status, p_diagnosis text, p_technician uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype;
begin
  select * into w from work_orders where id = p_wo;
  if not found or not can_work_shop(w.branch_id) then raise exception 'Sin permiso'; end if;
  if p_technician is not null then perform assert_staff(p_technician, w.branch_id, 'technician'); end if;
  update work_orders set technician_id = p_technician, updated_at = now() where id = w.id;
  perform set_work_order_status(w.id, coalesce(p_status, w.status), nullif(trim(coalesce(p_diagnosis, '')), ''));
end $$;

-- FUNCTION: workshop_board(uuid)
CREATE FUNCTION public.workshop_board(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not can_work_shop(p_branch) then raise exception 'Sin permiso'; end if;
  return jsonb_build_object(
    'technicians', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.full_name) order by p.full_name), '[]'::jsonb)
                      from memberships m join profiles p on p.id = m.user_id
                     where m.branch_id = p_branch and m.role = 'technician' and m.is_active and m.deleted_at is null),
    'orders', (select coalesce(jsonb_agg(jsonb_build_object(
                 'id', w.id, 'status', w.status, 'problem', w.problem_reported, 'received_at', w.received_at,
                 'promised_at', w.promised_at, 'customer', c.name, 'phone', c.phone,
                 'asset', trim(concat_ws(' ', a.brand, a.model, a.identifier)), 'kind', a.kind,
                 'technician', (select full_name from profiles where id = w.technician_id),
                 'total', coalesce((select sum(line_total) from order_items where order_id = o.id), 0),
                 'invoiced', o.status = 'confirmed',
                 'paid', o.status = 'confirmed' and o.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0) <= 0)
               order by w.received_at desc), '[]'::jsonb)
                 from work_orders w
                 join orders o on o.id = w.order_id
                 join customers c on c.id = o.customer_id
                 left join assets a on a.id = w.asset_id
                where w.branch_id = p_branch
                  and (w.status not in ('delivered','cancelled') or w.updated_at > now() - interval '7 days'))
  );
end $$;

-- ======================================================================
-- Triggers
-- ======================================================================

-- TRIGGER: work_orders work_orders_audit
CREATE TRIGGER work_orders_audit AFTER INSERT OR DELETE OR UPDATE ON public.work_orders FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: work_orders work_orders_scope
CREATE TRIGGER work_orders_scope BEFORE INSERT OR UPDATE OF branch_id ON public.work_orders FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: work_orders work_orders_updated_at
CREATE TRIGGER work_orders_updated_at BEFORE UPDATE ON public.work_orders FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- TRIGGER: work_order_files zz_cuenta_solo_lectura
CREATE TRIGGER zz_cuenta_solo_lectura BEFORE INSERT OR DELETE OR UPDATE ON public.work_order_files FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: work_orders zz_cuenta_solo_lectura
CREATE TRIGGER zz_cuenta_solo_lectura BEFORE INSERT OR DELETE OR UPDATE ON public.work_orders FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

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

-- ROW SECURITY: work_order_files
ALTER TABLE public.work_order_files ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: work_orders
ALTER TABLE public.work_orders ENABLE ROW LEVEL SECURITY;

-- ======================================================================
-- Permisos (GRANT/REVOKE)
-- ======================================================================

-- ACL: TABLE work_orders
GRANT ALL ON TABLE public.work_orders TO authenticated;
GRANT ALL ON TABLE public.work_orders TO service_role;

-- ACL: FUNCTION _wo_resolve(p_wo uuid)
REVOKE ALL ON FUNCTION public._wo_resolve(p_wo uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._wo_resolve(p_wo uuid) TO service_role;

-- ACL: FUNCTION can_work_shop(p_branch uuid)
REVOKE ALL ON FUNCTION public.can_work_shop(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_work_shop(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.can_work_shop(p_branch uuid) TO service_role;

-- ACL: FUNCTION create_work_order(p_customer uuid, p_asset uuid, p_problem text, p_technician uuid, p_promised_at timestamp with time zone)
REVOKE ALL ON FUNCTION public.create_work_order(p_customer uuid, p_asset uuid, p_problem text, p_technician uuid, p_promised_at timestamp with time zone) FROM PUBLIC;
GRANT ALL ON FUNCTION public.create_work_order(p_customer uuid, p_asset uuid, p_problem text, p_technician uuid, p_promised_at timestamp with time zone) TO authenticated;
GRANT ALL ON FUNCTION public.create_work_order(p_customer uuid, p_asset uuid, p_problem text, p_technician uuid, p_promised_at timestamp with time zone) TO service_role;

-- ACL: FUNCTION set_work_order_status(p_wo uuid, p_status public.work_order_status, p_diagnosis text)
REVOKE ALL ON FUNCTION public.set_work_order_status(p_wo uuid, p_status public.work_order_status, p_diagnosis text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_work_order_status(p_wo uuid, p_status public.work_order_status, p_diagnosis text) TO service_role;

-- ACL: FUNCTION wo_add_line(p_wo uuid, p_product uuid, p_description text, p_qty numeric, p_price numeric)
REVOKE ALL ON FUNCTION public.wo_add_line(p_wo uuid, p_product uuid, p_description text, p_qty numeric, p_price numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_add_line(p_wo uuid, p_product uuid, p_description text, p_qty numeric, p_price numeric) TO authenticated;
GRANT ALL ON FUNCTION public.wo_add_line(p_wo uuid, p_product uuid, p_description text, p_qty numeric, p_price numeric) TO service_role;

-- ACL: FUNCTION wo_create(p_branch uuid, p_customer uuid, p_customer_name text, p_customer_phone text, p_kind public.asset_kind, p_brand text, p_model text, p_identifier text, p_problem text, p_technician uuid, p_promised_at timestamp with time zone)
REVOKE ALL ON FUNCTION public.wo_create(p_branch uuid, p_customer uuid, p_customer_name text, p_customer_phone text, p_kind public.asset_kind, p_brand text, p_model text, p_identifier text, p_problem text, p_technician uuid, p_promised_at timestamp with time zone) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_create(p_branch uuid, p_customer uuid, p_customer_name text, p_customer_phone text, p_kind public.asset_kind, p_brand text, p_model text, p_identifier text, p_problem text, p_technician uuid, p_promised_at timestamp with time zone) TO authenticated;
GRANT ALL ON FUNCTION public.wo_create(p_branch uuid, p_customer uuid, p_customer_name text, p_customer_phone text, p_kind public.asset_kind, p_brand text, p_model text, p_identifier text, p_problem text, p_technician uuid, p_promised_at timestamp with time zone) TO service_role;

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

-- ACL: FUNCTION wo_invoice(p_wo uuid)
REVOKE ALL ON FUNCTION public.wo_invoice(p_wo uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_invoice(p_wo uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_invoice(p_wo uuid) TO service_role;

-- ACL: FUNCTION wo_remove_line(p_item uuid)
REVOKE ALL ON FUNCTION public.wo_remove_line(p_item uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_remove_line(p_item uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_remove_line(p_item uuid) TO service_role;

-- ACL: FUNCTION wo_update(p_wo uuid, p_status public.work_order_status, p_diagnosis text, p_technician uuid)
REVOKE ALL ON FUNCTION public.wo_update(p_wo uuid, p_status public.work_order_status, p_diagnosis text, p_technician uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.wo_update(p_wo uuid, p_status public.work_order_status, p_diagnosis text, p_technician uuid) TO authenticated;
GRANT ALL ON FUNCTION public.wo_update(p_wo uuid, p_status public.work_order_status, p_diagnosis text, p_technician uuid) TO service_role;

-- ACL: FUNCTION workshop_board(p_branch uuid)
REVOKE ALL ON FUNCTION public.workshop_board(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.workshop_board(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.workshop_board(p_branch uuid) TO service_role;

-- ACL: TABLE work_order_files
GRANT ALL ON TABLE public.work_order_files TO authenticated;
GRANT ALL ON TABLE public.work_order_files TO service_role;
