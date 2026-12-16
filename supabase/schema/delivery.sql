-- Delivery y mensajería
-- Generado desde la base de datos real por scripts/schema/dividir.py. No editar a mano:
-- los cambios se hacen con una migración nueva en supabase/migrations/.

-- ======================================================================
-- Tipos
-- ======================================================================

-- TYPE: delivery_status
CREATE TYPE public.delivery_status AS ENUM (
    'pending',
    'dispatched',
    'delivered',
    'failed'
);

-- ======================================================================
-- Tablas
-- ======================================================================

-- TABLE: courier_tasks
CREATE TABLE public.courier_tasks (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    kind text NOT NULL,
    title text NOT NULL,
    details text,
    pickup_address text,
    pickup_lat numeric(9,6),
    pickup_lng numeric(9,6),
    drop_address text,
    drop_lat numeric(9,6),
    drop_lng numeric(9,6),
    budget numeric(12,2) DEFAULT 0 NOT NULL,
    status text DEFAULT 'open'::text NOT NULL,
    driver_id uuid,
    created_by uuid,
    taken_at timestamp with time zone,
    done_at timestamp with time zone,
    spent numeric(12,2),
    returned numeric(12,2),
    receipt_path text,
    result_note text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT courier_tasks_budget_check CHECK ((budget >= (0)::numeric)),
    CONSTRAINT courier_tasks_kind_check CHECK ((kind = ANY (ARRAY['purchase'::text, 'document'::text, 'errand'::text]))),
    CONSTRAINT courier_tasks_status_check CHECK ((status = ANY (ARRAY['open'::text, 'taken'::text, 'done'::text, 'cancelled'::text])))
);

-- TABLE: delivery_assignments
CREATE TABLE public.delivery_assignments (
    order_id uuid NOT NULL,
    org_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    driver_id uuid NOT NULL,
    taken_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: delivery_cash
CREATE TABLE public.delivery_cash (
    order_id uuid NOT NULL,
    org_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    driver_id uuid NOT NULL,
    amount numeric(12,2) NOT NULL,
    status text DEFAULT 'with_driver'::text NOT NULL,
    collected_at timestamp with time zone DEFAULT now() NOT NULL,
    received_by uuid,
    received_at timestamp with time zone,
    counted numeric(12,2),
    difference numeric(12,2),
    CONSTRAINT delivery_cash_amount_check CHECK ((amount >= (0)::numeric)),
    CONSTRAINT delivery_cash_status_check CHECK ((status = ANY (ARRAY['with_driver'::text, 'received'::text])))
);

-- TABLE: delivery_requests
CREATE TABLE public.delivery_requests (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    zone_id uuid,
    zone_name text,
    items jsonb NOT NULL,
    customer_name text NOT NULL,
    phone text NOT NULL,
    address text NOT NULL,
    reference text,
    lat numeric(9,6),
    lng numeric(9,6),
    notes text,
    pay_pref text DEFAULT 'cash'::text NOT NULL,
    subtotal numeric(12,2) DEFAULT 0 NOT NULL,
    fee numeric(12,2) DEFAULT 0 NOT NULL,
    eta_min integer,
    status text DEFAULT 'pending'::text NOT NULL,
    reject_reason text,
    order_id uuid,
    resolved_by uuid,
    resolved_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    kind text DEFAULT 'delivery'::text NOT NULL,
    assigned_to uuid,
    assigned_at timestamp with time zone,
    fulfilled_at timestamp with time zone,
    contact_pref text DEFAULT 'chat'::text NOT NULL,
    CONSTRAINT delivery_requests_contact_pref_check CHECK ((contact_pref = ANY (ARRAY['chat'::text, 'whatsapp'::text]))),
    CONSTRAINT delivery_requests_kind_check CHECK ((kind = ANY (ARRAY['delivery'::text, 'pickup'::text]))),
    CONSTRAINT delivery_requests_pay_pref_check CHECK ((pay_pref = ANY (ARRAY['qr'::text, 'cash'::text]))),
    CONSTRAINT delivery_requests_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'accepted'::text, 'rejected'::text])))
);

-- TABLE: delivery_zones
CREATE TABLE public.delivery_zones (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    name text NOT NULL,
    fee numeric(12,2) DEFAULT 0 NOT NULL,
    free_over numeric(12,2),
    eta_min integer DEFAULT 40 NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    hour_fee numeric(12,2),
    hour_from time without time zone,
    hour_to time without time zone,
    CONSTRAINT delivery_zones_eta_min_check CHECK (((eta_min >= 5) AND (eta_min <= 240))),
    CONSTRAINT delivery_zones_fee_check CHECK ((fee >= (0)::numeric)),
    CONSTRAINT delivery_zones_free_over_check CHECK (((free_over IS NULL) OR (free_over > (0)::numeric))),
    CONSTRAINT delivery_zones_hour_check CHECK ((((hour_fee IS NULL) AND (hour_from IS NULL) AND (hour_to IS NULL)) OR ((hour_fee >= (0)::numeric) AND (hour_from IS NOT NULL) AND (hour_to IS NOT NULL) AND (hour_from <> hour_to))))
);

-- ======================================================================
-- Restricciones e índices
-- ======================================================================

-- CONSTRAINT: courier_tasks courier_tasks_pkey
ALTER TABLE ONLY public.courier_tasks
    ADD CONSTRAINT courier_tasks_pkey PRIMARY KEY (id);

-- CONSTRAINT: delivery_assignments delivery_assignments_pkey
ALTER TABLE ONLY public.delivery_assignments
    ADD CONSTRAINT delivery_assignments_pkey PRIMARY KEY (order_id);

-- CONSTRAINT: delivery_cash delivery_cash_pkey
ALTER TABLE ONLY public.delivery_cash
    ADD CONSTRAINT delivery_cash_pkey PRIMARY KEY (order_id);

-- CONSTRAINT: delivery_requests delivery_requests_pkey
ALTER TABLE ONLY public.delivery_requests
    ADD CONSTRAINT delivery_requests_pkey PRIMARY KEY (id);

-- CONSTRAINT: delivery_zones delivery_zones_pkey
ALTER TABLE ONLY public.delivery_zones
    ADD CONSTRAINT delivery_zones_pkey PRIMARY KEY (id);

-- INDEX: courier_tasks_branch_idx
CREATE INDEX courier_tasks_branch_idx ON public.courier_tasks USING btree (branch_id, status, created_at DESC);

-- INDEX: delivery_assign_branch_idx
CREATE INDEX delivery_assign_branch_idx ON public.delivery_assignments USING btree (branch_id);

-- INDEX: delivery_cash_branch_idx
CREATE INDEX delivery_cash_branch_idx ON public.delivery_cash USING btree (branch_id);

-- INDEX: delivery_requests_assigned_idx
CREATE INDEX delivery_requests_assigned_idx ON public.delivery_requests USING btree (assigned_to) WHERE (assigned_to IS NOT NULL);

-- INDEX: delivery_requests_branch_idx
CREATE INDEX delivery_requests_branch_idx ON public.delivery_requests USING btree (branch_id, status, created_at DESC);

-- INDEX: delivery_requests_order_idx
CREATE INDEX delivery_requests_order_idx ON public.delivery_requests USING btree (order_id);

-- INDEX: delivery_requests_phone_idx
CREATE INDEX delivery_requests_phone_idx ON public.delivery_requests USING btree (phone, created_at DESC);

-- INDEX: delivery_zones_branch_idx
CREATE INDEX delivery_zones_branch_idx ON public.delivery_zones USING btree (branch_id);

-- INDEX: fk_courier_tasks_org_id
CREATE INDEX fk_courier_tasks_org_id ON public.courier_tasks USING btree (org_id);

-- INDEX: fk_delivery_assignments_org_id
CREATE INDEX fk_delivery_assignments_org_id ON public.delivery_assignments USING btree (org_id);

-- INDEX: fk_delivery_cash_org_id
CREATE INDEX fk_delivery_cash_org_id ON public.delivery_cash USING btree (org_id);

-- INDEX: fk_delivery_requests_org_id
CREATE INDEX fk_delivery_requests_org_id ON public.delivery_requests USING btree (org_id);

-- INDEX: fk_delivery_requests_zone_id
CREATE INDEX fk_delivery_requests_zone_id ON public.delivery_requests USING btree (zone_id);

-- INDEX: fk_delivery_zones_org_id
CREATE INDEX fk_delivery_zones_org_id ON public.delivery_zones USING btree (org_id);

-- FK CONSTRAINT: courier_tasks courier_tasks_branch_id_fkey
ALTER TABLE ONLY public.courier_tasks
    ADD CONSTRAINT courier_tasks_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: courier_tasks courier_tasks_org_id_fkey
ALTER TABLE ONLY public.courier_tasks
    ADD CONSTRAINT courier_tasks_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: delivery_assignments delivery_assignments_branch_id_fkey
ALTER TABLE ONLY public.delivery_assignments
    ADD CONSTRAINT delivery_assignments_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: delivery_assignments delivery_assignments_order_id_fkey
ALTER TABLE ONLY public.delivery_assignments
    ADD CONSTRAINT delivery_assignments_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id);

-- FK CONSTRAINT: delivery_assignments delivery_assignments_org_id_fkey
ALTER TABLE ONLY public.delivery_assignments
    ADD CONSTRAINT delivery_assignments_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: delivery_cash delivery_cash_branch_id_fkey
ALTER TABLE ONLY public.delivery_cash
    ADD CONSTRAINT delivery_cash_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: delivery_cash delivery_cash_order_id_fkey
ALTER TABLE ONLY public.delivery_cash
    ADD CONSTRAINT delivery_cash_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id);

-- FK CONSTRAINT: delivery_cash delivery_cash_org_id_fkey
ALTER TABLE ONLY public.delivery_cash
    ADD CONSTRAINT delivery_cash_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: delivery_requests delivery_requests_assigned_to_fkey
ALTER TABLE ONLY public.delivery_requests
    ADD CONSTRAINT delivery_requests_assigned_to_fkey FOREIGN KEY (assigned_to) REFERENCES auth.users(id);

-- FK CONSTRAINT: delivery_requests delivery_requests_branch_id_fkey
ALTER TABLE ONLY public.delivery_requests
    ADD CONSTRAINT delivery_requests_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: delivery_requests delivery_requests_order_id_fkey
ALTER TABLE ONLY public.delivery_requests
    ADD CONSTRAINT delivery_requests_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id);

-- FK CONSTRAINT: delivery_requests delivery_requests_org_id_fkey
ALTER TABLE ONLY public.delivery_requests
    ADD CONSTRAINT delivery_requests_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: delivery_requests delivery_requests_zone_id_fkey
ALTER TABLE ONLY public.delivery_requests
    ADD CONSTRAINT delivery_requests_zone_id_fkey FOREIGN KEY (zone_id) REFERENCES public.delivery_zones(id);

-- FK CONSTRAINT: delivery_zones delivery_zones_branch_id_fkey
ALTER TABLE ONLY public.delivery_zones
    ADD CONSTRAINT delivery_zones_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: delivery_zones delivery_zones_org_id_fkey
ALTER TABLE ONLY public.delivery_zones
    ADD CONSTRAINT delivery_zones_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- ======================================================================
-- Funciones
-- ======================================================================

-- FUNCTION: can_delivery(uuid, text)
CREATE FUNCTION public.can_delivery(p_branch uuid, p_key text) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$ select (is_branch_manager(p_branch) or has_branch_role(p_branch, '{cashier,reception}')) and has_perm(p_key, p_branch); $$;

-- FUNCTION: courier_task_save(uuid, jsonb)
CREATE FUNCTION public.courier_task_save(p_branch uuid, p_task jsonb) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_id uuid; v_kind text := coalesce(p_task->>'kind', 'errand');
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_serve_tables(p_branch) then raise exception 'PERM_DENIED'; end if;
  if v_kind not in ('purchase','document','errand') or coalesce(trim(p_task->>'title'), '') = '' then raise exception 'TASK_INVALID'; end if;
  insert into courier_tasks (org_id, branch_id, kind, title, details, pickup_address, pickup_lat, pickup_lng, drop_address, drop_lat, drop_lng, budget, created_by)
  values (b.org_id, b.id, v_kind, left(trim(p_task->>'title'), 120), nullif(left(trim(coalesce(p_task->>'details', '')), 500), ''),
          nullif(left(trim(coalesce(p_task->>'pickup_address', '')), 200), ''), nullif(p_task->>'pickup_lat', '')::numeric, nullif(p_task->>'pickup_lng', '')::numeric,
          nullif(left(trim(coalesce(p_task->>'drop_address', '')), 200), ''), nullif(p_task->>'drop_lat', '')::numeric, nullif(p_task->>'drop_lng', '')::numeric,
          greatest(coalesce(nullif(p_task->>'budget', '')::numeric, 0), 0), auth.uid())
  returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: courier_task_set(uuid, text, jsonb)
CREATE FUNCTION public.courier_task_set(p_task uuid, p_action text, p_data jsonb DEFAULT NULL::jsonb) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare t courier_tasks%rowtype; v_mgr boolean;
begin
  select * into t from courier_tasks where id = p_task for update;
  if not found then raise exception 'TASK_INVALID'; end if;
  v_mgr := can_serve_tables(t.branch_id);
  if not v_mgr and not has_branch_role(t.branch_id, '{delivery}') then raise exception 'PERM_DENIED'; end if;
  if p_action = 'take' then
    if t.status <> 'open' then raise exception 'TASK_TAKEN'; end if;
    update courier_tasks set status = 'taken', driver_id = auth.uid(), taken_at = now() where id = t.id;
  elsif p_action = 'done' then
    if t.status <> 'taken' or (t.driver_id <> auth.uid() and not is_branch_manager(t.branch_id)) then raise exception 'TASK_INVALID'; end if;
    if p_data is not null and nullif(p_data->>'receipt_path', '') is not null
       and (split_part(p_data->>'receipt_path', '/', 1) <> t.org_id::text or split_part(p_data->>'receipt_path', '/', 2) <> t.branch_id::text) then
      raise exception 'Ruta inválida';
    end if;
    update courier_tasks set status = 'done', done_at = now(),
           spent = nullif(p_data->>'spent', '')::numeric, returned = nullif(p_data->>'returned', '')::numeric,
           receipt_path = nullif(p_data->>'receipt_path', ''), result_note = nullif(left(trim(coalesce(p_data->>'note', '')), 300), '')
     where id = t.id;
  elsif p_action = 'cancel' then
    if not v_mgr or t.status in ('done', 'cancelled') then raise exception 'PERM_DENIED'; end if;
    update courier_tasks set status = 'cancelled', done_at = now() where id = t.id;
  else
    raise exception 'TASK_INVALID';
  end if;
end $$;

-- FUNCTION: courier_tasks_list(uuid, boolean)
CREATE FUNCTION public.courier_tasks_list(p_branch uuid, p_done boolean DEFAULT false) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_mgr boolean;
begin
  v_mgr := can_serve_tables(p_branch);
  if not v_mgr and not has_branch_role(p_branch, '{delivery}') then raise exception 'PERM_DENIED'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
      'id', t.id, 'kind', t.kind, 'title', t.title, 'details', t.details, 'status', t.status, 'budget', t.budget,
      'pickup_address', t.pickup_address, 'pickup_lat', t.pickup_lat, 'pickup_lng', t.pickup_lng,
      'drop_address', t.drop_address, 'drop_lat', t.drop_lat, 'drop_lng', t.drop_lng,
      'driver', (select full_name from profiles where id = t.driver_id), 'mine', t.driver_id = auth.uid(),
      'created_by', (select full_name from profiles where id = t.created_by),
      'at', t.created_at, 'spent', t.spent, 'returned', t.returned, 'receipt', t.receipt_path, 'note', t.result_note) order by t.created_at desc)
    from courier_tasks t
   where t.branch_id = p_branch
     and ((not p_done and t.status in ('open', 'taken') and (v_mgr or t.status = 'open' or t.driver_id = auth.uid()))
          or (p_done and t.status in ('done', 'cancelled') and (v_mgr or t.driver_id = auth.uid())))), '[]'::jsonb);
end $$;

-- FUNCTION: delivery_admin(uuid, boolean, jsonb, text, numeric)
CREATE FUNCTION public.delivery_admin(p_branch uuid, p_enabled boolean DEFAULT NULL::boolean, p_zone jsonb DEFAULT NULL::jsonb, p_cash_mode text DEFAULT NULL::text, p_cash_limit numeric DEFAULT NULL::numeric) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; v_id uuid; v_hfee numeric; v_hfrom time; v_hto time;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not is_branch_manager(p_branch) then raise exception 'PERM_DENIED'; end if;
  if p_enabled is not null then update branches set delivery_enabled = p_enabled where id = p_branch; end if;
  if p_cash_mode is not null then
    if p_cash_mode not in ('none','fee','full') then raise exception 'MODE_INVALID'; end if;
    update branches set delivery_cash_mode = p_cash_mode where id = p_branch;
  end if;
  -- límite de efectivo que puede llevar un repartidor (0 = sin límite)
  if p_cash_limit is not null then
    update branches set delivery_cash_limit = nullif(greatest(p_cash_limit, 0), 0) where id = p_branch;
  end if;
  if p_zone is not null then
    if coalesce(trim(p_zone->>'name'), '') = '' then raise exception 'Indique el nombre de la zona'; end if;
    -- Precio por horario (opcional): el envío, desde y hasta qué hora rige
    v_hfee := nullif(p_zone->>'hour_fee', '')::numeric;
    v_hfrom := nullif(p_zone->>'hour_from', '')::time;
    v_hto := nullif(p_zone->>'hour_to', '')::time;
    if v_hfee is null then v_hfrom := null; v_hto := null;
    elsif v_hfee < 0 or v_hfrom is null or v_hto is null or v_hfrom = v_hto then raise exception 'ZONE_HOURS_INVALID';
    end if;
    v_id := nullif(p_zone->>'id', '')::uuid;
    if v_id is null then
      insert into delivery_zones (org_id, branch_id, name, fee, free_over, eta_min, is_active, hour_fee, hour_from, hour_to)
      values (b.org_id, b.id, left(trim(p_zone->>'name'), 60), greatest(coalesce((p_zone->>'fee')::numeric, 0), 0),
              nullif((p_zone->>'free_over')::numeric, 0), least(greatest(coalesce((p_zone->>'eta_min')::int, 40), 5), 240),
              coalesce((p_zone->>'active')::boolean, true), v_hfee, v_hfrom, v_hto);
    else
      update delivery_zones set name = left(trim(p_zone->>'name'), 60), fee = greatest(coalesce((p_zone->>'fee')::numeric, 0), 0),
             free_over = nullif((p_zone->>'free_over')::numeric, 0), eta_min = least(greatest(coalesce((p_zone->>'eta_min')::int, 40), 5), 240),
             is_active = coalesce((p_zone->>'active')::boolean, true), hour_fee = v_hfee, hour_from = v_hfrom, hour_to = v_hto
       where id = v_id and branch_id = b.id;
    end if;
  end if;
  return jsonb_build_object(
    'enabled', (select delivery_enabled from branches where id = p_branch),
    'cash_mode', (select delivery_cash_mode from branches where id = p_branch),
    'cash_limit', (select delivery_cash_limit from branches where id = p_branch),
    'zones', coalesce((select jsonb_agg(jsonb_build_object('id', z.id, 'name', z.name, 'fee', z.fee, 'free_over', z.free_over,
                       'eta_min', z.eta_min, 'active', z.is_active, 'hour_fee', z.hour_fee,
                       'hour_from', to_char(z.hour_from, 'HH24:MI'), 'hour_to', to_char(z.hour_to, 'HH24:MI')) order by z.name)
                       from delivery_zones z where z.branch_id = p_branch), '[]'::jsonb));
end $$;

-- FUNCTION: delivery_assign(uuid, uuid)
CREATE FUNCTION public.delivery_assign(p_order uuid, p_driver uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o orders%rowtype;
begin
  select * into o from orders where id = p_order for update;
  if not found or o.order_type <> 'delivery' or o.status <> 'confirmed' then raise exception 'DELIVERY_INVALID'; end if;
  if not can_delivery(o.branch_id, 'delivery.assign') then raise exception 'PERM_DENIED'; end if;
  if o.delivery_status not in ('pending', 'dispatched') then raise exception 'DELIVERY_INVALID'; end if;
  if not exists (
    select 1 from memberships m left join custom_roles cr on cr.id = m.custom_role_id and cr.deleted_at is null
     where m.user_id = p_driver and m.branch_id = o.branch_id and m.is_active and m.deleted_at is null
       and (m.role = 'delivery' or (cr.id is not null and (cr.base_role = 'delivery' or 'delivery'::app_role = any(cr.also_roles))))
  ) then raise exception 'DRIVER_INVALID'; end if;
  insert into delivery_assignments (order_id, org_id, branch_id, driver_id) values (o.id, o.org_id, o.branch_id, p_driver)
    on conflict (order_id) do update set driver_id = excluded.driver_id, taken_at = now();
  update orders set delivery_status = 'dispatched' where id = o.id;
end $$;

-- FUNCTION: delivery_branches()
CREATE FUNCTION public.delivery_branches() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'company', c.legal_name, 'currency', c.base_currency,
           'enabled', b.delivery_enabled, 'org_id', b.org_id, 'cash_mode', b.delivery_cash_mode) order by c.legal_name, b.code), '[]'::jsonb)
    from branches b join companies c on c.id = b.company_id
   where b.deleted_at is null and b.is_active and c.deleted_at is null
     and (can_serve_tables(b.id) or has_branch_role(b.id, '{delivery}'));
$$;

-- FUNCTION: delivery_cash_list(uuid)
CREATE FUNCTION public.delivery_cash_list(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not can_delivery(p_branch, 'delivery.cash') then raise exception 'PERM_DENIED'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
      'order_id', dc.order_id, 'amount', dc.amount, 'at', dc.collected_at, 'driver', (select full_name from profiles where id = dc.driver_id),
      'address', o.delivery_address, 'currency', o.currency) order by dc.collected_at)
    from delivery_cash dc join orders o on o.id = dc.order_id
   where dc.branch_id = p_branch and dc.status = 'with_driver'), '[]'::jsonb);
end $$;

-- FUNCTION: delivery_cash_receive(uuid, numeric)
CREATE FUNCTION public.delivery_cash_receive(p_order uuid, p_counted numeric) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare dc delivery_cash%rowtype; o orders%rowtype; s register_shifts%rowtype;
begin
  select * into dc from delivery_cash where order_id = p_order for update;
  if not found or dc.status <> 'with_driver' then raise exception 'CASH_NOT_PENDING'; end if;
  if not can_delivery(dc.branch_id, 'delivery.cash') then raise exception 'PERM_DENIED'; end if;
  if p_counted is null or p_counted < 0 then raise exception 'CASH_INVALID'; end if;
  select * into o from orders where id = p_order;
  s := my_open_shift();
  if s.id is null or s.branch_id <> dc.branch_id then raise exception 'SHIFT_REQUIRED'; end if;
  if p_counted > 0 then
    perform register_payment(o.customer_id, 'pos_counter', 'cash', round(p_counted, 2), s.id, null, null, null, now(), o.id);
  end if;
  update delivery_cash set status = 'received', received_by = auth.uid(), received_at = now(),
         counted = round(p_counted, 2), difference = round(p_counted, 2) - amount where order_id = p_order;
end $$;

-- FUNCTION: delivery_driver_report(uuid, integer)
CREATE FUNCTION public.delivery_driver_report(p_branch uuid, p_days integer DEFAULT 7) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_from timestamptz := now() - make_interval(days => least(greatest(coalesce(p_days, 7), 1), 90));
begin
  if not can_serve_tables(p_branch) then raise exception 'PERM_DENIED'; end if;
  return coalesce((select jsonb_agg(r order by (r->>'delivered')::int desc) from (
    select jsonb_build_object(
      'driver_id', da.driver_id,
      'name', (select full_name from profiles where id = da.driver_id),
      'delivered', count(*) filter (where o.delivery_status = 'delivered' and o.updated_at >= v_from),
      'failed', count(*) filter (where o.delivery_status = 'failed' and o.updated_at >= v_from),
      'active', count(*) filter (where o.delivery_status = 'dispatched'),
      'cash_collected', coalesce((select sum(dc.amount) from delivery_cash dc where dc.driver_id = da.driver_id and dc.branch_id = p_branch and dc.collected_at >= v_from), 0),
      'cash_pending', coalesce((select sum(dc.amount) from delivery_cash dc where dc.driver_id = da.driver_id and dc.branch_id = p_branch and dc.status = 'with_driver'), 0)) r
    from delivery_assignments da join orders o on o.id = da.order_id
   where da.branch_id = p_branch
   group by da.driver_id) t), '[]'::jsonb);
end $$;

-- FUNCTION: delivery_drivers(uuid)
CREATE FUNCTION public.delivery_drivers(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not can_delivery(p_branch, 'delivery.assign') then raise exception 'PERM_DENIED'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', pf.id, 'name', pf.full_name) order by pf.full_name)
    from memberships m join profiles pf on pf.id = m.user_id
    left join custom_roles cr on cr.id = m.custom_role_id and cr.deleted_at is null
   where m.branch_id = p_branch and m.is_active and m.deleted_at is null and pf.is_active
     and (m.role = 'delivery' or (cr.id is not null and (cr.base_role = 'delivery' or 'delivery'::app_role = any(cr.also_roles))))), '[]'::jsonb);
end $$;

-- FUNCTION: delivery_my_cash(uuid)
CREATE FUNCTION public.delivery_my_cash(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not can_serve_tables(p_branch) and not has_branch_role(p_branch, '{delivery}') then raise exception 'PERM_DENIED'; end if;
  return jsonb_build_object(
    'held', coalesce((select sum(amount) from delivery_cash where driver_id = auth.uid() and branch_id = p_branch and status = 'with_driver'), 0),
    'limit', (select delivery_cash_limit from branches where id = p_branch));
end $$;

-- FUNCTION: delivery_orders_list(uuid, boolean)
CREATE FUNCTION public.delivery_orders_list(p_branch uuid, p_done boolean DEFAULT false) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_mgr boolean; v_mode text; v_sku boolean;
begin
  v_mgr := can_delivery(p_branch, 'delivery.view'); v_sku := has_perm('products.see_code', p_branch);
  if not v_mgr and not has_branch_role(p_branch, '{delivery}') then raise exception 'PERM_DENIED'; end if;
  select delivery_cash_mode into v_mode from branches where id = p_branch;
  return coalesce((
    select jsonb_agg(x order by (x->>'at') desc) from (
      select jsonb_build_object(
        'id', o.id, 'at', coalesce(o.confirmed_at, o.created_at), 'address', o.delivery_address, 'notes', o.notes,
        'status', o.delivery_status, 'total', o.total_amount, 'currency', o.currency,
        'paid', coalesce((select sum(pa.amount) from payment_allocations pa join installments i on i.id = pa.installment_id where i.order_id = o.id), 0),
        'driver', (select pf.full_name from delivery_assignments da join profiles pf on pf.id = da.driver_id where da.order_id = o.id),
        'mine', exists (select 1 from delivery_assignments da where da.order_id = o.id and da.driver_id = auth.uid()),
        'eta_min', coalesce(dr.eta_min, sz.eta_min), 'lat', dr.lat, 'lng', dr.lng,
        'phone', coalesce(dr.phone, sh.recipient_phone), 'customer', coalesce(dr.customer_name, sh.recipient_name),
        'cash_mode', v_mode,
        'expected', case when sh.order_id is not null then sh.collect_on_delivery
                      when v_mode = 'none' then 0
                      when v_mode = 'fee' then coalesce(dr.fee, 0)
                      else greatest(o.total_amount - coalesce((select sum(pa.amount) from payment_allocations pa join installments i on i.id = pa.installment_id where i.order_id = o.id), 0), 0) end,
        'shipment', case when sh.order_id is not null then jsonb_build_object(
                      'kind', sh.kind, 'pickup', sh.pickup_address, 'cargo', sh.cargo, 'plate', sh.vehicle_plate,
                      'date', sh.scheduled_on, 'payer', sh.payer, 'zone', sz.name) end,
        'collected', (select jsonb_build_object('amount', dc.amount, 'status', dc.status) from delivery_cash dc where dc.order_id = o.id),
        'items', (select coalesce(jsonb_agg(jsonb_build_object('description', oi.description, 'qty', oi.qty, 'sku', case when v_sku then (select pr.sku from products pr where pr.id = oi.product_id) end) order by oi.created_at), '[]'::jsonb)
                    from order_items oi where oi.order_id = o.id and oi.kitchen_status is distinct from 'cancelled' and oi.description <> 'Envío (delivery)')) x
        from orders o left join delivery_requests dr on dr.order_id = o.id
             left join shipments sh on sh.order_id = o.id
             left join delivery_zones sz on sz.id = sh.zone_id
       where o.branch_id = p_branch and o.order_type = 'delivery' and o.status = 'confirmed' and o.deleted_at is null
         and ((not p_done and o.delivery_status in ('pending', 'dispatched')) or (p_done and o.delivery_status in ('delivered', 'failed')))
         and (v_mgr or o.delivery_status = 'pending' or exists (select 1 from delivery_assignments da where da.order_id = o.id and da.driver_id = auth.uid()))
       limit 100) t), '[]'::jsonb);
end $$;

-- FUNCTION: delivery_request_resolve(uuid, boolean, text)
CREATE FUNCTION public.delivery_request_resolve(p_request uuid, p_accept boolean, p_reason text DEFAULT NULL::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r delivery_requests%rowtype; v_order uuid; v_org uuid; v_comp uuid; v_cur char(3); it jsonb; pr products%rowtype;
        v_fee_prod uuid; v_notes text;
begin
  select * into r from delivery_requests where id = p_request for update;
  if not found then raise exception 'REQUEST_NOT_FOUND'; end if;
  if not can_delivery(r.branch_id, 'delivery.accept') then raise exception 'PERM_DENIED'; end if;
  if r.status <> 'pending' then raise exception 'REQUEST_NOT_PENDING'; end if;
  if not p_accept then
    update delivery_requests set status = 'rejected', reject_reason = nullif(left(trim(coalesce(p_reason, '')), 200), ''),
           resolved_by = auth.uid(), resolved_at = now() where id = r.id;
    return null;
  end if;
  select b.org_id, b.company_id into v_org, v_comp from branches b where b.id = r.branch_id;
  select base_currency into v_cur from companies where id = v_comp;
  perform ensure_default_warehouse(r.branch_id);
  v_notes := concat_ws(' · ', case when r.kind = 'pickup' then 'Recojo: ' else 'Delivery: ' end || r.customer_name, 'Tel ' || r.phone, r.zone_name,
                       case when r.reference is not null then 'Ref: ' || r.reference end,
                       case when r.lat is not null then 'https://maps.google.com/?q=' || r.lat || ',' || r.lng end, r.notes);
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, delivery_address, notes)
  values (r.branch_id, walk_in_customer(r.branch_id), auth.uid(), 'cash', v_cur, (case when r.kind = 'pickup' then 'counter' else 'delivery' end)::order_type, case when r.kind = 'pickup' then null else r.address end, v_notes)
  returning id into v_order;
  for it in select * from jsonb_array_elements(r.items) loop
    select * into pr from products where id = (it->>'product_id')::uuid and company_id = v_comp and is_active and is_sellable and deleted_at is null;
    if not found then raise exception 'PRODUCT_UNAVAILABLE'; end if;
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate, notes)
    values (v_org, v_order, pr.id, pr.name, (it->>'qty')::numeric, pr.unit_price, pr.tax_rate, nullif(it->>'notes', ''));
  end loop;
  if r.fee > 0 then
    select id into v_fee_prod from products where company_id = v_comp and sku = 'ENVIO-DELIVERY' and deleted_at is null;
    if v_fee_prod is null then
      insert into products (org_id, company_id, sku, name, unit_price, currency, product_type, is_sellable, in_store)
      values (v_org, v_comp, 'ENVIO-DELIVERY', 'Envío (delivery)', 0, v_cur, 'service', false, false) returning id into v_fee_prod;
    end if;
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate)
    values (v_org, v_order, v_fee_prod, 'Envío (delivery)', 1, r.fee, 0);
  end if;
  update orders set status = 'confirmed' where id = v_order;
  update delivery_requests set status = 'accepted', order_id = v_order, resolved_by = auth.uid(), resolved_at = now() where id = r.id;
  return v_order;
end $$;

-- FUNCTION: delivery_requests_list(uuid)
CREATE FUNCTION public.delivery_requests_list(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not can_delivery(p_branch, 'delivery.accept') then raise exception 'PERM_DENIED'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', r.id, 'at', r.created_at, 'customer', r.customer_name, 'phone', r.phone, 'address', r.address, 'reference', r.reference,
      'lat', r.lat, 'lng', r.lng, 'notes', r.notes, 'pay_pref', r.pay_pref, 'zone', r.zone_name, 'fee', r.fee, 'eta_min', r.eta_min,
      'subtotal', r.subtotal,
      'items', (select coalesce(jsonb_agg(jsonb_build_object('name', pr.name, 'qty', (i->>'qty')::numeric, 'notes', i->>'notes', 'sku', case when has_perm('products.see_code', p_branch) then pr.sku end) order by pr.name), '[]'::jsonb)
                  from jsonb_array_elements(r.items) i join products pr on pr.id = (i->>'product_id')::uuid)) order by r.created_at)
    from delivery_requests r where r.branch_id = p_branch and r.status = 'pending'), '[]'::jsonb);
end $$;

-- FUNCTION: delivery_set_status(uuid, text, numeric)
CREATE FUNCTION public.delivery_set_status(p_order uuid, p_status text, p_collected numeric DEFAULT NULL::numeric) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o orders%rowtype; v_mgr boolean; v_mine boolean; v_mode text; v_max numeric; v_limit numeric; v_held numeric; v_ship numeric;
begin
  select * into o from orders where id = p_order for update;
  if not found or o.order_type <> 'delivery' or o.status <> 'confirmed' then raise exception 'DELIVERY_INVALID'; end if;
  v_mgr := can_delivery(o.branch_id, 'delivery.assign');
  if not v_mgr and not has_branch_role(o.branch_id, '{delivery}') then raise exception 'PERM_DENIED'; end if;
  select exists (select 1 from delivery_assignments where order_id = o.id and driver_id = auth.uid()) into v_mine;
  if p_status = 'dispatched' then
    if o.delivery_status <> 'pending' then raise exception 'DELIVERY_TAKEN'; end if;
    -- si ya lleva el efectivo permitido, primero debe entregarlo en caja
    select delivery_cash_limit into v_limit from branches where id = o.branch_id;
    if v_limit is not null then
      select coalesce(sum(amount), 0) into v_held from delivery_cash
       where driver_id = auth.uid() and branch_id = o.branch_id and status = 'with_driver';
      if v_held >= v_limit then raise exception 'DRIVER_CASH_LIMIT'; end if;
    end if;
    insert into delivery_assignments (order_id, org_id, branch_id, driver_id) values (o.id, o.org_id, o.branch_id, auth.uid())
      on conflict (order_id) do nothing;
    update orders set delivery_status = 'dispatched' where id = o.id;
  elsif p_status in ('delivered', 'failed') then
    if o.delivery_status <> 'dispatched' then raise exception 'DELIVERY_INVALID'; end if;
    if not v_mine and not is_branch_manager(o.branch_id) then raise exception 'PERM_DENIED'; end if;
    if p_status = 'delivered' and coalesce(p_collected, 0) > 0 then
      -- Envío o flete de transporte: se cobra solo lo que paga quien recibe
      select collect_on_delivery into v_ship from shipments where order_id = o.id;
      if found then
        v_max := v_ship;
      else
        select delivery_cash_mode into v_mode from branches where id = o.branch_id;
        if v_mode = 'none' then raise exception 'CASH_NOT_ALLOWED'; end if;
        if v_mode = 'fee' then
          select coalesce(fee, 0) into v_max from delivery_requests where order_id = o.id;
        else
          select greatest(o.total_amount - coalesce(sum(pa.amount), 0), 0) into v_max
            from installments i left join payment_allocations pa on pa.installment_id = i.id where i.order_id = o.id;
        end if;
      end if;
      if p_collected > coalesce(v_max, 0) then raise exception 'CASH_OVER_LIMIT'; end if;
      insert into delivery_cash (order_id, org_id, branch_id, driver_id, amount)
      values (o.id, o.org_id, o.branch_id, auth.uid(), round(p_collected, 2))
      on conflict (order_id) do nothing;
    end if;
    update orders set delivery_status = p_status::delivery_status where id = o.id;
  else
    raise exception 'DELIVERY_INVALID';
  end if;
end $$;

-- FUNCTION: delivery_zone_fee(uuid, numeric)
CREATE FUNCTION public.delivery_zone_fee(p_zone uuid, p_subtotal numeric DEFAULT NULL::numeric) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case
    when p_subtotal is not null and z.free_over is not null and p_subtotal >= z.free_over then 0
    when z.hour_fee is not null and (
           case when z.hour_from < z.hour_to
                then (now() at time zone b.timezone)::time >= z.hour_from and (now() at time zone b.timezone)::time < z.hour_to
                else (now() at time zone b.timezone)::time >= z.hour_from or (now() at time zone b.timezone)::time < z.hour_to end)
      then z.hour_fee
    else z.fee end
    from delivery_zones z join branches b on b.id = z.branch_id
   where z.id = p_zone;
$$;

-- FUNCTION: guard_delivery_role()
CREATE FUNCTION public.guard_delivery_role() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if new.role = 'delivery' and new.deleted_at is null and (tg_op = 'INSERT' or old.role is distinct from 'delivery')
     and not org_delivery_on(new.org_id) then
    raise exception 'DELIVERY_OFF';
  end if;
  return new;
end $$;

-- FUNCTION: my_delivery_access()
CREATE FUNCTION public.my_delivery_access() RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$ select jsonb_array_length(my_delivery_branches()) > 0; $$;

-- FUNCTION: my_delivery_branches()
CREATE FUNCTION public.my_delivery_branches() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'company', c.legal_name, 'currency', c.base_currency,
           'org_id', b.org_id, 'can', jsonb_build_object('accept', can_delivery(b.id, 'delivery.accept'),
           'assign', can_delivery(b.id, 'delivery.assign'), 'cash', can_delivery(b.id, 'delivery.cash'))) order by c.legal_name, b.code), '[]'::jsonb)
    from branches b join companies c on c.id = b.company_id
   where b.deleted_at is null and b.delivery_enabled and b.org_id = (select org_id from profiles where id = auth.uid())
     and can_delivery(b.id, 'delivery.view');
$$;

-- FUNCTION: org_delivery_on(uuid)
CREATE FUNCTION public.org_delivery_on(p_org uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(org_service(p_org, 'delivery'), false)
      or exists (select 1 from companies c where c.org_id = p_org and c.deleted_at is null and 'transport' = any(c.business_categories));
$$;

-- FUNCTION: public_delivery_status(uuid)
CREATE FUNCTION public.public_delivery_status(p_request uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r delivery_requests%rowtype; v_ds text;
begin
  select * into r from delivery_requests where id = p_request;
  if not found then return null; end if;
  if r.order_id is not null then select delivery_status::text into v_ds from orders where id = r.order_id; end if;
  return jsonb_build_object('status', r.status, 'reject_reason', r.reject_reason, 'subtotal', r.subtotal, 'fee', r.fee,
    'total', r.subtotal + r.fee, 'eta_min', r.eta_min, 'zone', r.zone_name, 'delivery_status', v_ds);
end $$;

-- FUNCTION: push_claim_driver(uuid)
CREATE FUNCTION public.push_claim_driver(p_order uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare a delivery_assignments%rowtype; v_n int; v_subs jsonb := '[]'::jsonb; s record; v_cust text;
begin
  select * into a from delivery_assignments where order_id = p_order;
  if not found or a.taken_at < now() - interval '5 minutes' then return null; end if;
  insert into push_log (request_id, event, ref) values (p_order, 'driver', a.driver_id::text || ':' || a.taken_at::text) on conflict do nothing;
  get diagnostics v_n = row_count;
  if v_n = 0 then return null; end if;
  select concat_ws(' · ', r.customer_name, nullif(r.address, '')) into v_cust from delivery_requests r where r.order_id = p_order;
  for s in select endpoint, p256dh, auth, lang from push_subscriptions where user_id = a.driver_id loop
    v_subs := v_subs || jsonb_build_object('endpoint', s.endpoint, 'p256dh', s.p256dh, 'auth', s.auth, 'lang', s.lang, 'role', 'delivery', 'url', '/dashboard/collector/entregas');
  end loop;
  return jsonb_build_object('customer', coalesce(v_cust, ''), 'kind', 'delivery', 'subs', v_subs);
end $$;

-- ======================================================================
-- Triggers
-- ======================================================================

-- TRIGGER: courier_tasks cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.courier_tasks FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: delivery_assignments cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.delivery_assignments FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: delivery_cash cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.delivery_cash FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: delivery_requests cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.delivery_requests FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: delivery_zones cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.delivery_zones FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: delivery_requests live_delivery_requests
CREATE TRIGGER live_delivery_requests AFTER INSERT OR UPDATE ON public.delivery_requests FOR EACH ROW EXECUTE FUNCTION public.live_ping_req('delivery');

-- ======================================================================
-- Seguridad por fila (RLS)
-- ======================================================================

-- ROW SECURITY: courier_tasks
ALTER TABLE public.courier_tasks ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: delivery_assignments
ALTER TABLE public.delivery_assignments ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: delivery_cash
ALTER TABLE public.delivery_cash ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: delivery_requests
ALTER TABLE public.delivery_requests ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: delivery_zones
ALTER TABLE public.delivery_zones ENABLE ROW LEVEL SECURITY;

-- ======================================================================
-- Permisos (GRANT/REVOKE)
-- ======================================================================

-- ACL: FUNCTION can_delivery(p_branch uuid, p_key text)
REVOKE ALL ON FUNCTION public.can_delivery(p_branch uuid, p_key text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_delivery(p_branch uuid, p_key text) TO service_role;

-- ACL: FUNCTION courier_task_save(p_branch uuid, p_task jsonb)
REVOKE ALL ON FUNCTION public.courier_task_save(p_branch uuid, p_task jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.courier_task_save(p_branch uuid, p_task jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.courier_task_save(p_branch uuid, p_task jsonb) TO service_role;

-- ACL: FUNCTION courier_task_set(p_task uuid, p_action text, p_data jsonb)
REVOKE ALL ON FUNCTION public.courier_task_set(p_task uuid, p_action text, p_data jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.courier_task_set(p_task uuid, p_action text, p_data jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.courier_task_set(p_task uuid, p_action text, p_data jsonb) TO service_role;

-- ACL: FUNCTION courier_tasks_list(p_branch uuid, p_done boolean)
REVOKE ALL ON FUNCTION public.courier_tasks_list(p_branch uuid, p_done boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.courier_tasks_list(p_branch uuid, p_done boolean) TO authenticated;
GRANT ALL ON FUNCTION public.courier_tasks_list(p_branch uuid, p_done boolean) TO service_role;

-- ACL: FUNCTION delivery_admin(p_branch uuid, p_enabled boolean, p_zone jsonb, p_cash_mode text, p_cash_limit numeric)
REVOKE ALL ON FUNCTION public.delivery_admin(p_branch uuid, p_enabled boolean, p_zone jsonb, p_cash_mode text, p_cash_limit numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.delivery_admin(p_branch uuid, p_enabled boolean, p_zone jsonb, p_cash_mode text, p_cash_limit numeric) TO authenticated;
GRANT ALL ON FUNCTION public.delivery_admin(p_branch uuid, p_enabled boolean, p_zone jsonb, p_cash_mode text, p_cash_limit numeric) TO service_role;

-- ACL: FUNCTION delivery_assign(p_order uuid, p_driver uuid)
REVOKE ALL ON FUNCTION public.delivery_assign(p_order uuid, p_driver uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.delivery_assign(p_order uuid, p_driver uuid) TO authenticated;
GRANT ALL ON FUNCTION public.delivery_assign(p_order uuid, p_driver uuid) TO service_role;

-- ACL: FUNCTION delivery_branches()
REVOKE ALL ON FUNCTION public.delivery_branches() FROM PUBLIC;
GRANT ALL ON FUNCTION public.delivery_branches() TO authenticated;
GRANT ALL ON FUNCTION public.delivery_branches() TO service_role;

-- ACL: FUNCTION delivery_cash_list(p_branch uuid)
REVOKE ALL ON FUNCTION public.delivery_cash_list(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.delivery_cash_list(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.delivery_cash_list(p_branch uuid) TO service_role;

-- ACL: FUNCTION delivery_cash_receive(p_order uuid, p_counted numeric)
REVOKE ALL ON FUNCTION public.delivery_cash_receive(p_order uuid, p_counted numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.delivery_cash_receive(p_order uuid, p_counted numeric) TO authenticated;
GRANT ALL ON FUNCTION public.delivery_cash_receive(p_order uuid, p_counted numeric) TO service_role;

-- ACL: FUNCTION delivery_driver_report(p_branch uuid, p_days integer)
REVOKE ALL ON FUNCTION public.delivery_driver_report(p_branch uuid, p_days integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.delivery_driver_report(p_branch uuid, p_days integer) TO authenticated;
GRANT ALL ON FUNCTION public.delivery_driver_report(p_branch uuid, p_days integer) TO service_role;

-- ACL: FUNCTION delivery_drivers(p_branch uuid)
REVOKE ALL ON FUNCTION public.delivery_drivers(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.delivery_drivers(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.delivery_drivers(p_branch uuid) TO service_role;

-- ACL: FUNCTION delivery_my_cash(p_branch uuid)
REVOKE ALL ON FUNCTION public.delivery_my_cash(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.delivery_my_cash(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.delivery_my_cash(p_branch uuid) TO service_role;

-- ACL: FUNCTION delivery_orders_list(p_branch uuid, p_done boolean)
REVOKE ALL ON FUNCTION public.delivery_orders_list(p_branch uuid, p_done boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.delivery_orders_list(p_branch uuid, p_done boolean) TO authenticated;
GRANT ALL ON FUNCTION public.delivery_orders_list(p_branch uuid, p_done boolean) TO service_role;

-- ACL: FUNCTION delivery_request_resolve(p_request uuid, p_accept boolean, p_reason text)
REVOKE ALL ON FUNCTION public.delivery_request_resolve(p_request uuid, p_accept boolean, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.delivery_request_resolve(p_request uuid, p_accept boolean, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION public.delivery_request_resolve(p_request uuid, p_accept boolean, p_reason text) TO service_role;

-- ACL: FUNCTION delivery_requests_list(p_branch uuid)
REVOKE ALL ON FUNCTION public.delivery_requests_list(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.delivery_requests_list(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.delivery_requests_list(p_branch uuid) TO service_role;

-- ACL: FUNCTION delivery_set_status(p_order uuid, p_status text, p_collected numeric)
REVOKE ALL ON FUNCTION public.delivery_set_status(p_order uuid, p_status text, p_collected numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.delivery_set_status(p_order uuid, p_status text, p_collected numeric) TO authenticated;
GRANT ALL ON FUNCTION public.delivery_set_status(p_order uuid, p_status text, p_collected numeric) TO service_role;

-- ACL: FUNCTION delivery_zone_fee(p_zone uuid, p_subtotal numeric)
REVOKE ALL ON FUNCTION public.delivery_zone_fee(p_zone uuid, p_subtotal numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.delivery_zone_fee(p_zone uuid, p_subtotal numeric) TO service_role;

-- ACL: FUNCTION guard_delivery_role()
REVOKE ALL ON FUNCTION public.guard_delivery_role() FROM PUBLIC;
GRANT ALL ON FUNCTION public.guard_delivery_role() TO service_role;

-- ACL: FUNCTION my_delivery_access()
REVOKE ALL ON FUNCTION public.my_delivery_access() FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_delivery_access() TO authenticated;
GRANT ALL ON FUNCTION public.my_delivery_access() TO service_role;

-- ACL: FUNCTION my_delivery_branches()
REVOKE ALL ON FUNCTION public.my_delivery_branches() FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_delivery_branches() TO authenticated;
GRANT ALL ON FUNCTION public.my_delivery_branches() TO service_role;

-- ACL: FUNCTION org_delivery_on(p_org uuid)
REVOKE ALL ON FUNCTION public.org_delivery_on(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.org_delivery_on(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.org_delivery_on(p_org uuid) TO service_role;

-- ACL: FUNCTION public_delivery_status(p_request uuid)
REVOKE ALL ON FUNCTION public.public_delivery_status(p_request uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.public_delivery_status(p_request uuid) TO authenticated;
GRANT ALL ON FUNCTION public.public_delivery_status(p_request uuid) TO service_role;
GRANT ALL ON FUNCTION public.public_delivery_status(p_request uuid) TO anon;

-- ACL: FUNCTION push_claim_driver(p_order uuid)
REVOKE ALL ON FUNCTION public.push_claim_driver(p_order uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.push_claim_driver(p_order uuid) TO service_role;

-- ACL: TABLE courier_tasks
GRANT ALL ON TABLE public.courier_tasks TO service_role;

-- ACL: TABLE delivery_assignments
GRANT ALL ON TABLE public.delivery_assignments TO service_role;

-- ACL: TABLE delivery_cash
GRANT ALL ON TABLE public.delivery_cash TO service_role;

-- ACL: TABLE delivery_requests
GRANT ALL ON TABLE public.delivery_requests TO service_role;

-- ACL: TABLE delivery_zones
GRANT ALL ON TABLE public.delivery_zones TO service_role;
