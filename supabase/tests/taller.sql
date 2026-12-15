-- ============================================================================================
-- PRUEBAS DEL TALLER
--   fase 1: flujo de la orden, permisos por acción, cliente y vehículo reutilizables
--   fase 2: checklist, historial de estados, adelanto, repuestos, garantía, citas, recordatorios, reportes y enlace del cliente
--   fase 3: firma opcional al recibir, paquetes, inspección, reloj, repuestos al inventario, crédito, comisiones, encuesta y pantalla
-- Corre todo dentro de una transacción (begin … rollback): no deja datos.
-- Usa el taller de demostración y crea personas de prueba (almacén, asesor, dos técnicos, cajero y gerente) que se borran al final.
-- Resultado: una fila "RESULTADO ok=N fallas=M" con la lista de fallas.
-- ============================================================================================
begin;
do $test$
declare
  adm uuid := (select user_id from platform_admins limit 1);
  o uuid; co uuid; b uuid; asesor uuid := gen_random_uuid(); tec uuid := gen_random_uuid(); caja uuid := gen_random_uuid(); tec2 uuid := gen_random_uuid(); sup uuid := gen_random_uuid();
  prod uuid; wo uuid; wo2 uuid; wo3 uuid; wo4 uuid; ln uuid; ln2 uuid; d jsonb; e text; v_asset uuid; v_cust uuid; shift uuid; reg uuid; p jsonb;
  adv uuid; pr uuid; ap uuid; tok uuid; wo5 uuid; pk uuid; ins uuid; alm uuid := gen_random_uuid(); n int; scr text;
  fails text := ''; oks int := 0; nf int := 0;
begin
  execute $f$ create or replace function pg_temp.as_user(u uuid) returns void language sql as
    $$ select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true) $$ $f$;
  execute $f$ create or replace function pg_temp.try(q text) returns text language plpgsql as
    $$ begin execute q; return ''; exception when others then return sqlerrm; end $$ $f$;

  -- ---------- taller de demostración y personal ----------
  perform pg_temp.as_user(adm);
  if not exists (select 1 from organizations where is_demo and demo_niche = 'mechanic' and deleted_at is null) then
    perform admin_demo_create('mechanic', 'Taller mecánico', 'services', array['workshop', 'inventory', 'purchasing']);
  end if;
  select id into o from organizations where is_demo and demo_niche = 'mechanic' and deleted_at is null;
  select id into co from companies where org_id = o and deleted_at is null order by created_at limit 1;
  select id into b from branches where org_id = o and deleted_at is null order by created_at limit 1;
  insert into auth.users (id, email) values (alm, alm || '@prueba.test'), (asesor, asesor || '@prueba.test'), (tec, tec || '@prueba.test'), (caja, caja || '@prueba.test'), (tec2, tec2 || '@prueba.test'), (sup, sup || '@prueba.test');
  insert into profiles (id, org_id, full_name) values (alm, o, 'Almacén prueba'), (asesor, o, 'Asesor prueba'), (tec, o, 'Técnico prueba'), (caja, o, 'Cajero prueba'), (tec2, o, 'Técnico 2 prueba'), (sup, o, 'Gerente prueba')
    on conflict (id) do update set org_id = excluded.org_id;
  insert into memberships (org_id, user_id, company_id, branch_id, role) values
    (o, alm, co, b, 'storekeeper'), (o, asesor, co, b, 'reception'), (o, tec, co, b, 'technician'), (o, caja, co, b, 'cashier'), (o, tec2, co, b, 'technician'), (o, sup, co, b, 'manager');
  insert into products (org_id, company_id, sku, name, unit_price, currency) values (o, co, 'PRUEBA-FILTRO', 'Filtro de aceite (prueba)', 50, (select base_currency from companies where id = co)) returning id into prod;

  -- ---------- 1. Permisos por defecto ----------
  perform pg_temp.as_user(asesor); p := wo_my_perms(b);
  if (p->>'create')::boolean and (p->>'quote')::boolean and (p->>'invoice')::boolean and (p->>'deliver')::boolean
     and not (p->>'price')::boolean and not (p->>'cancel')::boolean and not (p->>'deliver_unpaid')::boolean then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | asesor permisos por defecto: ' || p::text; end if;
  perform pg_temp.as_user(tec); p := wo_my_perms(b);
  if (p->>'diagnose')::boolean and (p->>'progress')::boolean and not (p->>'create')::boolean and not (p->>'view_all')::boolean
     and not (p->>'invoice')::boolean and not (p->>'remove_line')::boolean then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | técnico permisos por defecto: ' || p::text; end if;
  perform pg_temp.as_user(caja); p := wo_my_perms(b);
  if (p->>'invoice')::boolean and (p->>'deliver')::boolean and not (p->>'create')::boolean then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | cajero permisos por defecto: ' || p::text; end if;

  -- ---------- 2. Recepción: cliente y vehículo nuevos, kilometraje ----------
  perform pg_temp.as_user(tec);
  e := pg_temp.try(format('select wo_create(%L, null, %L, null, null, %L, null, null, null, null, null, null, %L)', b, 'X', 'vehicle', 'falla'));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | técnico pudo crear orden: ' || e; end if;
  perform pg_temp.as_user(asesor);
  wo := wo_create(b, null, 'Juan Pérez', '70000001', null, 'vehicle', 'Toyota', 'Hilux', 'abc 123', 2018, 'Blanco', 85000, 'Ruido al frenar', tec, null);
  select asset_id into v_asset from work_orders where id = wo;
  perform wo_file_add(wo, 'signature', o || '/' || b || '/wo/firma.png');
  if (select identifier from assets where id = v_asset) = 'ABC123' and (select odometer from work_orders where id = wo) = 85000 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | placa o kilometraje mal guardados'; end if;

  -- ---------- 3. Búsqueda y reutilización ----------
  d := wo_lookup(b, 'abc1');
  if jsonb_array_length(d) = 1 and d->0->'assets'->0->>'id' = v_asset::text then oks := oks + 1; else nf := nf + 1; fails := fails || ' | búsqueda por placa: ' || d::text; end if;
  d := wo_lookup(b, '70000001');
  if jsonb_array_length(d) = 1 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | búsqueda por teléfono: ' || d::text; end if;
  select customer_id into v_cust from assets where id = v_asset;
  wo2 := wo_create(b, null, 'Otro Dueño', null, null, 'vehicle', null, null, 'ABC 123', null, null, 90000, 'Cambio de aceite', null, null);
  if (select asset_id from work_orders where id = wo2) = v_asset then oks := oks + 1; else nf := nf + 1; fails := fails || ' | misma placa creó otro vehículo'; end if;

  -- ---------- 4. El técnico solo ve sus órdenes ----------
  perform pg_temp.as_user(tec2);
  e := pg_temp.try(format('select wo_detail(%L)', wo));
  if e like '%Sin permiso%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | técnico 2 vio una orden ajena: ' || e; end if;
  if jsonb_array_length(workshop_board(b)->'orders') = 0 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | técnico 2 ve órdenes ajenas en la lista'; end if;

  -- ---------- 5. Diagnóstico, líneas y precios ----------
  perform pg_temp.as_user(tec);
  perform wo_set_diagnosis(wo, 'Pastillas gastadas');
  if (select status from work_orders where id = wo) = 'diagnosing' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | diagnóstico no pasó a Diagnóstico'; end if;
  perform wo_add_line(wo, prod, null, 2, null);
  perform wo_add_line(wo, null, 'Cambio de pastillas', 1, 120);
  e := pg_temp.try(format('select wo_add_line(%L, %L, null, 1, 10)', wo, prod));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | técnico cambió el precio de lista: ' || e; end if;
  select id into ln from order_items where order_id = (select order_id from work_orders where id = wo) and item_kind = 'labor';
  e := pg_temp.try(format('select wo_remove_line(%L)', ln));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | técnico quitó una línea: ' || e; end if;

  -- ---------- 6. Sin aprobación no se repara ----------
  e := pg_temp.try(format('select wo_set_status(%L, %L)', wo, 'in_progress'));
  if e like '%WO_NOT_APPROVED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | se reparó sin aprobación: ' || e; end if;

  -- ---------- 7. Proforma y aprobación parcial ----------
  perform pg_temp.as_user(asesor);
  perform wo_quote_sent(wo);
  if (select status from work_orders where id = wo) = 'waiting_approval' and (select quote_sent_at from work_orders where id = wo) is not null then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | proforma no quedó esperando aprobación'; end if;
  perform wo_add_line(wo, null, 'Lavado de motor', 1, 40);
  select id into ln2 from order_items where order_id = (select order_id from work_orders where id = wo) and description = 'Lavado de motor';
  perform wo_approve(wo, array[ln2], 'Aprobó por WhatsApp', false);
  if (select status from work_orders where id = wo) = 'in_progress' and (select approved_by from work_orders where id = wo) = asesor
     and not exists (select 1 from order_items where id = ln2)
     and (select approval_note from work_orders where id = wo) like '%No aprobó: Lavado de motor%' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | aprobación parcial'; end if;

  -- ---------- 8. Facturar solo terminado ----------
  e := pg_temp.try(format('select wo_invoice(%L)', wo));
  if e like '%WO_NOT_DONE%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | se facturó sin terminar: ' || e; end if;
  perform pg_temp.as_user(tec);
  perform wo_set_status(wo, 'done');
  perform pg_temp.as_user(asesor);
  e := pg_temp.try(format('select wo_part_request(%L, null, %L, 1, null)', wo, 'Rótula'));
  if e like '%WO_BAD_STEP%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | se pidió repuesto con la orden terminada: ' || e; end if;
  perform wo_invoice(wo);
  if (select o2.status from orders o2 join work_orders w on w.order_id = o2.id where w.id = wo) = 'confirmed' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | no quedó facturada'; end if;

  -- ---------- 9. Facturada: no se cancela ni vuelve a reparación (gerente: tiene todos los permisos) ----------
  perform pg_temp.as_user(sup);
  e := pg_temp.try(format('select wo_cancel(%L)', wo));
  if e like '%facturada%' or e like '%WO_BAD_STEP%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | se canceló una orden facturada: ' || e; end if;
  e := pg_temp.try(format('select wo_set_status(%L, %L)', wo, 'in_progress'));
  if e like '%WO_BAD_STEP%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | facturada volvió a reparación: ' || e; end if;

  -- ---------- 10. Entrega solo pagada ----------
  perform pg_temp.as_user(asesor);
  e := pg_temp.try(format('select wo_deliver(%L, 85010, 30)', wo));
  if e like '%WO_UNPAID%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | se entregó sin pagar: ' || e; end if;

  -- ---------- 11. La caja la ve en su cola con el vehículo, cobra y entrega ----------
  perform pg_temp.as_user(caja);
  if workshop_board(b)->'orders' @> jsonb_build_array(jsonb_build_object('id', wo)) then oks := oks + 1; else nf := nf + 1; fails := fails || ' | cajero no ve la orden terminada'; end if;
  -- Caja propia de la prueba: no depende de si el demo tiene una caja abierta
  insert into cash_registers (org_id, company_id, branch_id, name) values (o, co, b, 'Caja prueba') returning id into reg;
  perform open_shift(reg, 0);
  if exists (select 1 from get_cashier_queue() q where q.order_id = (select order_id from work_orders where id = wo) and q.detail like '%ABC123%') then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | la orden no aparece en la cola de caja con su vehículo'; end if;
  select id into shift from register_shifts where cashier_id = caja and status = 'open';
  perform register_payment(p_customer => v_cust, p_origin => 'pos_counter', p_method => 'cash',
    p_amount => (select total_amount from orders o2 join work_orders w on w.order_id = o2.id where w.id = wo), p_shift => shift,
    p_offline_uuid => gen_random_uuid(), p_order => (select order_id from work_orders where id = wo));
  perform wo_deliver(wo, 85010, 30);
  if (select status from work_orders where id = wo) = 'delivered' and (select odometer_out from work_orders where id = wo) = 85010
     and (select warranty_days from work_orders where id = wo) = 30 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | entrega con kilometraje y garantía'; end if;

  -- ---------- 12. Historial del vehículo ----------
  perform pg_temp.as_user(asesor);
  if jsonb_array_length(wo_asset_history(v_asset)) = 2 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | historial del vehículo'; end if;

  -- ---------- 13. Cancelar: sin permiso no; con permiso sí, y anula la venta en borrador ----------
  e := pg_temp.try(format('select wo_cancel(%L)', wo2));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | asesor canceló sin permiso: ' || e; end if;
  perform pg_temp.as_user(sup);
  perform wo_cancel(wo2);
  if (select status from work_orders where id = wo2) = 'cancelled'
     and (select o2.status from orders o2 join work_orders w on w.order_id = o2.id where w.id = wo2) = 'cancelled' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | cancelar'; end if;


  -- ================= FASE 2 =================
  -- ---------- 14. Permisos nuevos por defecto ----------
  perform pg_temp.as_user(asesor); p := wo_my_perms(b);
  if (p->>'parts_order')::boolean and (p->>'warranty')::boolean and (p->>'appointments')::boolean and (p->>'reminders')::boolean
     and not (p->>'advance')::boolean and not (p->>'reports')::boolean then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | asesor permisos fase 2: ' || p::text; end if;
  if not ('workshop.advance' = any(role_offered_keys_base('reception'))) and 'workshop.advance' = any(role_offered_keys_base('cashier')) then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | adelanto ofrecido a quien no abre caja'; end if;
  perform pg_temp.as_user(sup); p := wo_my_perms(b);
  if (p->>'reports')::boolean then oks := oks + 1; else nf := nf + 1; fails := fails || ' | gerente sin reportes'; end if;

  -- ---------- 15. Cita: se agenda y al llegar se convierte en orden con checklist ----------
  perform pg_temp.as_user(asesor);
  ap := wo_appointment_save(null, b, v_cust, v_asset, 'Juan Pérez', '70000001', 'Toyota Hilux ABC123', now() + interval '1 hour', 'Revisión de frenos');
  if jsonb_array_length(wo_appointments(b, current_date - 1, current_date + 2)) >= 1 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | la cita no aparece en la agenda'; end if;
  wo3 := wo_create(b, v_cust, null, null, v_asset, 'vehicle', null, null, null, null, null, 86000, 'Vibra el volante', tec, null,
                   '{"fuel":"1/2","spare":true,"jack":false}'::jsonb, 'Radio, tapetes', null, null, ap);
  if (select checklist->>'fuel' from work_orders where id = wo3) = '1/2' and (select accessories from work_orders where id = wo3) = 'Radio, tapetes'
     and (select status from workshop_appointments where id = ap) = 'arrived' and (select work_order_id from workshop_appointments where id = ap) = wo3
     and (select count(*) from work_order_events where work_order_id = wo3 and to_status = 'received') = 1 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | cita a orden con checklist'; end if;
  e := pg_temp.try(format('select wo_appointment_set(%L, %L)', ap, 'cancelled'));
  if e like '%WO_BAD_STEP%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | se canceló una cita ya atendida: ' || e; end if;

  -- ---------- 16. Pedido de repuestos al proveedor ----------
  insert into suppliers (org_id, company_id, name, phone) values (o, co, 'Repuestos Prueba', '70000999');
  pr := wo_part_request(wo3, null, 'Terminal de dirección', 2, (select id from suppliers where company_id = co and name = 'Repuestos Prueba'));
  perform wo_part_request_set(pr, 'ordered');
  d := wo_detail(wo3);
  if d->'parts'->0->>'status' = 'ordered' and d->'parts'->0->'supplier'->>'phone' = '70000999' and jsonb_array_length(wo_suppliers(b)) >= 1 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | pedido de repuestos: ' || coalesce(d->>'parts', 'null'); end if;
  perform pg_temp.as_user(tec);
  e := pg_temp.try(format('select wo_part_request(%L, null, %L, 1, null)', wo3, 'Rótula'));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | técnico pidió repuestos sin permiso: ' || e; end if;

  -- ---------- 17. Adelanto: lo cobra caja, no puede pasar el total, se aplica al facturar ----------
  perform pg_temp.as_user(asesor);
  perform wo_file_add(wo3, 'signature', o || '/' || b || '/wo/firma3.png');
  perform wo_add_line(wo3, null, 'Alineado y balanceo', 1, 200);
  perform wo_quote_sent(wo3);
  perform pg_temp.as_user(caja);
  e := pg_temp.try(format('select wo_take_advance(%L, %L, 250)', wo3, 'cash'));
  if e like '%WO_ADVANCE_EXCEEDS%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | adelanto mayor al total: ' || e; end if;
  adv := wo_take_advance(wo3, 'cash', 80);
  if wo_advance_total(wo3) = 80 and (select shift_id from payments where id = adv) = shift then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | adelanto no quedó en la caja del cajero'; end if;
  perform pg_temp.as_user(sup);
  select id into ln from order_items where order_id = (select order_id from work_orders where id = wo3);
  e := pg_temp.try(format('select wo_set_line_price(%L, 50)', ln));
  if e like '%WO_ADVANCE_EXCEEDS%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | total quedó debajo del adelanto: ' || e; end if;

  -- ---------- 18. Enlace del cliente: ve la proforma y la aprueba en línea ----------
  select public_token into tok from work_orders where id = wo3;
  perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  d := wo_public(tok);
  if (d->>'can_approve')::boolean and (d->>'advance')::numeric = 80 and d->'checklist'->>'fuel' = '1/2' and d ? 'business' and not d ? 'unlock_code' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | enlace del cliente: ' || d::text; end if;
  perform wo_public_approve(tok);
  if (select status from work_orders where id = wo3) = 'in_progress' and (select approved_at from work_orders where id = wo3) is not null then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | aprobación en línea'; end if;
  e := pg_temp.try(format('select wo_public_approve(%L)', tok));
  if e like '%WO_BAD_STEP%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | se aprobó dos veces: ' || e; end if;
  if wo_public(gen_random_uuid()) is null then oks := oks + 1; else nf := nf + 1; fails := fails || ' | token inventado devolvió datos'; end if;

  -- ---------- 19. Terminar, facturar con adelanto aplicado, cobrar el saldo y entregar con próximo servicio ----------
  perform pg_temp.as_user(tec);
  perform wo_set_status(wo3, 'done');
  perform pg_temp.as_user(caja);
  perform wo_invoice(wo3);
  d := wo_detail(wo3);
  if (d->>'due')::numeric = 120 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | adelanto no se aplicó al facturar: due=' || coalesce(d->>'due', 'null'); end if;
  perform register_payment(p_customer => v_cust, p_origin => 'pos_counter', p_method => 'cash', p_amount => 120, p_shift => shift,
    p_offline_uuid => gen_random_uuid(), p_order => (select order_id from work_orders where id = wo3));
  e := pg_temp.try(format('select wo_deliver(%L, 86050, 30, %L, 85000, null)', wo3, current_date + 90));
  if e like '%Kilometraje%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | próximo km menor al actual: ' || e; end if;
  perform wo_deliver(wo3, 86050, 30, current_date + 10, 91000, 'Cambio de aceite');
  if (select next_service_km from work_orders where id = wo3) = 91000 and (d->>'paid')::boolean is not true
     and (wo_detail(wo3)->>'paid')::boolean then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | entrega con próximo servicio'; end if;
  if (select count(*) from work_order_events where work_order_id = wo3) >= 5 and wo_hours(wo3) >= 0 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | historial de estados incompleto'; end if;

  -- ---------- 20. Recordatorio de mantenimiento ----------
  perform pg_temp.as_user(asesor);
  d := wo_reminders(b);
  if d @> jsonb_build_array(jsonb_build_object('id', wo3)) then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recordatorio no aparece: ' || d::text; end if;
  perform wo_reminder_sent(wo3);
  if (select reminder_sent_at from work_orders where id = wo3) is not null then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recordatorio no quedó marcado'; end if;

  -- ---------- 21. Retorno en garantía: mismo vehículo, repuesto sin cobro ----------
  e := pg_temp.try(format('select wo_create(%L, %L, null, null, null, %L, null, null, %L, null, null, 86100, %L, null, null, %L::jsonb, null, null, %L)',
                          b, v_cust, 'vehicle', 'ZZZ999', 'Otro carro', '{}', wo3));
  if e like '%WO_NO_WARRANTY%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | garantía para otro vehículo: ' || e; end if;
  wo4 := wo_create(b, v_cust, null, null, v_asset, 'vehicle', null, null, null, null, null, 86100, 'Sigue vibrando', tec, null, '{}'::jsonb, null, null, wo3);
  perform wo_add_line(wo4, prod, null, 1, null);
  if (select warranty_of from work_orders where id = wo4) = wo3
     and (select unit_price from order_items where order_id = (select order_id from work_orders where id = wo4)) = 0
     and (wo_lookup(b, 'abc1')->0->'assets'->0->'in_warranty') @> jsonb_build_array(jsonb_build_object('id', wo3)) then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | retorno en garantía'; end if;

  -- ---------- 22. Cancelar con adelanto: se devuelve en la caja ----------
  perform pg_temp.as_user(sup);
  perform wo_add_line(wo4, null, 'Revisión extra', 1, 60);
  perform pg_temp.as_user(caja);
  adv := wo_take_advance(wo4, 'cash', 30);
  perform pg_temp.as_user(sup);
  perform wo_cancel(wo4);
  if exists (select 1 from payments where reverses_payment_id = adv and amount = -30) and wo_advance_total(wo4) = 0 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | adelanto no se devolvió al cancelar'; end if;

  -- ---------- 23. Reportes y comisión ----------
  perform pg_temp.as_user(asesor);
  e := pg_temp.try(format('select workshop_report(%L, current_date, current_date)', b));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | asesor vio reportes: ' || e; end if;
  perform pg_temp.as_user(sup);
  perform wo_set_commission(b, tec, 10);
  d := workshop_report(b, current_date, current_date);
  if (d->>'labor')::numeric >= 200 and (d->>'parts')::numeric >= 100 and (d->>'warranty_returns')::int >= 1
     and exists (select 1 from jsonb_array_elements(d->'technicians') t where t->>'id' = tec::text and (t->>'pct')::numeric = 10
                 and (t->>'labor')::numeric >= 200 and (t->>'returns')::int >= 1) then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | reporte: ' || d::text; end if;
  perform pg_temp.as_user(asesor);
  e := pg_temp.try(format('select wo_set_commission(%L, %L, 50)', b, tec));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | asesor cambió comisión: ' || e; end if;


  -- ================= FASE 3 =================
  -- ---------- 24. Firma del cliente opcional: la orden avanza sin ella ----------
  perform pg_temp.as_user(asesor);
  wo5 := wo_create(b, v_cust, null, null, v_asset, 'vehicle', null, null, null, null, null, 86200,
                   'Ruido en la suspensión', tec, null, '{"fuel":"1/4","damages":[{"x":30,"y":40,"t":"dent"}]}'::jsonb, null, null, null, null);
  perform pg_temp.as_user(tec);
  e := pg_temp.try(format('select wo_set_diagnosis(%L, %L)', wo5, 'Amortiguador roto'));
  if e = '' and (select status from work_orders where id = wo5) = 'diagnosing' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | sin firma no avanzó: ' || e; end if;
  if not (wo_my_perms(b) ? 'skip_signature') then oks := oks + 1; else nf := nf + 1; fails := fails || ' | sigue el permiso de saltar firma'; end if;

  -- ---------- 25. Paquete de servicio ----------
  perform pg_temp.as_user(asesor);
  e := pg_temp.try(format('select wo_package_save(null, %L, %L, null, null, %L, 80, 1.5, %L::jsonb)', b, 'Cambio de aceite', 'Mano de obra', jsonb_build_array(jsonb_build_object('product_id', prod, 'qty', 1))));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | asesor creó paquete: ' || e; end if;
  perform pg_temp.as_user(sup);
  pk := wo_package_save(null, b, 'Cambio de aceite', null, null, 'Mano de obra cambio de aceite', 80, 1.5, jsonb_build_array(jsonb_build_object('product_id', prod, 'qty', 1)));
  perform pg_temp.as_user(tec);
  perform wo_add_package(wo5, pk);
  if (select count(*) from order_items where order_id = (select order_id from work_orders where id = wo5)) = 2
     and (wo_detail(wo5)->>'std_hours')::numeric = 1.5 and (wo_detail(wo5)->>'total')::numeric = 130 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | paquete: ' || (wo_detail(wo5)->>'total'); end if;

  -- ---------- 26. Inspección por semáforo ----------
  ins := wo_inspection_set(wo5, 'Frenos', 'red', 'Pastillas al 10%', 150, null);
  perform wo_inspection_set(wo5, 'Llantas', 'yellow', 'Desgaste parejo', 400, null);
  perform wo_inspection_set(wo5, 'Luces', 'green', null, null, null);
  perform pg_temp.as_user(asesor);
  perform wo_inspection_decide(ins, true);
  if (select decision from work_order_inspections where id = ins) = 'approved'
     and exists (select 1 from order_items where order_id = (select order_id from work_orders where id = wo5) and description like 'Frenos%' and unit_price = 150) then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | aprobar punto de inspección'; end if;
  select public_token into tok from work_orders where id = wo5;
  perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  perform wo_public_inspection_decide(tok, (select id from work_order_inspections where work_order_id = wo5 and item = 'Llantas'), false);
  d := wo_public(tok);
  if (select decision from work_order_inspections where work_order_id = wo5 and item = 'Llantas') = 'declined'
     and jsonb_array_length(d->'inspection') = 3 and d->'checklist'->'damages'->0->>'t' = 'dent' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | decisión del cliente en línea'; end if;
  e := pg_temp.try(format('select wo_public_inspection_decide(%L, %L, true)', tok, ins));
  if e like '%WO_BAD_STEP%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | se decidió dos veces: ' || e; end if;
  -- Lo que no aprobó en una visita anterior aparece como recomendado
  insert into work_order_inspections (org_id, branch_id, work_order_id, item, status, note, estimate, decision)
  values (o, b, wo3, 'Batería', 'yellow', 'Carga baja', 300, 'declined');
  perform pg_temp.as_user(asesor);
  if wo_detail(wo5)->'recommended' @> '[{"item":"Batería"}]'::jsonb then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recomendados de visitas anteriores'; end if;

  -- ---------- 27. Repuesto pedido: llega al inventario (compra) y a la orden ----------
  perform wo_approve(wo5, null, null, false);
  pr := wo_part_request(wo5, prod, null, 2, (select id from suppliers where company_id = co and name = 'Repuestos Prueba'));
  e := pg_temp.try(format('select wo_part_receive(%L, null, 30, null)', pr));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | asesor recibió al inventario sin permiso: ' || e; end if;
  perform pg_temp.as_user(alm);
  if jsonb_array_length(wo_parts_pending(b)) >= 1 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | almacén no ve repuestos por llegar'; end if;
  select count(*) into n from stock_movements where product_id = prod;
  perform wo_part_receive(pr, null, 30, 'F-123');
  if (select status from work_order_part_requests where id = pr) = 'received'
     and (select count(*) from stock_movements where product_id = prod) > n
     and (select count(*) from order_items where order_id = (select order_id from work_orders where id = wo5) and product_id = prod) = 2 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | repuesto no entró al inventario o a la orden'; end if;

  -- ---------- 28. Reloj del técnico ----------
  perform pg_temp.as_user(tec);
  perform wo_clock(wo5, true);
  if exists (select 1 from work_order_time where work_order_id = wo5 and user_id = tec and ended_at is null) then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | el reloj no arrancó'; end if;
  perform wo_set_status(wo5, 'done');
  if not exists (select 1 from work_order_time where work_order_id = wo5 and ended_at is null) then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | el reloj no se detuvo al terminar'; end if;

  -- ---------- 29. Costo y margen solo para quien ve costos ----------
  perform pg_temp.as_user(sup);
  if (wo_detail(wo5)->>'cost') is not null then oks := oks + 1; else nf := nf + 1; fails := fails || ' | gerente no ve costo'; end if;
  perform pg_temp.as_user(tec);
  if (wo_detail(wo5)->>'cost') is null then oks := oks + 1; else nf := nf + 1; fails := fails || ' | técnico ve costo'; end if;

  -- ---------- 30. Crédito a empresa: factura a 30 días y se entrega sin pagar ----------
  perform pg_temp.as_user(sup);
  update organizations set uses_credit = true where id = o;
  update customers set credit_status = 'approved', credit_limit = 100000 where id = v_cust;
  perform pg_temp.as_user(caja);
  e := pg_temp.try(format('select wo_invoice(%L, 30)', wo5));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | cajero facturó a crédito sin permiso: ' || e; end if;
  perform pg_temp.as_user(sup);
  -- Entrada manual de inventario (inv_receive usa la misma recepción que los repuestos del taller)
  perform inv_receive(b, null, jsonb_build_array(jsonb_build_object('product_id', prod, 'qty', 5, 'cost', 30)), null, null);
  perform wo_invoice(wo5, 30);
  perform wo_deliver(wo5, 86300, 30, null, null, null);
  if (select status from work_orders where id = wo5) = 'delivered'
     and (select payment_condition from orders where id = (select order_id from work_orders where id = wo5)) = 'credit' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | crédito a empresa'; end if;

  -- ---------- 31. Pago de comisión ----------
  perform pg_temp.as_user(asesor);
  e := pg_temp.try(format('select wo_pay_commission(%L, %L, current_date, current_date, 10, false)', b, tec));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | asesor pagó comisión: ' || e; end if;
  perform pg_temp.as_user(sup);
  perform wo_pay_commission(b, tec, current_date, current_date, 10, false);
  d := workshop_report(b, current_date, current_date);
  if exists (select 1 from jsonb_array_elements(d->'technicians') t where t->>'id' = tec::text and (t->>'paid')::numeric = 10
              and (t->>'std_hours')::numeric = 1.5 and (t->>'commission')::numeric > 0) and (d->>'parts_cost') is not null then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | reporte con pago y tiempo estándar: ' || d::text; end if;

  -- ---------- 32. Encuesta del cliente ----------
  perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  perform wo_public_survey(tok, 5, 'Excelente');
  e := pg_temp.try(format('select wo_public_survey(%L, 1, null)', tok));
  if e like '%WO_BAD_STEP%' and (select survey_rating from work_orders where id = wo5) = 5 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | encuesta: ' || e; end if;
  perform pg_temp.as_user(sup);
  if (workshop_report(b, current_date, current_date)->>'rating')::numeric = 5 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | promedio de encuesta'; end if;

  -- ---------- 33. Pantalla del taller para la TV ----------
  scr := ready_screen_info(b, false);
  d := public_workshop_screen(scr);
  if d->>'name' is not null and public_workshop_screen('x') is null then oks := oks + 1; else nf := nf + 1; fails := fails || ' | pantalla de TV'; end if;

  -- ---------- 34. Tipos según el rubro: el taller mecánico recibe solo automotores ----------
  perform pg_temp.as_user(asesor);
  if workshop_setup(b)->>'profile' = 'automotive' and workshop_setup(b)->'kinds' @> '["vehicle", "pickup", "suv", "motorcycle", "truck", "dump_truck", "bus", "minibus"]'::jsonb
     and not (workshop_setup(b)->'kinds' ? 'device') then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | tipos del taller mecánico: ' || (workshop_setup(b))::text; end if;
  e := pg_temp.try(format('select wo_create(%L, null, %L, null, null, %L, %L, null, null, null, null, null, %L)', b, 'Cliente celular', 'device', 'Samsung', 'Pantalla rota'));
  if e like '%WO_KIND%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | taller mecánico recibió un celular: ' || e; end if;
  wo := wo_create(b, null, 'Transportes Prueba', null, null, 'dump_truck', 'Volvo', 'FMX', 'VOL 999', 2015, null, 300000, 'Falla en la tolva');
  if (select kind from assets where id = (select asset_id from work_orders where id = wo)) = 'dump_truck' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | volqueta no quedó con su tipo'; end if;

  raise exception 'RESULTADO ok=% fallas=% %', oks, nf, fails;
end $test$;
rollback;
