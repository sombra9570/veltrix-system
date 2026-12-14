-- Liberar mesa (se deshace sola). Esperado:
-- mozo release=true caja release=true encargado release=true | vacía: ok libre=true | sin preparar: ok libre=true platos=1 anulados=1 |
-- en cocina, mozo: PERM_DENIED sigue=draft | dueño: ok estado=cancelled anulados=1 libre=true | cobrada: libre=true
begin;
do $t$
declare ow uuid := gen_random_uuid(); w1 uuid := gen_random_uuid(); ca uuid := gen_random_uuid(); o uuid; c uuid; br uuid; t1 uuid;
  a uuid; o1 uuid; r text := ''; j jsonb; free_ boolean;
begin
  execute $f$ create or replace function pg_temp.as_user(u uuid) returns void language sql as $$ select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true) $$ $f$;
  execute $f$ create or replace function pg_temp.try(q text) returns text language plpgsql as $$ begin execute q; return 'ok'; exception when others then return sqlerrm; end $$ $f$;
  insert into auth.users (id, email) values (ow, 'd@rel.test'), (w1, 'm@rel.test'), (ca, 'c@rel.test');
  perform pg_temp.as_user(ow);
  perform create_organization('Rel', 'd@rel.test', 'pro', 'Dueño', 'Rel', 'BO', 'BOB', null);
  select org_id into o from profiles where id = ow; select id into c from companies where org_id = o limit 1;
  update companies set business_categories = array['restaurant'] where id = c;
  br := bootstrap_company(c, array['restaurant','inventory','finance']);
  insert into profiles (id, org_id, full_name, email) values (w1, o, 'Mozo', 'm@rel.test'), (ca, o, 'Caja', 'c@rel.test') on conflict (id) do update set org_id = excluded.org_id;
  insert into memberships (org_id, user_id, company_id, branch_id, role) values (o, w1, c, br, 'waiter'), (o, ca, c, br, 'cashier');
  insert into products (org_id, company_id, name, sku, unit_price, currency, product_type, track_stock) values (o, c, 'Plato A', 'A', 50, 'BOB', 'good', false) returning id into a;
  perform save_table(null, br, 'Mesa 1', 4, null, true);
  select id into t1 from dining_tables where branch_id = br and name = 'Mesa 1';
  j := permissions_admin(o);
  r := 'mozo release=' || coalesce(j->'roles'->'waiter'->>'tables.release','-') || ' caja release=' || coalesce(j->'roles'->'cashier'->>'tables.release','-')
       || ' encargado release=' || coalesce(j->'roles'->'supervisor'->>'tables.release','-');
  perform pg_temp.as_user(w1);
  o1 := open_table_order(t1, 2);
  r := r || ' | vacía: ' || pg_temp.try(format('select release_table(%L)', o1));
  select (x->>'order_id') is null into free_ from jsonb_array_elements(tables_board(br)) x where (x->>'id')::uuid = t1;
  r := r || ' libre=' || free_;
  o1 := open_table_order(t1, 2);
  perform add_table_items(o1, jsonb_build_array(jsonb_build_object('product_id', a, 'qty', 2)), null);
  r := r || ' | sin preparar: ' || pg_temp.try(format('select release_table(%L)', o1));
  select (x->>'order_id') is null into free_ from jsonb_array_elements(tables_board(br)) x where (x->>'id')::uuid = t1;
  r := r || ' libre=' || free_ || ' platos=' || (select count(*) from order_items where order_id = o1)
         || ' anulados=' || (select count(*) from order_items where order_id = o1 and kitchen_status = 'cancelled');
  o1 := open_table_order(t1, 2);
  perform add_table_items(o1, jsonb_build_array(jsonb_build_object('product_id', a, 'qty', 1)), null);
  update order_items set kitchen_status = 'preparing' where order_id = o1;
  r := r || ' | en cocina, mozo: ' || pg_temp.try(format('select release_table(%L)', o1));
  r := r || ' sigue=' || (select status from orders where id = o1);
  perform pg_temp.as_user(ow);
  r := r || ' | dueño: ' || pg_temp.try(format('select release_table(%L)', o1));
  r := r || ' estado=' || (select status from orders where id = o1)
         || ' anulados=' || (select count(*) from order_items where order_id = o1 and kitchen_status = 'cancelled');
  select (x->>'order_id') is null into free_ from jsonb_array_elements(tables_board(br)) x where (x->>'id')::uuid = t1;
  r := r || ' libre=' || free_;
  o1 := open_table_order(t1, 2);
  perform add_table_items(o1, jsonb_build_array(jsonb_build_object('product_id', a, 'qty', 1)), null);
  perform close_table(o1, 0, 0);
  select (x->>'order_id') is null into free_ from jsonb_array_elements(tables_board(br)) x where (x->>'id')::uuid = t1;
  r := r || ' | cobrada: libre=' || free_;
  perform set_config('prueba.resultado', 'R: ' || r, true);
end $t$;
select current_setting('prueba.resultado') as resultado;
rollback;
