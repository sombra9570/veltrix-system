-- Eventos aparte de la caja: cada venta confirmada o anulada y cada cobro o cobro borrado deja un
-- evento en business_events, dentro de la misma operación. Un proceso aparte (cada minuto) los
-- atiende con reintentos; si un evento falla 8 veces, avisa en la campana del superadmin.
-- Así los avisos, correos, WhatsApp o un CRM se cuelgan de los eventos y nunca frenan la caja.
-- El primer aviso que pasa a este proceso es el de cobros en la ruta (antes se hacía dentro del cobro).

create table public.business_events (
  id bigint generated always as identity primary key,
  org_id uuid not null,
  branch_id uuid,
  kind text not null check (kind in ('sale_completed', 'sale_cancelled', 'payment_received', 'payment_reversed')),
  ref_id uuid not null,
  actor_id uuid,
  payload jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  attempts int not null default 0,
  next_at timestamptz not null default now(),
  done_at timestamptz,
  failed_at timestamptz,
  last_error text
);
create index business_events_pending on public.business_events (next_at, id) where done_at is null and failed_at is null;
create index business_events_org on public.business_events (org_id, created_at);
alter table public.business_events enable row level security;
revoke all on table public.business_events from public, anon, authenticated;
grant all on table public.business_events to service_role;

-- Aviso de actividad en la ruta: ahora también sirve para quien hizo el cambio antes (desde un evento)
drop function if exists public.route_activity_notice(uuid, text);

create or replace function public.route_activity_notice(p_route uuid, p_text text, p_actor uuid default auth.uid())
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
declare r collection_routes; who text;
begin
  if p_route is null or p_actor is null then return; end if;
  select * into r from collection_routes where id = p_route;
  if not found or not street_org(r.org_id) or r.collector_id is null or r.collector_id = p_actor then return; end if;
  if exists (select 1 from memberships m join profiles p on p.id = m.user_id
              where m.user_id = p_actor and m.org_id = r.org_id and m.role = 'owner'
                and m.is_active and m.deleted_at is null and p.is_active) then
    who := 'El administrador';
  elsif exists (select 1 from memberships m
                 where m.user_id = p_actor and m.org_id = r.org_id and m.role = 'manager'
                   and m.is_active and m.deleted_at is null) then
    who := 'El gerente';
  else return; end if;
  insert into route_notices (org_id, route_id, kind, body, created_by)
  values (r.org_id, r.id, 'activity', who || ' ' || p_text, p_actor);
end $function$;

revoke all on function public.route_activity_notice(uuid, text, uuid) from public, anon, authenticated;
grant execute on function public.route_activity_notice(uuid, text, uuid) to service_role;

-- Cobros: el disparador que avisaba en la ruta ahora solo deja el evento
alter trigger notice_payment on public.payments rename to payments_events;
alter function public.trg_notice_payment() rename to emit_payment_event;

create or replace function public.emit_payment_event()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  insert into business_events (org_id, branch_id, kind, ref_id, actor_id, payload)
  values (new.org_id, new.branch_id,
          case when new.reverses_payment_id is null then 'payment_received' else 'payment_reversed' end,
          new.id, auth.uid(),
          jsonb_build_object('customer_id', new.customer_id, 'amount', new.amount, 'currency', new.currency,
                             'method', new.method, 'origin', new.origin_type, 'route_id', new.route_id,
                             'shift_id', new.shift_id, 'reverses', new.reverses_payment_id,
                             'cascade', coalesce(current_setting('veltrix.cascade_delete', true), '') = '1'));
  return null;
end $function$;

revoke all on function public.emit_payment_event() from public, anon, authenticated;
grant execute on function public.emit_payment_event() to service_role;

-- Ventas: confirmada o anulada
create or replace function public.emit_order_event()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v_kind text;
begin
  if new.status = 'confirmed' then v_kind := 'sale_completed';
  elsif old.status = 'confirmed' and new.status = 'cancelled' then v_kind := 'sale_cancelled';
  else return null; end if;
  insert into business_events (org_id, branch_id, kind, ref_id, actor_id, payload)
  values (new.org_id, new.branch_id, v_kind, new.id, auth.uid(),
          jsonb_build_object('customer_id', new.customer_id, 'total', new.total_amount, 'currency', new.currency,
                             'condition', new.payment_condition, 'type', new.order_type, 'ticket', new.ticket_no,
                             'route_id', new.route_id,
                             'cascade', coalesce(current_setting('veltrix.cascade_delete', true), '') = '1'));
  return null;
end $function$;

revoke all on function public.emit_order_event() from public, anon, authenticated;
grant execute on function public.emit_order_event() to service_role;

create trigger orders_events after update of status on public.orders
  for each row when (old.status is distinct from new.status) execute function public.emit_order_event();

-- Qué hace cada evento (aquí se cuelgan los avisos, correos, WhatsApp o un CRM)
create or replace function public.handle_business_event(e business_events)
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v_route uuid := (e.payload->>'route_id')::uuid; v_amount numeric := (e.payload->>'amount')::numeric;
begin
  if e.kind in ('payment_received', 'payment_reversed') then
    -- Aviso al cobrador cuando el administrador o el gerente toca cobros de su ruta
    if v_route is not null and not coalesce((e.payload->>'cascade')::boolean, false) then
      if e.kind = 'payment_received' then
        perform route_activity_notice(v_route, 'registró un cobro de ' || money_txt(v_amount) || ' a ' || cust_name((e.payload->>'customer_id')::uuid) || '.', e.actor_id);
      else
        perform route_activity_notice(v_route, 'borró un cobro de ' || money_txt(abs(v_amount)) || ' de ' || cust_name((e.payload->>'customer_id')::uuid) || '.', e.actor_id);
      end if;
    end if;
  end if;
end $function$;

revoke all on function public.handle_business_event(business_events) from public, anon, authenticated;
grant execute on function public.handle_business_event(business_events) to service_role;

-- Atiende los eventos pendientes; reintenta con espera creciente (1, 2, 4… hasta 60 minutos)
create or replace function public.process_business_events(p_limit int default 200)
returns int
language plpgsql
security definer
set search_path to 'public'
as $function$
declare e business_events%rowtype; v_err text; v_n int := 0;
begin
  for e in
    select * from business_events
     where done_at is null and failed_at is null and next_at <= now()
     order by next_at, id limit p_limit
     for update skip locked
  loop
    begin
      perform handle_business_event(e);
      update business_events set done_at = now(), attempts = attempts + 1, last_error = null where id = e.id;
      v_n := v_n + 1;
    exception when others then
      get stacked diagnostics v_err = message_text;
      if e.attempts + 1 >= 8 then
        update business_events set attempts = attempts + 1, last_error = left(v_err, 1000), failed_at = now() where id = e.id;
        perform report_app_error('base', 'Evento sin atender: ' || e.kind, left(v_err, 1000) || ' · evento ' || e.id);
      else
        update business_events set attempts = attempts + 1, last_error = left(v_err, 1000),
               next_at = now() + make_interval(mins => least(power(2, e.attempts)::int, 60))
         where id = e.id;
      end if;
    end;
  end loop;
  return v_n;
end $function$;

revoke all on function public.process_business_events(int) from public, anon, authenticated;
grant execute on function public.process_business_events(int) to service_role;

-- Limpieza: eventos atendidos o fallidos de más de 90 días, y el historial de tareas programadas de más de 7 días
create or replace function public.business_events_cleanup()
returns void
language sql
security definer
set search_path to 'public'
as $function$
  delete from business_events where coalesce(done_at, failed_at) < now() - interval '90 days';
  delete from cron.job_run_details where end_time < now() - interval '7 days';
$function$;

revoke all on function public.business_events_cleanup() from public, anon, authenticated;
grant execute on function public.business_events_cleanup() to service_role;

select cron.schedule('veltrix-business-events', '* * * * *', 'select public.process_business_events()');
select cron.schedule('veltrix-business-events-cleanup', '29 4 * * *', 'select public.business_events_cleanup()');
