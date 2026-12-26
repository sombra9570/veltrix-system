-- ============================================================================================
-- PRUEBAS DE LAS MEJORAS DEL TALLER (26 dic): seguimiento de trabajos rechazados, citas pedidas en línea y reseña.
-- Corre todo dentro de una transacción (begin … rollback): no deja datos. Usa el demo "mechanic".
-- Resultado: una fila "RESULTADO ok=N fallas=M" con la lista de fallas.
-- ============================================================================================
begin;
do $test$
declare
  adm uuid := (select user_id from platform_admins limit 1);
  o uuid; co uuid; b uuid; k text; rec uuid := gen_random_uuid(); ger uuid := gen_random_uuid(); own uuid := gen_random_uuid();
  w1 uuid; w2 uuid; d jsonb; e text; tok uuid; s1 timestamptz; aid uuid; f uuid;
  fails text := ''; oks int := 0; nf int := 0;
begin
  execute $f$ create or replace function pg_temp.as_user(u uuid) returns void language sql as
    $$ select set_config('request.jwt.claims', case when u is null then json_build_object('role', 'anon') else json_build_object('sub', u, 'role', 'authenticated') end::text, true) $$ $f$;
  execute $f$ create or replace function pg_temp.try(q text) returns text language plpgsql as
    $$ begin execute q; return ''; exception when others then return sqlerrm; end $$ $f$;
  perform pg_temp.as_user(adm);
  select id into o from organizations where is_demo and demo_niche = 'mechanic' and deleted_at is null;
  select id into co from companies where org_id = o and deleted_at is null order by created_at limit 1;
  select id into b from branches where org_id = o and company_id = co and deleted_at is null order by created_at limit 1;
  insert into auth.users (id, email) values (rec, rec || '@prueba.test'), (ger, ger || '@prueba.test'), (own, own || '@prueba.test');
  insert into profiles (id, org_id, full_name) values (rec, o, 'Recepción prueba'), (ger, o, 'Gerente prueba'), (own, o, 'Dueño prueba')
    on conflict (id) do update set org_id = excluded.org_id;
  insert into memberships (org_id, user_id, company_id, branch_id, role) values
    (o, rec, co, b, 'reception'), (o, ger, co, b, 'manager'), (o, own, null, null, 'owner');

  -- 1. Seguimiento de trabajos rechazados (recepción sin permiso hasta que el administrador se lo dé)
  perform pg_temp.as_user(ger);
  k := workshop_setup(b)->'kinds'->>0;
  w1 := wo_create(b, null, 'Carlos Prueba', '70000777', null, k::asset_kind, 'Toyota', 'Corolla', '7777XYZ', null, 'Gris', null,
                  'Ruido al frenar', null, null, '{}'::jsonb, null, null, null, null);
  perform wo_inspection_set(w1, 'brakes', 'red', 'Pastillas gastadas', 200, null);
  perform wo_inspection_set(w1, 'tires', 'yellow', 'Desgaste parejo', 600, null);
  update work_orders set status = 'delivered', delivered_at = now() where id = w1;
  aid := (select asset_id from work_orders where id = w1);
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select wo_followups(%L)', b));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recepción vio seguimiento sin permiso: ' || e; end if;
  perform pg_temp.as_user(ger);
  d := wo_followups(b);
  if (select count(*) from jsonb_array_elements(d) x where (x->>'asset_id')::uuid = aid) = 2 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | lista: ' || d::text; end if;
  f := (select (x->>'id')::uuid from jsonb_array_elements(d) x where (x->>'asset_id')::uuid = aid and x->>'item' = 'brakes');
  perform wo_followup_contact(f);
  if (select followup_count from work_order_inspections where id = f) = 1 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | contacto'; end if;
  perform wo_followup_dismiss((select (x->>'id')::uuid from jsonb_array_elements(d) x where (x->>'asset_id')::uuid = aid and x->>'item' = 'tires'));
  w2 := wo_create(b, null, 'Carlos Prueba', '70000777', null, k::asset_kind, 'Toyota', 'Corolla', '7777XYZ', null, 'Gris', null,
                  'Cambio de aceite', null, null, '{}'::jsonb, null, null, null, null);
  d := wo_detail(w2);
  if jsonb_array_length(d->'recommended') = 1 then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recomendados en la nueva orden: ' || (d->'recommended')::text; end if;
  perform wo_inspection_set(w2, 'brakes', 'green', null, null, null);
  if not exists (select 1 from jsonb_array_elements(wo_followups(b)) x where (x->>'asset_id')::uuid = aid) then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | sigue en seguimiento después de arreglarse/descartarse'; end if;
  e := pg_temp.try(format('select wo_followup_contact(%L)', f));
  if e like '%WO_RECO_DONE%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | aviso de algo ya resuelto: ' || e; end if;

  -- 2. Citas pedidas en línea
  e := pg_temp.try(format('select set_branch_booking(%L, true, %L, %L, %L, 60, 1, 7)', b, '{0,1,2,3,4,5,6}', '08:00', '18:00'));
  if e like '%Sin permiso%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | gerente cambió ajustes del dueño: ' || e; end if;
  perform pg_temp.as_user(own);
  perform set_branch_booking(b, true, '{0,1,2,3,4,5,6}', '08:00', '18:00', 60, 1, 7);
  tok := (select token from workshop_booking where branch_id = b);
  perform pg_temp.as_user(null);
  d := wo_booking_public(tok);
  if jsonb_array_length(d->'slots') >= 40 and d->>'profile' = 'automotive' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | turnos: ' || coalesce(jsonb_array_length(d->'slots'), -1); end if;
  s1 := (d->'slots'->>0)::timestamptz;
  e := pg_temp.try(format('select wo_booking_request(%L, %L, %L, %L, null, null)', tok, s1, 'Ana', '12'));
  if e like '%BOOKING_PHONE%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | teléfono corto: ' || e; end if;
  perform wo_booking_request(tok, s1, 'Ana Cita', '+591 70011223', 'Suzuki Swift', 'Revisión de frenos');
  e := pg_temp.try(format('select wo_booking_request(%L, %L, %L, %L, null, null)', tok, s1, 'Otro', '70099887'));
  if e like '%BOOKING_SLOT%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | turno lleno aceptado: ' || e; end if;
  if not (wo_booking_public(tok)->'slots' @> to_jsonb(array[s1])) then oks := oks + 1; else nf := nf + 1; fails := fails || ' | turno ocupado sigue libre'; end if;
  perform pg_temp.as_user(rec);
  e := pg_temp.try(format('select wo_booking_pending(%L)', b));
  if e like '%PERM_DENIED%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | recepción sin permiso vio citas pedidas: ' || e; end if;
  perform pg_temp.as_user(ger);
  d := wo_booking_pending(b);
  if jsonb_array_length(d) = 1 and d->0->>'phone' = '+59170011223' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | pendientes: ' || d::text; end if;
  perform wo_booking_decide((d->0->>'id')::uuid, true);
  if (select status from workshop_appointments where id = (d->0->>'id')::uuid) = 'scheduled' and jsonb_array_length(wo_booking_pending(b)) = 0 then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | confirmar cita'; end if;

  -- 3. Reseña al entregar
  perform pg_temp.as_user(own);
  e := pg_temp.try(format('select set_company_review(%L, %L)', co, 'http://inseguro.com'));
  if e like '%REVIEW_URL%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' | enlace sin https: ' || e; end if;
  perform set_company_review(co, 'https://g.page/r/prueba/review');
  perform pg_temp.as_user(null);
  perform wo_public_survey((select public_token from work_orders where id = w1), 5, 'Excelente');
  if wo_public((select public_token from work_orders where id = w1))->>'review_url' = 'https://g.page/r/prueba/review' then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | reseña con 5 estrellas'; end if;
  update work_orders set survey_rating = 3 where id = w1;
  if wo_public((select public_token from work_orders where id = w1))->>'review_url' is null then oks := oks + 1;
  else nf := nf + 1; fails := fails || ' | reseña con 3 estrellas'; end if;
  raise exception 'RESULTADO ok=% fallas=% %', oks, nf, fails;
end $test$;
rollback;
