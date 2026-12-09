-- Reservas de mesa (se deshace sola). Esperado: defecto: mozo=false caja=true encargado=true | mozo reserva: PERM_DENIED |
-- choque: RES_CONFLICT | otra hora ok: [] | tablero: Juan Pérez | lista del día: 2 | mozo cancela otra: PERM_DENIED
begin;
do $t$
declare ow uuid := gen_random_uuid(); w1 uuid := gen_random_uuid(); ca uuid := gen_random_uuid(); o uuid; c uuid; br uuid; t1 uuid; r1 uuid; r text := ''; j jsonb; v_day date;
begin
  execute $f$ create or replace function pg_temp.as_user(u uuid) returns void language sql as $$ select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true) $$ $f$;
  execute $f$ create or replace function pg_temp.try(q text) returns text language plpgsql as $$ begin execute q; return ''; exception when others then return sqlerrm; end $$ $f$;
  insert into auth.users (id, email) values (ow, 'd@res.test'), (w1, 'm@res.test'), (ca, 'c@res.test');
  perform pg_temp.as_user(ow);
  perform create_organization('Res', 'd@res.test', 'pro', 'Dueño', 'Res', 'BO', 'BOB', null);
  select org_id into o from profiles where id = ow; select id into c from companies where org_id = o limit 1;
  update companies set business_categories = array['restaurant'] where id = c;
  br := bootstrap_company(c, array['restaurant','inventory']);
  perform set_org_service(o, 'reservations', true); -- servicio encendido por el administrador
  insert into profiles (id, org_id, full_name, email) values (w1, o, 'Mozo', 'm@res.test'), (ca, o, 'Caja', 'c@res.test') on conflict (id) do update set org_id = excluded.org_id;
  insert into memberships (org_id, user_id, company_id, branch_id, role) values (o, w1, c, br, 'waiter'), (o, ca, c, br, 'cashier');
  perform save_table(null, br, 'Mesa 1', 4, null, true); select id into t1 from dining_tables where branch_id = br;
  j := permissions_admin(o);
  r := r || 'defecto: mozo=' || coalesce(j->'roles'->'waiter'->>'tables.reservations','-') || ' caja=' || coalesce(j->'roles'->'cashier'->>'tables.reservations','-') || ' encargado=' || coalesce(j->'roles'->'supervisor'->>'tables.reservations','-');
  perform pg_temp.as_user(w1);
  r := r || ' | mozo reserva: ' || pg_temp.try(format('select save_reservation(null, %L, %L, %L, null, 4, now() + interval ''2 hours'', null)', br, t1, 'Juan'));
  perform pg_temp.as_user(ca);
  r1 := save_reservation(null, br, t1, 'Juan Pérez', '70012345', 4, now() + interval '2 hours', 'cumpleaños');
  r := r || ' | choque: ' || pg_temp.try(format('select save_reservation(null, %L, %L, %L, null, 2, now() + interval ''150 minutes'', null)', br, t1, 'Ana'));
  r := r || ' | otra hora ok: [' || pg_temp.try(format('select save_reservation(null, %L, %L, %L, null, 2, now() + interval ''5 hours'', null)', br, t1, 'Ana')) || ']';
  r := r || ' | tablero: ' || (select (x->'reservation'->>'name') from jsonb_array_elements(tables_board(br)) x);
  v_day := ((now() + interval '2 hours') at time zone coalesce((select timezone from branches where id = br), 'UTC'))::date;
  r := r || ' | lista del día: ' || jsonb_array_length(reservations_list(br, v_day)->'items');
  perform pg_temp.as_user(w1);
  r := r || ' | mozo cancela otra: ' || pg_temp.try(format('select set_reservation_status(%L, %L)', (select id from table_reservations where name = 'Ana' and branch_id = br), 'cancelled'));
  perform set_config('prueba.resultado', 'R: ' || r, true);
end $t$;
select current_setting('prueba.resultado') as resultado;
rollback;
