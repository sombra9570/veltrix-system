-- Prueba de salud (agenda por profesional y consultorio, horarios y ausencias, llegada y no vino, cobro con productos,
-- historia clínica con plantilla, nota cerrada y corrección, quién ve cada historia, recetas y documentos, alergias, archivos,
-- avisos; paquetes de sesiones, ingreso y consentimiento, lista de espera, convenios con su pendiente al seguro y escalas).
-- Corre dentro de una transacción que se deshace: crea un consultorio de prueba y no deja nada.
-- El resultado sale en la última consulta: RESULTADO ok=N fallas=M y el detalle de cada falla.
do $test$
declare
  adm uuid := (select user_id from platform_admins limit 1);
  o uuid; co uuid; b uuid; reg uuid; v_today date; v_tz text; tm timestamptz; t0 timestamptz;
  rec uuid := gen_random_uuid(); caja uuid := gen_random_uuid(); dueno uuid := gen_random_uuid(); med uuid := gen_random_uuid(); fis uuid := gen_random_uuid();
  consulta uuid; fisio uuid; tpl uuid; box uuid; venda uuid; pack uuid; cpk uuid; plan uuid; nota uuid; doc uuid; w uuid;
  a1 uuid; a2 uuid; a3 uuid; a4 uuid; a5 uuid; a6 uuid; ana uuid; beto uuid;
  d jsonb; e text; ord uuid;
  fails text := ''; oks int := 0; nf int := 0;
begin
  execute $f$ create or replace function pg_temp.as_user(u uuid) returns void language sql as
    $$ select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated', 'aal', 'aal2')::text, true) $$ $f$;
  execute $f$ create or replace function pg_temp.try(q text) returns text language plpgsql as
    $$ begin execute q; return ''; exception when others then return sqlerrm; end $$ $f$;

  -- Un consultorio de prueba (se deshace al final)
  perform pg_temp.as_user(adm);
  o := admin_demo_create('health', 'Consultorio prueba', 'services', category_modules('health'));
  select id into co from companies where org_id = o and deleted_at is null order by created_at limit 1;
  select id into b from branches where org_id = o and deleted_at is null order by created_at limit 1;
  select id into reg from cash_registers where branch_id = b limit 1;
  v_today := branch_today(b); v_tz := _cl_tz(b);
  insert into auth.users (id, email) values (rec, rec || '@prueba.test'), (caja, caja || '@prueba.test'), (dueno, dueno || '@prueba.test'),
    (med, med || '@prueba.test'), (fis, fis || '@prueba.test');
  insert into profiles (id, org_id, full_name) values (rec, o, 'Recepción prueba'), (caja, o, 'Cajero prueba'), (dueno, o, 'Dueña prueba'),
    (med, o, 'Dra. Marta Médica'), (fis, o, 'Lic. Felipe Fisio')
  on conflict (id) do update set org_id = excluded.org_id, full_name = excluded.full_name;
  insert into memberships (org_id, user_id, company_id, branch_id, role) values
    (o, rec, co, b, 'reception'), (o, caja, co, b, 'cashier'), (o, dueno, null, null, 'owner'), (o, med, co, b, 'professional'), (o, fis, co, b, 'professional');

  -- Módulo, permisos y roles
  if 'clinic' = any(company_modules(co)) and not 'workshop' = any(company_modules(co)) and category_modules('laundry') @> array['workshop'] then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | módulos del rubro: ' || array_to_string(company_modules(co), ','); end if;
  if perm_catalog() @> clinic_perm_keys() and array_length(clinic_perm_keys(), 1) = 31 and perm_catalog() @> salon_perm_keys() then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | catálogo sin permisos de salud'; end if;
  if perm_default('professional', 'clinic.records') and not perm_default('professional', 'clinic.records_all') and not perm_default('professional', 'clinic.agenda_all')
     and perm_default('professional', 'clinic.prescriptions') and not perm_default('reception', 'clinic.records')
     and not (role_offered_keys_base('reception') @> array['clinic.records']) and perm_default('reception', 'clinic.checkout')
     and not perm_default('supervisor', 'clinic.plans') and not perm_default('supervisor', 'clinic.scales') and perm_default('supervisor', 'clinic.services')
     and perm_default('professional', 'salon.book') and role_offered_keys_base('professional') @> array['salon.checkout', 'clinic.checkout'] then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | permisos por defecto de los roles'; end if;
  if exists (select 1 from rubro_roles where category = 'health' and role = 'professional')
     and not exists (select 1 from rubro_roles where category = 'health' and role = 'technician')
     and exists (select 1 from rubro_roles where category = 'laundry' and role = 'technician') then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | roles del rubro'; end if;

  -- Plantilla, servicios, consultorio, horarios y datos del profesional
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select cl_service_save(null, %L, %L, 150, 30, null, null, null, %L)', b, 'Consulta', '[]'));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recepción creó un servicio: ' || e; end if;
  perform pg_temp.as_user(dueno);
  perform cl_setup_save(b, 15, 180, 'Av. Siempre Viva 123 · 70000000');
  e := pg_temp.try(format('select cl_template_save(null, %L, %L, null, %L, true)', b, 'Mala', '[{"key":"x","label":"X","type":"select","options":["solo"]}]'));
  if e like '%CL_TEMPLATE_FIELD%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | plantilla con lista de una opción: ' || e; end if;
  tpl := cl_template_save(null, b, 'Medicina general', 'Medicina general',
    '[{"key":"examen","label":"Examen físico","type":"long","required":true},{"key":"dolor","label":"Dolor","type":"select","options":["Leve","Moderado","Fuerte"]},{"key":"fuma","label":"Fuma","type":"check"}]'::jsonb, true);
  consulta := cl_service_save(null, b, 'Consulta general', 150, 30, 'Consultorio', 180, tpl, jsonb_build_array(med));
  fisio := cl_service_save(null, b, 'Sesión de fisioterapia', 120, 45, null, 30, null, '[]'::jsonb);
  e := pg_temp.try(format('select cl_service_save(null, %L, %L, 80, 30, null, null, null, %L)', b, ' consulta general', '[]'));
  if e like '%CL_SERVICE_EXISTS%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | servicio repetido: ' || e; end if;
  if (select product_type from products where id = consulta) = 'service' and (select unit_price from products where id = consulta) = 150 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | el servicio no es un producto de servicio'; end if;
  box := cl_room_save(null, b, 'Consultorio 1', 'Consultorio');
  perform cl_staff_save(b, med, 'Medicina general', 'MP-1234');
  perform cl_hours_save(b, med, (select jsonb_agg(jsonb_build_object('weekday', g, 'start', '00:00', 'end', '23:59')) from generate_series(1, 7) g));
  perform cl_hours_save(b, fis, (select jsonb_agg(jsonb_build_object('weekday', g, 'start', '08:00', 'end', '18:00')) from generate_series(1, 7) g));
  e := pg_temp.try(format('select cl_hours_save(%L, %L, %L)', b, fis, '[{"weekday":1,"start":"09:00","end":"13:00"},{"weekday":1,"start":"12:00","end":"18:00"}]'));
  if e like '%CL_HOURS_OVERLAP%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | tramos de horario cruzados: ' || e; end if;

  -- Agendar: mañana a las 10:00 (hora de la sucursal)
  tm := ((v_today + 1)::timestamp + time '10:00') at time zone v_tz;
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select cl_book(%L, null, %L, %L, %L, %L, null, %L, null)', b, 'Ana Pérez', '70011122', consulta, fis, tm));
  if e like '%CL_STAFF_SERVICE%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | otro profesional hizo un servicio que no hace: ' || e; end if;
  a1 := cl_book(b, null, 'Ana Pérez', '70011122', consulta, med, null, tm, 'Control de presión');
  select customer_id into ana from cl_appointments where id = a1;
  if (select room_id from cl_appointments where id = a1) = box and (select ends_at from cl_appointments where id = a1) = tm + interval '30 minutes'
     and (select price from cl_appointments where id = a1) = 150 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | la cita no tomó el consultorio, el fin o el precio'; end if;
  e := pg_temp.try(format('select cl_book(%L, null, %L, null, %L, %L, null, %L, null)', b, 'Carla', consulta, med, tm + interval '15 minutes'));
  if e like '%CL_STAFF_BUSY%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | dos pacientes a la vez con la misma profesional: ' || e; end if;
  e := pg_temp.try(format('select cl_book(%L, null, %L, null, %L, %L, %L, %L, null)', b, 'Carla', fisio, fis, box, tm));
  if e like '%CL_ROOM_BUSY%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | dos pacientes en el mismo consultorio: ' || e; end if;
  e := pg_temp.try(format('select cl_book(%L, null, %L, null, %L, %L, null, %L, null)', b, 'Carla', fisio, fis, ((v_today + 1)::timestamp + time '17:30') at time zone v_tz));
  if e like '%CL_STAFF_HOURS%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | agendó fuera del horario: ' || e; end if;
  perform pg_temp.as_user(dueno);
  e := pg_temp.try(format('select cl_time_off_add(%L, %L, %L, %L, null)', b, med, tm - interval '1 hour', tm + interval '1 hour'));
  if e like '%CL_TIME_OFF_BUSY%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | ausencia encima de una cita: ' || e; end if;
  perform cl_time_off_add(b, fis, ((v_today + 1)::timestamp + time '12:00') at time zone v_tz, ((v_today + 1)::timestamp + time '14:00') at time zone v_tz, 'Congreso');
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select cl_book(%L, null, %L, null, %L, %L, null, %L, null)', b, 'Dina', fisio, fis, ((v_today + 1)::timestamp + time '12:30') at time zone v_tz));
  if e like '%CL_STAFF_OFF%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | agendó en una ausencia: ' || e; end if;
  -- Horarios libres: el de las 10:00 ya no está para la médica
  d := cl_slots(b, consulta, med, v_today + 1);
  if not exists (select 1 from jsonb_array_elements(d) x where x->>'time' = '10:00') and exists (select 1 from jsonb_array_elements(d) x where x->>'time' = '10:30') then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | horarios libres'; end if;
  -- Mover
  perform cl_move(a1, tm + interval '1 hour');
  if (select starts_at from cl_appointments where id = a1) = tm + interval '1 hour' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | mover la cita'; end if;

  -- El profesional sin ver toda la agenda ve solo lo suyo
  a2 := cl_book(b, null, 'Beto Rojas', '70022233', fisio, fis, null, tm, null);
  select customer_id into beto from cl_appointments where id = a2;
  perform pg_temp.as_user(med);
  d := cl_day(b, v_today + 1);
  if jsonb_array_length(d->'appointments') = 1 and (d->'appointments'->0->>'id')::uuid = a1 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | la médica vio citas de otro'; end if;
  e := pg_temp.try(format('select cl_cancel(%L, null)', a2));
  if e like '%PERM_DENIED%' or e like '%CL_NOT_YOURS%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | la médica canceló una cita de otro: ' || e; end if;

  -- Alergias y datos clínicos: a la vista en la agenda
  perform cl_patient_save(b, ana, date '1980-05-10', 'f', 'Penicilina', 'Hipertensa', 'Madre diabética', null);
  if (select x->>'allergies' from jsonb_array_elements(cl_day(b, v_today + 1)->'appointments') x where (x->>'id')::uuid = a1) = 'Penicilina' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | la alergia no sale en la agenda'; end if;

  -- La cita de hoy: llegó, nota, receta y cobro
  perform pg_temp.as_user(dueno);
  t0 := now() - interval '2 hours';
  update cl_appointments set starts_at = t0, ends_at = t0 + interval '30 minutes' where id = a1;
  perform pg_temp.as_user(rec);
  if (t0 at time zone v_tz)::date = v_today then
    perform cl_arrive(a1);
    if (select status from cl_appointments where id = a1) = 'arrived' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | llegada'; end if;
  else
    oks := oks + 1;   -- la hora de prueba cayó el día anterior: la llegada se prueba otro día
  end if;
  e := pg_temp.try(format('select cl_note_save(null, %L, %L, %L, null, %L, null, null, null, null)', b, ana, a1, 'Cefalea'));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recepción escribió en la historia: ' || e; end if;
  perform pg_temp.as_user(med);
  e := pg_temp.try(format('select cl_note_save(null, %L, %L, %L, null, %L, %L, %L, null, null)', b, ana, a1, 'Cefalea', '{}', '{"dolor":"Insoportable"}'));
  if e like '%CL_FIELD%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | opción fuera de la lista: ' || e; end if;
  nota := cl_note_save(null, b, ana, a1, null, 'Cefalea', '{"bp_sys": 150, "bp_dia": 95, "pulse": 80, "xx": 1}'::jsonb, '{"dolor":"Moderado","fuma":true,"otro":"x"}'::jsonb, null, null);
  if (select template_id from cl_notes where id = nota) = tpl and (select vitals from cl_notes where id = nota) = '{"bp_sys": 150, "bp_dia": 95, "pulse": 80}'::jsonb
     and not (select data from cl_notes where id = nota) ? 'otro' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | la nota no tomó la plantilla del servicio o guardó datos de más'; end if;
  e := pg_temp.try(format('select cl_note_close(%L)', nota));
  if e like '%CL_FIELD_REQUIRED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | cerró sin el campo obligatorio: ' || e; end if;
  perform cl_note_save(nota, b, ana, null, null, 'Cefalea', '{"bp_sys": 150, "bp_dia": 95}'::jsonb,
                       '{"examen":"Sin hallazgos neurológicos","dolor":"Moderado"}'::jsonb, 'Hipertensión arterial', 'Control en 7 días');
  perform cl_note_close(nota);
  e := pg_temp.try(format('select cl_note_save(%L, %L, %L, null, null, %L, null, null, null, null)', nota, b, ana, 'Cambio'));
  if e like '%CL_NOTE_CLOSED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | editó una nota cerrada: ' || e; end if;
  perform cl_amend_add(nota, 'Se corrige: presión tomada en brazo izquierdo');
  if (select count(*) from cl_amendments where note_id = nota) = 1 and (select diagnosis from cl_notes where id = nota) = 'Hipertensión arterial' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | corrección de la nota'; end if;
  -- Cambiar la plantilla después no cambia la nota ya escrita
  perform pg_temp.as_user(dueno);
  perform cl_template_save(tpl, b, 'Medicina general', null, '[{"key":"nuevo","label":"Nuevo","type":"text"}]'::jsonb, true);
  if (select jsonb_array_length(fields) from cl_notes where id = nota) = 3 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | la plantilla cambió una nota escrita'; end if;
  perform pg_temp.as_user(med);
  e := pg_temp.try(format('select cl_document_add(%L, %L, %L, %L, %L, null)', b, ana, a1, 'prescription', '[{"drug":""}]'));
  if e like '%CL_DOC_EMPTY%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | receta vacía: ' || e; end if;
  doc := cl_document_add(b, ana, a1, 'prescription', '[{"drug":"Losartán 50 mg","dose":"1 comprimido","frequency":"cada 24 horas","duration":"30 días"}]'::jsonb, null);
  d := cl_document_get(doc);
  if d->>'license' = 'MP-1234' and d->>'patient' = 'Ana Pérez' and (d->>'age')::int >= 40 and d->>'header' like 'Av. Siempre Viva%'
     and d->'items'->0->>'drug' = 'Losartán 50 mg' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | receta para imprimir: ' || left(d::text, 300); end if;
  perform cl_document_add(b, ana, a1, 'exam_order', '[{"exam":"Hemograma"},{"exam":"Perfil lipídico"}]'::jsonb, null);
  perform cl_document_void(doc);
  if (select voided_at from cl_documents where id = doc) is not null then oks := oks + 1; else nf := nf + 1; fails := fails || ' | anular la receta'; end if;
  -- Quién ve la historia: la médica que atiende sí; el fisioterapeuta que no la atendió no; recepción no
  d := cl_patient(b, ana);
  if (d->>'records')::boolean and jsonb_array_length(d->'notes') = 1 and jsonb_array_length(d->'documents') = 2 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | la médica no ve su historia'; end if;
  perform pg_temp.as_user(fis);
  d := cl_patient(b, ana);
  if not (d->>'records')::boolean and d->'notes' = 'null'::jsonb then oks := oks + 1; else nf := nf + 1; fails := fails || ' | otro profesional vio la historia'; end if;
  e := pg_temp.try(format('select cl_document_get(%L)', doc));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | otro profesional imprimió la receta: ' || e; end if;
  perform pg_temp.as_user(rec);
  d := cl_patient(b, ana);
  if d->'notes' = 'null'::jsonb and d->'info'->>'allergies' = 'Penicilina' and d->'info'->'background' = 'null'::jsonb then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | recepción vio la historia o los antecedentes'; end if;

  -- Cobro con un producto vendido
  perform pg_temp.as_user(dueno);
  insert into products (org_id, company_id, sku, name, unit_price, currency, tax_rate, product_type, track_stock, is_sellable, created_by)
  values (o, co, 'P00001', 'Tensiómetro', 200, 'BOB', 0, 'good', false, true, dueno) returning id into venda;
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select cl_checkout(%L, 100, null, null, null)', a1));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | cambió el precio sin permiso: ' || e; end if;
  d := cl_checkout(a1, null, null, null, jsonb_build_array(jsonb_build_object('product_id', venda, 'qty', 1)));
  ord := (d->>'order_id')::uuid;
  if (d->>'total')::numeric = 350 and (d->>'balance')::numeric = 350 and (select status from cl_appointments where id = a1) = 'done' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | cobro de la consulta: ' || d::text; end if;
  perform pg_temp.as_user(caja);
  e := pg_temp.try(format('select cl_pay(%L, %L, 350, null)', ord, 'cash'));
  if e like '%turno de caja%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | cobró sin turno de caja: ' || e; end if;
  perform open_shift(reg, 0);
  e := pg_temp.try(format('select cl_pay(%L, %L, 400, null)', ord, 'cash'));
  if e like '%excede%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | cobró de más: ' || e; end if;
  w := gen_random_uuid();
  perform cl_pay(ord, 'cash', 350, w);
  perform cl_pay(ord, 'cash', 350, w);
  if _cl_balance(ord) = 0 and (select count(*) from payments where offline_uuid = w) = 1 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | cobro en caja o cobro repetido'; end if;

  -- Avisos: la cita de mañana y el control que toca; contactado sale de la lista
  perform pg_temp.as_user(rec);
  a3 := cl_book(b, null, 'Carla Vaca', '70033344', fisio, fis, null, ((v_today + 1)::timestamp + time '15:00') at time zone v_tz, null);
  if exists (select 1 from jsonb_array_elements(cl_alerts(b)) x where x->>'kind' = 'tomorrow' and (x->>'appointment_id')::uuid = a3) then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | aviso de la cita de mañana'; end if;
  perform cl_alert_done(b, 'tomorrow', (select customer_id from cl_appointments where id = a3), a3);
  if not exists (select 1 from jsonb_array_elements(cl_alerts(b)) x where x->>'kind' = 'tomorrow' and (x->>'appointment_id')::uuid = a3) then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | aviso contactado sigue en la lista'; end if;
  perform pg_temp.as_user(dueno);
  update cl_appointments set starts_at = starts_at - interval '200 days', ends_at = ends_at - interval '200 days' where id = a1;
  perform pg_temp.as_user(rec);
  if exists (select 1 from jsonb_array_elements(cl_alerts(b)) x where x->>'kind' = 'followup' and (x->>'customer_id')::uuid = ana)
     and exists (select 1 from jsonb_array_elements(cl_alerts(b)) x where x->>'kind' = 'inactive' and (x->>'customer_id')::uuid = ana) then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | aviso de control o de paciente que dejó de venir'; end if;

  -- Opcionales apagados para todos los roles hasta que el administrador los activa
  e := pg_temp.try(format('select cl_waitlist_add(%L, %L, null, null, %L, null, %L, %L, %L, null)', b, ana, fisio, v_today + 1, '09:00', '11:00'));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | lista de espera sin activar: ' || e; end if;
  update organizations set role_permissions = coalesce(role_permissions, '{}'::jsonb)
    || jsonb_build_object('reception', coalesce(role_permissions->'reception', '{}'::jsonb)
                            || '{"clinic.waitlist": true, "clinic.intake": true, "clinic.packages": true, "clinic.plans": true, "clinic.claims": true}'::jsonb,
                          'cashier', coalesce(role_permissions->'cashier', '{}'::jsonb) || '{"clinic.packages": true}'::jsonb,
                          'professional', coalesce(role_permissions->'professional', '{}'::jsonb) || '{"clinic.scales": true}'::jsonb)
   where id = o;

  -- Lista de espera: se libera un horario que le sirve
  w := cl_waitlist_add(b, null, 'Elena Soto', '70055566', fisio, null, v_today + 1, '09:00', '11:00', null);
  if not exists (select 1 from jsonb_array_elements(cl_alerts(b)) x where x->>'kind' = 'waitlist') then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | aviso de espera sin horario libre'; end if;
  perform cl_cancel(a2, 'Viaje');
  if exists (select 1 from jsonb_array_elements(cl_alerts(b)) x where x->>'kind' = 'waitlist' and (x->>'waitlist_id')::uuid = w) then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | no avisó a la lista de espera'; end if;
  a4 := cl_book(b, (select customer_id from cl_waitlist where id = w), null, null, fisio, fis, null, tm, null, w);
  if (select status from cl_waitlist where id = w) = 'booked' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | la espera no quedó agendada'; end if;

  -- Ingreso y consentimiento
  e := pg_temp.try(format('select cl_intake_sign(%L, %L, %L, %L, null, %L)', b, beto, 'Beto Rojas', '{}', 'data:image/png;base64,' || repeat('A', 200)));
  if e like '%CL_INTAKE_TEXT%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | firmó sin texto de consentimiento: ' || e; end if;
  perform pg_temp.as_user(dueno);
  update organizations set role_permissions = role_permissions || jsonb_build_object('supervisor', '{"clinic.intake_setup": true, "clinic.plans_setup": true, "clinic.packages_setup": true}'::jsonb) where id = o;
  e := pg_temp.try(format('select cl_intake_setup_save(%L, %L, %L)', b, 'Autorizo', '[]'));
  if e = '' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | el dueño no configuró el ingreso: ' || e; end if;
  perform cl_intake_setup_save(b, 'Autorizo la atención y declaro que lo informado es verdad.',
                               '[{"key":"embarazo","label":"¿Está embarazada?"},{"key":"cirugia","label":"¿Tuvo cirugías?"}]'::jsonb);
  perform pg_temp.as_user(rec);
  perform cl_intake_sign(b, beto, 'Beto Rojas', '{"cirugia": true, "otra": true}'::jsonb, 'Rodilla 2019', 'data:image/png;base64,' || repeat('A', 200));
  d := cl_intake_get(b, beto);
  if (d->>'flag')::boolean and d->'answers' = '{"cirugia": true, "embarazo": false}'::jsonb then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | ingreso firmado: ' || left(coalesce(d::text, '-'), 200); end if;

  -- Paquete de sesiones: se paga y cada sesión se usa al cobrar
  perform pg_temp.as_user(dueno);
  pack := cl_package_save(null, b, '10 sesiones de fisioterapia', fisio, 10, 1000, 120);
  perform pg_temp.as_user(rec);
  d := cl_package_sell(pack, beto, null, null);
  cpk := (d->>'id')::uuid;
  perform pg_temp.as_user(dueno);
  update cl_appointments set starts_at = now() - interval '3 hours', ends_at = now() - interval '150 minutes', status = 'booked',
         cancelled_at = null where id = a2;
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select cl_checkout(%L, null, %L, null, null)', a2, cpk));
  if e like '%CL_PACKAGE_UNPAID%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | usó un paquete sin pagar: ' || e; end if;
  perform pg_temp.as_user(caja);
  perform cl_pay((d->>'order_id')::uuid, 'card', 1000, null);
  perform pg_temp.as_user(rec);
  d := cl_checkout(a2, null, cpk, null, null);
  if (d->>'total')::numeric = 0 and d->'order_id' = 'null'::jsonb and (select sessions_left from cl_client_packages where id = cpk) = 9 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | sesión del paquete: ' || d::text; end if;

  -- Convenio: el seguro cubre su parte y queda pendiente de cobro al seguro
  perform pg_temp.as_user(dueno);
  plan := cl_plan_save(null, b, 'Seguro Vida Plus', 'Vida Plus S.A.', jsonb_build_array(jsonb_build_object('product_id', fisio, 'covered_pct', 70)));
  perform pg_temp.as_user(rec);
  a5 := cl_book(b, beto, null, null, fisio, fis, null, tm + interval '4 hours', null);
  perform pg_temp.as_user(dueno);
  update cl_appointments set starts_at = now() - interval '1 hour', ends_at = now() - interval '15 minutes' where id = a5;
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select cl_checkout(%L, null, null, %L, null)', a5, plan));
  if e like '%CL_PLAN_PATIENT%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | convenio sin afiliar al paciente: ' || e; end if;
  perform cl_patient_plan_save(b, beto, plan, 'AF-778', v_today + 365);
  d := cl_checkout(a5, null, null, plan, null);
  if (d->>'total')::numeric = 36 and (d->>'covered')::numeric = 84
     and (select amount from cl_claims where appointment_id = a5 and status = 'pending') = 84 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | cobro con convenio: ' || d::text; end if;
  perform cl_claim_settle((select id from cl_claims where appointment_id = a5), 'paid', 'TRF-9911');
  if (select status from cl_claims where appointment_id = a5) = 'paid' and jsonb_array_length(cl_claims_list(b, 'pending')) = 0 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | pago del seguro'; end if;

  -- Escalas de evolución
  perform pg_temp.as_user(fis);
  e := pg_temp.try(format('select cl_score_add(%L, %L, %L, %L, 11)', b, beto, a5, 'Dolor'));
  if e like '%CL_SCALE_VALUE%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | escala fuera de 0 a 10: ' || e; end if;
  perform cl_score_add(b, beto, a2, 'Dolor', 8);
  perform cl_score_add(b, beto, a5, 'Dolor', 5);
  d := cl_patient(b, beto);
  if jsonb_array_length(d->'scores') = 2 and (d->>'records')::boolean then oks := oks + 1; else nf := nf + 1; fails := fails || ' | escalas en la ficha'; end if;

  -- Informe y ajustes
  perform pg_temp.as_user(dueno);
  d := cl_report(b, v_today - 1, v_today + 3);
  if (d->'claims'->>'paid')::numeric = 84 and (d->>'packages_sold')::int = 1 and (d->'appointments'->>'done')::int = 2 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | informe: ' || left(d::text, 400); end if;
  e := pg_temp.try(format('select cl_service_remove(%L, %L)', fisio, b));
  if e like '%CL_SERVICE_IN_USE%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | quitó un servicio con citas: ' || e; end if;
  d := cl_setup(b);
  if jsonb_array_length(d->'services') = 2 and jsonb_array_length(d->'templates') = 1 and jsonb_array_length(d->'plans') = 1
     and (select x->>'license' from jsonb_array_elements(d->'staff') x where (x->>'id')::uuid = med) = 'MP-1234' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | ajustes: ' || left(d::text, 300); end if;
  if jsonb_array_length(cl_branches()) = 1 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | sucursales'; end if;
  -- Archivos: ruta propia del paciente
  perform pg_temp.as_user(med);
  e := pg_temp.try(format('select cl_file_add(%L, %L, null, %L, null, %L)', b, ana, 'exam', o || '/' || ana || '/otra-cosa.pdf'));
  if e like '%CL_FILE_PATH%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | archivo fuera de su ruta: ' || e; end if;
  perform cl_file_add(b, ana, null, 'exam', 'Hemograma', o || '/' || ana || '/clinic-hemograma.pdf');
  if can_access_customer_file(o || '/' || ana || '/clinic-hemograma.pdf') then oks := oks + 1; else nf := nf + 1; fails := fails || ' | no puede abrir el archivo'; end if;

  perform set_config('prueba.resultado', format('RESULTADO ok=%s fallas=%s%s', oks, nf, fails), true);
end $test$;
select current_setting('prueba.resultado', true) as resultado;
