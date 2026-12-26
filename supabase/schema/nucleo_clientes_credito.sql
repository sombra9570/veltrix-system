-- Núcleo: clientes, crédito y cuotas
-- Generado desde la base de datos real por scripts/schema/dividir.py. No editar a mano:
-- los cambios se hacen con una migración nueva en supabase/migrations/.

-- ======================================================================
-- Tipos
-- ======================================================================

-- TYPE: credit_status
CREATE TYPE public.credit_status AS ENUM (
    'approved',
    'blocked',
    'pending_approval'
);

-- ======================================================================
-- Tablas
-- ======================================================================

-- TABLE: customers
CREATE TABLE public.customers (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    route_id uuid,
    name text NOT NULL,
    tax_id text,
    phone text,
    address text,
    gps_lat numeric(9,6),
    gps_lng numeric(9,6),
    credit_limit numeric(14,2) DEFAULT 0 NOT NULL,
    credit_status public.credit_status DEFAULT 'approved'::public.credit_status NOT NULL,
    is_walk_in boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    created_by uuid,
    deleted_at timestamp with time zone,
    doc_photo_path text,
    photo_path text,
    doc_consent_at timestamp with time zone,
    notes text,
    doc_back_photo_path text,
    guarantor_name text,
    guarantor_phone text,
    guarantor_address text,
    guarantor_lat numeric,
    guarantor_lng numeric,
    guarantor_photo_path text,
    credit_cap numeric(14,2),
    business text,
    CONSTRAINT customers_credit_cap_check CHECK (((credit_cap IS NULL) OR (credit_cap > (0)::numeric))),
    CONSTRAINT customers_credit_limit_check CHECK ((credit_limit >= (0)::numeric))
);

-- TABLE: installment_totals
CREATE TABLE public.installment_totals (
    installment_id uuid NOT NULL,
    paid numeric(14,2) DEFAULT 0 NOT NULL,
    last_at timestamp with time zone
);

-- TABLE: installments
CREATE TABLE public.installments (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    order_id uuid NOT NULL,
    customer_id uuid NOT NULL,
    number integer NOT NULL,
    due_date date NOT NULL,
    amount numeric(14,2) NOT NULL,
    currency character(3) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT installments_amount_check CHECK ((amount > (0)::numeric)),
    CONSTRAINT installments_number_check CHECK ((number > 0))
);

-- ======================================================================
-- Restricciones e índices
-- ======================================================================

-- CONSTRAINT: customers customers_org_id_branch_id_id_key
ALTER TABLE ONLY public.customers
    ADD CONSTRAINT customers_org_id_branch_id_id_key UNIQUE (org_id, branch_id, id);

-- CONSTRAINT: customers customers_org_id_company_id_id_key
ALTER TABLE ONLY public.customers
    ADD CONSTRAINT customers_org_id_company_id_id_key UNIQUE (org_id, company_id, id);

-- CONSTRAINT: customers customers_pkey
ALTER TABLE ONLY public.customers
    ADD CONSTRAINT customers_pkey PRIMARY KEY (id);

-- CONSTRAINT: installment_totals installment_totals_pkey
ALTER TABLE ONLY public.installment_totals
    ADD CONSTRAINT installment_totals_pkey PRIMARY KEY (installment_id);

-- CONSTRAINT: installments installments_order_id_number_key
ALTER TABLE ONLY public.installments
    ADD CONSTRAINT installments_order_id_number_key UNIQUE (order_id, number);

-- CONSTRAINT: installments installments_org_id_branch_id_id_key
ALTER TABLE ONLY public.installments
    ADD CONSTRAINT installments_org_id_branch_id_id_key UNIQUE (org_id, branch_id, id);

-- CONSTRAINT: installments installments_pkey
ALTER TABLE ONLY public.installments
    ADD CONSTRAINT installments_pkey PRIMARY KEY (id);

-- INDEX: customers_branch_idx
CREATE INDEX customers_branch_idx ON public.customers USING btree (branch_id);

-- INDEX: customers_route_idx
CREATE INDEX customers_route_idx ON public.customers USING btree (route_id) WHERE (route_id IS NOT NULL);

-- INDEX: fk_customers_org_id_branch_id_route_id
CREATE INDEX fk_customers_org_id_branch_id_route_id ON public.customers USING btree (org_id, branch_id, route_id);

-- INDEX: fk_customers_org_id_company_id_branch_id
CREATE INDEX fk_customers_org_id_company_id_branch_id ON public.customers USING btree (org_id, company_id, branch_id);

-- INDEX: installments_order_idx
CREATE INDEX installments_order_idx ON public.installments USING btree (org_id, branch_id, order_id);

-- INDEX: one_walk_in_per_branch
CREATE UNIQUE INDEX one_walk_in_per_branch ON public.customers USING btree (branch_id) WHERE is_walk_in;

-- FK CONSTRAINT: customers customers_org_id_branch_id_route_id_fkey
ALTER TABLE ONLY public.customers
    ADD CONSTRAINT customers_org_id_branch_id_route_id_fkey FOREIGN KEY (org_id, branch_id, route_id) REFERENCES public.collection_routes(org_id, branch_id, id);

-- FK CONSTRAINT: customers customers_org_id_company_id_branch_id_fkey
ALTER TABLE ONLY public.customers
    ADD CONSTRAINT customers_org_id_company_id_branch_id_fkey FOREIGN KEY (org_id, company_id, branch_id) REFERENCES public.branches(org_id, company_id, id);

-- FK CONSTRAINT: installment_totals installment_totals_installment_id_fkey
ALTER TABLE ONLY public.installment_totals
    ADD CONSTRAINT installment_totals_installment_id_fkey FOREIGN KEY (installment_id) REFERENCES public.installments(id) ON DELETE CASCADE;

-- FK CONSTRAINT: installments installments_org_id_branch_id_order_id_fkey
ALTER TABLE ONLY public.installments
    ADD CONSTRAINT installments_org_id_branch_id_order_id_fkey FOREIGN KEY (org_id, branch_id, order_id) REFERENCES public.orders(org_id, branch_id, id) ON DELETE CASCADE;

-- ======================================================================
-- Funciones
-- ======================================================================

-- FUNCTION: can_access_customer_file(text)
CREATE FUNCTION public.can_access_customer_file(p_name text) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (
    select 1 from customers c
     where c.id::text = split_part(p_name, '/', 2)
       and c.org_id::text = split_part(p_name, '/', 1)
       and c.deleted_at is null
       and (
         exists (select 1 from branches b where b.company_id = c.company_id and b.deleted_at is null
                   and (is_branch_manager(b.id) or has_branch_role(b.id, '{supervisor,vendor}')) and has_perm('customers.view_docs', b.id))
         or exists (select 1 from collection_routes r where r.id = c.route_id and r.collector_id = auth.uid() and r.is_active and r.deleted_at is null
                      and has_perm('loans.customers', c.branch_id))
       ))
    or _used_doc_access(p_name)
    or _sl_photo_access(p_name);
$$;

-- FUNCTION: can_handle_customers(uuid)
CREATE FUNCTION public.can_handle_customers(p_branch uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select is_branch_manager(p_branch) or has_branch_role(p_branch, '{supervisor,vendor}');
$$;

-- FUNCTION: can_read_customers(uuid)
CREATE FUNCTION public.can_read_customers(p_branch uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select can_handle_customers(p_branch) or has_branch_role(p_branch, '{accountant}');
$$;

-- FUNCTION: can_upload_customer_file(text)
CREATE FUNCTION public.can_upload_customer_file(p_name text) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (
    select 1 from customers c
     where c.id::text = split_part(p_name, '/', 2)
       and c.org_id::text = split_part(p_name, '/', 1)
       and c.deleted_at is null
       and (
         exists (select 1 from branches b where b.company_id = c.company_id and b.deleted_at is null
                   and (is_branch_manager(b.id) or has_branch_role(b.id, '{supervisor,vendor}')) and has_perm('customers.upload_docs', b.id))
         or exists (select 1 from collection_routes r where r.id = c.route_id and r.collector_id = auth.uid() and r.is_active and r.deleted_at is null
                      and has_perm('loans.customers', c.branch_id))
       ))
    or _used_doc_access(p_name)
    or _sl_photo_access(p_name);
$$;

-- FUNCTION: create_credit_sale(uuid, uuid, jsonb, integer, integer, date, text, public.order_type)
CREATE FUNCTION public.create_credit_sale(p_branch uuid, p_customer uuid, p_items jsonb, p_count integer, p_every_days integer, p_first_due date, p_notes text DEFAULT NULL::text, p_type public.order_type DEFAULT 'counter'::public.order_type) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b branches%rowtype; c customers%rowtype; v_cur char(3); v_order uuid; it jsonb; pr products%rowtype;
        v_qty numeric; v_status approval_status; v_item uuid; v_pack integer;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found then raise exception 'Sucursal inexistente'; end if;
  if not can_sell(b.id) or not can_handle_customers(b.id) then raise exception 'Sin permiso para vender a crédito'; end if;
  if not has_perm('sales.credit', b.id) then raise exception 'Tu usuario no tiene permiso para vender a crédito'; end if;
  if not org_uses_credit(b.org_id) then raise exception 'CREDIT_OFF'; end if;
  select * into c from customers where id = p_customer and company_id = b.company_id and deleted_at is null;
  if not found or c.is_walk_in then raise exception 'Elija un cliente registrado'; end if;
  -- Preventa o venta en el momento: según los permisos de quien vende
  perform check_sale_type(b.id, coalesce(p_type, 'counter'), c.id);
  if p_count is null or p_count < 1 or p_count > 120 then raise exception 'Número de cuotas inválido'; end if;
  if p_every_days is null or p_every_days < 1 or p_every_days > 92 then raise exception 'Frecuencia inválida'; end if;
  if p_first_due is null or p_first_due < branch_today(b.id) then raise exception 'Fecha de primera cuota inválida'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'El pedido no tiene ítems';
  end if;

  select base_currency into v_cur from companies where id = b.company_id;
  perform ensure_default_warehouse(b.id);

  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, notes)
  values (b.id, c.id, auth.uid(), 'credit', v_cur, coalesce(p_type, 'counter'), nullif(trim(coalesce(p_notes, '')), ''))
  returning id into v_order;

  for it in select * from jsonb_array_elements(p_items) loop
    v_qty := (it->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 or v_qty > 100000 then raise exception 'Cantidad inválida'; end if;
    select * into pr from products
     where id = (it->>'product_id')::uuid and company_id = b.company_id and is_active and is_sellable and deleted_at is null;
    if not found then raise exception 'Producto no disponible'; end if;
    v_pack := _sale_pack(pr, it, v_qty);
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate, pack_units)
    values (b.org_id, v_order, pr.id, pr.name || coalesce(' (x' || v_pack || ')', ''), v_qty, _sale_item_price(b.id, pr, it, now() - interval '7 days', false), pr.tax_rate, v_pack)
    returning id into v_item;
    perform _rx_record(b, pr, it, v_order, v_item, v_qty * coalesce(v_pack, 1));
  end loop;

  perform _quotes_convert(v_order, p_items);
  perform generate_installments(v_order, p_count, p_every_days, p_first_due, false);
  update orders set status = 'confirmed' where id = v_order;
  select approval_status into v_status from orders where id = v_order;
  return jsonb_build_object('order_id', v_order, 'approval', v_status);
end $$;

-- FUNCTION: credit_abonos(uuid)
CREATE FUNCTION public.credit_abonos(p_order uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_org uuid;
begin
  select org_id into v_org from orders where id = p_order;
  if v_org is null or not is_org_member(v_org) then return '[]'::jsonb; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('amount', x.amt, 'at', x.at, 'method', x.method) order by x.at)
    from (
      select p.id, sum(a.amount) amt, p.collected_at at, p.method::text method
        from payment_allocations a
        join installments i on i.id = a.installment_id
        join payments p on p.id = a.payment_id
       where i.order_id = p_order and a.amount > 0 and p.amount > 0
         and not exists (select 1 from payments r where r.reverses_payment_id = p.id)
       group by p.id, p.collected_at, p.method
      having bool_or(a.amount < i.amount - 0.004
                     or (select count(*) from payment_allocations a2
                          join payments p2 on p2.id = a2.payment_id
                         where a2.installment_id = i.id and a2.amount > 0 and p2.amount > 0
                           and not exists (select 1 from payments r2 where r2.reverses_payment_id = p2.id)) > 1)
    ) x
  ), '[]'::jsonb);
end $$;

-- FUNCTION: credit_approvals()
CREATE FUNCTION public.credit_approvals() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select jsonb_build_object(
    'orders', (select coalesce(jsonb_agg(jsonb_build_object(
                 'order_id', o.id, 'customer', c.name, 'customer_id', c.id, 'branch', b.name,
                 'total', o.total_amount, 'currency', o.currency, 'at', o.confirmed_at,
                 'vendor', (select full_name from profiles where id = o.vendor_id),
                 'limit', c.credit_limit, 'balance', customer_open_balance(c.id),
                 'installments', (select count(*) from installments i where i.order_id = o.id))
               order by o.confirmed_at), '[]'::jsonb)
                 from orders o join customers c on c.id = o.customer_id join branches b on b.id = o.branch_id
                where o.status = 'confirmed' and o.approval_status = 'pending_supervisor' and is_branch_manager(o.branch_id)),
    'customers', (select coalesce(jsonb_agg(jsonb_build_object(
                    'customer_id', c.id, 'customer', c.name, 'branch', b.name, 'limit', c.credit_limit,
                    'currency', (select base_currency from companies where id = c.company_id))
                  order by c.created_at), '[]'::jsonb)
                    from customers c join branches b on b.id = c.branch_id
                   where c.credit_status = 'pending_approval' and c.deleted_at is null and is_branch_manager(c.branch_id)));
$$;

-- FUNCTION: cust_name(uuid)
CREATE FUNCTION public.cust_name(p uuid) RETURNS text
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$ select coalesce((select name from customers where id = p), 'un cliente') $$;

-- FUNCTION: customer_by_phone(uuid, text, text, text)
CREATE FUNCTION public.customer_by_phone(p_branch uuid, p_name text, p_phone text, p_address text DEFAULT NULL::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_key text := phone_key(p_phone); v_id uuid; v_company uuid;
        v_name text := nullif(left(trim(coalesce(p_name, '')), 120), '');
begin
  if v_key is null or length(v_key) < 7 then return walk_in_customer(p_branch); end if;
  select company_id into v_company from branches where id = p_branch;
  -- Un pedido a la vez por teléfono y empresa, para no crear dos fichas iguales
  perform pg_advisory_xact_lock(hashtextextended(v_company::text || ':' || v_key, 0));
  select id into v_id from customers
   where company_id = v_company and not is_walk_in and deleted_at is null and phone_key(phone) = v_key
   order by created_at limit 1;
  if v_id is null then
    insert into customers (branch_id, name, phone, address, created_by)
    values (p_branch, coalesce(v_name, trim(p_phone)), trim(p_phone), nullif(left(trim(coalesce(p_address, '')), 300), ''), auth.uid())
    returning id into v_id;
  end if;
  return v_id;
end $$;

-- FUNCTION: customer_credit_cards(uuid)
CREATE FUNCTION public.customer_credit_cards(p_customer uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(x order by x->>'created'), '[]'::jsonb) from (
    select jsonb_build_object(
      'id', o.id, 'created', o.created_at, 'total', o.total_amount,
      -- Capital: lo prestado sin interés (en ventas a crédito, el precio)
      'principal', coalesce((select l.principal from loans l where l.order_id = o.id), o.subtotal),
      'every_days', (select i2.due_date - i1.due_date from installments i1 join installments i2
                       on i2.order_id = i1.order_id and i2.number = i1.number + 1
                      where i1.order_id = o.id order by i1.number limit 1),
      -- Cada cuota: número, vencimiento, monto, pagado, último cobro y si se completó con abono
      -- (está pagada y el último cobro que la tocó fue un abono)
      'i', (select jsonb_agg(jsonb_build_array(i.number, i.due_date, i.amount, coalesce(t.paid, 0), t.last_at,
                coalesce(t.paid, 0) >= i.amount - 0.004 and coalesce((
                  select pp.kind = 'partial' from payment_allocations al join payments pp on pp.id = al.payment_id
                   where al.installment_id = i.id and al.amount > 0 and pp.reverses_payment_id is null
                     and not exists (select 1 from payments x where x.reverses_payment_id = pp.id)
                   order by pp.collected_at desc, al.created_at desc limit 1), false)) order by i.number)
              from installments i left join installment_totals t on t.installment_id = i.id where i.order_id = o.id)
    ) as x
      from orders o
     where o.customer_id = p_customer and o.status = 'confirmed' and o.deleted_at is null
       and o.approval_status in ('auto_approved', 'approved')
       and (exists (select 1 from installments i left join installment_totals t on t.installment_id = i.id
                     where i.order_id = o.id and i.amount - coalesce(t.paid, 0) > 0)
            or exists (select 1 from installments i join payment_allocations a on a.installment_id = i.id
                         join payments p on p.id = a.payment_id
                        where i.order_id = o.id and p.settlement_id is null))
  ) t;
$$;

-- FUNCTION: customer_detail(uuid)
CREATE FUNCTION public.customer_detail(p_customer uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c customers%rowtype;
begin
  select * into c from customers where id = p_customer and deleted_at is null;
  if not found or not can_read_company_customers(c.company_id) then raise exception 'Sin permiso'; end if;
  return jsonb_build_object(
    'customer', jsonb_build_object(
      'id', c.id, 'org_id', c.org_id, 'branch_id', c.branch_id, 'name', c.name, 'tax_id', c.tax_id,
      'phone', c.phone, 'address', c.address, 'notes', c.notes,
      'credit_limit', c.credit_limit, 'credit_status', c.credit_status,
      'doc_photo_path', c.doc_photo_path, 'photo_path', c.photo_path, 'doc_consent_at', c.doc_consent_at,
      'balance', customer_open_balance(c.id), 'overdue', customer_overdue(c.id),
      'currency', (select base_currency from companies where id = c.company_id),
      'can_edit_credit', is_branch_manager(c.branch_id)),
    'credits', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'order_id', o.id, 'at', o.confirmed_at, 'total', o.total_amount, 'approval', o.approval_status,
               'installments', (select coalesce(jsonb_agg(jsonb_build_object(
                                   'number', i.number, 'due', i.due_date, 'amount', i.amount,
                                   'paid', installment_paid(i.id)) order by i.number), '[]'::jsonb)
                                  from installments i where i.order_id = o.id))
             order by o.confirmed_at desc), '[]'::jsonb)
        from orders o
       where o.customer_id = c.id and o.status = 'confirmed' and o.payment_condition = 'credit'),
    'payments', (
      select coalesce(jsonb_agg(jsonb_build_object('at', p.collected_at, 'amount', p.amount, 'method', p.method)
             order by p.collected_at desc), '[]'::jsonb)
        from (select * from payments where customer_id = c.id order by collected_at desc limit 50) p)
  );
end $$;

-- FUNCTION: customer_open_balance(uuid)
CREATE FUNCTION public.customer_open_balance(p_customer uuid) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(sum(i.amount), 0) - coalesce(sum(installment_paid(i.id)), 0)
  from installments i join orders o on o.id = i.order_id
  where o.customer_id = p_customer and o.status = 'confirmed'
    and o.approval_status in ('auto_approved','approved','pending_supervisor');
$$;

-- FUNCTION: customer_overdue(uuid)
CREATE FUNCTION public.customer_overdue(p_customer uuid) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(sum(i.amount - installment_paid(i.id)), 0)
    from installments i join orders o on o.id = i.order_id
   where o.customer_id = p_customer and o.status = 'confirmed'
     and o.approval_status in ('auto_approved','approved')
     and i.due_date < branch_today(o.branch_id)
     and i.amount - installment_paid(i.id) > 0;
$$;

-- FUNCTION: customer_rating(uuid)
CREATE FUNCTION public.customer_rating(p_customer uuid) RETURNS text
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  with i as (
    select i.due_date, i.amount, coalesce(t.paid, 0) as paid, t.last_at::date as last_pay, branch_today(o.branch_id) as today
      from installments i join orders o on o.id = i.order_id left join installment_totals t on t.installment_id = i.id
     where o.customer_id = p_customer and o.status = 'confirmed' and o.payment_condition = 'credit'
       and o.approval_status in ('auto_approved', 'approved')
  ), s as (
    select count(*) filter (where due_date < today) as due_n,
           count(*) filter (where due_date < today and paid >= amount and last_pay <= due_date) as on_time,
           coalesce(max(days_late(due_date, today)) filter (where due_date < today and paid < amount), 0) as late_days
      from i
  )
  select case when due_n = 0 then 'new'
              when late_days = 0 and on_time::numeric / due_n >= 0.8 then 'green'
              when late_days <= 3 and on_time::numeric / due_n >= 0.5 then 'yellow'
              when late_days <= 15 then 'orange'
              else 'red' end
    from s;
$$;

-- FUNCTION: customers_list(uuid, text)
CREATE FUNCTION public.customers_list(p_branch uuid, p_search text DEFAULT NULL::text) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare q text := nullif(lower(trim(coalesce(p_search, ''))), ''); today date := branch_today(p_branch); v_company uuid;
begin
  if not can_read_customers(p_branch) then raise exception 'Sin permiso'; end if;
  select company_id into v_company from branches where id = p_branch;
  return (
    select coalesce(jsonb_agg(x order by x->>'name'), '[]'::jsonb) from (
      select jsonb_build_object('id', c.id, 'name', c.name, 'tax_id', c.tax_id, 'phone', c.phone,
               'credit_limit', c.credit_limit, 'credit_status', c.credit_status,
               'balance', coalesce(s.bal, 0), 'overdue', coalesce(s.ovd, 0),
               'has_doc', c.doc_photo_path is not null) as x
        from (select * from customers c0
               where c0.company_id = v_company and not c0.is_walk_in and c0.deleted_at is null
                 and (q is null or lower(c0.name) like '%' || q || '%' or lower(coalesce(c0.tax_id, '')) like '%' || q || '%' or coalesce(c0.phone, '') like '%' || q || '%')
               limit 300) c
        left join lateral (
          select sum(i.amount - coalesce(t.paid, 0)) filter (where o.approval_status in ('auto_approved','approved','pending_supervisor')) bal,
                 sum(i.amount - coalesce(t.paid, 0)) filter (where o.approval_status in ('auto_approved','approved') and i.due_date < today and i.amount - coalesce(t.paid, 0) > 0) ovd
            from orders o join installments i on i.order_id = o.id
            left join installment_totals t on t.installment_id = i.id
           where o.customer_id = c.id and o.status = 'confirmed' and o.approval_status in ('auto_approved','approved','pending_supervisor')) s on true) t);
end $$;

-- FUNCTION: decide_credit(uuid, boolean, text)
CREATE FUNCTION public.decide_credit(p_order uuid, p_approve boolean, p_reason text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
begin
  update orders set approval_status = case when p_approve then 'approved'::approval_status else 'rejected'::approval_status end,
                    rejection_reason = case when p_approve then null else p_reason end
   where id = p_order;
  if not found then raise exception 'Pedido no encontrado o sin permiso'; end if;
end $$;

-- FUNCTION: decide_customer_credit(uuid, boolean)
CREATE FUNCTION public.decide_customer_credit(p_customer uuid, p_approve boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c customers%rowtype;
begin
  select * into c from customers where id = p_customer for update;
  if not found or not is_branch_manager(c.branch_id) then raise exception 'Sin permiso'; end if;
  update customers
     set credit_status = case when p_approve then 'approved'::credit_status else 'blocked'::credit_status end,
         credit_limit = case when p_approve then credit_limit else 0 end
   where id = c.id;
end $$;

-- FUNCTION: generate_installments(uuid, integer, integer, date, boolean)
CREATE FUNCTION public.generate_installments(p_order uuid, p_count integer, p_every_days integer, p_first_due date, p_skip_sundays boolean DEFAULT false) RETURNS void
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
declare v_total numeric; v_each numeric; v_due date := p_first_due; k int;
begin
  if p_count < 1 or p_every_days < 1 then raise exception 'Parámetros inválidos'; end if;
  select coalesce(sum(line_total + round(line_total * tax_rate, 2)),0) into v_total
    from order_items where order_id = p_order;
  if v_total <= 0 then raise exception 'Agregue ítems antes de generar cuotas'; end if;
  delete from installments where order_id = p_order;
  v_each := trunc(v_total / p_count, 2);
  for k in 1..p_count loop
    if p_skip_sundays and extract(isodow from v_due) = 7 then v_due := v_due + 1; end if;
    insert into installments (order_id, number, due_date, amount)
    values (p_order, k, v_due,
            case when k = p_count then v_total - v_each * (p_count - 1) else v_each end);
    v_due := v_due + p_every_days;
  end loop;
end $$;

-- FUNCTION: guard_customer_credit()
CREATE FUNCTION public.guard_customer_credit() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if auth.uid() is null or is_branch_manager(new.branch_id) then return new; end if;
  if tg_op = 'INSERT' then
    if new.credit_limit > 0 then new.credit_status := 'pending_approval'; end if;
  elsif (new.credit_limit, new.credit_status) is distinct from (old.credit_limit, old.credit_status) then
    raise exception 'Solo supervisor u owner pueden cambiar el crédito del cliente';
  end if;
  return new;
end $$;

-- FUNCTION: installment_paid(uuid)
CREATE FUNCTION public.installment_paid(p_installment uuid) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce((select paid from installment_totals where installment_id = p_installment), 0);
$$;

-- FUNCTION: my_org_uses_credit()
CREATE FUNCTION public.my_org_uses_credit() RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(org_uses_credit((select org_id from profiles where id = auth.uid())), true);
$$;

-- FUNCTION: org_uses_credit(uuid)
CREATE FUNCTION public.org_uses_credit(p_org uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(o.uses_credit,
    case
      when exists (select 1 from org_modules m where m.org_id = o.id and m.enabled and m.module = 'field_collection') then true
      when o.onboarding->>'credit' = 'no' then false
      when o.onboarding->>'credit' = 'yes' then true
      when exists (select 1 from org_modules m where m.org_id = o.id and m.enabled and m.module = 'restaurant')
       and not exists (select 1 from org_modules m where m.org_id = o.id and m.enabled and m.module in ('retail', 'distribution')) then false
      else true
    end)
  from organizations o where o.id = p_org;
$$;

-- FUNCTION: owner_update_customer(uuid, text, text, text, text)
CREATE FUNCTION public.owner_update_customer(p_customer uuid, p_name text, p_phone text, p_address text, p_tax_id text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c customers%rowtype;
begin
  select * into c from customers where id = p_customer and deleted_at is null;
  if not found then raise exception 'CUSTOMER_NOT_FOUND'; end if;
  if not (is_org_owner(c.org_id) or (street_org(c.org_id) and is_org_manager(c.org_id) and org_delegate_can(c.org_id, 'customers.edit'))) then raise exception 'PERM_DENIED'; end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'Indique el nombre'; end if;
  update customers set name = trim(p_name), phone = nullif(trim(coalesce(p_phone, '')), ''),
         address = nullif(trim(coalesce(p_address, '')), ''), tax_id = nullif(trim(coalesce(p_tax_id, '')), '') where id = c.id;
end $$;

-- FUNCTION: owner_write_off_customer(uuid)
CREATE FUNCTION public.owner_write_off_customer(p_customer uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c customers%rowtype; r collection_routes%rowtype; v_debt numeric; v_orders integer;
begin
  select * into c from customers where id = p_customer and deleted_at is null;
  if not found then raise exception 'Sin permiso'; end if;
  select * into r from collection_routes where id = c.route_id and deleted_at is null;
  if not found or not is_org_owner(r.org_id) then raise exception 'LOAN_NO_PERMISSION'; end if;
  if not exists (
    select 1 from installments i join orders o on o.id = i.order_id
     where o.customer_id = c.id and o.status = 'confirmed' and o.approval_status in ('auto_approved','approved')
       and days_late(i.due_date, branch_today(o.branch_id)) >= 180
       and i.amount - installment_paid(i.id) > 0
  ) then raise exception 'WRITEOFF_TOO_EARLY'; end if;

  v_debt := customer_open_balance(c.id);
  select count(*) into v_orders from orders o where o.customer_id = c.id and o.status = 'confirmed';

  perform set_config('veltrix.loan_cancel', 'on', true);
  update orders set status = 'cancelled' where customer_id = c.id and status = 'confirmed';
  perform set_config('veltrix.loan_cancel', '', true);
  update loans set cancelled_at = now() where customer_id = c.id and cancelled_at is null;
  update customers set deleted_at = now() where id = c.id;

  insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
  values (r.org_id, r.branch_id, 'customers', c.id, 'write_off_customer', auth.uid(),
          jsonb_build_object('customer', c.name, 'route', r.name, 'debt_written_off', v_debt, 'credits', v_orders));
end $$;

-- FUNCTION: save_customer(uuid, uuid, text, text, text, text, numeric, text)
CREATE FUNCTION public.save_customer(p_id uuid, p_branch uuid, p_name text, p_tax_id text DEFAULT NULL::text, p_phone text DEFAULT NULL::text, p_address text DEFAULT NULL::text, p_credit_limit numeric DEFAULT 0, p_notes text DEFAULT NULL::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_id uuid; v_org uuid; v_company uuid;
begin
  select org_id, company_id into v_org, v_company from branches where id = p_branch and deleted_at is null;
  if v_org is null then raise exception 'Sucursal inexistente'; end if;
  if not can_handle_customers(p_branch) then raise exception 'Sin permiso'; end if;
  if not has_perm(case when p_id is null then 'customers.create' else 'customers.edit' end, p_branch) then raise exception 'Tu usuario no tiene permiso para crear o editar clientes'; end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'Indique el nombre'; end if;
  if p_credit_limit is null or p_credit_limit < 0 then raise exception 'Límite inválido'; end if;

  if p_id is null then
    insert into customers (branch_id, name, tax_id, phone, address, credit_limit, notes, created_by)
    values (p_branch, trim(p_name), nullif(trim(coalesce(p_tax_id, '')), ''), nullif(trim(coalesce(p_phone, '')), ''),
            nullif(trim(coalesce(p_address, '')), ''), round(p_credit_limit, 2), nullif(trim(coalesce(p_notes, '')), ''), auth.uid())
    returning id into v_id;
  else
    update customers
       set name = trim(p_name), tax_id = nullif(trim(coalesce(p_tax_id, '')), ''),
           phone = nullif(trim(coalesce(p_phone, '')), ''), address = nullif(trim(coalesce(p_address, '')), ''),
           notes = nullif(trim(coalesce(p_notes, '')), ''),
           credit_limit = case when is_branch_manager(branch_id) then round(p_credit_limit, 2) else credit_limit end
     where id = p_id and company_id = v_company and not is_walk_in and deleted_at is null
    returning id into v_id;
    if v_id is null then raise exception 'Cliente inexistente'; end if;
  end if;
  return v_id;
end $$;

-- FUNCTION: set_customer_credit_cap(uuid, numeric)
CREATE FUNCTION public.set_customer_credit_cap(p_customer uuid, p_cap numeric) RETURNS numeric
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c customers%rowtype;
begin
  select * into c from customers where id = p_customer and deleted_at is null;
  if not found then raise exception 'CUSTOMER_NOT_FOUND'; end if;
  if not street_org(c.org_id) or not org_delegate_can(c.org_id, 'loans.set_cap') then raise exception 'PERM_DENIED'; end if;
  update customers set credit_cap = case when p_cap is null or p_cap <= 0 then null else round(p_cap, 2) end where id = p_customer;
  return case when p_cap is null or p_cap <= 0 then null else round(p_cap, 2) end;
end $$;

-- FUNCTION: set_customer_files(uuid, text, text, boolean)
CREATE FUNCTION public.set_customer_files(p_customer uuid, p_doc_path text, p_photo_path text, p_consent boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c customers%rowtype;
begin
  select * into c from customers where id = p_customer and deleted_at is null;
  if not found or not can_handle_company_customers(c.company_id) then raise exception 'Sin permiso'; end if;
  if p_doc_path is not null then
    if not coalesce(p_consent, false) then raise exception 'Falta el consentimiento del cliente'; end if;
    if split_part(p_doc_path, '/', 2) <> c.id::text then raise exception 'Ruta inválida'; end if;
    update customers set doc_photo_path = p_doc_path, doc_consent_at = now() where id = c.id;
  end if;
  if p_photo_path is not null then
    if split_part(p_photo_path, '/', 2) <> c.id::text then raise exception 'Ruta inválida'; end if;
    update customers set photo_path = p_photo_path where id = c.id;
  end if;
end $$;

-- FUNCTION: set_org_credit(uuid, boolean)
CREATE FUNCTION public.set_org_credit(p_org uuid, p_on boolean) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_org_owner(p_org) then raise exception 'PERM_DENIED'; end if;
  if exists (select 1 from org_modules m where m.org_id = p_org and m.enabled and m.module = 'field_collection') then
    raise exception 'PERM_DENIED';
  end if;
  update organizations set uses_credit = p_on, updated_at = now() where id = p_org;
  return p_on;
end $$;

-- FUNCTION: walk_in_customer(uuid)
CREATE FUNCTION public.walk_in_customer(p_branch uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_id uuid;
begin
  if not is_branch_member(p_branch) then raise exception 'Sin acceso a esta sucursal'; end if;
  select id into v_id from customers where branch_id = p_branch and is_walk_in;
  if v_id is null then
    insert into customers (branch_id, name, is_walk_in) values (p_branch, 'Consumidor final', true)
    returning id into v_id;
  end if;
  return v_id;
end $$;

-- ======================================================================
-- Triggers
-- ======================================================================

-- TRIGGER: customers cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.customers FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: installments cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.installments FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: customers customers_audit
CREATE TRIGGER customers_audit AFTER INSERT OR DELETE OR UPDATE ON public.customers FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: customers customers_credit
CREATE TRIGGER customers_credit BEFORE INSERT OR UPDATE ON public.customers FOR EACH ROW EXECUTE FUNCTION public.guard_customer_credit();

-- TRIGGER: customers customers_notice_route
CREATE TRIGGER customers_notice_route AFTER UPDATE OF route_id ON public.customers FOR EACH ROW EXECUTE FUNCTION public.trg_notice_customer_route();

-- TRIGGER: customers customers_scope
CREATE TRIGGER customers_scope BEFORE INSERT OR UPDATE OF branch_id ON public.customers FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_branch();

-- TRIGGER: customers customers_updated_at
CREATE TRIGGER customers_updated_at BEFORE UPDATE ON public.customers FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- TRIGGER: installments installments_audit
CREATE TRIGGER installments_audit AFTER INSERT OR DELETE OR UPDATE ON public.installments FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: installments installments_draft
CREATE TRIGGER installments_draft BEFORE INSERT OR DELETE OR UPDATE ON public.installments FOR EACH ROW EXECUTE FUNCTION public.guard_draft_children();

-- TRIGGER: installments installments_scope
CREATE TRIGGER installments_scope BEFORE INSERT ON public.installments FOR EACH ROW EXECUTE FUNCTION public.fill_scope_from_order();

-- TRIGGER: customers notice_customer
CREATE TRIGGER notice_customer AFTER UPDATE OF deleted_at, name, phone, address, tax_id, credit_cap ON public.customers FOR EACH ROW EXECUTE FUNCTION public.trg_notice_customer();

-- ======================================================================
-- Seguridad por fila (RLS)
-- ======================================================================

-- ROW SECURITY: customers
ALTER TABLE public.customers ENABLE ROW LEVEL SECURITY;

-- POLICY: customers customers_insert
CREATE POLICY customers_insert ON public.customers FOR INSERT TO authenticated WITH CHECK ((public.has_branch_role(branch_id, '{supervisor,vendor,technician}'::public.app_role[]) OR public.is_branch_manager(branch_id)));

-- POLICY: customers customers_read
CREATE POLICY customers_read ON public.customers FOR SELECT USING ((public.org_reader(org_id) OR public.branch_reader(branch_id) OR public.has_branch_role(branch_id, '{vendor,technician}'::public.app_role[]) OR public.can_work_shop(branch_id) OR public.collector_sees_customer(id) OR (is_walk_in AND public.is_branch_member(branch_id)) OR ((NOT is_walk_in) AND public.can_read_company_customers(company_id))));

-- POLICY: customers customers_update
CREATE POLICY customers_update ON public.customers FOR UPDATE USING ((public.has_branch_role(branch_id, '{supervisor,vendor,technician}'::public.app_role[]) OR public.is_branch_manager(branch_id) OR public.can_work_shop(branch_id))) WITH CHECK ((public.has_branch_role(branch_id, '{supervisor,vendor,technician}'::public.app_role[]) OR public.is_branch_manager(branch_id) OR public.can_work_shop(branch_id)));

-- POLICY: installments inst_read
CREATE POLICY inst_read ON public.installments FOR SELECT TO authenticated USING (((EXISTS ( SELECT 1
   FROM public.orders o
  WHERE (o.id = installments.order_id))) OR public.collector_sees_installment(id) OR public.can_edit_order(order_id)));

-- POLICY: installments inst_write_del
CREATE POLICY inst_write_del ON public.installments FOR DELETE TO authenticated USING (public.can_edit_order(order_id));

-- POLICY: installments inst_write_ins
CREATE POLICY inst_write_ins ON public.installments FOR INSERT TO authenticated WITH CHECK (public.can_edit_order(order_id));

-- POLICY: installments inst_write_upd
CREATE POLICY inst_write_upd ON public.installments FOR UPDATE TO authenticated USING (public.can_edit_order(order_id)) WITH CHECK (public.can_edit_order(order_id));

-- ROW SECURITY: installment_totals
ALTER TABLE public.installment_totals ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: installments
ALTER TABLE public.installments ENABLE ROW LEVEL SECURITY;

-- ======================================================================
-- Permisos (GRANT/REVOKE)
-- ======================================================================

-- ACL: FUNCTION can_access_customer_file(p_name text)
REVOKE ALL ON FUNCTION public.can_access_customer_file(p_name text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_access_customer_file(p_name text) TO authenticated;
GRANT ALL ON FUNCTION public.can_access_customer_file(p_name text) TO service_role;

-- ACL: FUNCTION can_handle_customers(p_branch uuid)
REVOKE ALL ON FUNCTION public.can_handle_customers(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_handle_customers(p_branch uuid) TO service_role;

-- ACL: FUNCTION can_read_customers(p_branch uuid)
REVOKE ALL ON FUNCTION public.can_read_customers(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_read_customers(p_branch uuid) TO service_role;

-- ACL: FUNCTION can_upload_customer_file(p_name text)
REVOKE ALL ON FUNCTION public.can_upload_customer_file(p_name text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_upload_customer_file(p_name text) TO authenticated;
GRANT ALL ON FUNCTION public.can_upload_customer_file(p_name text) TO service_role;

-- ACL: FUNCTION create_credit_sale(p_branch uuid, p_customer uuid, p_items jsonb, p_count integer, p_every_days integer, p_first_due date, p_notes text, p_type public.order_type)
REVOKE ALL ON FUNCTION public.create_credit_sale(p_branch uuid, p_customer uuid, p_items jsonb, p_count integer, p_every_days integer, p_first_due date, p_notes text, p_type public.order_type) FROM PUBLIC;
GRANT ALL ON FUNCTION public.create_credit_sale(p_branch uuid, p_customer uuid, p_items jsonb, p_count integer, p_every_days integer, p_first_due date, p_notes text, p_type public.order_type) TO authenticated;
GRANT ALL ON FUNCTION public.create_credit_sale(p_branch uuid, p_customer uuid, p_items jsonb, p_count integer, p_every_days integer, p_first_due date, p_notes text, p_type public.order_type) TO service_role;

-- ACL: FUNCTION credit_abonos(p_order uuid)
REVOKE ALL ON FUNCTION public.credit_abonos(p_order uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.credit_abonos(p_order uuid) TO authenticated;
GRANT ALL ON FUNCTION public.credit_abonos(p_order uuid) TO service_role;

-- ACL: FUNCTION credit_approvals()
REVOKE ALL ON FUNCTION public.credit_approvals() FROM PUBLIC;
GRANT ALL ON FUNCTION public.credit_approvals() TO authenticated;
GRANT ALL ON FUNCTION public.credit_approvals() TO service_role;

-- ACL: FUNCTION cust_name(p uuid)
REVOKE ALL ON FUNCTION public.cust_name(p uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.cust_name(p uuid) TO service_role;

-- ACL: FUNCTION customer_by_phone(p_branch uuid, p_name text, p_phone text, p_address text)
REVOKE ALL ON FUNCTION public.customer_by_phone(p_branch uuid, p_name text, p_phone text, p_address text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.customer_by_phone(p_branch uuid, p_name text, p_phone text, p_address text) TO service_role;

-- ACL: FUNCTION customer_credit_cards(p_customer uuid)
REVOKE ALL ON FUNCTION public.customer_credit_cards(p_customer uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.customer_credit_cards(p_customer uuid) TO service_role;

-- ACL: FUNCTION customer_detail(p_customer uuid)
REVOKE ALL ON FUNCTION public.customer_detail(p_customer uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.customer_detail(p_customer uuid) TO authenticated;
GRANT ALL ON FUNCTION public.customer_detail(p_customer uuid) TO service_role;

-- ACL: FUNCTION customer_open_balance(p_customer uuid)
REVOKE ALL ON FUNCTION public.customer_open_balance(p_customer uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.customer_open_balance(p_customer uuid) TO service_role;

-- ACL: FUNCTION customer_overdue(p_customer uuid)
REVOKE ALL ON FUNCTION public.customer_overdue(p_customer uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.customer_overdue(p_customer uuid) TO service_role;

-- ACL: FUNCTION customer_rating(p_customer uuid)
REVOKE ALL ON FUNCTION public.customer_rating(p_customer uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.customer_rating(p_customer uuid) TO service_role;

-- ACL: FUNCTION customers_list(p_branch uuid, p_search text)
REVOKE ALL ON FUNCTION public.customers_list(p_branch uuid, p_search text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.customers_list(p_branch uuid, p_search text) TO authenticated;
GRANT ALL ON FUNCTION public.customers_list(p_branch uuid, p_search text) TO service_role;

-- ACL: FUNCTION decide_credit(p_order uuid, p_approve boolean, p_reason text)
REVOKE ALL ON FUNCTION public.decide_credit(p_order uuid, p_approve boolean, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.decide_credit(p_order uuid, p_approve boolean, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION public.decide_credit(p_order uuid, p_approve boolean, p_reason text) TO service_role;

-- ACL: FUNCTION decide_customer_credit(p_customer uuid, p_approve boolean)
REVOKE ALL ON FUNCTION public.decide_customer_credit(p_customer uuid, p_approve boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.decide_customer_credit(p_customer uuid, p_approve boolean) TO authenticated;
GRANT ALL ON FUNCTION public.decide_customer_credit(p_customer uuid, p_approve boolean) TO service_role;

-- ACL: FUNCTION generate_installments(p_order uuid, p_count integer, p_every_days integer, p_first_due date, p_skip_sundays boolean)
REVOKE ALL ON FUNCTION public.generate_installments(p_order uuid, p_count integer, p_every_days integer, p_first_due date, p_skip_sundays boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.generate_installments(p_order uuid, p_count integer, p_every_days integer, p_first_due date, p_skip_sundays boolean) TO authenticated;
GRANT ALL ON FUNCTION public.generate_installments(p_order uuid, p_count integer, p_every_days integer, p_first_due date, p_skip_sundays boolean) TO service_role;

-- ACL: FUNCTION guard_customer_credit()
REVOKE ALL ON FUNCTION public.guard_customer_credit() FROM PUBLIC;
GRANT ALL ON FUNCTION public.guard_customer_credit() TO service_role;

-- ACL: FUNCTION installment_paid(p_installment uuid)
REVOKE ALL ON FUNCTION public.installment_paid(p_installment uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.installment_paid(p_installment uuid) TO service_role;

-- ACL: FUNCTION my_org_uses_credit()
REVOKE ALL ON FUNCTION public.my_org_uses_credit() FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_org_uses_credit() TO authenticated;
GRANT ALL ON FUNCTION public.my_org_uses_credit() TO service_role;

-- ACL: FUNCTION org_uses_credit(p_org uuid)
REVOKE ALL ON FUNCTION public.org_uses_credit(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.org_uses_credit(p_org uuid) TO service_role;

-- ACL: FUNCTION owner_update_customer(p_customer uuid, p_name text, p_phone text, p_address text, p_tax_id text)
REVOKE ALL ON FUNCTION public.owner_update_customer(p_customer uuid, p_name text, p_phone text, p_address text, p_tax_id text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.owner_update_customer(p_customer uuid, p_name text, p_phone text, p_address text, p_tax_id text) TO authenticated;
GRANT ALL ON FUNCTION public.owner_update_customer(p_customer uuid, p_name text, p_phone text, p_address text, p_tax_id text) TO service_role;

-- ACL: FUNCTION owner_write_off_customer(p_customer uuid)
REVOKE ALL ON FUNCTION public.owner_write_off_customer(p_customer uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.owner_write_off_customer(p_customer uuid) TO authenticated;
GRANT ALL ON FUNCTION public.owner_write_off_customer(p_customer uuid) TO service_role;

-- ACL: FUNCTION save_customer(p_id uuid, p_branch uuid, p_name text, p_tax_id text, p_phone text, p_address text, p_credit_limit numeric, p_notes text)
REVOKE ALL ON FUNCTION public.save_customer(p_id uuid, p_branch uuid, p_name text, p_tax_id text, p_phone text, p_address text, p_credit_limit numeric, p_notes text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.save_customer(p_id uuid, p_branch uuid, p_name text, p_tax_id text, p_phone text, p_address text, p_credit_limit numeric, p_notes text) TO authenticated;
GRANT ALL ON FUNCTION public.save_customer(p_id uuid, p_branch uuid, p_name text, p_tax_id text, p_phone text, p_address text, p_credit_limit numeric, p_notes text) TO service_role;

-- ACL: FUNCTION set_customer_credit_cap(p_customer uuid, p_cap numeric)
REVOKE ALL ON FUNCTION public.set_customer_credit_cap(p_customer uuid, p_cap numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_customer_credit_cap(p_customer uuid, p_cap numeric) TO authenticated;
GRANT ALL ON FUNCTION public.set_customer_credit_cap(p_customer uuid, p_cap numeric) TO service_role;

-- ACL: FUNCTION set_customer_files(p_customer uuid, p_doc_path text, p_photo_path text, p_consent boolean)
REVOKE ALL ON FUNCTION public.set_customer_files(p_customer uuid, p_doc_path text, p_photo_path text, p_consent boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_customer_files(p_customer uuid, p_doc_path text, p_photo_path text, p_consent boolean) TO authenticated;
GRANT ALL ON FUNCTION public.set_customer_files(p_customer uuid, p_doc_path text, p_photo_path text, p_consent boolean) TO service_role;

-- ACL: FUNCTION set_org_credit(p_org uuid, p_on boolean)
REVOKE ALL ON FUNCTION public.set_org_credit(p_org uuid, p_on boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_org_credit(p_org uuid, p_on boolean) TO authenticated;
GRANT ALL ON FUNCTION public.set_org_credit(p_org uuid, p_on boolean) TO service_role;

-- ACL: FUNCTION walk_in_customer(p_branch uuid)
REVOKE ALL ON FUNCTION public.walk_in_customer(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.walk_in_customer(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.walk_in_customer(p_branch uuid) TO service_role;

-- ACL: SEQUENCE customer_sup_ratings_id_seq
GRANT ALL ON SEQUENCE public.customer_sup_ratings_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.customer_sup_ratings_id_seq TO service_role;

-- ACL: TABLE customers
GRANT ALL ON TABLE public.customers TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.customers TO authenticated;

-- ACL: TABLE installment_totals
GRANT ALL ON TABLE public.installment_totals TO authenticated;
GRANT ALL ON TABLE public.installment_totals TO service_role;

-- ACL: TABLE installments
GRANT ALL ON TABLE public.installments TO service_role;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.installments TO authenticated;
