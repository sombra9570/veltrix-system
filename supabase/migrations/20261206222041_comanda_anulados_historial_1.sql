alter table public.order_items add column if not exists station text;
alter table public.order_items add column if not exists cancelled_at timestamptz;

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

do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.guard_draft_children()'::regprocedure);
  n := replace(d, $x$array['kitchen_status', 'line_total', 'ready_at']$x$, $x$array['kitchen_status', 'line_total', 'ready_at', 'prep_at', 'cancelled_at', 'station']$x$);
  assert n <> d, 'guardián'; execute n;
end $mig$;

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
  exception when others then null;
  end;
  return null;
end $function$;
drop trigger if exists order_items_events on public.order_items;
create trigger order_items_events after insert or update or delete on public.order_items
  for each row execute function public.log_order_item_event();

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
