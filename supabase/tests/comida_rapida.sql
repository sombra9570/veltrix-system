-- Cocina/bar, combos y número de pedido (se deshace sola). Esperado:
-- estación rara: Estación inválida | combo: combo vendible=true en catálogo=1 | números: 1,2 | mesa sin número: null |
-- cocina: #1 Jugo natural (bar); #1 Hamburguesa (cocina); #2 Combo 1 (cocina); Mesa 1 Hamburguesa (cocina) | solo bar: 1 |
-- mesa cerrada, cocina avanza: [] | listos: [{... "no": 1 ...}] | tras entregar: []
begin;
do $t$
declare ow uuid := gen_random_uuid(); ki uuid := gen_random_uuid(); o uuid; c uuid; br uuid; burger uuid; jugo uuid; combo uuid; s1 uuid; s2 uuid; r text := ''; it uuid; t1 uuid; o3 uuid;
begin
  execute $f$ create or replace function pg_temp.as_user(u uuid) returns void language sql as $$ select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true) $$ $f$;
  execute $f$ create or replace function pg_temp.try(q text) returns text language plpgsql as $$ begin execute q; return ''; exception when others then return sqlerrm; end $$ $f$;
  insert into auth.users (id, email) values (ow, 'd@ff.test'), (ki, 'k@ff.test');
  perform pg_temp.as_user(ow);
  perform create_organization('FF', 'd@ff.test', 'pro', 'Dueño', 'FF', 'BO', 'BOB', null);
  select org_id into o from profiles where id = ow; select id into c from companies where org_id = o limit 1;
  update companies set business_categories = array['fast_food'] where id = c;
  br := bootstrap_company(c, array['restaurant','inventory']);
  insert into profiles (id, org_id, full_name, email) values (ki, o, 'Cocina', 'k@ff.test') on conflict (id) do update set org_id = excluded.org_id;
  insert into memberships (org_id, user_id, company_id, branch_id, role) values (o, ki, c, br, 'kitchen');
  burger := save_product(null, c, 'Hamburguesa', 25, 'good', false, null, 'unid', true);
  jugo := save_product(null, c, 'Jugo natural', 10, 'good', false, null, 'unid', true);
  combo := save_product(null, c, 'Combo 1', 32, 'combo', false, null, 'unid', true);
  perform set_product_station(burger, 'cocina'); perform set_product_station(jugo, 'bar'); perform set_product_station(combo, 'cocina');
  r := r || 'estación rara: ' || pg_temp.try(format('select set_product_station(%L, %L)', burger, 'parrilla'))
         || ' | combo: ' || (select product_type || ' vendible=' || is_sellable from products where id = combo)
         || ' en catálogo=' || (select count(*) from jsonb_array_elements(pos_catalog(br)) x where x->>'id' = combo::text);
  s1 := create_sale(br, jsonb_build_array(jsonb_build_object('product_id', burger, 'qty', 1), jsonb_build_object('product_id', jugo, 'qty', 1)), null, 0);
  s2 := create_sale(br, jsonb_build_array(jsonb_build_object('product_id', combo, 'qty', 1)), null, 0);
  r := r || ' | números: ' || order_ticket(s1) || ',' || order_ticket(s2);
  perform save_table(null, br, 'Mesa 1', 4, null, true); select id into t1 from dining_tables where branch_id = br;
  o3 := open_table_order(t1, 2);
  perform add_table_items(o3, jsonb_build_array(jsonb_build_object('product_id', burger, 'qty', 1)), null);
  perform close_table(o3, 0, 0);
  r := r || ' | mesa sin número: ' || coalesce((select ticket_no::text from orders where id = o3), 'null');
  perform pg_temp.as_user(ki);
  r := r || ' | cocina: ' || (select string_agg(coalesce(table_name, '#' || ticket_no) || ' ' || description || ' (' || station || ')', '; ' order by created_at) from get_kitchen_queue(br, null))
         || ' | solo bar: ' || (select count(*) from get_kitchen_queue(br, 'bar'));
  for it in select item_id from get_kitchen_queue(br, null) q where q.order_id = s1 loop
    perform set_kitchen_item_status(it, 'ready');
  end loop;
  r := r || ' | mesa cerrada, cocina avanza: [' || pg_temp.try(format('select set_kitchen_item_status(%L, %L)', (select item_id from get_kitchen_queue(br, null) q where q.order_id = o3 limit 1), 'preparing')) || ']';
  perform pg_temp.as_user(ow);
  r := r || ' | listos: ' || ready_orders(br)::text;
  perform serve_order(s1);
  r := r || ' | tras entregar: ' || ready_orders(br)::text;
  perform set_config('prueba.resultado', 'R: ' || r, true);
end $t$;
select current_setting('prueba.resultado') as resultado;
rollback;
