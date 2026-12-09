-- Recetas e insumos (se deshace sola). Esperado: insumo: ingredient stock=true vendible=false |
-- admin: Pique macho costo receta=15.55 n=2 insumos en lista=2 | insumo en Vender: 0 |
-- tras vender 2: carne=9.500 papa=19.400 | receta de sí mismo: RECIPE_INVALID
begin;
do $t$
declare ow uuid := gen_random_uuid(); o uuid; c uuid; br uuid; carne uuid; papa uuid; plato uuid; r text := ''; e text; j jsonb;
begin
  execute $f$ create or replace function pg_temp.as_user(u uuid) returns void language sql as $$ select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true) $$ $f$;
  execute $f$ create or replace function pg_temp.try(q text) returns text language plpgsql as $$ begin execute q; return ''; exception when others then return sqlerrm; end $$ $f$;
  insert into auth.users (id, email) values (ow, 'd@rec.test');
  perform pg_temp.as_user(ow);
  perform create_organization('Rec', 'd@rec.test', 'pro', 'Dueño', 'Rec', 'BO', 'BOB', null);
  select org_id into o from profiles where id = ow; select id into c from companies where org_id = o limit 1;
  update companies set business_categories = array['restaurant'] where id = c;
  br := bootstrap_company(c, array['restaurant','inventory']);
  carne := save_product(null, c, 'Carne de res', 0, 'ingredient', true, null, 'kg', true);
  papa := save_product(null, c, 'Papa', 0, 'ingredient', false, null, 'kg', true);
  plato := save_product(null, c, 'Pique macho', 60, 'good', false, null, 'unid', true);
  r := r || 'insumo: ' || (select product_type || ' stock=' || track_stock || ' vendible=' || is_sellable from products where id = papa);
  perform set_product_cost(carne, 55); perform set_product_cost(papa, 6);
  perform inv_receive(br, null, jsonb_build_array(jsonb_build_object('product_id', carne, 'qty', 10, 'cost', 55), jsonb_build_object('product_id', papa, 'qty', 20, 'cost', 6)), null, null);
  perform save_product_recipe(plato, jsonb_build_array(jsonb_build_object('ingredient_id', carne, 'qty', 0.25), jsonb_build_object('ingredient_id', papa, 'qty', 0.3)));
  j := products_admin(c);
  r := r || ' | admin: ' || (select x->>'name' || ' costo receta=' || (x->>'recipe_cost') || ' n=' || (x->>'recipe_n') from jsonb_array_elements(j->'products') x where x->>'id' = plato::text)
         || ' insumos en lista=' || (select count(*) from jsonb_array_elements(j->'products') x where x->>'type' = 'ingredient');
  r := r || ' | insumo en Vender: ' || (select count(*) from jsonb_array_elements(pos_catalog(br)) x where x->>'id' = carne::text);
  perform create_sale(br, jsonb_build_array(jsonb_build_object('product_id', plato, 'qty', 2)), null, 0);
  r := r || ' | tras vender 2: carne=' || (select qty from stock_levels s join warehouses w on w.id = s.warehouse_id where w.branch_id = br and s.product_id = carne)
         || ' papa=' || (select qty from stock_levels s join warehouses w on w.id = s.warehouse_id where w.branch_id = br and s.product_id = papa);
  r := r || ' | receta de sí mismo: ' || pg_temp.try(format('select save_product_recipe(%L, %L::jsonb)', plato, jsonb_build_array(jsonb_build_object('ingredient_id', plato, 'qty', 1))));
  perform set_config('prueba.resultado', 'R: ' || r, true);
end $t$;
select current_setting('prueba.resultado') as resultado;
rollback;
