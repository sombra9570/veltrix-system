-- Caja por empresa activa (se deshace sola). Una persona pertenece a una empresa a la vez
-- (profiles.org_id). Solo el superadmin cambia de empresa, entre demos (zona de pruebas), y su turno
-- abierto queda en la anterior.
-- En cada empresa ve y usa SOLO el turno de esa empresa. Esperado:
-- A abre=ok | A segundo turno: duplicado | en B sin turno=true | B abre=ok | en B turno=B | movimiento en B va al turno B=true | de vuelta en A turno=A
begin;
do $t$
declare oa uuid := gen_random_uuid(); ob uuid := gen_random_uuid(); ca uuid := gen_random_uuid();
  a uuid; b uuid; ca_ uuid; cb uuid; bra uuid; brb uuid; sa uuid; sb uuid; e text; r text := '';
begin
  execute $f$ create or replace function pg_temp.as_user(u uuid) returns void language sql as $$ select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true) $$ $f$;
  execute $f$ create or replace function pg_temp.try(q text) returns text language plpgsql as $$ begin execute q; return 'ok'; exception when others then return sqlerrm; end $$ $f$;
  -- Cambio de empresa como lo hace zona de pruebas
  execute $f$ create or replace function pg_temp.move_to(u uuid, o uuid, c uuid, br uuid) returns void language sql as $$
    delete from memberships where user_id = u;
    update profiles set org_id = o where id = u;
    insert into memberships (org_id, user_id, company_id, branch_id, role) values (o, u, c, br, 'cashier') $$ $f$;
  insert into auth.users (id, email) values (oa, 'a@caja2.test'), (ob, 'b@caja2.test'), (ca, 'c@caja2.test');
  perform pg_temp.as_user(oa);
  perform create_organization('Empresa A', 'a@caja2.test', 'pro', 'Dueño A', 'Empresa A', 'BO', 'BOB', null);
  select org_id into a from profiles where id = oa; select id into ca_ from companies where org_id = a limit 1;
  update companies set business_categories = array['restaurant'] where id = ca_;
  bra := bootstrap_company(ca_, array['restaurant','inventory','finance']);
  perform pg_temp.as_user(ob);
  perform create_organization('Empresa B', 'b@caja2.test', 'pro', 'Dueño B', 'Empresa B', 'BO', 'BOB', null);
  select org_id into b from profiles where id = ob; select id into cb from companies where org_id = b limit 1;
  update companies set business_categories = array['restaurant'] where id = cb;
  brb := bootstrap_company(cb, array['restaurant','inventory','finance']);
  insert into profiles (id, org_id, full_name, email) values (ca, a, 'Cajera', 'c@caja2.test') on conflict (id) do update set org_id = excluded.org_id;
  insert into memberships (org_id, user_id, company_id, branch_id, role) values (a, ca, ca_, bra, 'cashier');
  update organizations set is_demo = true where id in (a, b);
  insert into platform_admins (user_id) values (ca);

  perform pg_temp.as_user(ca);
  r := 'A abre=' || pg_temp.try(format('select open_shift(%L, 0)', (select id from cash_registers where branch_id = bra limit 1)));
  sa := (cashier_home()->'shift'->>'id')::uuid;
  e := pg_temp.try(format('select open_shift(%L, 0)', (select id from cash_registers where branch_id = bra limit 1)));
  r := r || ' | A segundo turno: ' || case when e like '%duplicate%' then 'duplicado' else e end;

  perform pg_temp.move_to(ca, b, cb, brb);
  r := r || ' | en B sin turno=' || (coalesce(cashier_home()->'shift', 'null'::jsonb) = 'null'::jsonb);
  r := r || ' | B abre=' || pg_temp.try(format('select open_shift(%L, 0)', (select id from cash_registers where branch_id = brb limit 1)));
  sb := (cashier_home()->'shift'->>'id')::uuid;
  r := r || ' | en B turno=' || case when (select org_id from register_shifts where id = sb) = b then 'B' else '?' end;
  e := pg_temp.try('select add_cash_movement(''expense'', 10, ''prueba'')');
  r := r || ' | movimiento en B va al turno B=' || case when e = 'ok' then ((select shift_id from cash_movements where created_by = ca order by created_at desc limit 1) = sb)::text else e end;

  perform pg_temp.move_to(ca, a, ca_, bra);
  r := r || ' | de vuelta en A turno=' || case when (cashier_home()->'shift'->>'id')::uuid = sa then 'A' else '?' end;
  perform set_config('prueba.resultado', 'R: ' || r, true);
end $t$;
select current_setting('prueba.resultado') as resultado;
rollback;
