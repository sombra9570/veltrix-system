-- Tienda virtual y menú público
-- Generado desde la base de datos real por scripts/schema/dividir.py. No editar a mano:
-- los cambios se hacen con una migración nueva en supabase/migrations/.

-- ======================================================================
-- Tablas
-- ======================================================================

-- TABLE: store_headings
CREATE TABLE public.store_headings (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    level smallint DEFAULT 1 NOT NULL,
    text text NOT NULL,
    "position" integer DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    deleted_at timestamp with time zone,
    bg text,
    CONSTRAINT store_headings_bg_check CHECK (((bg IS NULL) OR (bg ~ '^#[0-9a-fA-F]{6}(,#[0-9a-fA-F]{6})?$'::text) OR (bg ~ '^img:[0-9a-f-]{36}/[0-9a-f-]{36}/[A-Za-z0-9._-]{1,120}$'::text))),
    CONSTRAINT store_headings_level_check CHECK ((level = ANY (ARRAY[0, 1, 2]))),
    CONSTRAINT store_headings_text_check CHECK (((length(TRIM(BOTH FROM text)) >= 1) AND (length(TRIM(BOTH FROM text)) <= 80)))
);

-- TABLE: store_order_messages
CREATE TABLE public.store_order_messages (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    request_id uuid NOT NULL,
    org_id uuid NOT NULL,
    from_customer boolean NOT NULL,
    sender_id uuid,
    body text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT store_order_messages_body_check CHECK (((char_length(body) >= 1) AND (char_length(body) <= 500)))
);

-- TABLE: stores
CREATE TABLE public.stores (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    slug text NOT NULL,
    name text NOT NULL,
    description text,
    whatsapp text,
    logo_path text,
    is_published boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    own_qr_path text,
    theme text DEFAULT 'ocean'::text NOT NULL,
    admin_bg text DEFAULT 'none'::text NOT NULL,
    address text,
    map_url text,
    page_bg text,
    carta_mode text DEFAULT 'book'::text NOT NULL,
    CONSTRAINT stores_admin_bg_check CHECK ((admin_bg ~ '^([a-z]{2,12}|#[0-9a-fA-F]{6})$'::text)),
    CONSTRAINT stores_carta_mode_check CHECK ((carta_mode = ANY (ARRAY['book'::text, 'scroll'::text]))),
    CONSTRAINT stores_page_bg_check CHECK (((page_bg IS NULL) OR (page_bg ~ '^#[0-9a-fA-F]{6}(,#[0-9a-fA-F]{6})?$'::text) OR (page_bg ~ '^img:[0-9a-f-]{36}/[0-9a-f-]{36}/[A-Za-z0-9._-]{1,120}$'::text))),
    CONSTRAINT stores_slug_check CHECK ((slug ~ '^[a-z0-9](?:[a-z0-9-]{1,38})[a-z0-9]$'::text)),
    CONSTRAINT stores_theme_check CHECK ((theme ~ '^([a-z]{2,12}|#[0-9a-fA-F]{6})$'::text))
);

-- ======================================================================
-- Restricciones e índices
-- ======================================================================

-- CONSTRAINT: store_headings store_headings_pkey
ALTER TABLE ONLY public.store_headings
    ADD CONSTRAINT store_headings_pkey PRIMARY KEY (id);

-- CONSTRAINT: store_order_messages store_order_messages_pkey
ALTER TABLE ONLY public.store_order_messages
    ADD CONSTRAINT store_order_messages_pkey PRIMARY KEY (id);

-- CONSTRAINT: stores stores_company_id_key
ALTER TABLE ONLY public.stores
    ADD CONSTRAINT stores_company_id_key UNIQUE (company_id);

-- CONSTRAINT: stores stores_pkey
ALTER TABLE ONLY public.stores
    ADD CONSTRAINT stores_pkey PRIMARY KEY (id);

-- CONSTRAINT: stores stores_slug_key
ALTER TABLE ONLY public.stores
    ADD CONSTRAINT stores_slug_key UNIQUE (slug);

-- INDEX: fk_store_order_messages_sender_id
CREATE INDEX fk_store_order_messages_sender_id ON public.store_order_messages USING btree (sender_id);

-- INDEX: fk_stores_org_id
CREATE INDEX fk_stores_org_id ON public.stores USING btree (org_id);

-- INDEX: fk_stores_org_id_company_id_branch_id
CREATE INDEX fk_stores_org_id_company_id_branch_id ON public.stores USING btree (org_id, company_id, branch_id);

-- INDEX: store_headings_company_idx
CREATE INDEX store_headings_company_idx ON public.store_headings USING btree (company_id, "position") WHERE (deleted_at IS NULL);

-- INDEX: store_headings_org_idx
CREATE INDEX store_headings_org_idx ON public.store_headings USING btree (org_id);

-- INDEX: store_order_messages_req_idx
CREATE INDEX store_order_messages_req_idx ON public.store_order_messages USING btree (request_id, created_at);

-- FK CONSTRAINT: store_headings store_headings_company_id_fkey
ALTER TABLE ONLY public.store_headings
    ADD CONSTRAINT store_headings_company_id_fkey FOREIGN KEY (company_id) REFERENCES public.companies(id);

-- FK CONSTRAINT: store_headings store_headings_org_id_fkey
ALTER TABLE ONLY public.store_headings
    ADD CONSTRAINT store_headings_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id);

-- FK CONSTRAINT: store_order_messages store_order_messages_request_id_fkey
ALTER TABLE ONLY public.store_order_messages
    ADD CONSTRAINT store_order_messages_request_id_fkey FOREIGN KEY (request_id) REFERENCES public.delivery_requests(id) ON DELETE CASCADE;

-- FK CONSTRAINT: store_order_messages store_order_messages_sender_id_fkey
ALTER TABLE ONLY public.store_order_messages
    ADD CONSTRAINT store_order_messages_sender_id_fkey FOREIGN KEY (sender_id) REFERENCES auth.users(id);

-- FK CONSTRAINT: stores stores_org_id_company_id_branch_id_fkey
ALTER TABLE ONLY public.stores
    ADD CONSTRAINT stores_org_id_company_id_branch_id_fkey FOREIGN KEY (org_id, company_id, branch_id) REFERENCES public.branches(org_id, company_id, id);

-- FK CONSTRAINT: stores stores_org_id_fkey
ALTER TABLE ONLY public.stores
    ADD CONSTRAINT stores_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id);

-- ======================================================================
-- Funciones
-- ======================================================================

-- FUNCTION: _store_order_staff_ok(uuid)
CREATE FUNCTION public._store_order_staff_ok(p_request uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (select 1 from delivery_requests r join branches b on b.id = r.branch_id
                  where r.id = p_request and (r.assigned_to = auth.uid() or store_perm('store.orders', b.company_id) or store_perm('store.assign', b.company_id)));
$$;

-- FUNCTION: can_write_store_file(text)
CREATE FUNCTION public.can_write_store_file(p_name text) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (select 1 from companies c
                  where c.id::text = split_part(p_name, '/', 2) and c.org_id::text = split_part(p_name, '/', 1) and c.deleted_at is null
                    and (store_perm('store.photo', c.id) or store_perm('store.edit_info', c.id)));
$$;

-- FUNCTION: move_store_heading(uuid, integer)
CREATE FUNCTION public.move_store_heading(p_id uuid, p_dir integer) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare h store_headings%rowtype; o store_headings%rowtype;
begin
  select * into h from store_headings where id = p_id and deleted_at is null;
  if not found or not store_perm('store.publish', h.company_id) then raise exception 'PERM_DENIED'; end if;
  update store_headings s set position = x.rn from (
    select id, row_number() over (order by position, created_at) - 1 as rn from store_headings where company_id = h.company_id and deleted_at is null) x
   where s.id = x.id;
  select * into h from store_headings where id = p_id;
  select * into o from store_headings where company_id = h.company_id and deleted_at is null
     and position = h.position + case when p_dir < 0 then -1 else 1 end;
  if not found then return; end if;
  update store_headings set position = o.position where id = h.id;
  update store_headings set position = h.position where id = o.id;
end $$;

-- FUNCTION: move_store_section(uuid, integer)
CREATE FUNCTION public.move_store_section(p_id uuid, p_dir integer) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c product_categories%rowtype; o product_categories%rowtype;
begin
  select * into c from product_categories where id = p_id and deleted_at is null;
  if not found or not store_perm('store.publish', c.company_id) then raise exception 'PERM_DENIED'; end if;
  update product_categories x set position = r.rn from (
    select id, row_number() over (order by position, name) - 1 rn from product_categories where company_id = c.company_id and deleted_at is null) r
   where x.id = r.id;
  select * into c from product_categories where id = p_id;
  select * into o from product_categories x
   where x.company_id = c.company_id and x.deleted_at is null and x.id <> c.id
     and exists (select 1 from products p where p.category_id = x.id and p.in_store and p.is_active and p.deleted_at is null)
     and case when p_dir < 0 then x.position < c.position else x.position > c.position end
   order by case when p_dir < 0 then -x.position else x.position end
   limit 1;
  if found then
    update product_categories set position = c.position where id = o.id;
    update product_categories set position = o.position where id = c.id;
  end if;
end $$;

-- FUNCTION: my_store_access(uuid)
CREATE FUNCTION public.my_store_access(p_company uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select store_perm('store.photo', p_company) or store_perm('store.publish', p_company) or store_perm('store.edit_info', p_company)
      or store_perm('store.orders', p_company) or store_perm('store.assign', p_company)
      or exists (select 1 from delivery_requests r join branches b on b.id = r.branch_id
                  where b.company_id = p_company and r.assigned_to = auth.uid() and r.fulfilled_at is null and r.status = 'accepted');
$$;

-- FUNCTION: my_store_orders_alert()
CREATE FUNCTION public.my_store_orders_alert() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c record; v_pending int := 0; v_assigned int := 0; v_waiting int := 0; v_first uuid; v_eligible boolean := false; v_hot uuid;
        p int; a int; w int; v_all boolean;
begin
  for c in select co.id from companies co
            where co.deleted_at is null and co.org_id in (select m.org_id from memberships m where m.user_id = auth.uid() and m.is_active and m.deleted_at is null)
  loop
    if not my_store_access(c.id) then continue; end if;
    v_eligible := true; v_first := coalesce(v_first, c.id);
    v_all := store_perm('store.orders', c.id) or store_perm('store.assign', c.id);
    select count(*) filter (where v_all and r.status = 'pending'),
           count(*) filter (where r.status = 'accepted' and r.fulfilled_at is null and r.assigned_to = auth.uid()),
           count(*) filter (where r.status in ('pending','accepted') and r.fulfilled_at is null and (v_all or r.assigned_to = auth.uid())
                             and coalesce((select m.from_customer from store_order_messages m where m.request_id = r.id order by m.created_at desc limit 1), false))
      into p, a, w
      from delivery_requests r join branches b on b.id = r.branch_id where b.company_id = c.id;
    v_pending := v_pending + coalesce(p, 0); v_assigned := v_assigned + coalesce(a, 0); v_waiting := v_waiting + coalesce(w, 0);
    if coalesce(p, 0) + coalesce(a, 0) + coalesce(w, 0) > 0 and v_hot is null then v_hot := c.id; end if;
  end loop;
  return jsonb_build_object('eligible', v_eligible, 'pending', v_pending, 'assigned', v_assigned, 'waiting', v_waiting,
                            'total', v_pending + v_assigned + v_waiting, 'company_id', coalesce(v_hot, v_first));
end $$;

-- FUNCTION: public_order_chat(uuid)
CREATE FUNCTION public.public_order_chat(p_request uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r delivery_requests%rowtype; s stores%rowtype;
begin
  select * into r from delivery_requests where id = p_request;
  if not found then return null; end if;
  select st.* into s from stores st join branches b on b.company_id = st.company_id where b.id = r.branch_id limit 1;
  return jsonb_build_object(
    'open', (r.status in ('pending','accepted') and r.fulfilled_at is null and r.created_at > now() - interval '7 days'),
    'contact_pref', r.contact_pref, 'store_name', s.name, 'store_whatsapp', s.whatsapp,
    'messages', (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'mine', m.from_customer, 'body', m.body, 'at', m.created_at) order by m.created_at), '[]'::jsonb)
                   from store_order_messages m where m.request_id = r.id));
end $$;

-- FUNCTION: public_order_say(uuid, text)
CREATE FUNCTION public.public_order_say(p_request uuid, p_body text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r delivery_requests%rowtype; v_body text := left(trim(coalesce(p_body, '')), 500);
begin
  select * into r from delivery_requests where id = p_request;
  if not found then raise exception 'REQUEST_NOT_FOUND'; end if;
  if v_body = '' then raise exception 'DATA_INVALID'; end if;
  if not (r.status in ('pending','accepted') and r.fulfilled_at is null and r.created_at > now() - interval '7 days') then raise exception 'CHAT_CLOSED'; end if;
  if (select count(*) from store_order_messages where request_id = r.id and from_customer) >= 40
     or (select count(*) from store_order_messages where request_id = r.id and from_customer and created_at > now() - interval '1 minute') >= 6 then
    raise exception 'TOO_MANY_REQUESTS';
  end if;
  insert into store_order_messages (request_id, org_id, from_customer, body) values (r.id, r.org_id, true, v_body);
end $$;

-- FUNCTION: public_order_set_contact(uuid, text)
CREATE FUNCTION public.public_order_set_contact(p_request uuid, p_pref text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if p_pref not in ('chat','whatsapp') then raise exception 'DATA_INVALID'; end if;
  update delivery_requests set contact_pref = p_pref where id = p_request and status in ('pending','accepted') and fulfilled_at is null;
end $$;

-- FUNCTION: public_store(text)
CREATE FUNCTION public.public_store(p_slug text) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare s stores%rowtype; v_wh uuid; v_cur char(3);
begin
  select * into s from stores where slug = lower(trim(p_slug)) and is_published;
  if not found then return null; end if;
  if not org_writable(s.org_id) then return null; end if;
  v_wh := default_warehouse(s.branch_id);
  select base_currency into v_cur from companies where id = s.company_id;
  return jsonb_build_object(
    'slug', s.slug, 'name', s.name, 'description', s.description, 'whatsapp', s.whatsapp,
    'logo', s.logo_path, 'theme', s.theme, 'page_bg', s.page_bg, 'carta_mode', s.carta_mode, 'address', s.address, 'map_url', s.map_url, 'currency', v_cur,
    'country', (select country_code from companies where id = s.company_id),
    'delivery', coalesce((select delivery_enabled from branches where id = s.branch_id), false),
    'room_service', coalesce(org_service(s.org_id, 'room_service'), false),
    'zones', case when coalesce((select delivery_enabled from branches where id = s.branch_id), false) then
               (select coalesce(jsonb_agg(jsonb_build_object('id', z.id, 'name', z.name, 'fee', z.fee, 'free_over', z.free_over, 'eta_min', z.eta_min) order by z.fee, z.name), '[]'::jsonb)
                  from delivery_zones z where z.branch_id = s.branch_id and z.is_active) else '[]'::jsonb end,
    'headings', case when store_uses_categories(s.company_id) then store_category_sections(s.company_id) else
                 (select coalesce(jsonb_agg(jsonb_build_object('id', h.id, 'level', h.level, 'text', h.text, 'bg', h.bg) order by h.position, h.created_at), '[]'::jsonb)
                   from store_headings h where h.company_id = s.company_id and h.deleted_at is null) end,
    'products', (select coalesce(jsonb_agg(jsonb_build_object(
                   'id', p.id, 'name', p.name, 'price', p.unit_price, 'type', p.product_type,
                   'description', p.store_description, 'photo', p.photo_path, 'unit', p.unit,
                   'model', p.model, 'size', p.size, 'color', p.color,
                   'left', portions_left(p.id, s.branch_id), 'heading', case when store_uses_categories(s.company_id) then p.category_id else p.store_heading_id end,
                   'available', coalesce(portions_left(p.id, s.branch_id), 1) > 0 and not p.sold_out and (not p.track_stock
                                or coalesce((select qty from stock_levels where warehouse_id = v_wh and product_id = p.id), 0) > 0))
                 order by coalesce(p.model, p.name), p.size, p.color), '[]'::jsonb)
                   from products p
                  where p.company_id = s.company_id and p.in_store and p.is_active and p.is_sellable and p.deleted_at is null
                    and p.photo_path is not null
                  limit 2000)
  );
end $$;

-- FUNCTION: public_store_pickup(text, jsonb, text, text, text, text, text, numeric, numeric, text, text, uuid)
CREATE FUNCTION public.public_store_pickup(p_slug text, p_items jsonb, p_name text, p_phone text, p_notes text, p_pay text, p_kind text DEFAULT 'pickup'::text, p_lat numeric DEFAULT NULL::numeric, p_lng numeric DEFAULT NULL::numeric, p_address text DEFAULT NULL::text, p_reference text DEFAULT NULL::text, p_zone uuid DEFAULT NULL::uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare z delivery_zones%rowtype; v_fee numeric := 0; s stores%rowtype; it jsonb; pr products%rowtype; v_qty numeric; v_clean jsonb := '[]'::jsonb; v_wh uuid; v_stock numeric;
        v_sub numeric := 0; v_phone text; v_id uuid; v_kind text := case when p_kind = 'delivery' then 'delivery' else 'pickup' end;
begin
  select * into s from stores where slug = lower(trim(p_slug)) and is_published;
  if not found or not org_writable(s.org_id) then raise exception 'STORE_INVALID'; end if;
  if v_kind = 'delivery' and not coalesce((select delivery_enabled from branches where id = s.branch_id), false) then raise exception 'DELIVERY_OFF'; end if;
  v_phone := regexp_replace(coalesce(p_phone, ''), '[^0-9+]', '', 'g');
  if length(v_phone) < 6 or length(v_phone) > 16 then raise exception 'PHONE_INVALID'; end if;
  if length(trim(coalesce(p_name, ''))) < 2 then raise exception 'DATA_INVALID'; end if;
  if v_kind = 'delivery' and length(trim(coalesce(p_address, ''))) < 5 and (p_lat is null or p_lng is null) then raise exception 'DATA_INVALID'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 or jsonb_array_length(p_items) > 40 then raise exception 'ITEMS_INVALID'; end if;
  if (select count(*) from delivery_requests where branch_id = s.branch_id and status = 'pending') >= 40
     or (select count(*) from delivery_requests where phone = v_phone and status = 'pending') >= 3
     or (select count(*) from delivery_requests where phone = v_phone and created_at > now() - interval '1 hour') >= 6 then
    raise exception 'TOO_MANY_REQUESTS';
  end if;
  v_wh := default_warehouse(s.branch_id);
  for it in select * from jsonb_array_elements(p_items) loop
    v_qty := (it->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 or v_qty > 30 or v_qty <> trunc(v_qty) then raise exception 'ITEMS_INVALID'; end if;
    select * into pr from products where id = (it->>'product_id')::uuid and company_id = s.company_id and in_store and is_active and is_sellable and deleted_at is null;
    if not found or pr.sold_out or coalesce(portions_left(pr.id, s.branch_id), v_qty::int) < v_qty then raise exception 'PRODUCT_UNAVAILABLE'; end if;
    if pr.track_stock then
      select coalesce(qty, 0) into v_stock from stock_levels where warehouse_id = v_wh and product_id = pr.id;
      if coalesce(v_stock, 0) < v_qty then raise exception 'PRODUCT_UNAVAILABLE'; end if;
    end if;
    v_sub := v_sub + pr.unit_price * v_qty;
    v_clean := v_clean || jsonb_build_array(jsonb_build_object('product_id', pr.id, 'qty', v_qty, 'notes', null));
  end loop;
  -- Zona de entrega: obligatoria si el negocio tiene zonas activas
  if v_kind = 'delivery' and exists (select 1 from delivery_zones where branch_id = s.branch_id and is_active) then
    select * into z from delivery_zones where id = p_zone and branch_id = s.branch_id and is_active;
    if not found then raise exception 'ZONE_REQUIRED'; end if;
    v_fee := case when z.free_over is not null and v_sub >= z.free_over then 0 else coalesce(z.fee, 0) end;
  end if;
  select id into v_id from delivery_requests where branch_id = s.branch_id and phone = v_phone and status = 'pending' and kind = v_kind
     and items = v_clean and created_at > now() - interval '3 minutes' order by created_at desc limit 1;
  if v_id is not null then return v_id; end if;
  insert into delivery_requests (org_id, branch_id, kind, zone_id, zone_name, items, customer_name, phone, address, reference, lat, lng, notes, pay_pref, subtotal, fee, eta_min)
  values (s.org_id, s.branch_id, v_kind, z.id, case when v_kind = 'pickup' then 'Recojo en tienda' else coalesce(z.name, case when org_service(s.org_id, 'room_service') then 'Servicio a la habitación' else 'Delivery' end) end, v_clean,
          left(trim(p_name), 60), v_phone,
          case when v_kind = 'pickup' then 'Recojo en tienda' else coalesce(nullif(left(trim(coalesce(p_address, '')), 200), ''), 'Ubicación en el mapa') end,
          nullif(left(trim(coalesce(p_reference, '')), 150), ''),
          case when p_lat between -90 and 90 then round(p_lat, 6) end, case when p_lng between -180 and 180 then round(p_lng, 6) end,
          nullif(left(trim(coalesce(p_notes, '')), 300), ''), case when p_pay = 'qr' then 'qr' else 'cash' end, round(v_sub, 2), round(v_fee, 2), z.eta_min)
  returning id into v_id;
  return v_id;
end $$;

-- FUNCTION: remove_store_heading(uuid)
CREATE FUNCTION public.remove_store_heading(p_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare h store_headings%rowtype;
begin
  select * into h from store_headings where id = p_id and deleted_at is null;
  if not found or not store_perm('store.publish', h.company_id) then raise exception 'PERM_DENIED'; end if;
  update products set store_heading_id = null where store_heading_id = h.id;
  update store_headings set deleted_at = now() where id = h.id;
end $$;

-- FUNCTION: save_store(uuid, text, text, text, text, uuid, boolean)
CREATE FUNCTION public.save_store(p_company uuid, p_slug text, p_name text, p_description text, p_whatsapp text, p_branch uuid, p_published boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_wa text := regexp_replace(coalesce(p_whatsapp, ''), '[^0-9]', '', 'g');
begin
  if not store_perm('store.edit_info', p_company) then raise exception 'PERM_DENIED'; end if;
  -- El enlace de la tienda no se cambia: ya quedó compartido en QR, redes y WhatsApp (p_slug se ignora)
  if coalesce(trim(p_name), '') = '' then raise exception 'Indique el nombre'; end if;
  if p_published and length(v_wa) < 8 then raise exception 'STORE_NEEDS_WHATSAPP'; end if;
  if not exists (select 1 from branches where id = p_branch and company_id = p_company and deleted_at is null) then raise exception 'Sucursal inválida'; end if;
  update stores set name = trim(p_name), description = nullif(trim(coalesce(p_description, '')), ''),
         whatsapp = nullif(v_wa, ''), branch_id = p_branch, is_published = coalesce(p_published, false), updated_at = now()
   where company_id = p_company;
  if not found then raise exception 'Tienda inexistente'; end if;
end $$;

-- FUNCTION: save_store_heading(uuid, uuid, integer, text)
CREATE FUNCTION public.save_store_heading(p_company uuid, p_id uuid, p_level integer, p_text text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_id uuid; v_org uuid;
begin
  if not store_perm('store.publish', p_company) then raise exception 'PERM_DENIED'; end if;
  if coalesce(trim(p_text), '') = '' or length(trim(p_text)) > 80 then raise exception 'HEADING_INVALID'; end if;
  if p_level not in (0, 1, 2) then raise exception 'HEADING_INVALID'; end if;
  select org_id into v_org from companies where id = p_company;
  if p_id is null then
    if (select count(*) from store_headings where company_id = p_company and deleted_at is null) >= 60 then raise exception 'HEADING_LIMIT'; end if;
    insert into store_headings (org_id, company_id, level, text, position)
    values (v_org, p_company, p_level, trim(p_text),
            coalesce((select max(position) + 1 from store_headings where company_id = p_company and deleted_at is null), 0))
    returning id into v_id;
  else
    update store_headings set level = p_level, text = trim(p_text) where id = p_id and company_id = p_company and deleted_at is null
    returning id into v_id;
    if v_id is null then raise exception 'HEADING_INVALID'; end if;
  end if;
  return v_id;
end $$;

-- FUNCTION: set_product_heading(uuid, uuid)
CREATE FUNCTION public.set_product_heading(p_product uuid, p_heading uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_company uuid;
begin
  select company_id into v_company from products where id = p_product and deleted_at is null;
  if v_company is null or not store_perm('store.publish', v_company) then raise exception 'PERM_DENIED'; end if;
  if p_heading is not null and not exists (select 1 from store_headings where id = p_heading and company_id = v_company and deleted_at is null) then
    raise exception 'HEADING_INVALID';
  end if;
  update products set store_heading_id = p_heading where id = p_product;
end $$;

-- FUNCTION: set_product_store(uuid, boolean, text)
CREATE FUNCTION public.set_product_store(p_product uuid, p_in_store boolean, p_description text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare pr products%rowtype; v_max int; v_used int; v_photo text;
begin
  select * into pr from products where id = p_product and deleted_at is null;
  if not found or not store_perm('store.publish', pr.company_id) then raise exception 'PERM_DENIED'; end if;
  if p_in_store and not pr.in_store then
    v_photo := pr.photo_path;
    if v_photo is null and pr.model is not null then
      select photo_path into v_photo from products where company_id = pr.company_id and model = pr.model and deleted_at is null and photo_path is not null limit 1;
    end if;
    if v_photo is null then raise exception 'STORE_PHOTO_REQUIRED: sube la foto del producto antes de publicarlo en la tienda'; end if;
    select p.max_store_products into v_max from organizations o join plans p on p.id = o.plan_id where o.id = pr.org_id;
    select count(distinct coalesce(model, id::text)) into v_used from products where org_id = pr.org_id and in_store and deleted_at is null;
    if v_max is not null and v_used >= v_max then raise exception 'PLAN_LIMIT_STORE: tu plan permite % productos en la tienda', v_max; end if;
  end if;
  if pr.model is not null then
    update products set in_store = p_in_store, photo_path = coalesce(photo_path, v_photo),
           store_description = nullif(left(trim(coalesce(p_description, store_description, '')), 600), '')
     where company_id = pr.company_id and model = pr.model and deleted_at is null;
  else
    update products set in_store = p_in_store, store_description = nullif(left(trim(coalesce(p_description, store_description, '')), 600), '') where id = pr.id;
  end if;
end $$;

-- FUNCTION: set_store_carta_mode(uuid, text)
CREATE FUNCTION public.set_store_carta_mode(p_company uuid, p_mode text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not store_perm('store.edit_info', p_company) then raise exception 'PERM_DENIED'; end if;
  if p_mode not in ('book', 'scroll') then raise exception 'Valor inválido'; end if;
  update stores set carta_mode = p_mode, updated_at = now() where company_id = p_company;
  if not found then raise exception 'Tienda inexistente'; end if;
end $$;

-- FUNCTION: set_store_heading_bg(uuid, text)
CREATE FUNCTION public.set_store_heading_bg(p_id uuid, p_bg text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare h store_headings%rowtype; c product_categories%rowtype; v text := nullif(trim(coalesce(p_bg, '')), '');
begin
  select * into h from store_headings where id = p_id and deleted_at is null;
  if found then
    if not store_perm('store.publish', h.company_id) then raise exception 'PERM_DENIED'; end if;
    if h.level <> 0 then raise exception 'HEADING_INVALID'; end if;
    if v like 'img:%' and v not like 'img:' || h.org_id || '/' || h.company_id || '/%' then raise exception 'HEADING_INVALID'; end if;
    update store_headings set bg = v where id = h.id;
    return;
  end if;
  select * into c from product_categories where id = p_id and deleted_at is null;
  if not found or not store_perm('store.publish', c.company_id) then raise exception 'PERM_DENIED'; end if;
  if v like 'img:%' and v not like 'img:' || c.org_id || '/' || c.company_id || '/%' then raise exception 'HEADING_INVALID'; end if;
  update product_categories set bg = v where id = c.id;
exception when check_violation then raise exception 'HEADING_INVALID';
end $$;

-- FUNCTION: set_store_location(uuid, text, text)
CREATE FUNCTION public.set_store_location(p_company uuid, p_address text, p_url text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_url text := nullif(left(trim(coalesce(p_url, '')), 400), '');
begin
  if not store_perm('store.edit_info', p_company) then raise exception 'PERM_DENIED'; end if;
  if v_url is not null and v_url !~* '^https://' then raise exception 'Valor inválido'; end if;
  update stores set address = nullif(left(trim(coalesce(p_address, '')), 200), ''), map_url = v_url, updated_at = now() where company_id = p_company;
  if not found then raise exception 'Tienda inexistente'; end if;
end $$;

-- FUNCTION: set_store_logo(uuid, text)
CREATE FUNCTION public.set_store_logo(p_company uuid, p_path text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not store_perm('store.edit_info', p_company) then raise exception 'PERM_DENIED'; end if;
  if p_path is not null and split_part(p_path, '/', 2) <> p_company::text then raise exception 'Ruta inválida'; end if;
  update stores set logo_path = p_path, updated_at = now() where company_id = p_company;
end $$;

-- FUNCTION: set_store_look(uuid, text, text)
CREATE FUNCTION public.set_store_look(p_company uuid, p_theme text, p_admin_bg text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $_$
begin
  if not store_perm('store.edit_info', p_company) then raise exception 'PERM_DENIED'; end if;
  if coalesce(p_theme,'') !~ '^([a-z]{2,12}|#[0-9a-fA-F]{6})$' or coalesce(p_admin_bg,'') !~ '^([a-z]{2,12}|#[0-9a-fA-F]{6})$' then raise exception 'Valor inválido'; end if;
  update stores set theme = p_theme, admin_bg = p_admin_bg, updated_at = now() where company_id = p_company;
  if not found then raise exception 'Tienda inexistente'; end if;
end $_$;

-- FUNCTION: set_store_page_bg(uuid, text)
CREATE FUNCTION public.set_store_page_bg(p_company uuid, p_bg text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare s stores%rowtype; v text := nullif(trim(coalesce(p_bg, '')), '');
begin
  if not store_perm('store.edit_info', p_company) then raise exception 'PERM_DENIED'; end if;
  select * into s from stores where company_id = p_company;
  if not found then raise exception 'Tienda inexistente'; end if;
  if v like 'img:%' and v not like 'img:' || s.org_id || '/' || s.company_id || '/%' then raise exception 'Valor inválido'; end if;
  update stores set page_bg = v, updated_at = now() where id = s.id;
exception when check_violation then raise exception 'Valor inválido';
end $$;

-- FUNCTION: set_store_qr(uuid, text)
CREATE FUNCTION public.set_store_qr(p_company uuid, p_path text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not store_perm('store.edit_info', p_company) then raise exception 'PERM_DENIED'; end if;
  if p_path is not null and split_part(p_path, '/', 2) <> p_company::text then raise exception 'Ruta inválida'; end if;
  update stores set own_qr_path = p_path, updated_at = now() where company_id = p_company;
end $$;

-- FUNCTION: store_admin(uuid)
CREATE FUNCTION public.store_admin(p_company uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $_$
declare c companies%rowtype; s stores%rowtype; v_slug text; v_branch uuid; v_max int; v_n int := 0; pp boolean; pu boolean; pe boolean;
begin
  select * into c from companies where id = p_company and deleted_at is null;
  if not found or not store_enabled(c.org_id) then raise exception 'PERM_DENIED'; end if;
  pp := store_perm('store.photo', c.id); pu := store_perm('store.publish', c.id); pe := store_perm('store.edit_info', c.id);
  if not (pp or pu or pe or my_store_access(c.id)) then raise exception 'PERM_DENIED'; end if;
  select * into s from stores where company_id = c.id;
  if not found then
    if not pe then raise exception 'PERM_DENIED'; end if;
    select id into v_branch from branches where company_id = c.id and deleted_at is null and is_active order by code limit 1;
    v_slug := trim(both '-' from regexp_replace(lower(translate((select name from organizations where id = c.org_id),
                'áéíóúàèìòùäëïöüâêîôûñçÁÉÍÓÚÑÇ', 'aeiouaeiouaeiouaeiouncaeiounc')), '[^a-z0-9]+', '-', 'g'));
    v_slug := left(coalesce(nullif(v_slug, ''), 'tienda'), 34);
    if length(v_slug) < 3 then v_slug := v_slug || '-shop'; end if;
    while exists (select 1 from stores where slug = v_slug) loop
      v_n := v_n + 1; v_slug := left(regexp_replace(v_slug, '-[0-9]+$', ''), 34) || '-' || v_n;
    end loop;
    insert into stores (org_id, company_id, branch_id, slug, name)
    values (c.org_id, c.id, v_branch, v_slug, (select name from organizations where id = c.org_id)) returning * into s;
  end if;
  select p.max_store_products into v_max from organizations o join plans p on p.id = o.plan_id where o.id = c.org_id;
  return jsonb_build_object(
    'store', to_jsonb(s) - 'org_id', 'currency', c.base_currency, 'max_products', v_max,
    'perms', jsonb_build_object('photo', pp, 'publish', pu, 'edit', pe, 'orders', store_perm('store.orders', c.id) or store_perm('store.assign', c.id) or my_store_access(c.id)),
    'branches', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name', name) order by code), '[]'::jsonb)
                   from branches where company_id = c.id and deleted_at is null and is_active),
    'products', (select coalesce(jsonb_agg(x order by (x->>'in_store') desc, x->>'name'), '[]'::jsonb) from (
        select jsonb_build_object('id', min(p.id::text), 'name', coalesce(p.model, min(p.name)), 'price', min(p.unit_price), 'type', min(p.product_type),
               'in_store', bool_or(p.in_store), 'description', max(p.store_description), 'photo', max(p.photo_path), 'active', bool_or(p.is_active),
               'variants', case when p.model is null then 1 else count(*) end, 'sku', case when p.model is null and has_perm_company('products.see_code', c.id) then min(p.sku) end, 'codes', case when has_perm_company('products.see_code', c.id) then string_agg(p.sku, ' ') end) as x
          from products p
         where p.company_id = c.id and p.deleted_at is null and p.is_active and p.product_type in ('good','service','combo')
         group by coalesce(p.model, p.id::text), p.model) t)
  );
end $_$;

-- FUNCTION: store_category_sections(uuid)
CREATE FUNCTION public.store_category_sections(p_company uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'level', 0, 'text', c.name, 'bg', c.bg) order by c.position, c.name), '[]'::jsonb)
    from product_categories c
   where c.company_id = p_company and c.deleted_at is null
     and exists (select 1 from products p where p.category_id = c.id and p.in_store and p.is_active and p.deleted_at is null);
$$;

-- FUNCTION: store_enabled(uuid)
CREATE FUNCTION public.store_enabled(p_org uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce((
    select case when jsonb_typeof(o.onboarding->'categories') <> 'array' or jsonb_array_length(o.onboarding->'categories') = 0 then true
      else exists (select 1 from jsonb_array_elements_text(o.onboarding->'categories') c(id)
                    where c.id in ('grocery','hardware','pharmacy','clothing','tech','auto_parts','bakery','stationery','agro','wholesale','credit_sales','restaurant','fast_food','lodging')) end
      from organizations o where o.id = p_org), false);
$$;

-- FUNCTION: store_headings_admin(uuid)
CREATE FUNCTION public.store_headings_admin(p_company uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_cats boolean;
begin
  if not exists (select 1 from companies where id = p_company and org_id = (select org_id from profiles where id = auth.uid())) then raise exception 'PERM_DENIED'; end if;
  v_cats := store_uses_categories(p_company);
  return jsonb_build_object(
    'can', store_perm('store.publish', p_company),
    'from_categories', v_cats,
    'headings', case when v_cats then store_category_sections(p_company) else
                 (select coalesce(jsonb_agg(jsonb_build_object('id', h.id, 'level', h.level, 'text', h.text, 'bg', h.bg) order by h.position, h.created_at), '[]'::jsonb)
                   from store_headings h where h.company_id = p_company and h.deleted_at is null) end,
    'products', case when v_cats then
                 (select coalesce(jsonb_object_agg(p.id, p.category_id), '{}'::jsonb)
                   from products p where p.company_id = p_company and p.category_id is not null and p.deleted_at is null)
               else (select coalesce(jsonb_object_agg(p.id, p.store_heading_id), '{}'::jsonb)
                   from products p where p.company_id = p_company and p.store_heading_id is not null and p.deleted_at is null) end);
end $$;

-- FUNCTION: store_order_assign(uuid, uuid)
CREATE FUNCTION public.store_order_assign(p_request uuid, p_user uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r delivery_requests%rowtype; v_comp uuid;
begin
  select * into r from delivery_requests where id = p_request for update;
  if not found then raise exception 'REQUEST_NOT_FOUND'; end if;
  select company_id into v_comp from branches where id = r.branch_id;
  if not store_perm('store.assign', v_comp) then raise exception 'PERM_DENIED'; end if;
  if r.status <> 'accepted' or r.fulfilled_at is not null then raise exception 'REQUEST_NOT_PENDING'; end if;
  if p_user is not null and not exists (select 1 from memberships m where m.user_id = p_user and m.org_id = r.org_id and m.is_active and m.deleted_at is null) then
    raise exception 'DRIVER_INVALID';
  end if;
  update delivery_requests set assigned_to = p_user, assigned_at = case when p_user is null then null else now() end where id = r.id;
end $$;

-- FUNCTION: store_order_chat(uuid)
CREATE FUNCTION public.store_order_chat(p_request uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not _store_order_staff_ok(p_request) then raise exception 'PERM_DENIED'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'mine', not m.from_customer, 'body', m.body, 'at', m.created_at,
            'who', case when m.from_customer then null else (select coalesce(full_name, email) from profiles where id = m.sender_id) end) order by m.created_at), '[]'::jsonb)
            from store_order_messages m where m.request_id = p_request);
end $$;

-- FUNCTION: store_order_done(uuid)
CREATE FUNCTION public.store_order_done(p_request uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r delivery_requests%rowtype; v_comp uuid;
begin
  select * into r from delivery_requests where id = p_request for update;
  if not found then raise exception 'REQUEST_NOT_FOUND'; end if;
  select company_id into v_comp from branches where id = r.branch_id;
  if not (r.assigned_to = auth.uid() or store_perm('store.orders', v_comp) or store_perm('store.assign', v_comp)) then raise exception 'PERM_DENIED'; end if;
  if r.status <> 'accepted' then raise exception 'REQUEST_NOT_PENDING'; end if;
  update delivery_requests set fulfilled_at = now() where id = r.id;
end $$;

-- FUNCTION: store_order_resolve(uuid, boolean, text)
CREATE FUNCTION public.store_order_resolve(p_request uuid, p_accept boolean, p_reason text DEFAULT NULL::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r delivery_requests%rowtype; v_order uuid; v_org uuid; v_comp uuid; v_cur char(3); it jsonb; pr products%rowtype;
        v_fee_prod uuid; v_notes text;
begin
  select * into r from delivery_requests where id = p_request for update;
  if not found then raise exception 'REQUEST_NOT_FOUND'; end if;
  if not store_perm('store.orders', (select company_id from branches where id = r.branch_id)) then raise exception 'PERM_DENIED'; end if;
  if r.status <> 'pending' then raise exception 'REQUEST_NOT_PENDING'; end if;
  if not p_accept then
    update delivery_requests set status = 'rejected', reject_reason = nullif(left(trim(coalesce(p_reason, '')), 200), ''),
           resolved_by = auth.uid(), resolved_at = now() where id = r.id;
    return null;
  end if;
  select b.org_id, b.company_id into v_org, v_comp from branches b where b.id = r.branch_id;
  if not org_writable(v_org) then raise exception 'Cuenta suspendida: solo lectura'; end if;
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

-- FUNCTION: store_order_say(uuid, text)
CREATE FUNCTION public.store_order_say(p_request uuid, p_body text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r delivery_requests%rowtype; v_body text := left(trim(coalesce(p_body, '')), 500);
begin
  if not _store_order_staff_ok(p_request) then raise exception 'PERM_DENIED'; end if;
  select * into r from delivery_requests where id = p_request;
  if v_body = '' then raise exception 'DATA_INVALID'; end if;
  if r.status = 'rejected' or r.fulfilled_at is not null then raise exception 'CHAT_CLOSED'; end if;
  insert into store_order_messages (request_id, org_id, from_customer, sender_id, body) values (r.id, r.org_id, false, auth.uid(), v_body);
end $$;

-- FUNCTION: store_orders(uuid)
CREATE FUNCTION public.store_orders(p_company uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_all boolean; v_assign boolean; v_sku boolean; c companies%rowtype;
begin
  select * into c from companies where id = p_company and deleted_at is null;
  if not found then raise exception 'PERM_DENIED'; end if;
  v_all := store_perm('store.orders', p_company); v_assign := store_perm('store.assign', p_company); v_sku := has_perm_company('products.see_code', p_company);
  if not (v_all or v_assign or exists (select 1 from delivery_requests r join branches b on b.id = r.branch_id where b.company_id = p_company and r.assigned_to = auth.uid())) then
    raise exception 'PERM_DENIED';
  end if;
  return jsonb_build_object(
    'can_resolve', v_all, 'can_assign', v_assign, 'me', auth.uid(),
    'workers', case when v_assign then (
      select coalesce(jsonb_agg(jsonb_build_object('id', x.user_id, 'name', coalesce(x.full_name, x.email, '—')) order by x.full_name), '[]'::jsonb) from (
        select distinct m.user_id, pr.full_name, pr.email from memberships m join profiles pr on pr.id = m.user_id
         where m.org_id = c.org_id and m.is_active and m.deleted_at is null and m.user_id <> auth.uid()
           and (m.company_id is null or m.company_id = c.id)) x) else '[]'::jsonb end,
    'orders', (select coalesce(jsonb_agg(o order by (o->>'status') = 'pending' desc, o->>'at' desc), '[]'::jsonb) from (
      select jsonb_build_object('id', r.id, 'at', r.created_at, 'status', r.status, 'kind', r.kind, 'customer', r.customer_name, 'phone', r.phone,
               'address', r.address, 'lat', r.lat, 'lng', r.lng, 'notes', r.notes, 'pay_pref', r.pay_pref, 'subtotal', r.subtotal,
               'reject_reason', r.reject_reason, 'contact_pref', r.contact_pref,
               'chat_n', (select count(*) from store_order_messages m where m.request_id = r.id),
               'chat_waiting', coalesce((select m.from_customer from store_order_messages m where m.request_id = r.id order by m.created_at desc limit 1), false), 'assigned_to', r.assigned_to,
               'assigned_name', (select coalesce(full_name, email) from profiles where id = r.assigned_to), 'fulfilled_at', r.fulfilled_at,
               'items', (select coalesce(jsonb_agg(jsonb_build_object('name', pr.name, 'qty', (i->>'qty')::numeric, 'sku', case when v_sku then pr.sku end) order by pr.name), '[]'::jsonb)
                           from jsonb_array_elements(r.items) i join products pr on pr.id = (i->>'product_id')::uuid)) as o
        from delivery_requests r join branches b on b.id = r.branch_id
       where b.company_id = p_company
         and (v_all or v_assign or r.assigned_to = auth.uid())
         and (r.status = 'pending' or (r.status = 'accepted' and r.fulfilled_at is null) or r.created_at > now() - interval '2 days')
       order by r.created_at desc limit 100) t)
  );
end $$;

-- FUNCTION: store_perm(text, uuid)
CREATE FUNCTION public.store_perm(p_key text, p_company uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (select 1 from companies c where c.id = p_company and c.deleted_at is null and store_enabled(c.org_id))
     and has_perm_company(p_key, p_company);
$$;

-- FUNCTION: store_share(uuid)
CREATE FUNCTION public.store_share(p_branch uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not can_sell(p_branch) then raise exception 'Sin permiso'; end if;
  return (select jsonb_build_object('slug', s.slug, 'name', s.name, 'description', s.description, 'whatsapp', s.whatsapp)
          from stores s join branches b on b.company_id = s.company_id
          where b.id = p_branch and s.is_published order by s.created_at limit 1);
end $$;

-- FUNCTION: store_uses_categories(uuid)
CREATE FUNCTION public.store_uses_categories(p_company uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (select 1 from products p join product_categories c on c.id = p.category_id and c.deleted_at is null
                  where p.company_id = p_company and p.in_store and p.is_active and p.deleted_at is null);
$$;

-- ======================================================================
-- Triggers
-- ======================================================================

-- TRIGGER: store_order_messages live_store_order_messages
CREATE TRIGGER live_store_order_messages AFTER INSERT ON public.store_order_messages FOR EACH ROW EXECUTE FUNCTION public.live_ping_msg();

-- ======================================================================
-- Seguridad por fila (RLS)
-- ======================================================================

-- ROW SECURITY: store_headings
ALTER TABLE public.store_headings ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: store_order_messages
ALTER TABLE public.store_order_messages ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: stores
ALTER TABLE public.stores ENABLE ROW LEVEL SECURITY;

-- POLICY: stores stores_read
CREATE POLICY stores_read ON public.stores FOR SELECT TO authenticated USING (public.is_org_member(org_id));

-- ======================================================================
-- Permisos (GRANT/REVOKE)
-- ======================================================================

-- ACL: FUNCTION _store_order_staff_ok(p_request uuid)
REVOKE ALL ON FUNCTION public._store_order_staff_ok(p_request uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._store_order_staff_ok(p_request uuid) TO authenticated;
GRANT ALL ON FUNCTION public._store_order_staff_ok(p_request uuid) TO service_role;

-- ACL: FUNCTION can_write_store_file(p_name text)
REVOKE ALL ON FUNCTION public.can_write_store_file(p_name text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_write_store_file(p_name text) TO authenticated;
GRANT ALL ON FUNCTION public.can_write_store_file(p_name text) TO service_role;

-- ACL: FUNCTION move_store_heading(p_id uuid, p_dir integer)
REVOKE ALL ON FUNCTION public.move_store_heading(p_id uuid, p_dir integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.move_store_heading(p_id uuid, p_dir integer) TO authenticated;
GRANT ALL ON FUNCTION public.move_store_heading(p_id uuid, p_dir integer) TO service_role;

-- ACL: FUNCTION move_store_section(p_id uuid, p_dir integer)
REVOKE ALL ON FUNCTION public.move_store_section(p_id uuid, p_dir integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.move_store_section(p_id uuid, p_dir integer) TO authenticated;
GRANT ALL ON FUNCTION public.move_store_section(p_id uuid, p_dir integer) TO service_role;

-- ACL: FUNCTION my_store_access(p_company uuid)
REVOKE ALL ON FUNCTION public.my_store_access(p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_store_access(p_company uuid) TO authenticated;
GRANT ALL ON FUNCTION public.my_store_access(p_company uuid) TO service_role;

-- ACL: FUNCTION my_store_orders_alert()
REVOKE ALL ON FUNCTION public.my_store_orders_alert() FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_store_orders_alert() TO authenticated;
GRANT ALL ON FUNCTION public.my_store_orders_alert() TO service_role;

-- ACL: FUNCTION public_order_chat(p_request uuid)
REVOKE ALL ON FUNCTION public.public_order_chat(p_request uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.public_order_chat(p_request uuid) TO authenticated;
GRANT ALL ON FUNCTION public.public_order_chat(p_request uuid) TO service_role;
GRANT ALL ON FUNCTION public.public_order_chat(p_request uuid) TO anon;

-- ACL: FUNCTION public_order_say(p_request uuid, p_body text)
REVOKE ALL ON FUNCTION public.public_order_say(p_request uuid, p_body text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.public_order_say(p_request uuid, p_body text) TO authenticated;
GRANT ALL ON FUNCTION public.public_order_say(p_request uuid, p_body text) TO service_role;
GRANT ALL ON FUNCTION public.public_order_say(p_request uuid, p_body text) TO anon;

-- ACL: FUNCTION public_order_set_contact(p_request uuid, p_pref text)
REVOKE ALL ON FUNCTION public.public_order_set_contact(p_request uuid, p_pref text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.public_order_set_contact(p_request uuid, p_pref text) TO authenticated;
GRANT ALL ON FUNCTION public.public_order_set_contact(p_request uuid, p_pref text) TO service_role;
GRANT ALL ON FUNCTION public.public_order_set_contact(p_request uuid, p_pref text) TO anon;

-- ACL: FUNCTION public_store(p_slug text)
REVOKE ALL ON FUNCTION public.public_store(p_slug text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.public_store(p_slug text) TO authenticated;
GRANT ALL ON FUNCTION public.public_store(p_slug text) TO service_role;
GRANT ALL ON FUNCTION public.public_store(p_slug text) TO anon;

-- ACL: FUNCTION public_store_pickup(p_slug text, p_items jsonb, p_name text, p_phone text, p_notes text, p_pay text, p_kind text, p_lat numeric, p_lng numeric, p_address text, p_reference text, p_zone uuid)
GRANT ALL ON FUNCTION public.public_store_pickup(p_slug text, p_items jsonb, p_name text, p_phone text, p_notes text, p_pay text, p_kind text, p_lat numeric, p_lng numeric, p_address text, p_reference text, p_zone uuid) TO authenticated;
GRANT ALL ON FUNCTION public.public_store_pickup(p_slug text, p_items jsonb, p_name text, p_phone text, p_notes text, p_pay text, p_kind text, p_lat numeric, p_lng numeric, p_address text, p_reference text, p_zone uuid) TO service_role;
GRANT ALL ON FUNCTION public.public_store_pickup(p_slug text, p_items jsonb, p_name text, p_phone text, p_notes text, p_pay text, p_kind text, p_lat numeric, p_lng numeric, p_address text, p_reference text, p_zone uuid) TO anon;

-- ACL: FUNCTION remove_store_heading(p_id uuid)
REVOKE ALL ON FUNCTION public.remove_store_heading(p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.remove_store_heading(p_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.remove_store_heading(p_id uuid) TO service_role;

-- ACL: FUNCTION save_store(p_company uuid, p_slug text, p_name text, p_description text, p_whatsapp text, p_branch uuid, p_published boolean)
REVOKE ALL ON FUNCTION public.save_store(p_company uuid, p_slug text, p_name text, p_description text, p_whatsapp text, p_branch uuid, p_published boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.save_store(p_company uuid, p_slug text, p_name text, p_description text, p_whatsapp text, p_branch uuid, p_published boolean) TO authenticated;
GRANT ALL ON FUNCTION public.save_store(p_company uuid, p_slug text, p_name text, p_description text, p_whatsapp text, p_branch uuid, p_published boolean) TO service_role;

-- ACL: FUNCTION save_store_heading(p_company uuid, p_id uuid, p_level integer, p_text text)
REVOKE ALL ON FUNCTION public.save_store_heading(p_company uuid, p_id uuid, p_level integer, p_text text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.save_store_heading(p_company uuid, p_id uuid, p_level integer, p_text text) TO authenticated;
GRANT ALL ON FUNCTION public.save_store_heading(p_company uuid, p_id uuid, p_level integer, p_text text) TO service_role;

-- ACL: FUNCTION set_product_heading(p_product uuid, p_heading uuid)
REVOKE ALL ON FUNCTION public.set_product_heading(p_product uuid, p_heading uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_product_heading(p_product uuid, p_heading uuid) TO authenticated;
GRANT ALL ON FUNCTION public.set_product_heading(p_product uuid, p_heading uuid) TO service_role;

-- ACL: FUNCTION set_product_store(p_product uuid, p_in_store boolean, p_description text)
REVOKE ALL ON FUNCTION public.set_product_store(p_product uuid, p_in_store boolean, p_description text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_product_store(p_product uuid, p_in_store boolean, p_description text) TO authenticated;
GRANT ALL ON FUNCTION public.set_product_store(p_product uuid, p_in_store boolean, p_description text) TO service_role;

-- ACL: FUNCTION set_store_carta_mode(p_company uuid, p_mode text)
REVOKE ALL ON FUNCTION public.set_store_carta_mode(p_company uuid, p_mode text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_store_carta_mode(p_company uuid, p_mode text) TO authenticated;
GRANT ALL ON FUNCTION public.set_store_carta_mode(p_company uuid, p_mode text) TO service_role;

-- ACL: FUNCTION set_store_heading_bg(p_id uuid, p_bg text)
REVOKE ALL ON FUNCTION public.set_store_heading_bg(p_id uuid, p_bg text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_store_heading_bg(p_id uuid, p_bg text) TO authenticated;
GRANT ALL ON FUNCTION public.set_store_heading_bg(p_id uuid, p_bg text) TO service_role;

-- ACL: FUNCTION set_store_location(p_company uuid, p_address text, p_url text)
REVOKE ALL ON FUNCTION public.set_store_location(p_company uuid, p_address text, p_url text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_store_location(p_company uuid, p_address text, p_url text) TO authenticated;
GRANT ALL ON FUNCTION public.set_store_location(p_company uuid, p_address text, p_url text) TO service_role;

-- ACL: FUNCTION set_store_logo(p_company uuid, p_path text)
REVOKE ALL ON FUNCTION public.set_store_logo(p_company uuid, p_path text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_store_logo(p_company uuid, p_path text) TO authenticated;
GRANT ALL ON FUNCTION public.set_store_logo(p_company uuid, p_path text) TO service_role;

-- ACL: FUNCTION set_store_look(p_company uuid, p_theme text, p_admin_bg text)
REVOKE ALL ON FUNCTION public.set_store_look(p_company uuid, p_theme text, p_admin_bg text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_store_look(p_company uuid, p_theme text, p_admin_bg text) TO authenticated;
GRANT ALL ON FUNCTION public.set_store_look(p_company uuid, p_theme text, p_admin_bg text) TO service_role;

-- ACL: FUNCTION set_store_page_bg(p_company uuid, p_bg text)
REVOKE ALL ON FUNCTION public.set_store_page_bg(p_company uuid, p_bg text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_store_page_bg(p_company uuid, p_bg text) TO authenticated;
GRANT ALL ON FUNCTION public.set_store_page_bg(p_company uuid, p_bg text) TO service_role;

-- ACL: FUNCTION set_store_qr(p_company uuid, p_path text)
REVOKE ALL ON FUNCTION public.set_store_qr(p_company uuid, p_path text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_store_qr(p_company uuid, p_path text) TO authenticated;
GRANT ALL ON FUNCTION public.set_store_qr(p_company uuid, p_path text) TO service_role;

-- ACL: FUNCTION store_admin(p_company uuid)
REVOKE ALL ON FUNCTION public.store_admin(p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.store_admin(p_company uuid) TO authenticated;
GRANT ALL ON FUNCTION public.store_admin(p_company uuid) TO service_role;

-- ACL: FUNCTION store_category_sections(p_company uuid)
REVOKE ALL ON FUNCTION public.store_category_sections(p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.store_category_sections(p_company uuid) TO authenticated;
GRANT ALL ON FUNCTION public.store_category_sections(p_company uuid) TO service_role;

-- ACL: FUNCTION store_enabled(p_org uuid)
REVOKE ALL ON FUNCTION public.store_enabled(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.store_enabled(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.store_enabled(p_org uuid) TO service_role;

-- ACL: FUNCTION store_headings_admin(p_company uuid)
REVOKE ALL ON FUNCTION public.store_headings_admin(p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.store_headings_admin(p_company uuid) TO authenticated;
GRANT ALL ON FUNCTION public.store_headings_admin(p_company uuid) TO service_role;

-- ACL: FUNCTION store_order_assign(p_request uuid, p_user uuid)
REVOKE ALL ON FUNCTION public.store_order_assign(p_request uuid, p_user uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.store_order_assign(p_request uuid, p_user uuid) TO authenticated;
GRANT ALL ON FUNCTION public.store_order_assign(p_request uuid, p_user uuid) TO service_role;

-- ACL: FUNCTION store_order_chat(p_request uuid)
REVOKE ALL ON FUNCTION public.store_order_chat(p_request uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.store_order_chat(p_request uuid) TO authenticated;
GRANT ALL ON FUNCTION public.store_order_chat(p_request uuid) TO service_role;

-- ACL: FUNCTION store_order_done(p_request uuid)
REVOKE ALL ON FUNCTION public.store_order_done(p_request uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.store_order_done(p_request uuid) TO authenticated;
GRANT ALL ON FUNCTION public.store_order_done(p_request uuid) TO service_role;

-- ACL: FUNCTION store_order_resolve(p_request uuid, p_accept boolean, p_reason text)
REVOKE ALL ON FUNCTION public.store_order_resolve(p_request uuid, p_accept boolean, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.store_order_resolve(p_request uuid, p_accept boolean, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION public.store_order_resolve(p_request uuid, p_accept boolean, p_reason text) TO service_role;

-- ACL: FUNCTION store_order_say(p_request uuid, p_body text)
REVOKE ALL ON FUNCTION public.store_order_say(p_request uuid, p_body text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.store_order_say(p_request uuid, p_body text) TO authenticated;
GRANT ALL ON FUNCTION public.store_order_say(p_request uuid, p_body text) TO service_role;

-- ACL: FUNCTION store_orders(p_company uuid)
REVOKE ALL ON FUNCTION public.store_orders(p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.store_orders(p_company uuid) TO authenticated;
GRANT ALL ON FUNCTION public.store_orders(p_company uuid) TO service_role;

-- ACL: FUNCTION store_perm(p_key text, p_company uuid)
REVOKE ALL ON FUNCTION public.store_perm(p_key text, p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.store_perm(p_key text, p_company uuid) TO authenticated;
GRANT ALL ON FUNCTION public.store_perm(p_key text, p_company uuid) TO service_role;

-- ACL: FUNCTION store_share(p_branch uuid)
REVOKE ALL ON FUNCTION public.store_share(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.store_share(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.store_share(p_branch uuid) TO service_role;

-- ACL: FUNCTION store_uses_categories(p_company uuid)
REVOKE ALL ON FUNCTION public.store_uses_categories(p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.store_uses_categories(p_company uuid) TO authenticated;
GRANT ALL ON FUNCTION public.store_uses_categories(p_company uuid) TO service_role;

-- ACL: TABLE store_headings
GRANT ALL ON TABLE public.store_headings TO authenticated;
GRANT ALL ON TABLE public.store_headings TO service_role;

-- ACL: TABLE store_order_messages
GRANT ALL ON TABLE public.store_order_messages TO service_role;

-- ACL: TABLE stores
GRANT ALL ON TABLE public.stores TO authenticated;
GRANT ALL ON TABLE public.stores TO service_role;
