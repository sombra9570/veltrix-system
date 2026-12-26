-- Taller: mejoras tras comparar con los sistemas líderes (Tekmetric, Shopmonkey), aprobadas el 26 dic.
-- Cada una la activa o no el administrador (permisos y ajustes en Permisos); cada acción, su permiso.
--  1) Seguimiento de trabajos rechazados: lista de lo que el cliente no aprobó en la inspección, para avisarle.
--  2) Citas pedidas por el cliente en línea: enlace/QR por sucursal; recepción confirma o rechaza.
--  3) Reseña al entregar: si el cliente califica 4 o 5 en la encuesta, ve el enlace de reseña de la empresa.

-- ============ 1. Seguimiento de trabajos rechazados ============
alter table public.work_order_inspections
  add column if not exists followup_count smallint not null default 0,
  add column if not exists followup_at timestamptz,
  add column if not exists followup_by uuid references public.profiles(id),
  add column if not exists dismissed_at timestamptz,
  add column if not exists dismissed_by uuid references public.profiles(id);

-- Regla única: un trabajo recomendado sigue pendiente si el cliente no lo aprobó, la orden se entregó, nadie lo descartó
-- y en una visita posterior del mismo vehículo ese punto no se aprobó ni salió bien.
create or replace function public._wo_reco_pending(i work_order_inspections)
returns boolean language sql stable set search_path to 'public' as $$
  select i.status in ('yellow', 'red') and coalesce(i.decision, 'declined') = 'declined' and i.dismissed_at is null
     and exists (select 1 from work_orders x where x.id = i.work_order_id and x.status = 'delivered' and x.asset_id is not null
                 and not exists (select 1 from work_orders y join work_order_inspections j on j.work_order_id = y.id
                                  where y.asset_id = x.asset_id and y.received_at > x.received_at and y.status <> 'cancelled'
                                    and j.item = i.item and (j.decision = 'approved' or j.status = 'green')));
$$;
revoke all on function public._wo_reco_pending(work_order_inspections) from public, anon, authenticated;

create or replace function public.wo_followups(p_branch uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  if not can_work_shop(p_branch) or not has_perm('workshop.followup', p_branch) then raise exception 'PERM_DENIED'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', i.id, 'item', i.item, 'status', i.status, 'note', i.note,
            'estimate', i.estimate, 'at', w.received_at, 'wo_id', w.id, 'currency', o.currency,
            'customer', c.name, 'phone', c.phone,
            'vehicle', nullif(concat_ws(' ', a.brand, a.model), ''), 'identifier', a.identifier, 'asset_id', a.id,
            'contacts', i.followup_count, 'contacted_at', i.followup_at,
            'contacted_by', (select full_name from profiles where id = i.followup_by))
            order by (i.status = 'red') desc, w.received_at), '[]'::jsonb)
            from work_order_inspections i
            join work_orders w on w.id = i.work_order_id
            join orders o on o.id = w.order_id
            left join customers c on c.id = o.customer_id
            left join assets a on a.id = w.asset_id
           where w.branch_id = p_branch and _wo_reco_pending(i));
end $$;
revoke all on function public.wo_followups(uuid) from public, anon;
grant execute on function public.wo_followups(uuid) to authenticated;

create or replace function public._wo_reco_for(p_id uuid, p_perm text)
returns work_order_inspections language plpgsql stable security definer set search_path to 'public' as $$
declare i work_order_inspections%rowtype;
begin
  select * into i from work_order_inspections where id = p_id;
  if not found or not can_work_shop(i.branch_id) or not has_perm(p_perm, i.branch_id) then raise exception 'PERM_DENIED'; end if;
  if not _wo_reco_pending(i) then raise exception 'WO_RECO_DONE'; end if;
  return i;
end $$;
revoke all on function public._wo_reco_for(uuid, text) from public, anon, authenticated;

-- Se avisó al cliente (el WhatsApp lo abre la pantalla): queda cuántas veces, cuándo y quién
create or replace function public.wo_followup_contact(p_id uuid)
returns void language plpgsql security definer set search_path to 'public' as $$
declare i work_order_inspections%rowtype;
begin
  i := _wo_reco_for(p_id, 'workshop.followup');
  update work_order_inspections set followup_count = least(followup_count + 1, 99), followup_at = now(), followup_by = auth.uid()
   where id = i.id;
end $$;
revoke all on function public.wo_followup_contact(uuid) from public, anon;
grant execute on function public.wo_followup_contact(uuid) to authenticated;

-- Descartar (el cliente ya lo hizo en otro lado, vendió el vehículo…): sale de la lista y de los recomendados
create or replace function public.wo_followup_dismiss(p_id uuid)
returns void language plpgsql security definer set search_path to 'public' as $$
declare i work_order_inspections%rowtype;
begin
  i := _wo_reco_for(p_id, 'workshop.followup_dismiss');
  update work_order_inspections set dismissed_at = now(), dismissed_by = auth.uid() where id = i.id;
end $$;
revoke all on function public.wo_followup_dismiss(uuid) from public, anon;
grant execute on function public.wo_followup_dismiss(uuid) to authenticated;

-- ============ 2. Citas pedidas en línea ============
alter table public.workshop_appointments drop constraint if exists workshop_appointments_status_check;
alter table public.workshop_appointments add constraint workshop_appointments_status_check
  check (status in ('requested', 'scheduled', 'arrived', 'cancelled', 'no_show'));
alter table public.workshop_appointments add column if not exists online boolean not null default false;

-- Horario de citas en línea por sucursal (lo fija el dueño). days: 0 domingo … 6 sábado.
create table if not exists public.workshop_booking (
  branch_id uuid primary key references public.branches(id) on delete cascade,
  org_id uuid not null references public.organizations(id) on delete cascade,
  enabled boolean not null default false,
  token uuid not null unique default gen_random_uuid(),
  days smallint[] not null default '{1,2,3,4,5,6}' check (days <@ '{0,1,2,3,4,5,6}' and cardinality(days) between 1 and 7),
  open_at time not null default '08:00',
  close_at time not null default '18:00',
  slot_minutes smallint not null default 60 check (slot_minutes between 15 and 240),
  per_slot smallint not null default 1 check (per_slot between 1 and 20),
  days_ahead smallint not null default 14 check (days_ahead between 1 and 60),
  updated_at timestamptz not null default now(),
  check (open_at < close_at));
alter table public.workshop_booking enable row level security;
revoke all on public.workshop_booking from public, anon, authenticated;

-- Turnos libres de una sucursal (regla única: la usan la página pública y la que registra el pedido)
create or replace function public._booking_slots(p_branch uuid)
returns table (slot timestamptz) language sql stable security definer set search_path to 'public' as $$
  with s as (select k.*, coalesce(b.timezone, 'UTC') tz from workshop_booking k join branches b on b.id = k.branch_id
              where k.branch_id = p_branch and k.enabled and b.deleted_at is null),
       d as (select s.*, g::date as day
               from s, generate_series((now() at time zone s.tz)::date, (now() at time zone s.tz)::date + s.days_ahead, interval '1 day') g
              where extract(dow from g)::smallint = any(s.days)),
       t as (select d.per_slot, (ts at time zone d.tz) as slot
               from d, generate_series(d.day + d.open_at, d.day + d.close_at - make_interval(mins => d.slot_minutes::int),
                                       make_interval(mins => d.slot_minutes::int)) ts)
  select t.slot from t
   where t.slot > now() + interval '1 hour'
     and (select count(*) from workshop_appointments a where a.branch_id = p_branch and a.scheduled_at = t.slot
            and a.status in ('requested', 'scheduled', 'arrived')) < t.per_slot
   order by t.slot;
$$;
revoke all on function public._booking_slots(uuid) from public, anon, authenticated;

-- Página pública: datos del negocio y turnos libres (solo si la sucursal tiene las citas en línea activas)
create or replace function public.wo_booking_public(p_token uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare k workshop_booking%rowtype; b branches%rowtype;
begin
  select * into k from workshop_booking where token = p_token and enabled;
  if not found then return null; end if;
  select * into b from branches where id = k.branch_id and deleted_at is null;
  if not found then return null; end if;
  return jsonb_build_object('business', (select legal_name from companies where id = b.company_id), 'branch', b.name,
    'address', b.address, 'tz', coalesce(b.timezone, 'UTC'), 'profile', _workshop_profile(b.company_id),
    'slots', (select coalesce(jsonb_agg(s.slot order by s.slot), '[]'::jsonb) from _booking_slots(b.id) s));
end $$;
revoke all on function public.wo_booking_public(uuid) from public;
grant execute on function public.wo_booking_public(uuid) to anon, authenticated;

-- El cliente pide la cita: queda "pedida" hasta que recepción la confirme. Hasta 3 pedidos abiertos por teléfono.
create or replace function public.wo_booking_request(p_token uuid, p_slot timestamptz, p_name text, p_phone text, p_vehicle text, p_reason text)
returns void language plpgsql security definer set search_path to 'public' as $$
declare k workshop_booking%rowtype; b branches%rowtype; v_phone text := regexp_replace(coalesce(p_phone, ''), '[^0-9+]', '', 'g');
begin
  select * into k from workshop_booking where token = p_token and enabled;
  if not found then raise exception 'BOOKING_OFF'; end if;
  select * into b from branches where id = k.branch_id and deleted_at is null;
  if not found then raise exception 'BOOKING_OFF'; end if;
  if length(btrim(coalesce(p_name, ''))) not between 2 and 80 then raise exception 'BOOKING_NAME'; end if;
  if length(regexp_replace(v_phone, '\D', '', 'g')) not between 7 and 15 then raise exception 'BOOKING_PHONE'; end if;
  if length(coalesce(p_vehicle, '')) > 80 or length(coalesce(p_reason, '')) > 300 then raise exception 'BOOKING_TEXT'; end if;
  perform pg_advisory_xact_lock(hashtextextended(k.branch_id::text, 7));
  if not exists (select 1 from _booking_slots(b.id) s where s.slot = p_slot) then raise exception 'BOOKING_SLOT'; end if;
  if (select count(*) from workshop_appointments where branch_id = b.id and online and status = 'requested'
        and regexp_replace(coalesce(phone, ''), '[^0-9+]', '', 'g') = v_phone and scheduled_at > now()) >= 3 then
    raise exception 'BOOKING_LIMIT';
  end if;
  insert into workshop_appointments (org_id, company_id, branch_id, customer_id, customer_name, phone, vehicle, reason, scheduled_at, status, online)
  values (b.org_id, b.company_id, b.id,
          (select id from customers where company_id = b.company_id and deleted_at is null and not is_walk_in
              and regexp_replace(coalesce(phone, ''), '[^0-9+]', '', 'g') = v_phone order by created_at limit 1),
          left(btrim(p_name), 80), v_phone, nullif(left(btrim(coalesce(p_vehicle, '')), 80), ''),
          nullif(left(btrim(coalesce(p_reason, '')), 300), ''), p_slot, 'requested', true);
end $$;
revoke all on function public.wo_booking_request(uuid, timestamptz, text, text, text, text) from public;
grant execute on function public.wo_booking_request(uuid, timestamptz, text, text, text, text) to anon, authenticated;

-- Recepción: citas pedidas en línea que esperan respuesta (de cualquier día)
create or replace function public.wo_booking_pending(p_branch uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  if not can_work_shop(p_branch) or not has_perm('workshop.booking', p_branch) then raise exception 'PERM_DENIED'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'customer', a.customer_name, 'phone', a.phone, 'vehicle', a.vehicle,
            'reason', a.reason, 'at', a.scheduled_at, 'requested_at', a.created_at) order by a.scheduled_at), '[]'::jsonb)
            from workshop_appointments a where a.branch_id = p_branch and a.status = 'requested' and a.scheduled_at > now());
end $$;
revoke all on function public.wo_booking_pending(uuid) from public, anon;
grant execute on function public.wo_booking_pending(uuid) to authenticated;

-- Confirmar (pasa a la agenda) o rechazar (se anula); el aviso al cliente lo abre la pantalla por WhatsApp
create or replace function public.wo_booking_decide(p_id uuid, p_accept boolean)
returns void language plpgsql security definer set search_path to 'public' as $$
declare a workshop_appointments%rowtype;
begin
  select * into a from workshop_appointments where id = p_id;
  if not found or not can_work_shop(a.branch_id) or not has_perm('workshop.booking', a.branch_id) then raise exception 'PERM_DENIED'; end if;
  if a.status <> 'requested' then raise exception 'WO_BAD_STEP'; end if;
  update workshop_appointments set status = case when p_accept then 'scheduled' else 'cancelled' end, updated_at = now() where id = a.id;
end $$;
revoke all on function public.wo_booking_decide(uuid, boolean) from public, anon;
grant execute on function public.wo_booking_decide(uuid, boolean) to authenticated;

-- Ajustes del dueño: sucursales con taller y su horario de citas en línea
create or replace function public.branch_booking(p_org uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  if not is_org_owner(p_org) then raise exception 'Sin permiso'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'company', c.legal_name,
            'enabled', coalesce(k.enabled, false), 'token', k.token, 'days', coalesce(k.days, '{1,2,3,4,5,6}'),
            'open_at', to_char(coalesce(k.open_at, '08:00'), 'HH24:MI'), 'close_at', to_char(coalesce(k.close_at, '18:00'), 'HH24:MI'),
            'slot_minutes', coalesce(k.slot_minutes, 60), 'per_slot', coalesce(k.per_slot, 1), 'days_ahead', coalesce(k.days_ahead, 14))
            order by c.created_at, b.created_at), '[]'::jsonb)
            from branches b join companies c on c.id = b.company_id
            left join workshop_booking k on k.branch_id = b.id
           where b.org_id = p_org and b.deleted_at is null and c.deleted_at is null and 'workshop' = any(company_modules(c.id)));
end $$;
revoke all on function public.branch_booking(uuid) from public, anon;
grant execute on function public.branch_booking(uuid) to authenticated;

create or replace function public.set_branch_booking(p_branch uuid, p_enabled boolean, p_days smallint[], p_open time, p_close time,
                                                     p_slot_minutes integer, p_per_slot integer, p_days_ahead integer)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare b branches%rowtype;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not is_org_owner(b.org_id) then raise exception 'Sin permiso'; end if;
  if not ('workshop' = any(company_modules(b.company_id))) then raise exception 'PERM_DENIED'; end if;
  if p_days is null or cardinality(p_days) = 0 or not (p_days <@ '{0,1,2,3,4,5,6}'::smallint[]) then raise exception 'BOOKING_DAYS'; end if;
  if p_open is null or p_close is null or p_open >= p_close then raise exception 'BOOKING_HOURS'; end if;
  if p_slot_minutes not between 15 and 240 or p_per_slot not between 1 and 20 or p_days_ahead not between 1 and 60 then raise exception 'BOOKING_RANGE'; end if;
  insert into workshop_booking (branch_id, org_id, enabled, days, open_at, close_at, slot_minutes, per_slot, days_ahead)
  values (b.id, b.org_id, coalesce(p_enabled, false), (select array_agg(distinct d order by d) from unnest(p_days) d), p_open, p_close,
          p_slot_minutes, p_per_slot, p_days_ahead)
  on conflict (branch_id) do update set enabled = excluded.enabled, days = excluded.days, open_at = excluded.open_at,
     close_at = excluded.close_at, slot_minutes = excluded.slot_minutes, per_slot = excluded.per_slot,
     days_ahead = excluded.days_ahead, updated_at = now();
  return branch_booking(b.org_id);
end $$;
revoke all on function public.set_branch_booking(uuid, boolean, smallint[], time, time, integer, integer, integer) from public, anon;
grant execute on function public.set_branch_booking(uuid, boolean, smallint[], time, time, integer, integer, integer) to authenticated;

-- ============ 3. Reseña al entregar ============
alter table public.companies add column if not exists review_url text
  check (review_url is null or (review_url ~ '^https://' and length(review_url) <= 300));

create or replace function public.company_review(p_org uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  if not is_org_owner(p_org) then raise exception 'Sin permiso'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.legal_name, 'review_url', c.review_url) order by c.created_at), '[]'::jsonb)
            from companies c where c.org_id = p_org and c.deleted_at is null and 'workshop' = any(company_modules(c.id)));
end $$;
revoke all on function public.company_review(uuid) from public, anon;
grant execute on function public.company_review(uuid) to authenticated;

create or replace function public.set_company_review(p_company uuid, p_url text)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_org uuid; v text := nullif(btrim(coalesce(p_url, '')), '');
begin
  select org_id into v_org from companies where id = p_company and deleted_at is null;
  if v_org is null or not is_org_owner(v_org) then raise exception 'Sin permiso'; end if;
  if v is not null and (v !~ '^https://[^\s]+$' or length(v) > 300) then raise exception 'REVIEW_URL'; end if;
  update companies set review_url = v, updated_at = now() where id = p_company;
  return company_review(v_org);
end $$;
revoke all on function public.set_company_review(uuid, text) from public, anon;
grant execute on function public.set_company_review(uuid, text) to authenticated;

-- wo_public: el enlace de reseña solo cuando el cliente calificó 4 o 5 (se edita la definición viva, sin tocar lo demás)
do $m$
declare d text; old text := '''survey'', case when w.survey_at is not null then w.survey_rating end,';
begin
  select pg_get_functiondef('public.wo_public(uuid)'::regprocedure) into d;
  if position('review_url' in d) = 0 then
    if position(old in d) = 0 then raise exception 'wo_public cambió: revisar'; end if;
    execute replace(d, old, old || '
    ''review_url'', case when w.survey_rating >= 4 then (select review_url from companies where id = w.company_id) end,');
  end if;
end $m$;

-- ============ Permisos: una acción cada uno ============
create or replace function public.workshop_perm_keys()
 returns text[] language sql immutable set search_path to 'public' as $function$
  select array['workshop.create', 'workshop.assign', 'workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor',
    'workshop.price', 'workshop.remove_line', 'workshop.quote', 'workshop.progress', 'workshop.view_all', 'workshop.invoice',
    'workshop.deliver', 'workshop.deliver_unpaid', 'workshop.cancel', 'workshop.advance', 'workshop.parts_order',
    'workshop.warranty', 'workshop.appointments', 'workshop.reminders', 'workshop.reports',
    'workshop.parts_receive', 'workshop.packages', 'workshop.invoice_credit', 'workshop.pay_commission',
    'workshop.diag_fee', 'workshop.decline', 'workshop.tests', 'workshop.owner_change',
    'workshop.units_view', 'workshop.units_receive', 'workshop.units_setup', 'workshop.used_buy', 'workshop.unclaimed',
    'workshop.abandon', 'workshop.storage_waive', 'workshop.notes', 'workshop.label', 'workshop.location',
    'workshop.followup', 'workshop.followup_dismiss', 'workshop.booking'];
$function$;
-- Por defecto: gerente y supervisor (todo); recepción no las tiene hasta que el administrador se las da (se le ofrecen).
-- workshop_perm_default no cambia: las claves nuevas quedan apagadas para los demás roles.;
