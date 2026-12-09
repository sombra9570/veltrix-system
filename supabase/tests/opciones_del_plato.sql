-- Opciones del plato (se deshace sola). Esperado: "R: grupos=2 catálogo mods=2 | sin término: OPTIONS_REQUIRED:Bife |
-- con opciones: [] Bife · Jugoso, Queso, Huevo a 68.00 mods=3 | ... | dos términos: OPTIONS_INVALID:Bife |
-- venta mostrador -10%: [] 58.50 ... | editar quitando una: [] opciones=2 | mozo crea grupo: PERM_DENIED"
begin;
do $t$
declare ow uuid := gen_random_uuid(); w1 uuid := gen_random_uuid(); o uuid; c uuid; br uuid; t1 uuid; plato uuid; g1 uuid; g2 uuid; j jsonb;
  o1 uuid; e text; r text := ''; jug uuid; apunto uuid; queso uuid; huevo uuid; oi record;
begin
  execute $f$ create or replace function pg_temp.as_user(u uuid) returns void language sql as $$ select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true) $$ $f$;
  execute $f$ create or replace function pg_temp.try(q text) returns text language plpgsql as $$ begin execute q; return ''; exception when others then return sqlerrm; end $$ $f$;
  insert into auth.users (id, email) values (ow, 'd@mods.test'), (w1, 'm@mods.test');
  perform pg_temp.as_user(ow);
  perform create_organization('Mods', 'd@mods.test', 'pro', 'Dueño', 'Mods', 'BO', 'BOB', null);
  select org_id into o from profiles where id = ow; select id into c from companies where org_id = o limit 1;
  update companies set business_categories = array['restaurant'] where id = c;
  br := bootstrap_company(c, array['restaurant','inventory']);
  perform set_org_service(o, 'mods', true); -- servicio encendido por el administrador
  insert into profiles (id, org_id, full_name, email) values (w1, o, 'Mozo', 'm@mods.test') on conflict (id) do update set org_id = excluded.org_id;
  insert into memberships (org_id, user_id, company_id, branch_id, role) values (o, w1, c, br, 'waiter');
  insert into products (org_id, company_id, name, sku, unit_price, currency, product_type, kitchen_station, track_stock)
  values (o, c, 'Bife', 'B1', 60, 'BOB', 'good', 'cocina', false) returning id into plato;
  perform save_table(null, br, 'Mesa 1', 4, null, true); select id into t1 from dining_tables where branch_id = br;
  g1 := save_modifier_group(c, null, 'Término', 1, 1, '[{"name":"Jugoso"},{"name":"A punto"},{"name":"Bien cocido"}]', array[plato]);
  g2 := save_modifier_group(c, null, 'Extras', 0, 3, '[{"name":"Queso","price":5},{"name":"Huevo","price":3}]', array[plato]);
  j := modifier_groups_admin(c);
  r := r || 'grupos=' || jsonb_array_length(j) || ' ';
  select id into jug from modifier_options where group_id = g1 and name = 'Jugoso';
  select id into apunto from modifier_options where group_id = g1 and name = 'A punto';
  select id into queso from modifier_options where group_id = g2 and name = 'Queso';
  select id into huevo from modifier_options where group_id = g2 and name = 'Huevo';
  r := r || 'catálogo mods=' || (select jsonb_array_length(x->'mods') from jsonb_array_elements(pos_catalog(br)) x where x->>'id' = plato::text) || ' ';
  perform pg_temp.as_user(w1);
  o1 := open_table_order(t1, 2);
  e := pg_temp.try(format('select add_table_items(%L, %L::jsonb, null)', o1, jsonb_build_array(jsonb_build_object('product_id', plato, 'qty', 1))));
  r := r || '| sin término: ' || e;
  e := pg_temp.try(format('select add_table_items(%L, %L::jsonb, null)', o1, jsonb_build_array(jsonb_build_object('product_id', plato, 'qty', 2, 'options', jsonb_build_array(jug, queso, huevo)))));
  select description, unit_price into oi from order_items where order_id = o1;
  r := r || ' | con opciones: [' || e || '] ' || oi.description || ' a ' || oi.unit_price || ' mods=' || (select count(*) from order_item_modifiers m join order_items i on i.id = m.order_item_id where i.order_id = o1);
  r := r || ' | cocina: ' || (select description || '/' || coalesce(modifiers, '-') from get_kitchen_queue(br, null) limit 1);
  e := pg_temp.try(format('select add_table_items(%L, %L::jsonb, null)', o1, jsonb_build_array(jsonb_build_object('product_id', plato, 'qty', 1, 'options', jsonb_build_array(jug, apunto)))));
  r := r || ' | dos términos: ' || e;
  perform pg_temp.as_user(ow);
  e := pg_temp.try(format('select create_sale(%L, %L::jsonb, null, 10)', br, jsonb_build_array(jsonb_build_object('product_id', plato, 'qty', 1, 'options', jsonb_build_array(jug, queso)))));
  r := r || ' | venta mostrador -10%: [' || e || '] ' || (select oi2.unit_price || ' ' || oi2.description from order_items oi2 join orders x on x.id = oi2.order_id where x.branch_id = br and x.order_type = 'counter' limit 1);
  e := pg_temp.try(format('select save_modifier_group(%L, %L, %L, 1, 1, %L::jsonb, null)', c, g1, 'Término', '[{"name":"Jugoso","id":"' || jug || '"},{"name":"A punto"}]'));
  r := r || ' | editar quitando una: [' || e || '] opciones=' || (select count(*) from modifier_options where group_id = g1);
  perform pg_temp.as_user(w1);
  e := pg_temp.try(format('select save_modifier_group(%L, null, %L, 0, 1, %L::jsonb, null)', c, 'X', '[{"name":"a"}]'));
  r := r || ' | mozo crea grupo: ' || e;
  perform set_config('prueba.resultado', 'R: ' || r, true);
end $t$;
select current_setting('prueba.resultado') as resultado;
rollback;
