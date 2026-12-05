-- Restaurante: platos disponibles por día o por horario de atención (desayuno, almuerzo, cena).
-- Se fija en Tienda. Todas las ventas descuentan del mismo cupo (tienda, mesas, menú QR y mostrador),
-- contado por sucursal. Al llegar a 0 el plato sale agotado. Fuera de sus horarios no se ofrece.
--   companies.meal_windows  {"breakfast":{"on":true,"from":"07:00","to":"11:00"}, "lunch":{...}, "dinner":{...}}
--   products.portions       null = sin límite · {"mode":"day","day":30} · {"mode":"window","breakfast":20,"lunch":40,"dinner":0}
-- Permiso nuevo: store.portions (fijar platos disponibles y horarios).

alter table companies add column if not exists meal_windows jsonb not null default '{}'::jsonb;
alter table products add column if not exists portions jsonb;

do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.perm_catalog()'::regprocedure);
  n := replace(d, $x$'store.orders', 'store.assign',$x$, $x$'store.orders', 'store.assign', 'store.portions',$x$);
  assert n <> d, 'catálogo';
  execute n;

  d := pg_get_functiondef('public.role_offered_keys_base(text)'::regprocedure);
  n := replace(d, $x$'store.edit_info','store.orders','store.assign','tables.remove_item'$x$, $x$'store.edit_info','store.orders','store.assign','store.portions','tables.remove_item'$x$);
  assert n <> d, 'ofrecidos';
  execute n;
end $mig$;

-- Horario activo ahora en la sucursal: clave y hora local de inicio (null si no hay ninguno)
create or replace function public.meal_window_now(p_company uuid, p_branch uuid, out k text, out started timestamptz)
 language plpgsql stable security definer set search_path to 'public'
as $function$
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
end $function$;

-- Cuántos quedan de un plato en la sucursal: null = sin límite; 0 = agotado o fuera de su horario
create or replace function public.portions_left(p_product uuid, p_branch uuid)
 returns integer language plpgsql security definer set search_path to 'public'
as $function$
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
end $function$;

-- Toda venta descuenta del cupo: si no alcanza, el plato está agotado
create or replace function public.order_items_portions()
 returns trigger language plpgsql security definer set search_path to 'public'
as $function$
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
end $function$;

drop trigger if exists order_items_portions on order_items;
create trigger order_items_portions before insert or update of qty, product_id on order_items
  for each row execute function public.order_items_portions();

-- Reabrir una cuenta copia sus platos: no es una venta nueva
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.reopen_table_order(uuid)'::regprocedure);
  n := regexp_replace(d, '(\nbegin\n)', E'\\1  perform set_config(''veltrix.portions_skip'', ''on'', true);\n');
  assert n <> d, 'reabrir';
  execute n;

  -- Mostrador y mesas: agotado si se acabó el cupo
  d := pg_get_functiondef('public.pos_catalog(uuid)'::regprocedure);
  n := replace(d, $x$'sold_out', p.sold_out,$x$, $x$'sold_out', p.sold_out or coalesce(portions_left(p.id, p_branch), 1) <= 0, 'left', portions_left(p.id, p_branch),$x$);
  assert n <> d, 'pos_catalog';
  execute n;

  -- Menú QR de la mesa
  d := pg_get_functiondef('public.public_table_menu(text)'::regprocedure);
  n := replace(d, $x$'available', not p.sold_out and ($x$, $x$'left', portions_left(p.id, t.branch_id), 'available', coalesce(portions_left(p.id, t.branch_id), 1) > 0 and not p.sold_out and ($x$);
  assert n <> d, 'public_table_menu';
  execute n;

  -- Tienda en línea
  d := pg_get_functiondef('public.public_store(text)'::regprocedure);
  n := replace(d, $x$'available', not p.track_stock
                                or coalesce((select qty from stock_levels where warehouse_id = v_wh and product_id = p.id), 0) > 0)$x$,
                  $x$'left', portions_left(p.id, s.branch_id),
                   'available', coalesce(portions_left(p.id, s.branch_id), 1) > 0 and not p.sold_out and (not p.track_stock
                                or coalesce((select qty from stock_levels where warehouse_id = v_wh and product_id = p.id), 0) > 0))$x$);
  assert n <> d, 'public_store';
  execute n;
end $mig$;

-- Administración (Tienda): horarios y cupos
create or replace function public.portions_admin(p_company uuid)
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $function$
begin
  if not exists (select 1 from companies where id = p_company and org_id = (select org_id from profiles where id = auth.uid())) then raise exception 'PERM_DENIED'; end if;
  return jsonb_build_object(
    'can', has_perm_company('store.portions', p_company),
    'windows', (select meal_windows from companies where id = p_company),
    'portions', (select coalesce(jsonb_object_agg(id, portions), '{}'::jsonb) from products
                  where company_id = p_company and portions is not null and deleted_at is null));
end $function$;

create or replace function public.set_meal_windows(p_company uuid, p_windows jsonb)
 returns jsonb language plpgsql security definer set search_path to 'public'
as $function$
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
end $function$;

create or replace function public.set_product_portions(p_product uuid, p_portions jsonb)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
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
end $function$;

revoke all on function public.meal_window_now(uuid, uuid) from public, anon, authenticated;
revoke all on function public.portions_left(uuid, uuid) from public, anon, authenticated;
revoke all on function public.order_items_portions() from public, anon, authenticated;
revoke all on function public.portions_admin(uuid) from public, anon;
revoke all on function public.set_meal_windows(uuid, jsonb) from public, anon;
revoke all on function public.set_product_portions(uuid, jsonb) from public, anon;
grant execute on function public.portions_admin(uuid) to authenticated;
grant execute on function public.set_meal_windows(uuid, jsonb) to authenticated;
grant execute on function public.set_product_portions(uuid, jsonb) to authenticated;
