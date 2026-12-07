-- NO APLICADA: este archivo nunca se ejecutó en la base (solo su primera línea, el tipo 'production', llegó por la migración
-- 20261204021357_movimiento_produccion). La app no usa estas funciones. Se guarda como borrador de la idea de
-- producción y encargos de panadería.

-- Panadería (y cocina): producción del día y encargos con seña.
--   inv.produce   registrar producción: entra el producto elaborado y salen sus insumos según la receta
--                 (por defecto: almacenero y cocina; el encargado lo tiene ofrecido)
-- Encargos: pedido para retirar en una fecha, con nombre y teléfono; la seña se cobra en caja (cobro parcial)
-- y el saldo al retirar. Mermas: ya existen como salida "Merma" en Inventario.

-- (aparte, en su propia migración: alter type stock_movement_type add value 'production')

-- 1) Permiso de producción
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.perm_catalog()'::regprocedure);
  n := replace(d, $x$'tables.reservations']$x$, $x$'tables.reservations', 'inv.produce']$x$);
  assert n <> d, 'catálogo';
  execute n;

  d := pg_get_functiondef('public.role_offered_keys_base(text)'::regprocedure);
  n := replace(d, $x$'tables.split','tables.reopen','tables.reservations']
    when 'manager'$x$, $x$'tables.split','tables.reopen','tables.reservations','inv.produce']
    when 'manager'$x$);
  n := replace(n, $x$'inv.transfer','inv.see_cost','inv.photo','store.photo','store.publish','store.edit_info','store.orders','store.assign']
    when 'accountant'$x$, $x$'inv.transfer','inv.see_cost','inv.photo','store.photo','store.publish','store.edit_info','store.orders','store.assign','inv.produce']
    when 'accountant'$x$);
  n := replace(n, $x$when 'kitchen' then array['products.see_code','kitchen.sold_out']$x$, $x$when 'kitchen' then array['products.see_code','kitchen.sold_out','inv.produce']$x$);
  assert n <> d, 'ofrecidos';
  execute n;

  d := pg_get_functiondef('public.role_default_keys(text)'::regprocedure);
  n := replace(d, $x$'inv.transfer','inv.see_cost','inv.photo','store.photo','store.publish','store.edit_info','store.orders']$x$,
                  $x$'inv.transfer','inv.see_cost','inv.photo','store.photo','store.publish','store.edit_info','store.orders','inv.produce']$x$);
  n := replace(n, $x$when 'kitchen' then array['products.see_code','kitchen.sold_out']$x$, $x$when 'kitchen' then array['products.see_code','kitchen.sold_out','inv.produce']$x$);
  assert n <> d, 'por defecto';
  execute n;
end $mig$;

-- 2) Registrar producción
create or replace function public.register_production(p_branch uuid, p_product uuid, p_qty numeric, p_note text default null)
 returns void language plpgsql security definer set search_path to 'public'
as $$
declare b branches%rowtype; p products%rowtype; v_wh uuid; rc record; v_cost numeric := 0;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not has_perm('inv.produce', b.id) then raise exception 'PERM_DENIED'; end if;
  if not org_writable(b.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  select * into p from products where id = p_product and company_id = b.company_id and deleted_at is null;
  if not found or not p.track_stock then raise exception 'PROD_NOT_TRACKED'; end if;
  if p_qty is null or p_qty <= 0 or p_qty > 100000 then raise exception 'Cantidad inválida'; end if;
  perform ensure_default_warehouse(b.id);
  v_wh := default_warehouse(b.id);
  -- Salen los insumos de la receta
  for rc in select r.ingredient_id, r.qty, i.track_stock, i.cost from recipes r join products i on i.id = r.ingredient_id where r.product_id = p.id loop
    v_cost := v_cost + rc.qty * coalesce(rc.cost, 0);
    if rc.track_stock then
      perform post_stock(b.id, v_wh, rc.ingredient_id, -p_qty * rc.qty, 'recipe_consumption', rc.cost, 'production', p.id, left(p_note, 200));
    end if;
  end loop;
  -- Entra el producto elaborado (con el costo de su receta, si la tiene)
  perform post_stock(b.id, v_wh, p.id, p_qty, 'production', case when v_cost > 0 then v_cost else p.cost end, 'production', p.id, left(p_note, 200));
  insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
  values (b.org_id, b.id, 'products', p.id, 'production', auth.uid(), jsonb_build_object('qty', p_qty, 'note', left(p_note, 200)));
end $$;

-- 3) Encargos (pedidos para retirar en una fecha, con seña)
create table if not exists preorders (
  order_id uuid primary key references orders(id),
  org_id uuid not null references organizations(id),
  branch_id uuid not null references branches(id),
  name text not null check (length(trim(name)) between 1 and 80),
  phone text check (phone is null or length(phone) <= 30),
  pickup_at timestamptz not null,
  notes text check (notes is null or length(notes) <= 300),
  status text not null default 'pending' check (status in ('pending', 'ready', 'delivered', 'cancelled')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists preorders_branch_pickup on preorders (branch_id, pickup_at);
alter table preorders enable row level security; -- solo por las funciones de abajo
drop trigger if exists live_preorders on preorders;
create trigger live_preorders after insert or update on preorders for each row execute function live_ping('tables');

create or replace function public.create_preorder(p_branch uuid, p_items jsonb, p_name text, p_phone text, p_pickup_at timestamptz, p_notes text)
 returns uuid language plpgsql security definer set search_path to 'public'
as $$
declare b branches%rowtype; v_order uuid;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_sell(b.id) then raise exception 'PERM_DENIED'; end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'PRE_NAME'; end if;
  if p_pickup_at is null or p_pickup_at < now() - interval '1 hour' then raise exception 'PRE_TIME'; end if;
  v_order := create_sale(b.id, p_items, 'Encargo · ' || left(trim(p_name), 80), 0);
  insert into preorders (order_id, org_id, branch_id, name, phone, pickup_at, notes, created_by)
  values (v_order, b.org_id, b.id, left(trim(p_name), 80), nullif(left(trim(coalesce(p_phone, '')), 30), ''), p_pickup_at,
          nullif(left(trim(coalesce(p_notes, '')), 300), ''), auth.uid());
  return v_order;
end $$;

create or replace function public.preorders_list(p_branch uuid)
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $$
begin
  if not can_sell(p_branch) then raise exception 'PERM_DENIED'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
      'id', pr.order_id, 'name', pr.name, 'phone', pr.phone, 'pickup_at', pr.pickup_at, 'notes', pr.notes, 'status', pr.status,
      'no', o.ticket_no, 'total', o.total_amount,
      'paid', coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0),
      'items', (select string_agg(round(oi.qty, 3)::text || ' × ' || oi.description, ', ' order by oi.created_at) from order_items oi where oi.order_id = o.id))
    order by pr.pickup_at)
    from preorders pr join orders o on o.id = pr.order_id
   where pr.branch_id = p_branch
     and (pr.status in ('pending', 'ready') or pr.updated_at > now() - interval '1 day')), '[]'::jsonb);
end $$;

create or replace function public.set_preorder_status(p_order uuid, p_status text)
 returns void language plpgsql security definer set search_path to 'public'
as $$
declare pr preorders%rowtype; v_left numeric;
begin
  select * into pr from preorders where order_id = p_order;
  if not found or not can_sell(pr.branch_id) then raise exception 'PERM_DENIED'; end if;
  if p_status not in ('ready', 'delivered') then raise exception 'PRE_STATUS'; end if;
  if pr.status in ('delivered', 'cancelled') then raise exception 'PRE_CLOSED'; end if;
  if p_status = 'delivered' then
    select o.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0)
      into v_left from orders o where o.id = p_order;
    if v_left > 0.009 then raise exception 'PRE_UNPAID'; end if;
  end if;
  update preorders set status = p_status, updated_at = now() where order_id = p_order;
end $$;

revoke all on function public.register_production(uuid, uuid, numeric, text) from public, anon;
revoke all on function public.create_preorder(uuid, jsonb, text, text, timestamptz, text) from public, anon;
revoke all on function public.preorders_list(uuid) from public, anon;
revoke all on function public.set_preorder_status(uuid, text) from public, anon;
grant execute on function public.register_production(uuid, uuid, numeric, text) to authenticated;
grant execute on function public.create_preorder(uuid, jsonb, text, text, timestamptz, text) to authenticated;
grant execute on function public.preorders_list(uuid) to authenticated;
grant execute on function public.set_preorder_status(uuid, text) to authenticated;
