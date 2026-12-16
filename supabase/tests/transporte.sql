-- Transporte Mixto: Mensajería y Carga por viaje sobre Delivery (se deshace sola). Esperado:
-- modulos: field_collection,transport activo=true retiros=true catalogo=true recepcion=true | sin delivery: DELIVERY_OFF |
-- form: true true credito=false zonas=1 tarifa=15.00 sucursales=1 | envio: delivery pending 15.00 cobra=15.00 | reintento igual=true |
-- sin zona: ZONE_REQUIRED | flete sin precio: PRICE_REQUIRED | paga remitente sin pago: PAY_REQUIRED |
-- recepcion a credito: Tu usuario no tiene permiso para vender a crédito | credito dueño: credit cuotas=3 placa=ABC123 |
-- flete pagado: saldo=0.00 cobra=0.00 | repartidor ve=3 esperado envio=15.00 esperado flete=0.00 tipo=courier |
-- cobra de mas: CASH_OVER_LIMIT | entregado: delivered efectivo=15.00 | flete pagado cobra: CASH_OVER_LIMIT |
-- caja: saldo envio=0.00 | sin flete: form=false FREIGHT_OFF | tienda: TRANSPORT_OFF
begin;
do $t$
declare ow uuid := gen_random_uuid(); rc uuid := gen_random_uuid(); dv uuid := gen_random_uuid();
        o uuid; c uuid; br uuid; cu uuid; zn uuid; sh uuid; s1 uuid; s2 uuid; s3 uuid; f jsonb; l jsonb; u uuid; r text := '';
begin
  execute $f$ create or replace function pg_temp.as_user(u uuid) returns void language sql as $$ select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true) $$ $f$;
  execute $f$ create or replace function pg_temp.try(q text) returns text language plpgsql as $$ declare v text; begin execute q into v; return coalesce(v, 'ok'); exception when others then return sqlerrm; end $$ $f$;
  insert into auth.users (id, email) values (ow, 'd@tr.test'), (rc, 'r@tr.test'), (dv, 'm@tr.test');
  perform pg_temp.as_user(ow);
  perform create_organization('TR', 'd@tr.test', 'pro', 'Dueño', 'TR', 'BO', 'BOB', null);
  select org_id into o from profiles where id = ow; select id into c from companies where org_id = o limit 1;
  update companies set business_categories = array['transport'] where id = c;
  br := bootstrap_company(c, company_modules(c));
  update organizations set uses_credit = true where id = o;
  r := 'modulos: ' || array_to_string(company_modules(c), ',') || ' activo=' || module_enabled(o, 'transport')
       || ' retiros=' || company_allows_withdrawals(c) || ' catalogo=' || ('transport.freight' = any(perm_catalog()))
       || ' recepcion=' || ('transport.courier' = any(role_offered_keys('reception')));
  insert into profiles (id, org_id, full_name, email) values (rc, o, 'Recepción', 'r@tr.test'), (dv, o, 'Moto', 'm@tr.test')
    on conflict (id) do update set org_id = excluded.org_id;
  insert into memberships (org_id, user_id, company_id, branch_id, role) values (o, rc, c, br, 'reception'), (o, dv, c, br, 'delivery');
  insert into customers (branch_id, name) values (br, 'Remitente Prueba') returning id into cu;
  insert into delivery_zones (org_id, branch_id, name, fee) values (o, br, 'Centro', 15) returning id into zn;

  -- Sin Delivery activo no se registran envíos
  perform pg_temp.as_user(rc);
  r := r || ' | sin delivery: ' || pg_temp.try(format('select transport_shipment_create(%L, %L::jsonb, gen_random_uuid())', br,
         jsonb_build_object('kind', 'courier', 'payer', 'recipient', 'zone_id', zn, 'cargo', 'Sobre', 'recipient', 'Ana', 'drop', 'Calle 1')));
  perform pg_temp.as_user(ow);
  update branches set delivery_enabled = true where id = br;

  perform pg_temp.as_user(rc);
  f := transport_form(br);
  r := r || ' | form: ' || (f->'can'->>'courier') || ' ' || (f->'can'->>'freight') || ' credito=' || (f->'can'->>'credit') || ' zonas=' || jsonb_array_length(f->'zones') || ' tarifa=' || (f->'zones'->0->>'fee') || ' sucursales=' || jsonb_array_length(transport_branches());
  -- Mensajería, paga quien recibe
  u := gen_random_uuid();
  s1 := transport_shipment_create(br, jsonb_build_object('kind', 'courier', 'payer', 'recipient', 'zone_id', zn, 'cargo', 'Sobre',
          'recipient', 'Ana', 'phone', '70000000', 'drop', 'Calle 1', 'pickup', 'Oficina'), u, cu);
  r := r || ' | envio: ' || (select order_type || ' ' || delivery_status || ' ' || total_amount from orders where id = s1)
       || ' cobra=' || (select collect_on_delivery from shipments where order_id = s1);
  r := r || ' | reintento igual=' || (transport_shipment_create(br, jsonb_build_object('kind', 'courier', 'payer', 'recipient', 'zone_id', zn, 'cargo', 'Sobre',
          'recipient', 'Ana', 'drop', 'Calle 1'), u, cu) = s1);
  r := r || ' | sin zona: ' || pg_temp.try(format('select transport_shipment_create(%L, %L::jsonb, gen_random_uuid())', br,
         jsonb_build_object('kind', 'courier', 'payer', 'recipient', 'cargo', 'Sobre', 'recipient', 'Ana', 'drop', 'Calle 1')));
  r := r || ' | flete sin precio: ' || pg_temp.try(format('select transport_shipment_create(%L, %L::jsonb, gen_random_uuid())', br,
         jsonb_build_object('kind', 'freight', 'payer', 'recipient', 'cargo', 'Muebles', 'recipient', 'Ana', 'drop', 'Calle 1')));
  r := r || ' | paga remitente sin pago: ' || pg_temp.try(format('select transport_shipment_create(%L, %L::jsonb, gen_random_uuid())', br,
         jsonb_build_object('kind', 'freight', 'payer', 'sender', 'price', '300', 'cargo', 'Muebles', 'recipient', 'Ana', 'drop', 'Calle 1')));
  -- Recepción no vende a crédito salvo que la empresa le dé ese permiso
  r := r || ' | recepcion a credito: ' || pg_temp.try(format('select transport_shipment_create(%L, %L::jsonb, gen_random_uuid(), %L, null, null, null, %L::jsonb)', br,
         jsonb_build_object('kind', 'freight', 'payer', 'credit', 'price', '900', 'cargo', 'Mudanza', 'recipient', 'Luis', 'drop', 'Av. 2'), cu,
         jsonb_build_object('count', 3, 'every_days', 30, 'first_due', to_char(current_date + 30, 'YYYY-MM-DD'))));

  -- Carga por viaje a crédito, la registra el dueño
  perform pg_temp.as_user(ow);
  s3 := transport_shipment_create(br, jsonb_build_object('kind', 'freight', 'payer', 'credit', 'price', '900', 'plate', 'abc123', 'date', to_char(current_date + 2, 'YYYY-MM-DD'),
          'cargo', 'Mudanza', 'recipient', 'Luis', 'drop', 'Av. 2'), gen_random_uuid(), cu, null, null, null,
          jsonb_build_object('count', 3, 'every_days', 30, 'first_due', to_char(current_date + 30, 'YYYY-MM-DD')));
  r := r || ' | credito dueño: ' || (select payment_condition || ' cuotas=' || (select count(*) from installments where order_id = s3) from orders where id = s3)
       || ' placa=' || (select vehicle_plate from shipments where order_id = s3);

  -- Carga por viaje, paga quien envía en la caja del dueño
  sh := open_shift((select id from cash_registers where branch_id = br limit 1), 0);
  s2 := transport_shipment_create(br, jsonb_build_object('kind', 'freight', 'payer', 'sender', 'price', '300', 'cargo', 'Muebles',
          'recipient', 'Ana', 'drop', 'Calle 1'), gen_random_uuid(), cu, 'cash', sh, gen_random_uuid());
  r := r || ' | flete pagado: saldo=' || (select sum(i.amount - installment_paid(i.id)) from installments i where i.order_id = s2)
       || ' cobra=' || (select collect_on_delivery from shipments where order_id = s2);

  -- El repartidor ve los envíos, lleva y cobra solo lo que paga quien recibe
  perform pg_temp.as_user(dv);
  l := delivery_orders_list(br, false);
  r := r || ' | repartidor ve=' || jsonb_array_length(l)
       || ' esperado envio=' || (select x->>'expected' from jsonb_array_elements(l) x where x->>'id' = s1::text)
       || ' esperado flete=' || (select x->>'expected' from jsonb_array_elements(l) x where x->>'id' = s2::text)
       || ' tipo=' || (select x->'shipment'->>'kind' from jsonb_array_elements(l) x where x->>'id' = s1::text);
  perform delivery_set_status(s1, 'dispatched');
  r := r || ' | cobra de mas: ' || pg_temp.try(format('select delivery_set_status(%L, %L, 20)', s1, 'delivered'));
  perform delivery_set_status(s1, 'delivered', 15);
  r := r || ' | entregado: ' || (select delivery_status from orders where id = s1) || ' efectivo=' || (select amount from delivery_cash where order_id = s1);
  perform delivery_set_status(s2, 'dispatched');
  r := r || ' | flete pagado cobra: ' || pg_temp.try(format('select delivery_set_status(%L, %L, 1)', s2, 'delivered'));

  -- La caja recibe el efectivo del envío
  perform pg_temp.as_user(ow);
  perform delivery_cash_receive(s1, 15);
  r := r || ' | caja: saldo envio=' || (select sum(i.amount - installment_paid(i.id)) from installments i where i.order_id = s1);

  -- La empresa apaga Carga por viaje para recepción
  update organizations set role_permissions = coalesce(role_permissions, '{}'::jsonb) || '{"reception": {"transport.freight": false}}' where id = o;
  perform pg_temp.as_user(rc);
  f := transport_form(br);
  r := r || ' | sin flete: form=' || (f->'can'->>'freight') || ' ' || pg_temp.try(format('select transport_shipment_create(%L, %L::jsonb, gen_random_uuid())', br,
         jsonb_build_object('kind', 'freight', 'payer', 'recipient', 'price', '300', 'cargo', 'Muebles', 'recipient', 'Ana', 'drop', 'Calle 1')));

  -- Una tienda no tiene envíos de transporte
  perform pg_temp.as_user(ow);
  update companies set business_categories = array['clothing'] where id = c;
  r := r || ' | tienda: ' || pg_temp.try(format('select transport_form(%L)', br));
  perform set_config('prueba.resultado', 'R: ' || r, true);
end $t$;
select current_setting('prueba.resultado') as resultado;
rollback;
