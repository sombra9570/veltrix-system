-- Ferretería: venta fraccionada, código de barras, precio por mayor y cotizaciones (se deshace sola). Esperado:
-- permisos: catalogo=true vendedor=true cajero=true cotizar vendedor=true mayor vendedor=false mayor supervisor=true |
-- codigo repetido: BARCODE_TAKEN | catalogo vendedor: mayor=null fracc=true codigo=7790001 |
-- 2,5 m: 12.50 | martillo 1,5: QTY_WHOLE:Martillo | mayor vendedor: WHOLESALE_OFF | dueño por mayor: 84.00 |
-- precio visto: 42.00 inventado: 45.00 | sin precio por mayor: WHOLESALE_NONE:Clavos |
-- cotizacion: n=1 total=150.00 n2=2 lista=2 open | cotizada a 50: 150.00 estado=converted | otra vez: QUOTE_CLOSED |
-- vencida: QUOTE_EXPIRED expired | anulada: cancelled | anular otra vez: QUOTE_CLOSED | recibo: n=1 items=2 |
-- credito 1,5: QTY_WHOLE:Martillo | stock cable: 87.500 | sin cotizar: QUOTE_OFF QUOTE_OFF
begin;
do $t$
declare ow uuid := gen_random_uuid(); vd uuid := gen_random_uuid();
        o uuid; c uuid; br uuid; cu uuid; cable uuid; mart uuid; clavo uuid; s uuid; q1 jsonb; q2 jsonb; l jsonb; r text := '';
begin
  execute $f$ create or replace function pg_temp.as_user(u uuid) returns void language sql as $$ select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true) $$ $f$;
  execute $f$ create or replace function pg_temp.try(q text) returns text language plpgsql as $$ declare v text; begin execute q into v; return coalesce(v, 'ok'); exception when others then return sqlerrm; end $$ $f$;
  insert into auth.users (id, email) values (ow, 'd@fe.test'), (vd, 'v@fe.test');
  perform pg_temp.as_user(ow);
  perform create_organization('FE', 'd@fe.test', 'pro', 'Dueño', 'FE', 'BO', 'BOB', null);
  select org_id into o from profiles where id = ow; select id into c from companies where org_id = o limit 1;
  update companies set business_categories = array['hardware'] where id = c;
  br := bootstrap_company(c, company_modules(c));
  update organizations set uses_credit = true where id = o;
  insert into profiles (id, org_id, full_name, email) values (vd, o, 'Vendedor', 'v@fe.test')
    on conflict (id) do update set org_id = excluded.org_id;
  insert into memberships (org_id, user_id, company_id, branch_id, role) values (o, vd, c, br, 'vendor');
  insert into customers (branch_id, name) values (br, 'Constructora Prueba') returning id into cu;

  r := 'permisos: catalogo=' || ('sales.quote' = any(perm_catalog())) || ' vendedor=' || ('sales.wholesale_price' = any(role_offered_keys('vendor')))
       || ' cajero=' || ('sales.quote' = any(role_offered_keys('cashier')))
       || ' cotizar vendedor=' || perm_default('vendor', 'sales.quote') || ' mayor vendedor=' || perm_default('vendor', 'sales.wholesale_price')
       || ' mayor supervisor=' || perm_default('supervisor', 'sales.wholesale_price');

  -- Productos: cable por metro (fraccionado), martillo con código de barras, clavos sin precio por mayor
  cable := save_product(null, c, 'Cable 2,5 mm', 5, 'good', true, null, 'm', true);
  perform set_product_sale_info(cable, null, true, 4);
  mart := save_product(null, c, 'Martillo', 50, 'good', true, null, 'unid', true);
  perform set_product_sale_info(mart, '7790001', false, 42);
  clavo := save_product(null, c, 'Clavos', 1, 'good', true, null, 'unid', true);
  s := save_product(null, c, 'Serrucho', 9, 'good', true, null, 'unid', true);
  r := r || ' | codigo repetido: ' || pg_temp.try(format('select set_product_sale_info(%L, %L, false, null)::text', s, '7790001'));
  perform inv_receive(br, null, jsonb_build_array(jsonb_build_object('product_id', cable, 'qty', 100, 'cost', 3),
                                                  jsonb_build_object('product_id', mart, 'qty', 20, 'cost', 30),
                                                  jsonb_build_object('product_id', clavo, 'qty', 500, 'cost', 0.5)), null, null);

  perform pg_temp.as_user(vd);
  l := (select e from jsonb_array_elements(pos_catalog(br)) e where e->>'id' = mart::text);
  r := r || ' | catalogo vendedor: mayor=' || coalesce(l->>'wholesale', 'null')
       || ' fracc=' || (select e->>'fractional' from jsonb_array_elements(pos_catalog(br)) e where e->>'id' = cable::text) || ' codigo=' || (l->>'barcode');
  s := create_sale(br, jsonb_build_array(jsonb_build_object('product_id', cable, 'qty', 2.5, 'price', 5)), null);
  r := r || ' | 2,5 m: ' || (select total_amount from orders where id = s);
  r := r || ' | martillo 1,5: ' || pg_temp.try(format('select create_sale(%L, %L::jsonb, null)', br, jsonb_build_array(jsonb_build_object('product_id', mart, 'qty', 1.5))));
  r := r || ' | mayor vendedor: ' || pg_temp.try(format('select create_sale(%L, %L::jsonb, null)', br, jsonb_build_array(jsonb_build_object('product_id', mart, 'qty', 1, 'tier', 'wholesale'))));

  perform pg_temp.as_user(ow);
  s := create_sale(br, jsonb_build_array(jsonb_build_object('product_id', mart, 'qty', 2, 'price', 42, 'tier', 'wholesale')), null);
  r := r || ' | dueño por mayor: ' || (select total_amount from orders where id = s);
  -- Sube el precio por mayor: lo que vio el cajero (hace minutos) se respeta; un precio inventado no
  perform set_product_sale_info(mart, '7790001', false, 45);
  s := create_sale(br, jsonb_build_array(jsonb_build_object('product_id', mart, 'qty', 1, 'price', 42, 'tier', 'wholesale')), null);
  r := r || ' | precio visto: ' || (select total_amount from orders where id = s);
  s := create_sale(br, jsonb_build_array(jsonb_build_object('product_id', mart, 'qty', 1, 'price', 10, 'tier', 'wholesale')), null);
  r := r || ' inventado: ' || (select total_amount from orders where id = s);
  r := r || ' | sin precio por mayor: ' || pg_temp.try(format('select create_sale(%L, %L::jsonb, null)', br, jsonb_build_array(jsonb_build_object('product_id', clavo, 'qty', 1, 'tier', 'wholesale'))));

  -- Cotizaciones del vendedor
  perform pg_temp.as_user(vd);
  q1 := save_quote(br, jsonb_build_array(jsonb_build_object('product_id', cable, 'qty', 10, 'price', 5),
                                         jsonb_build_object('product_id', mart, 'qty', 2, 'price', 50)), cu, 15, 'Obra calle 5');
  q2 := save_quote(br, jsonb_build_array(jsonb_build_object('product_id', clavo, 'qty', 100, 'price', 1)), null, 7, null);
  r := r || ' | cotizacion: n=' || (q1->>'number') || ' total=' || (q1->>'total') || ' n2=' || (q2->>'number')
       || ' lista=' || jsonb_array_length(quotes_list(br)) || ' ' || (quotes_list(br)->0->>'status');
  -- El dueño sube el martillo a 60: la cotización vigente se vende a lo cotizado
  perform pg_temp.as_user(ow);
  perform save_product(mart, c, 'Martillo', 60, 'good', true, null, 'unid', true);
  perform pg_temp.as_user(vd);
  s := create_sale(br, (select jsonb_agg(jsonb_build_object('product_id', i->>'product_id', 'qty', i->'qty', 'price', i->'price', 'quote_line', i->>'id'))
                          from jsonb_array_elements((select e->'items' from jsonb_array_elements(quotes_list(br)) e where e->>'id' = q1->>'id')) i), null, 0, null, cu);
  r := r || ' | cotizada a 50: ' || (select total_amount from orders where id = s) || ' estado=' || (select status from quotes where id = (q1->>'id')::uuid);
  r := r || ' | otra vez: ' || pg_temp.try(format('select create_sale(%L, %L::jsonb, null)', br,
         (select jsonb_agg(jsonb_build_object('product_id', product_id, 'qty', qty, 'quote_line', id)) from quote_items where quote_id = (q1->>'id')::uuid)));
  update quotes set valid_until = current_date - 2 where id = (q2->>'id')::uuid;
  r := r || ' | vencida: ' || pg_temp.try(format('select create_sale(%L, %L::jsonb, null)', br,
         (select jsonb_agg(jsonb_build_object('product_id', product_id, 'qty', qty, 'quote_line', id)) from quote_items where quote_id = (q2->>'id')::uuid)))
       || ' ' || (select e->>'status' from jsonb_array_elements(quotes_list(br)) e where e->>'id' = q2->>'id');
  perform cancel_quote((q2->>'id')::uuid);
  r := r || ' | anulada: ' || (select status from quotes where id = (q2->>'id')::uuid)
       || ' | anular otra vez: ' || pg_temp.try(format('select cancel_quote(%L)', q2->>'id'));
  l := quote_receipt_data((q1->>'id')::uuid);
  r := r || ' | recibo: n=' || (l->>'number') || ' items=' || jsonb_array_length(l->'items');

  -- A crédito también se vende entero lo que no es fraccionado
  perform pg_temp.as_user(ow);
  r := r || ' | credito 1,5: ' || pg_temp.try(format('select create_credit_sale(%L, %L, %L::jsonb, 2, 30, %L)', br, cu,
         jsonb_build_array(jsonb_build_object('product_id', mart, 'qty', 1.5)), current_date + 30));
  r := r || ' | stock cable: ' || (select qty from stock_levels where product_id = cable and warehouse_id = default_warehouse(br));

  -- La empresa apaga Cotizar para el vendedor
  update organizations set role_permissions = coalesce(role_permissions, '{}'::jsonb) || '{"vendor": {"sales.quote": false}}' where id = o;
  perform pg_temp.as_user(vd);
  r := r || ' | sin cotizar: ' || pg_temp.try(format('select save_quote(%L, %L::jsonb)', br, jsonb_build_array(jsonb_build_object('product_id', clavo, 'qty', 1))))
       || ' ' || pg_temp.try(format('select quotes_list(%L)::text', br));
  perform set_config('prueba.resultado', 'R: ' || r, true);
end $t$;
select current_setting('prueba.resultado') as resultado;
rollback;
