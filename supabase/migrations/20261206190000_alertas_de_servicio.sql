-- Alertas de servicio del restaurante (se ven y se escuchan). Cada una es un permiso por rol:
--   kitchen.alert_new      Pedido nuevo para preparar          (cocina y encargado por defecto)
--   tables.alert_new       Pedido nuevo de una mesa            (encargado por defecto)
--   tables.alert_preparing Pedido en preparación               (apagado por defecto)
--   tables.alert_ready     Plato listo para servir             (mesero y encargado por defecto)
--   tables.alert_togo      Pedido para llevar / mostrador listo (cajero y encargado por defecto)
--   kitchen.alert_late     Pedido demorado (más de 20 min)      (cocina y encargado por defecto)
-- El mesero recibe "en preparación" y "listo" solo de los pedidos que él tomó.
alter table public.order_items add column if not exists prep_at timestamptz;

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
  return new;
end $function$;

do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.perm_catalog()'::regprocedure);
  n := replace(d, $x$'tables.qr_alert', 'tables.charge']$x$, $x$'tables.qr_alert', 'tables.charge', 'kitchen.alert_new', 'tables.alert_new', 'tables.alert_preparing', 'tables.alert_ready', 'tables.alert_togo', 'kitchen.alert_late']$x$);
  assert n <> d, 'catálogo'; execute n;

  d := pg_get_functiondef('public.role_offered_keys_base(text)'::regprocedure);
  n := replace(d, $x$'tables.fire','tables.customer','tables.qr_alert']
    when 'manager'$x$, $x$'tables.fire','tables.customer','tables.qr_alert','kitchen.alert_new','tables.alert_new','tables.alert_preparing','tables.alert_ready','tables.alert_togo','kitchen.alert_late']
    when 'manager'$x$);
  assert n <> d, 'supervisor'; d := n;
  n := replace(d, $x$'delivery.view','delivery.accept','delivery.assign','delivery.cash','tables.fire','tables.customer','tables.qr_alert']
    when 'vendor'$x$, $x$'delivery.view','delivery.accept','delivery.assign','delivery.cash','tables.fire','tables.customer','tables.qr_alert','tables.alert_new','tables.alert_ready','tables.alert_togo','kitchen.alert_late']
    when 'vendor'$x$);
  assert n <> d, 'cajero'; d := n;
  n := replace(d, $x$'store.photo','store.publish','store.edit_info','store.orders','store.assign']
    when 'collector'$x$, $x$'store.photo','store.publish','store.edit_info','store.orders','store.assign','tables.alert_togo']
    when 'collector'$x$);
  assert n <> d, 'vendedor'; d := n;
  n := replace(d, $x$'tables.qr_alert','tables.charge']$x$, $x$'tables.qr_alert','tables.charge','tables.alert_new','tables.alert_preparing','tables.alert_ready']$x$);
  assert n <> d, 'mesero'; d := n;
  n := replace(d, $x$when 'kitchen' then array['products.see_code','kitchen.sold_out','supplies.view','supplies.create','supplies.receive','supplies.waste']$x$,
                  $x$when 'kitchen' then array['products.see_code','kitchen.sold_out','supplies.view','supplies.create','supplies.receive','supplies.waste','kitchen.alert_new','kitchen.alert_late']$x$);
  assert n <> d, 'cocina'; d := n;
  n := replace(d, $x$'workshop.remove_line','workshop.invoice','delivery.view','delivery.accept','delivery.assign','delivery.cash']$x$,
                  $x$'workshop.remove_line','workshop.invoice','delivery.view','delivery.accept','delivery.assign','delivery.cash','tables.alert_togo']$x$);
  assert n <> d, 'recepción'; execute n;

  d := pg_get_functiondef('public.role_default_keys(text)'::regprocedure);
  n := replace(d, $x$'delivery.view','delivery.accept','delivery.cash','tables.customer']$x$, $x$'delivery.view','delivery.accept','delivery.cash','tables.customer','tables.alert_togo']$x$);
  assert n <> d, 'def cajero'; d := n;
  n := replace(d, $x$'tables.release','tables.fire','tables.customer']$x$, $x$'tables.release','tables.fire','tables.customer','tables.alert_ready']$x$);
  assert n <> d, 'def mesero'; d := n;
  n := replace(d, $x$when 'kitchen' then array['products.see_code','kitchen.sold_out','supplies.view']$x$, $x$when 'kitchen' then array['products.see_code','kitchen.sold_out','supplies.view','kitchen.alert_new','kitchen.alert_late']$x$);
  assert n <> d, 'def cocina'; d := n;
  n := replace(d, $x$'store.orders','delivery.view','delivery.accept','delivery.cash']$x$, $x$'store.orders','delivery.view','delivery.accept','delivery.cash','tables.alert_togo']$x$);
  assert n <> d, 'def recepción'; execute n;
end $mig$;

-- Lo que pasó desde la última consulta, solo lo que a esta persona le toca avisar
create or replace function public.my_service_alerts(p_since timestamptz)
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $function$
declare v_now timestamptz := now(); v_since timestamptz; v_out jsonb := '[]'::jsonb; b record; v_owner boolean; v_waiter boolean;
  a_kn boolean; a_tn boolean; a_pr boolean; a_rd boolean; a_tg boolean; a_lt boolean; v_any boolean := false;
begin
  if auth.uid() is null then return null; end if;
  v_since := greatest(coalesce(p_since, v_now), v_now - interval '3 minutes');
  for b in select br.id, br.org_id from branches br join companies c on c.id = br.company_id
            where br.deleted_at is null and c.deleted_at is null and 'restaurant' = any(c.business_categories)
              and (is_org_owner(br.org_id) or exists (select 1 from memberships m where m.user_id = auth.uid() and m.is_active and m.deleted_at is null
                     and (m.branch_id = br.id or (m.branch_id is null and m.org_id = br.org_id and m.role in ('owner', 'manager')))))
  loop
    v_any := true;
    v_owner := is_org_owner(b.org_id);
    v_waiter := has_branch_role(b.id, '{waiter}') and not is_branch_manager(b.id);
    a_kn := has_perm('kitchen.alert_new', b.id); a_tn := has_perm('tables.alert_new', b.id);
    a_pr := has_perm('tables.alert_preparing', b.id); a_rd := has_perm('tables.alert_ready', b.id);
    a_tg := has_perm('tables.alert_togo', b.id); a_lt := has_perm('kitchen.alert_late', b.id);
    if p_since is null then continue; end if;   -- primera consulta: solo se toma la hora
    v_out := v_out || coalesce((
      select jsonb_agg(e) from (
        -- Pedido nuevo para preparar (no avisa a quien lo tomó)
        select jsonb_build_object('k', case when o.order_type = 'dine_in' and a_tn and (not a_kn or v_owner) then 'table_new' else 'kitchen_new' end,
                 'id', o.id, 'title', coalesce(t.name, '#' || o.ticket_no::text), 'type', o.order_type, 'n', sum(oi.qty),
                 'opt', v_owner and not (o.order_type = 'dine_in' and a_tn)) e
          from order_items oi join orders o on o.id = oi.order_id left join dining_tables t on t.id = o.table_id
         where o.branch_id = b.id and o.status <> 'cancelled' and o.created_at > v_now - interval '1 day'
           and oi.kitchen_status = 'pending' and not oi.held and coalesce(oi.fired_at, oi.created_at) > v_since
           and o.vendor_id is distinct from auth.uid()
           and (a_kn or (a_tn and o.order_type = 'dine_in'))
         group by o.id, t.name
        union all
        -- En preparación / listo para servir (mesa): al mesero que lo tomó; al encargado, todos
        select jsonb_build_object('k', x.k, 'id', o.id, 'title', coalesce(t.name, '#' || o.ticket_no::text), 'type', o.order_type,
                 'n', sum(oi.qty), 'items', string_agg(oi.description, ', '), 'opt', v_owner)
          from order_items oi join orders o on o.id = oi.order_id left join dining_tables t on t.id = o.table_id
          cross join lateral (select case when oi.ready_at > v_since and oi.kitchen_status in ('ready', 'served') then 'ready'
                                          when oi.prep_at > v_since and oi.kitchen_status = 'preparing' then 'preparing' end k) x
         where o.branch_id = b.id and o.status <> 'cancelled' and o.created_at > v_now - interval '1 day' and o.order_type = 'dine_in'
           and x.k is not null and ((x.k = 'ready' and a_rd) or (x.k = 'preparing' and a_pr))
           and (not v_waiter or o.vendor_id = auth.uid())
         group by o.id, t.name, x.k
        union all
        -- Para llevar / mostrador / delivery: todo el pedido listo
        select jsonb_build_object('k', 'togo', 'id', o.id, 'title', coalesce('#' || o.ticket_no::text, ''), 'type', o.order_type, 'n', sum(oi.qty))
          from order_items oi join orders o on o.id = oi.order_id
         where a_tg and o.branch_id = b.id and o.status <> 'cancelled' and o.order_type <> 'dine_in' and o.created_at > v_now - interval '1 day'
           and oi.kitchen_status is not null and oi.kitchen_status <> 'cancelled'
         group by o.id
        having bool_and(oi.kitchen_status in ('ready', 'served')) and max(oi.ready_at) > v_since
        union all
        -- Demorado: cumple 20 minutos sin estar listo
        select jsonb_build_object('k', 'late', 'id', o.id, 'title', coalesce(t.name, '#' || o.ticket_no::text), 'type', o.order_type, 'n', sum(oi.qty))
          from order_items oi join orders o on o.id = oi.order_id left join dining_tables t on t.id = o.table_id
         where a_lt and o.branch_id = b.id and o.status <> 'cancelled' and o.created_at > v_now - interval '1 day'
           and oi.kitchen_status in ('pending', 'preparing') and not oi.held
           and coalesce(oi.fired_at, oi.created_at) + interval '20 minutes' > v_since
           and coalesce(oi.fired_at, oi.created_at) + interval '20 minutes' <= v_now
         group by o.id, t.name
      ) s), '[]'::jsonb);
  end loop;
  return jsonb_build_object('now', v_now, 'on', v_any, 'events', v_out);
end $function$;
revoke all on function public.my_service_alerts(timestamptz) from public, anon;
grant execute on function public.my_service_alerts(timestamptz) to authenticated;

-- Aviso al celular (push) cuando cocina marca listo: al mesero del pedido, o a caja si es para llevar y ya está todo listo
create or replace function public.push_claim_ready(p_order uuid)
 returns jsonb language plpgsql security definer set search_path to 'public'
as $function$
declare o orders%rowtype; v_n int; v_ready int; v_open int; m record; v_ok boolean; v_subs jsonb := '[]'::jsonb; s record; v_title text; v_kind text; v_url text;
begin
  select * into o from orders where id = p_order;
  if not found or o.status = 'cancelled' then return null; end if;
  select count(*) filter (where kitchen_status in ('ready', 'served') and ready_at > now() - interval '5 minutes'),
         count(*) filter (where kitchen_status in ('pending', 'preparing'))
    into v_ready, v_open from order_items where order_id = p_order and kitchen_status is not null;
  if v_ready = 0 then return null; end if;
  v_kind := case when o.order_type = 'dine_in' then 'ready' else 'togo' end;
  if v_kind = 'togo' and v_open > 0 then return null; end if;
  insert into push_log (request_id, event, ref) values (o.id, 'ready', v_ready::text) on conflict do nothing;
  get diagnostics v_n = row_count;
  if v_n = 0 then return null; end if;
  select coalesce(t.name, '#' || o.ticket_no::text, '') into v_title from (select 1) x left join dining_tables t on t.id = o.table_id;
  for m in select distinct on (mm.user_id) mm.user_id, mm.role::text as role from memberships mm
            where mm.org_id = o.org_id and mm.is_active and mm.deleted_at is null and mm.role <> 'owner'
              and (mm.branch_id = o.branch_id or (mm.branch_id is null and mm.role = 'manager'))
            order by mm.user_id, mm.created_at
  loop
    perform set_config('request.jwt.claim.sub', m.user_id::text, true);
    if is_org_owner(o.org_id) then continue; end if;
    v_ok := case when v_kind = 'ready' then has_perm('tables.alert_ready', o.branch_id)
                    and (not (has_branch_role(o.branch_id, '{waiter}') and not is_branch_manager(o.branch_id)) or o.vendor_id = m.user_id)
                 else has_perm('tables.alert_togo', o.branch_id) end;
    if v_ok then
      v_url := case when m.role in ('supervisor', 'manager') then '/dashboard/supervisor/mesas'
                    when m.role = 'waiter' then '/dashboard/waiter'
                    when m.role in ('cashier', 'reception') then '/dashboard/cashier'
                    when m.role = 'vendor' then '/dashboard/vendor'
                    else '/dashboard' end;
      for s in select endpoint, p256dh, auth, lang from push_subscriptions where user_id = m.user_id loop
        v_subs := v_subs || jsonb_build_object('endpoint', s.endpoint, 'p256dh', s.p256dh, 'auth', s.auth, 'lang', s.lang, 'role', m.role, 'url', v_url);
      end loop;
    end if;
  end loop;
  perform set_config('request.jwt.claim.sub', '', true);
  return jsonb_build_object('customer', v_title, 'kind', v_kind, 'subs', v_subs);
end $function$;
revoke all on function public.push_claim_ready(uuid) from public, anon, authenticated;

do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.push_claim(uuid,text)'::regprocedure);
  n := replace(d, $x$  if p_event = 'driver' then return push_claim_driver(p_request); end if;$x$,
                  $x$  if p_event = 'driver' then return push_claim_driver(p_request); end if;
  if p_event = 'ready' then return push_claim_ready(p_request); end if;$x$);
  assert n <> d, 'push_claim'; execute n;
end $mig$;

-- Pedido tomado por uno mismo: no se descarta; se marca 'mine' y la pantalla de Cocina igual avisa
-- (la misma cuenta puede estar abierta en la tablet de cocina)
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.my_service_alerts(timestamptz)'::regprocedure);
  n := replace(d, $x$           and o.vendor_id is distinct from auth.uid()
$x$, '');
  n := replace(n, $x$'opt', v_owner and not (o.order_type = 'dine_in' and a_tn)) e$x$, $x$'opt', v_owner and not (o.order_type = 'dine_in' and a_tn), 'mine', o.vendor_id = auth.uid()) e$x$);
  if n <> d then execute n; end if;
end $mig$;
