
-- 10. Avisos con WhatsApp: citas de mañana, quienes no vinieron, controles que ya tocan, pacientes que dejaron de venir y lista de espera
create or replace function public.cl_alerts(p_branch uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_today date; v_tz text; v_all boolean; c cl_settings%rowtype; v_wait boolean;
begin
  b := _cl_need(p_branch, 'clinic.alerts');
  v_today := branch_today(b.id); v_tz := _cl_tz(b.id); v_all := _cl_all(b.id); c := _cl_cfg(b.id);
  v_wait := has_perm('clinic.waitlist', b.id);
  return coalesce((select jsonb_agg(x order by x->>'sort', x->>'date', x->>'name') from (
    -- Citas de mañana para confirmar
    select jsonb_build_object('kind', 'tomorrow', 'sort', '1', 'customer_id', a.customer_id, 'appointment_id', a.id, 'name', cu.name, 'phone', cu.phone,
             'date', (a.starts_at at time zone v_tz)::date, 'time', to_char(a.starts_at at time zone v_tz, 'HH24:MI'),
             'detail', (select name from products where id = a.product_id), 'staff', (select full_name from profiles where id = a.staff_id)) x
      from cl_appointments a join customers cu on cu.id = a.customer_id
     where a.branch_id = b.id and a.status = 'booked' and (a.starts_at at time zone v_tz)::date = v_today + 1
       and (v_all or a.staff_id = auth.uid())
       and not exists (select 1 from cl_contacts k where k.appointment_id = a.id and k.kind = 'tomorrow')
    union all
    -- No vinieron (y no volvieron a agendar)
    select jsonb_build_object('kind', 'no_show', 'sort', '2', 'customer_id', a.customer_id, 'appointment_id', a.id, 'name', cu.name, 'phone', cu.phone,
             'date', (a.starts_at at time zone v_tz)::date, 'time', to_char(a.starts_at at time zone v_tz, 'HH24:MI'),
             'detail', (select name from products where id = a.product_id), 'staff', (select full_name from profiles where id = a.staff_id))
      from cl_appointments a join customers cu on cu.id = a.customer_id
     where a.branch_id = b.id and a.status = 'no_show' and (a.starts_at at time zone v_tz)::date >= v_today - 14
       and (v_all or a.staff_id = auth.uid())
       and not exists (select 1 from cl_appointments f where f.customer_id = a.customer_id and f.status = 'booked' and f.starts_at > now())
       and not exists (select 1 from cl_contacts k where k.appointment_id = a.id and k.kind = 'no_show')
    union all
    -- Control que ya toca según el servicio que se hizo
    select jsonb_build_object('kind', 'followup', 'sort', '3', 'customer_id', r.customer_id, 'name', cu.name, 'phone', cu.phone,
             'date', r.last_day, 'detail', r.service, 'staff', (select full_name from profiles where id = r.staff_id))
      from (select distinct on (a.customer_id) a.customer_id, (a.starts_at at time zone v_tz)::date last_day, p.name service, s.followup_days, a.staff_id
              from cl_appointments a join cl_services s on s.product_id = a.product_id join products p on p.id = a.product_id
             where a.branch_id = b.id and a.status = 'done' and s.followup_days is not null
             order by a.customer_id, a.starts_at desc) r
      join customers cu on cu.id = r.customer_id
     where r.last_day + r.followup_days <= v_today and r.last_day + r.followup_days > v_today - 60
       and (v_all or r.staff_id = auth.uid())
       and not exists (select 1 from cl_appointments f where f.customer_id = r.customer_id and f.status in ('booked', 'arrived') and f.starts_at > now() - interval '12 hours')
       and not exists (select 1 from cl_appointments f where f.customer_id = r.customer_id and f.status = 'done' and (f.starts_at at time zone v_tz)::date > r.last_day)
       and not exists (select 1 from cl_contacts k where k.customer_id = r.customer_id and k.kind = 'followup' and k.created_at > now() - interval '14 days')
    union all
    -- Pacientes que dejaron de venir
    select jsonb_build_object('kind', 'inactive', 'sort', '4', 'customer_id', v.customer_id, 'name', cu.name, 'phone', cu.phone, 'date', v.last_day)
      from (select a.customer_id, max((a.starts_at at time zone v_tz)::date) last_day,
                   (array_agg(a.staff_id order by a.starts_at desc))[1] staff_id
              from cl_appointments a where a.branch_id = b.id and a.status = 'done' group by a.customer_id) v
      join customers cu on cu.id = v.customer_id
     where v.last_day <= v_today - c.inactive_days and v.last_day > v_today - 730
       and (v_all or v.staff_id = auth.uid())
       and not exists (select 1 from cl_appointments f where f.customer_id = v.customer_id and f.status in ('booked', 'arrived') and f.starts_at > now() - interval '12 hours')
       and not exists (select 1 from cl_contacts k where k.customer_id = v.customer_id and k.kind in ('inactive', 'followup') and k.created_at > now() - interval '30 days')
    union all
    -- Lista de espera: se liberó un horario que le sirve
    select jsonb_build_object('kind', 'waitlist', 'sort', '0', 'customer_id', w.customer_id, 'waitlist_id', w.id, 'name', cu.name, 'phone', cu.phone,
             'date', w.wanted_on, 'time', to_char(w.from_time, 'HH24:MI') || '–' || to_char(w.to_time, 'HH24:MI'),
             'detail', (select name from products where id = w.product_id))
      from cl_waitlist w join customers cu on cu.id = w.customer_id
     where v_wait and w.branch_id = b.id and w.status = 'waiting' and w.wanted_on >= v_today
       and (v_all or w.staff_id = auth.uid())
       and exists (select 1 from cl_appointments a
                    where a.branch_id = b.id and a.status = 'cancelled' and a.cancelled_at >= w.created_at
                      and (a.starts_at at time zone v_tz)::date = w.wanted_on
                      and (a.starts_at at time zone v_tz)::time < w.to_time and (a.ends_at at time zone v_tz)::time > w.from_time
                      and (w.staff_id is null or a.staff_id = w.staff_id) and (w.product_id is null or a.product_id = w.product_id))
       and not exists (select 1 from cl_contacts k where k.customer_id = w.customer_id and k.kind = 'waitlist' and k.created_at > w.created_at)
    limit 500) t), '[]'::jsonb);
end $function$;
revoke all on function public.cl_alerts(uuid) from public, anon;
grant execute on function public.cl_alerts(uuid) to authenticated;

create or replace function public.cl_alert_done(p_branch uuid, p_kind text, p_customer uuid, p_appointment uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _cl_need(p_branch, 'clinic.alerts');
  if p_kind not in ('tomorrow', 'no_show', 'followup', 'inactive', 'waitlist') then raise exception 'err.invalidData'; end if;
  if not exists (select 1 from customers where id = p_customer and company_id = b.company_id) then raise exception 'Cliente inexistente'; end if;
  if p_appointment is not null and not exists (select 1 from cl_appointments where id = p_appointment and branch_id = b.id and customer_id = p_customer) then
    raise exception 'CL_NOT_FOUND';
  end if;
  insert into cl_contacts (branch_id, customer_id, appointment_id, kind) values (b.id, p_customer, p_appointment, p_kind);
end $function$;
revoke all on function public.cl_alert_done(uuid, text, uuid, uuid) from public, anon;
grant execute on function public.cl_alert_done(uuid, text, uuid, uuid) to authenticated;

-- 11. Lecturas para las pantallas
create or replace function public.cl_branches()
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'company', c.legal_name, 'today', branch_today(b.id),
                                               'currency', c.base_currency, 'timezone', coalesce(b.timezone, 'UTC'), 'me', auth.uid(),
                                               'all', _cl_all(b.id), 'org_id', b.org_id, 'perms', _cl_perms(b.id)) order by c.legal_name, b.code), '[]'::jsonb)
    from branches b join companies c on c.id = b.company_id
   where b.deleted_at is null and b.is_active and c.deleted_at is null
     and 'clinic' = any(company_modules(b.company_id))
     and _cl_see(b.id);
$function$;
revoke all on function public.cl_branches() from public, anon;
grant execute on function public.cl_branches() to authenticated;

create or replace function public.cl_setup(p_branch uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; c cl_settings%rowtype;
begin
  b := _cl_branch(p_branch);
  if not _cl_see(b.id) then raise exception 'PERM_DENIED'; end if;
  c := _cl_cfg(b.id);
  return jsonb_build_object(
    'settings', jsonb_build_object('slot_minutes', c.slot_minutes, 'inactive_days', c.inactive_days, 'print_header', c.print_header,
                                   'intake_text', c.intake_text, 'intake_questions', c.intake_questions),
    'services', coalesce((select jsonb_agg(jsonb_build_object('id', s.product_id, 'name', p.name, 'price', p.unit_price, 'duration', s.duration_min,
                                  'room_kind', s.room_kind, 'followup_days', s.followup_days, 'template_id', s.template_id,
                                  'staff', coalesce((select jsonb_agg(ss.user_id) from cl_service_staff ss where ss.product_id = s.product_id and ss.branch_id = b.id), '[]'::jsonb))
                                order by p.name)
                           from cl_services s join products p on p.id = s.product_id
                          where s.company_id = b.company_id and s.deleted_at is null), '[]'::jsonb),
    'templates', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'specialty', t.specialty, 'fields', t.fields, 'vitals', t.vitals) order by t.name)
                            from cl_templates t where t.company_id = b.company_id and t.deleted_at is null), '[]'::jsonb),
    'rooms', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'name', r.name, 'kind', r.kind) order by r.kind, r.name)
                        from cl_rooms r where r.branch_id = b.id and r.deleted_at is null), '[]'::jsonb),
    'staff', coalesce((select jsonb_agg(jsonb_build_object('id', u.user_id, 'name', p.full_name, 'role', u.role,
                               'specialty', st.specialty, 'license', st.license_no,
                               'hours', coalesce((select jsonb_agg(jsonb_build_object('weekday', h.weekday, 'start', to_char(h.start_time, 'HH24:MI'),
                                                                                      'end', to_char(h.end_time, 'HH24:MI')) order by h.weekday, h.start_time)
                                                    from cl_hours h where h.branch_id = b.id and h.user_id = u.user_id), '[]'::jsonb),
                               'time_off', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'from', t.starts_at, 'to', t.ends_at, 'note', t.note) order by t.starts_at)
                                                       from cl_time_off t where t.branch_id = b.id and t.user_id = u.user_id and t.ends_at > now()), '[]'::jsonb))
                             order by p.full_name)
                        from (select distinct on (m.user_id) m.user_id, m.role::text as role from memberships m
                               where m.org_id = b.org_id and m.is_active and m.deleted_at is null and (m.branch_id = b.id or m.branch_id is null)
                                 and m.role::text in ('professional', 'supervisor', 'manager', 'owner')
                               order by m.user_id, (m.role::text = 'professional') desc) u
                        join profiles p on p.id = u.user_id
                        left join cl_staff st on st.company_id = b.company_id and st.user_id = u.user_id), '[]'::jsonb),
    'plans', case when has_perm('clinic.plans', b.id) or has_perm('clinic.plans_setup', b.id) or has_perm('clinic.claims', b.id) then
               coalesce((select jsonb_agg(jsonb_build_object('id', pl.id, 'name', pl.name, 'insurer', pl.insurer,
                                  'prices', coalesce((select jsonb_agg(jsonb_build_object('product_id', pp.product_id, 'covered_pct', pp.covered_pct))
                                                        from cl_plan_prices pp where pp.plan_id = pl.id), '[]'::jsonb)) order by pl.name)
                           from cl_plans pl where pl.company_id = b.company_id and pl.deleted_at is null), '[]'::jsonb) else '[]'::jsonb end,
    'packages', coalesce((select jsonb_agg(jsonb_build_object('id', k.id, 'name', k.name, 'product_id', k.product_id, 'service', p.name,
                                  'sessions', k.sessions, 'price', k.price, 'valid_days', k.valid_days) order by k.name)
                           from cl_packages k join products p on p.id = k.product_id where k.branch_id = b.id and k.deleted_at is null), '[]'::jsonb),
    'products', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'price', p.unit_price, 'unit', p.unit) order by p.name)
                           from products p where p.company_id = b.company_id and p.deleted_at is null and p.is_active and p.is_sellable
                            and p.product_type in ('good', 'combo')), '[]'::jsonb),
    'perms', _cl_perms(b.id));
end $function$;
revoke all on function public.cl_setup(uuid) from public, anon;
grant execute on function public.cl_setup(uuid) to authenticated;

-- Agenda de un día: citas, horarios y ausencias de cada profesional y la lista de espera
create or replace function public.cl_day(p_branch uuid, p_date date)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_tz text; v_all boolean; v_from timestamptz; v_to timestamptz;
begin
  b := _cl_branch(p_branch);
  if not _cl_see(b.id) then raise exception 'PERM_DENIED'; end if;
  if p_date is null then raise exception 'err.invalidData'; end if;
  v_tz := _cl_tz(b.id); v_all := _cl_all(b.id);
  v_from := p_date::timestamp at time zone v_tz; v_to := (p_date + 1)::timestamp at time zone v_tz;
  return jsonb_build_object(
    'date', p_date,
    'appointments', coalesce((select jsonb_agg(jsonb_build_object(
          'id', a.id, 'status', a.status, 'starts_at', a.starts_at, 'ends_at', a.ends_at, 'note', a.note,
          'customer_id', a.customer_id, 'customer', cu.name, 'phone', cu.phone,
          'product_id', a.product_id, 'service', p.name, 'staff_id', a.staff_id, 'staff', pr.full_name,
          'room_id', a.room_id, 'room', (select r.name from cl_rooms r where r.id = a.room_id), 'price', a.price,
          'allergies', pt.allergies, 'alerts', pt.alerts,
          'note_status', (select n.status from cl_notes n where n.appointment_id = a.id),
          'order_id', a.order_id, 'balance', case when a.order_id is not null then _cl_balance(a.order_id) end, 'covered', a.covered)
        order by a.starts_at)
      from cl_appointments a join customers cu on cu.id = a.customer_id join products p on p.id = a.product_id join profiles pr on pr.id = a.staff_id
      left join cl_patients pt on pt.customer_id = a.customer_id
     where a.branch_id = b.id and a.starts_at < v_to and a.ends_at > v_from
       and (v_all or a.staff_id = auth.uid())), '[]'::jsonb),
    'hours', coalesce((select jsonb_agg(jsonb_build_object('user_id', h.user_id, 'start', to_char(h.start_time, 'HH24:MI'), 'end', to_char(h.end_time, 'HH24:MI'))
                                        order by h.user_id, h.start_time)
                         from cl_hours h where h.branch_id = b.id and h.weekday = extract(isodow from p_date)::smallint
                          and (v_all or h.user_id = auth.uid())), '[]'::jsonb),
    'time_off', coalesce((select jsonb_agg(jsonb_build_object('user_id', t.user_id, 'from', t.starts_at, 'to', t.ends_at, 'note', t.note))
                            from cl_time_off t where t.branch_id = b.id and t.starts_at < v_to and t.ends_at > v_from
                             and (v_all or t.user_id = auth.uid())), '[]'::jsonb),
    'waitlist', case when has_perm('clinic.waitlist', b.id) then
        coalesce((select jsonb_agg(jsonb_build_object('id', w.id, 'customer_id', w.customer_id, 'customer', cu.name, 'phone', cu.phone,
                                     'service', (select name from products where id = w.product_id), 'product_id', w.product_id,
                                     'staff_id', w.staff_id, 'from', to_char(w.from_time, 'HH24:MI'), 'to', to_char(w.to_time, 'HH24:MI'), 'note', w.note)
                                   order by w.from_time, w.created_at)
                    from cl_waitlist w join customers cu on cu.id = w.customer_id
                   where w.branch_id = b.id and w.wanted_on = p_date and w.status = 'waiting' and (v_all or w.staff_id = auth.uid())), '[]'::jsonb) end);
end $function$;
revoke all on function public.cl_day(uuid, date) from public, anon;
grant execute on function public.cl_day(uuid, date) to authenticated;

-- Horarios libres de un día para un servicio: con un profesional, o con cualquiera que lo haga (el primero libre)
create or replace function public.cl_slots(p_branch uuid, p_product uuid, p_staff uuid, p_date date)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; s cl_services%rowtype; c cl_settings%rowtype; v_tz text; v_all boolean; t timestamptz; v_end timestamptz;
        u uuid; v_room uuid; v_out jsonb := '[]'::jsonb; v_staff uuid[]; v_dur interval;
begin
  b := _cl_need(p_branch, 'clinic.book');
  select * into s from cl_services where product_id = p_product and company_id = b.company_id and deleted_at is null;
  if not found then raise exception 'CL_SERVICE_NOT_FOUND'; end if;
  c := _cl_cfg(b.id); v_tz := _cl_tz(b.id); v_all := _cl_all(b.id); v_dur := make_interval(mins => s.duration_min);
  if p_date is null or p_date < branch_today(b.id) or p_date > branch_today(b.id) + 366 then raise exception 'CL_START'; end if;
  v_staff := array(select m.user_id from (select distinct user_id from memberships where org_id = b.org_id and is_active and deleted_at is null
                                            and (branch_id = b.id or branch_id is null) and role::text in ('professional', 'supervisor', 'manager', 'owner')) m
                    where (p_staff is null or m.user_id = p_staff) and (v_all or m.user_id = auth.uid())
                      and (not exists (select 1 from cl_service_staff ss where ss.product_id = s.product_id and ss.branch_id = b.id)
                           or exists (select 1 from cl_service_staff ss where ss.product_id = s.product_id and ss.branch_id = b.id and ss.user_id = m.user_id))
                      and exists (select 1 from cl_hours h where h.branch_id = b.id and h.user_id = m.user_id));
  t := p_date::timestamp at time zone v_tz;
  v_end := (p_date + 1)::timestamp at time zone v_tz;
  while t < v_end loop
    if t >= now() then
      foreach u in array v_staff loop
        v_room := case when s.room_kind is not null then _cl_free_room(b.id, s.room_kind, t, t + v_dur, null) end;
        if (s.room_kind is null or v_room is not null) and _cl_slot_problem(b.id, u, v_room, t, t + v_dur, null) is null then
          v_out := v_out || jsonb_build_object('starts_at', t, 'time', to_char(t at time zone v_tz, 'HH24:MI'), 'staff_id', u);
          exit;
        end if;
      end loop;
    end if;
    t := t + make_interval(mins => c.slot_minutes);
  end loop;
  return v_out;
end $function$;
revoke all on function public.cl_slots(uuid, uuid, uuid, date) from public, anon;
grant execute on function public.cl_slots(uuid, uuid, uuid, date) to authenticated;

create or replace function public.cl_patients_search(p_branch uuid, p_q text)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_q text := nullif(trim(coalesce(p_q, '')), ''); v_tz text;
begin
  b := _cl_branch(p_branch);
  if not _cl_see(b.id) then raise exception 'PERM_DENIED'; end if;
  if v_q is null or length(v_q) < 2 then return '[]'::jsonb; end if;
  v_tz := _cl_tz(b.id);
  return coalesce((select jsonb_agg(x order by x->>'name') from (
    select jsonb_build_object('id', c.id, 'name', c.name, 'phone', c.phone, 'doc', c.tax_id,
             'last_visit', (select max((a.starts_at at time zone v_tz)::date) from cl_appointments a where a.customer_id = c.id and a.status = 'done'),
             'next', (select min(a.starts_at) from cl_appointments a where a.customer_id = c.id and a.status = 'booked' and a.starts_at > now())) x
      from customers c
     where c.company_id = b.company_id and c.deleted_at is null and not c.is_walk_in
       and (c.name ilike '%' || v_q || '%' or c.phone ilike '%' || v_q || '%' or c.tax_id ilike v_q || '%' or phone_key(c.phone) = phone_key(v_q))
     limit 30) s), '[]'::jsonb);
end $function$;
revoke all on function public.cl_patients_search(uuid, text) from public, anon;
grant execute on function public.cl_patients_search(uuid, text) to authenticated;

-- Ficha del paciente: datos, alergias, historial de citas y, con su permiso, historia clínica, documentos, archivos, convenios,
-- paquetes, ingreso y escalas
create or replace function public.cl_patient(p_branch uuid, p_customer uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; cu customers%rowtype; v_all boolean; v_rec boolean; v_tz text;
begin
  b := _cl_branch(p_branch);
  if not _cl_see(b.id) then raise exception 'PERM_DENIED'; end if;
  select * into cu from customers where id = p_customer and company_id = b.company_id and deleted_at is null;
  if not found then raise exception 'Cliente inexistente'; end if;
  v_all := _cl_all(b.id); v_rec := _cl_record_access(b.id, cu.id); v_tz := _cl_tz(b.id);
  return jsonb_build_object(
    'customer', jsonb_build_object('id', cu.id, 'name', cu.name, 'phone', cu.phone, 'doc', cu.tax_id),
    'info', (select jsonb_build_object('birth_date', p.birth_date, 'sex', p.sex, 'allergies', p.allergies, 'alerts', p.alerts,
                                       'background', case when v_rec or has_perm('clinic.patient_info', b.id) then p.background end,
                                       'emergency_contact', p.emergency_contact, 'updated_at', p.updated_at)
               from cl_patients p where p.customer_id = cu.id and p.company_id = b.company_id),
    'history', coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'starts_at', a.starts_at, 'status', a.status, 'product_id', a.product_id, 'service', p.name,
                                 'staff', pr.full_name, 'price', a.price, 'covered', a.covered) order by a.starts_at desc)
                          from (select * from cl_appointments where customer_id = cu.id and company_id = b.company_id
                                  and (v_all or v_rec or staff_id = auth.uid()) order by starts_at desc limit 50) a
                          join products p on p.id = a.product_id join profiles pr on pr.id = a.staff_id), '[]'::jsonb),
    'notes', case when v_rec then
               coalesce((select jsonb_agg(jsonb_build_object('id', n.id, 'appointment_id', n.appointment_id, 'staff_id', n.staff_id,
                                  'staff', (select full_name from profiles where id = n.staff_id), 'template', n.template_name, 'fields', n.fields,
                                  'data', n.data, 'vitals', n.vitals, 'reason', n.reason, 'diagnosis', n.diagnosis, 'plan', n.plan,
                                  'status', n.status, 'closed_at', n.closed_at, 'created_at', n.created_at, 'mine', n.staff_id = auth.uid(),
                                  'amendments', coalesce((select jsonb_agg(jsonb_build_object('text', m.text, 'staff', (select full_name from profiles where id = m.staff_id),
                                                                                              'created_at', m.created_at) order by m.created_at)
                                                            from cl_amendments m where m.note_id = n.id), '[]'::jsonb))
                                order by n.created_at desc)
                           from cl_notes n where n.customer_id = cu.id and n.company_id = b.company_id
                            and (n.status = 'closed' or n.staff_id = auth.uid())), '[]'::jsonb) end,
    'documents', case when v_rec then
               coalesce((select jsonb_agg(jsonb_build_object('id', d.id, 'kind', d.kind, 'items', d.items, 'body', d.body,
                                  'staff', (select full_name from profiles where id = d.staff_id), 'mine', d.staff_id = auth.uid(),
                                  'voided', d.voided_at is not null, 'created_at', d.created_at,
                                  'today', (d.created_at at time zone v_tz)::date = branch_today(b.id)) order by d.created_at desc)
                           from cl_documents d where d.customer_id = cu.id and d.company_id = b.company_id), '[]'::jsonb) end,
    'files', case when has_perm('clinic.files', b.id) then
               coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'kind', f.kind, 'label', f.label, 'path', f.path, 'created_at', f.created_at)
                                order by f.created_at desc)
                           from cl_files f where f.customer_id = cu.id and f.company_id = b.company_id), '[]'::jsonb) end,
    'plans', coalesce((select jsonb_agg(jsonb_build_object('plan_id', pp.plan_id, 'name', pl.name, 'member_no', pp.member_no, 'valid_until', pp.valid_until)
                                 order by pl.name)
                         from cl_patient_plans pp join cl_plans pl on pl.id = pp.plan_id
                        where pp.customer_id = cu.id and pl.company_id = b.company_id and pl.deleted_at is null), '[]'::jsonb),
    'packages', coalesce((select jsonb_agg(jsonb_build_object('id', k.id, 'name', pk.name, 'product_id', k.product_id, 'service', p.name,
                                  'sessions_left', k.sessions_left, 'sessions_total', k.sessions_total, 'expires_on', k.expires_on,
                                  'order_id', k.order_id, 'balance', _cl_balance(k.order_id)) order by k.expires_on)
                           from cl_client_packages k join cl_packages pk on pk.id = k.package_id join products p on p.id = k.product_id
                          where k.customer_id = cu.id and k.company_id = b.company_id and k.sessions_left > 0 and k.expires_on >= branch_today(b.id)), '[]'::jsonb),
    'intake', (select jsonb_build_object('signed_at', k.signed_at, 'signer', k.signer_name,
                                         'flag', case when v_rec or has_perm('clinic.intake', b.id) then k.answer_flag end)
                 from cl_intakes k where k.customer_id = cu.id and k.company_id = b.company_id order by k.signed_at desc limit 1),
    'scores', case when has_perm('clinic.scales', b.id) or v_rec then
               coalesce((select jsonb_agg(jsonb_build_object('scale', s.scale, 'value', s.value, 'date', (s.recorded_at at time zone v_tz)::date)
                                order by s.scale, s.recorded_at)
                           from cl_scores s where s.customer_id = cu.id and s.company_id = b.company_id), '[]'::jsonb) end,
    'records', v_rec,
    'org_id', b.org_id,
    'perms', _cl_perms(b.id));
end $function$;
revoke all on function public.cl_patient(uuid, uuid) from public, anon;
grant execute on function public.cl_patient(uuid, uuid) to authenticated;

-- Lo pendiente y lo cobrado a cada seguro
create or replace function public.cl_claims_list(p_branch uuid, p_status text)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_tz text;
begin
  b := _cl_need(p_branch, 'clinic.claims');
  if p_status is not null and p_status not in ('pending', 'paid', 'rejected') then raise exception 'err.invalidData'; end if;
  v_tz := _cl_tz(b.id);
  return coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'plan', pl.name, 'insurer', pl.insurer, 'patient', c.name, 'member_no', x.member_no,
                                   'service', p.name, 'date', (a.starts_at at time zone v_tz)::date, 'amount', x.amount, 'status', x.status,
                                   'reference', x.reference, 'settled_at', x.settled_at) order by a.starts_at desc)
                    from (select * from cl_claims where branch_id = b.id and (p_status is null or status = p_status) order by created_at desc limit 500) x
                    join cl_plans pl on pl.id = x.plan_id join customers c on c.id = x.customer_id
                    join cl_appointments a on a.id = x.appointment_id join products p on p.id = a.product_id), '[]'::jsonb);
end $function$;
revoke all on function public.cl_claims_list(uuid, text) from public, anon;
grant execute on function public.cl_claims_list(uuid, text) to authenticated;

-- 12. Informe: consultas, ventas, ausencias, pacientes nuevos, servicios más pedidos, ocupación de cada profesional y seguros
create or replace function public.cl_report(p_branch uuid, p_from date, p_to date)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_tz text; v_f timestamptz; v_t timestamptz;
begin
  b := _cl_need(p_branch, 'clinic.reports');
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'Rango de fechas inválido'; end if;
  v_tz := _cl_tz(b.id);
  v_f := p_from::timestamp at time zone v_tz; v_t := (p_to + 1)::timestamp at time zone v_tz;
  return jsonb_build_object(
    'appointments', (select jsonb_build_object('total', count(*), 'done', count(*) filter (where status = 'done'),
                                               'cancelled', count(*) filter (where status = 'cancelled'),
                                               'no_show', count(*) filter (where status = 'no_show'))
                       from cl_appointments where branch_id = b.id and starts_at >= v_f and starts_at < v_t),
    'sales', (select jsonb_build_object('services', coalesce(sum(oi.line_total) filter (where oi.item_kind = 'service'), 0),
                                        'products', coalesce(sum(oi.line_total) filter (where oi.item_kind = 'product'), 0),
                                        'covered', coalesce((select sum(a2.covered) from cl_appointments a2 where a2.branch_id = b.id and a2.status = 'done'
                                                               and a2.starts_at >= v_f and a2.starts_at < v_t), 0))
                from cl_appointments a join orders o on o.id = a.order_id join order_items oi on oi.order_id = o.id
               where a.branch_id = b.id and a.status = 'done' and a.starts_at >= v_f and a.starts_at < v_t),
    'patients', (select jsonb_build_object('total', count(distinct a.customer_id),
                                           'new', count(distinct a.customer_id) filter (where not exists (
                                               select 1 from cl_appointments p where p.customer_id = a.customer_id and p.status = 'done' and p.starts_at < v_f)))
                   from cl_appointments a where a.branch_id = b.id and a.status = 'done' and a.starts_at >= v_f and a.starts_at < v_t),
    'services', coalesce((select jsonb_agg(jsonb_build_object('name', x.name, 'count', x.n, 'amount', x.amount) order by x.n desc, x.name)
                            from (select p.name, count(*) n, coalesce(sum(a.price), 0) amount
                                    from cl_appointments a join products p on p.id = a.product_id
                                   where a.branch_id = b.id and a.status = 'done' and a.starts_at >= v_f and a.starts_at < v_t
                                   group by p.name order by count(*) desc limit 15) x), '[]'::jsonb),
    'staff', coalesce((select jsonb_agg(jsonb_build_object('name', pr.full_name, 'done', x.n, 'no_show', x.ns, 'amount', x.amount, 'booked_min', x.booked,
                              'available_min', (select coalesce(sum(extract(epoch from (h.end_time - h.start_time)) / 60), 0)
                                                  from generate_series(p_from, p_to, interval '1 day') d
                                                  join cl_hours h on h.branch_id = b.id and h.user_id = x.staff_id and h.weekday = extract(isodow from d)::smallint))
                            order by pr.full_name)
                         from (select a.staff_id, count(*) filter (where a.status = 'done') n, count(*) filter (where a.status = 'no_show') ns,
                                      coalesce(sum(a.price) filter (where a.status = 'done'), 0) amount,
                                      coalesce(sum(extract(epoch from (a.ends_at - a.starts_at)) / 60) filter (where a.status in ('booked', 'arrived', 'done')), 0) booked
                                 from cl_appointments a where a.branch_id = b.id and a.starts_at >= v_f and a.starts_at < v_t group by a.staff_id) x
                         join profiles pr on pr.id = x.staff_id), '[]'::jsonb),
    'claims', (select jsonb_build_object('pending', coalesce(sum(amount) filter (where status = 'pending'), 0),
                                         'paid', coalesce(sum(amount) filter (where status = 'paid' and settled_at >= v_f and settled_at < v_t), 0),
                                         'rejected', coalesce(sum(amount) filter (where status = 'rejected' and settled_at >= v_f and settled_at < v_t), 0))
                 from cl_claims where branch_id = b.id),
    'packages_sold', (select count(*) from cl_client_packages where branch_id = b.id and created_at >= v_f and created_at < v_t),
    'notes_open', (select count(*) from cl_notes n join cl_appointments a on a.id = n.appointment_id
                    where a.branch_id = b.id and n.status = 'draft' and a.starts_at < now() - interval '1 day'));
end $function$;
revoke all on function public.cl_report(uuid, date, date) from public, anon;
grant execute on function public.cl_report(uuid, date, date) to authenticated;
