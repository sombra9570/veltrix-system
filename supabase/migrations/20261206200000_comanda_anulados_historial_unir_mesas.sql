-- Comanda profesional para todos los restaurantes:
-- 1) Anulado visible en cocina: un plato que cocina ya veía no se borra en silencio; queda "ANULADO" 15 min en Cocina,
--    con aviso (permiso kitchen.alert_void) y comanda impresa de anulación.
-- 2) Historial de cada plato (enviado, marchado, en preparación, listo, servido, anulado, quitado, movido) con quién y cuándo.
--    Se ve en la mesa con el permiso tables.history.
-- 3) La estación (cocina/bar) se guarda en el plato al enviarlo: cambiar el producto después no mueve pedidos en curso.
-- 4) Unir mesas (permiso tables.merge): pasa todo el pedido de una mesa a otra mesa ocupada y libera la primera.
alter table public.order_items add column if not exists station text;
alter table public.order_items add column if not exists cancelled_at timestamptz;

-- Platos en curso: se guarda la estación que tenían
update public.order_items oi set station = p.kitchen_station
  from public.products p, public.orders o
 where p.id = oi.product_id and o.id = oi.order_id and oi.station is null
   and oi.kitchen_status in ('pending', 'preparing', 'ready') and p.kitchen_station is not null;

create or replace function public.set_kitchen_status()
 returns trigger language plpgsql security definer set search_path to 'public'
as $function$
begin
  if new.kitchen_status is null and new.product_id is not null and (
       exists (select 1 from products where id = new.product_id and kitchen_station is not null)
       or exists (select 1 from orders o join companies c on c.id = o.company_id
                   where o.id = new.order_id and 'restaurant' = any(c.business_categories)
                     and (o.table_id is not null or not ('retail' = any(c.business_categories))))) then
    new.kitchen_status := 'pending';
  end if;
  if new.station is null and new.product_id is not null then
    select kitchen_station into new.station from products where id = new.product_id;
  end if;
  return new;
end $function$;

create or replace function public.set_item_ready_at()
 returns trigger language plpgsql set search_path to 'public'
as $function$
begin
  if new.kitchen_status = 'ready' and old.kitchen_status is distinct from 'ready' and new.ready_at is null then
    new.ready_at := now();
  end if;
  if new.kitchen_status = 'preparing' and old.kitchen_status is distinct from 'preparing' then
    new.prep_at := now();
  end if;
  if new.kitchen_status = 'cancelled' and old.kitchen_status is distinct from 'cancelled' then
    new.cancelled_at := now();
  end if;
  return new;
end $function$;

-- El guardián de pedidos cerrados deja cambiar también estas marcas de tiempo
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.guard_draft_children()'::regprocedure);
  n := replace(d, $x$array['kitchen_status', 'line_total', 'ready_at']$x$, $x$array['kitchen_status', 'line_total', 'ready_at', 'prep_at', 'cancelled_at', 'station']$x$);
  assert n <> d, 'guardián'; execute n;
end $mig$;

-- Historial de cada plato
create table if not exists public.order_item_events (
  id bigint generated always as identity primary key,
  org_id uuid not null,
  branch_id uuid,
  order_id uuid not null,
  item_id uuid not null,
  event text not null,
  from_status text,
  description text,
  qty numeric,
  actor_id uuid,
  detail jsonb,
  created_at timestamptz not null default now()
);
create index if not exists order_item_events_order_idx on public.order_item_events (order_id, created_at);
create index if not exists order_item_events_item_idx on public.order_item_events (item_id);
alter table public.order_item_events enable row level security;
revoke all on public.order_item_events from anon, authenticated;

create or replace function public.log_order_item_event()
 returns trigger language plpgsql security definer set search_path to 'public'
as $function$
declare r order_items%rowtype; v_ev text; v_from text; v_detail jsonb;
begin
  begin
    if tg_op = 'INSERT' then
      if new.kitchen_status is null then return null; end if;
      r := new; v_ev := case when new.held then 'held' else 'sent' end;
    elsif tg_op = 'DELETE' then
      if old.kitchen_status is null then return null; end if;
      r := old; v_ev := 'removed'; v_from := old.kitchen_status::text;
    else
      r := new;
      if new.order_id is distinct from old.order_id then
        v_ev := 'moved'; v_detail := jsonb_build_object('from_order', old.order_id);
      elsif old.held and not new.held then
        v_ev := 'fired';
      elsif new.kitchen_status is distinct from old.kitchen_status and new.kitchen_status is not null then
        v_ev := new.kitchen_status::text; v_from := old.kitchen_status::text;
      else
        return null;
      end if;
    end if;
    insert into order_item_events (org_id, branch_id, order_id, item_id, event, from_status, description, qty, actor_id, detail)
    select r.org_id, o.branch_id, r.order_id, r.id, v_ev, v_from, r.description, r.qty, auth.uid(), v_detail
      from orders o where o.id = r.order_id;
  exception when others then null;  -- el historial nunca frena un pedido
  end;
  return null;
end $function$;
drop trigger if exists order_items_events on public.order_items;
create trigger order_items_events after insert or update or delete on public.order_items
  for each row execute function public.log_order_item_event();

-- Quitar un plato pendiente: si cocina ya lo veía, queda anulado (no se borra); si estaba en espera o no pasa por cocina, se borra
create or replace function public.remove_table_item(p_item uuid)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare i order_items%rowtype; o orders%rowtype;
begin
  select * into i from order_items where id = p_item;
  if not found then raise exception 'Ítem inexistente'; end if;
  select * into o from orders where id = i.order_id for update;
  if o.status <> 'draft' then raise exception 'La cuenta ya está cerrada'; end if;
  if i.kitchen_status = 'cancelled' then return; end if;
  if i.kitchen_status is null or i.kitchen_status = 'pending' then
    perform table_check(o, 'tables.remove_item');
    if i.kitchen_status = 'pending' and not i.held then
      update order_items set kitchen_status = 'cancelled' where id = i.id;
      insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
      values (o.org_id, o.branch_id, 'order_items', i.id, 'item_void', auth.uid(),
              jsonb_build_object('order', o.id, 'description', i.description, 'qty', i.qty, 'status', i.kitchen_status));
    else
      delete from order_items where id = i.id;
    end if;
  else
    perform table_check(o, 'tables.void_sent');
    update order_items set kitchen_status = 'cancelled' where id = i.id;
    insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
    values (o.org_id, o.branch_id, 'order_items', i.id, 'item_void', auth.uid(),
            jsonb_build_object('order', o.id, 'description', i.description, 'qty', i.qty, 'status', i.kitchen_status));
  end if;
end $function$;

-- Cocina: estación guardada en el plato y anulados recientes (15 min) para que no se preparen
drop function if exists public.get_kitchen_queue(uuid, text);
create function public.get_kitchen_queue(p_branch uuid, p_station text default null)
 returns table(item_id uuid, order_id uuid, order_type order_type, table_name text, description text, qty numeric, notes text, modifiers text,
   station text, kitchen_status kitchen_status, created_at timestamptz, ticket_no integer, course smallint,
   waiter text, guests integer, order_notes text, order_at timestamptz, cancelled_at timestamptz)
 language sql stable security definer set search_path to 'public'
as $function$
  select oi.id, o.id, o.order_type, t.name, oi.description, oi.qty, oi.notes, null::text,
         coalesce(oi.station, p.kitchen_station), oi.kitchen_status, coalesce(oi.fired_at, oi.created_at), o.ticket_no, oi.course,
         nullif(trim(pr.full_name), ''), o.guests, nullif(trim(o.notes), ''), o.created_at, oi.cancelled_at
    from order_items oi
    join orders o on o.id = oi.order_id
    join products p on p.id = oi.product_id
    left join dining_tables t on t.id = o.table_id
    left join profiles pr on pr.id = o.vendor_id
   where o.branch_id = p_branch and not oi.held
     and ((o.status <> 'cancelled' and oi.kitchen_status in ('pending','preparing','ready'))
          or (oi.kitchen_status = 'cancelled' and oi.cancelled_at > now() - interval '15 minutes'))
     and (p_station is null or coalesce(oi.station, p.kitchen_station) = p_station)
     and (is_branch_manager(p_branch) or has_branch_role(p_branch, '{kitchen,waiter}'))
   order by coalesce(oi.fired_at, oi.created_at);
$function$;
revoke all on function public.get_kitchen_queue(uuid, text) from public, anon;
grant execute on function public.get_kitchen_queue(uuid, text) to authenticated, service_role;

-- Permisos nuevos: aviso de anulado, unir mesas e historial del pedido
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.perm_catalog()'::regprocedure);
  n := replace(d, $x$'tables.alert_togo', 'kitchen.alert_late']$x$, $x$'tables.alert_togo', 'kitchen.alert_late', 'kitchen.alert_void', 'tables.merge', 'tables.history']$x$);
  assert n <> d, 'catálogo'; execute n;

  d := pg_get_functiondef('public.role_offered_keys_base(text)'::regprocedure);
  n := replace(d, $x$'tables.alert_ready','tables.alert_togo','kitchen.alert_late']
    when 'manager'$x$, $x$'tables.alert_ready','tables.alert_togo','kitchen.alert_late','kitchen.alert_void','tables.merge','tables.history']
    when 'manager'$x$);
  assert n <> d, 'supervisor'; d := n;
  n := replace(d, $x$'tables.alert_new','tables.alert_ready','tables.alert_togo','kitchen.alert_late']
    when 'vendor'$x$, $x$'tables.alert_new','tables.alert_ready','tables.alert_togo','kitchen.alert_late','tables.merge','tables.history']
    when 'vendor'$x$);
  assert n <> d, 'cajero'; d := n;
  n := replace(d, $x$'tables.alert_new','tables.alert_preparing','tables.alert_ready']$x$, $x$'tables.alert_new','tables.alert_preparing','tables.alert_ready','tables.merge','tables.history']$x$);
  assert n <> d, 'mesero'; d := n;
  n := replace(d, $x$'kitchen.alert_new','kitchen.alert_late']$x$, $x$'kitchen.alert_new','kitchen.alert_late','kitchen.alert_void']$x$);
  assert n <> d, 'cocina'; execute n;

  d := pg_get_functiondef('public.role_default_keys(text)'::regprocedure);
  n := replace(d, $x$'tables.customer','tables.alert_togo']$x$, $x$'tables.customer','tables.alert_togo','tables.merge']$x$);
  assert n <> d, 'def cajero'; d := n;
  n := replace(d, $x$'tables.customer','tables.alert_ready']$x$, $x$'tables.customer','tables.alert_ready','tables.merge']$x$);
  assert n <> d, 'def mesero'; d := n;
  n := replace(d, $x$'kitchen.alert_new','kitchen.alert_late']$x$, $x$'kitchen.alert_new','kitchen.alert_late','kitchen.alert_void']$x$);
  assert n <> d, 'def cocina'; execute n;
end $mig$;

-- Aviso de plato anulado (cocina)
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.my_service_alerts(timestamptz)'::regprocedure);
  n := replace(d, $x$a_tg boolean; a_lt boolean;$x$, $x$a_tg boolean; a_lt boolean; a_vd boolean;$x$);
  assert n <> d, 'var'; d := n;
  n := replace(d, $x$a_lt := has_perm('kitchen.alert_late', b.id);$x$, $x$a_lt := has_perm('kitchen.alert_late', b.id); a_vd := has_perm('kitchen.alert_void', b.id);$x$);
  assert n <> d, 'perm'; d := n;
  n := replace(d, $x$        union all
        select jsonb_build_object('k', 'late',$x$, $x$        union all
        select jsonb_build_object('k', 'void', 'id', o.id, 'title', coalesce(t.name, '#' || o.ticket_no::text), 'type', o.order_type,
                 'n', sum(oi.qty), 'items', string_agg(oi.qty::int::text || '× ' || oi.description, ', '), 'opt', v_owner)
          from order_items oi join orders o on o.id = oi.order_id left join dining_tables t on t.id = o.table_id
         where a_vd and o.branch_id = b.id and o.created_at > v_now - interval '1 day'
           and oi.kitchen_status = 'cancelled' and not oi.held and oi.cancelled_at > v_since
         group by o.id, t.name
        union all
        select jsonb_build_object('k', 'late',$x$);
  assert n <> d, 'evento'; execute n;
end $mig$;

-- Historial del pedido de una mesa
create or replace function public.order_item_history(p_order uuid)
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $function$
declare o orders%rowtype;
begin
  select * into o from orders where id = p_order;
  if not found then raise exception 'Pedido inexistente'; end if;
  if not has_perm('tables.history', o.branch_id) then raise exception 'PERM_DENIED'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('at', e.created_at, 'event', e.event, 'from', e.from_status, 'description', e.description,
             'qty', e.qty, 'by', coalesce(nullif(trim(pf.full_name), ''), null),
             'from_table', (select t.name from orders o2 join dining_tables t on t.id = o2.table_id where o2.id = (e.detail->>'from_order')::uuid))
           order by e.created_at, e.id)
      from order_item_events e left join profiles pf on pf.id = e.actor_id
     where e.order_id = p_order or e.item_id in (select id from order_items where order_id = p_order)), '[]'::jsonb);
end $function$;
revoke all on function public.order_item_history(uuid) from public, anon;
grant execute on function public.order_item_history(uuid) to authenticated;

-- Unir mesas: todo lo de p_order pasa a la cuenta de p_into (otra mesa ocupada); la primera mesa queda libre
create or replace function public.merge_tables(p_order uuid, p_into uuid)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare a orders%rowtype; b orders%rowtype; v_from text; v_to text;
begin
  if p_order = p_into then raise exception 'MERGE_SAME'; end if;
  -- Se bloquean las dos cuentas siempre en el mismo orden
  perform 1 from orders where id in (p_order, p_into) order by id for update;
  select * into a from orders where id = p_order;
  select * into b from orders where id = p_into;
  if a.id is null or b.id is null or a.status <> 'draft' or b.status <> 'draft' or a.order_type <> 'dine_in' or b.order_type <> 'dine_in' then
    raise exception 'La cuenta ya está cerrada';
  end if;
  if a.branch_id <> b.branch_id then raise exception 'MERGE_BRANCH'; end if;
  perform table_check(a, 'tables.merge');
  perform table_check(b);
  if not org_writable(a.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  select name into v_from from dining_tables where id = a.table_id;
  select name into v_to from dining_tables where id = b.table_id;
  update order_items set order_id = b.id where order_id = a.id;
  update table_requests set order_id = b.id where order_id = a.id;
  update table_send_batches set order_id = b.id where order_id = a.id;
  update orders set guests = nullif(coalesce(b.guests, 0) + coalesce(a.guests, 0), 0),
                    notes = nullif(concat_ws(' · ', nullif(trim(coalesce(b.notes, '')), ''), nullif(trim(coalesce(a.notes, '')), '')), '')
   where id = b.id;
  update orders set status = 'cancelled' where id = a.id;
  insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
  values (a.org_id, a.branch_id, 'orders', b.id, 'table_merge', auth.uid(),
          jsonb_build_object('from_order', a.id, 'from_table', a.table_id, 'to_table', b.table_id, 'from_name', v_from, 'to_name', v_to));
end $function$;
revoke all on function public.merge_tables(uuid, uuid) from public, anon;
grant execute on function public.merge_tables(uuid, uuid) to authenticated;

-- Orden estable en cocina: los platos no cambian de lugar al avanzar de estado
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.get_kitchen_queue(uuid,text)'::regprocedure);
  n := replace(d, $x$   order by coalesce(oi.fired_at, oi.created_at);$x$, $x$   order by coalesce(oi.fired_at, oi.created_at), o.id, oi.course nulls first, oi.description, oi.id;$x$);
  if n <> d then execute n; end if;
end $mig$;
