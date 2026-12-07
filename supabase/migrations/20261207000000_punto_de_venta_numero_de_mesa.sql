-- Punto de venta (restaurante): "Para mesa" con el número de mesa (opcional); si no se elige mesa, el pedido lleva su N.º de ticket.
-- La mesa se guarda aparte (service_table_id) para no mezclar con las cuentas de mesa del mesero.
alter table public.orders add column if not exists service_table_id uuid references public.dining_tables(id) on delete set null;

create or replace function public.pos_tables(p_branch uuid)
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $function$
begin
  if not can_sell(p_branch) then raise exception 'Sin permiso para vender en esta sucursal'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name) order by length(t.name), t.name)
                     from dining_tables t where t.branch_id = p_branch and t.is_active), '[]'::jsonb);
end $function$;
revoke all on function public.pos_tables(uuid) from public, anon;
grant execute on function public.pos_tables(uuid) to authenticated;

drop function if exists public.create_sale_idem(uuid, jsonb, text, numeric, uuid, timestamptz, text);
create function public.create_sale_idem(p_branch uuid, p_items jsonb, p_notes text, p_discount numeric, p_uuid uuid,
  p_at timestamptz default null, p_type text default null, p_table uuid default null)
 returns uuid language plpgsql security definer set search_path to 'public'
as $function$
declare v_order uuid; v_org uuid; ex offline_sales%rowtype;
begin
  if p_uuid is null then raise exception 'Identificador de venta faltante'; end if;
  perform pg_advisory_xact_lock(hashtextextended(p_uuid::text, 0));
  select * into ex from offline_sales where uuid = p_uuid;
  if found then
    if ex.vendor_id <> auth.uid() then raise exception 'Sin permiso'; end if;
    return ex.order_id;
  end if;
  v_order := create_sale(p_branch, p_items, p_notes, coalesce(p_discount, 0));
  if p_type = 'takeaway' then
    update orders set order_type = 'takeaway' where id = v_order and order_type = 'counter';
  elsif p_table is not null then
    -- Para mesa: la mesa debe ser de esta sucursal
    if not exists (select 1 from dining_tables where id = p_table and branch_id = p_branch and is_active) then raise exception 'Mesa inexistente'; end if;
    update orders set service_table_id = p_table where id = v_order;
  end if;
  select org_id into v_org from orders where id = v_order;
  insert into offline_sales (uuid, org_id, order_id, vendor_id, client_at)
  values (p_uuid, v_org, v_order, auth.uid(),
          case when p_at is null then null else greatest(least(p_at, now()), now() - interval '30 days') end);
  return v_order;
end $function$;
revoke all on function public.create_sale_idem(uuid, jsonb, text, numeric, uuid, timestamptz, text, uuid) from public, anon;
grant execute on function public.create_sale_idem(uuid, jsonb, text, numeric, uuid, timestamptz, text, uuid) to authenticated, service_role;

-- Cocina y pantalla de pedidos: muestran la mesa elegida en el punto de venta
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.get_kitchen_queue(uuid,text)'::regprocedure);
  n := replace(d, $x$  select oi.id, o.id, o.order_type, t.name,$x$, $x$  select oi.id, o.id, o.order_type, coalesce(t.name, st.name),$x$);
  assert n <> d, 'cocina nombre'; d := n;
  n := replace(d, $x$    left join dining_tables t on t.id = o.table_id
$x$, $x$    left join dining_tables t on t.id = o.table_id
    left join dining_tables st on st.id = o.service_table_id
$x$);
  assert n <> d, 'cocina mesa'; execute n;

  d := pg_get_functiondef('public.public_ready_screen(text)'::regprocedure);
  n := replace(d, $x$select case when o.order_type = 'dine_in' then coalesce(t.name, '—') else o.ticket_no::text end as label
          from orders o left join dining_tables t on t.id = o.table_id$x$,
     $x$select case when o.order_type = 'dine_in' then coalesce(t.name, '—') else coalesce(st.name, o.ticket_no::text) end as label
          from orders o left join dining_tables t on t.id = o.table_id left join dining_tables st on st.id = o.service_table_id$x$);
  assert n <> d, 'pantalla'; d := n;
  n := replace(d, $x$and (o.order_type = 'dine_in' or o.ticket_no is not null)$x$, $x$and (o.order_type = 'dine_in' or o.ticket_no is not null or o.service_table_id is not null)$x$);
  assert n <> d, 'pantalla filtro'; execute n;
end $mig$;
