-- ============================================================================================
-- PRUEBAS DEL SERVICIO TÉCNICO (celulares y equipos), fase 1
--   perfil y tipos del rubro, recepción con IMEI y clave, cobro de revisión, prueba de funciones,
--   cierre sin reparar (cobra solo la revisión o se anula), reparación aprobada, garantía por IMEI y permisos.
--   Fase 2: catálogo de reparaciones por marca y modelo; IMEI válido y aviso de IMEI ya registrado u otro dueño;
--   inventario por IMEI de los equipos que se venden, con garantía de venta; compra de usados con verificación ATT;
--   equipos no retirados (aviso y plazo de retiro por empresa); IMEI2, estado y color, foto del vendedor, aviso final,
--   almacenaje y abandono; notas internas del técnico y ubicación del equipo (no llegan al cliente).
-- Corre todo dentro de una transacción (begin … rollback): no deja datos.
-- Usa el demo "tech_repair" y crea personas de prueba (recepción, técnico, cajero) que se borran al final.
-- Resultado: una fila "RESULTADO ok=N fallas=M" con la lista de fallas.
-- ============================================================================================
begin;
do $test$
declare
  adm uuid := (select user_id from platform_admins limit 1);
  o uuid; co uuid; b uuid; rec uuid := gen_random_uuid(); tec uuid := gen_random_uuid(); caja uuid := gen_random_uuid(); ger uuid := gen_random_uuid();
  k_gen uuid; k_brand uuid; k_model uuid; k_other uuid; v_part uuid;
  w1 uuid; w2 uuid; w3 uuid; w4 uuid; w5 uuid; d jsonb; e text; reg uuid; sh uuid; v_cust uuid; v_asset uuid; s jsonb; p jsonb;
  fails text := ''; oks int := 0; nf int := 0;
  v_phone uuid; v_acc uuid; v_wh uuid; v_sale uuid; u1 uuid; u2 uuid; n int;
  v_seller uuid; v_doc text; reg2 uuid; sh2 uuid; v_used uuid;
  own uuid := gen_random_uuid(); w9 uuid; v_dual uuid; wa uuid; wb uuid;
begin
  execute $f$ create or replace function pg_temp.as_user(u uuid) returns void language sql as
    $$ select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true) $$ $f$;
  execute $f$ create or replace function pg_temp.try(q text) returns text language plpgsql as
    $$ begin execute q; return ''; exception when others then return sqlerrm; end $$ $f$;

  -- ---------- demo del rubro y personal ----------
  perform pg_temp.as_user(adm);
  if not exists (select 1 from organizations where is_demo and demo_niche = 'tech_repair' and deleted_at is null) then
    perform admin_demo_create('tech_repair', 'Servicio técnico (celulares, PC)', 'services', array['workshop', 'inventory']);
  end if;
  select id into o from organizations where is_demo and demo_niche = 'tech_repair' and deleted_at is null;
  select id into co from companies where org_id = o and deleted_at is null order by created_at limit 1;
  select id into b from branches where org_id = o and deleted_at is null order by created_at limit 1;
  insert into auth.users (id, email) values (rec, rec || '@prueba.test'), (tec, tec || '@prueba.test'), (caja, caja || '@prueba.test'), (ger, ger || '@prueba.test');
  insert into profiles (id, org_id, full_name) values (rec, o, 'Recepción prueba'), (tec, o, 'Técnico prueba'), (caja, o, 'Cajero prueba'), (ger, o, 'Gerente prueba')
    on conflict (id) do update set org_id = excluded.org_id;
  insert into memberships (org_id, user_id, company_id, branch_id, role) values
    (o, rec, co, b, 'reception'), (o, tec, co, b, 'technician'), (o, caja, co, b, 'cashier'), (o, ger, co, b, 'manager');

  -- ---------- 1. Perfil del rubro: celulares y equipos, no vehículos ----------
  perform pg_temp.as_user(rec);
  s := workshop_setup(b);
  if s->>'profile' = 'devices' and s->'kinds' ? 'device' and not (s->'kinds' ? 'vehicle') then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | perfil del rubro: ' || s::text; end if;
  e := pg_temp.try(format('select wo_create(%L, null, %L, null, null, %L, %L, null, %L, null, null, null, %L)', b, 'X', 'vehicle', 'Toyota', 'ABC123', 'falla'));
  if e like '%WO_KIND%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | servicio técnico recibió un auto: ' || e; end if;

  -- ---------- 2. Permisos por defecto ----------
  p := wo_my_perms(b);
  if (p->>'diag_fee')::boolean and (p->>'decline')::boolean and (p->>'tests')::boolean then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | recepción permisos: ' || p::text; end if;
  perform pg_temp.as_user(tec); p := wo_my_perms(b);
  if (p->>'tests')::boolean and not (p->>'diag_fee')::boolean and not (p->>'decline')::boolean then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | técnico permisos: ' || p::text; end if;

  -- ---------- 3. Recepción: IMEI, clave, estado al recibir, cobro de revisión y prueba de funciones ----------
  perform pg_temp.as_user(rec);
  w1 := wo_create(b, null, 'Ana Prueba', '70000555', null, 'device', 'Samsung', 'A52', '356789 10 1234563', null, 'Negro', null,
                  'No carga', tec, null, '{"powers_on":true,"screen_broken":true,"charger":true}'::jsonb, 'Funda', '1234', null, null);
  select asset_id into v_asset from work_orders where id = w1;
  select customer_id into v_cust from assets where id = v_asset;
  perform wo_set_fee(w1, 30);
  perform wo_set_tests(w1, 'before', '{"touch":"ok","charge":"fail","camera":"ok"}'::jsonb);
  d := wo_detail(w1);
  if (select identifier from assets where id = v_asset) = '356789101234563' and d->>'unlock_code' = '1234'
     and (d->'repair'->>'fee')::numeric = 30 and d->'repair'->'tests'->'before'->>'charge' = 'fail' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | recepción del equipo: ' || coalesce(d->>'repair', 'null'); end if;
  e := pg_temp.try(format('select wo_set_tests(%L, %L, %L::jsonb)', w1, 'before', '{"touch":"roto"}'));
  if e like '%WO_TESTS%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | prueba con valor inválido: ' || e; end if;
  e := pg_temp.try(format('select wo_set_tests(%L, %L, %L::jsonb)', w1, 'after', '{"touch":"ok"}'));
  if e like '%WO_BAD_STEP%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | prueba final antes de reparar: ' || e; end if;
  perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  d := wo_public((select public_token from work_orders where id = w1));
  if (d->'repair'->>'fee')::numeric = 30 and d->'repair'->'tests' ? 'before' and not d ? 'unlock_code' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | enlace del cliente: ' || coalesce(d->>'repair', 'null'); end if;

  -- ---------- 4. Técnico: no fija el cobro de revisión ni cierra sin reparar ----------
  perform pg_temp.as_user(tec);
  e := pg_temp.try(format('select wo_set_fee(%L, 0)', w1));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | técnico cambió el cobro de revisión: ' || e; end if;
  perform wo_set_diagnosis(w1, 'Puerto de carga dañado');
  perform wo_add_line(w1, null, 'Cambio de puerto de carga', 1, 150);
  e := pg_temp.try(format('select wo_decline(%L, %L)', w1, 'Revisión'));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | técnico cerró sin reparar: ' || e; end if;

  -- ---------- 5. El cliente no aprueba: se cobra solo la revisión y el equipo se devuelve ----------
  perform pg_temp.as_user(rec);
  perform wo_quote_sent(w1);
  perform wo_decline(w1, 'Revisión');
  d := wo_detail(w1);
  if d->>'status' = 'done' and (d->'repair'->>'declined')::boolean and jsonb_array_length(d->'lines') = 1
     and (d->>'total')::numeric = 30 and d->'lines'->0->>'description' = 'Revisión' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | no aprobó: ' || (d->>'status') || ' ' || (d->>'total'); end if;
  e := pg_temp.try(format('select wo_set_status(%L, %L)', w1, 'in_progress'));
  if e like '%WO_BAD_STEP%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | volvió a reparación sin aprobar: ' || e; end if;
  e := pg_temp.try(format('select wo_add_line(%L, null, %L, 1, 100)', w1, 'Otro trabajo'));
  if e like '%WO_CLOSED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | se agregó trabajo a una orden no aprobada: ' || e; end if;
  e := pg_temp.try(format('select wo_set_line_price(%L, 0)', (select id from order_items where order_id = (select order_id from work_orders where id = w1) limit 1)));
  if e like '%WO_CLOSED%' or e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | se cambió el precio de la revisión: ' || e; end if;
  perform pg_temp.as_user(caja);
  perform wo_invoice(w1);
  insert into cash_registers (org_id, company_id, branch_id, name) values (o, co, b, 'Caja prueba') returning id into reg;
  sh := open_shift(reg, 0);
  if exists (select 1 from get_cashier_queue() q where q.order_id = (select order_id from work_orders where id = w1) and q.balance = 30) then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | la revisión no llegó a caja'; end if;
  perform register_payment(p_customer => v_cust, p_origin => 'pos_counter', p_method => 'cash', p_amount => 30, p_shift => sh,
    p_offline_uuid => gen_random_uuid(), p_order => (select order_id from work_orders where id = w1));
  perform wo_deliver(w1, null, 0);
  if (select status from work_orders where id = w1) = 'delivered' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | no se entregó sin reparar'; end if;

  -- ---------- 6. Sin cobro de revisión: no aprobar anula la orden ----------
  perform pg_temp.as_user(rec);
  w2 := wo_create(b, v_cust, null, null, v_asset, 'device', null, null, null, null, null, null, 'Pantalla parpadea', null, null);
  perform wo_decline(w2, 'Revisión');
  if (select status from work_orders where id = w2) = 'cancelled'
     and (select o2.status from orders o2 join work_orders x on x.order_id = o2.id where x.id = w2) = 'cancelled' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | sin cobro no se anuló'; end if;

  -- ---------- 7. Aprobado: se repara, prueba final, se cobra y se entrega con garantía ----------
  w3 := wo_create(b, v_cust, null, null, v_asset, 'device', null, null, null, null, null, null, 'Batería se descarga', tec, null);
  perform wo_set_fee(w3, 30);
  perform wo_add_line(w3, null, 'Cambio de batería', 1, 120);
  perform wo_approve(w3, null, 'Aprobó en mostrador', false);
  perform pg_temp.as_user(tec);
  perform wo_set_tests(w3, 'after', '{"touch":"ok","charge":"ok","camera":"ok"}'::jsonb);
  perform wo_set_status(w3, 'done');
  perform pg_temp.as_user(caja);
  perform wo_invoice(w3);
  if (select total_amount from orders where id = (select order_id from work_orders where id = w3)) = 120 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | aprobado cobró la revisión aparte'; end if;
  perform register_payment(p_customer => v_cust, p_origin => 'pos_counter', p_method => 'cash', p_amount => 120, p_shift => sh,
    p_offline_uuid => gen_random_uuid(), p_order => (select order_id from work_orders where id = w3));
  perform wo_deliver(w3, null, 90);
  if (select tests->'after'->>'charge' from work_orders where id = w3) = 'ok' and (select status from work_orders where id = w3) = 'delivered' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | reparación aprobada'; end if;
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select wo_decline(%L, %L)', w3, 'Revisión'));
  if e like '%WO_BAD_STEP%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | se cerró sin reparar una orden entregada: ' || e; end if;

  -- ---------- 8. Garantía por IMEI: el equipo vuelve y se reconoce ----------
  d := wo_lookup(b, '356789101234563');
  if jsonb_array_length(d) = 1 and (d->0->'assets'->0->'in_warranty') @> jsonb_build_array(jsonb_build_object('id', w3)) then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | garantía por IMEI: ' || d::text; end if;
  w4 := wo_create(b, v_cust, null, null, v_asset, 'device', null, null, null, null, null, null, 'Batería falla de nuevo', null, null, '{}'::jsonb, null, null, w3);
  if (select warranty_of from work_orders where id = w4) = w3 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | retorno en garantía'; end if;

  -- ---------- 9. Catálogo de reparaciones por marca y modelo ----------
  select id into v_part from products where company_id = co and name = 'Pantalla Samsung A52 (repuesto)' and deleted_at is null;
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select wo_package_save(null, %L, %L, %L, %L, %L, 100, 1, %L::jsonb)', b, 'Cambio de pantalla', 'Samsung', 'Galaxy A52', 'Mano de obra', '[]'));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recepción armó el catálogo: ' || e; end if;
  perform pg_temp.as_user(ger);
  e := pg_temp.try(format('select wo_package_save(null, %L, %L, null, %L, %L, 100, 1, %L::jsonb)', b, 'Cambio de pantalla', 'A52', 'Mano de obra', '[]'));
  if e like '%WO_PKG_BRAND%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | modelo sin marca: ' || e; end if;
  k_model := wo_package_save(null, b, 'Cambio de pantalla', 'Samsung', 'Galaxy A52', 'Cambio de pantalla', 100, 1,
                             jsonb_build_array(jsonb_build_object('product_id', v_part, 'qty', 1)));
  k_brand := wo_package_save(null, b, 'Limpieza de puerto de carga', 'SAMSUNG', null, 'Limpieza de puerto', 40, 0.5, '[]'::jsonb);
  k_gen := wo_package_save(null, b, 'Diagnóstico completo', null, null, 'Diagnóstico', 30, null, '[]'::jsonb);
  k_other := wo_package_save(null, b, 'Cambio de pantalla', 'Apple', 'iPhone 11', 'Cambio de pantalla', 250, 1, '[]'::jsonb);
  e := pg_temp.try(format('select wo_package_save(null, %L, %L, %L, %L, %L, 90, 1, %L::jsonb)', b, ' cambio  de pantalla', 'samsung', 'galaxy a52', 'x', '[]'));
  if e like '%WO_PKG_DUP%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | trabajo repetido en el catálogo: ' || e; end if;
  perform pg_temp.as_user(rec);
  w2 := wo_create(b, null, 'Beto Prueba', '70000666', null, 'device', 'samsung', 'galaxy  a52', null, null, null, null, 'Pantalla rota', tec, null);
  d := wo_packages_for(w2);
  if jsonb_array_length(d) = 3 and d->0->>'id' = k_model::text and d->1->>'id' = k_brand::text and d->2->>'id' = k_gen::text
     and (d->0->>'total')::numeric = 280 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | catálogo para el equipo: ' || d::text; end if;
  perform pg_temp.as_user(tec);
  e := pg_temp.try(format('select wo_add_package(%L, %L)', w2, k_other));
  if e like '%WO_PKG_FIT%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | se agregó la reparación de otro modelo: ' || e; end if;
  perform wo_add_package(w2, k_model);
  d := wo_detail(w2);
  if jsonb_array_length(d->'lines') = 2 and (d->>'total')::numeric = 280 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | reparación del catálogo en la orden: ' || (d->>'total'); end if;
  perform pg_temp.as_user(rec);
  w4 := wo_create(b, null, 'Caro Prueba', '70000777', null, 'device', null, null, null, null, null, null, 'No enciende', null, null);
  if jsonb_array_length(wo_packages_for(w4)) = 1 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | equipo sin marca vio trabajos de marca'; end if;
  if jsonb_array_length(wo_packages(b)) = 4 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | lista completa del catálogo'; end if;

  -- ---------- 10. IMEI: dígito verificador, ya registrado, orden abierta y cambio de dueño ----------
  perform pg_temp.as_user(rec);
  d := wo_identifier_check(b, '356789101234567', 'device', null);
  if d->>'imei' = 'bad' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | IMEI mal escrito pasó: ' || d::text; end if;
  e := pg_temp.try(format('select wo_create(%L, null, %L, null, null, %L, null, null, %L, null, null, null, %L)', b, 'Dora Prueba', 'device', '356789101234567', 'No carga'));
  if e like '%WO_IMEI%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | se recibió un IMEI inválido: ' || e; end if;
  e := pg_temp.try(format('select wo_create(%L, null, %L, null, null, %L, null, null, %L, null, null, null, %L)', b, 'Dora Prueba', 'device', '35678910123456', 'No carga'));
  if e like '%WO_IMEI%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | se recibió un IMEI de 14 dígitos: ' || e; end if;
  d := wo_identifier_check(b, 'r58n 12abc', 'device', null);
  if d->>'imei' is null and d->>'identifier' = 'R58N12ABC' and d->'asset' = 'null'::jsonb then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | número de serie: ' || d::text; end if;
  d := wo_identifier_check(b, '35-678910-123456-3', 'device', v_cust);
  if d->>'imei' = 'ok' and (d->'asset'->>'same_owner')::boolean and d->'open'->>'id' is not null then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | IMEI del mismo cliente con orden abierta: ' || d::text; end if;
  d := wo_identifier_check(b, '356789101234563', 'device', null);
  if not (d->'asset'->>'same_owner')::boolean and d->'asset'->>'owner' = 'Ana Prueba' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | IMEI de otro dueño: ' || d::text; end if;
  e := pg_temp.try(format('select wo_create(%L, null, %L, null, null, %L, null, null, %L, null, null, null, %L)', b, 'Dora Prueba', 'device', '356789101234563', 'No carga'));
  if e like '%WO_OTHER_OWNER%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | se cambió de dueño sin confirmar: ' || e; end if;
  p := wo_my_perms(b);
  if (p->>'owner_change')::boolean then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recepción sin permiso de cambio de dueño'; end if;
  perform pg_temp.as_user(tec); p := wo_my_perms(b);
  if not (p->>'owner_change')::boolean then oks := oks + 1; else nf := nf + 1; fails := fails || ' | técnico con permiso de cambio de dueño'; end if;
  perform pg_temp.as_user(rec);
  w5 := wo_create(b, null, 'Dora Prueba', null, null, 'device', null, null, '356789101234563', null, null, null, 'No carga',
                  null, null, '{}'::jsonb, null, null, null, null, true);
  if (select asset_id from work_orders where id = w5) = v_asset and (select c.name from assets a join customers c on c.id = a.customer_id where a.id = v_asset) = 'Dora Prueba'
     and (select count(*) from assets where company_id = co and identifier = '356789101234563' and deleted_at is null) = 1 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | cambio de dueño confirmado'; end if;

  -- ---------- 11. Equipos por IMEI: inventario, venta con garantía, anulación y la regla del stock ----------
  insert into products (org_id, company_id, sku, name, unit_price, currency, product_type, track_stock, cost)
  values (o, co, 'PRB-CEL-1', 'Celular de prueba X1', 1500, (select base_currency from companies where id = co), 'good', true, 1000)
  returning id into v_phone;
  insert into products (org_id, company_id, sku, name, unit_price, currency, product_type, track_stock)
  values (o, co, 'PRB-ACC-1', 'Funda de prueba', 50, (select base_currency from companies where id = co), 'good', true)
  returning id into v_acc;
  perform ensure_default_warehouse(b);
  v_wh := default_warehouse(b);
  -- Recepción: ve los equipos, pero no los ingresa ni marca productos (permisos por defecto)
  perform pg_temp.as_user(rec);
  p := wo_my_perms(b);
  if (p->>'units_view')::boolean and not (p->>'units_receive')::boolean and not (p->>'units_setup')::boolean then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | recepción permisos de equipos: ' || p::text; end if;
  e := pg_temp.try(format('select units_product_setup(%L, %L, true, 90)', b, v_phone));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recepción marcó un producto con IMEI: ' || e; end if;
  perform pg_temp.as_user(tec); p := wo_my_perms(b);
  if not (p->>'units_view')::boolean then oks := oks + 1; else nf := nf + 1; fails := fails || ' | técnico ve equipos por defecto'; end if;
  -- Gerente: marca el producto (90 días de garantía) e ingresa 3 equipos
  perform pg_temp.as_user(ger);
  perform units_product_setup(b, v_phone, true, 90);
  n := units_receive(b, v_phone, array['4901 5420 3237 518', '490154203237526', '49-0154-2032-3753-4'], 1000, 'new', null);
  set constraints stock_movements_units immediate;
  set constraints stock_movements_units deferred;
  if n = 3 and (select qty from stock_levels where warehouse_id = v_wh and product_id = v_phone) = 3
     and (select count(*) from stock_units where product_id = v_phone and status = 'in_stock') = 3 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | ingreso de equipos: ' || n; end if;
  e := pg_temp.try(format('select units_receive(%L, %L, array[%L], 1000, %L, null)', b, v_phone, '490154203237519', 'new'));
  if e like '%UNIT_IMEI%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | ingresó un IMEI inválido: ' || e; end if;
  e := pg_temp.try(format('select units_receive(%L, %L, array[%L], 1000, %L, null)', b, v_phone, '490154203237518', 'new'));
  if e like '%UNIT_EXISTS%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | ingresó un IMEI repetido: ' || e; end if;
  e := pg_temp.try(format('select units_receive(%L, %L, array[%L, %L], 1000, %L, null)', b, v_phone, '490154203237542', '490154203237542', 'new'));
  if e like '%UNIT_DUP%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | ingresó dos veces el mismo IMEI: ' || e; end if;
  -- Regla del stock: un ajuste suelto (sin IMEI) no puede descuadrar el inventario de equipos
  begin
    perform post_stock(b, v_wh, v_phone, 1, 'adjustment', 0, null, null, 'prueba');
    set constraints stock_movements_units immediate;
    e := '';
  exception when others then e := sqlerrm; end;
  set constraints stock_movements_units deferred;
  if e like '%UNITS_REQUIRED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | ajuste suelto descuadró el inventario de equipos: ' || e; end if;
  -- Un producto con stock sin IMEI no se marca hasta dejarlo en cero
  perform post_stock(b, v_wh, v_acc, 2, 'adjustment', 0, null, null, 'prueba');
  e := pg_temp.try(format('select units_product_setup(%L, %L, true, 0)', b, v_acc));
  if e like '%UNITS_HAS_STOCK%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | se marcó con IMEI un producto con stock: ' || e; end if;
  d := units_list(b, '3237518');
  if jsonb_array_length(d->'units') = 1 and d->'units'->0->>'status' = 'in_stock' and (d->'units'->0->>'cost')::numeric = 1000 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | lista de equipos: ' || (d->'units')::text; end if;
  -- Cajero: el punto de venta muestra los equipos; se vende eligiendo cuál
  perform pg_temp.as_user(caja);
  select x into d from jsonb_array_elements(pos_catalog(b)) x where x->>'id' = v_phone::text;
  if jsonb_array_length(d->'units') = 3 and (d->>'warranty_days')::int = 90 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | punto de venta sin equipos: ' || coalesce(d::text, 'null'); end if;
  select id into u1 from stock_units where product_id = v_phone and identifier = '490154203237518';
  select id into u2 from stock_units where product_id = v_phone and identifier = '490154203237526';
  e := pg_temp.try(format('select create_sale(%L, %L::jsonb, null)', b, jsonb_build_array(jsonb_build_object('product_id', v_phone, 'qty', 1))));
  if e like '%SALE_UNITS%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | venta sin elegir el equipo: ' || e; end if;
  e := pg_temp.try(format('select create_sale(%L, %L::jsonb, null)', b, jsonb_build_array(jsonb_build_object('product_id', v_phone, 'qty', 2, 'units', jsonb_build_array(u1)))));
  if e like '%SALE_UNITS%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | venta con menos equipos que la cantidad: ' || e; end if;
  e := pg_temp.try(format('select create_sale(%L, %L::jsonb, null)', b, jsonb_build_array(jsonb_build_object('product_id', v_acc, 'qty', 1, 'units', jsonb_build_array(u1)))));
  if e like '%UNITS_NOT_SERIAL%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | IMEI en un producto sin IMEI: ' || e; end if;
  v_sale := create_sale(b, jsonb_build_array(jsonb_build_object('product_id', v_phone, 'qty', 1, 'units', jsonb_build_array(u1))), null);
  set constraints stock_movements_units immediate;
  set constraints stock_movements_units deferred;
  perform pg_temp.as_user(ger);
  d := sale_detail(v_sale);
  perform pg_temp.as_user(caja);
  if (select status from stock_units where id = u1) = 'sold'
     and (select warranty_until from sale_units where unit_id = u1 and order_id = v_sale) = branch_today(b) + 90
     and d->'items'->0->>'description' like '%IMEI 490154203237518%' and (d->'items'->0->>'warranty')::date = branch_today(b) + 90
     and (receipt_data(v_sale)->'items'->0->>'warranty')::date = branch_today(b) + 90
     and (select qty from stock_levels where warehouse_id = v_wh and product_id = v_phone) = 2 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | venta del equipo con garantía: ' || d::text; end if;
  e := pg_temp.try(format('select create_sale(%L, %L::jsonb, null)', b, jsonb_build_array(jsonb_build_object('product_id', v_phone, 'qty', 1, 'units', jsonb_build_array(u1)))));
  if e like '%UNIT_NOT_AVAILABLE%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | se vendió dos veces el mismo equipo: ' || e; end if;
  -- Recepción: el equipo vuelve al servicio técnico y se reconoce la garantía de venta
  perform pg_temp.as_user(rec);
  d := wo_identifier_check(b, '490154203237518', 'device', null);
  if (d->'sale'->>'active')::boolean and d->'sale'->>'product' = 'Celular de prueba X1' and (d->'sale'->>'until')::date = branch_today(b) + 90 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | garantía de venta al recibir: ' || d::text; end if;
  -- Gerente: anula la venta y el equipo vuelve al inventario
  perform pg_temp.as_user(ger);
  perform cancel_sale(v_sale, 'Prueba');
  set constraints stock_movements_units immediate;
  set constraints stock_movements_units deferred;
  if (select status from stock_units where id = u1) = 'in_stock' and (select returned_at from sale_units where unit_id = u1 and order_id = v_sale) is not null
     and (select qty from stock_levels where warehouse_id = v_wh and product_id = v_phone) = 3
     and wo_identifier_check(b, '490154203237518', 'device', null)->'sale' = 'null'::jsonb then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | anulación de la venta del equipo'; end if;
  e := pg_temp.try(format('select units_product_setup(%L, %L, false, 0)', b, v_phone));
  if e like '%UNITS_IN_STOCK%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | se quitó el IMEI con equipos en inventario: ' || e; end if;

  -- ---------- 12. Compra de usados: vendedor por carnet, ATT, foto del carnet, prueba de funciones y pago ----------
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select used_seller(%L, %L, %L, null)', b, 'Vendedor Prueba', '1234567 LP'));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recepción compró usados sin permiso: ' || e; end if;
  perform pg_temp.as_user(ger);
  v_seller := (used_seller(b, 'Vendedor Prueba', '1234567 LP', '70000888')->>'id')::uuid;
  if (used_seller(b, null, '1234567lp', null)->>'id')::uuid = v_seller then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | el vendedor se duplicó con el mismo carnet'; end if;
  v_doc := o || '/' || v_seller || '/used-doc-1.webp';
  e := pg_temp.try(format('select used_purchase(%L, %L, %L, %L, null, ''used_a'', null, null, %L, null, null, true, %L::jsonb, null, 700, %L)', b, v_seller, v_phone, '490154203237542', v_doc, '{}', 'qr_transfer'));
  if e like '%USED_ATT%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | compra sin verificar en ATT: ' || e; end if;
  e := pg_temp.try(format('select used_purchase(%L, %L, %L, %L, null, ''used_a'', null, %L, %L, null, null, true, %L::jsonb, null, 700, %L)', b, v_seller, v_phone, '490154203237542', 'reported', v_doc, '{}', 'qr_transfer'));
  if e like '%USED_ATT_REPORTED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | se compró un equipo reportado: ' || e; end if;
  e := pg_temp.try(format('select used_purchase(%L, %L, %L, %L, null, ''used_a'', null, %L, %L, null, null, false, %L::jsonb, null, 700, %L)', b, v_seller, v_phone, '490154203237542', 'clear', v_doc, '{}', 'qr_transfer'));
  if e like '%USED_CONSENT%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | compra sin autorización del vendedor: ' || e; end if;
  e := pg_temp.try(format('select used_purchase(%L, %L, %L, %L, null, ''used_a'', null, %L, %L, null, null, true, %L::jsonb, null, 700, %L)', b, v_seller, v_phone, '490154203237542', 'clear', o || '/' || v_seller || '/doc-1.webp', '{}', 'qr_transfer'));
  if e like '%USED_DOC%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | foto del carnet en otra ruta: ' || e; end if;
  e := pg_temp.try(format('select used_purchase(%L, %L, %L, %L, null, ''used_a'', null, %L, %L, null, null, true, %L::jsonb, null, 700, %L)', b, v_seller, v_phone, '490154203237542', 'clear', v_doc, '{}', 'cash'));
  if e like '%USED_NO_SHIFT%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | pago en efectivo sin caja abierta: ' || e; end if;
  e := pg_temp.try(format('select used_purchase(%L, %L, %L, %L, null, ''used_a'', null, %L, %L, null, null, true, %L::jsonb, null, 700, %L)', b, v_seller, v_phone, '490154203237526', 'clear', v_doc, '{}', 'qr_transfer'));
  if e like '%UNIT_EXISTS%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | se compró un equipo que ya está en inventario: ' || e; end if;
  e := pg_temp.try(format('select used_purchase(%L, %L, %L, %L, null, ''used_a'', null, %L, %L, null, null, true, %L::jsonb, null, 700, %L)', b, v_seller, v_phone, '490154203237542', 'clear', v_doc, '{"touch":"roto"}', 'qr_transfer'));
  if e like '%WO_TESTS%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | prueba de funciones inválida: ' || e; end if;
  v_used := used_purchase(b, v_seller, v_phone, '490154203237542', null, 'used_a', null, 'clear', v_doc, null, null, true, '{"touch":"ok","camera":"fail"}'::jsonb, 'Pantalla rayada', 700, 'qr_transfer');
  set constraints stock_movements_units immediate;
  set constraints stock_movements_units deferred;
  if (select status from stock_units where company_id = co and identifier = '490154203237542') = 'in_stock'
     and (select cost from stock_units where company_id = co and identifier = '490154203237542') = 700
     and (select att_result = 'clear' and att_checked_by = ger and att_checked_at is not null and cash_movement_id is null from used_purchases where id = v_used)
     and (select qty from stock_levels where warehouse_id = v_wh and product_id = v_phone) = 4 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | compra del usado con QR'; end if;
  d := units_list(b, '3237542');
  if d->'units'->0->'used'->>'seller' = 'Vendedor Prueba' and d->'units'->0->'used'->>'att' = 'clear' and d->'units'->0->'used'->>'doc_front' = v_doc then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | lista con la compra del usado: ' || (d->'units')::text; end if;
  if _used_doc_access(v_doc) and not _used_doc_access(o || '/' || v_seller || '/doc-1.webp') then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | acceso a la foto del carnet (gerente)'; end if;
  perform pg_temp.as_user(rec);
  if not _used_doc_access(v_doc) then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recepción ve el carnet sin permiso'; end if;
  -- Un equipo vendido aquí vuelve comprado como usado, pagado en efectivo de la caja de quien compra
  perform pg_temp.as_user(caja);
  v_sale := create_sale(b, jsonb_build_array(jsonb_build_object('product_id', v_phone, 'qty', 1, 'units', jsonb_build_array(u2))), null);
  -- El gerente también es cajero (rol multi): abre su caja y paga en efectivo
  insert into memberships (org_id, user_id, company_id, branch_id, role) values (o, ger, co, b, 'cashier');
  perform pg_temp.as_user(ger);
  insert into cash_registers (org_id, company_id, branch_id, name) values (o, co, b, 'Caja prueba 2') returning id into reg2;
  sh2 := open_shift(reg2, 1000);
  v_used := used_purchase(b, v_seller, v_phone, '4901 5420 3237 526', null, 'used_a', null, 'clear', v_doc, null, null, true, '{}'::jsonb, null, 500, 'cash');
  set constraints stock_movements_units immediate;
  set constraints stock_movements_units deferred;
  d := units_list(b, '3237526');
  if (select status from stock_units where id = u2) = 'in_stock'
     and (select m.type::text || m.amount from cash_movements m join used_purchases up on up.cash_movement_id = m.id where up.id = v_used) = 'used_purchase500.00'
     and _shift_expected_cash(sh2) = 500
     and d->'units'->0->'sale' = 'null'::jsonb and d->'units'->0->'used'->>'seller' = 'Vendedor Prueba' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | recompra del equipo vendido en efectivo: ' || coalesce(_shift_expected_cash(sh2)::text, 'null') || ' ' || (d->'units')::text; end if;

  -- ---------- 13. Equipos no retirados: aviso y plazo de retiro por empresa ----------
  insert into auth.users (id, email) values (own, own || '@prueba.test');
  insert into profiles (id, org_id, full_name) values (own, o, 'Dueño prueba') on conflict (id) do update set org_id = excluded.org_id;
  insert into memberships (org_id, user_id, company_id, branch_id, role) values (o, own, null, null, 'owner');
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select set_company_unclaimed(%L, 3, 30, null, null)', co));
  if e like '%Sin permiso%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recepción fijó el plazo de retiro: ' || e; end if;
  perform pg_temp.as_user(own);
  e := pg_temp.try(format('select set_company_unclaimed(%L, 0, 30, null, null)', co));
  if e like '%UNCLAIMED_NOTICE%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | aviso cada 0 días: ' || e; end if;
  d := set_company_unclaimed(co, 3, 30, null, null);
  if exists (select 1 from jsonb_array_elements(d) x where x->>'id' = co::text and (x->>'notice_days')::int = 3 and (x->>'limit_days')::int = 30) then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | plazo de retiro guardado: ' || d::text; end if;
  -- Un equipo reparado queda Terminado y nadie lo retira
  perform pg_temp.as_user(rec);
  w9 := wo_create(b, null, 'Eva Prueba', '70000999', null, 'device', 'Xiaomi', 'Redmi 12', null, null, null, null, 'No carga', tec, null);
  perform wo_add_line(w9, null, 'Cambio de pin de carga', 1, 80);
  perform wo_approve(w9, null, 'Aprobó en mostrador', false);
  e := pg_temp.try(format('select wo_unclaimed_notice(%L)', w9));
  if e like '%WO_BAD_STEP%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | aviso de no retirado antes de terminar: ' || e; end if;
  perform pg_temp.as_user(tec);
  perform wo_set_status(w9, 'done');
  e := pg_temp.try(format('select wo_unclaimed(%L)', b));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | técnico ve no retirados por defecto: ' || e; end if;
  perform pg_temp.as_user(rec);
  select x into d from jsonb_array_elements(wo_unclaimed(b)->'list') x where x->>'id' = w9::text;
  if (d->>'until')::date = branch_today(b) + 30 and not (d->>'overdue')::boolean and (d->>'notice_due')::boolean and (d->>'days')::int = 0
     and (wo_detail(w9)->'repair'->>'pickup_until')::date = branch_today(b) + 30 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | equipo listo en no retirados: ' || coalesce(d::text, 'null'); end if;
  perform wo_unclaimed_notice(w9);
  select x into d from jsonb_array_elements(wo_unclaimed(b)->'list') x where x->>'id' = w9::text;
  if (d->>'notices')::int = 1 and not (d->>'notice_due')::boolean then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | aviso registrado: ' || d::text; end if;
  -- 40 días después y 4 días desde el último aviso: plazo vencido y toca volver a avisar
  update work_order_events set at = now() - interval '40 days' where work_order_id = w9 and to_status = 'done';
  update work_orders set unclaimed_notified_at = now() - interval '4 days' where id = w9;
  select x into d from jsonb_array_elements(wo_unclaimed(b)->'list') x where x->>'id' = w9::text;
  perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  if (d->>'overdue')::boolean and (d->>'notice_due')::boolean and (d->>'days')::int = 40
     and (wo_public((select public_token from work_orders where id = w9))->'repair'->>'pickup_until')::date = branch_today(b) - 10 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | plazo vencido: ' || d::text; end if;

  -- ---------- 14. Mejoras: IMEI2, estado y color; foto del vendedor; aviso final, almacenaje y abandono ----------
  perform pg_temp.as_user(own);
  perform set_company_unclaimed(co, 3, 30, 3, 5);
  insert into products (org_id, company_id, sku, name, unit_price, currency, product_type, track_stock, cost)
  values (o, co, 'PRB-CEL-2', 'Celular de prueba Dual', 1200, (select base_currency from companies where id = co), 'good', true, 800)
  returning id into v_dual;
  perform pg_temp.as_user(ger);
  perform units_product_setup(b, v_dual, true, 30);
  n := units_receive(b, v_dual, array['352099001761481 / 352099001761499'], 800, 'refurbished', 'Azul');
  set constraints stock_movements_units immediate;
  set constraints stock_movements_units deferred;
  e := pg_temp.try(format('select units_receive(%L, %L, array[%L], 800, %L, null)', b, v_dual, '352099001761507 / 352099001761499', 'new'));
  if n = 1 and e like '%UNIT_EXISTS:352099001761499%'
     and (select identifier2 || condition || color from stock_units where company_id = co and identifier = '352099001761481') = '352099001761499refurbishedAzul' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | ingreso con IMEI2, estado y color: ' || e; end if;
  e := pg_temp.try(format('select units_receive(%L, %L, array[%L], 800, %L, null)', b, v_dual, '352099001761507', 'nuevo'));
  if e like '%UNIT_CONDITION%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | estado inválido: ' || e; end if;
  select id into u1 from stock_units where company_id = co and identifier = '352099001761481';
  perform pg_temp.as_user(caja);
  select x into d from jsonb_array_elements(pos_catalog(b)) x where x->>'id' = v_dual::text;
  v_sale := create_sale(b, jsonb_build_array(jsonb_build_object('product_id', v_dual, 'qty', 1, 'units', jsonb_build_array(u1))), null);
  set constraints stock_movements_units immediate;
  set constraints stock_movements_units deferred;
  perform pg_temp.as_user(rec);
  if d->'units'->0->>'identifier2' = '352099001761499' and d->'units'->0->>'condition' = 'refurbished'
     and (select description from order_items where order_id = v_sale) like '%IMEI 352099001761481 / 352099001761499%'
     and (wo_identifier_check(b, '352099001761499', 'device', null)->'sale'->>'active')::boolean then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | venta y búsqueda por el IMEI2: ' || coalesce(d::text, 'null'); end if;
  -- Compra de usado: nunca como nuevo; foto del vendedor
  perform pg_temp.as_user(ger);
  v_seller := (used_seller(b, 'Vendedor Dos', '7654321 SC', null)->>'id')::uuid;
  v_doc := o || '/' || v_seller || '/used-doc-1.webp';
  e := pg_temp.try(format('select used_purchase(%L, %L, %L, %L, null, %L, null, %L, %L, null, null, true, %L::jsonb, null, 500, %L)',
                          b, v_seller, v_dual, '352099001761515', 'new', 'clear', v_doc, '{}', 'qr_transfer'));
  if e like '%UNIT_CONDITION%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | usado comprado como nuevo: ' || e; end if;
  v_used := used_purchase(b, v_seller, v_dual, '352099001761515', '352099001761523', 'used_b', 'Negro', 'clear', v_doc, null,
                          o || '/' || v_seller || '/used-face-1.webp', true, '{}'::jsonb, null, 500, 'qr_transfer');
  set constraints stock_movements_units immediate;
  set constraints stock_movements_units deferred;
  d := units_list(b, '1761523');
  if d->'units'->0->>'condition' = 'used_b' and d->'units'->0->'used'->>'seller_photo' like '%used-face-1.webp' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | usado con foto del vendedor: ' || (d->'units')::text; end if;
  -- Almacenaje: orden sin facturar, 40 días lista (plazo 30, 5 por día) → al facturar se agrega 50
  perform pg_temp.as_user(rec);
  wa := wo_create(b, null, 'Gabi Prueba', '70000111', null, 'device', 'Moto', 'G54', null, null, null, null, 'No carga', tec, null);
  perform wo_add_line(wa, null, 'Limpieza', 1, 40);
  perform wo_approve(wa, null, 'Aprobó', false);
  wb := wo_create(b, null, 'Hugo Prueba', '70000222', null, 'device', 'Samsung', 'A15', '352099001761531', null, 'Gris', null, 'Pantalla', tec, null);
  perform wo_add_line(wb, null, 'Revisión de pantalla', 1, 60);
  perform wo_approve(wb, null, 'Aprobó', false);
  perform pg_temp.as_user(tec);
  perform wo_set_status(wa, 'done');
  perform wo_set_status(wb, 'done');
  update work_order_events set at = now() - interval '40 days' where work_order_id in (wa, wb) and to_status = 'done';
  perform pg_temp.as_user(rec);
  d := wo_detail(wa)->'repair';
  if (d->>'pickup_days')::int = 30 and (d->>'storage_fee')::numeric = 5 and (d->'storage'->>'days')::int = 10 and (d->'storage'->>'due')::numeric = 50 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | almacenaje calculado: ' || d::text; end if;
  perform pg_temp.as_user(caja);
  perform wo_invoice(wa);
  if (select total_amount from orders where id = (select order_id from work_orders where id = wa)) = 90
     and (select storage_charged from work_orders where id = wa) = 50 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | almacenaje en la factura'; end if;
  -- Ya facturada antes: el almacenaje se cobra aparte y sin pagarlo no se entrega
  update work_orders set storage_charged = 0 where id = wa;
  perform wo_storage_bill(wa);
  e := pg_temp.try(format('select wo_deliver(%L, null, 0)', wa));
  perform register_payment(p_customer => (select customer_id from orders where id = (select order_id from work_orders where id = wa)), p_origin => 'pos_counter',
    p_method => 'cash', p_amount => 40 + 50, p_shift => sh, p_offline_uuid => gen_random_uuid(), p_order => (select order_id from work_orders where id = wa));
  if e like '%WO_STORAGE_UNPAID%' or e like '%WO_UNPAID%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | entregó sin pagar el almacenaje: ' || e; end if;
  perform register_payment(p_customer => (select customer_id from orders where id = (select order_id from work_orders where id = wa)), p_origin => 'pos_counter',
    p_method => 'cash', p_amount => 50, p_shift => sh, p_offline_uuid => gen_random_uuid(), p_order => (select storage_order_id from work_orders where id = wa));
  perform wo_deliver(wa, null, 0);
  if (select status from work_orders where id = wa) = 'delivered' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | entrega con almacenaje pagado'; end if;
  -- Abandono: sin aviso final no; con aviso final y los días de gracia, al inventario como usado
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select wo_abandon(%L, %L, %L, %L)', wb, 'stock', v_dual, 'used_c'));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recepción declaró abandonado sin permiso: ' || e; end if;
  perform pg_temp.as_user(ger);
  e := pg_temp.try(format('select wo_abandon(%L, %L, %L, %L)', wb, 'stock', v_dual, 'used_c'));
  if e like '%WO_ABANDON_NOT_READY%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | abandonado sin aviso final: ' || e; end if;
  perform wo_unclaimed_notice(wb);
  e := pg_temp.try(format('select wo_abandon(%L, %L, %L, %L)', wb, 'stock', v_dual, 'used_c'));
  if e like '%WO_ABANDON_NOT_READY%' and (select unclaimed_final_at from work_orders where id = wb) is not null then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | abandonado antes de los días de gracia: ' || e; end if;
  update work_orders set unclaimed_final_at = now() - interval '4 days' where id = wb;
  perform wo_abandon(wb, 'stock', v_dual, 'used_c');
  set constraints stock_movements_units immediate;
  set constraints stock_movements_units deferred;
  if (select status from work_orders where id = wb) = 'cancelled' and (select abandon_destination from work_orders where id = wb) = 'stock'
     and (select status || condition from stock_units where company_id = co and identifier = '352099001761531') = 'in_stockused_c'
     and (select status from orders where id = (select order_id from work_orders where id = wb)) = 'cancelled' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | equipo abandonado al inventario'; end if;


  -- 15. Notas internas del técnico (punto 6): las agrega quien tiene permiso, no se aceptan vacías,
  --     el personal las ve en la orden y el cliente nunca (wo_public)
  perform pg_temp.as_user(tec); p := wo_my_perms(b);
  if (p->>'notes')::boolean and not (p->>'label')::boolean then oks := oks + 1; else nf := nf + 1; fails := fails || ' | técnico permisos de notas: ' || p::text; end if;
  perform pg_temp.as_user(rec); p := wo_my_perms(b);
  if (p->>'notes')::boolean and (p->>'label')::boolean then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recepción permisos de notas y etiqueta'; end if;
  perform pg_temp.as_user(caja);
  e := pg_temp.try(format('select wo_note_add(%L, %L)', w1, 'pantalla con pegamento viejo'));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | cajero agregó nota sin permiso: ' || e; end if;
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select wo_note_add(%L, %L)', w1, '   '));
  if e like '%WO_NOTE%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | nota vacía: ' || e; end if;
  perform wo_note_add(w1, 'Cliente pide no borrar fotos');
  perform pg_temp.as_user(ger);
  d := wo_detail(w1);
  if jsonb_array_length(d->'notes') = 1 and d->'notes'->0->>'by' = 'Recepción prueba' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | nota en la orden: ' || coalesce(d->>'notes', 'null'); end if;
  if not (wo_public((select public_token from work_orders where id = w1))::text like '%Cliente pide no borrar%') then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | la nota interna llega al cliente'; end if;


  -- 16. Ubicación del equipo en el local: permiso aparte, hasta 40 caracteres, en la orden y la lista, nunca al cliente
  perform pg_temp.as_user(caja);
  e := pg_temp.try(format('select wo_set_location(%L, %L)', w1, 'Estante B'));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | cajero cambió ubicación: ' || e; end if;
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select wo_set_location(%L, %L)', w1, repeat('x', 41)));
  if e like '%WO_LOCATION%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | ubicación larga: ' || e; end if;
  perform wo_set_location(w1, '  Estante   B · caja 3 ');
  perform pg_temp.as_user(ger);
  if wo_detail(w1)->>'location' = 'Estante B · caja 3' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | ubicación en la orden'; end if;
  if (select bool_or(x->>'location' = 'Estante B · caja 3') from jsonb_array_elements(workshop_board(b)->'orders') x) then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | lista sin ubicación'; end if;
  if not (wo_public((select public_token from work_orders where id = w1))::text like '%Estante B%') then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | la ubicación llega al cliente'; end if;

  raise exception 'RESULTADO ok=% fallas=% %', oks, nf, fails;
end $test$;
rollback;
