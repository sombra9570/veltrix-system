-- ============================================================================================
-- PRUEBAS DEL TALLER (fase 1: flujo de la orden, permisos por acción, cliente y vehículo reutilizables)
-- Corre todo dentro de una transacción (begin … rollback): no deja datos.
-- Usa el taller de demostración y crea personas de prueba (asesor, dos técnicos, cajero y gerente) que se borran al final.
-- Resultado: una fila "RESULTADO ok=N fallas=M" con la lista de fallas.
-- ============================================================================================
begin;
do $test$
declare
  adm uuid := (select user_id from platform_admins limit 1);
  o uuid; co uuid; b uuid; asesor uuid := gen_random_uuid(); tec uuid := gen_random_uuid(); caja uuid := gen_random_uuid(); tec2 uuid := gen_random_uuid(); sup uuid := gen_random_uuid();
  prod uuid; wo uuid; wo2 uuid; ln uuid; ln2 uuid; d jsonb; e text; v_asset uuid; v_cust uuid; shift uuid; reg uuid; p jsonb;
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
  insert into auth.users (id, email) values (asesor, asesor || '@prueba.test'), (tec, tec || '@prueba.test'), (caja, caja || '@prueba.test'), (tec2, tec2 || '@prueba.test'), (sup, sup || '@prueba.test');
  insert into profiles (id, org_id, full_name) values (asesor, o, 'Asesor prueba'), (tec, o, 'Técnico prueba'), (caja, o, 'Cajero prueba'), (tec2, o, 'Técnico 2 prueba'), (sup, o, 'Gerente prueba')
    on conflict (id) do update set org_id = excluded.org_id;
  insert into memberships (org_id, user_id, company_id, branch_id, role) values
    (o, asesor, co, b, 'reception'), (o, tec, co, b, 'technician'), (o, caja, co, b, 'cashier'), (o, tec2, co, b, 'technician'), (o, sup, co, b, 'manager');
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
  if jsonb_array_length(workshop_board(b)->'orders') = 1 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | cajero no ve solo la orden terminada'; end if;
  select id into reg from cash_registers where branch_id = b and deleted_at is null limit 1;
  if reg is null then
    insert into cash_registers (org_id, company_id, branch_id, name) values (o, co, b, 'Caja prueba') returning id into reg;
  end if;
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

  raise exception 'RESULTADO ok=% fallas=% %', oks, nf, fails;
end $test$;
rollback;
