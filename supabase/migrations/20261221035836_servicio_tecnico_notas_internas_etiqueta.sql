-- Servicio técnico, fase 2 punto 6: notas internas del técnico y etiqueta del equipo.
-- Notas internas: registro que no se borra ni se edita (quién y cuándo); solo el personal las ve (wo_detail),
-- nunca el cliente (wo_public no las trae) ni la orden impresa. Agregar = permiso workshop.notes.
-- Etiqueta: se imprime desde la orden (permiso workshop.label); la base solo guarda el permiso.
create table if not exists public.work_order_notes (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references organizations(id) on delete cascade,
  work_order_id uuid not null references work_orders(id) on delete cascade,
  author_id uuid references profiles(id) on delete set null,
  body text not null check (length(btrim(body)) between 1 and 1000),
  created_at timestamptz not null default now()
);
create index if not exists work_order_notes_wo on public.work_order_notes (work_order_id, created_at);
alter table public.work_order_notes enable row level security;
revoke all on public.work_order_notes from public, anon, authenticated;

create or replace function public._wo_notes_json(p_wo uuid)
returns jsonb language sql stable security definer set search_path to 'public' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', n.id, 'body', n.body, 'at', n.created_at,
           'by', (select full_name from profiles where id = n.author_id)) order by n.created_at), '[]'::jsonb)
    from work_order_notes n where n.work_order_id = p_wo;
$$;
revoke all on function public._wo_notes_json(uuid) from public, anon, authenticated;

create or replace function public.wo_note_add(p_wo uuid, p_body text)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare w work_orders%rowtype; v_body text := btrim(coalesce(p_body, ''));
begin
  w := _wo_for(p_wo, 'workshop.notes');
  if length(v_body) = 0 or length(v_body) > 1000 then raise exception 'WO_NOTE'; end if;
  insert into work_order_notes (org_id, work_order_id, author_id, body) values (w.org_id, w.id, auth.uid(), v_body);
  update work_orders set updated_at = now() where id = w.id; -- aviso en vivo a quien tenga la orden abierta
  return _wo_notes_json(w.id);
end $$;
revoke all on function public.wo_note_add(uuid, text) from public, anon;
grant execute on function public.wo_note_add(uuid, text) to authenticated;

-- wo_detail: agrega las notas internas (se edita la definición viva, sin tocar lo demás)
do $m$
declare d text;
begin
  select pg_get_functiondef('public.wo_detail(uuid)'::regprocedure) into d;
  if position('''notes''' in d) = 0 then
    if position('''id'', w.id, ''branch_id''' in d) = 0 then raise exception 'wo_detail cambió: revisar'; end if;
    d := replace(d, '''id'', w.id, ''branch_id''', '''id'', w.id, ''notes'', _wo_notes_json(w.id), ''branch_id''');
    execute d;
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
    'workshop.abandon', 'workshop.storage_waive', 'workshop.notes', 'workshop.label'];
$function$;

create or replace function public.workshop_perm_default(p_role text, p_key text)
 returns boolean language sql immutable set search_path to 'public' as $function$
  select case
    when p_role in ('supervisor', 'manager') then true
    when p_role = 'reception' then p_key in ('workshop.create', 'workshop.assign', 'workshop.diagnose', 'workshop.add_parts',
      'workshop.add_labor', 'workshop.quote', 'workshop.progress', 'workshop.view_all', 'workshop.remove_line',
      'workshop.invoice', 'workshop.deliver', 'workshop.parts_order', 'workshop.warranty',
      'workshop.appointments', 'workshop.reminders', 'workshop.diag_fee', 'workshop.decline', 'workshop.tests',
      'workshop.owner_change', 'workshop.units_view', 'workshop.unclaimed', 'workshop.notes', 'workshop.label')
    when p_role = 'technician' then p_key in ('workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor', 'workshop.progress', 'workshop.tests',
      'workshop.notes')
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
      'workshop.view_all', 'workshop.remove_line', 'workshop.parts_order', 'workshop.tests', 'workshop.notes', 'workshop.label']
    when p_role = 'cashier' then array['workshop.invoice', 'workshop.deliver', 'workshop.deliver_unpaid', 'workshop.advance', 'workshop.invoice_credit',
      'workshop.units_view', 'workshop.used_buy', 'workshop.unclaimed', 'workshop.storage_waive', 'workshop.notes', 'workshop.label']
    when p_role = 'storekeeper' then array['workshop.parts_order', 'workshop.parts_receive', 'workshop.units_view', 'workshop.units_receive']
    else '{}'::text[] end;
$function$;
