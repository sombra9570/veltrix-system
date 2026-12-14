-- Distribuidora mayorista: Preventa y Autoventa del vendedor (se deshace sola). Esperado:
-- panel vendedor: t t | autoventa: counter | preventa: field_presale pending | preventa sin cliente: PRESALE_CUSTOMER |
-- sin preventa: PRESALE_OFF | sin autoventa: VAN_SALE_OFF | en despacho: preventa=true | entregado: delivered |
-- tienda sin autoventa: counter | tienda preventa: PRESALE_OFF
begin;
do $t$
declare ow uuid := gen_random_uuid(); vd uuid := gen_random_uuid();
        o uuid; c uuid; br uuid; cu uuid; prod uuid; s uuid; q jsonb; r text := '';
begin
  execute $f$ create or replace function pg_temp.as_user(u uuid) returns void language sql as $$ select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true) $$ $f$;
  execute $f$ create or replace function pg_temp.try(q text) returns text language plpgsql as $$ declare v text; begin execute q into v; return coalesce(v, 'ok'); exception when others then return sqlerrm; end $$ $f$;
  insert into auth.users (id, email) values (ow, 'd@pv.test'), (vd, 'v@pv.test');
  perform pg_temp.as_user(ow);
  perform create_organization('PV', 'd@pv.test', 'pro', 'Dueño', 'PV', 'BO', 'BOB', null);
  select org_id into o from profiles where id = ow; select id into c from companies where org_id = o limit 1;
  update companies set business_categories = array['wholesale'] where id = c;
  br := bootstrap_company(c, company_modules(c));
  insert into profiles (id, org_id, full_name, email) values (vd, o, 'Venta', 'v@pv.test') on conflict (id) do update set org_id = excluded.org_id;
  insert into memberships (org_id, user_id, company_id, branch_id, role) values (o, vd, c, br, 'vendor');
  insert into customers (branch_id, name) values (br, 'Bodega Prueba') returning id into cu;
  insert into products (org_id, company_id, name, sku, unit_price, currency, product_type, track_stock)
  values (o, c, 'Caja de prueba', 'PV1', 100, 'BOB', 'good', false) returning id into prod;
  update branches set dispatch_since = now() - interval '1 hour' where id = br;

  r := 'panel vendedor: ' || ('sales.presale' = any(role_offered_keys('vendor'))) || ' ' || ('sales.van_sale' = any(perm_catalog()));
  perform pg_temp.as_user(vd);
  s := create_sale_idem(br, jsonb_build_array(jsonb_build_object('product_id', prod, 'qty', 1)), null, 0, gen_random_uuid());
  r := r || ' | autoventa: ' || (select order_type from orders where id = s);
  s := create_sale_idem(br, jsonb_build_array(jsonb_build_object('product_id', prod, 'qty', 2)), null, 0, gen_random_uuid(), null, 'field_presale', null, null, null, null, cu);
  r := r || ' | preventa: ' || (select order_type || ' ' || delivery_status from orders where id = s);
  r := r || ' | preventa sin cliente: ' || pg_temp.try(format('select create_sale_idem(%L, %L::jsonb, null, 0, gen_random_uuid(), null, %L)', br,
            jsonb_build_array(jsonb_build_object('product_id', prod, 'qty', 1)), 'field_presale'));

  update organizations set role_permissions = coalesce(role_permissions, '{}'::jsonb) || '{"vendor": {"sales.presale": false, "sales.van_sale": false}}' where id = o;
  r := r || ' | sin preventa: ' || pg_temp.try(format('select create_sale_idem(%L, %L::jsonb, null, 0, gen_random_uuid(), null, %L, null, null, null, null, %L)', br,
            jsonb_build_array(jsonb_build_object('product_id', prod, 'qty', 1)), 'field_presale', cu));
  r := r || ' | sin autoventa: ' || pg_temp.try(format('select create_sale_idem(%L, %L::jsonb, null, 0, gen_random_uuid())', br,
            jsonb_build_array(jsonb_build_object('product_id', prod, 'qty', 1))));

  perform pg_temp.as_user(ow);
  q := dispatch_queue(br);
  r := r || ' | en despacho: preventa=' || coalesce((select x->>'presale' from jsonb_array_elements(q->'orders') x where x->>'id' = s::text), 'falta');
  perform dispatch_mark(s);
  r := r || ' | entregado: ' || (select delivery_status from orders where id = s);

  -- Una tienda no usa estos permisos: vende como siempre y no tiene preventa
  update companies set business_categories = array['clothing'] where id = c;
  perform pg_temp.as_user(vd);
  s := create_sale_idem(br, jsonb_build_array(jsonb_build_object('product_id', prod, 'qty', 1)), null, 0, gen_random_uuid());
  r := r || ' | tienda sin autoventa: ' || (select order_type from orders where id = s);
  r := r || ' | tienda preventa: ' || pg_temp.try(format('select create_sale_idem(%L, %L::jsonb, null, 0, gen_random_uuid(), null, %L, null, null, null, null, %L)', br,
            jsonb_build_array(jsonb_build_object('product_id', prod, 'qty', 1)), 'field_presale', cu));
  perform set_config('prueba.resultado', 'R: ' || r, true);
end $t$;
select current_setting('prueba.resultado') as resultado;
rollback;
