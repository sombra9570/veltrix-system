-- Tiendas de ropa (modelos con tallas y colores): el modelo se ve en Productos como una sola prenda,
-- con su categoría, precio, foto y nombre editables para todas sus tallas y colores a la vez.
-- El stock de cada talla y color sigue en Inventario.
create or replace function public.update_product_model(p_company uuid, p_model text, p_name text, p_price numeric, p_category uuid)
 returns int language plpgsql security definer set search_path to 'public'
as $function$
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
  -- Cambiar el precio pide su propio permiso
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
end $function$;
revoke all on function public.update_product_model(uuid, text, text, numeric, uuid) from public, anon;
grant execute on function public.update_product_model(uuid, text, text, numeric, uuid) to authenticated;

-- En la barra de categorías un modelo cuenta como una sola prenda (no una por talla y color)
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.product_categories_list(uuid)'::regprocedure);
  n := regexp_replace(d, 'count\(p\.id\)', 'count(distinct coalesce(lower(p.model), p.id::text))');
  if n = d then n := regexp_replace(d, 'count\(\*\)', 'count(distinct coalesce(lower(p.model), p.id::text))'); end if;
  assert n <> d, 'conteo'; execute n;
end $mig$;
