do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.products_admin(uuid)'::regprocedure);
  n := replace(d, $x$'type', p.product_type, 'track', p.track_stock, 'unit', p.unit, 'active', p.is_active,$x$,
                  $x$'type', p.product_type, 'track', p.track_stock, 'unit', p.unit, 'active', p.is_active,
               'cost', p.cost,
               'recipe_n', (select count(*) from recipes r where r.product_id = p.id),
               'recipe_cost', (select round(sum(r.qty * coalesce(i.cost, 0)), 2) from recipes r join products i on i.id = r.ingredient_id where r.product_id = p.id),$x$);
  n := replace(n, $x$p.product_type in ('good', 'service'))$x$, $x$p.product_type in ('good', 'service', 'ingredient'))$x$);
  assert n <> d, 'products_admin';
  execute n;
end $mig$;

create or replace function public.set_product_cost(p_product uuid, p_cost numeric)
 returns void language plpgsql security definer set search_path to 'public'
as $$
declare p products%rowtype;
begin
  select * into p from products where id = p_product and deleted_at is null;
  if not found or not can_manage_catalog(p.company_id) or not has_perm_company('products.edit', p.company_id) then raise exception 'PERM_DENIED'; end if;
  if p_cost is null or p_cost < 0 then raise exception 'Monto inválido'; end if;
  update products set cost = round(p_cost, 4) where id = p.id;
end $$;

create or replace function public.product_recipe(p_product uuid)
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $$
declare p products%rowtype;
begin
  select * into p from products where id = p_product and deleted_at is null;
  if not found or not can_manage_catalog(p.company_id) then raise exception 'PERM_DENIED'; end if;
  return jsonb_build_object('price', p.unit_price,
    'items', (select coalesce(jsonb_agg(jsonb_build_object('ingredient_id', i.id, 'name', i.name, 'unit', i.unit, 'qty', r.qty, 'cost', i.cost) order by i.name), '[]'::jsonb)
                from recipes r join products i on i.id = r.ingredient_id where r.product_id = p.id));
end $$;

create or replace function public.save_product_recipe(p_product uuid, p_items jsonb)
 returns void language plpgsql security definer set search_path to 'public'
as $$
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

revoke all on function public.set_product_cost(uuid, numeric) from public, anon;
revoke all on function public.product_recipe(uuid) from public, anon;
revoke all on function public.save_product_recipe(uuid, jsonb) from public, anon;
grant execute on function public.set_product_cost(uuid, numeric) to authenticated;
grant execute on function public.product_recipe(uuid) to authenticated;
grant execute on function public.save_product_recipe(uuid, jsonb) to authenticated;
