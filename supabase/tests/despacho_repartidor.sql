-- Despacho del repartidor (se deshace sola). Esperado:
-- dueño: 1 | almacenero: 1 | repartidor: 1 | vendedor: 0 | cola repartidor: ok | cola vendedor: PERM_DENIED
begin;
do $t$
declare ow uuid := gen_random_uuid(); sk uuid := gen_random_uuid(); dl uuid := gen_random_uuid(); vd uuid := gen_random_uuid();
        o uuid; c uuid; br uuid; r text := '';
begin
  execute $f$ create or replace function pg_temp.as_user(u uuid) returns void language sql as $$ select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true) $$ $f$;
  execute $f$ create or replace function pg_temp.try(q text) returns text language plpgsql as $$ begin execute q; return 'ok'; exception when others then return sqlerrm; end $$ $f$;
  insert into auth.users (id, email) values (ow, 'd@dsp.test'), (sk, 's@dsp.test'), (dl, 'r@dsp.test'), (vd, 'v@dsp.test');
  perform pg_temp.as_user(ow);
  perform create_organization('DSP', 'd@dsp.test', 'pro', 'Dueño', 'DSP', 'BO', 'BOB', null);
  select org_id into o from profiles where id = ow; select id into c from companies where org_id = o limit 1;
  update companies set business_categories = array['clothing'] where id = c;
  br := bootstrap_company(c, array['retail','inventory']);
  insert into profiles (id, org_id, full_name, email) values (sk, o, 'Almacén', 's@dsp.test'), (dl, o, 'Reparto', 'r@dsp.test'), (vd, o, 'Venta', 'v@dsp.test')
    on conflict (id) do update set org_id = excluded.org_id;
  update organizations set services = coalesce(services, '{}'::jsonb) || '{"delivery": true}' where id = o;
  insert into memberships (org_id, user_id, company_id, branch_id, role) values
    (o, sk, c, br, 'storekeeper'), (o, dl, c, br, 'delivery'), (o, vd, c, br, 'vendor');
  r := r || 'dueño: ' || (select count(*) from jsonb_array_elements(dispatch_branches()) x where x->>'id' = br::text);
  perform pg_temp.as_user(sk);
  r := r || ' | almacenero: ' || (select count(*) from jsonb_array_elements(dispatch_branches()) x where x->>'id' = br::text);
  perform pg_temp.as_user(dl);
  r := r || ' | repartidor: ' || (select count(*) from jsonb_array_elements(dispatch_branches()) x where x->>'id' = br::text)
         || ' | cola repartidor: ' || pg_temp.try(format('select dispatch_queue(%L)', br));
  perform pg_temp.as_user(vd);
  r := r || ' | vendedor: ' || (select count(*) from jsonb_array_elements(dispatch_branches()) x where x->>'id' = br::text)
         || ' | cola vendedor: ' || pg_temp.try(format('select dispatch_queue(%L)', br));
  perform set_config('prueba.resultado', 'R: ' || r, true);
end $t$;
select current_setting('prueba.resultado') as resultado;
rollback;
