-- Rubro moda (ropa, calzado, accesorios): prendas con tallas y colores
-- Generado desde la base de datos real por scripts/schema/dividir.py. No editar a mano:
-- los cambios se hacen con una migración nueva en supabase/migrations/.

-- ======================================================================
-- Funciones
-- ======================================================================

-- FUNCTION: delete_product_model(uuid, text)
CREATE FUNCTION public.delete_product_model(p_company uuid, p_model text) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare n int;
begin
  if not exists (select 1 from companies where id = p_company and deleted_at is null) or not can_manage_catalog(p_company) then raise exception 'Sin permiso'; end if;
  if not has_perm_company('products.delete', p_company) then raise exception 'PERM_DENIED'; end if;
  if exists (select 1 from products p join stock_levels s on s.product_id = p.id
              where p.company_id = p_company and p.deleted_at is null and lower(p.model) = lower(btrim(p_model)) and s.qty > 0) then
    raise exception 'HAS_STOCK';
  end if;
  update products set deleted_at = now(), is_active = false, in_store = false, updated_at = now()
   where company_id = p_company and deleted_at is null and lower(model) = lower(btrim(p_model));
  get diagnostics n = row_count;
  return n;
end $$;

-- FUNCTION: save_product_model(uuid, text, numeric, text[], text[], text, jsonb)
CREATE FUNCTION public.save_product_model(p_company uuid, p_model text, p_price numeric, p_sizes text[], p_colors text[], p_unit text, p_stock jsonb) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c companies%rowtype; s text; k text; sizes text[]; colors text[]; v_name text; v_sku text; made int := 0; v_model text := btrim(coalesce(p_model, ''));
        v_id uuid; v_q numeric; v_branch uuid; v_wh uuid; v_ref uuid := gen_random_uuid();
begin
  select * into c from companies where id = p_company and deleted_at is null;
  if not found then raise exception 'Empresa inexistente'; end if;
  if not can_manage_catalog(c.id) then raise exception 'Sin permiso para editar productos'; end if;
  if not has_perm_company('products.create', c.id) then raise exception 'PERM_DENIED'; end if;
  if not org_writable(c.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if v_model = '' then raise exception 'Indique el nombre del modelo'; end if;
  if p_price is null or p_price < 0 then raise exception 'Precio inválido'; end if;
  sizes := array(select distinct btrim(x) from unnest(coalesce(p_sizes, '{}')) x where btrim(x) <> '');
  colors := array(select distinct btrim(x) from unnest(coalesce(p_colors, '{}')) x where btrim(x) <> '');
  if cardinality(sizes) = 0 then sizes := array['']; end if;
  if cardinality(colors) = 0 then colors := array['']; end if;
  if cardinality(sizes) > 30 or cardinality(colors) > 30 or cardinality(sizes) * cardinality(colors) > 300 then raise exception 'Demasiadas variantes'; end if;
  if p_stock is not null and jsonb_typeof(p_stock) = 'object' and p_stock <> '{}'::jsonb then
    select b.id into v_branch from branches b where b.company_id = c.id and b.deleted_at is null and b.is_active order by b.code limit 1;
    if v_branch is not null then
      if not has_perm('inv.receive', v_branch) then raise exception 'PERM_DENIED'; end if;
      v_wh := ensure_default_warehouse(v_branch);
    end if;
  end if;
  foreach s in array sizes loop
    foreach k in array colors loop
      if exists (select 1 from products where company_id = c.id and deleted_at is null and lower(model) = lower(v_model)
                   and coalesce(size, '') = s and coalesce(color, '') = k) then continue; end if;
      v_name := v_model || case when s <> '' then ' · ' || s else '' end || case when k <> '' then ' · ' || k else '' end;
      v_sku := upper(left(regexp_replace(v_model, '[^A-Za-z0-9]', '', 'g'), 4)) || '-' || upper(regexp_replace(s, '[^A-Za-z0-9]', '', 'g')) || '-' || upper(left(regexp_replace(k, '[^A-Za-z0-9]', '', 'g'), 3));
      while exists (select 1 from products where company_id = c.id and sku = v_sku) loop
        v_sku := v_sku || floor(random() * 9)::int::text;
      end loop;
      insert into products (org_id, company_id, sku, name, unit_price, currency, tax_rate, product_type, track_stock, unit, is_active, created_by, model, size, color)
      values (c.org_id, c.id, v_sku, v_name, round(p_price, 2), c.base_currency, 0, 'good', true, coalesce(nullif(btrim(p_unit), ''), 'unid'), true, auth.uid(), v_model, nullif(s, ''), nullif(k, ''))
      returning id into v_id;
      made := made + 1;
      if v_wh is not null then
        v_q := floor(coalesce(nullif(p_stock ->> (s || '|' || k), '')::numeric, 0));
        if v_q > 0 then perform post_stock(v_branch, v_wh, v_id, v_q, 'purchase', 0, 'manual_entry', v_ref, null); end if;
      end if;
    end loop;
  end loop;
  return made;
end $$;

-- FUNCTION: set_model_photo(uuid, text, text)
CREATE FUNCTION public.set_model_photo(p_company uuid, p_model text, p_path text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_org uuid;
begin
  if not can_set_product_photo(p_company) then raise exception 'PERM_DENIED'; end if;
  select org_id into v_org from products where company_id = p_company and model = p_model and deleted_at is null limit 1;
  if v_org is null then raise exception 'PERM_DENIED'; end if;
  if p_path is not null and (split_part(p_path, '/', 1) <> v_org::text or split_part(p_path, '/', 2) <> p_company::text) then raise exception 'Ruta inválida'; end if;
  update products set photo_path = p_path where company_id = p_company and model = p_model and deleted_at is null;
end $$;

-- FUNCTION: update_product_model(uuid, text, text, numeric, uuid)
CREATE FUNCTION public.update_product_model(p_company uuid, p_model text, p_name text, p_price numeric, p_category uuid) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c companies%rowtype; v_old text := btrim(coalesce(p_model, '')); v_new text := btrim(coalesce(p_name, '')); n int; v_price numeric;
begin
  select * into c from companies where id = p_company and deleted_at is null;
  if not found then raise exception 'Empresa inexistente'; end if;
  if not can_manage_catalog(c.id) or not has_perm_company('products.edit', c.id) then raise exception 'PERM_DENIED'; end if;
  if not org_writable(c.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if v_old = '' or v_new = '' then raise exception 'Indique el nombre del modelo'; end if;
  if p_price is null or p_price < 0 then raise exception 'Precio inválido'; end if;
  if p_category is not null and not exists (select 1 from product_categories where id = p_category and company_id = c.id and deleted_at is null) then
    raise exception 'PERM_DENIED';
  end if;
  select min(unit_price) into v_price from products where company_id = c.id and deleted_at is null and lower(model) = lower(v_old);
  if v_price is null then raise exception 'Modelo inexistente'; end if;
  if exists (select 1 from products where company_id = c.id and deleted_at is null and lower(model) = lower(v_old) and unit_price <> round(p_price, 2))
     and not has_perm_company('products.price', c.id) then raise exception 'PERM_DENIED'; end if;
  if lower(v_new) <> lower(v_old) and exists (select 1 from products where company_id = c.id and deleted_at is null and lower(model) = lower(v_new)) then
    raise exception 'MODEL_EXISTS';
  end if;
  update products set
      model = v_new,
      name = v_new || case when size is not null then ' · ' || size else '' end || case when color is not null then ' · ' || color else '' end,
      unit_price = round(p_price, 2),
      category_id = p_category
   where company_id = c.id and deleted_at is null and lower(model) = lower(v_old);
  get diagnostics n = row_count;
  return n;
end $$;

-- ======================================================================
-- Permisos (GRANT/REVOKE)
-- ======================================================================

-- ACL: FUNCTION delete_product_model(p_company uuid, p_model text)
REVOKE ALL ON FUNCTION public.delete_product_model(p_company uuid, p_model text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.delete_product_model(p_company uuid, p_model text) TO authenticated;
GRANT ALL ON FUNCTION public.delete_product_model(p_company uuid, p_model text) TO service_role;

-- ACL: FUNCTION save_product_model(p_company uuid, p_model text, p_price numeric, p_sizes text[], p_colors text[], p_unit text, p_stock jsonb)
REVOKE ALL ON FUNCTION public.save_product_model(p_company uuid, p_model text, p_price numeric, p_sizes text[], p_colors text[], p_unit text, p_stock jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.save_product_model(p_company uuid, p_model text, p_price numeric, p_sizes text[], p_colors text[], p_unit text, p_stock jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.save_product_model(p_company uuid, p_model text, p_price numeric, p_sizes text[], p_colors text[], p_unit text, p_stock jsonb) TO service_role;

-- ACL: FUNCTION set_model_photo(p_company uuid, p_model text, p_path text)
REVOKE ALL ON FUNCTION public.set_model_photo(p_company uuid, p_model text, p_path text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_model_photo(p_company uuid, p_model text, p_path text) TO authenticated;
GRANT ALL ON FUNCTION public.set_model_photo(p_company uuid, p_model text, p_path text) TO service_role;

-- ACL: FUNCTION update_product_model(p_company uuid, p_model text, p_name text, p_price numeric, p_category uuid)
REVOKE ALL ON FUNCTION public.update_product_model(p_company uuid, p_model text, p_name text, p_price numeric, p_category uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.update_product_model(p_company uuid, p_model text, p_name text, p_price numeric, p_category uuid) TO authenticated;
GRANT ALL ON FUNCTION public.update_product_model(p_company uuid, p_model text, p_name text, p_price numeric, p_category uuid) TO service_role;
