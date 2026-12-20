-- Prueba de gimnasio y academia (membresías, ingreso por cédula, clases y grupos, asistencia, notas y mensualidades).
-- Corre dentro de una transacción que se deshace: crea un gimnasio y una academia de prueba y no deja nada.
-- El resultado sale en el error final: RESULTADO ok=N fallas=M y el detalle de cada falla.
do $test$
declare
  adm uuid := (select user_id from platform_admins limit 1);
  o uuid; co uuid; b uuid; cur char(3); reg uuid; sh uuid;
  o2 uuid; co2 uuid; b2 uuid;
  rec uuid := gen_random_uuid(); caja uuid := gen_random_uuid(); dueno uuid := gen_random_uuid(); dueno2 uuid := gen_random_uuid();
  mensual uuid; sesiones uuid; clase uuid; curso uuid; grupo uuid;
  ana uuid; bob uuid; ana_c uuid; bob_c uuid; est1 uuid; ord uuid; d jsonb; e text; v_today date; n numeric; k uuid;
  fails text := ''; oks int := 0; nf int := 0;
begin
  execute $f$ create or replace function pg_temp.as_user(u uuid) returns void language sql as
    $$ select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true) $$ $f$;
  execute $f$ create or replace function pg_temp.try(q text) returns text language plpgsql as
    $$ begin execute q; return ''; exception when others then return sqlerrm; end $$ $f$;

  -- Un gimnasio y una academia de prueba (se deshacen al final)
  perform pg_temp.as_user(adm);
  o := admin_demo_create('gym', 'Gimnasio prueba', 'services', category_modules('gym'));
  select id, base_currency into co, cur from companies where org_id = o and deleted_at is null order by created_at limit 1;
  select id into b from branches where org_id = o and deleted_at is null order by created_at limit 1;
  select id into reg from cash_registers where branch_id = b limit 1;
  o2 := admin_demo_create('education', 'Academia prueba', 'services', category_modules('education'));
  select id into co2 from companies where org_id = o2 and deleted_at is null order by created_at limit 1;
  select id into b2 from branches where org_id = o2 and deleted_at is null order by created_at limit 1;
  v_today := branch_today(b);

  insert into auth.users (id, email) values (rec, rec || '@prueba.test'), (caja, caja || '@prueba.test'), (dueno, dueno || '@prueba.test'), (dueno2, dueno2 || '@prueba.test');
  insert into profiles (id, org_id, full_name) values (rec, o, 'Recepción prueba'), (caja, o, 'Cajero prueba'), (dueno, o, 'Dueño prueba'), (dueno2, o2, 'Dueño academia')
  on conflict (id) do update set org_id = excluded.org_id;
  insert into memberships (org_id, user_id, company_id, branch_id, role) values
    (o, rec, co, b, 'reception'), (o, caja, co, b, 'cashier'), (o, dueno, null, null, 'owner'), (o2, dueno2, null, null, 'owner');

  -- Módulo, permisos y roles
  if 'membership' = any(company_modules(co)) and 'membership' = any(company_modules(co2)) then oks := oks + 1; else nf := nf + 1; fails := fails || ' | sin módulo de membresías'; end if;
  if perm_catalog() @> members_perm_keys() and array_length(members_perm_keys(), 1) = 15 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | catálogo sin permisos de membresías'; end if;
  if perm_default('instructor', 'members.attendance') and not perm_default('instructor', 'members.grades')
     and not (role_offered_keys_base('instructor') @> array['members.plans'])
     and perm_default('teacher', 'members.grades') and not perm_default('teacher', 'members.certificate')
     and role_offered_keys_base('teacher') @> array['members.certificate']
     and perm_default('reception', 'members.kiosk') and not perm_default('reception', 'members.freeze')
     and perm_default('cashier', 'members.sell') and not perm_default('cashier', 'members.price') then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | permisos por defecto de los roles'; end if;
  if exists (select 1 from rubro_roles where category = 'gym' and role = 'instructor') and exists (select 1 from rubro_roles where category = 'education' and role = 'teacher')
     and not exists (select 1 from rubro_roles where category in ('gym', 'education') and role = 'technician') then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | roles del rubro'; end if;

  -- Planes y clases
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select mb_plan_save(null, %L, %L, %L, 30, null, 200, 0, null, false)', b, 'Mensual', 'period'));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recepción creó un plan: ' || e; end if;
  perform pg_temp.as_user(dueno);
  mensual := mb_plan_save(null, b, 'Mensual', 'period', 30, null, 200, 0, null, false);
  sesiones := mb_plan_save(null, b, '10 sesiones', 'sessions', 30, 10, 150, 0, null, false);
  clase := mb_group_save(null, b, 'Spinning', null, null, 1, array[1,2,3,4,5,6,7]::smallint[], '07:00', '08:00', v_today, null);
  e := pg_temp.try(format('select mb_plan_save(null, %L, %L, %L, 30, null, 100, 0, null, false)', b, 'mensual ', 'period'));
  if e like '%MB_PLAN_EXISTS%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | plan repetido: ' || e; end if;

  -- Vender con cédula
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select mb_sell(%L, %L, null, %L, %L, %L, null)', b, mensual, v_today, 'Sin Cédula', '70000001'));
  if e like '%MB_DOC%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | vendió sin cédula: ' || e; end if;
  ana := mb_sell(b, mensual, null, v_today, 'Ana Pérez', '70011122', '1234567 LP');
  select customer_id into ana_c from mb_memberships where id = ana;
  select order_id into ord from mb_dues where membership_id = ana;
  if (select tax_id from customers where id = ana_c) = '1234567LP' and (select status from orders where id = ord) = 'confirmed'
     and (select total_amount from orders where id = ord) = 200 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | venta sin cédula guardada o sin cuota'; end if;
  e := pg_temp.try(format('select mb_sell(%L, %L, null, %L, %L, null, %L)', b, mensual, v_today, 'Otra persona', '1234567-lp'));
  if e like '%MB_DUPLICATE%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | la misma cédula con otro plan igual: ' || e; end if;

  -- Sin pagar no entra
  e := pg_temp.try(format('select mb_checkin(%L)', ana));
  if e like '%MB_DEBT%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | entró sin pagar: ' || e; end if;
  d := mb_kiosk(b, '1234567lp');
  if (d->>'ok')::boolean = false and d->>'reason' = 'MB_DEBT' and d->>'first_name' is null then oks := oks + 1; else nf := nf + 1; fails := fails || ' | pantalla de ingreso sin pagar: ' || d::text; end if;
  perform pg_temp.as_user(caja);
  perform open_shift(reg, 0);
  sh := (my_open_shift()).id;
  if exists (select 1 from get_cashier_queue() q where q.order_id = ord) then oks := oks + 1; else nf := nf + 1; fails := fails || ' | la cuota no aparece en la caja'; end if;
  perform register_payment(ana_c, 'pos_counter', 'cash', 200, sh, null, null, null, now(), ord);

  -- Pantalla de ingreso por cédula
  perform pg_temp.as_user(rec);
  d := mb_kiosk(b, '1234567lp');
  if (d->>'ok')::boolean and d->>'first_name' = 'Ana' and not (d->>'again')::boolean then oks := oks + 1; else nf := nf + 1; fails := fails || ' | pantalla de ingreso con plan pagado: ' || d::text; end if;
  d := mb_kiosk(b, '1234567 LP');
  if (d->>'ok')::boolean and (d->>'again')::boolean and (select count(*) from mb_checkins where membership_id = ana) = 1 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | segunda entrada del día: ' || d::text; end if;
  e := pg_temp.try(format('select mb_checkin(%L)', ana));
  if e like '%MB_ALREADY_IN%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recepción registró dos entradas el mismo día: ' || e; end if;
  d := mb_kiosk(b, '000111222');
  if d->>'reason' = 'MB_KIOSK_UNKNOWN' and not (d->>'ok')::boolean then oks := oks + 1; else nf := nf + 1; fails := fails || ' | cédula no registrada: ' || d::text; end if;
  insert into customers (branch_id, name, tax_id) values (b, 'Carlos Sin Plan', '999888');
  d := mb_kiosk(b, '999888');
  if d->>'reason' = 'MB_KIOSK_NO_PLAN' and not (d->>'ok')::boolean then oks := oks + 1; else nf := nf + 1; fails := fails || ' | cliente sin plan entró: ' || d::text; end if;

  -- Paquete de sesiones y precio
  e := pg_temp.try(format('select mb_sell(%L, %L, null, %L, %L, %L, %L, null, 100)', b, sesiones, v_today, 'Bob Ríos', '70022233', '555444'));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recepción cambió el precio sin permiso: ' || e; end if;
  bob := mb_sell(b, sesiones, null, v_today, 'Bob Ríos', '70022233', '555444');
  select customer_id into bob_c from mb_memberships where id = bob;
  perform pg_temp.as_user(caja);
  perform register_payment(bob_c, 'pos_counter', 'qr_transfer', 150, sh, null, null, null, now(), (select order_id from mb_dues where membership_id = bob));
  perform pg_temp.as_user(rec);
  d := mb_checkin(bob);
  if (d->>'sessions_left')::int = 9 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | sesiones no descontadas: ' || d::text; end if;

  -- Reservas con cupo y asistencia
  k := mb_book(clase, v_today, ana);
  e := pg_temp.try(format('select mb_book(%L, %L, %L)', clase, v_today, bob));
  if e like '%MB_FULL%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | pasó el cupo de la clase: ' || e; end if;
  perform pg_temp.as_user(dueno);
  perform mb_attendance_save(clase, v_today, jsonb_build_array(jsonb_build_object('membership_id', ana, 'present', true)));
  d := mb_roster(clase, v_today);
  if jsonb_array_length(d) = 1 and (d->0->>'present')::boolean then oks := oks + 1; else nf := nf + 1; fails := fails || ' | lista de la clase: ' || d::text; end if;
  e := pg_temp.try(format('select mb_attendance_save(%L, %L, %L)', clase, v_today, jsonb_build_array(jsonb_build_object('membership_id', bob, 'present', true))));
  if e like '%MB_NOT_IN_CLASS%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | asistencia de quien no reservó: ' || e; end if;

  -- Congelar (permiso aparte) y descongelar
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select mb_freeze(%L, %L, %L)', ana, v_today + 9, 'Viaje'));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recepción congeló sin permiso: ' || e; end if;
  perform pg_temp.as_user(dueno);
  perform mb_freeze(ana, v_today + 9, 'Viaje');
  if (select ends_on from mb_memberships where id = ana) = v_today + 29 + 10 and (select count(*) from mb_bookings where membership_id = ana and status = 'booked') = 0 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | congelar no corrió el vencimiento o no liberó la reserva'; end if;
  perform pg_temp.as_user(rec);
  d := mb_kiosk(b, '1234567LP');
  if d->>'reason' = 'MB_FROZEN' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | entró congelado: ' || d::text; end if;
  perform pg_temp.as_user(dueno);
  perform mb_unfreeze(ana);
  if (select ends_on from mb_memberships where id = ana) = v_today + 29 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | descongelar no devolvió los días'; end if;

  -- Renovar y emitir mensualidades
  perform pg_temp.as_user(rec);
  perform mb_renew(ana);
  if (select ends_on from mb_memberships where id = ana) = v_today + 59 and (select count(*) from mb_dues where membership_id = ana) = 2 and mb_debt(ana) = 0 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | renovar: vence ' || (select ends_on from mb_memberships where id = ana) || ' deuda ' || mb_debt(ana); end if;
  d := mb_debtors(b);
  if jsonb_array_length(d) = 0 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | deudores con todo pagado: ' || d::text; end if;

  -- Baja: ya no pasa
  perform pg_temp.as_user(dueno);
  perform mb_cancel(ana, 'Se mudó');
  perform pg_temp.as_user(rec);
  d := mb_kiosk(b, '1234567LP');
  if d->>'reason' = 'MB_KIOSK_NO_PLAN' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | entró con la membresía dada de baja: ' || d::text; end if;
  perform pg_temp.as_user(dueno);
  d := mb_report(b, v_today, v_today);
  if (d->>'active')::int = 1 and (d->>'cancelled')::int = 1 and (d->>'checkins')::int = 2 and (d->>'new')::int = 2 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | informe: ' || d::text; end if;
  perform pg_temp.as_user(rec);
  d := mb_branches();
  if jsonb_array_length(d) >= 1 and d->0->>'kind' = 'gym' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | sucursales: ' || d::text; end if;

  -- Academia: curso con matrícula, grupo con cupo, notas y certificado
  perform pg_temp.as_user(dueno2);
  curso := mb_plan_save(null, b2, 'Inglés básico', 'period', 30, null, 300, 50, 3, true);
  grupo := mb_group_save(null, b2, 'Inglés A · tarde', curso, null, 1, array[1,3,5]::smallint[], '18:00', '19:30', v_today, null);
  e := pg_temp.try(format('select mb_sell(%L, %L, null, %L, %L, null, %L)', b2, curso, v_today, 'Luis Mamani', '4455667'));
  if e like '%MB_GROUP_REQUIRED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | inscribió sin grupo: ' || e; end if;
  est1 := mb_sell(b2, curso, grupo, v_today, 'Luis Mamani', null, '4455667');
  if (select o.total_amount from mb_dues d join orders o on o.id = d.order_id where d.membership_id = est1) = 350 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | primera cuota sin la matrícula'; end if;
  e := pg_temp.try(format('select mb_sell(%L, %L, %L, %L, %L, null, %L)', b2, curso, grupo, v_today, 'Otra Alumna', '7788990'));
  if e like '%MB_FULL%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | pasó el cupo del grupo: ' || e; end if;
  perform mb_grade_save(est1, 'Parcial 1', 85, 100);
  d := mb_certify(est1, 88);
  if (d->>'certificate_no')::int = 1 and d->>'student' = 'Luis Mamani' and d->>'course' = 'Inglés básico' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | certificado: ' || d::text; end if;
  e := pg_temp.try(format('select mb_grade_save(%L, %L, 90, 100)', est1, 'Final'));
  if e like '%MB_CERTIFIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | cambió notas después del certificado: ' || e; end if;
  n := mb_issue_dues(b2, v_today + 31);
  if n = 1 and (select count(*) from mb_dues where membership_id = est1) = 2 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | mensualidades emitidas: ' || n; end if;
  perform mb_renew(est1);
  e := pg_temp.try(format('select mb_renew(%L)', est1));
  if e like '%MB_COURSE_DONE%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | más mensualidades que el curso: ' || e; end if;

  raise exception 'RESULTADO ok=% fallas=% %', oks, nf, fails;
end $test$;
