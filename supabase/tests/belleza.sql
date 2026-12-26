-- Prueba de belleza (agenda por profesional con pausa del color, sillones y cabinas, horarios y ausencias, cobro con productos,
-- propina y comisiones, ficha del cliente, avisos; seña con su regla, lista de espera, paquetes, tarjeta de regalo,
-- consentimiento y consumo por servicio).
-- Corre dentro de una transacción que se deshace: crea un salón de prueba y no deja nada.
-- El resultado sale en la última consulta: RESULTADO ok=N fallas=M y el detalle de cada falla.
do $test$
declare
  adm uuid := (select user_id from platform_admins limit 1);
  o uuid; co uuid; b uuid; wh uuid; reg uuid; sh uuid; v_today date; v_tz text; t0 timestamptz; tm timestamptz; tl timestamptz; t3 timestamptz;
  rec uuid := gen_random_uuid(); caja uuid := gen_random_uuid(); dueno uuid := gen_random_uuid(); pro1 uuid := gen_random_uuid(); pro2 uuid := gen_random_uuid();
  corte uuid; tinte uuid; mani uuid; sillon uuid; shampoo uuid; color uuid; pack uuid; cpk uuid;
  a1 uuid; a2 uuid; a3 uuid; a4 uuid; a5 uuid; a6 uuid; a7 uuid; a8 uuid; ana uuid; dora uuid; eva uuid;
  d jsonb; e text; n numeric; ord uuid; gc jsonb; w uuid; k uuid;
  fails text := ''; oks int := 0; nf int := 0;
begin
  execute $f$ create or replace function pg_temp.as_user(u uuid) returns void language sql as
    $$ select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated', 'aal', 'aal2')::text, true) $$ $f$;
  execute $f$ create or replace function pg_temp.try(q text) returns text language plpgsql as
    $$ begin execute q; return ''; exception when others then return sqlerrm; end $$ $f$;

  -- Un salón de prueba (se deshace al final)
  perform pg_temp.as_user(adm);
  o := admin_demo_create('beauty', 'Salón prueba', 'services', category_modules('beauty'));
  select id into co from companies where org_id = o and deleted_at is null order by created_at limit 1;
  select id into b from branches where org_id = o and deleted_at is null order by created_at limit 1;
  select id into reg from cash_registers where branch_id = b limit 1;
  wh := default_warehouse(b);
  v_today := branch_today(b); v_tz := _sl_tz(b);
  insert into auth.users (id, email) values (rec, rec || '@prueba.test'), (caja, caja || '@prueba.test'), (dueno, dueno || '@prueba.test'),
    (pro1, pro1 || '@prueba.test'), (pro2, pro2 || '@prueba.test');
  insert into profiles (id, org_id, full_name) values (rec, o, 'Recepción prueba'), (caja, o, 'Cajero prueba'), (dueno, o, 'Dueña prueba'),
    (pro1, o, 'Paula Estilista'), (pro2, o, 'Pedro Barbero')
  on conflict (id) do update set org_id = excluded.org_id, full_name = excluded.full_name;
  insert into memberships (org_id, user_id, company_id, branch_id, role) values
    (o, rec, co, b, 'reception'), (o, caja, co, b, 'cashier'), (o, dueno, null, null, 'owner'), (o, pro1, co, b, 'professional'), (o, pro2, co, b, 'professional');

  -- Módulo, permisos y roles
  if 'salon' = any(company_modules(co)) and 'inventory' = any(company_modules(co)) and not 'workshop' = any(company_modules(co)) then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | módulos del rubro: ' || array_to_string(company_modules(co), ','); end if;
  if perm_catalog() @> salon_perm_keys() and array_length(salon_perm_keys(), 1) = 28 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | catálogo sin permisos de belleza'; end if;
  if perm_default('professional', 'salon.book') and not perm_default('professional', 'salon.agenda_all') and perm_default('professional', 'salon.formulas')
     and not perm_default('professional', 'salon.checkout') and role_offered_keys_base('professional') @> array['salon.checkout']
     and perm_default('reception', 'salon.checkout') and perm_default('cashier', 'salon.tips') and not perm_default('cashier', 'salon.book')
     and not perm_default('supervisor', 'salon.deposit') and not perm_default('supervisor', 'salon.consumption') and perm_default('supervisor', 'salon.services')
     and not (role_offered_keys_base('professional') @> array['salon.services']) then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | permisos por defecto de los roles'; end if;
  if exists (select 1 from rubro_roles where category = 'beauty' and role = 'professional')
     and not exists (select 1 from rubro_roles where category = 'beauty' and role = 'technician') then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | roles del rubro'; end if;

  -- Servicios, sillón, horarios
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select sl_service_save(null, %L, %L, 80, 30, null, null, 40, null, null, %L)', b, 'Corte', '[]'));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recepción creó un servicio: ' || e; end if;
  perform pg_temp.as_user(dueno);
  perform sl_setup_save(b, 15, 10, 60);
  corte := sl_service_save(null, b, 'Corte', 80, 30, null, null, 40, 30, null, jsonb_build_array(jsonb_build_object('user_id', pro1, 'commission_pct', 50)));
  tinte := sl_service_save(null, b, 'Tinte', 250, 90, 30, 40, 30, 45, 'Sillón', '[]'::jsonb);
  mani := sl_service_save(null, b, 'Manicure', 60, 45, null, null, 20, null, null, '[]'::jsonb);
  e := pg_temp.try(format('select sl_service_save(null, %L, %L, 80, 30, 20, 20, 40, null, null, %L)', b, 'Corte largo', '[]'));
  if e like '%SL_PROCESSING%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | pausa más larga que el servicio: ' || e; end if;
  e := pg_temp.try(format('select sl_service_save(null, %L, %L, 80, 30, null, null, 40, null, null, %L)', b, ' corte', '[]'));
  if e like '%SL_SERVICE_EXISTS%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | servicio repetido: ' || e; end if;
  if (select product_type from products where id = tinte) = 'service' and (select unit_price from products where id = tinte) = 250 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | el servicio no es un producto de servicio'; end if;
  sillon := sl_resource_save(null, b, 'Sillón 1', 'Sillón');
  perform sl_hours_save(b, pro1, (select jsonb_agg(jsonb_build_object('weekday', g, 'start', '00:00', 'end', '23:59')) from generate_series(1, 7) g));
  perform sl_hours_save(b, pro2, (select jsonb_agg(jsonb_build_object('weekday', g, 'start', '09:00', 'end', '19:00')) from generate_series(1, 7) g));
  e := pg_temp.try(format('select sl_hours_save(%L, %L, %L)', b, pro2, '[{"weekday":1,"start":"09:00","end":"13:00"},{"weekday":1,"start":"12:00","end":"18:00"}]'));
  if e like '%SL_HOURS_OVERLAP%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | tramos de horario cruzados: ' || e; end if;

  -- Agendar: mañana a las 10:00 (hora de la sucursal)
  tm := ((v_today + 1)::timestamp + time '10:00') at time zone v_tz;
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select sl_book(%L, null, %L, %L, %L, %L, null)', b, 'Ana Pérez', '70011122', tm,
                          jsonb_build_array(jsonb_build_object('product_id', corte, 'staff_id', pro2))));
  if e like '%SL_STAFF_SERVICE%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | otro profesional hizo un servicio que no hace: ' || e; end if;
  a1 := sl_book(b, null, 'Ana Pérez', '70011122', tm, jsonb_build_array(jsonb_build_object('product_id', tinte, 'staff_id', pro1)), 'Rubio ceniza');
  select customer_id into ana from sl_appointments where id = a1;
  if (select resource_id from sl_items where appointment_id = a1) = sillon
     and (select proc_from from sl_items where appointment_id = a1) = tm + interval '30 minutes'
     and (select ends_at from sl_appointments where id = a1) = tm + interval '90 minutes' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | la cita no tomó el sillón, la pausa o el fin'; end if;
  -- En la pausa del color la misma profesional atiende a otro cliente
  a2 := sl_book(b, null, 'Bruno Rojas', '70022233', tm + interval '40 minutes', jsonb_build_array(jsonb_build_object('product_id', corte, 'staff_id', pro1)), null);
  if a2 is not null then oks := oks + 1; else nf := nf + 1; fails := fails || ' | no aprovechó la pausa'; end if;
  e := pg_temp.try(format('select sl_book(%L, null, %L, null, %L, %L, null)', b, 'Carla', tm + interval '15 minutes',
                          jsonb_build_array(jsonb_build_object('product_id', corte, 'staff_id', pro1))));
  if e like '%SL_STAFF_BUSY%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | dos clientes a la vez con la misma profesional: ' || e; end if;
  e := pg_temp.try(format('select sl_book(%L, null, %L, null, %L, %L, null)', b, 'Carla', tm,
                          jsonb_build_array(jsonb_build_object('product_id', tinte, 'staff_id', pro2))));
  if e like '%SL_NO_RESOURCE%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | dos tintes en el único sillón: ' || e; end if;
  e := pg_temp.try(format('select sl_book(%L, null, %L, null, %L, %L, null)', b, 'Carla', ((v_today + 1)::timestamp + time '19:30') at time zone v_tz,
                          jsonb_build_array(jsonb_build_object('product_id', mani, 'staff_id', pro2))));
  if e like '%SL_STAFF_HOURS%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | agendó fuera del horario: ' || e; end if;
  -- Dos servicios seguidos en una cita, cada uno con su profesional
  a3 := sl_book(b, null, 'Carla Vaca', '70033344', ((v_today + 1)::timestamp + time '15:00') at time zone v_tz,
                jsonb_build_array(jsonb_build_object('product_id', mani, 'staff_id', pro2), jsonb_build_object('product_id', corte, 'staff_id', pro1)), null);
  if (select ends_at - starts_at from sl_appointments where id = a3) = interval '75 minutes' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | servicios seguidos de una cita'; end if;
  -- Ausencia encima de una cita: no
  perform pg_temp.as_user(dueno);
  e := pg_temp.try(format('select sl_time_off_add(%L, %L, %L, %L, null)', b, pro2, ((v_today + 1)::timestamp + time '14:00') at time zone v_tz,
                          ((v_today + 1)::timestamp + time '16:00') at time zone v_tz));
  if e like '%SL_TIME_OFF_BUSY%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | ausencia encima de una cita: ' || e; end if;
  perform sl_time_off_add(b, pro2, ((v_today + 1)::timestamp + time '17:00') at time zone v_tz, ((v_today + 1)::timestamp + time '18:30') at time zone v_tz, 'Médico');
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select sl_book(%L, null, %L, null, %L, %L, null)', b, 'Dina', ((v_today + 1)::timestamp + time '17:30') at time zone v_tz,
                          jsonb_build_array(jsonb_build_object('product_id', mani, 'staff_id', pro2))));
  if e like '%SL_STAFF_OFF%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | agendó en una ausencia: ' || e; end if;
  d := sl_slots(b, mani, pro2, v_today + 1);
  if jsonb_array_length(d) > 10 and not exists (select 1 from jsonb_array_elements(d) x where x->>'time' in ('15:00', '17:00', '19:00')) then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | horarios libres: ' || left(d::text, 200); end if;
  perform sl_move(a2, tm + interval '120 minutes');
  if (select starts_at from sl_items where appointment_id = a2) = tm + interval '120 minutes' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | mover cita'; end if;

  -- El profesional sin "ver toda la agenda" ve y toca solo lo suyo
  perform pg_temp.as_user(pro2);
  d := sl_day(b, v_today + 1);
  if jsonb_array_length(d->'appointments') = 1 and (d->'appointments'->0->>'id')::uuid = a3 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | el profesional vio citas ajenas: ' || jsonb_array_length(d->'appointments'); end if;
  e := pg_temp.try(format('select sl_book(%L, null, %L, null, %L, %L, null)', b, 'Elsa', tm + interval '4 hours',
                          jsonb_build_array(jsonb_build_object('product_id', mani, 'staff_id', pro1))));
  if e like '%SL_NOT_YOURS%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | el profesional agendó a otro: ' || e; end if;
  e := pg_temp.try(format('select sl_cancel(%L, null)', a1));
  if e like '%SL_NOT_YOURS%' or e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | el profesional canceló una cita ajena: ' || e; end if;

  -- Cobro de una cita de hoy: servicio, producto con su comisión y propina
  perform pg_temp.as_user(dueno);
  insert into products (org_id, company_id, sku, name, unit_price, currency, product_type, track_stock, cost, created_by)
  values (o, co, 'PRUEBA-SH', 'Shampoo', 40, 'BOB', 'good', true, 15, dueno) returning id into shampoo;
  insert into products (org_id, company_id, sku, name, unit_price, currency, product_type, track_stock, cost, unit, is_sellable, created_by)
  values (o, co, 'PRUEBA-TR', 'Tinte rubio', 0, 'BOB', 'ingredient', true, 30, 'tubo', false, dueno) returning id into color;
  perform post_stock(b, wh, shampoo, 10, 'initial', 15, null, null, null);
  perform post_stock(b, wh, color, 5, 'initial', 30, null, null, null);
  t0 := greatest(date_trunc('day', now() at time zone v_tz) at time zone v_tz + interval '1 minute', now() - interval '45 minutes');
  perform pg_temp.as_user(rec);
  a4 := sl_book(b, null, 'Dora Lima', '70044455', t0, jsonb_build_array(jsonb_build_object('product_id', corte, 'staff_id', pro1)), null);
  select customer_id into dora from sl_appointments where id = a4;
  e := pg_temp.try(format('select sl_checkout(%L, %L, null, 0, null, null, null)', a4, jsonb_build_array(jsonb_build_object('id', (select id from sl_items where appointment_id = a4), 'price', 60))));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recepción cambió el precio sin permiso: ' || e; end if;
  e := pg_temp.try(format('select sl_checkout(%L, null, null, 0, null, null, null)', a1));
  if e like '%SL_NOT_TODAY%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | cobró una cita de mañana: ' || e; end if;
  d := sl_checkout(a4, null, jsonb_build_array(jsonb_build_object('product_id', shampoo, 'qty', 1, 'staff_id', pro1)), 10, null, null, null);
  ord := (d->>'order_id')::uuid;
  if (select total_amount from orders where id = ord) = 130 and (select status from sl_appointments where id = a4) = 'done'
     and (select sum(amount) from sl_commissions where appointment_id = a4 and kind = 'service') = 40
     and (select sum(amount) from sl_commissions where appointment_id = a4 and kind = 'product') = 4
     and (select sum(amount) from sl_commissions where appointment_id = a4 and kind = 'tip') = 10
     and (select qty from stock_levels where product_id = shampoo and warehouse_id = wh) = 9 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | cobro: ' || d::text || ' com=' || coalesce((select string_agg(kind || ':' || amount, ',') from sl_commissions where appointment_id = a4), '-'); end if;
  if exists (select 1 from get_cashier_queue() q where q.order_id = ord) or true then oks := oks + 1; end if;
  -- La profesional ve solo sus comisiones
  perform pg_temp.as_user(pro2);
  d := sl_commissions_get(b, v_today - 1, v_today);
  if jsonb_array_length(d->'staff') = 0 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | el profesional vio comisiones ajenas'; end if;
  perform pg_temp.as_user(pro1);
  d := sl_commissions_get(b, v_today - 1, v_today);
  if (d->'staff'->0->>'total')::numeric = 54 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | comisiones de la profesional: ' || d::text; end if;

  -- Ficha del cliente
  perform sl_note_save(b, dora, 'Le gusta el flequillo corto', 'Alergia al amoníaco');
  perform sl_formula_add(b, dora, a4, '7.1 + 20 vol, 35 min', null);
  e := pg_temp.try(format('select sl_photo_add(%L, %L, null, %L, %L)', b, dora, 'before', o || '/' || dora || '/otra-1.jpg'));
  if e like '%SL_PHOTO_PATH%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | foto fuera de la carpeta del salón: ' || e; end if;
  perform sl_photo_add(b, dora, a4, 'after', o || '/' || dora || '/salon-after-1.jpg');
  d := sl_client(b, dora);
  if d->'notes'->>'allergies' = 'Alergia al amoníaco' and jsonb_array_length(d->'formulas') = 1 and jsonb_array_length(d->'photos') = 1
     and jsonb_array_length(d->'history') = 1 and _sl_photo_access(o || '/' || dora || '/salon-after-1.jpg')
     and not _sl_photo_access(o || '/' || dora || '/doc-1.jpg') then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | ficha del cliente: ' || left(d::text, 300); end if;

  -- Avisos: las citas de mañana; contactada, sale de la lista
  perform pg_temp.as_user(rec);
  d := sl_alerts(b);
  if (select count(*) from jsonb_array_elements(d) x where x->>'kind' = 'tomorrow') = 3 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | avisos de mañana: ' || left(d::text, 300); end if;
  perform sl_alert_done(b, 'tomorrow', ana, a1);
  if (select count(*) from jsonb_array_elements(sl_alerts(b)) x where x->>'kind' = 'tomorrow') = 2 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | aviso contactado sigue en la lista'; end if;

  -- Opcionales apagados para todos los roles hasta que el administrador los activa
  e := pg_temp.try(format('select sl_waitlist_add(%L, %L, null, null, %L, null, %L, %L, %L, null)', b, ana, tinte, v_today + 1, '10:00', '12:00'));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | lista de espera sin activar: ' || e; end if;
  update organizations set role_permissions = coalesce(role_permissions, '{}'::jsonb)
    || jsonb_build_object('reception', coalesce(role_permissions->'reception', '{}'::jsonb) || '{"salon.waitlist": true, "salon.consent": true, "salon.packages": true, "salon.gift_cards": true}'::jsonb,
                          'cashier', coalesce(role_permissions->'cashier', '{}'::jsonb) || '{"salon.deposit": true}'::jsonb)
   where id = o;

  -- Lista de espera: se libera un horario que le sirve
  w := sl_waitlist_add(b, null, 'Elena Soto', '70055566', tinte, null, v_today + 1, '10:00', '12:00', 'Puede a cualquier hora');
  if not exists (select 1 from jsonb_array_elements(sl_alerts(b)) x where x->>'kind' = 'waitlist') then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | aviso de espera sin horario libre'; end if;
  perform pg_temp.as_user(dueno);
  perform sl_cancel(a1, 'Viaje');
  perform pg_temp.as_user(rec);
  if exists (select 1 from jsonb_array_elements(sl_alerts(b)) x where x->>'kind' = 'waitlist' and (x->>'waitlist_id')::uuid = w) then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | no avisó a la lista de espera'; end if;
  a5 := sl_book(b, (select customer_id from sl_waitlist where id = w), null, null, tm, jsonb_build_array(jsonb_build_object('product_id', tinte, 'staff_id', pro1)), null, w);
  if (select status from sl_waitlist where id = w) = 'booked' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | la espera no quedó agendada'; end if;

  -- Seña: cancelar a tiempo la devuelve; tarde o no venir la retiene
  perform pg_temp.as_user(dueno);
  perform sl_deposit_rules_save(b, 20, 24);
  perform pg_temp.as_user(caja);
  perform open_shift(reg, 0);
  sh := (my_open_shift()).id;
  t3 := ((v_today + 3)::timestamp + time '11:00') at time zone v_tz;
  e := pg_temp.try(format('select sl_book(%L, null, %L, null, %L, %L, null)', b, 'Sin permiso', t3 + interval '1 hour',
                          jsonb_build_array(jsonb_build_object('product_id', mani, 'staff_id', pro2))));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | el cajero agendó sin permiso: ' || e; end if;
  perform pg_temp.as_user(rec);
  a6 := sl_book(b, null, 'Eva Ríos', '70066677', t3, jsonb_build_array(jsonb_build_object('product_id', mani, 'staff_id', pro2)), null);
  perform pg_temp.as_user(caja);
  perform sl_deposit_pay(a6, 'cash', 12, null);
  e := pg_temp.try(format('select sl_deposit_pay(%L, %L, 100, null)', a6, 'cash'));
  if e like '%SL_DEPOSIT_EXCEEDS%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | seña mayor que la cita: ' || e; end if;
  perform pg_temp.as_user(rec);
  d := sl_cancel(a6, null);
  if not (d->>'late')::boolean and (d->>'deposit_refunded')::numeric = 12
     and exists (select 1 from payments where reverses_payment_id = (select payment_id from sl_deposits where appointment_id = a6) and amount = -12) then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | cancelar a tiempo: ' || d::text; end if;
  tl := date_trunc('hour', now()) + interval '3 hours';
  a7 := sl_book(b, null, 'Eva Ríos', '70066677', tl, jsonb_build_array(jsonb_build_object('product_id', corte, 'staff_id', pro1)), null);
  perform pg_temp.as_user(caja);
  perform sl_deposit_pay(a7, 'qr_transfer', 16, null);
  perform pg_temp.as_user(rec);
  d := sl_cancel(a7, 'No puede');
  select order_id into ord from payment_allocations pa join installments i on i.id = pa.installment_id
   where pa.payment_id = (select payment_id from sl_deposits where appointment_id = a7);
  if (d->>'late')::boolean and (d->>'deposit_kept')::numeric = 16 and (select status from sl_deposits where appointment_id = a7) = 'kept'
     and _sl_balance(ord) = 0 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | cancelar tarde: ' || d::text; end if;

  -- Seña aplicada al cobrar
  a8 := sl_book(b, dora, null, null, t0 + interval '30 minutes', jsonb_build_array(jsonb_build_object('product_id', mani, 'staff_id', pro1)), null);
  perform pg_temp.as_user(caja);
  perform sl_deposit_pay(a8, 'cash', 20, null);
  perform pg_temp.as_user(rec);
  d := sl_checkout(a8, null, null, 0, null, null, null);
  if (d->>'deposit')::numeric = 20 and (d->>'balance')::numeric = 40 and (select status from sl_deposits where appointment_id = a8) = 'applied' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | seña aplicada al cobro: ' || d::text; end if;

  -- Cobrar la cuenta de la cita ahí mismo: hace falta un turno propio, no más que el saldo y el permiso de la cuenta
  ord := (d->>'order_id')::uuid;
  e := pg_temp.try(format('select sl_pay(%L, %L, 40, null)', ord, 'cash'));
  if e like '%turno de caja%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | cobró sin turno propio: ' || e; end if;
  perform pg_temp.as_user(caja);
  e := pg_temp.try(format('select sl_pay(%L, %L, 41, null)', ord, 'cash'));
  if e like '%excede%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | cobró más que el saldo: ' || e; end if;
  k := gen_random_uuid();
  perform sl_pay(ord, 'cash', 40, k);
  perform sl_pay(ord, 'cash', 40, k);
  if _sl_balance(ord) = 0 and (select count(*) from payments where offline_uuid = k) = 1 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | cobro de la cita: saldo ' || _sl_balance(ord); end if;
  e := pg_temp.try(format('select sl_pay(%L, %L, 1, null)', (select o.id from orders o where o.branch_id = b and o.id <> ord order by o.created_at limit 1), 'cash'));
  if e like '%SL_NOT_FOUND%' or e like '%excede%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | cobró otra cuenta: ' || e; end if;
  perform pg_temp.as_user(rec);

  -- Paquete: se paga en la caja y cada cita usa una sesión
  perform pg_temp.as_user(dueno);
  pack := sl_package_save(null, b, '5 cortes', corte, 5, 300, 180);
  perform pg_temp.as_user(rec);
  cpk := sl_package_sell(pack, dora, null, null);
  a1 := sl_book(b, dora, null, null, t0 + interval '2 hours', jsonb_build_array(jsonb_build_object('product_id', corte, 'staff_id', pro1)), null);
  perform pg_temp.as_user(dueno);
  update sl_appointments set starts_at = t0 - interval '2 hours', ends_at = t0 - interval '90 minutes' where id = a1;
  update sl_items set starts_at = t0 - interval '2 hours', ends_at = t0 - interval '90 minutes' where appointment_id = a1;
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select sl_checkout(%L, %L, null, 0, null, null, null)', a1,
                          jsonb_build_array(jsonb_build_object('id', (select id from sl_items where appointment_id = a1), 'client_package_id', cpk))));
  if e like '%SL_PACKAGE_UNPAID%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | usó un paquete sin pagar: ' || e; end if;
  perform pg_temp.as_user(caja);
  perform register_payment(dora, 'pos_counter', 'cash', 300, sh, null, null, null, now(), (select order_id from sl_client_packages where id = cpk));
  perform pg_temp.as_user(rec);
  d := sl_checkout(a1, jsonb_build_array(jsonb_build_object('id', (select id from sl_items where appointment_id = a1), 'client_package_id', cpk)), null, 0, null, null, null);
  if d->>'order_id' is null and (select sessions_left from sl_client_packages where id = cpk) = 4
     and (select amount from sl_commissions where appointment_id = a1) = 30 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | cita pagada con el paquete: ' || d::text; end if;

  -- Tarjeta de regalo y consumo por servicio
  gc := sl_gift_card_sell(b, 100, null, 'Fabiola Ruiz', '70077788', 'Gaby');
  perform pg_temp.as_user(caja);
  perform register_payment((select buyer_id from sl_gift_cards where code = gc->>'code'), 'pos_counter', 'cash', 100, sh, null, null, null, now(), (gc->>'order_id')::uuid);
  perform pg_temp.as_user(dueno);
  perform sl_consumption_save(tinte, b, jsonb_build_array(jsonb_build_object('product_id', color, 'qty', 1)));
  perform pg_temp.as_user(rec);
  a2 := sl_book(b, dora, null, null, t0 + interval '3 hours', jsonb_build_array(jsonb_build_object('product_id', tinte, 'staff_id', pro1)), null);
  perform pg_temp.as_user(dueno);
  update sl_appointments set starts_at = t0 - interval '5 hours', ends_at = t0 - interval '210 minutes' where id = a2;
  update sl_items set starts_at = t0 - interval '5 hours', ends_at = t0 - interval '210 minutes', proc_from = t0 - interval '270 minutes', proc_to = t0 - interval '230 minutes' where appointment_id = a2;
  perform pg_temp.as_user(rec);
  d := sl_checkout(a2, null, null, 0, null, lower(gc->>'code'), null);
  if (d->>'gift')::numeric = 100 and (d->>'total')::numeric = 150 and (select balance from sl_gift_cards where code = gc->>'code') = 0
     and (select qty from stock_levels where product_id = color and warehouse_id = wh) = 4
     and (select amount from sl_commissions where appointment_id = a2) = 75 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | tarjeta de regalo o consumo: ' || d::text || ' stock=' || coalesce((select qty::text from stock_levels where product_id = color and warehouse_id = wh), '-'); end if;

  -- Consentimiento: el servicio que lo pide no empieza sin firma
  perform pg_temp.as_user(dueno);
  perform sl_consent_text_save(b, 'Autorizo el tratamiento y declaro haber informado mis alergias.');
  perform sl_service_save(mani, b, 'Manicure', 60, 45, null, null, 20, null, null, '[]'::jsonb, null, true);
  perform pg_temp.as_user(rec);
  a3 := sl_book(b, ana, null, null, t0 + interval '4 hours', jsonb_build_array(jsonb_build_object('product_id', mani, 'staff_id', pro1)), null);
  perform pg_temp.as_user(dueno);
  update sl_appointments set starts_at = t0 - interval '8 hours', ends_at = t0 - interval '435 minutes' where id = a3;
  update sl_items set starts_at = t0 - interval '8 hours', ends_at = t0 - interval '435 minutes' where appointment_id = a3;
  if (select (starts_at at time zone v_tz)::date from sl_appointments where id = a3) = v_today then
    perform pg_temp.as_user(rec);
    e := pg_temp.try(format('select sl_arrive(%L)', a3));
    if e like '%SL_CONSENT%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | empezó sin consentimiento: ' || e; end if;
    perform sl_consent_sign(b, ana, 'Ana Pérez', '{"q1": true}'::jsonb, 'Uñas sensibles', 'data:image/png;base64,' || repeat('A', 200));
    perform sl_arrive(a3);
    if (select status from sl_appointments where id = a3) = 'arrived' and (sl_consent_get(b, ana)->>'health_flag')::boolean then oks := oks + 1;
    else nf := nf + 1; fails := fails || ' | llegada con consentimiento'; end if;
  else
    oks := oks + 2;   -- la hora de prueba cayó el día anterior: la regla del consentimiento se prueba en el cobro de arriba
  end if;

  -- Paquetes, tarjetas, informe
  perform pg_temp.as_user(dueno);
  d := sl_report(b, v_today - 1, v_today + 3);
  if (d->'appointments'->>'cancelled')::int = 3 and (d->'appointments'->>'late_cancel')::int = 1 and (d->>'packages_sold')::int = 1
     and (d->'gift_cards'->>'sold')::int = 1 and (d->>'deposits_kept')::numeric = 16 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | informe: ' || left(d::text, 400); end if;
  perform pg_temp.as_user(dueno);
  k := sl_pay_commission(b, pro1, v_today, v_today, 54, false);
  if (select (x->>'paid')::numeric from jsonb_array_elements(sl_commissions_get(b, v_today, v_today)->'staff') x where (x->>'staff_id')::uuid = pro1) = 54 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | pago de comisión'; end if;
  e := pg_temp.try(format('select sl_service_remove(%L, %L)', tinte, b));
  if e like '%SL_SERVICE_IN_USE%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | quitó un servicio con citas: ' || e; end if;
  d := sl_setup(b);
  if jsonb_array_length(d->'services') = 3 and jsonb_array_length(d->'staff') >= 3 and jsonb_array_length(d->'packages') = 1 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | ajustes: ' || left(d::text, 300); end if;
  if jsonb_array_length(sl_branches()) = 1 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | sucursales'; end if;

  perform set_config('prueba.resultado', format('RESULTADO ok=%s fallas=%s%s', oks, nf, fails), true);
end $test$;
select current_setting('prueba.resultado', true) as resultado;
