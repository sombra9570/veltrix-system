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

create or replace function public.merge_tables(p_order uuid, p_into uuid)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare a orders%rowtype; b orders%rowtype; v_from text; v_to text;
begin
  if p_order = p_into then raise exception 'MERGE_SAME'; end if;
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
