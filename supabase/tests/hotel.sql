-- ============================================================================================
-- PRUEBAS DEL HOTEL
--   habitaciones y tarifas, reservas sin doble ocupación, anticipo en caja, check-in con ficha del huésped,
--   cuenta de la habitación (productos que se pueden cargar, consumos, pedidos cargados, check-out y cobro del saldo), cancelación con devolución,
--   limpieza por estados, informe (ocupación, ADR, RevPAR) y registro de extranjeros.
-- Corre todo dentro de una transacción (begin … rollback): no deja datos.
-- Usa el hotel de demostración y crea personas de prueba (recepción, cajero, mesero y dueño) que se borran al final.
-- Resultado: una fila "RESULTADO ok=N fallas=M" con la lista de fallas.
-- ============================================================================================
begin;
do $test$
declare
  adm uuid := (select user_id from platform_admins limit 1);
  o uuid; co uuid; b uuid; cur char(3);
  rec uuid := gen_random_uuid(); caja uuid := gen_random_uuid(); mesero uuid := gen_random_uuid(); dueno uuid := gen_random_uuid();
  reg uuid; tp uuid; room uuid; room2 uuid; st uuid; st2 uuid; st3 uuid; ord uuid; it uuid; pay uuid; d jsonb; e text; v_today date; n numeric; v_cust uuid;
  fails text := ''; oks int := 0; nf int := 0;
begin
  execute $f$ create or replace function pg_temp.as_user(u uuid) returns void language sql as
    $$ select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true) $$ $f$;
  execute $f$ create or replace function pg_temp.try(q text) returns text language plpgsql as
    $$ begin execute q; return ''; exception when others then return sqlerrm; end $$ $f$;

  perform pg_temp.as_user(adm);
  select id into o from organizations where is_demo and demo_niche = 'lodging' and deleted_at is null;
  select id, base_currency into co, cur from companies where org_id = o and deleted_at is null order by created_at limit 1;
  select id into b from branches where org_id = o and deleted_at is null order by created_at limit 1;
  v_today := branch_today(b);
  insert into auth.users (id, email) values (rec, rec || '@prueba.test'), (caja, caja || '@prueba.test'), (mesero, mesero || '@prueba.test'), (dueno, dueno || '@prueba.test');
  insert into profiles (id, org_id, full_name) values (rec, o, 'Recepción prueba'), (caja, o, 'Cajero prueba'), (mesero, o, 'Mesero prueba'), (dueno, o, 'Dueño prueba')
    on conflict (id) do update set org_id = excluded.org_id;
  insert into memberships (org_id, user_id, company_id, branch_id, role) values
    (o, rec, co, b, 'reception'), (o, caja, co, b, 'cashier'), (o, mesero, co, b, 'waiter'), (o, dueno, null, null, 'owner');

  -- ---------- 1. Módulo y permisos ----------
  if 'lodging' = any(company_modules(co)) then oks := oks + 1; else nf := nf + 1; fails := fails || ' | la empresa hotel no tiene el módulo de hotel'; end if;
  if perm_catalog() @> hotel_perm_keys() and array_length(hotel_perm_keys(), 1) = 14 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | catálogo sin permisos del hotel'; end if;
  if role_offered_keys_base('housekeeping') @> array['hotel.housekeeping', 'hotel.inspect', 'hotel.out_of_service']
     and not (role_offered_keys_base('housekeeping') @> array['hotel.reserve'])
     and perm_default('housekeeping', 'hotel.housekeeping') and not perm_default('housekeeping', 'hotel.inspect')
     and not perm_default('housekeeping', 'hotel.checkout') and not perm_default('housekeeping', 'hotel.reserve') then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | permisos de la camarera de pisos'; end if;
  if perm_default('waiter', 'hotel.charge') and not perm_default('waiter', 'hotel.charge_remove')
     and perm_default('reception', 'hotel.checkin') and not perm_default('reception', 'hotel.rate') and not perm_default('reception', 'hotel.cancel')
     and perm_default('cashier', 'hotel.deposit') and not perm_default('cashier', 'hotel.reserve') then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | permisos por defecto de recepción, cajero o mesero'; end if;
  if exists (select 1 from rubro_roles where category = 'lodging' and role = 'housekeeping') then oks := oks + 1; else nf := nf + 1; fails := fails || ' | hotel sin rol camarera de pisos'; end if;

  -- ---------- 2. Habitaciones y tarifas ----------
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select hotel_room_type_save(null, %L, %L, 2, 300)', b, 'Doble'));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recepción creó un tipo de habitación: ' || e; end if;
  perform pg_temp.as_user(dueno);
  tp := hotel_room_type_save(null, b, 'Doble prueba', 2, 300);
  room := hotel_room_save(null, b, tp, '101', '1');
  room2 := hotel_room_save(null, b, tp, '102', '1');
  e := pg_temp.try(format('select hotel_room_save(null, %L, %L, %L, null)', b, tp, '101'));
  if e like '%ROOM_EXISTS%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | número de habitación repetido: ' || e; end if;

  -- ---------- 3. Reservas sin doble ocupación ----------
  perform pg_temp.as_user(rec);
  st := hotel_reserve(b, room, v_today, v_today + 2, 'Lucía Gómez', '70011122', 2, 0, 'phone');
  if (select rate from hotel_stays where id = st) = 300 and (select status from orders where id = (select order_id from hotel_stays where id = st)) = 'draft' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | reserva sin tarifa o sin cuenta abierta'; end if;
  e := pg_temp.try(format('select hotel_reserve(%L, %L, %L, %L, %L, null)', b, room, v_today + 1, v_today + 3, 'Otro'));
  if e like '%ROOM_TAKEN%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | doble reserva de la misma habitación: ' || e; end if;
  st2 := hotel_reserve(b, room, v_today + 2, v_today + 4, 'Pedro Ríos', null);  -- llega el día que sale la otra: válido
  if st2 is not null then oks := oks + 1; else nf := nf + 1; fails := fails || ' | no permitió llegada el día de salida'; end if;
  e := pg_temp.try(format('select hotel_reserve(%L, %L, %L, %L, %L, null, 1, 0, %L, null, 150)', b, room2, v_today + 5, v_today + 6, 'Tarifa baja', 'phone'));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recepción cambió la tarifa sin permiso: ' || e; end if;
  st3 := hotel_reserve(b, room2, v_today + 5, v_today + 7, 'Ana Cancela', '70099988');

  -- ---------- 4. Anticipo en caja ----------
  perform pg_temp.as_user(dueno);
  insert into cash_registers (org_id, company_id, branch_id, name) values (o, co, b, 'Caja hotel prueba') returning id into reg;
  perform pg_temp.as_user(caja);
  perform open_shift(reg, 0);
  pay := hotel_deposit(st, 'cash', 100, null);
  perform hotel_deposit(st3, 'qr_transfer', 60, null);
  if hotel_deposit_total(st) = 100 and (select origin_type::text from payments where id = pay) = 'pos_counter' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | anticipo no registrado en caja'; end if;

  -- ---------- 5. Check-in con ficha ----------
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select hotel_checkin(%L, %L)', st, '[{"full_name":"Lucía Gómez","doc_type":"passport"}]'));
  if e like '%GUEST_INCOMPLETE%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | ficha incompleta aceptada: ' || e; end if;
  e := pg_temp.try(format('select hotel_checkin(%L, %L)', st2, '[{"full_name":"Pedro Ríos","doc_type":"ci","doc_number":"123","nationality":"BO"}]'));
  if e like '%STAY_NOT_TODAY%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | check-in antes de la fecha: ' || e; end if;
  perform hotel_checkin(st, '[{"full_name":"Lucía Gómez","doc_type":"passport","doc_number":"AAB123","nationality":"ar","origin":"Buenos Aires"},{"full_name":"Juan Gómez","doc_type":"ci","doc_number":"4455","nationality":"BO"}]');
  if (select status from hotel_stays where id = st) = 'in_house' and (select count(*) from hotel_guests where stay_id = st) = 2 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | check-in no quedó en casa con sus huéspedes'; end if;

  -- ---------- 6. Cuenta de la habitación ----------
  it := hotel_add_charge(st, null, 'Minibar', 2, 25);
  -- Lista de productos que se pueden cargar a la habitación: la misma regla que valida el cargo
  d := hotel_charge_products(st);
  if jsonb_typeof(d) = 'array' and not exists (select 1 from jsonb_array_elements(d) x join products p on p.id = (x->>'id')::uuid
                                                 where not _hotel_chargeable(p, co)) then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | productos para cargar: ' || coalesce(d::text, 'null'); end if;
  perform pg_temp.as_user(dueno);
  insert into orders (org_id, company_id, branch_id, customer_id, vendor_id, payment_condition, currency, order_type, status)
  values (o, co, b, walk_in_customer(b), mesero, 'cash', cur, 'takeaway', 'draft') returning id into ord;
  insert into order_items (org_id, order_id, description, qty, unit_price, tax_rate, item_kind) values (o, ord, 'Cena prueba', 1, 80, 0, 'service');
  update orders set status = 'confirmed' where id = ord;
  perform pg_temp.as_user(mesero);
  d := hotel_chargeable_orders(b);
  if d @> jsonb_build_array(jsonb_build_object('id', ord)) then oks := oks + 1; else nf := nf + 1; fails := fails || ' | pedido del restaurante no aparece para cargar: ' || d::text; end if;
  perform hotel_charge_order(st, ord);
  e := pg_temp.try(format('select hotel_uncharge_order(%L, %L)', st, ord));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | mesero quitó un cargo sin permiso: ' || e; end if;
  perform pg_temp.as_user(caja);
  if not exists (select 1 from get_cashier_queue() q where q.order_id = ord) then oks := oks + 1; else nf := nf + 1; fails := fails || ' | la caja cobraría aparte un pedido cargado a la habitación'; end if;

  -- ---------- 7. Check-out y cobro del saldo ----------
  perform pg_temp.as_user(rec);
  perform hotel_checkout(st);
  -- alojamiento 1 noche × 300 + minibar 50 = 350; menos anticipo 100 = 250; más la cena 80 = 330
  n := hotel_folio_balance(st);
  if n = 330 and (select status from hotel_stays where id = st) = 'checked_out' and (select hk_status from hotel_rooms where id = room) = 'dirty'
     and (select departure from hotel_stays where id = st) = v_today + 1 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | check-out: saldo ' || n || ' estado ' || (select status from hotel_stays where id = st) || ' limpieza ' || (select hk_status from hotel_rooms where id = room); end if;
  perform pg_temp.as_user(caja);
  if not exists (select 1 from get_cashier_queue() q where q.order_id = (select order_id from hotel_stays where id = st)) then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | la cuenta de la habitación aparece en la cola de caja'; end if;
  e := pg_temp.try(format('select hotel_folio_pay(%L, %L, 400, null)', st, 'cash'));
  if e like '%excede%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | cobró de más: ' || e; end if;
  perform hotel_folio_pay(st, 'cash', 200, null);
  perform hotel_folio_pay(st, 'card', 130, null);
  if hotel_folio_balance(st) = 0 and (select balance from get_cashier_queue() where order_id = ord) is null
     and (select sum(installment_paid(i.id)) from installments i where i.order_id = ord) = 80 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | saldo final ' || hotel_folio_balance(st); end if;

  -- ---------- 8. Limpieza ----------
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select hotel_room_status(%L, %L)', room, 'inspected'));
  if e like '%PERM_DENIED%' or e like '%ROOM_NOT_CLEAN%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recepción revisó sin permiso: ' || e; end if;
  perform hotel_room_status(room, 'clean');
  perform pg_temp.as_user(dueno);
  perform hotel_room_status(room, 'inspected');
  e := pg_temp.try(format('select hotel_room_status(%L, %L)', room2, 'out_of_service'));
  if e like '%ROOM_OOS_NOTE%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | fuera de servicio sin motivo: ' || e; end if;
  if (select hk_status from hotel_rooms where id = room) = 'inspected' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | habitación no quedó revisada'; end if;

  -- ---------- 9. Cancelación con devolución del anticipo ----------
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select hotel_cancel(%L, false, false, %L)', st3, 'Cambio de planes'));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recepción canceló sin permiso: ' || e; end if;
  perform pg_temp.as_user(dueno);
  perform hotel_cancel(st3, false, false, 'Cambio de planes');
  if hotel_deposit_total(st3) = 0 and (select status from hotel_stays where id = st3) = 'cancelled'
     and (select status from orders where id = (select order_id from hotel_stays where id = st3)) = 'cancelled'
     and exists (select 1 from payments where amount = -60 and reverses_payment_id is not null and customer_id = (select customer_id from hotel_stays where id = st3)) then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | cancelación no devolvió el anticipo'; end if;

  -- ---------- 10. Informe y registro de extranjeros ----------
  d := hotel_report(b, v_today, v_today);
  if (d->>'sold')::numeric = 1 and (d->>'revenue')::numeric = 300 and (d->>'foreign')::int = 1 and (d->>'cancelled')::int = 0 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | informe: ' || d::text; end if;
  d := hotel_guest_register(b, v_today, v_today, true);
  if jsonb_array_length(d) = 1 and d->0->>'nationality' = 'AR' and d->0->>'room' = '101' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | registro de extranjeros: ' || d::text; end if;
  perform pg_temp.as_user(mesero);
  e := pg_temp.try(format('select hotel_guest_register(%L, %L, %L, true)', b, v_today, v_today));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | mesero vio el registro de huéspedes: ' || e; end if;
  d := hotel_stay_detail(st);
  if (d->>'balance')::numeric = 0 and jsonb_array_length(d->'orders') = 1 and jsonb_array_length(d->'guests') = 2 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | ficha de la estadía: ' || d::text; end if;

  raise exception 'RESULTADO ok=% fallas=% %', oks, nf, fails;
end $test$;
rollback;
