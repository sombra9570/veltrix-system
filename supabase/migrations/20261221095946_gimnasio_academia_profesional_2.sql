-- Gimnasio y academia profesional, segunda parte (se aplicó en dos migraciones por su tamaño; la primera es
-- 20261221095547_gimnasio_academia_profesional.sql, con la descripción completa).

-- Quitar un beneficiario del plan familiar (libera su cupo)
create or replace function public.mb_family_remove(p_membership uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype;
begin
  m := _mb_membership(p_membership, 'members.family');
  if m.parent_id is null then raise exception 'MB_NOT_FAMILY'; end if;
  if m.status = 'cancelled' then raise exception 'MB_CANCELLED'; end if;
  update mb_memberships set status = 'cancelled', cancelled_at = now(), cancelled_by = auth.uid() where id = m.id;
  update mb_bookings set status = 'cancelled' where membership_id = m.id and status = 'booked' and session_date >= branch_today(m.branch_id);
  update mb_waitlist set status = 'left', updated_at = now() where membership_id = m.id and status = 'waiting';
end $function$;
revoke all on function public.mb_family_remove(uuid) from public, anon;
grant execute on function public.mb_family_remove(uuid) to authenticated;

-- Convenios de empresa (permiso "Configurar convenios de empresa")
create or replace function public.mb_agreement_save(p_id uuid, p_branch uuid, p_name text, p_discount numeric)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid := p_id; v_name text := nullif(trim(coalesce(p_name, '')), '');
begin
  b := _mb_need(p_branch, 'members.agreements');
  if v_name is null then raise exception 'MB_AGREEMENT_NAME'; end if;
  if p_discount is null or p_discount <= 0 or p_discount > 90 then raise exception 'MB_AGREEMENT_DISCOUNT'; end if;
  if exists (select 1 from mb_agreements where branch_id = b.id and deleted_at is null and lower(trim(name)) = lower(v_name) and id is distinct from p_id) then
    raise exception 'MB_AGREEMENT_EXISTS';
  end if;
  if v_id is null then
    insert into mb_agreements (branch_id, name, discount_pct) values (b.id, left(v_name, 80), round(p_discount, 2)) returning id into v_id;
  else
    update mb_agreements set name = left(v_name, 80), discount_pct = round(p_discount, 2) where id = v_id and branch_id = b.id and deleted_at is null;
    if not found then raise exception 'MB_AGREEMENT'; end if;
  end if;
  return v_id;
end $function$;
revoke all on function public.mb_agreement_save(uuid, uuid, text, numeric) from public, anon;
grant execute on function public.mb_agreement_save(uuid, uuid, text, numeric) to authenticated;

create or replace function public.mb_agreement_remove(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare a mb_agreements%rowtype;
begin
  select * into a from mb_agreements where id = p_id and deleted_at is null for update;
  if not found then raise exception 'MB_AGREEMENT'; end if;
  perform _mb_need(a.branch_id, 'members.agreements');
  update mb_agreements set deleted_at = now() where id = a.id;   -- las membresías vendidas conservan su precio
end $function$;
revoke all on function public.mb_agreement_remove(uuid) from public, anon;
grant execute on function public.mb_agreement_remove(uuid) to authenticated;

-- Cambio de plan (permiso "Cambiar de plan"): el nuevo plan corre desde hoy hasta el mismo vencimiento. Se acredita lo que
-- quedaba del plan anterior y se cobra lo del nuevo por esos días: si da más, la diferencia queda como cuota para cobrar en
-- caja; si da menos, se suman días al vencimiento. Solo entre planes por período (no cursos, prueba, personal ni familiar).
create or replace function public.mb_change_plan(p_membership uuid, p_plan uuid)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; old_pl mb_plans%rowtype; pl mb_plans%rowtype; v_today date; v_days int; v_credit numeric; v_charge numeric;
        v_diff numeric; v_add int := 0; v_order uuid; x mb_memberships%rowtype; v_price numeric;
begin
  m := _mb_membership(p_membership, 'members.change_plan');
  v_today := branch_today(m.branch_id);
  select * into old_pl from mb_plans where id = m.plan_id;
  select * into pl from mb_plans where id = p_plan and branch_id = m.branch_id and deleted_at is null;
  if not found then raise exception 'MB_PLAN_NOT_FOUND'; end if;
  if pl.id = old_pl.id then raise exception 'MB_CHANGE_PLAN'; end if;
  if m.parent_id is not null or m.group_id is not null
     or old_pl.kind <> 'period' or pl.kind <> 'period'
     or old_pl.trial or pl.trial or old_pl.periods is not null or pl.periods is not null or pl.requires_group
     or old_pl.seats > 1 or pl.seats > 1 then
    raise exception 'MB_CHANGE_PLAN';
  end if;
  if mb_state(m, v_today) not in ('active', 'pending') then raise exception '%', _mb_state_error(mb_state(m, v_today)); end if;
  if mb_debt(m.id) > 0.004 then raise exception 'MB_DEBT'; end if;
  -- El convenio de empresa sigue dando su descuento en el nuevo plan
  v_price := round(pl.price * (1 - coalesce((select discount_pct from mb_agreements where id = m.agreement_id), 0) / 100), 2);
  v_days := m.ends_on - greatest(v_today, m.starts_on) + 1;
  v_credit := round(m.price * v_days / old_pl.period_days, 2);
  v_charge := round(v_price * v_days / pl.period_days, 2);
  v_diff := v_charge - v_credit;
  update mb_memberships set plan_id = pl.id, price = v_price where id = m.id returning * into m;
  if v_diff > 0.004 then
    x := m; x.price := v_diff;
    v_order := _mb_issue(x, greatest(v_today, m.starts_on), m.ends_on, 0, left('Cambio de plan · ' || pl.name, 60));
  elsif v_diff < -0.004 and v_price > 0 then
    -- El saldo a favor se convierte en días del nuevo plan
    v_add := floor(-v_diff / (v_price / pl.period_days));
    update mb_memberships set ends_on = ends_on + v_add where id = m.id;
  end if;
  insert into mb_plan_changes (branch_id, membership_id, from_plan, to_plan, days_left, credit, charge, days_added, order_id)
  values (m.branch_id, m.id, old_pl.id, pl.id, v_days, v_credit, v_charge, v_add, v_order);
  return jsonb_build_object('days_left', v_days, 'credit', v_credit, 'charge', v_charge, 'difference', greatest(v_diff, 0), 'days_added', v_add);
end $function$;
revoke all on function public.mb_change_plan(uuid, uuid) from public, anon;
grant execute on function public.mb_change_plan(uuid, uuid) to authenticated;

-- Cambiar el entrenador de un paquete personal (permiso aparte): las sesiones que quedan las da el nuevo
create or replace function public.mb_trainer_set(p_membership uuid, p_trainer uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype;
begin
  m := _mb_membership(p_membership, 'members.trainer');
  if not (select personal from mb_plans where id = m.plan_id) then raise exception 'MB_NOT_PERSONAL'; end if;
  if m.status <> 'active' then raise exception 'MB_CANCELLED'; end if;
  if p_trainer is null or not _mb_trainer_ok(m.branch_id, p_trainer) then raise exception 'MB_TRAINER'; end if;
  update mb_memberships set trainer_id = p_trainer where id = m.id;
end $function$;
revoke all on function public.mb_trainer_set(uuid, uuid) from public, anon;
grant execute on function public.mb_trainer_set(uuid, uuid) to authenticated;

-- Renovar una membresía: el siguiente período (o un paquete nuevo de sesiones) y su cuota
create or replace function public.mb_renew(p_membership uuid)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype;
begin
  m := _mb_membership(p_membership, 'members.renew');
  return _mb_next_period(m.id);
end $function$;
revoke all on function public.mb_renew(uuid) from public, anon;
grant execute on function public.mb_renew(uuid) to authenticated;

-- Emitir las mensualidades: el siguiente período de cada membresía por período que vence antes de p_until
create or replace function public.mb_issue_dues(p_branch uuid, p_until date)
 returns integer
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_today date; r record; n int := 0;
begin
  b := _mb_need(p_branch, 'members.dues');
  v_today := branch_today(b.id);
  if p_until is null or p_until < v_today or p_until > v_today + 31 then raise exception 'MB_DUES_DATE'; end if;
  for r in select m.id from mb_memberships m join mb_plans pl on pl.id = m.plan_id
            where m.branch_id = b.id and m.status = 'active' and pl.kind = 'period' and not pl.trial and m.parent_id is null
              and m.ends_on < p_until and m.ends_on >= v_today - 31
              and (pl.periods is null or m.periods_issued < pl.periods)
            order by m.ends_on loop
    -- Puede hacer falta más de un período para llegar a la fecha (p. ej., un plan semanal)
    loop
      perform _mb_next_period(r.id);
      n := n + 1;
      exit when (select m.ends_on >= p_until or (pl.periods is not null and m.periods_issued >= pl.periods)
                   from mb_memberships m join mb_plans pl on pl.id = m.plan_id where m.id = r.id);
    end loop;
  end loop;
  return n;
end $function$;
revoke all on function public.mb_issue_dues(uuid, date) from public, anon;
grant execute on function public.mb_issue_dues(uuid, date) to authenticated;

-- Congelar: no deja pasar mientras dura y corre el vencimiento esos días (permiso aparte)
create or replace function public.mb_freeze(p_membership uuid, p_until date, p_note text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; v_today date; v_from date; r record;
begin
  m := _mb_membership(p_membership, 'members.freeze');
  if m.parent_id is not null then raise exception 'MB_FAMILY_MEMBER'; end if;
  v_today := branch_today(m.branch_id);
  if mb_state(m, v_today) not in ('active', 'pending') then raise exception '%', _mb_state_error(mb_state(m, v_today)); end if;
  if m.frozen_until is not null and m.frozen_until >= v_today then raise exception 'MB_FROZEN'; end if;
  v_from := greatest(v_today, m.starts_on);
  if p_until is null or p_until < v_from or p_until - v_from > 120 then raise exception 'MB_FREEZE_DATES'; end if;
  update mb_memberships set frozen_from = v_from, frozen_until = p_until, ends_on = ends_on + (p_until - v_from + 1),
         freeze_note = nullif(left(trim(coalesce(p_note, '')), 200), '')
   where id = m.id;
  perform _mb_family_sync(m.id);
  -- Las reservas de esos días se liberan (entra el primero de la lista de espera) y sale de las listas de espera de esos días
  update mb_waitlist set status = 'expired', updated_at = now()
   where membership_id = m.id and status = 'waiting' and session_date between v_from and p_until;
  for r in update mb_bookings set status = 'cancelled' where membership_id = m.id and status = 'booked' and session_date between v_from and p_until
           returning group_id, session_date loop
    perform _mb_promote(r.group_id, r.session_date);
  end loop;
end $function$;
revoke all on function public.mb_freeze(uuid, date, text) from public, anon;
grant execute on function public.mb_freeze(uuid, date, text) to authenticated;

-- Descongelar antes de tiempo: devuelve al vencimiento los días que no se usaron
create or replace function public.mb_unfreeze(p_membership uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; v_today date;
begin
  m := _mb_membership(p_membership, 'members.freeze');
  if m.parent_id is not null then raise exception 'MB_FAMILY_MEMBER'; end if;
  v_today := branch_today(m.branch_id);
  if m.frozen_until is null or m.frozen_until < v_today then raise exception 'MB_NOT_FROZEN'; end if;
  if m.frozen_from >= v_today then
    update mb_memberships set ends_on = ends_on - (frozen_until - frozen_from + 1), frozen_from = null, frozen_until = null, freeze_note = null where id = m.id;
  else
    update mb_memberships set ends_on = ends_on - (frozen_until - v_today + 1), frozen_until = v_today - 1 where id = m.id;
  end if;
  perform _mb_family_sync(m.id);
end $function$;
revoke all on function public.mb_unfreeze(uuid) from public, anon;
grant execute on function public.mb_unfreeze(uuid) to authenticated;

-- Dar de baja: no deja pasar ni reservar; lo ya emitido queda como deuda
create or replace function public.mb_cancel(p_membership uuid, p_reason text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; r record;
begin
  m := _mb_membership(p_membership, 'members.cancel');
  if m.status = 'cancelled' then raise exception 'MB_CANCELLED'; end if;
  -- Con el titular de un plan familiar se dan de baja sus beneficiarios
  update mb_memberships set status = 'cancelled', cancelled_at = now(), cancelled_by = auth.uid(),
         cancel_reason = nullif(left(trim(coalesce(p_reason, '')), 200), '')
   where (id = m.id or parent_id = m.id) and status = 'active';
  update mb_waitlist set status = 'left', updated_at = now()
   where membership_id in (select id from mb_memberships where id = m.id or parent_id = m.id) and status = 'waiting';
  for r in update mb_bookings set status = 'cancelled'
            where membership_id in (select id from mb_memberships where id = m.id or parent_id = m.id)
              and status = 'booked' and session_date >= branch_today(m.branch_id)
           returning group_id, session_date loop
    perform _mb_promote(r.group_id, r.session_date);
  end loop;
end $function$;
revoke all on function public.mb_cancel(uuid, text) from public, anon;
grant execute on function public.mb_cancel(uuid, text) to authenticated;

-- 9. Control de ingreso: una entrada por día; descuenta una sesión en los paquetes.
--    Solo pasa con la membresía vigente (no vencida, congelada, sin sesiones ni de baja) y sin cuotas impagas.
--    Devuelve null si puede pasar y, si no, el motivo.
create or replace function public._mb_entry_block(m public.mb_memberships)
 returns text
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select case when mb_state(m, branch_today(m.branch_id)) <> 'active' then _mb_state_error(mb_state(m, branch_today(m.branch_id)))
              when mb_debt(m.id) > 0.004 then 'MB_DEBT'
              -- La sucursal puede pedir el consentimiento firmado para entrar
              when coalesce((select s.consent_required from mb_settings s where s.branch_id = m.branch_id), false)
                   and not exists (select 1 from mb_consents k where k.customer_id = m.customer_id and k.company_id = m.company_id) then 'MB_CONSENT' end;
$function$;
revoke all on function public._mb_entry_block(public.mb_memberships) from public, anon, authenticated;

create or replace function public._mb_enter(p_id uuid)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; v_today date;
begin
  select * into m from mb_memberships where id = p_id for update;
  v_today := branch_today(m.branch_id);
  insert into mb_checkins (branch_id, membership_id, customer_id, checked_in_on) values (m.branch_id, m.id, m.customer_id, v_today);
  -- En el entrenamiento personal la sesión la descuenta el entrenador al registrarla, no la entrada
  if m.sessions_left is not null and not (select personal from mb_plans where id = m.plan_id) then
    update mb_memberships set sessions_left = sessions_left - 1 where id = m.id returning * into m;
  end if;
  return jsonb_build_object('name', (select name from customers where id = m.customer_id),
                            'plan', (select name from mb_plans where id = m.plan_id),
                            'ends_on', m.ends_on, 'sessions_left', m.sessions_left);
end $function$;
revoke all on function public._mb_enter(uuid) from public, anon, authenticated;

create or replace function public.mb_checkin(p_membership uuid)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; v_block text;
begin
  m := _mb_membership(p_membership, 'members.checkin');
  v_block := _mb_entry_block(m);
  if v_block is not null then raise exception '%', v_block; end if;
  if exists (select 1 from mb_checkins where membership_id = m.id and checked_in_on = branch_today(m.branch_id)) then raise exception 'MB_ALREADY_IN'; end if;
  return _mb_enter(m.id);
end $function$;
revoke all on function public.mb_checkin(uuid) from public, anon;
grant execute on function public.mb_checkin(uuid) to authenticated;

-- Pantalla de ingreso por cédula (permiso "Pantalla de ingreso por cédula"): el cliente escribe su número en el
-- equipo de la entrada. Pasa solo si está registrado y tiene un plan activo y pagado; si ya entró hoy, vuelve a pasar
-- sin descontar otra sesión. A quien no pasa no se le muestra ningún dato del cliente, solo el motivo.
create or replace function public.mb_kiosk(p_branch uuid, p_doc text)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_doc text := _mb_doc(p_doc); v_cust uuid; m mb_memberships%rowtype; v_block text; v_first text; r jsonb;
begin
  b := _mb_need(p_branch, 'members.kiosk');
  if v_doc is null or length(v_doc) not between 4 and 20 then return jsonb_build_object('ok', false, 'reason', 'MB_DOC'); end if;
  -- El código del carnet (lo lee el lector de QR o se escribe) o la cédula
  select customer_id into v_cust from mb_people where card_code = v_doc and company_id = b.company_id;
  if v_cust is null then
    select id into v_cust from customers where company_id = b.company_id and deleted_at is null and not is_walk_in and _mb_doc(tax_id) = v_doc
     order by created_at limit 1;
  end if;
  if v_cust is null then return jsonb_build_object('ok', false, 'reason', 'MB_KIOSK_UNKNOWN'); end if;
  -- La membresía de esta sucursal que deja pasar; si ninguna, la más reciente para decir el motivo
  select * into m from mb_memberships x where x.customer_id = v_cust and x.branch_id = b.id and _mb_entry_block(x) is null
   order by (select p.personal from mb_plans p where p.id = x.plan_id), x.ends_on desc limit 1 for update;
  if not found then
    select * into m from mb_memberships x where x.customer_id = v_cust and x.branch_id = b.id order by x.status = 'active' desc, x.ends_on desc limit 1;
    if not found then return jsonb_build_object('ok', false, 'reason', 'MB_KIOSK_NO_PLAN'); end if;
    v_block := _mb_entry_block(m);
    return jsonb_build_object('ok', false, 'reason', case when v_block in ('MB_CANCELLED', 'MB_NOT_STARTED') then 'MB_KIOSK_NO_PLAN' else v_block end);
  end if;
  v_first := split_part(trim((select name from customers where id = v_cust)), ' ', 1);
  if exists (select 1 from mb_checkins where membership_id = m.id and checked_in_on = branch_today(b.id)) then
    return jsonb_build_object('ok', true, 'again', true, 'first_name', v_first, 'plan', (select name from mb_plans where id = m.plan_id),
                              'ends_on', m.ends_on, 'sessions_left', m.sessions_left);
  end if;
  r := _mb_enter(m.id);
  return jsonb_build_object('ok', true, 'again', false, 'first_name', v_first, 'plan', r->>'plan', 'ends_on', r->'ends_on', 'sessions_left', r->'sessions_left');
end $function$;
revoke all on function public.mb_kiosk(uuid, text) from public, anon;
grant execute on function public.mb_kiosk(uuid, text) to authenticated;

-- 10. Reservar una clase abierta (gimnasio): el día que se dicta, sin pasar el cupo
create or replace function public.mb_book(p_group uuid, p_date date, p_membership uuid)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare g mb_groups%rowtype; m mb_memberships%rowtype; v_today date; v_state text; v_id uuid;
begin
  select * into g from mb_groups where id = p_group and deleted_at is null for update;
  if not found then raise exception 'MB_GROUP_NOT_FOUND'; end if;
  perform _mb_need(g.branch_id, 'members.book');
  if g.plan_id is not null then raise exception 'MB_GROUP_COURSE'; end if;
  v_today := branch_today(g.branch_id);
  if p_date is null or p_date < v_today or p_date > v_today + 30 or not _mb_group_meets(g, p_date) then raise exception 'MB_NO_CLASS'; end if;
  select * into m from mb_memberships where id = p_membership and branch_id = g.branch_id;
  if not found then raise exception 'MB_NOT_FOUND'; end if;
  v_state := mb_state(m, p_date);
  if v_state <> 'active' then raise exception '%', _mb_state_error(v_state); end if;
  if _mb_penalized(m.id, v_today) then raise exception 'MB_PENALTY'; end if;
  if exists (select 1 from mb_bookings where group_id = g.id and session_date = p_date and membership_id = m.id and status = 'booked') then
    raise exception 'MB_ALREADY_BOOKED';
  end if;
  if (select count(*) from mb_bookings where group_id = g.id and session_date = p_date and status = 'booked') >= g.capacity then raise exception 'MB_FULL'; end if;
  insert into mb_bookings (branch_id, group_id, session_date, membership_id) values (g.branch_id, g.id, p_date, m.id) returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.mb_book(uuid, date, uuid) from public, anon;
grant execute on function public.mb_book(uuid, date, uuid) to authenticated;

create or replace function public.mb_book_cancel(p_booking uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare k mb_bookings%rowtype; g mb_groups%rowtype; v_late boolean := false;
begin
  select * into k from mb_bookings where id = p_booking and status = 'booked' for update;
  if not found then raise exception 'MB_BOOKING_NOT_FOUND'; end if;
  perform _mb_need(k.branch_id, 'members.book');
  if k.session_date < branch_today(k.branch_id) then raise exception 'MB_NO_CLASS'; end if;
  select * into g from mb_groups where id = k.group_id;
  -- Cancelar después del plazo de la clase deja la penalidad (perdonarla es un permiso aparte)
  if g.cancel_hours is not null then
    v_late := now() > ((k.session_date + g.start_time) at time zone (select timezone from branches where id = k.branch_id))
                      - make_interval(hours => g.cancel_hours);
  end if;
  update mb_bookings set status = 'cancelled' where id = k.id;
  if v_late then perform _mb_penalize(g, k.membership_id, k.session_date, 'late_cancel'); end if;
  perform _mb_promote(k.group_id, k.session_date);
end $function$;
revoke all on function public.mb_book_cancel(uuid) from public, anon;
grant execute on function public.mb_book_cancel(uuid) to authenticated;

-- Lista de espera (permiso "Anotar en lista de espera"): solo con la clase llena; al liberarse un cupo entra el primero
create or replace function public.mb_waitlist_join(p_group uuid, p_date date, p_membership uuid)
 returns integer
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare g mb_groups%rowtype; m mb_memberships%rowtype; v_today date; v_state text;
begin
  select * into g from mb_groups where id = p_group and deleted_at is null for update;
  if not found then raise exception 'MB_GROUP_NOT_FOUND'; end if;
  perform _mb_need(g.branch_id, 'members.waitlist');
  if g.plan_id is not null then raise exception 'MB_GROUP_COURSE'; end if;
  v_today := branch_today(g.branch_id);
  if p_date is null or p_date < v_today or p_date > v_today + 30 or not _mb_group_meets(g, p_date) then raise exception 'MB_NO_CLASS'; end if;
  select * into m from mb_memberships where id = p_membership and branch_id = g.branch_id;
  if not found then raise exception 'MB_NOT_FOUND'; end if;
  v_state := mb_state(m, p_date);
  if v_state <> 'active' then raise exception '%', _mb_state_error(v_state); end if;
  if _mb_penalized(m.id, v_today) then raise exception 'MB_PENALTY'; end if;
  if exists (select 1 from mb_bookings where group_id = g.id and session_date = p_date and membership_id = m.id and status = 'booked') then
    raise exception 'MB_ALREADY_BOOKED';
  end if;
  if exists (select 1 from mb_waitlist where group_id = g.id and session_date = p_date and membership_id = m.id and status = 'waiting') then
    raise exception 'MB_ALREADY_WAITING';
  end if;
  if (select count(*) from mb_bookings where group_id = g.id and session_date = p_date and status = 'booked') < g.capacity then
    raise exception 'MB_NOT_FULL';
  end if;
  insert into mb_waitlist (branch_id, group_id, session_date, membership_id) values (g.branch_id, g.id, p_date, m.id);
  return (select count(*) from mb_waitlist where group_id = g.id and session_date = p_date and status = 'waiting');
end $function$;
revoke all on function public.mb_waitlist_join(uuid, date, uuid) from public, anon;
grant execute on function public.mb_waitlist_join(uuid, date, uuid) to authenticated;

create or replace function public.mb_waitlist_leave(p_entry uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare w mb_waitlist%rowtype;
begin
  select * into w from mb_waitlist where id = p_entry and status = 'waiting' for update;
  if not found then raise exception 'MB_WAITLIST_NOT_FOUND'; end if;
  perform _mb_need(w.branch_id, 'members.waitlist');
  update mb_waitlist set status = 'left', updated_at = now() where id = w.id;
end $function$;
revoke all on function public.mb_waitlist_leave(uuid) from public, anon;
grant execute on function public.mb_waitlist_leave(uuid) to authenticated;

-- 11. Lista de una clase: en un grupo de curso, sus inscritos; en una clase abierta, quienes reservaron ese día
create or replace function public.mb_roster(p_group uuid, p_date date)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare g mb_groups%rowtype;
begin
  select * into g from mb_groups where id = p_group and deleted_at is null;
  if not found then raise exception 'MB_GROUP_NOT_FOUND'; end if;
  perform _mb_branch(g.branch_id);
  if not _mb_see(g.branch_id) then raise exception 'PERM_DENIED'; end if;
  -- Al final, en una clase abierta, los que están en lista de espera por orden (waitlist_id; no toman asistencia)
  return coalesce((select jsonb_agg(jsonb_build_object(
           'membership_id', m.id, 'name', c.name, 'phone', c.phone, 'state', mb_state(m, p_date),
           'booking_id', k.id,
           'present', (select a.present from mb_attendance a where a.group_id = g.id and a.session_date = p_date and a.membership_id = m.id))
         order by c.name)
    from mb_memberships m join customers c on c.id = m.customer_id
    left join mb_bookings k on k.group_id = g.id and k.session_date = p_date and k.membership_id = m.id and k.status = 'booked'
   where (g.plan_id is not null and m.group_id = g.id and m.status = 'active' and m.starts_on <= p_date and m.ends_on >= p_date)
      or (g.plan_id is null and k.id is not null)), '[]'::jsonb)
      || coalesce((select jsonb_agg(jsonb_build_object('membership_id', m.id, 'name', c.name, 'phone', c.phone, 'state', mb_state(m, p_date),
                                     'waitlist_id', w.id, 'position', w.pos) order by w.pos)
                     from (select x.*, row_number() over (order by x.created_at) pos from mb_waitlist x
                            where x.group_id = g.id and x.session_date = p_date and x.status = 'waiting') w
                     join mb_memberships m on m.id = w.membership_id join customers c on c.id = m.customer_id), '[]'::jsonb);
end $function$;
revoke all on function public.mb_roster(uuid, date) from public, anon;
grant execute on function public.mb_roster(uuid, date) to authenticated;

-- Tomar asistencia de una clase (hoy o hasta 7 días atrás); el instructor o docente, solo en sus grupos.
-- p_marks: [{membership_id, present}]
create or replace function public.mb_attendance_save(p_group uuid, p_date date, p_marks jsonb)
 returns integer
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare g mb_groups%rowtype; v_today date; x jsonb; v_m uuid; n int := 0;
begin
  select * into g from mb_groups where id = p_group and deleted_at is null;
  if not found then raise exception 'MB_GROUP_NOT_FOUND'; end if;
  perform _mb_need(g.branch_id, 'members.attendance');
  if not _mb_own_group(g) then raise exception 'MB_GROUP_NOT_YOURS'; end if;
  v_today := branch_today(g.branch_id);
  if p_date is null or p_date > v_today or p_date < v_today - 7 or not _mb_group_meets(g, p_date) then raise exception 'MB_NO_CLASS'; end if;
  if jsonb_typeof(p_marks) <> 'array' then raise exception 'err.invalidData'; end if;
  for x in select * from jsonb_array_elements(p_marks) loop
    v_m := (x->>'membership_id')::uuid;
    if not exists (select 1 from mb_memberships m
                    where m.id = v_m and m.branch_id = g.branch_id
                      and ((g.plan_id is not null and m.group_id = g.id)
                        or (g.plan_id is null and exists (select 1 from mb_bookings k where k.group_id = g.id and k.session_date = p_date
                                                            and k.membership_id = m.id and k.status = 'booked')))) then
      raise exception 'MB_NOT_IN_CLASS';
    end if;
    insert into mb_attendance (branch_id, group_id, session_date, membership_id, present, created_by)
    values (g.branch_id, g.id, p_date, v_m, coalesce((x->>'present')::boolean, false), auth.uid())
    on conflict (group_id, session_date, membership_id) do update set present = excluded.present, created_by = auth.uid(), updated_at = now();
    -- Clase abierta con plazo: quien reservó y no vino queda con la penalidad; si se corrige a presente, se quita
    if g.plan_id is null and g.cancel_hours is not null then
      if coalesce((x->>'present')::boolean, false) then
        update mb_memberships set sessions_left = sessions_left + 1
         where id = v_m and exists (select 1 from mb_penalties p where p.membership_id = v_m and p.group_id = g.id and p.session_date = p_date
                                       and p.kind = 'no_show' and p.waived_at is null and p.session_taken);
        delete from mb_penalties where membership_id = v_m and group_id = g.id and session_date = p_date and kind = 'no_show' and waived_at is null;
      else
        perform _mb_penalize(g, v_m, p_date, 'no_show');
      end if;
    end if;
    n := n + 1;
  end loop;
  return n;
end $function$;
revoke all on function public.mb_attendance_save(uuid, date, jsonb) from public, anon;
grant execute on function public.mb_attendance_save(uuid, date, jsonb) to authenticated;

-- Perdonar una penalidad (permiso aparte): vuelve a poder reservar y, si se descontó, recupera la sesión
create or replace function public.mb_penalty_waive(p_penalty uuid, p_note text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare p mb_penalties%rowtype;
begin
  select * into p from mb_penalties where id = p_penalty and waived_at is null for update;
  if not found then raise exception 'MB_PENALTY_NOT_FOUND'; end if;
  perform _mb_need(p.branch_id, 'members.penalty_waive');
  update mb_penalties set waived_at = now(), waived_by = auth.uid(), waive_note = nullif(left(trim(coalesce(p_note, '')), 200), '') where id = p.id;
  if p.session_taken then update mb_memberships set sessions_left = sessions_left + 1 where id = p.membership_id; end if;
end $function$;
revoke all on function public.mb_penalty_waive(uuid, text) from public, anon;
grant execute on function public.mb_penalty_waive(uuid, text) to authenticated;

-- 12. Notas y certificado (academia): de un alumno inscrito en un grupo; el docente, solo en sus grupos
create or replace function public.mb_grade_save(p_membership uuid, p_label text, p_score numeric, p_max numeric)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; g mb_groups%rowtype; v_id uuid;
begin
  m := _mb_membership(p_membership, 'members.grades');
  select * into g from mb_groups where id = m.group_id;
  if not found then raise exception 'MB_NO_GROUP'; end if;
  if not _mb_own_group(g) then raise exception 'MB_GROUP_NOT_YOURS'; end if;
  if m.certificate_no is not null then raise exception 'MB_CERTIFIED'; end if;
  if coalesce(trim(p_label), '') = '' then raise exception 'MB_GRADE_LABEL'; end if;
  if p_max is null or p_max <= 0 or p_max > 1000 or p_score is null or p_score < 0 or p_score > p_max then raise exception 'MB_GRADE_SCORE'; end if;
  insert into mb_grades (branch_id, membership_id, label, score, max_score) values (m.branch_id, m.id, left(trim(p_label), 60), p_score, p_max)
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.mb_grade_save(uuid, text, numeric, numeric) from public, anon;
grant execute on function public.mb_grade_save(uuid, text, numeric, numeric) to authenticated;

create or replace function public.mb_grade_remove(p_grade uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_m uuid; m mb_memberships%rowtype; g mb_groups%rowtype;
begin
  select membership_id into v_m from mb_grades where id = p_grade;
  if v_m is null then raise exception 'MB_GRADE_NOT_FOUND'; end if;
  m := _mb_membership(v_m, 'members.grades');
  select * into g from mb_groups where id = m.group_id;
  if not _mb_own_group(g) then raise exception 'MB_GROUP_NOT_YOURS'; end if;
  if m.certificate_no is not null then raise exception 'MB_CERTIFIED'; end if;
  delete from mb_grades where id = p_grade;
end $function$;
revoke all on function public.mb_grade_remove(uuid) from public, anon;
grant execute on function public.mb_grade_remove(uuid) to authenticated;

-- Certificado de aprobación: número correlativo por empresa; con la nota final, al alumno de un grupo
create or replace function public.mb_certify(p_membership uuid, p_final numeric)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; v_no int;
begin
  m := _mb_membership(p_membership, 'members.certificate');
  if m.group_id is null then raise exception 'MB_NO_GROUP'; end if;
  if m.status <> 'active' then raise exception 'MB_CANCELLED'; end if;
  if m.certificate_no is not null then raise exception 'MB_CERTIFIED'; end if;
  if p_final is null or p_final < 0 or p_final > 1000 then raise exception 'MB_GRADE_SCORE'; end if;
  perform pg_advisory_xact_lock(hashtext('mb_cert:' || m.company_id::text));
  v_no := coalesce((select max(certificate_no) from mb_memberships where company_id = m.company_id), 0) + 1;
  update mb_memberships set certificate_no = v_no, final_score = round(p_final, 2), certified_at = now(), certified_by = auth.uid()
   where id = m.id;
  return mb_certificate(m.id);
end $function$;
revoke all on function public.mb_certify(uuid, numeric) from public, anon;
grant execute on function public.mb_certify(uuid, numeric) to authenticated;

-- Datos para imprimir el certificado
create or replace function public.mb_certificate(p_membership uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype;
begin
  select * into m from mb_memberships where id = p_membership;
  if not found or m.certificate_no is null then raise exception 'MB_NOT_CERTIFIED'; end if;
  if not _mb_see(m.branch_id) then raise exception 'PERM_DENIED'; end if;
  return jsonb_build_object(
    'certificate_no', m.certificate_no, 'final_score', m.final_score, 'certified_at', m.certified_at,
    'student', (select name from customers where id = m.customer_id),
    'course', (select name from mb_plans where id = m.plan_id),
    'group', (select name from mb_groups where id = m.group_id),
    'teacher', (select p.full_name from mb_groups g join profiles p on p.id = g.staff_id where g.id = m.group_id),
    'starts_on', m.starts_on, 'ends_on', m.ends_on,
    'company', (select legal_name from companies where id = m.company_id),
    'attendance', (select jsonb_build_object('present', count(*) filter (where present), 'total', count(*))
                     from mb_attendance where membership_id = m.id));
end $function$;
revoke all on function public.mb_certificate(uuid) from public, anon;
grant execute on function public.mb_certificate(uuid) to authenticated;

-- 12a. Consentimiento y ficha de salud. El texto lo pone la sucursal (permiso "Configurar el consentimiento") y decide si
--      sin consentimiento firmado no se entra. El cliente lo firma en el equipo de recepción (permiso "Registrar
--      consentimiento y ficha de salud"): su nombre, sus respuestas de salud y su firma dibujada, con la fecha.
create or replace function public.mb_settings_save(p_branch uuid, p_consent_text text, p_consent_required boolean)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_text text := nullif(trim(coalesce(p_consent_text, '')), '');
begin
  b := _mb_need(p_branch, 'members.consent_setup');
  if v_text is not null and length(v_text) > 6000 then raise exception 'MB_CONSENT_TEXT'; end if;
  if coalesce(p_consent_required, false) and v_text is null then raise exception 'MB_CONSENT_TEXT'; end if;
  insert into mb_settings (branch_id, consent_text, consent_required, updated_by, updated_at)
  values (b.id, v_text, coalesce(p_consent_required, false), auth.uid(), now())
  on conflict (branch_id) do update set consent_text = excluded.consent_text, consent_required = excluded.consent_required,
                                         updated_by = auth.uid(), updated_at = now();
end $function$;
revoke all on function public.mb_settings_save(uuid, text, boolean) from public, anon;
grant execute on function public.mb_settings_save(uuid, text, boolean) to authenticated;

-- p_health: {"q1": true|false, … "q7": …} del cuestionario de salud; p_signature: la firma como imagen PNG en base64
create or replace function public.mb_consent_sign(p_membership uuid, p_signer text, p_health jsonb, p_health_note text, p_signature text,
  p_birth date default null)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; b branches%rowtype; v_text text; v_signer text := nullif(trim(coalesce(p_signer, '')), ''); v_id uuid;
        v_health jsonb;
begin
  m := _mb_membership(p_membership, 'members.consent');
  select * into b from branches where id = m.branch_id;
  select consent_text into v_text from mb_settings where branch_id = m.branch_id;
  if v_text is null then raise exception 'MB_CONSENT_TEXT'; end if;
  if v_signer is null or length(v_signer) < 3 then raise exception 'MB_SIGNER'; end if;
  if p_signature is null or p_signature !~ '^data:image/png;base64,[A-Za-z0-9+/=]+$' or length(p_signature) not between 100 and 300000 then
    raise exception 'MB_SIGNATURE';
  end if;
  -- Solo las respuestas sí/no de las 7 preguntas
  select coalesce(jsonb_object_agg(k, coalesce((p_health->>k)::boolean, false)), '{}'::jsonb) into v_health
    from unnest(array['q1', 'q2', 'q3', 'q4', 'q5', 'q6', 'q7']) k;
  perform _mb_birth(b, m.customer_id, p_birth);
  insert into mb_consents (branch_id, customer_id, signer_name, consent_text, health, health_flag, health_note, signature)
  values (m.branch_id, m.customer_id, left(v_signer, 120), v_text, v_health,
          exists (select 1 from jsonb_each_text(v_health) e where e.value = 'true'),
          nullif(left(trim(coalesce(p_health_note, '')), 500), ''), p_signature)
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.mb_consent_sign(uuid, text, jsonb, text, text, date) from public, anon;
grant execute on function public.mb_consent_sign(uuid, text, jsonb, text, text, date) to authenticated;

-- El último consentimiento firmado, completo (para verlo o imprimirlo): solo con el permiso
create or replace function public.mb_consent_get(p_membership uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype;
begin
  select * into m from mb_memberships where id = p_membership;
  if not found then raise exception 'MB_NOT_FOUND'; end if;
  perform _mb_need(m.branch_id, 'members.consent');
  return (select jsonb_build_object('id', k.id, 'signer', k.signer_name, 'text', k.consent_text, 'health', k.health, 'health_flag', k.health_flag,
                                    'health_note', k.health_note, 'signature', k.signature, 'signed_at', k.signed_at,
                                    'customer', c.name, 'doc', c.tax_id, 'company', co.legal_name)
            from mb_consents k join customers c on c.id = k.customer_id join companies co on co.id = k.company_id
           where k.customer_id = m.customer_id and k.company_id = m.company_id order by k.signed_at desc limit 1);
end $function$;
revoke all on function public.mb_consent_get(uuid) from public, anon;
grant execute on function public.mb_consent_get(uuid) to authenticated;

-- Carnet (permiso "Imprimir carnet"): un código propio del cliente que la pantalla de ingreso acepta en lugar de la
-- cédula (lo lee el lector de QR). Volver a emitirlo anula el anterior (carnet perdido).
create or replace function public.mb_card_issue(p_membership uuid, p_new boolean)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; p mb_people%rowtype; v_code text;
begin
  m := _mb_membership(p_membership, 'members.card');
  select * into p from mb_people where customer_id = m.customer_id;
  v_code := p.card_code;
  if v_code is null or coalesce(p_new, false) then
    loop
      v_code := 'VX' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 10));
      exit when not exists (select 1 from mb_people where card_code = v_code);
    end loop;
    insert into mb_people (customer_id, branch_id, card_code, card_issued_at) values (m.customer_id, m.branch_id, v_code, now())
    on conflict (customer_id) do update set card_code = excluded.card_code, card_issued_at = now(), updated_at = now();
  end if;
  return (select jsonb_build_object('code', v_code, 'name', c.name, 'doc', c.tax_id, 'company', co.legal_name,
                                    'plan', (select name from mb_plans where id = m.plan_id), 'ends_on', m.ends_on)
            from customers c join companies co on co.id = c.company_id where c.id = m.customer_id);
end $function$;
revoke all on function public.mb_card_issue(uuid, boolean) from public, anon;
grant execute on function public.mb_card_issue(uuid, boolean) to authenticated;

-- 12b. Entrenamiento personal: el entrenador registra cada sesión que da (permiso "Registrar sesión de entrenamiento
--      personal"); descuenta una sesión del paquete y le deja la comisión del plan sobre el valor de la sesión.
--      El instructor registra solo las de sus clientes.
create or replace function public.mb_training_log(p_membership uuid, p_note text)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; pl mb_plans%rowtype; v_block text; v_unit numeric; v_comm numeric;
begin
  m := _mb_membership(p_membership, 'members.training');
  select * into pl from mb_plans where id = m.plan_id;
  if not pl.personal then raise exception 'MB_NOT_PERSONAL'; end if;
  if not _mb_own_client(m) then raise exception 'MB_NOT_YOUR_CLIENT'; end if;
  v_block := _mb_entry_block(m);
  if v_block is not null then raise exception '%', v_block; end if;
  v_unit := round(m.price / pl.sessions, 2);
  v_comm := round(v_unit * pl.commission_pct / 100, 2);
  insert into mb_training (branch_id, membership_id, trainer_id, session_on, unit_price, commission, note)
  values (m.branch_id, m.id, m.trainer_id, branch_today(m.branch_id), v_unit, v_comm, nullif(left(trim(coalesce(p_note, '')), 200), ''));
  update mb_memberships set sessions_left = sessions_left - 1 where id = m.id returning * into m;
  return jsonb_build_object('sessions_left', m.sessions_left, 'unit_price', v_unit, 'commission', v_comm);
end $function$;
revoke all on function public.mb_training_log(uuid, text) from public, anon;
grant execute on function public.mb_training_log(uuid, text) to authenticated;

-- Deshacer una sesión registrada por error (solo el mismo día): devuelve la sesión al paquete
create or replace function public.mb_training_undo(p_training uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare t mb_training%rowtype; m mb_memberships%rowtype;
begin
  select * into t from mb_training where id = p_training for update;
  if not found then raise exception 'MB_TRAINING_NOT_FOUND'; end if;
  m := _mb_membership(t.membership_id, 'members.training');
  if not _mb_own_client(m) then raise exception 'MB_NOT_YOUR_CLIENT'; end if;
  if t.session_on <> branch_today(t.branch_id) then raise exception 'MB_TRAINING_LOCKED'; end if;
  delete from mb_training where id = t.id;
  update mb_memberships set sessions_left = sessions_left + 1 where id = m.id;
end $function$;
revoke all on function public.mb_training_undo(uuid) from public, anon;
grant execute on function public.mb_training_undo(uuid) to authenticated;

-- Comisiones de entrenamiento personal en un rango (permiso "Ver comisiones"); el instructor ve solo las suyas
create or replace function public.mb_commissions(p_branch uuid, p_from date, p_to date)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_mine boolean;
begin
  b := _mb_need(p_branch, 'members.commissions');
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'Rango de fechas inválido'; end if;
  v_mine := _mb_staff_only(b.id);
  return jsonb_build_object(
    'trainers', coalesce((select jsonb_agg(jsonb_build_object('trainer_id', x.trainer_id, 'name', p.full_name, 'sessions', x.n,
                                     'value', x.v, 'commission', x.c) order by p.full_name)
                            from (select trainer_id, count(*) n, sum(unit_price) v, sum(commission) c from mb_training
                                   where branch_id = b.id and session_on between p_from and p_to and (not v_mine or trainer_id = auth.uid())
                                   group by trainer_id) x
                            join profiles p on p.id = x.trainer_id), '[]'::jsonb),
    'sessions', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'date', t.session_on, 'client', c.name, 'plan', pl.name,
                                     'trainer', p.full_name, 'value', t.unit_price, 'commission', t.commission)
                                   order by t.session_on desc, t.created_at desc)
                            from (select * from mb_training where branch_id = b.id and session_on between p_from and p_to
                                     and (not v_mine or trainer_id = auth.uid()) order by session_on desc, created_at desc limit 500) t
                            join mb_memberships m on m.id = t.membership_id join customers c on c.id = m.customer_id
                            join mb_plans pl on pl.id = m.plan_id join profiles p on p.id = t.trainer_id), '[]'::jsonb),
    -- Pago por clase dictada: cada clase con lista tomada, a su instructor
    'classes', coalesce((select jsonb_agg(jsonb_build_object('staff_id', x.staff_id, 'name', p.full_name, 'classes', x.n, 'pay', x.pay) order by p.full_name)
                           from (select g.staff_id, count(*) n, sum(g.pay_per_class) pay
                                   from (select distinct a.group_id, a.session_date from mb_attendance a
                                          where a.branch_id = b.id and a.session_date between p_from and p_to) h
                                   join mb_groups g on g.id = h.group_id
                                  where g.staff_id is not null and g.pay_per_class > 0 and (not v_mine or g.staff_id = auth.uid())
                                  group by g.staff_id) x
                           join profiles p on p.id = x.staff_id), '[]'::jsonb));
end $function$;
revoke all on function public.mb_commissions(uuid, date, date) from public, anon;
grant execute on function public.mb_commissions(uuid, date, date) to authenticated;

-- 12c. Avisos (permiso "Ver avisos"): a quién escribirle hoy, con su teléfono.
--      expiring: vence en p_expiring días o le quedan 2 sesiones o menos; expired: venció hace 30 días o menos y no
--      renovó; inactive: vigente y sin venir hace p_inactive días; booked: entró a una clase desde la lista de espera;
--      trial: terminó su prueba hace 14 días o menos y no compró. Quien ya fue contactado por ese motivo sale por 7 días.
create or replace function public.mb_alerts(p_branch uuid, p_expiring integer, p_inactive integer)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_today date; v_exp int := least(greatest(coalesce(p_expiring, 7), 1), 60);
        v_ina int := least(greatest(coalesce(p_inactive, 14), 3), 90);
begin
  b := _mb_need(p_branch, 'members.alerts');
  v_today := branch_today(b.id);
  return coalesce((select jsonb_agg(a order by a->>'sort', a->>'date', a->>'name') from (
    -- Por vencer
    select jsonb_build_object('kind', 'expiring', 'sort', '1', 'membership_id', m.id, 'name', c.name, 'phone', c.phone, 'plan', pl.name,
                              'date', m.ends_on, 'sessions_left', m.sessions_left) a
      from mb_memberships m join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
     where m.branch_id = b.id and m.parent_id is null and mb_state(m, v_today) = 'active' and not pl.trial
       and (m.ends_on <= v_today + v_exp or (m.sessions_left is not null and m.sessions_left <= 2))
       and (pl.periods is null or m.periods_issued >= pl.periods)
       and not exists (select 1 from mb_memberships x where x.customer_id = m.customer_id and x.branch_id = b.id and x.id <> m.id
                          and x.status = 'active' and x.plan_id = m.plan_id and x.ends_on > m.ends_on)
       and not exists (select 1 from mb_contacts k where k.membership_id = m.id and k.kind = 'expiring' and k.created_at > now() - interval '7 days')
    union all
    -- Vencidos que no renovaron
    select jsonb_build_object('kind', 'expired', 'sort', '2', 'membership_id', m.id, 'name', c.name, 'phone', c.phone, 'plan', pl.name,
                              'date', m.ends_on, 'sessions_left', m.sessions_left)
      from mb_memberships m join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
     where m.branch_id = b.id and m.parent_id is null and m.status = 'active' and not pl.trial and mb_state(m, v_today) in ('expired', 'no_sessions')
       and m.ends_on >= v_today - 30
       and not exists (select 1 from mb_memberships x where x.customer_id = m.customer_id and x.branch_id = b.id and x.id <> m.id
                          and mb_state(x, v_today) in ('active', 'frozen', 'pending'))
       and not exists (select 1 from mb_contacts k where k.membership_id = m.id and k.kind = 'expired' and k.created_at > now() - interval '7 days')
    union all
    -- Dejaron de venir (última entrada, asistencia o sesión de entrenamiento)
    select jsonb_build_object('kind', 'inactive', 'sort', '3', 'membership_id', s.id, 'name', s.name, 'phone', s.phone, 'plan', s.plan,
                              'date', s.last_visit, 'sessions_left', s.sessions_left)
      from (select m.id, c.name, c.phone, pl.name plan, m.sessions_left, m.starts_on,
                   greatest((select max(checked_in_on) from mb_checkins where membership_id = m.id),
                            (select max(session_date) from mb_attendance where membership_id = m.id and present),
                            (select max(session_on) from mb_training where membership_id = m.id)) last_visit
              from mb_memberships m join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
             where m.branch_id = b.id and mb_state(m, v_today) = 'active' and not pl.trial and m.starts_on <= v_today - v_ina
               and not exists (select 1 from mb_contacts k where k.membership_id = m.id and k.kind = 'inactive' and k.created_at > now() - interval '7 days')) s
     where s.last_visit is null or s.last_visit <= v_today - v_ina
    union all
    -- Entraron a la clase desde la lista de espera
    select jsonb_build_object('kind', 'booked', 'sort', '0', 'membership_id', m.id, 'name', c.name, 'phone', c.phone, 'plan', pl.name,
                              'date', w.session_date, 'group', g.name, 'start_time', to_char(g.start_time, 'HH24:MI'))
      from mb_waitlist w join mb_memberships m on m.id = w.membership_id join customers c on c.id = m.customer_id
      join mb_plans pl on pl.id = m.plan_id join mb_groups g on g.id = w.group_id
      join mb_bookings k on k.id = w.booking_id and k.status = 'booked'
     where w.branch_id = b.id and w.status = 'booked' and w.session_date >= v_today
       and not exists (select 1 from mb_contacts x where x.membership_id = m.id and x.kind = 'booked' and x.created_at >= w.updated_at)
    union all
    -- Pruebas que terminaron sin compra
    select jsonb_build_object('kind', 'trial', 'sort', '4', 'membership_id', m.id, 'name', c.name, 'phone', c.phone, 'plan', pl.name,
                              'date', m.ends_on)
      from mb_memberships m join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
     where m.branch_id = b.id and pl.trial and m.status = 'active'
       and (m.ends_on < v_today or m.sessions_left = 0) and m.ends_on >= v_today - 14
       and not exists (select 1 from mb_memberships x join mb_plans p2 on p2.id = x.plan_id
                        where x.customer_id = m.customer_id and x.company_id = m.company_id and not p2.trial)
       and not exists (select 1 from mb_contacts k where k.membership_id = m.id and k.kind = 'trial' and k.created_at > now() - interval '7 days')
    union all
    -- Cumpleaños de hoy (socios o alumnos vigentes)
    select jsonb_build_object('kind', 'birthday', 'sort', '5', 'membership_id', m.id, 'name', c.name, 'phone', c.phone, 'plan', pl.name,
                              'date', pe.birth_date)
      from mb_memberships m join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
      join mb_people pe on pe.customer_id = m.customer_id
     where m.branch_id = b.id and mb_state(m, v_today) in ('active', 'frozen')
       and to_char(pe.birth_date, 'MM-DD') = to_char(v_today, 'MM-DD')
       and not exists (select 1 from mb_contacts k where k.membership_id = m.id and k.kind = 'birthday' and k.created_at > now() - interval '7 days')
    union all
    -- Visitas cumplidas (10, 25, 50, 100, 200, 300, 500) en la última semana
    select jsonb_build_object('kind', 'milestone', 'sort', '6', 'membership_id', v.id, 'name', v.name, 'phone', v.phone, 'plan', v.plan,
                              'date', v.last_visit, 'visits', v.visits)
      from (select m.id, c.name, c.phone, pl.name plan, max(ci.checked_in_on) last_visit,
                   (select count(*) from mb_checkins x where x.customer_id = m.customer_id and x.company_id = m.company_id) visits
              from mb_memberships m join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
              join mb_checkins ci on ci.membership_id = m.id
             where m.branch_id = b.id and mb_state(m, v_today) = 'active'
             group by m.id, c.name, c.phone, pl.name, m.customer_id, m.company_id) v
     where v.visits in (10, 25, 50, 100, 200, 300, 500) and v.last_visit >= v_today - 6
       and not exists (select 1 from mb_contacts k where k.membership_id = v.id and k.kind = 'milestone' and k.created_at > now() - interval '7 days')
    union all
    -- Vienen menos: en los últimos 30 días, menos de la mitad de las visitas de los 30 anteriores (que fueron 4 o más)
    select jsonb_build_object('kind', 'dropping', 'sort', '3', 'membership_id', v.id, 'name', v.name, 'phone', v.phone, 'plan', v.plan,
                              'date', v.last_visit, 'visits', v.recent, 'before', v.before)
      from (select m.id, c.name, c.phone, pl.name plan,
                   (select max(checked_in_on) from mb_checkins where membership_id = m.id) last_visit,
                   (select count(*) from mb_checkins x where x.membership_id = m.id and x.checked_in_on > v_today - 30) recent,
                   (select count(*) from mb_checkins x where x.membership_id = m.id and x.checked_in_on between v_today - 59 and v_today - 30) before
              from mb_memberships m join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
             where m.branch_id = b.id and mb_state(m, v_today) = 'active' and not pl.trial
               and not exists (select 1 from mb_contacts k where k.membership_id = m.id and k.kind = 'dropping' and k.created_at > now() - interval '7 days')) v
     where v.before >= 4 and v.recent > 0 and v.recent * 2 < v.before
    limit 500) t), '[]'::jsonb);
end $function$;
revoke all on function public.mb_alerts(uuid, integer, integer) from public, anon;
grant execute on function public.mb_alerts(uuid, integer, integer) to authenticated;

-- Marcar un aviso como atendido (al escribirle por WhatsApp o al llamarlo)
create or replace function public.mb_alert_done(p_membership uuid, p_kind text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype;
begin
  select * into m from mb_memberships where id = p_membership;
  if not found then raise exception 'MB_NOT_FOUND'; end if;
  perform _mb_need(m.branch_id, 'members.alerts');
  if p_kind not in ('expiring', 'expired', 'inactive', 'booked', 'trial', 'birthday', 'milestone', 'dropping') then raise exception 'err.invalidData'; end if;
  insert into mb_contacts (branch_id, membership_id, kind) values (m.branch_id, m.id, p_kind);
end $function$;
revoke all on function public.mb_alert_done(uuid, text) from public, anon;
grant execute on function public.mb_alert_done(uuid, text) to authenticated;

-- 12d. Ficha de progreso (permiso "Cargar ficha de progreso"): una medición por día; solo la ve quien tiene el permiso
create or replace function public.mb_progress_save(p_membership uuid, p_weight numeric, p_body_fat numeric, p_muscle numeric,
  p_waist numeric, p_goal text, p_note text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; v_id uuid; v_goal text := nullif(left(trim(coalesce(p_goal, '')), 120), '');
        v_note text := nullif(left(trim(coalesce(p_note, '')), 300), '');
begin
  m := _mb_membership(p_membership, 'members.progress');
  if (p_weight is not null and (p_weight < 1 or p_weight > 500)) or (p_body_fat is not null and (p_body_fat < 1 or p_body_fat > 80))
     or (p_muscle is not null and (p_muscle < 1 or p_muscle > 300)) or (p_waist is not null and (p_waist < 20 or p_waist > 300)) then
    raise exception 'MB_PROGRESS_VALUE';
  end if;
  if coalesce(p_weight, p_body_fat, p_muscle, p_waist) is null and v_goal is null and v_note is null then raise exception 'MB_PROGRESS_EMPTY'; end if;
  insert into mb_progress (branch_id, customer_id, measured_on, weight_kg, body_fat_pct, muscle_kg, waist_cm, goal, note)
  values (m.branch_id, m.customer_id, branch_today(m.branch_id), round(p_weight, 1), round(p_body_fat, 1), round(p_muscle, 1), round(p_waist, 1), v_goal, v_note)
  on conflict (customer_id, branch_id, measured_on) do update
     set weight_kg = excluded.weight_kg, body_fat_pct = excluded.body_fat_pct, muscle_kg = excluded.muscle_kg, waist_cm = excluded.waist_cm,
         goal = excluded.goal, note = excluded.note, created_by = auth.uid(), updated_at = now()
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.mb_progress_save(uuid, numeric, numeric, numeric, numeric, text, text) from public, anon;
grant execute on function public.mb_progress_save(uuid, numeric, numeric, numeric, numeric, text, text) to authenticated;

create or replace function public.mb_progress_remove(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare p mb_progress%rowtype;
begin
  select * into p from mb_progress where id = p_id for update;
  if not found then raise exception 'MB_PROGRESS_NOT_FOUND'; end if;
  perform _mb_need(p.branch_id, 'members.progress');
  delete from mb_progress where id = p.id;
end $function$;
revoke all on function public.mb_progress_remove(uuid) from public, anon;
grant execute on function public.mb_progress_remove(uuid) to authenticated;

-- 13. Lecturas para la pantalla
create or replace function public.mb_branches()
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'company', c.legal_name, 'today', branch_today(b.id),
                                               'currency', c.base_currency,
                                               'kind', case when 'education' = any(c.business_categories) and not ('gym' = any(c.business_categories)) then 'education' else 'gym' end,
                                               'me', auth.uid(),
                                               'staff_only', _mb_staff_only(b.id),
                                               'perms', _mb_perms(b.id)) order by c.legal_name, b.code), '[]'::jsonb)
    from branches b join companies c on c.id = b.company_id
   where b.deleted_at is null and b.is_active and c.deleted_at is null
     and 'membership' = any(company_modules(b.company_id))
     and _mb_see(b.id);
$function$;
revoke all on function public.mb_branches() from public, anon;
grant execute on function public.mb_branches() to authenticated;

create or replace function public.mb_setup(p_branch uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_today date;
begin
  b := _mb_branch(p_branch);
  if not _mb_see(b.id) then raise exception 'PERM_DENIED'; end if;
  v_today := branch_today(b.id);
  return jsonb_build_object(
    'plans', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'kind', p.kind, 'period_days', p.period_days,
                                  'sessions', p.sessions, 'price', p.price, 'enrollment_fee', p.enrollment_fee, 'periods', p.periods,
                                  'requires_group', p.requires_group, 'trial', p.trial, 'personal', p.personal, 'commission_pct', p.commission_pct,
                                  'seats', p.seats,
                                  'active', (select count(*) from mb_memberships m where m.plan_id = p.id and m.status = 'active' and m.ends_on >= v_today))
                                order by p.name)
                         from mb_plans p where p.branch_id = b.id and p.deleted_at is null), '[]'::jsonb),
    'groups', coalesce((select jsonb_agg(jsonb_build_object('id', g.id, 'name', g.name, 'plan_id', g.plan_id, 'staff_id', g.staff_id,
                                  'staff', (select full_name from profiles where id = g.staff_id), 'capacity', g.capacity,
                                  'weekdays', g.weekdays, 'start_time', to_char(g.start_time, 'HH24:MI'), 'end_time', to_char(g.end_time, 'HH24:MI'),
                                  'starts_on', g.starts_on, 'ends_on', g.ends_on,
                                  'cancel_hours', g.cancel_hours, 'penalty_days', g.penalty_days, 'pay_per_class', g.pay_per_class,
                                  'enrolled', case when g.plan_id is not null then _mb_group_enrolled(g.id, v_today) end)
                                order by g.start_time, g.name)
                          from mb_groups g where g.branch_id = b.id and g.deleted_at is null), '[]'::jsonb),
    'staff', coalesce((select jsonb_agg(distinct jsonb_build_object('id', p.id, 'name', p.full_name, 'role', m.role))
                         from memberships m join profiles p on p.id = m.user_id
                        where m.org_id = b.org_id and m.is_active and m.deleted_at is null and (m.branch_id = b.id or m.branch_id is null)
                          and m.role::text in ('instructor', 'teacher', 'supervisor', 'manager', 'owner')), '[]'::jsonb),
    'agreements', coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'name', a.name, 'discount_pct', a.discount_pct) order by a.name)
                              from mb_agreements a where a.branch_id = b.id and a.deleted_at is null), '[]'::jsonb),
    'settings', (select jsonb_build_object('consent_text', s.consent_text, 'consent_required', s.consent_required) from mb_settings s where s.branch_id = b.id),
    'perms', _mb_perms(b.id));
end $function$;
revoke all on function public.mb_setup(uuid) from public, anon;
grant execute on function public.mb_setup(uuid) to authenticated;

-- Socios o alumnos: búsqueda por nombre o teléfono y filtro por estado (los vigentes primero)
create or replace function public.mb_members(p_branch uuid, p_q text, p_state text)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_today date; v_q text := nullif(trim(coalesce(p_q, '')), '');
begin
  b := _mb_branch(p_branch);
  if not _mb_see(b.id) then raise exception 'PERM_DENIED'; end if;
  v_today := branch_today(b.id);
  return coalesce((select jsonb_agg(x order by x->>'sort', x->>'name') from (
    select jsonb_build_object('id', m.id, 'name', c.name, 'phone', c.phone, 'doc', c.tax_id, 'plan', pl.name, 'plan_kind', pl.kind,
             'personal', pl.personal, 'trial', pl.trial, 'trainer', (select full_name from profiles where id = m.trainer_id),
             'titular', (select cc.name from mb_memberships t join customers cc on cc.id = t.customer_id where t.id = m.parent_id),
             'group', (select name from mb_groups where id = m.group_id), 'state', mb_state(m, v_today),
             'starts_on', m.starts_on, 'ends_on', m.ends_on, 'sessions_left', m.sessions_left, 'debt', mb_debt(m.id),
             'sort', case mb_state(m, v_today) when 'active' then '1' when 'frozen' then '2' when 'pending' then '3' else '9' end) x
      from mb_memberships m join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
     where m.branch_id = b.id
       and (v_q is null or c.name ilike '%' || v_q || '%' or c.phone ilike '%' || v_q || '%' or _mb_doc(c.tax_id) = _mb_doc(v_q))
       and (p_state is null or p_state = '' or mb_state(m, v_today) = p_state
            or (p_state = 'debt' and mb_debt(m.id) > 0.004))
       and (m.status = 'active' or m.cancelled_at > now() - interval '90 days' or v_q is not null)
     limit 300) s), '[]'::jsonb);
end $function$;
revoke all on function public.mb_members(uuid, text, text) from public, anon;
grant execute on function public.mb_members(uuid, text, text) to authenticated;

create or replace function public.mb_member_detail(p_membership uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare m mb_memberships%rowtype; v_today date;
begin
  select * into m from mb_memberships where id = p_membership;
  if not found then raise exception 'MB_NOT_FOUND'; end if;
  perform _mb_branch(m.branch_id);
  if not _mb_see(m.branch_id) then raise exception 'PERM_DENIED'; end if;
  v_today := branch_today(m.branch_id);
  return jsonb_build_object(
    'membership', to_jsonb(m) - 'org_id' - 'company_id',
    'state', mb_state(m, v_today),
    'debt', mb_debt(m.id),
    'customer', (select jsonb_build_object('id', c.id, 'name', c.name, 'phone', c.phone, 'doc', c.tax_id) from customers c where c.id = m.customer_id),
    'plan', (select jsonb_build_object('id', p.id, 'name', p.name, 'kind', p.kind, 'period_days', p.period_days, 'sessions', p.sessions,
                                       'periods', p.periods, 'price', p.price, 'trial', p.trial, 'personal', p.personal)
               from mb_plans p where p.id = m.plan_id),
    'trainer', (select jsonb_build_object('id', pr.id, 'name', pr.full_name, 'mine', _mb_own_client(m)) from profiles pr where pr.id = m.trainer_id),
    'seats', (select seats from mb_plans where id = m.plan_id),
    -- Plan familiar: el titular (si es beneficiario) y los beneficiarios (si es titular)
    'titular', (select jsonb_build_object('id', t.id, 'name', cc.name) from mb_memberships t join customers cc on cc.id = t.customer_id where t.id = m.parent_id),
    'family', coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'name', cc.name, 'doc', cc.tax_id) order by cc.name)
                          from mb_memberships f join customers cc on cc.id = f.customer_id where f.parent_id = m.id and f.status = 'active'), '[]'::jsonb),
    'agreement', (select jsonb_build_object('name', a.name, 'discount_pct', a.discount_pct) from mb_agreements a where a.id = m.agreement_id),
    'penalties', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'kind', p.kind, 'date', p.session_date, 'group', g.name,
                                     'block_until', p.block_until, 'session_taken', p.session_taken, 'waived', p.waived_at is not null,
                                     'active', p.waived_at is null and p.block_until >= v_today)
                                   order by p.session_date desc)
                            from mb_penalties p join mb_groups g on g.id = p.group_id
                           where p.membership_id = m.id and p.session_date >= v_today - 90), '[]'::jsonb),
    -- Del consentimiento todos ven si está firmado; las respuestas de salud, solo quien tiene el permiso
    'consent', (select jsonb_build_object('signed_at', k.signed_at, 'signer', k.signer_name,
                                          'health_flag', case when has_perm('members.consent', m.branch_id) then k.health_flag end)
                  from mb_consents k where k.customer_id = m.customer_id and k.company_id = m.company_id order by k.signed_at desc limit 1),
    'consent_required', coalesce((select consent_required from mb_settings where branch_id = m.branch_id), false),
    'birth_date', (select birth_date from mb_people where customer_id = m.customer_id),
    'card', case when has_perm('members.card', m.branch_id) then (select card_code from mb_people where customer_id = m.customer_id) end,
    'plan_changes', coalesce((select jsonb_agg(jsonb_build_object('at', pc.created_at, 'from', p1.name, 'to', p2.name, 'charge', pc.charge - pc.credit,
                                       'days_added', pc.days_added) order by pc.created_at desc)
                                from mb_plan_changes pc join mb_plans p1 on p1.id = pc.from_plan join mb_plans p2 on p2.id = pc.to_plan
                               where pc.membership_id = m.id), '[]'::jsonb),
    'training', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'date', t.session_on, 'trainer', pr.full_name, 'note', t.note,
                                     'today', t.session_on = v_today) order by t.session_on desc, t.created_at desc)
                            from (select * from mb_training where membership_id = m.id order by session_on desc, created_at desc limit 30) t
                            join profiles pr on pr.id = t.trainer_id), '[]'::jsonb),
    'waitlist', coalesce((select jsonb_agg(jsonb_build_object('id', w.id, 'date', w.session_date, 'group', g.name, 'start_time', to_char(g.start_time, 'HH24:MI'),
                                     'position', (select count(*) from mb_waitlist x where x.group_id = w.group_id and x.session_date = w.session_date
                                                     and x.status = 'waiting' and x.created_at <= w.created_at))
                                   order by w.session_date, g.start_time)
                            from mb_waitlist w join mb_groups g on g.id = w.group_id
                           where w.membership_id = m.id and w.status = 'waiting' and w.session_date >= v_today), '[]'::jsonb),
    -- La ficha de progreso es del cliente (en todas sus membresías de la empresa) y solo la ve quien tiene el permiso
    'progress', case when has_perm('members.progress', m.branch_id) then
                  coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'date', p.measured_on, 'weight_kg', p.weight_kg, 'body_fat_pct', p.body_fat_pct,
                                    'muscle_kg', p.muscle_kg, 'waist_cm', p.waist_cm, 'goal', p.goal, 'note', p.note) order by p.measured_on desc)
                              from (select * from mb_progress where customer_id = m.customer_id and company_id = m.company_id
                                     order by measured_on desc limit 50) p), '[]'::jsonb) end,
    'group', (select jsonb_build_object('id', g.id, 'name', g.name, 'staff', (select full_name from profiles where id = g.staff_id),
                                        'mine', _mb_own_group(g)) from mb_groups g where g.id = m.group_id),
    'dues', coalesce((select jsonb_agg(jsonb_build_object('id', d.id, 'number', d.number, 'period_from', d.period_from, 'period_to', d.period_to,
                                 'total', o.total_amount, 'balance', _mb_due_balance(o.id), 'status', o.status, 'receipt_no', o.receipt_no,
                                 'order_id', o.id) order by d.number desc)
                        from mb_dues d join orders o on o.id = d.order_id where d.membership_id = m.id), '[]'::jsonb),
    'checkins', coalesce((select jsonb_agg(ci.checked_in_on order by ci.checked_in_on desc)
                            from (select checked_in_on from mb_checkins where membership_id = m.id order by checked_in_on desc limit 30) ci), '[]'::jsonb),
    'bookings', coalesce((select jsonb_agg(jsonb_build_object('id', k.id, 'date', k.session_date, 'group', g.name,
                                     'start_time', to_char(g.start_time, 'HH24:MI')) order by k.session_date, g.start_time)
                            from mb_bookings k join mb_groups g on g.id = k.group_id
                           where k.membership_id = m.id and k.status = 'booked' and k.session_date >= v_today), '[]'::jsonb),
    'grades', coalesce((select jsonb_agg(jsonb_build_object('id', gr.id, 'label', gr.label, 'score', gr.score, 'max_score', gr.max_score,
                                   'at', gr.created_at) order by gr.created_at)
                          from mb_grades gr where gr.membership_id = m.id), '[]'::jsonb),
    'attendance', (select jsonb_build_object('present', count(*) filter (where present), 'total', count(*)) from mb_attendance where membership_id = m.id),
    'perms', _mb_perms(m.branch_id));
end $function$;
revoke all on function public.mb_member_detail(uuid) from public, anon;
grant execute on function public.mb_member_detail(uuid) to authenticated;

-- Horario: las clases de cada día del rango con sus reservas o inscritos (el instructor o docente ve solo las suyas)
create or replace function public.mb_schedule(p_branch uuid, p_from date, p_days integer)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_days int;
begin
  b := _mb_branch(p_branch);
  if not _mb_see(b.id) then raise exception 'PERM_DENIED'; end if;
  v_days := least(greatest(coalesce(p_days, 7), 1), 31);
  return coalesce((select jsonb_agg(jsonb_build_object(
           'date', d::date, 'group_id', g.id, 'name', g.name, 'course', g.plan_id is not null,
           'start_time', to_char(g.start_time, 'HH24:MI'), 'end_time', to_char(g.end_time, 'HH24:MI'),
           'staff', (select full_name from profiles where id = g.staff_id), 'capacity', g.capacity,
           'taken', case when g.plan_id is not null then _mb_group_enrolled(g.id, d::date)
                         else (select count(*) from mb_bookings k where k.group_id = g.id and k.session_date = d::date and k.status = 'booked') end,
           'waiting', case when g.plan_id is null then (select count(*) from mb_waitlist w where w.group_id = g.id and w.session_date = d::date and w.status = 'waiting') end,
           'marked', exists (select 1 from mb_attendance a where a.group_id = g.id and a.session_date = d::date),
           'mine', g.staff_id = auth.uid())
         order by d, g.start_time, g.name)
    from generate_series(p_from, p_from + v_days - 1, interval '1 day') d
    join mb_groups g on g.branch_id = b.id and g.deleted_at is null and _mb_group_meets(g, d::date)
   where _mb_own_group(g)), '[]'::jsonb);
end $function$;
revoke all on function public.mb_schedule(uuid, date, integer) from public, anon;
grant execute on function public.mb_schedule(uuid, date, integer) to authenticated;

-- Quienes deben: cuotas ya empezadas con saldo
create or replace function public.mb_debtors(p_branch uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_today date;
begin
  b := _mb_branch(p_branch);
  if not (has_perm('members.dues', b.id) or has_perm('members.reports', b.id) or has_perm('members.renew', b.id)) then raise exception 'PERM_DENIED'; end if;
  v_today := branch_today(b.id);
  return coalesce((select jsonb_agg(jsonb_build_object('membership_id', m.id, 'name', c.name, 'phone', c.phone, 'plan', pl.name,
                                   'number', d.number, 'period_from', d.period_from, 'balance', _mb_due_balance(d.order_id),
                                   'days', v_today - d.period_from) order by d.period_from, c.name)
    from mb_dues d join mb_memberships m on m.id = d.membership_id join customers c on c.id = m.customer_id join mb_plans pl on pl.id = m.plan_id
   where d.branch_id = b.id and d.period_from <= v_today and _mb_due_balance(d.order_id) > 0.004), '[]'::jsonb);
end $function$;
revoke all on function public.mb_debtors(uuid) from public, anon;
grant execute on function public.mb_debtors(uuid) to authenticated;

-- 14. Informe: activos, congelados, vencidos, bajas, altas, ingresos, asistencia y deuda
create or replace function public.mb_report(p_branch uuid, p_from date, p_to date)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_today date;
begin
  b := _mb_need(p_branch, 'members.reports');
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'Rango de fechas inválido'; end if;
  v_today := branch_today(b.id);
  return jsonb_build_object(
    'active', (select count(*) from mb_memberships m where m.branch_id = b.id and mb_state(m, v_today) = 'active'),
    'frozen', (select count(*) from mb_memberships m where m.branch_id = b.id and mb_state(m, v_today) = 'frozen'),
    'expired', (select count(*) from mb_memberships m where m.branch_id = b.id and mb_state(m, v_today) in ('expired', 'no_sessions')
                  and m.ends_on >= v_today - 60),
    'new', (select count(*) from mb_memberships m where m.branch_id = b.id and m.created_at::date between p_from and p_to),
    'cancelled', (select count(*) from mb_memberships m where m.branch_id = b.id and m.status = 'cancelled' and m.cancelled_at::date between p_from and p_to),
    'renewed', (select count(*) from mb_dues d where d.branch_id = b.id and d.number > 1 and d.created_at::date between p_from and p_to
                  and not exists (select 1 from mb_plan_changes c where c.order_id = d.order_id)),
    'checkins', (select count(*) from mb_checkins ci where ci.branch_id = b.id and ci.checked_in_on between p_from and p_to),
    'attendance', (select jsonb_build_object('present', count(*) filter (where present), 'total', count(*))
                     from mb_attendance a where a.branch_id = b.id and a.session_date between p_from and p_to),
    'billed', (select coalesce(sum(o.total_amount), 0) from mb_dues d join orders o on o.id = d.order_id
                where d.branch_id = b.id and o.status = 'confirmed' and d.created_at::date between p_from and p_to),
    'debt', (select coalesce(sum(_mb_due_balance(d.order_id)), 0) from mb_dues d where d.branch_id = b.id and d.period_from <= v_today),
    'debtors', (select count(distinct d.membership_id) from mb_dues d where d.branch_id = b.id and d.period_from <= v_today and _mb_due_balance(d.order_id) > 0.004),
    -- Pruebas dadas en el rango y cuántas terminaron en una compra
    'trials', (select count(*) from mb_memberships m join mb_plans pl on pl.id = m.plan_id
                where m.branch_id = b.id and pl.trial and m.created_at::date between p_from and p_to),
    'trials_converted', (select count(*) from mb_memberships m join mb_plans pl on pl.id = m.plan_id
                          where m.branch_id = b.id and pl.trial and m.created_at::date between p_from and p_to
                            and exists (select 1 from mb_memberships x join mb_plans p2 on p2.id = x.plan_id
                                         where x.customer_id = m.customer_id and x.company_id = m.company_id and not p2.trial and x.created_at >= m.created_at)),
    'training', (select count(*) from mb_training t where t.branch_id = b.id and t.session_on between p_from and p_to),
    -- Bajas: de los vigentes al empezar el rango, cuántos se dieron de baja o vencieron sin renovar al terminarlo
    'churn', (select jsonb_build_object('base', count(*),
                       'lost', count(*) filter (where m.status = 'cancelled' and m.cancelled_at::date <= p_to
                                                   or (m.status = 'active' and m.ends_on < least(p_to, v_today)
                                                       and not exists (select 1 from mb_memberships x where x.customer_id = m.customer_id
                                                                          and x.branch_id = b.id and x.id <> m.id and x.created_at::date <= p_to
                                                                          and x.ends_on >= least(p_to, v_today)))))
                from mb_memberships m join mb_plans pl on pl.id = m.plan_id
               where m.branch_id = b.id and m.parent_id is null and not pl.trial
                 and m.starts_on <= p_from and m.ends_on >= p_from and (m.status = 'active' or m.cancelled_at::date >= p_from)),
    -- Permanencia: días promedio desde la primera membresía de cada cliente vigente
    'tenure_days', (select coalesce(round(avg(v_today - f.first_day)), 0)
                      from (select m.customer_id, min(m.starts_on) first_day from mb_memberships m
                             where m.branch_id = b.id and m.customer_id in (select x.customer_id from mb_memberships x
                                                                            where x.branch_id = b.id and mb_state(x, v_today) = 'active')
                             group by m.customer_id) f),
    'family', (select count(*) from mb_memberships m where m.branch_id = b.id and m.parent_id is not null and mb_state(m, v_today) = 'active'),
    'agreements', coalesce((select jsonb_agg(jsonb_build_object('name', a.name,
                                     'active', (select count(*) from mb_memberships m where m.agreement_id = a.id and mb_state(m, v_today) = 'active'))
                                   order by a.name)
                              from mb_agreements a where a.branch_id = b.id and a.deleted_at is null), '[]'::jsonb),
    'penalties', (select count(*) from mb_penalties p where p.branch_id = b.id and p.session_date between p_from and p_to and p.waived_at is null),
    'waitlisted', (select count(*) from mb_waitlist w where w.branch_id = b.id and w.session_date between p_from and p_to),
    'waitlist_booked', (select count(*) from mb_waitlist w where w.branch_id = b.id and w.status = 'booked' and w.session_date between p_from and p_to),
    'plans', coalesce((select jsonb_agg(jsonb_build_object('name', pl.name,
                                  'active', (select count(*) from mb_memberships m where m.plan_id = pl.id and mb_state(m, v_today) = 'active')) order by pl.name)
                         from mb_plans pl where pl.branch_id = b.id and pl.deleted_at is null), '[]'::jsonb),
    'groups', coalesce((select jsonb_agg(jsonb_build_object('name', g.name, 'capacity', g.capacity,
                                  'present', (select count(*) filter (where present) from mb_attendance a where a.group_id = g.id and a.session_date between p_from and p_to),
                                  'total', (select count(*) from mb_attendance a where a.group_id = g.id and a.session_date between p_from and p_to)) order by g.name)
                          from mb_groups g where g.branch_id = b.id and g.deleted_at is null), '[]'::jsonb));
end $function$;
revoke all on function public.mb_report(uuid, date, date) from public, anon;
grant execute on function public.mb_report(uuid, date, date) to authenticated;
