-- Núcleo: productos y categorías
-- Generado desde la base de datos real por scripts/schema/dividir.py. No editar a mano:
-- los cambios se hacen con una migración nueva en supabase/migrations/.

-- ======================================================================
-- Tipos
-- ======================================================================

-- TYPE: product_type
CREATE TYPE public.product_type AS ENUM (
    'good',
    'service',
    'ingredient',
    'combo'
);

-- ======================================================================
-- Tablas
-- ======================================================================

-- TABLE: products
CREATE TABLE public.products (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    sku text NOT NULL,
    name text NOT NULL,
    unit_price numeric(14,2) NOT NULL,
    currency character(3) NOT NULL,
    tax_rate numeric(6,4) DEFAULT 0 NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    created_by uuid,
    deleted_at timestamp with time zone,
    category_id uuid,
    product_type public.product_type DEFAULT 'good'::public.product_type NOT NULL,
    barcode text,
    unit text DEFAULT 'unid'::text NOT NULL,
    track_stock boolean DEFAULT false NOT NULL,
    cost numeric(14,4) DEFAULT 0 NOT NULL,
    is_sellable boolean DEFAULT true NOT NULL,
    kitchen_station text,
    in_store boolean DEFAULT false NOT NULL,
    store_description text,
    photo_path text,
    min_stock numeric(14,3) DEFAULT 0 NOT NULL,
    model text,
    size text,
    color text,
    sold_out boolean DEFAULT false NOT NULL,
    portions jsonb,
    store_heading_id uuid,
    serialized boolean DEFAULT false NOT NULL,
    warranty_days integer DEFAULT 0 NOT NULL,
    fractional boolean DEFAULT false NOT NULL,
    wholesale_price numeric(14,2),
    active_ingredient text,
    laboratory text,
    rx_required boolean DEFAULT false NOT NULL,
    controlled boolean DEFAULT false NOT NULL,
    pack_units integer,
    pack_price numeric(14,2),
    CONSTRAINT products_active_ingredient_check CHECK (((active_ingredient IS NULL) OR (length(active_ingredient) <= 120))),
    CONSTRAINT products_cost_check CHECK ((cost >= (0)::numeric)),
    CONSTRAINT products_laboratory_check CHECK (((laboratory IS NULL) OR (length(laboratory) <= 80))),
    CONSTRAINT products_min_stock_check CHECK ((min_stock >= (0)::numeric)),
    CONSTRAINT products_pack_price_check CHECK (((pack_price IS NULL) OR (pack_price >= (0)::numeric))),
    CONSTRAINT products_pack_units_check CHECK (((pack_units IS NULL) OR ((pack_units >= 2) AND (pack_units <= 10000)))),
    CONSTRAINT products_tax_rate_check CHECK (((tax_rate >= (0)::numeric) AND (tax_rate <= (1)::numeric))),
    CONSTRAINT products_unit_price_check CHECK ((unit_price >= (0)::numeric)),
    CONSTRAINT products_warranty_days_check CHECK (((warranty_days >= 0) AND (warranty_days <= 3650))),
    CONSTRAINT products_wholesale_price_check CHECK (((wholesale_price IS NULL) OR (wholesale_price >= (0)::numeric)))
);

-- TABLE: product_categories
CREATE TABLE public.product_categories (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    name text NOT NULL,
    parent_id uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    deleted_at timestamp with time zone,
    "position" integer DEFAULT 0 NOT NULL,
    bg text,
    CONSTRAINT product_categories_bg_check CHECK (((bg IS NULL) OR (bg ~ '^#[0-9a-fA-F]{6}(,#[0-9a-fA-F]{6})?$'::text) OR (bg ~ '^img:[0-9a-f-]{36}/[0-9a-f-]{36}/[A-Za-z0-9._-]{1,120}$'::text)))
);

-- ======================================================================
-- Restricciones e índices
-- ======================================================================

-- CONSTRAINT: product_categories product_categories_pkey
ALTER TABLE ONLY public.product_categories
    ADD CONSTRAINT product_categories_pkey PRIMARY KEY (id);

-- CONSTRAINT: products products_company_id_sku_key
ALTER TABLE ONLY public.products
    ADD CONSTRAINT products_company_id_sku_key UNIQUE (company_id, sku);

-- CONSTRAINT: products products_org_id_id_key
ALTER TABLE ONLY public.products
    ADD CONSTRAINT products_org_id_id_key UNIQUE (org_id, id);

-- CONSTRAINT: products products_pkey
ALTER TABLE ONLY public.products
    ADD CONSTRAINT products_pkey PRIMARY KEY (id);

-- INDEX: fk_product_categories_org_id_company_id
CREATE INDEX fk_product_categories_org_id_company_id ON public.product_categories USING btree (org_id, company_id);

-- INDEX: fk_product_categories_parent_id
CREATE INDEX fk_product_categories_parent_id ON public.product_categories USING btree (parent_id);

-- INDEX: fk_products_org_id_company_id
CREATE INDEX fk_products_org_id_company_id ON public.products USING btree (org_id, company_id);

-- INDEX: products_barcode
CREATE UNIQUE INDEX products_barcode ON public.products USING btree (company_id, barcode) WHERE (barcode IS NOT NULL);

-- INDEX: products_category_idx
CREATE INDEX products_category_idx ON public.products USING btree (category_id);

-- INDEX: products_company_idx
CREATE INDEX products_company_idx ON public.products USING btree (company_id);

-- INDEX: products_company_model_idx
CREATE INDEX products_company_model_idx ON public.products USING btree (company_id, model) WHERE (model IS NOT NULL);

-- INDEX: products_ingredient_idx
CREATE INDEX products_ingredient_idx ON public.products USING btree (company_id, lower(active_ingredient)) WHERE (active_ingredient IS NOT NULL);

-- INDEX: products_store_heading_idx
CREATE INDEX products_store_heading_idx ON public.products USING btree (store_heading_id) WHERE (store_heading_id IS NOT NULL);

-- FK CONSTRAINT: product_categories product_categories_org_id_company_id_fkey
ALTER TABLE ONLY public.product_categories
    ADD CONSTRAINT product_categories_org_id_company_id_fkey FOREIGN KEY (org_id, company_id) REFERENCES public.companies(org_id, id);

-- FK CONSTRAINT: product_categories product_categories_parent_id_fkey
ALTER TABLE ONLY public.product_categories
    ADD CONSTRAINT product_categories_parent_id_fkey FOREIGN KEY (parent_id) REFERENCES public.product_categories(id);

-- FK CONSTRAINT: products products_category_id_fkey
ALTER TABLE ONLY public.products
    ADD CONSTRAINT products_category_id_fkey FOREIGN KEY (category_id) REFERENCES public.product_categories(id);

-- FK CONSTRAINT: products products_org_id_company_id_fkey
ALTER TABLE ONLY public.products
    ADD CONSTRAINT products_org_id_company_id_fkey FOREIGN KEY (org_id, company_id) REFERENCES public.companies(org_id, id);

-- FK CONSTRAINT: products products_store_heading_id_fkey
ALTER TABLE ONLY public.products
    ADD CONSTRAINT products_store_heading_id_fkey FOREIGN KEY (store_heading_id) REFERENCES public.store_headings(id) ON DELETE SET NULL;

-- ======================================================================
-- Funciones
-- ======================================================================

-- FUNCTION: branch_cats(uuid)
CREATE FUNCTION public.branch_cats(p_branch uuid) RETURNS text[]
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce((select c.business_categories::text[] from branches b join companies c on c.id = b.company_id where b.id = p_branch), '{}')
$$;

-- FUNCTION: can_manage_catalog(uuid)
CREATE FUNCTION public.can_manage_catalog(p_company uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select has_company_role(p_company, '{supervisor,storekeeper}');
$$;

-- FUNCTION: can_set_product_photo(uuid)
CREATE FUNCTION public.can_set_product_photo(p_company uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select store_perm('store.photo', p_company) or has_perm_company('inv.photo', p_company);
$$;

-- FUNCTION: category_modules(text)
CREATE FUNCTION public.category_modules(p_cat text) RETURNS text[]
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case
    when p_cat in ('grocery','hardware','pharmacy','clothing','tech','auto_parts','bakery','stationery','agro') then array['retail','inventory','purchasing']
    when p_cat = 'wholesale' then array['distribution','inventory','purchasing','field_collection']
    when p_cat = 'credit_sales' then array['retail','inventory','field_collection']
    when p_cat in ('restaurant','fast_food') then array['restaurant','inventory','purchasing']
    when p_cat = 'mechanic' then array['workshop','inventory','purchasing']
    when p_cat = 'tech_repair' then array['workshop','inventory']
    when p_cat = 'beauty' then array['salon','retail','inventory']
    when p_cat in ('health','laundry') then array['workshop','retail']
    when p_cat in ('gym','education') then array['membership','retail','field_collection']
    when p_cat = 'lodging' then array['lodging','retail','restaurant']
    when p_cat = 'transport' then array['transport','field_collection']
    when p_cat in ('microfinance','collections') then array['field_collection','finance']
    else array[]::text[] end
$$;

-- FUNCTION: delete_product(uuid)
CREATE FUNCTION public.delete_product(p_product uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_company uuid;
begin
  select company_id into v_company from products where id = p_product and deleted_at is null;
  if v_company is null or not can_manage_catalog(v_company) then raise exception 'Sin permiso'; end if; if not has_perm_company('products.delete', v_company) then raise exception 'PERM_DENIED'; end if;
  if exists (select 1 from stock_levels s where s.product_id = p_product and s.qty > 0) then raise exception 'HAS_STOCK'; end if;
  update products set deleted_at = now(), is_active = false, in_store = false, updated_at = now() where id = p_product;
end $$;

-- FUNCTION: delete_product_category(uuid)
CREATE FUNCTION public.delete_product_category(p_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c product_categories%rowtype;
begin
  select * into c from product_categories where id = p_id and deleted_at is null;
  if not found or not can_manage_catalog(c.company_id) or not has_perm_company('products.edit', c.company_id) then raise exception 'PERM_DENIED'; end if;
  update products set category_id = null where category_id = c.id;
  update product_categories set deleted_at = now() where id = c.id;
end $$;

-- FUNCTION: move_product_category(uuid, integer)
CREATE FUNCTION public.move_product_category(p_id uuid, p_dir integer) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c product_categories%rowtype; o product_categories%rowtype;
begin
  select * into c from product_categories where id = p_id and deleted_at is null;
  if not found or not can_manage_catalog(c.company_id) or not has_perm_company('products.edit', c.company_id) then raise exception 'PERM_DENIED'; end if;
  update product_categories x set position = r.rn from (
    select id, row_number() over (order by position, name) - 1 rn from product_categories where company_id = c.company_id and deleted_at is null) r
   where x.id = r.id;
  select * into c from product_categories where id = p_id;
  select * into o from product_categories where company_id = c.company_id and deleted_at is null and position = c.position + sign(p_dir)::int;
  if found then
    update product_categories set position = c.position where id = o.id;
    update product_categories set position = o.position where id = c.id;
  end if;
end $$;

-- FUNCTION: product_categories_list(uuid)
CREATE FUNCTION public.product_categories_list(p_company uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not exists (select 1 from companies c where c.id = p_company and (is_org_member(c.org_id) or is_platform_admin())) then raise exception 'PERM_DENIED'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name,
            'n', (select count(distinct coalesce(lower(p.model), p.id::text)) from products p where p.category_id = c.id and p.deleted_at is null and p.is_active)) order by c.position, c.name)
          from product_categories c where c.company_id = p_company and c.deleted_at is null), '[]'::jsonb);
end $$;

-- FUNCTION: products_admin(uuid)
CREATE FUNCTION public.products_admin(p_company uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not can_manage_catalog(p_company) then raise exception 'Sin permiso'; end if;
  return jsonb_build_object(
    'branches', (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name) order by b.code), '[]'::jsonb)
                   from branches b where b.company_id = p_company and b.deleted_at is null and b.is_active),
    'products', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'id', p.id, 'sku', p.sku, 'name', p.name, 'price', p.unit_price, 'currency', p.currency,
               'model', p.model, 'size', p.size, 'color', p.color, 'type', p.product_type, 'track', p.track_stock, 'unit', p.unit, 'active', p.is_active,
               'cost', p.cost, 'category', p.category_id, 'photo', p.photo_path,
               'barcode', p.barcode, 'fractional', p.fractional, 'wholesale', p.wholesale_price,
               'ingredient', p.active_ingredient, 'lab', p.laboratory, 'rx', p.rx_required, 'controlled', p.controlled,
               'pack_units', p.pack_units, 'pack_price', p.pack_price,
               'recipe_n', (select count(*) from recipes r where r.product_id = p.id),
               'recipe_cost', (select round(sum(r.qty * coalesce(i.cost, 0)), 2) from recipes r join products i on i.id = r.ingredient_id where r.product_id = p.id),
               'stock', (select coalesce(jsonb_object_agg(w.branch_id, s.qty), '{}'::jsonb)
                           from stock_levels s join warehouses w on w.id = s.warehouse_id
                          where s.product_id = p.id and w.is_default))
             order by p.is_active desc, p.name), '[]'::jsonb)
        from products p
       where p.company_id = p_company and p.deleted_at is null and p.product_type in ('good', 'service', 'ingredient', 'combo'))
  );
end $$;

-- FUNCTION: save_product(uuid, uuid, text, numeric, public.product_type, boolean, text, text, boolean)
CREATE FUNCTION public.save_product(p_id uuid, p_company uuid, p_name text, p_price numeric, p_type public.product_type DEFAULT 'good'::public.product_type, p_track boolean DEFAULT false, p_sku text DEFAULT NULL::text, p_unit text DEFAULT 'unid'::text, p_active boolean DEFAULT true) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c companies%rowtype; v_id uuid; v_sku text;
begin
  select * into c from companies where id = p_company and deleted_at is null;
  if not found then raise exception 'Empresa inexistente'; end if;
  if not can_manage_catalog(c.id) then raise exception 'Sin permiso para editar productos'; end if; if not has_perm_company(case when p_id is null then 'products.create' else 'products.edit' end, c.id) then raise exception 'PERM_DENIED'; end if; if p_id is not null and exists (select 1 from products x where x.id = p_id and x.unit_price is distinct from p_price) and not has_perm_company('products.price', c.id) then raise exception 'PERM_DENIED'; end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'Indique el nombre'; end if;
  if p_price is null or p_price < 0 then raise exception 'Precio inválido'; end if;
  if p_type not in ('good', 'service', 'ingredient', 'combo') then raise exception 'Tipo no permitido aquí'; end if;

  v_sku := nullif(upper(trim(coalesce(p_sku, ''))), '');

  if p_id is null then
    if v_sku is null then
      v_sku := 'P' || lpad((select count(*) + 1 from products where company_id = c.id)::text, 5, '0');
      while exists (select 1 from products where company_id = c.id and sku = v_sku) loop
        v_sku := 'P' || lpad((floor(random() * 99999) + 1)::int::text, 5, '0');
      end loop;
    end if;
    insert into products (org_id, company_id, sku, name, unit_price, currency, tax_rate,
                          product_type, track_stock, unit, is_active, created_by, is_sellable)
    values (c.org_id, c.id, v_sku, trim(p_name), round(p_price, 2), c.base_currency, 0,
            p_type, p_type = 'ingredient' or (p_type = 'good' and p_track), coalesce(nullif(trim(p_unit), ''), 'unid'), p_active, auth.uid(), p_type <> 'ingredient')
    returning id into v_id;
  else
    update products
       set name = trim(p_name), unit_price = round(p_price, 2), product_type = p_type,
           track_stock = p_type = 'ingredient' or (p_type = 'good' and p_track), is_sellable = p_type <> 'ingredient',
           unit = coalesce(nullif(trim(p_unit), ''), unit), is_active = p_active,
           sku = coalesce(v_sku, sku)
     where id = p_id and company_id = c.id and deleted_at is null
    returning id into v_id;
    if v_id is null then raise exception 'Producto inexistente'; end if;
  end if;
  return v_id;
end $$;

-- FUNCTION: save_product_category(uuid, uuid, text)
CREATE FUNCTION public.save_product_category(p_company uuid, p_id uuid, p_name text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_org uuid; v_id uuid; v_name text := left(trim(coalesce(p_name, '')), 40);
begin
  select org_id into v_org from companies where id = p_company and deleted_at is null;
  if v_org is null or not can_manage_catalog(p_company) or not (has_perm_company('products.create', p_company) or has_perm_company('products.edit', p_company)) then raise exception 'PERM_DENIED'; end if;
  if v_name = '' then raise exception 'Indique el nombre'; end if;
  if exists (select 1 from product_categories where company_id = p_company and deleted_at is null and lower(name) = lower(v_name) and id is distinct from p_id) then
    raise exception 'CATEGORY_EXISTS';
  end if;
  if p_id is null then
    if (select count(*) from product_categories where company_id = p_company and deleted_at is null) >= 60 then raise exception 'CATEGORY_LIMIT'; end if;
    insert into product_categories (org_id, company_id, name, position)
    values (v_org, p_company, v_name, coalesce((select max(position) + 1 from product_categories where company_id = p_company and deleted_at is null), 0))
    returning id into v_id;
  else
    update product_categories set name = v_name where id = p_id and company_id = p_company and deleted_at is null returning id into v_id;
    if v_id is null then raise exception 'Categoría inexistente'; end if;
  end if;
  return v_id;
end $$;

-- FUNCTION: set_product_category(uuid, uuid)
CREATE FUNCTION public.set_product_category(p_product uuid, p_category uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare p products%rowtype;
begin
  select * into p from products where id = p_product and deleted_at is null;
  if not found or not can_manage_catalog(p.company_id) or not has_perm_company('products.edit', p.company_id) then raise exception 'PERM_DENIED'; end if;
  if p_category is not null and not exists (select 1 from product_categories where id = p_category and company_id = p.company_id and deleted_at is null) then
    raise exception 'Categoría inexistente';
  end if;
  update products set category_id = p_category where id = p.id;
end $$;

-- FUNCTION: set_product_cost(uuid, numeric)
CREATE FUNCTION public.set_product_cost(p_product uuid, p_cost numeric) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare p products%rowtype;
begin
  select * into p from products where id = p_product and deleted_at is null;
  if not found or not can_manage_catalog(p.company_id) or not has_perm_company('products.edit', p.company_id) then raise exception 'PERM_DENIED'; end if;
  if p_cost is null or p_cost < 0 then raise exception 'Monto inválido'; end if;
  update products set cost = round(p_cost, 4) where id = p.id;
end $$;

-- FUNCTION: set_product_pharma_info(uuid, text, text, boolean, boolean, integer, numeric)
CREATE FUNCTION public.set_product_pharma_info(p_product uuid, p_ingredient text, p_lab text, p_rx boolean, p_controlled boolean, p_pack_units integer, p_pack_price numeric) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare pr products%rowtype; v_ing text := nullif(trim(coalesce(p_ingredient, '')), ''); v_lab text := nullif(trim(coalesce(p_lab, '')), '');
        v_units integer := p_pack_units; v_price numeric := round(p_pack_price, 2); v_ctrl boolean := coalesce(p_controlled, false);
begin
  select * into pr from products where id = p_product and deleted_at is null;
  if not found then raise exception 'Producto inexistente'; end if;
  if not can_manage_catalog(pr.company_id) or not has_perm_company('products.edit', pr.company_id) then raise exception 'PERM_DENIED'; end if;
  if v_ing is not null and length(v_ing) > 120 or v_lab is not null and length(v_lab) > 80 then raise exception 'Texto demasiado largo'; end if;
  -- Caja: solo productos (no servicios, combos, insumos ni equipos con IMEI), con unidades y precio
  if pr.product_type <> 'good' or pr.serialized then v_units := null; v_price := null; end if;
  if (v_units is null) <> (v_price is null) then raise exception 'PACK_INCOMPLETE'; end if;
  if v_units is not null and (v_units < 2 or v_units > 10000) then raise exception 'PACK_UNITS'; end if;
  if v_price is not null and v_price < 0 then raise exception 'Precio inválido'; end if;
  if pr.pack_price is distinct from v_price and not (pr.created_at > now() - interval '10 minutes' and pr.created_by = auth.uid())
     and not has_perm_company('products.price', pr.company_id) then raise exception 'PERM_DENIED'; end if;
  update products
     set active_ingredient = v_ing, laboratory = v_lab,
         -- El controlado siempre pide receta
         rx_required = coalesce(p_rx, false) or v_ctrl, controlled = v_ctrl,
         pack_units = v_units, pack_price = v_price
   where id = pr.id;
end $$;

-- FUNCTION: set_product_photo(uuid, text)
CREATE FUNCTION public.set_product_photo(p_product uuid, p_path text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare pr products%rowtype;
begin
  select * into pr from products where id = p_product and deleted_at is null;
  if not found or not (store_perm('store.photo', pr.company_id) or has_perm_company('inv.photo', pr.company_id)) then raise exception 'PERM_DENIED'; end if;
  if p_path is not null and (split_part(p_path, '/', 1) <> pr.org_id::text or split_part(p_path, '/', 2) <> pr.company_id::text) then raise exception 'Ruta inválida'; end if;
  if pr.model is not null then update products set photo_path = p_path where company_id = pr.company_id and model = pr.model and deleted_at is null;
  else update products set photo_path = p_path where id = pr.id; end if;
end $$;

-- FUNCTION: set_product_sale_info(uuid, text, boolean, numeric)
CREATE FUNCTION public.set_product_sale_info(p_product uuid, p_barcode text, p_fractional boolean, p_wholesale numeric) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $_$
declare pr products%rowtype; v_barcode text := nullif(trim(coalesce(p_barcode, '')), ''); v_whole numeric := round(p_wholesale, 2);
begin
  select * into pr from products where id = p_product and deleted_at is null;
  if not found then raise exception 'Producto inexistente'; end if;
  if not can_manage_catalog(pr.company_id) or not has_perm_company('products.edit', pr.company_id) then raise exception 'PERM_DENIED'; end if;
  if pr.wholesale_price is distinct from v_whole and not (pr.created_at > now() - interval '10 minutes' and pr.created_by = auth.uid())
     and not has_perm_company('products.price', pr.company_id) then raise exception 'PERM_DENIED'; end if;
  if v_whole is not null and v_whole < 0 then raise exception 'Precio inválido'; end if;
  if v_barcode is not null and (length(v_barcode) > 64 or v_barcode !~ '^[0-9A-Za-z.\-_/ ]+$') then raise exception 'BARCODE_INVALID'; end if;
  if v_barcode is not null and exists (select 1 from products x where x.company_id = pr.company_id and x.barcode = v_barcode and x.id <> pr.id) then
    raise exception 'BARCODE_TAKEN';
  end if;
  update products
     set barcode = v_barcode,
         -- Venta fraccionada: solo productos (no servicios, combos, insumos ni equipos con IMEI)
         fractional = coalesce(p_fractional, false) and product_type = 'good' and not serialized,
         wholesale_price = case when product_type in ('good', 'combo') then v_whole end
   where id = pr.id;
end $_$;

-- ======================================================================
-- Triggers
-- ======================================================================

-- TRIGGER: product_categories cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.product_categories FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: products cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.products FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: product_categories product_categories_audit
CREATE TRIGGER product_categories_audit AFTER INSERT OR DELETE OR UPDATE ON public.product_categories FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: products products_audit
CREATE TRIGGER products_audit AFTER INSERT OR DELETE OR UPDATE ON public.products FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- TRIGGER: products products_updated_at
CREATE TRIGGER products_updated_at BEFORE UPDATE ON public.products FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ======================================================================
-- Seguridad por fila (RLS)
-- ======================================================================

-- POLICY: product_categories categories_read
CREATE POLICY categories_read ON public.product_categories FOR SELECT TO authenticated USING ((public.is_company_member(company_id) OR public.has_support_grant(org_id)));

-- POLICY: product_categories categories_update
CREATE POLICY categories_update ON public.product_categories FOR UPDATE TO authenticated USING (public.has_company_role(company_id, '{supervisor,storekeeper}'::public.app_role[])) WITH CHECK (public.has_company_role(company_id, '{supervisor,storekeeper}'::public.app_role[]));

-- POLICY: product_categories categories_write
CREATE POLICY categories_write ON public.product_categories FOR INSERT TO authenticated WITH CHECK (public.has_company_role(company_id, '{supervisor,storekeeper}'::public.app_role[]));

-- ROW SECURITY: product_categories
ALTER TABLE public.product_categories ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: products
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;

-- POLICY: products products_insert
CREATE POLICY products_insert ON public.products FOR INSERT TO authenticated WITH CHECK ((public.is_org_owner(org_id) OR public.has_company_role(company_id, '{supervisor,storekeeper}'::public.app_role[])));

-- POLICY: products products_read
CREATE POLICY products_read ON public.products FOR SELECT TO authenticated USING ((public.is_company_member(company_id) OR public.has_support_grant(org_id)));

-- POLICY: products products_update
CREATE POLICY products_update ON public.products FOR UPDATE TO authenticated USING ((public.is_org_owner(org_id) OR public.has_company_role(company_id, '{supervisor,storekeeper}'::public.app_role[]))) WITH CHECK ((public.is_org_owner(org_id) OR public.has_company_role(company_id, '{supervisor,storekeeper}'::public.app_role[])));

-- ======================================================================
-- Permisos (GRANT/REVOKE)
-- ======================================================================

-- ACL: TABLE products
GRANT ALL ON TABLE public.products TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.products TO authenticated;

-- ACL: FUNCTION branch_cats(p_branch uuid)
REVOKE ALL ON FUNCTION public.branch_cats(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.branch_cats(p_branch uuid) TO service_role;

-- ACL: FUNCTION can_manage_catalog(p_company uuid)
REVOKE ALL ON FUNCTION public.can_manage_catalog(p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_manage_catalog(p_company uuid) TO service_role;

-- ACL: FUNCTION can_set_product_photo(p_company uuid)
REVOKE ALL ON FUNCTION public.can_set_product_photo(p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_set_product_photo(p_company uuid) TO authenticated;
GRANT ALL ON FUNCTION public.can_set_product_photo(p_company uuid) TO service_role;

-- ACL: FUNCTION category_modules(p_cat text)
REVOKE ALL ON FUNCTION public.category_modules(p_cat text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.category_modules(p_cat text) TO authenticated;
GRANT ALL ON FUNCTION public.category_modules(p_cat text) TO service_role;

-- ACL: FUNCTION delete_product(p_product uuid)
REVOKE ALL ON FUNCTION public.delete_product(p_product uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.delete_product(p_product uuid) TO authenticated;
GRANT ALL ON FUNCTION public.delete_product(p_product uuid) TO service_role;

-- ACL: FUNCTION delete_product_category(p_id uuid)
REVOKE ALL ON FUNCTION public.delete_product_category(p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.delete_product_category(p_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.delete_product_category(p_id uuid) TO service_role;

-- ACL: FUNCTION move_product_category(p_id uuid, p_dir integer)
REVOKE ALL ON FUNCTION public.move_product_category(p_id uuid, p_dir integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.move_product_category(p_id uuid, p_dir integer) TO authenticated;
GRANT ALL ON FUNCTION public.move_product_category(p_id uuid, p_dir integer) TO service_role;

-- ACL: FUNCTION product_categories_list(p_company uuid)
REVOKE ALL ON FUNCTION public.product_categories_list(p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.product_categories_list(p_company uuid) TO authenticated;
GRANT ALL ON FUNCTION public.product_categories_list(p_company uuid) TO service_role;

-- ACL: FUNCTION products_admin(p_company uuid)
REVOKE ALL ON FUNCTION public.products_admin(p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.products_admin(p_company uuid) TO authenticated;
GRANT ALL ON FUNCTION public.products_admin(p_company uuid) TO service_role;

-- ACL: FUNCTION save_product(p_id uuid, p_company uuid, p_name text, p_price numeric, p_type public.product_type, p_track boolean, p_sku text, p_unit text, p_active boolean)
REVOKE ALL ON FUNCTION public.save_product(p_id uuid, p_company uuid, p_name text, p_price numeric, p_type public.product_type, p_track boolean, p_sku text, p_unit text, p_active boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.save_product(p_id uuid, p_company uuid, p_name text, p_price numeric, p_type public.product_type, p_track boolean, p_sku text, p_unit text, p_active boolean) TO authenticated;
GRANT ALL ON FUNCTION public.save_product(p_id uuid, p_company uuid, p_name text, p_price numeric, p_type public.product_type, p_track boolean, p_sku text, p_unit text, p_active boolean) TO service_role;

-- ACL: FUNCTION save_product_category(p_company uuid, p_id uuid, p_name text)
REVOKE ALL ON FUNCTION public.save_product_category(p_company uuid, p_id uuid, p_name text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.save_product_category(p_company uuid, p_id uuid, p_name text) TO authenticated;
GRANT ALL ON FUNCTION public.save_product_category(p_company uuid, p_id uuid, p_name text) TO service_role;

-- ACL: FUNCTION set_product_category(p_product uuid, p_category uuid)
REVOKE ALL ON FUNCTION public.set_product_category(p_product uuid, p_category uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_product_category(p_product uuid, p_category uuid) TO authenticated;
GRANT ALL ON FUNCTION public.set_product_category(p_product uuid, p_category uuid) TO service_role;

-- ACL: FUNCTION set_product_cost(p_product uuid, p_cost numeric)
REVOKE ALL ON FUNCTION public.set_product_cost(p_product uuid, p_cost numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_product_cost(p_product uuid, p_cost numeric) TO authenticated;
GRANT ALL ON FUNCTION public.set_product_cost(p_product uuid, p_cost numeric) TO service_role;

-- ACL: FUNCTION set_product_pharma_info(p_product uuid, p_ingredient text, p_lab text, p_rx boolean, p_controlled boolean, p_pack_units integer, p_pack_price numeric)
REVOKE ALL ON FUNCTION public.set_product_pharma_info(p_product uuid, p_ingredient text, p_lab text, p_rx boolean, p_controlled boolean, p_pack_units integer, p_pack_price numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_product_pharma_info(p_product uuid, p_ingredient text, p_lab text, p_rx boolean, p_controlled boolean, p_pack_units integer, p_pack_price numeric) TO authenticated;
GRANT ALL ON FUNCTION public.set_product_pharma_info(p_product uuid, p_ingredient text, p_lab text, p_rx boolean, p_controlled boolean, p_pack_units integer, p_pack_price numeric) TO service_role;

-- ACL: FUNCTION set_product_photo(p_product uuid, p_path text)
REVOKE ALL ON FUNCTION public.set_product_photo(p_product uuid, p_path text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_product_photo(p_product uuid, p_path text) TO authenticated;
GRANT ALL ON FUNCTION public.set_product_photo(p_product uuid, p_path text) TO service_role;

-- ACL: FUNCTION set_product_sale_info(p_product uuid, p_barcode text, p_fractional boolean, p_wholesale numeric)
REVOKE ALL ON FUNCTION public.set_product_sale_info(p_product uuid, p_barcode text, p_fractional boolean, p_wholesale numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_product_sale_info(p_product uuid, p_barcode text, p_fractional boolean, p_wholesale numeric) TO authenticated;
GRANT ALL ON FUNCTION public.set_product_sale_info(p_product uuid, p_barcode text, p_fractional boolean, p_wholesale numeric) TO service_role;

-- ACL: TABLE product_categories
GRANT ALL ON TABLE public.product_categories TO authenticated;
GRANT ALL ON TABLE public.product_categories TO service_role;
