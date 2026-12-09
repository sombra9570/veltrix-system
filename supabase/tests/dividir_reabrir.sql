-- Dividir y reabrir cuenta (se deshace sola). Esperado:
-- mozo split=true reopen=false | caja split=true reopen=false | encargado reopen=true | separar todo: SPLIT_ALL |
-- separada: confirmed dine_in mesa=true total=55.00 quedan=2 | mozo con descuento: PERM_DENIED | resto -10%: 63.00 |
-- mozo reabre: PERM_DENIED | mesa ocupada: TABLE_BUSY | dueño reabre: vieja=cancelled nueva=draft precios=10.00,50.00 |
-- caja: saldo separada=35.00 | con cobro parcial: REOPEN_PAID
begin;
do $t$
declare ow uuid := gen_random_uuid(); w1 uuid := gen_random_uuid(); ca uuid := gen_random_uuid(); o uuid; c uuid; br uuid; t1 uuid;
  a uuid; b uuid; o1 uuid; s1 uuid; o2 uuid; e text; r text := ''; j jsonb; ids uuid[]; reg uuid; sh uuid;
begin
  execute $f$ create or replace function pg_temp.as_user(u uuid) returns void language sql as $$ select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true) $$ $f$;
  execute $f$ create or replace function pg_temp.try(q text) returns text language plpgsql as $$ begin execute q; return ''; exception when others then return sqlerrm; end $$ $f$;
  insert into auth.users (id, email) values (ow, 'd@split.test'), (w1, 'm@split.test'), (ca, 'c@split.test');
  perform pg_temp.as_user(ow);
  perform create_organization('Split', 'd@split.test', 'pro', 'Dueño', 'Split', 'BO', 'BOB', null);
  select org_id into o from profiles where id = ow; select id into c from companies where org_id = o limit 1;
  update companies set business_categories = array['restaurant'] where id = c;
  br := bootstrap_company(c, array['restaurant','inventory','finance']);
  perform set_org_service(o, 'split', true); -- servicio encendido por el administrador
  perform set_org_service(o, 'tips', true); -- servicio encendido por el administrador
  insert into profiles (id, org_id, full_name, email) values (w1, o, 'Mozo', 'm@split.test'), (ca, o, 'Caja', 'c@split.test') on conflict (id) do update set org_id = excluded.org_id;
  insert into memberships (org_id, user_id, company_id, branch_id, role) values (o, w1, c, br, 'waiter'), (o, ca, c, br, 'cashier');
  insert into products (org_id, company_id, name, sku, unit_price, currency, product_type, track_stock) values (o, c, 'Plato A', 'A', 50, 'BOB', 'good', false) returning id into a;
  insert into products (org_id, company_id, name, sku, unit_price, currency, product_type, track_stock) values (o, c, 'Bebida B', 'B', 10, 'BOB', 'good', false) returning id into b;
  perform save_table(null, br, 'Mesa 1', 4, null, true);
  select id into t1 from dining_tables where branch_id = br and name = 'Mesa 1';
  j := permissions_admin(o);
  r := r || 'mozo split=' || (j->'roles'->'waiter'->>'tables.split') || ' reopen=' || coalesce(j->'roles'->'waiter'->>'tables.reopen','-')
         || ' | caja split=' || (j->'roles'->'cashier'->>'tables.split') || ' reopen=' || coalesce(j->'roles'->'cashier'->>'tables.reopen','-')
         || ' | encargado reopen=' || coalesce(j->'roles'->'supervisor'->>'tables.reopen','-');
  perform pg_temp.as_user(w1);
  o1 := open_table_order(t1, 3);
  perform add_table_items(o1, jsonb_build_array(jsonb_build_object('product_id', a, 'qty', 1), jsonb_build_object('product_id', a, 'qty', 1), jsonb_build_object('product_id', b, 'qty', 2)), null);
  select array_agg(id order by created_at) into ids from order_items where order_id = o1;
  r := r || ' | separar todo: ' || pg_temp.try(format('select close_table_split(%L, %L::uuid[], 5, 0)', o1, ids));
  s1 := close_table_split(o1, array[ids[1]], 5, 0);
  r := r || ' | separada: ' || (select status || ' ' || order_type || ' mesa=' || (table_id = t1) || ' total=' || total_amount from orders where id = s1)
         || ' quedan=' || (select count(*) from order_items where order_id = o1);
  r := r || ' | mozo con descuento: ' || pg_temp.try(format('select close_table_split(%L, %L::uuid[], 0, 10)', o1, array[ids[2]]));
  perform pg_temp.as_user(ow);
  perform close_table(o1, 0, 10);
  r := r || ' | resto -10%: ' || (select total_amount from orders where id = o1);
  perform pg_temp.as_user(w1);
  r := r || ' | mozo reabre: ' || pg_temp.try(format('select reopen_table_order(%L)', o1));
  perform pg_temp.as_user(ow);
  o2 := open_table_order(t1, 1);
  r := r || ' | mesa ocupada: ' || pg_temp.try(format('select reopen_table_order(%L)', o1));
  update orders set status = 'cancelled' where id = o2;
  o2 := reopen_table_order(o1);
  r := r || ' | dueño reabre: vieja=' || (select status from orders where id = o1) || ' nueva=' || (select status || ' precios=' || (select string_agg(unit_price::text, ',' order by unit_price) from order_items where order_id = o2) from orders where id = o2);
  perform pg_temp.as_user(ca);
  select id into reg from cash_registers where branch_id = br limit 1;
  sh := open_shift(reg, 0);
  perform register_payment(p_customer => walk_in_customer(br), p_origin => 'pos_counter', p_method => 'cash', p_amount => 20, p_shift => sh, p_order => s1, p_offline_uuid => gen_random_uuid());
  r := r || ' | caja: saldo separada=' || (select balance from get_cashier_queue() where order_id = s1);
  perform pg_temp.as_user(ow);
  r := r || ' | con cobro parcial: ' || pg_temp.try(format('select reopen_table_order(%L)', s1));
  perform set_config('prueba.resultado', 'R: ' || r, true);
end $t$;
select current_setting('prueba.resultado') as resultado;
rollback;
