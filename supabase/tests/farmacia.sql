-- Farmacia: vencidos y lotes retirados, número de lote, principio activo, receta, controlados y caja (se deshace sola). Esperado:
-- permisos: catalogo=true vendedor dispensa=true vendedor libro=false dispensa vendedor=false dispensa supervisor=true retirar almacenero=true |
-- catalogo: stock=30 principio=Paracetamol caja=10 |
-- vende 25: ok lote B=5 | vende 10: LOT_EXPIRED:Paracetamol |
-- caja: 30.00 desc=Ibuprofeno (x10) stock=80 | caja 1,5: QTY_WHOLE:Ibuprofeno | sin caja: PACK_NONE:Paracetamol |
-- retirar vendedor: PERM_DENIED | sin motivo: LOT_BLOCK_REASON | retirado: LOT_BLOCKED:Ibuprofeno lista=IB9 true | habilitado: ok |
-- receta: RX_NEEDED:Amoxicilina | con receta: R-77 Dr. Rojas 12 | controlado vendedor: CONTROLLED_OFF | sin paciente: RX_PATIENT:Clonazepam |
-- libro: 1 Ana Pérez | libro vendedor: PERM_DENIED | salida vencido: A=0 B=5 | credito caja: 59 |
-- cotizar caja: QUOTE_ITEM | controlado pide receta: true | caja incompleta: PACK_INCOMPLETE
begin;
do $t$
declare ow uuid := gen_random_uuid(); vd uuid := gen_random_uuid();
        o uuid; c uuid; br uuid; cu uuid; para uuid; ibu uuid; amox uuid; clon uuid; s uuid; l jsonb; r text := ''; lb uuid;
begin
  execute $f$ create or replace function pg_temp.as_user(u uuid) returns void language sql as $$ select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true) $$ $f$;
  execute $f$ create or replace function pg_temp.try(q text) returns text language plpgsql as $$ declare v text; begin execute q into v; return coalesce(v, 'ok'); exception when others then return sqlerrm; end $$ $f$;
  insert into auth.users (id, email) values (ow, 'd@fa.test'), (vd, 'v@fa.test');
  perform pg_temp.as_user(ow);
  perform create_organization('FA', 'd@fa.test', 'pro', 'Dueño', 'FA', 'BO', 'BOB', null);
  select org_id into o from profiles where id = ow; select id into c from companies where org_id = o limit 1;
  update companies set business_categories = array['pharmacy'] where id = c;
  br := bootstrap_company(c, company_modules(c));
  update organizations set uses_credit = true where id = o;
  insert into profiles (id, org_id, full_name, email) values (vd, o, 'Vendedor', 'v@fa.test')
    on conflict (id) do update set org_id = excluded.org_id;
  insert into memberships (org_id, user_id, company_id, branch_id, role) values (o, vd, c, br, 'vendor');
  insert into customers (branch_id, name) values (br, 'Cliente Crédito') returning id into cu;
  perform inv_settings_set(br, 'avg', true);

  r := 'permisos: catalogo=' || ('sales.controlled' = any(perm_catalog()) and 'inv.controlled_book' = any(perm_catalog()) and 'inv.lot_block' = any(perm_catalog()))
       || ' vendedor dispensa=' || ('sales.controlled' = any(role_offered_keys('vendor')))
       || ' vendedor libro=' || ('inv.controlled_book' = any(role_offered_keys('vendor')))
       || ' dispensa vendedor=' || perm_default('vendor', 'sales.controlled') || ' dispensa supervisor=' || perm_default('supervisor', 'sales.controlled')
       || ' retirar almacenero=' || perm_default('storekeeper', 'inv.lot_block');

  para := save_product(null, c, 'Paracetamol', 1, 'good', true, null, 'unid', true);
  perform set_product_pharma_info(para, 'Paracetamol', 'Bagó', false, false, null, null);
  ibu := save_product(null, c, 'Ibuprofeno', 2, 'good', true, null, 'unid', true);
  perform set_product_pharma_info(ibu, 'Ibuprofeno', null, false, false, 10, 15);
  amox := save_product(null, c, 'Amoxicilina', 3, 'good', true, null, 'unid', true);
  perform set_product_pharma_info(amox, 'Amoxicilina', null, true, false, null, null);
  clon := save_product(null, c, 'Clonazepam', 4, 'good', true, null, 'unid', true);
  perform set_product_pharma_info(clon, 'Clonazepam', null, false, true, null, null);
  -- Paracetamol: lote A vencido (20) y lote B vigente (30)
  perform inv_receive(br, null, jsonb_build_array(jsonb_build_object('product_id', para, 'qty', 20, 'cost', 0.5, 'expires', current_date - 5, 'lot', 'A1')), null, null);
  perform inv_receive(br, null, jsonb_build_array(jsonb_build_object('product_id', para, 'qty', 30, 'cost', 0.5, 'expires', current_date + 200, 'lot', 'B2'),
                                                  jsonb_build_object('product_id', ibu, 'qty', 100, 'cost', 1, 'lot', 'IB9'),
                                                  jsonb_build_object('product_id', amox, 'qty', 50, 'cost', 1),
                                                  jsonb_build_object('product_id', clon, 'qty', 50, 'cost', 1)), null, null);

  perform pg_temp.as_user(vd);
  l := (select e from jsonb_array_elements(pos_catalog(br)) e where e->>'id' = para::text);
  r := r || ' | catalogo: stock=' || (l->>'stock') || ' principio=' || (l->>'ingredient')
       || ' caja=' || (select e->'pack'->>'units' from jsonb_array_elements(pos_catalog(br)) e where e->>'id' = ibu::text);
  s := create_sale(br, jsonb_build_array(jsonb_build_object('product_id', para, 'qty', 25, 'price', 1)), null);
  r := r || ' | vende 25: ok lote B=' || (select qty_left from stock_lots where product_id = para and lot_code = 'B2');
  r := r || ' | vende 10: ' || pg_temp.try(format('select create_sale(%L, %L::jsonb, null)', br, jsonb_build_array(jsonb_build_object('product_id', para, 'qty', 10))));

  s := create_sale(br, jsonb_build_array(jsonb_build_object('product_id', ibu, 'qty', 2, 'price', 15, 'tier', 'pack')), null);
  r := r || ' | caja: ' || (select total_amount from orders where id = s) || ' desc=' || (select description from order_items where order_id = s)
       || ' stock=' || (select qty from stock_levels where product_id = ibu and warehouse_id = default_warehouse(br))::int;
  r := r || ' | caja 1,5: ' || pg_temp.try(format('select create_sale(%L, %L::jsonb, null)', br, jsonb_build_array(jsonb_build_object('product_id', ibu, 'qty', 1.5, 'tier', 'pack'))));
  r := r || ' | sin caja: ' || pg_temp.try(format('select create_sale(%L, %L::jsonb, null)', br, jsonb_build_array(jsonb_build_object('product_id', para, 'qty', 1, 'tier', 'pack'))));

  -- Retiro del lote IB9
  select id into lb from stock_lots where product_id = ibu and lot_code = 'IB9';
  r := r || ' | retirar vendedor: ' || pg_temp.try(format('select inv_lot_block(%L, true, %L)', lb, 'Alerta'));
  perform pg_temp.as_user(ow);
  r := r || ' | sin motivo: ' || pg_temp.try(format('select inv_lot_block(%L, true, null)', lb));
  perform inv_lot_block(lb, true, 'Alerta sanitaria');
  perform pg_temp.as_user(vd);
  r := r || ' | retirado: ' || pg_temp.try(format('select create_sale(%L, %L::jsonb, null)', br, jsonb_build_array(jsonb_build_object('product_id', ibu, 'qty', 1))));
  perform pg_temp.as_user(ow);
  l := (select e from jsonb_array_elements(inv_lots_list(br)) e where e->>'id' = lb::text);
  r := r || ' lista=' || (l->>'lot') || ' ' || (l->>'blocked');
  perform inv_lot_block(lb, false, null);
  perform pg_temp.as_user(vd);
  r := r || ' | habilitado: ' || case when pg_temp.try(format('select create_sale(%L, %L::jsonb, null)::text', br, jsonb_build_array(jsonb_build_object('product_id', ibu, 'qty', 1)))) ~ '^[0-9a-f-]{36}$' then 'ok' else 'error' end;

  -- Receta
  r := r || ' | receta: ' || pg_temp.try(format('select create_sale(%L, %L::jsonb, null)', br, jsonb_build_array(jsonb_build_object('product_id', amox, 'qty', 12))));
  s := create_sale(br, jsonb_build_array(jsonb_build_object('product_id', amox, 'qty', 12, 'rx', jsonb_build_object('no', 'R-77', 'doctor', 'Dr. Rojas'))), null);
  l := receipt_data(s);
  r := r || ' | con receta: ' || (l->'items'->0->'rx'->>'no') || ' ' || (l->'items'->0->'rx'->>'doctor') || ' ' || (select qty::int from dispensations where order_id = s);
  r := r || ' | controlado vendedor: ' || pg_temp.try(format('select create_sale(%L, %L::jsonb, null)', br,
         jsonb_build_array(jsonb_build_object('product_id', clon, 'qty', 1, 'rx', jsonb_build_object('no', 'C-1', 'doctor', 'Dra. Paz', 'patient', 'Ana Pérez')))));
  perform pg_temp.as_user(ow);
  r := r || ' | sin paciente: ' || pg_temp.try(format('select create_sale(%L, %L::jsonb, null)', br,
         jsonb_build_array(jsonb_build_object('product_id', clon, 'qty', 1, 'rx', jsonb_build_object('no', 'C-1', 'doctor', 'Dra. Paz')))));
  s := create_sale(br, jsonb_build_array(jsonb_build_object('product_id', clon, 'qty', 1, 'rx', jsonb_build_object('no', 'C-1', 'doctor', 'Dra. Paz', 'patient', 'Ana Pérez'))), null);
  l := controlled_book(br, current_date - 1, current_date + 1);
  r := r || ' | libro: ' || jsonb_array_length(l) || ' ' || (l->0->>'patient');
  perform pg_temp.as_user(vd);
  r := r || ' | libro vendedor: ' || pg_temp.try(format('select controlled_book(%L, %L, %L)::text', br, current_date, current_date));

  -- Salida por vencido: sale primero el lote vencido
  perform pg_temp.as_user(ow);
  perform inv_out(br, para, 20, 'Vencido', 'expired');
  r := r || ' | salida vencido: A=' || (select qty_left::int from stock_lots where product_id = para and lot_code = 'A1')
       || ' B=' || (select qty_left::int from stock_lots where product_id = para and lot_code = 'B2');

  -- A crédito por caja
  perform create_credit_sale(br, cu, jsonb_build_array(jsonb_build_object('product_id', ibu, 'qty', 2, 'tier', 'pack')), 2, 30, current_date + 30);
  r := r || ' | credito caja: ' || (select qty from stock_levels where product_id = ibu and warehouse_id = default_warehouse(br))::int;

  r := r || ' | cotizar caja: ' || pg_temp.try(format('select save_quote(%L, %L::jsonb)', br, jsonb_build_array(jsonb_build_object('product_id', ibu, 'qty', 1, 'tier', 'pack'))));
  r := r || ' | controlado pide receta: ' || (select rx_required from products where id = clon);
  r := r || ' | caja incompleta: ' || pg_temp.try(format('select set_product_pharma_info(%L, null, null, false, false, 10, null)', para));
  perform set_config('prueba.resultado', 'R: ' || r, true);
end $t$;
select current_setting('prueba.resultado') as resultado;
rollback;
