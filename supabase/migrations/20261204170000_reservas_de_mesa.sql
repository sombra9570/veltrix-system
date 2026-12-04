-- Reservas de mesa (restaurante)
--   tables.reservations  anotar, cambiar y cancelar reservas (por defecto: cajero y encargado)
-- La mesa reservada muestra la hora en el tablero; al llegar el cliente se "sienta" y se abre la mesa.

create table if not exists table_reservations (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references organizations(id),
  branch_id uuid not null references branches(id),
  table_id uuid references dining_tables(id),
  name text not null check (length(trim(name)) between 1 and 80),
  phone text check (phone is null or length(phone) <= 30),
  guests int not null default 2 check (guests between 1 and 200),
  at timestamptz not null,
  notes text check (notes is null or length(notes) <= 300),
  status text not null default 'booked' check (status in ('booked', 'seated', 'cancelled', 'no_show')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists table_reservations_branch_at on table_reservations (branch_id, at);
alter table table_reservations enable row level security; -- solo por las funciones de abajo

drop trigger if exists live_table_reservations on table_reservations;
create trigger live_table_reservations after insert or update on table_reservations for each row execute function live_ping('tables');

do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.perm_catalog()'::regprocedure);
  n := replace(d, $x$'tables.split', 'tables.reopen']$x$, $x$'tables.split', 'tables.reopen', 'tables.reservations']$x$);
  assert n <> d, 'catálogo';
  execute n;

  d := pg_get_functiondef('public.role_offered_keys_base(text)'::regprocedure);
  n := replace(d, $x$'tables.close','tables.split','tables.reopen']$x$, $x$'tables.close','tables.split','tables.reopen','tables.reservations']$x$);
  n := replace(n, $x$'tables.close','kitchen.sold_out','tables.split','tables.reopen']$x$, $x$'tables.close','kitchen.sold_out','tables.split','tables.reopen','tables.reservations']$x$);
  assert n <> d, 'ofrecidos';
  execute n;

  -- por defecto: el cajero (atiende el teléfono y la entrada); el mozo no
  d := pg_get_functiondef('public.role_default_keys(text)'::regprocedure);
  n := replace(d, $x$'payments.reverse','sales.cancel_request','store.orders','tables.transfer','tables.others','tables.close','tables.split']$x$,
                  $x$'payments.reverse','sales.cancel_request','store.orders','tables.transfer','tables.others','tables.close','tables.split','tables.reservations']$x$);
  assert n <> d, 'por defecto';
  execute n;

  -- Tablero: la próxima reserva de cada mesa (desde 30 min atrás, mismo día)
  d := pg_get_functiondef('public.tables_board(uuid)'::regprocedure);
  n := replace(d, $x$'cooking', (select count(*) from order_items where order_id = o.id and kitchen_status in ('pending','preparing')))$x$,
                  $x$'cooking', (select count(*) from order_items where order_id = o.id and kitchen_status in ('pending','preparing')),
             'reservation', (select jsonb_build_object('id', r.id, 'at', r.at, 'name', r.name, 'guests', r.guests)
                               from table_reservations r
                              where r.table_id = t.id and r.status = 'booked'
                                and r.at >= now() - interval '30 minutes' and r.at < now() + interval '18 hours'
                              order by r.at limit 1))$x$);
  assert n <> d, 'tablero';
  execute n;
end $mig$;

create or replace function public.reservations_list(p_branch uuid, p_day date)
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $$
declare v_tz text;
begin
  if not can_serve_tables(p_branch) then raise exception 'PERM_DENIED'; end if;
  select coalesce(timezone, 'UTC') into v_tz from branches where id = p_branch;
  return jsonb_build_object(
    'can', has_perm('tables.reservations', p_branch),
    'items', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'table_id', r.table_id, 'table', t.name, 'name', r.name, 'phone', r.phone,
                 'guests', r.guests, 'at', r.at, 'notes', r.notes, 'status', r.status) order by r.at)
       from table_reservations r left join dining_tables t on t.id = r.table_id
      where r.branch_id = p_branch and (r.at at time zone v_tz)::date = p_day), '[]'::jsonb));
end $$;

create or replace function public.save_reservation(p_id uuid, p_branch uuid, p_table uuid, p_name text, p_phone text, p_guests int, p_at timestamptz, p_notes text)
 returns uuid language plpgsql security definer set search_path to 'public'
as $$
declare b branches%rowtype; v_id uuid := p_id;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_serve_tables(b.id) or not has_perm('tables.reservations', b.id) then raise exception 'PERM_DENIED'; end if;
  if not org_writable(b.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'RES_NAME'; end if;
  if p_at is null or p_at < now() - interval '1 hour' then raise exception 'RES_TIME'; end if;
  if p_guests is null or p_guests < 1 or p_guests > 200 then raise exception 'RES_GUESTS'; end if;
  if p_table is not null and not exists (select 1 from dining_tables where id = p_table and branch_id = b.id) then raise exception 'PERM_DENIED'; end if;
  -- La misma mesa no se reserva dos veces con menos de 90 minutos de diferencia
  if p_table is not null and exists (select 1 from table_reservations r where r.table_id = p_table and r.status = 'booked'
       and r.id is distinct from v_id and abs(extract(epoch from (r.at - p_at))) < 90 * 60) then
    raise exception 'RES_CONFLICT';
  end if;
  if v_id is null then
    insert into table_reservations (org_id, branch_id, table_id, name, phone, guests, at, notes, created_by)
    values (b.org_id, b.id, p_table, left(trim(p_name), 80), nullif(left(trim(coalesce(p_phone, '')), 30), ''), p_guests, p_at,
            nullif(left(trim(coalesce(p_notes, '')), 300), ''), auth.uid())
    returning id into v_id;
  else
    update table_reservations set table_id = p_table, name = left(trim(p_name), 80), phone = nullif(left(trim(coalesce(p_phone, '')), 30), ''),
           guests = p_guests, at = p_at, notes = nullif(left(trim(coalesce(p_notes, '')), 300), ''), updated_at = now()
     where id = v_id and branch_id = b.id and status = 'booked';
    if not found then raise exception 'RES_CLOSED'; end if;
  end if;
  return v_id;
end $$;

-- Llegó (seated), no vino (no_show) o se canceló
create or replace function public.set_reservation_status(p_id uuid, p_status text)
 returns void language plpgsql security definer set search_path to 'public'
as $$
declare r table_reservations%rowtype;
begin
  select * into r from table_reservations where id = p_id;
  if not found then raise exception 'PERM_DENIED'; end if;
  if p_status not in ('seated', 'cancelled', 'no_show') then raise exception 'RES_STATUS'; end if;
  -- Sentar al cliente lo puede hacer quien atiende mesas; cancelar o marcar "no vino", quien maneja reservas
  if p_status = 'seated' then
    if not can_serve_tables(r.branch_id) then raise exception 'PERM_DENIED'; end if;
  elsif not has_perm('tables.reservations', r.branch_id) then raise exception 'PERM_DENIED'; end if;
  if r.status <> 'booked' then raise exception 'RES_CLOSED'; end if;
  update table_reservations set status = p_status, updated_at = now() where id = r.id;
end $$;

revoke all on function public.reservations_list(uuid, date) from public, anon;
revoke all on function public.save_reservation(uuid, uuid, uuid, text, text, int, timestamptz, text) from public, anon;
revoke all on function public.set_reservation_status(uuid, text) from public, anon;
grant execute on function public.reservations_list(uuid, date) to authenticated;
grant execute on function public.save_reservation(uuid, uuid, uuid, text, text, int, timestamptz, text) to authenticated;
grant execute on function public.set_reservation_status(uuid, text) to authenticated;
