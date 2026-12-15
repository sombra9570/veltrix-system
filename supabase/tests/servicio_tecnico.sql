-- ============================================================================================
-- PRUEBAS DEL SERVICIO TÉCNICO (celulares y equipos), fase 1
--   perfil y tipos del rubro, recepción con IMEI y clave, cobro de revisión, prueba de funciones,
--   cierre sin reparar (cobra solo la revisión o se anula), reparación aprobada, garantía por IMEI y permisos.
--   Fase 2: catálogo de reparaciones por marca y modelo; IMEI válido y aviso de IMEI ya registrado u otro dueño.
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

  raise exception 'RESULTADO ok=% fallas=% %', oks, nf, fails;
end $test$;
rollback;
