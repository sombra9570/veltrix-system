-- Pruebas del rubro restaurante (todo se deshace al final: no deja datos).
-- Crea un restaurante de prueba con dueño, dos mozos, cajero y cocina, y revisa mesas, cocina, permisos y caja.
begin;
do $test$
declare
  ow uuid := gen_random_uuid(); w1 uuid := gen_random_uuid(); w2 uuid := gen_random_uuid();
  ca uuid := gen_random_uuid(); ki uuid := gen_random_uuid();
  o uuid; c uuid; br uuid; t1 uuid; t2 uuid; t3 uuid; plato uuid; bebida uuid;
  o1 uuid; o3 uuid; it uuid; e text; j jsonb;
  fails text := ''; oks int := 0; nf int := 0;
begin
  execute $f$ create or replace function pg_temp.as_user(u uuid) returns void language sql as
    $$ select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true) $$ $f$;
  execute $f$ create or replace function pg_temp.try(q text) returns text language plpgsql as
    $$ begin execute q; return ''; exception when others then return sqlerrm; end $$ $f$;
  create temp table t_res (name text, ok boolean, detail text) on commit drop;

  -- Personas de prueba
  insert into auth.users (id, email) values (ow, 'dueno@rest.test'), (w1, 'mozo1@rest.test'), (w2, 'mozo2@rest.test'), (ca, 'caja@rest.test'), (ki, 'cocina@rest.test');

  -- El dueño registra su restaurante
  perform pg_temp.as_user(ow);
  perform create_organization('Restaurante de prueba', 'dueno@rest.test', 'pro', 'Dueño', 'Restaurante de prueba', 'BO', 'BOB', null);
  select org_id into o from profiles where id = ow;
  select id into c from companies where org_id = o limit 1;
  update companies set business_categories = array['restaurant'] where id = c;
  br := bootstrap_company(c, array['restaurant', 'inventory', 'purchasing', 'finance']);

  -- Su equipo
  insert into profiles (id, org_id, full_name, email) values (w1, o, 'Mozo Uno', 'mozo1@rest.test'), (w2, o, 'Mozo Dos', 'mozo2@rest.test'),
    (ca, o, 'Cajera', 'caja@rest.test'), (ki, o, 'Cocinero', 'cocina@rest.test')
  on conflict (id) do update set org_id = excluded.org_id, full_name = excluded.full_name;
  insert into memberships (org_id, user_id, company_id, branch_id, role) values
    (o, w1, c, br, 'waiter'), (o, w2, c, br, 'waiter'), (o, ca, c, br, 'cashier'), (o, ki, c, br, 'kitchen');

  -- Carta y mesas
  insert into products (org_id, company_id, name, sku, unit_price, currency, product_type, kitchen_station, track_stock)
  values (o, c, 'Pique macho', 'PM1', 60, 'BOB', 'good', 'cocina', false) returning id into plato;
  insert into products (org_id, company_id, name, sku, unit_price, currency, product_type, track_stock)
  values (o, c, 'Refresco', 'RF1', 10, 'BOB', 'good', false) returning id into bebida;
  perform save_table(null, br, 'Mesa 1', 4, null, true);
  perform save_table(null, br, 'Mesa 2', 4, null, true);
  perform save_table(null, br, 'Mesa 3', 2, null, true);
  select id into t1 from dining_tables where branch_id = br and name = 'Mesa 1';
  select id into t2 from dining_tables where branch_id = br and name = 'Mesa 2';
  select id into t3 from dining_tables where branch_id = br and name = 'Mesa 3';
  insert into t_res values ('restaurante de prueba creado', o is not null and br is not null and t3 is not null and plato is not null, null);

  -- Permisos por defecto (como las plataformas profesionales)
  j := permissions_admin(o);
  insert into t_res values ('panel: mozo con sus permisos de mesa',
    (j->'offered'->'waiter') ?& array['tables.remove_item','tables.void_sent','tables.discount','tables.transfer','tables.others','tables.close'], j->'offered'->>'waiter');
  insert into t_res values ('panel: cocina con plato agotado', (j->'offered'->'kitchen') ? 'kitchen.sold_out', j->'offered'->>'kitchen');
  insert into t_res values ('mozo por defecto: quitar, pasar, atender otras y cerrar ON',
    (j->'roles'->'waiter'->>'tables.remove_item')::boolean and (j->'roles'->'waiter'->>'tables.transfer')::boolean
    and (j->'roles'->'waiter'->>'tables.others')::boolean and (j->'roles'->'waiter'->>'tables.close')::boolean, j->'roles'->>'waiter');
  insert into t_res values ('mozo por defecto: anular enviado y descuento OFF',
    not (j->'roles'->'waiter'->>'tables.void_sent')::boolean and not (j->'roles'->'waiter'->>'tables.discount')::boolean, null);
  insert into t_res values ('cocina por defecto: agotado ON', (j->'roles'->'kitchen'->>'kitchen.sold_out')::boolean, null);
  insert into t_res values ('panel: gerente con mesas, cocina e insumos', (j->'offered'->'manager') ?& array['tables.others','tables.close','kitchen.sold_out','supplies.create'], j->'offered'->>'manager');
  insert into t_res values ('mozo y cajero por defecto: aceptar y rechazar pedidos QR ON',
    (j->'roles'->'waiter'->>'tables.qr_accept')::boolean and (j->'roles'->'waiter'->>'tables.qr_reject')::boolean
    and (j->'roles'->'cashier'->>'tables.qr_accept')::boolean and (j->'roles'->'cashier'->>'tables.qr_reject')::boolean, null);
  insert into t_res values ('cocina por defecto: ver costos OFF', (j->'offered'->'kitchen') ? 'inv.see_cost' and not (j->'roles'->'kitchen'->>'inv.see_cost')::boolean, null);
  insert into t_res values ('panel: Configurar mesas para mozo, cajero y supervisor, apagado; el gerente no lo ve',
    (j->'offered'->'waiter') ? 'tables.setup' and (j->'offered'->'cashier') ? 'tables.setup' and (j->'offered'->'supervisor') ? 'tables.setup'
    and not (j->'offered'->'manager') ? 'tables.setup'
    and not (j->'roles'->'waiter'->>'tables.setup')::boolean and not (j->'roles'->'cashier'->>'tables.setup')::boolean
    and not (j->'roles'->'supervisor'->>'tables.setup')::boolean, null);

  -- Mozo 1 abre la Mesa 1 y pide
  perform pg_temp.as_user(w1);
  o1 := open_table_order(t1, 2);
  e := pg_temp.try(format('select add_table_items(%L, %L::jsonb, null)', o1, jsonb_build_array(jsonb_build_object('product_id', plato, 'qty', 2), jsonb_build_object('product_id', bebida, 'qty', 1))));
  insert into t_res values ('mozo: abrir mesa y pedir', e = '' and (select count(*) from order_items where order_id = o1) = 2, e);
  insert into t_res values ('el plato de cocina entra a la cola', (select kitchen_status from order_items where order_id = o1 and product_id = plato) = 'pending', null);
  insert into t_res values ('tablero: la mesa es del mozo 1', (select bool_or((x->>'mine')::boolean) from jsonb_array_elements(tables_board(br)) x where x->>'id' = t1::text), null);

  -- Configurar mesas: el mozo sin el permiso no crea mesas; con el permiso, sí
  e := pg_temp.try(format('select save_table(null, %L, %L, 2, null, true)', br, 'Mesa del mozo'));
  insert into t_res values ('mozo sin Configurar mesas: no crea mesas', e <> '', e);
  update organizations set role_permissions = coalesce(role_permissions, '{}'::jsonb) || '{"waiter":{"tables.setup":true}}'::jsonb where id = o;
  e := pg_temp.try(format('select save_table(null, %L, %L, 2, null, false)', br, 'Mesa del mozo'));
  insert into t_res values ('mozo con Configurar mesas: crea la mesa', e = '' and exists (select 1 from dining_tables where branch_id = br and name = 'Mesa del mozo'), e);
  update organizations set role_permissions = role_permissions - 'waiter' where id = o;

  -- Mozo 2 en la mesa del mozo 1: según el permiso "atender mesas de otros"
  perform pg_temp.as_user(w2);
  e := pg_temp.try(format('select add_table_items(%L, %L::jsonb, null)', o1, jsonb_build_array(jsonb_build_object('product_id', bebida, 'qty', 1))));
  insert into t_res values ('mozo 2 atiende la mesa del mozo 1 (permiso encendido)', e = '', e);
  update organizations set role_permissions = coalesce(role_permissions, '{}'::jsonb) || '{"waiter":{"tables.others":false}}'::jsonb where id = o;
  e := pg_temp.try(format('select add_table_items(%L, %L::jsonb, null)', o1, jsonb_build_array(jsonb_build_object('product_id', bebida, 'qty', 1))));
  insert into t_res values ('mozo 2 sin permiso: no toca la mesa del mozo 1', e like '%TABLE_NOT_YOURS%', e);
  update organizations set role_permissions = role_permissions - 'waiter' where id = o;

  -- Quitar antes de cocina y anular lo ya enviado
  perform pg_temp.as_user(w1);
  select id into it from order_items where order_id = o1 and product_id = bebida order by created_at limit 1;
  e := pg_temp.try(format('select remove_table_item(%L)', it));
  insert into t_res values ('mozo: quitar un ítem que no pasó por cocina lo deja anulado, con registro',
    e = '' and (select kitchen_status from order_items where id = it) = 'cancelled'
    and exists (select 1 from audit_log where row_id = it and action = 'item_void'), e);
  perform pg_temp.as_user(ki);
  select id into it from order_items where order_id = o1 and product_id = plato;
  e := pg_temp.try(format('select set_kitchen_item_status(%L, ''preparing'')', it));
  insert into t_res values ('cocina: pasa el plato a preparando', e = '', e);
  perform pg_temp.as_user(w1);
  e := pg_temp.try(format('select remove_table_item(%L)', it));
  insert into t_res values ('mozo: NO anula un plato ya en cocina (apagado por defecto)', e like '%PERM_DENIED%', e);
  e := pg_temp.try(format('select set_kitchen_item_status(%L, ''cancelled'')', it));
  insert into t_res values ('mozo: tampoco lo anula como estado de cocina', e like '%PERM_DENIED%', e);
  update organizations set role_permissions = coalesce(role_permissions, '{}'::jsonb) || '{"waiter":{"tables.void_sent":true}}'::jsonb where id = o;
  e := pg_temp.try(format('select remove_table_item(%L)', it));
  insert into t_res values ('mozo con permiso: anula el plato en cocina',
    e = '' and (select kitchen_status from order_items where id = it) = 'cancelled'
    and exists (select 1 from audit_log where row_id = it and action = 'item_void'), e);
  update organizations set role_permissions = role_permissions - 'waiter' where id = o;

  -- Pasar la cuenta a otra mesa
  e := pg_temp.try(format('select add_table_items(%L, %L::jsonb, null)', o1, jsonb_build_array(jsonb_build_object('product_id', plato, 'qty', 1))));
  e := pg_temp.try(format('select transfer_table(%L, %L)', o1, t2));
  insert into t_res values ('mozo: pasa la cuenta a la Mesa 2', e = '' and (select table_id from orders where id = o1) = t2, e);
  perform pg_temp.as_user(w2);
  o3 := open_table_order(t3, 2);
  perform pg_temp.as_user(w1);
  e := pg_temp.try(format('select transfer_table(%L, %L)', o1, t3));
  insert into t_res values ('no se pasa a una mesa ocupada', e like '%TABLE_BUSY%', e);

  -- Plato agotado
  perform pg_temp.as_user(ki);
  e := pg_temp.try(format('select set_product_sold_out(%L, true)', plato));
  insert into t_res values ('cocina: marca el plato agotado', e = '' and (select sold_out from products where id = plato), e);
  perform pg_temp.as_user(w2);
  e := pg_temp.try(format('select add_table_items(%L, %L::jsonb, null)', o3, jsonb_build_array(jsonb_build_object('product_id', plato, 'qty', 1))));
  insert into t_res values ('no se puede pedir un plato agotado', e like '%SOLD_OUT%', e);
  insert into t_res values ('la carta del mozo lo muestra agotado', (select bool_or((x->>'sold_out')::boolean) from jsonb_array_elements(pos_catalog(br)) x where x->>'id' = plato::text), null);
  e := pg_temp.try(format('select set_product_sold_out(%L, false)', plato));
  insert into t_res values ('mozo: NO cambia agotados', e like '%PERM_DENIED%', e);
  update organizations set role_permissions = coalesce(role_permissions, '{}'::jsonb) || '{"kitchen":{"kitchen.sold_out":false}}'::jsonb where id = o;
  perform pg_temp.as_user(ki);
  e := pg_temp.try(format('select set_product_sold_out(%L, false)', plato));
  insert into t_res values ('cocina sin permiso: NO cambia agotados', e like '%PERM_DENIED%', e);
  update organizations set role_permissions = role_permissions - 'kitchen' where id = o;
  e := pg_temp.try(format('select set_product_sold_out(%L, false)', plato));
  insert into t_res values ('cocina: vuelve a activar el plato', e = '' and not (select sold_out from products where id = plato), e);

  -- Cerrar la cuenta y cobrar en caja
  perform pg_temp.as_user(ow);
  perform set_org_service(o, 'tips', true); -- propinas: servicio que enciende el administrador
  perform pg_temp.as_user(w1);
  e := pg_temp.try(format('select close_table(%L, 0, 10)', o1));
  insert into t_res values ('mozo: NO aplica descuento (apagado por defecto)', e like '%PERM_DENIED%', e);
  e := pg_temp.try(format('select close_table(%L, 5, 0)', o1));
  insert into t_res values ('mozo: cierra la cuenta y la envía a caja', e = '' and (select status from orders where id = o1) = 'confirmed', e);
  perform pg_temp.as_user(ca);
  e := pg_temp.try(format('select open_shift(%L, 0)', (select id from cash_registers where branch_id = br limit 1)));
  insert into t_res values ('caja: abre turno', e = '', e);
  insert into t_res values ('caja: la cuenta aparece con el nombre de la mesa', (select customer_name from get_cashier_queue() where order_id = o1) = 'Mesa 2',
    (select customer_name from get_cashier_queue() where order_id = o1));

  -- La cocina no cierra cuentas ni el mozo cambia estados de cocina
  perform pg_temp.as_user(ki);
  insert into t_res values ('cocina: NO cierra cuentas', pg_temp.try(format('select close_table(%L, 0, 0)', o3)) <> '', null);

  select count(*) filter (where ok), count(*) filter (where not ok) into oks, nf from t_res;
  select coalesce(string_agg('✗ ' || name || coalesce(' (' || detail || ')', ''), E'\n'), '') into fails from t_res where not ok;
  perform set_config('prueba.resultado', format(E'RESULTADO ok=%s fallas=%s\n%s', oks, nf, fails), true);
end $test$;
select current_setting('prueba.resultado') as resultado;
rollback;
