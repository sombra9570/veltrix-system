-- Opciones del plato (término de la carne, tamaño, extras con precio, "sin cebolla"…)
-- Grupos de opciones por empresa, ligados a productos; al pedir se eligen y suman al precio.
-- Se usan en Mesas, Vender y el menú QR. La cocina las ve en la comanda.

alter table modifier_groups add column if not exists sort int not null default 0;
alter table modifier_options add column if not exists sort int not null default 0;
create index if not exists modifier_options_group_idx on modifier_options (group_id);
create index if not exists product_modifier_groups_product_idx on product_modifier_groups (product_id);
create unique index if not exists product_modifier_groups_uq on product_modifier_groups (product_id, group_id);

-- Revisa las opciones elegidas para un producto: devuelve {delta, label, ids} o rechaza
create or replace function public.item_options_check(p_product uuid, p_options jsonb)
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $$
declare v_ids uuid[] := '{}'; v_name text; g record; n int; v_bad int;
begin
  if p_options is not null and jsonb_typeof(p_options) = 'array' then
    select coalesce(array_agg(distinct x::uuid), '{}') into v_ids from jsonb_array_elements_text(p_options) x;
  end if;
  select name into v_name from products where id = p_product;
  -- toda opción elegida debe ser de un grupo del producto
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

-- Grupos del producto para las pantallas de pedido
create or replace function public.product_mods_json(p_product uuid)
 returns jsonb language sql stable security definer set search_path to 'public'
as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', mg.id, 'name', mg.name, 'min', mg.min_select, 'max', mg.max_select,
           'options', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'name', o.name, 'price', o.price_delta) order by o.sort, o.name), '[]'::jsonb)
                         from modifier_options o where o.group_id = mg.id))
         order by mg.sort, mg.name), '[]'::jsonb)
    from product_modifier_groups pg join modifier_groups mg on mg.id = pg.group_id
   where pg.product_id = p_product
     and exists (select 1 from modifier_options o where o.group_id = mg.id);
$$;

-- Administración (quien puede editar productos)
create or replace function public.modifier_groups_admin(p_company uuid)
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $$
begin
  if not can_manage_catalog(p_company) then raise exception 'PERM_DENIED'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', mg.id, 'name', mg.name, 'min', mg.min_select, 'max', mg.max_select,
      'options', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'name', o.name, 'price', o.price_delta) order by o.sort, o.name), '[]'::jsonb)
                    from modifier_options o where o.group_id = mg.id),
      'products', (select coalesce(jsonb_agg(pg.product_id), '[]'::jsonb) from product_modifier_groups pg
                    join products p on p.id = pg.product_id and p.deleted_at is null where pg.group_id = mg.id))
    order by mg.sort, mg.name) from modifier_groups mg where mg.company_id = p_company), '[]'::jsonb);
end $$;

create or replace function public.save_modifier_group(p_company uuid, p_id uuid, p_name text, p_min int, p_max int, p_options jsonb, p_products uuid[])
 returns uuid language plpgsql security definer set search_path to 'public'
as $$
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
  -- Opciones quitadas: las ya vendidas quedan en el historial con su nombre
  update order_item_modifiers set option_id = null where option_id in (select id from modifier_options where group_id = v_id and id <> all(v_keep));
  delete from modifier_options where group_id = v_id and id <> all(v_keep);
  -- Productos que llevan este grupo
  if p_products is not null then
    delete from product_modifier_groups where group_id = v_id and product_id <> all(p_products);
    insert into product_modifier_groups (org_id, product_id, group_id)
    select c.org_id, p.id, v_id from products p where p.id = any(p_products) and p.company_id = c.id and p.deleted_at is null
    on conflict (product_id, group_id) do nothing;
  end if;
  return v_id;
end $$;

create or replace function public.delete_modifier_group(p_id uuid)
 returns void language plpgsql security definer set search_path to 'public'
as $$
declare g modifier_groups%rowtype;
begin
  select * into g from modifier_groups where id = p_id;
  if not found or not can_manage_catalog(g.company_id) or not has_perm_company('products.edit', g.company_id) then raise exception 'PERM_DENIED'; end if;
  update order_item_modifiers set option_id = null where option_id in (select id from modifier_options where group_id = g.id);
  delete from product_modifier_groups where group_id = g.id;
  delete from modifier_groups where id = g.id;
end $$;

alter table order_item_modifiers alter column option_id drop not null;

revoke all on function public.item_options_check(uuid, jsonb) from public, anon, authenticated;
revoke all on function public.product_mods_json(uuid) from public, anon, authenticated;
revoke all on function public.modifier_groups_admin(uuid) from public, anon;
revoke all on function public.save_modifier_group(uuid, uuid, text, int, int, jsonb, uuid[]) from public, anon;
revoke all on function public.delete_modifier_group(uuid) from public, anon;
grant execute on function public.modifier_groups_admin(uuid) to authenticated;
grant execute on function public.save_modifier_group(uuid, uuid, text, int, int, jsonb, uuid[]) to authenticated;
grant execute on function public.delete_modifier_group(uuid) to authenticated;

-- Mesas: cada ítem puede traer sus opciones
create or replace function public.add_table_items(p_order uuid, p_items jsonb, p_client uuid DEFAULT NULL::uuid)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare o orders%rowtype; it jsonb; pr products%rowtype; v_qty numeric; v_new int; v_opt jsonb; v_item uuid;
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
  for it in select * from jsonb_array_elements(p_items) loop
    v_qty := (it->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 or v_qty > 1000 then raise exception 'Cantidad inválida'; end if;
    select * into pr from products
     where id = (it->>'product_id')::uuid and company_id = o.company_id and is_active and is_sellable and deleted_at is null;
    if not found then raise exception 'Producto no disponible'; end if;
    if pr.sold_out then raise exception 'SOLD_OUT:%', pr.name; end if;
    v_opt := item_options_check(pr.id, it->'options');
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate, notes)
    values (o.org_id, o.id, pr.id, pr.name || coalesce(' · ' || (v_opt->>'label'), ''), v_qty,
            pr.unit_price + (v_opt->>'delta')::numeric, pr.tax_rate,
            nullif(left(trim(coalesce(it->>'notes', '')), 200), ''))
    returning id into v_item;
    insert into order_item_modifiers (org_id, order_item_id, option_id, name, price_delta)
    select o.org_id, v_item, mo.id, mo.name, mo.price_delta from modifier_options mo
     where mo.id in (select x::uuid from jsonb_array_elements_text(v_opt->'ids') x);
  end loop;
end $function$;

-- Vender (mostrador): igual, con opciones por ítem
create or replace function public.create_sale(p_branch uuid, p_items jsonb, p_notes text, p_discount numeric DEFAULT 0)
 returns uuid language plpgsql security definer set search_path to 'public'
as $function$
declare b branches%rowtype; v_cur char(3); v_order uuid; v_customer uuid; it jsonb; pr products%rowtype; v_qty numeric;
  v_pct numeric := coalesce(p_discount, 0); v_cap numeric; v_full numeric := 0; v_net numeric := 0; v_price numeric;
  v_opt jsonb; v_base numeric; v_item uuid;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found then raise exception 'Sucursal inexistente'; end if;
  if not can_sell(b.id) then raise exception 'Sin permiso para vender en esta sucursal'; end if;
  if not org_writable(b.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'El pedido no tiene ítems'; end if;
  if jsonb_array_length(p_items) > 200 then raise exception 'Demasiados ítems en un solo pedido'; end if;
  if v_pct < 0 or v_pct >= 100 then raise exception 'Descuento inválido'; end if;
  if v_pct > 0 then
    v_cap := my_limit('discount_pct', b.id);
    if v_cap is not null and v_pct > v_cap then raise exception 'DISCOUNT_OVER_LIMIT:%', v_cap; end if;
  end if;
  select base_currency into v_cur from companies where id = b.company_id;
  v_customer := walk_in_customer(b.id);
  perform ensure_default_warehouse(b.id);
  insert into orders (branch_id, customer_id, vendor_id, payment_condition, currency, order_type, notes)
  values (b.id, v_customer, auth.uid(), 'cash', v_cur, 'counter',
          nullif(concat_ws(' · ', nullif(trim(coalesce(p_notes, '')), ''), case when v_pct > 0 then 'Descuento ' || v_pct || '%' end), ''))
  returning id into v_order;
  for it in select * from jsonb_array_elements(p_items) loop
    v_qty := (it->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 or v_qty > 100000 then raise exception 'Cantidad inválida'; end if;
    select * into pr from products where id = (it->>'product_id')::uuid and company_id = b.company_id and is_active and is_sellable and deleted_at is null;
    if not found then raise exception 'Producto no disponible'; end if;
    v_opt := item_options_check(pr.id, it->'options');
    v_base := pr.unit_price + (v_opt->>'delta')::numeric;
    v_price := round(v_base * (1 - v_pct / 100), 2);
    v_full := v_full + v_qty * v_base; v_net := v_net + v_qty * v_price;
    insert into order_items (org_id, order_id, product_id, description, qty, unit_price, tax_rate)
    values (b.org_id, v_order, pr.id, pr.name || coalesce(' · ' || (v_opt->>'label'), ''), v_qty, v_price, pr.tax_rate)
    returning id into v_item;
    insert into order_item_modifiers (org_id, order_item_id, option_id, name, price_delta)
    select b.org_id, v_item, mo.id, mo.name, mo.price_delta from modifier_options mo
     where mo.id in (select x::uuid from jsonb_array_elements_text(v_opt->'ids') x);
  end loop;
  update orders set status = 'confirmed' where id = v_order;
  if v_pct > 0 then
    insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
    values (b.org_id, b.id, 'orders', v_order, 'sale_discount', auth.uid(),
            jsonb_build_object('pct', v_pct, 'amount', round(v_full - v_net, 2)));
  end if;
  return v_order;
end $function$;

do $mig$
declare d text; n text;
begin
  -- Catálogo de Vender/Mesas: cada producto trae sus grupos de opciones
  d := pg_get_functiondef('public.pos_catalog(uuid)'::regprocedure);
  n := replace(d, $x$'unit', p.unit, 'sold_out', p.sold_out,$x$, $x$'unit', p.unit, 'sold_out', p.sold_out, 'mods', product_mods_json(p.id),$x$);
  assert n <> d, 'pos_catalog';
  execute n;

  -- Menú QR: también
  d := pg_get_functiondef('public.public_table_menu(text)'::regprocedure);
  n := replace(d, $x$'description', p.store_description, 'photo', p.photo_path, 'unit', p.unit,$x$,
                  $x$'description', p.store_description, 'photo', p.photo_path, 'unit', p.unit, 'mods', product_mods_json(p.id),$x$);
  assert n <> d, 'public_table_menu';
  execute n;

  -- Pedido QR: revisa las opciones y las guarda con su precio y nombre
  d := pg_get_functiondef('public.public_table_order(text,jsonb,text,text,text)'::regprocedure);
  n := replace(d, $x$v_wh uuid; v_stock numeric; v_id uuid;$x$, $x$v_wh uuid; v_stock numeric; v_id uuid; v_opt jsonb;$x$);
  n := replace(n, $x$    v_clean := v_clean || jsonb_build_array(jsonb_build_object(
      'product_id', pr.id, 'qty', v_qty, 'notes', nullif(left(trim(coalesce(it->>'notes', '')), 200), '')));$x$,
                  $x$    v_opt := item_options_check(pr.id, it->'options');
    v_clean := v_clean || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
      'product_id', pr.id, 'qty', v_qty, 'notes', nullif(left(trim(coalesce(it->>'notes', '')), 200), ''),
      'options', case when jsonb_array_length(v_opt->'ids') > 0 then v_opt->'ids' end,
      'label', v_opt->>'label', 'delta', nullif((v_opt->>'delta')::numeric, 0))));$x$);
  assert n <> d, 'public_table_order';
  execute n;

  -- Lista de pedidos QR y su total: con las opciones
  d := pg_get_functiondef('public.table_requests_list(uuid)'::regprocedure);
  n := replace(d, $x$jsonb_build_object('name', pr.name, 'qty', (i->>'qty')::numeric,
                         'price', pr.unit_price,$x$, $x$jsonb_build_object('name', pr.name || coalesce(' · ' || (i->>'label'), ''), 'qty', (i->>'qty')::numeric,
                         'price', pr.unit_price + coalesce((i->>'delta')::numeric, 0),$x$);
  n := replace(n, $x$'total', (select coalesce(sum(pr.unit_price * (i->>'qty')::numeric), 0)$x$,
                  $x$'total', (select coalesce(sum((pr.unit_price + coalesce((i->>'delta')::numeric, 0)) * (i->>'qty')::numeric), 0)$x$);
  assert n <> d, 'table_requests_list';
  execute n;

  d := pg_get_functiondef('public.public_table_status(text,uuid)'::regprocedure);
  n := replace(d, $x$select coalesce(sum(pr.unit_price * (i->>'qty')::numeric), 0) into v_total$x$,
                  $x$select coalesce(sum((pr.unit_price + coalesce((i->>'delta')::numeric, 0)) * (i->>'qty')::numeric), 0) into v_total$x$);
  assert n <> d, 'public_table_status';
  execute n;

  -- Cocina: las opciones ya van en el nombre del plato (no repetirlas)
  d := pg_get_functiondef('public.get_kitchen_queue(uuid,text)'::regprocedure);
  n := replace(d, $x$(select string_agg(m.name, ', ') from order_item_modifiers m where m.order_item_id = oi.id)$x$, $x$null::text$x$);
  assert n <> d, 'get_kitchen_queue';
  execute n;
end $mig$;
