-- Ubicación del equipo en el local (estante, caja, cajón): dónde está guardado para encontrarlo rápido.
-- Interna: la ve el personal en la orden, en la lista y en la etiqueta; nunca el cliente (wo_public no la trae).
-- Cambiarla = permiso workshop.location. Sirve a todo rubro con órdenes.
alter table public.work_orders add column if not exists location text
  check (location is null or length(location) between 1 and 40);

create or replace function public.wo_set_location(p_wo uuid, p_location text)
returns void language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype; v text := nullif(btrim(regexp_replace(coalesce(p_location, ''), '\s+', ' ', 'g')), '');
begin
  w := _wo_for(p_wo, 'workshop.location');
  if w.status in ('delivered', 'cancelled') then raise exception 'WO_CLOSED'; end if;
  if length(v) > 40 then raise exception 'WO_LOCATION'; end if;
  update work_orders set location = v, updated_at = now() where id = w.id;
end $$;
revoke all on function public.wo_set_location(uuid, text) from public, anon;
grant execute on function public.wo_set_location(uuid, text) to authenticated;

-- wo_detail y workshop_board: agregan la ubicación (se edita la definición viva, sin tocar lo demás)
do $m$
declare d text;
begin
  select pg_get_functiondef('public.wo_detail(uuid)'::regprocedure) into d;
  if position('''location''' in d) = 0 then
    if position('''id'', w.id, ''notes''' in d) = 0 then raise exception 'wo_detail cambió: revisar'; end if;
    execute replace(d, '''id'', w.id, ''notes''', '''id'', w.id, ''location'', w.location, ''notes''');
  end if;
  select pg_get_functiondef('public.workshop_board(uuid)'::regprocedure) into d;
  if position('''location''' in d) = 0 then
    if position('''id'', w.id, ''status'', w.status, ''problem''' in d) = 0 then raise exception 'workshop_board cambió: revisar'; end if;
    execute replace(d, '''id'', w.id, ''status'', w.status, ''problem''', '''id'', w.id, ''location'', w.location, ''status'', w.status, ''problem''');
  end if;
end $m$;

-- Permisos: una acción cada uno
create or replace function public.workshop_perm_keys()
 returns text[] language sql immutable set search_path to 'public' as $function$
  select array['workshop.create', 'workshop.assign', 'workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor',
    'workshop.price', 'workshop.remove_line', 'workshop.quote', 'workshop.progress', 'workshop.view_all', 'workshop.invoice',
    'workshop.deliver', 'workshop.deliver_unpaid', 'workshop.cancel', 'workshop.advance', 'workshop.parts_order',
    'workshop.warranty', 'workshop.appointments', 'workshop.reminders', 'workshop.reports',
    'workshop.parts_receive', 'workshop.packages', 'workshop.invoice_credit', 'workshop.pay_commission',
    'workshop.diag_fee', 'workshop.decline', 'workshop.tests', 'workshop.owner_change',
    'workshop.units_view', 'workshop.units_receive', 'workshop.units_setup', 'workshop.used_buy', 'workshop.unclaimed',
    'workshop.abandon', 'workshop.storage_waive', 'workshop.notes', 'workshop.label', 'workshop.location'];
$function$;

create or replace function public.workshop_perm_default(p_role text, p_key text)
 returns boolean language sql immutable set search_path to 'public' as $function$
  select case
    when p_role in ('supervisor', 'manager') then true
    when p_role = 'reception' then p_key in ('workshop.create', 'workshop.assign', 'workshop.diagnose', 'workshop.add_parts',
      'workshop.add_labor', 'workshop.quote', 'workshop.progress', 'workshop.view_all', 'workshop.remove_line',
      'workshop.invoice', 'workshop.deliver', 'workshop.parts_order', 'workshop.warranty',
      'workshop.appointments', 'workshop.reminders', 'workshop.diag_fee', 'workshop.decline', 'workshop.tests',
      'workshop.owner_change', 'workshop.units_view', 'workshop.unclaimed', 'workshop.notes', 'workshop.label', 'workshop.location')
    when p_role = 'technician' then p_key in ('workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor', 'workshop.progress', 'workshop.tests',
      'workshop.notes', 'workshop.location')
    when p_role = 'cashier' then p_key in ('workshop.invoice', 'workshop.deliver', 'workshop.advance', 'workshop.units_view')
    when p_role = 'storekeeper' then p_key in ('workshop.parts_order', 'workshop.parts_receive', 'workshop.units_view', 'workshop.units_receive')
    else false end;
$function$;

create or replace function public.workshop_offered_keys(p_role text)
 returns text[] language sql immutable set search_path to 'public' as $function$
  select case
    when p_role in ('supervisor', 'manager') then workshop_perm_keys()
    when p_role = 'reception' then array_remove(array_remove(workshop_perm_keys(), 'workshop.advance'), 'workshop.pay_commission')
    when p_role = 'technician' then array['workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor', 'workshop.progress',
      'workshop.view_all', 'workshop.remove_line', 'workshop.parts_order', 'workshop.tests', 'workshop.notes', 'workshop.label', 'workshop.location']
    when p_role = 'cashier' then array['workshop.invoice', 'workshop.deliver', 'workshop.deliver_unpaid', 'workshop.advance', 'workshop.invoice_credit',
      'workshop.units_view', 'workshop.used_buy', 'workshop.unclaimed', 'workshop.storage_waive', 'workshop.notes', 'workshop.label', 'workshop.location']
    when p_role = 'storekeeper' then array['workshop.parts_order', 'workshop.parts_receive', 'workshop.units_view', 'workshop.units_receive']
    else '{}'::text[] end;
$function$;
