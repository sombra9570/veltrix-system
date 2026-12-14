-- ============================================================================================
-- PRUEBAS DE COBRANZA EN CALLE (sellado del rubro)
-- Corre todo dentro de una transacción (begin … rollback) que se revierte al final: no deja datos.
-- Resultado: una fila "RESULTADO ok=N fallas=M" con la lista de fallas.
-- Usa la empresa de prueba indicada abajo (debe tener administrador, gerente, supervisor con ruta
-- asignada, cobrador con clientes y créditos con cuotas pendientes).
-- ============================================================================================
begin;
do $test$
declare
  v_org_name text := 'Credi app';
  o uuid; ownr uuid; mgr uuid; sup uuid; col uuid; r uuid; b uuid; c uuid; ord uuid;
  supm uuid; colm uuid; mgrm uuid; ownm uuid; r2 uuid; col2 uuid; c2 uuid;
  ui jsonb; k text; srv boolean; d jsonb; ex uuid; cur text; n int; sc int; tmp uuid; e text; amt numeric; ab numeric;
  keys13 text[] := array['loans.customers','payments.record_installment','payments.record_partial','loans.create','loans.interest',
    'routes.invest','routes.liquidate','collector.expenses','collector.pay_out','collector.delete_installments',
    'collector.delete_credits','collector.delete_customers','collector.delete_expenses'];
  mgr_own text[] := array['customers.edit','perms.manage','routes.assign','reports.supervisors','loans.set_cap'];
  fails text := ''; oks int := 0; nf int := 0;
begin
  -- ---------- utilidades ----------
  execute $f$ create or replace function pg_temp.as_user(u uuid) returns void language sql as
    $$ select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true) $$ $f$;
  -- ejecuta y devuelve '' si pasó, o el mensaje de error
  execute $f$ create or replace function pg_temp.try(q text) returns text language plpgsql as
    $$ begin execute q; return ''; exception when others then return sqlerrm; end $$ $f$;

  -- ---------- datos de la empresa ----------
  select id, street_collectors into o, sc from organizations where name = v_org_name and street_collectors is not null limit 1;
  if o is null then raise exception 'RESULTADO: no existe la empresa de cobranza en calle "%"', v_org_name; end if;
  select user_id, id into ownr, ownm from memberships where org_id = o and role = 'owner' and is_active and deleted_at is null limit 1;
  select user_id, id into mgr, mgrm from memberships where org_id = o and role = 'manager' and is_active and deleted_at is null limit 1;
  select r0.id, r0.supervisor_id, r0.collector_id, r0.branch_id into r, sup, col, b
    from collection_routes r0 where r0.org_id = o and r0.deleted_at is null and r0.is_active and r0.supervisor_id is not null and r0.collector_id is not null
     and exists (select 1 from memberships m where m.user_id = r0.collector_id and m.org_id = o and m.role = 'collector')
   order by (select count(*) from customers cu where cu.route_id = r0.id and cu.deleted_at is null) desc limit 1;
  select id into supm from memberships where org_id = o and user_id = sup and role = 'supervisor';
  select id into colm from memberships where org_id = o and user_id = col and role = 'collector';
  select cu.id, od.id into c, ord from customers cu join orders od on od.customer_id = cu.id and od.status = 'confirmed'
    join installments i on i.order_id = od.id and i.amount - installment_paid(i.id) > 0.004
   where cu.route_id = r and cu.deleted_at is null limit 1;
  select r0.id, r0.collector_id into r2, col2 from collection_routes r0
   where r0.org_id = o and r0.deleted_at is null and r0.is_active and r0.id <> r and r0.collector_id is not null
     and exists (select 1 from memberships m where m.user_id = r0.collector_id and m.org_id = o and m.role = 'collector') limit 1;
  if ownr is null or mgr is null or sup is null or col is null or c is null or r2 is null then
    raise exception 'RESULTADO: faltan datos de prueba (admin=% gerente=% supervisor=% cobrador=% cliente=% otra_ruta=%)', ownr, mgr, sup, col, c, r2;
  end if;
  select currency into cur from cash_movements where route_id = r and currency is not null limit 1;
  cur := coalesce(cur, 'BOB');

  -- Punto de partida conocido: permisos por defecto (sin cambios del administrador) y ruta abierta
  update organizations set role_permissions = coalesce(role_permissions, '{}'::jsonb) - 'manager' - 'supervisor' - 'collector' where id = o;
  update memberships set permissions = '{}'::jsonb where id in (supm, mgrm, colm);
  update collection_routes set permissions = '{}'::jsonb, locked_by = null, locked_at = null where id in (r, r2);
  delete from route_notices where route_id = r and kind = 'report';

  create temp table t_res (name text, ok boolean, detail text) on commit drop;

  -- ============ 1. La tarjeta de Permisos dice lo mismo que el servidor ============
  perform pg_temp.as_user(ownr);
  ui := permissions_admin(o)->'roles';
  perform pg_temp.as_user(mgr);
  foreach k in array keys13 || mgr_own loop
    srv := case when k = any(mgr_own) then org_delegate_can(o, k) else has_perm(k, b) end;
    insert into t_res values ('tarjeta=servidor gerente ' || k, (ui->'manager'->>k)::boolean is not distinct from srv, 'tarjeta=' || (ui->'manager'->>k) || ' servidor=' || srv);
  end loop;
  perform pg_temp.as_user(sup);
  foreach k in array keys13 loop
    insert into t_res values ('tarjeta=servidor supervisor ' || k, (ui->'supervisor'->>k)::boolean is not distinct from has_perm(k, b), 'tarjeta=' || (ui->'supervisor'->>k) || ' servidor=' || has_perm(k, b));
  end loop;
  perform pg_temp.as_user(col);
  foreach k in array keys13 loop
    if not (k = any(role_offered_keys('collector'))) then continue; end if;
    insert into t_res values ('tarjeta=servidor cobrador ' || k, (ui->'collector'->>k)::boolean is not distinct from has_perm(k, b), 'tarjeta=' || (ui->'collector'->>k) || ' servidor=' || has_perm(k, b));
  end loop;
  -- Gerente: gestión encendida por defecto, calle apagada
  perform pg_temp.as_user(mgr);
  foreach k in array array['customers.edit','perms.manage','routes.assign','reports.supervisors','loans.set_cap'] loop
    insert into t_res values ('gerente por defecto ON ' || k, org_delegate_can(o, k), null); end loop;
  foreach k in array array['collector.delete_customers','collector.delete_credits','collector.delete_installments','collector.delete_expenses','collector.expenses','routes.liquidate','routes.invest','collectors.lock'] loop
    insert into t_res values ('gerente por defecto ON ' || k, has_perm(k, b), null); end loop;
  foreach k in array array['loans.customers','payments.record_installment','payments.record_partial','loans.create','loans.interest','collector.pay_out'] loop
    insert into t_res values ('gerente por defecto OFF ' || k, not has_perm(k, b), null); end loop;
  -- Supervisor: los de borrar vienen apagados
  perform pg_temp.as_user(sup);
  foreach k in array array['collector.delete_installments','collector.delete_credits','collector.delete_customers','collector.delete_expenses'] loop
    insert into t_res values ('supervisor por defecto OFF ' || k, not has_perm(k, b), null); end loop;

  -- ============ 2. Roles independientes: los permisos de uno no tocan al otro ============
  update organizations set role_permissions = coalesce(role_permissions, '{}'::jsonb)
    || jsonb_build_object('manager', (select jsonb_object_agg(x, true) from unnest(keys13) x), 'supervisor', (select jsonb_object_agg(x, false) from unnest(keys13) x)) where id = o;
  perform pg_temp.as_user(sup);
  insert into t_res values ('gerente ON no enciende al supervisor', not exists (select 1 from unnest(keys13) x where has_perm(x, b)), null);
  update organizations set role_permissions = role_permissions
    || jsonb_build_object('manager', (select jsonb_object_agg(x, false) from unnest(keys13) x), 'supervisor', (select jsonb_object_agg(x, true) from unnest(keys13) x)) where id = o;
  perform pg_temp.as_user(mgr);
  insert into t_res values ('supervisor ON no enciende al gerente', not exists (select 1 from unnest(keys13) x where has_perm(x, b)), null);
  update organizations set role_permissions = role_permissions || '{"manager":{"perms.manage":true,"routes.assign":true,"reports.supervisors":true,"loans.set_cap":true}}'::jsonb where id = o;
  perform pg_temp.as_user(sup);
  insert into t_res values ('permisos propios del gerente no pasan al supervisor',
    not (org_delegate_can(o,'perms.manage') or org_delegate_can(o,'routes.assign') or org_delegate_can(o,'reports.supervisors') or org_delegate_can(o,'loans.set_cap')), null);
  update organizations set role_permissions = coalesce(role_permissions, '{}'::jsonb) - 'manager' - 'supervisor' where id = o;

  -- ============ 3. Gerente: gestión con permisos por defecto ============
  perform pg_temp.as_user(mgr);
  insert into t_res values ('gerente: acceso de gestión', manager_access(o) is not null, null);
  insert into t_res values ('gerente: editar cliente', pg_temp.try(format('select owner_update_customer(%L, (select name from customers where id=%L), null, null, null)', c, c)) = '', null);
  insert into t_res values ('gerente: tope de crédito', pg_temp.try(format('select set_customer_credit_cap(%L, 500)', c)) = '', null);
  insert into t_res values ('gerente: entregar ruta', pg_temp.try(format('select save_route(%L, %L, (select name from collection_routes where id=%L), %L, true)', r, b, r, col)) = '', null);
  insert into t_res values ('gerente: asignar rutas a supervisor', pg_temp.try(format('select supervisor_set_routes(%L, array[%L]::uuid[])', supm, r)) = '', null);
  insert into t_res values ('gerente: permisos del cobrador (rol)', pg_temp.try(format('select set_role_permission(%L, ''collector'', ''collector.expenses'', true)', o)) = '', null);
  insert into t_res values ('gerente: permisos de un supervisor', pg_temp.try(format('select supervisor_set_permission(%L, ''loans.create'', true)', supm)) = '', null);
  insert into t_res values ('gerente: NO cambia sus propios permisos', pg_temp.try(format('select set_role_permission(%L, ''manager'', ''perms.manage'', true)', o)) <> '', null);
  insert into t_res values ('gerente: NO cambia permisos del administrador', pg_temp.try(format('select set_user_permission(%L, ''perms.manage'', true)', ownm)) <> '', null);
  insert into t_res values ('gerente: NO ve calificaciones de cobradores', jsonb_array_length(owner_collector_ratings(o)) = 0, null);
  insert into t_res values ('gerente: NO envía informe de ruta supervisada', pg_temp.try(format('select sup_finish(%L)', r)) <> '', null);
  insert into t_res values ('gerente: NO califica al cobrador', pg_temp.try(format('select sup_rate_collector(%L, ''{"overall":5}''::jsonb, null)', r)) <> '', null);
  insert into t_res values ('gerente: NO cobra cuotas (apagado por defecto)', pg_temp.try(format('select sup_register_payment(%L, %L, ''cash'', 5, ''installment'', %L, gen_random_uuid())', r, c, ord)) <> '', null);
  insert into t_res values ('gerente: NO presta (apagado por defecto)', pg_temp.try(format('select sup_create_loan(%L, %L, 100, 20, 24, 1, current_date + 1, ''x'', gen_random_uuid())', r, c)) <> '', null);
  insert into t_res values ('gerente: bloquear y desbloquear', pg_temp.try(format('select sup_set_lock(%L, true); select sup_set_lock(%L, false)', r, r)) = '', null);
  insert into t_res values ('gerente: bloquear no abre supervisión', not exists (select 1 from route_supervisions where supervisor_id = mgr and ended_at is null), null);
  -- borrar gasto (real) y caja de rutas
  insert into cash_movements (org_id, branch_id, route_id, type, amount, description, created_by, currency)
    select org_id, branch_id, id, 'expense', 3, 'PRUEBA', mgr, cur from collection_routes where id = r returning id into ex;
  -- (la acción y la verificación van en instrucciones separadas: una misma instrucción ve los datos de antes)
  e := pg_temp.try(format('select route_delete_expense(%L, %L)', r, ex));
  insert into t_res values ('gerente: borrar gasto', e = '' and not exists (select 1 from cash_movements where id = ex), e);
  insert into t_res values ('gerente: ve la caja de las rutas', pg_temp.try(format('select route_funds_admin(%L)', o)) = '', null);
  -- sin permiso: apagado por el administrador
  update organizations set role_permissions = coalesce(role_permissions, '{}'::jsonb) || '{"manager":{"customers.edit":false,"loans.set_cap":false,"routes.assign":false,"perms.manage":false,"collectors.lock":false}}'::jsonb where id = o;
  insert into t_res values ('gerente sin permiso: NO edita cliente', pg_temp.try(format('select owner_update_customer(%L, ''X'', null, null, null)', c)) <> '', null);
  insert into t_res values ('gerente sin permiso: NO cambia tope', pg_temp.try(format('select set_customer_credit_cap(%L, 500)', c)) <> '', null);
  insert into t_res values ('gerente sin permiso: NO entrega rutas', pg_temp.try(format('select save_route(%L, %L, ''X'', %L, true)', r, b, col)) <> '', null);
  insert into t_res values ('gerente sin permiso: NO da permisos', pg_temp.try(format('select set_role_permission(%L, ''collector'', ''collector.expenses'', true)', o)) <> '', null);
  insert into t_res values ('gerente sin permiso: NO bloquea', pg_temp.try(format('select sup_set_lock(%L, true)', r)) <> '', null);
  update organizations set role_permissions = coalesce(role_permissions, '{}'::jsonb) - 'manager' - 'collector' where id = o;
  update memberships set permissions = '{}'::jsonb where id = supm;

  -- ============ 4. Supervisor ============
  perform pg_temp.as_user(sup);
  insert into t_res values ('supervisor: NO ve la caja del administrador', pg_temp.try(format('select route_funds_admin(%L)', o)) <> '', null);
  insert into t_res values ('supervisor: NO edita clientes', pg_temp.try(format('select owner_update_customer(%L, ''X'', null, null, null)', c)) <> '', null);
  insert into t_res values ('supervisor: NO borra crédito sin permiso', pg_temp.try(format('select sup_delete_credit(%L, %L)', r, ord)) <> '', null);
  insert into t_res values ('supervisor: NO borra cliente sin permiso', pg_temp.try(format('select sup_delete_customer(%L, %L)', r, c)) <> '', null);
  insert into t_res values ('supervisor: bloquear (permiso por defecto)', pg_temp.try(format('select sup_set_lock(%L, true); select sup_set_lock(%L, false)', r, r)) = '', null);
  insert into t_res values ('supervisor: enviar informe', pg_temp.try(format('select sup_log(%L, ''other'', ''{}''::jsonb); select sup_finish(%L)', r, r)) = '', null);
  insert into t_res values ('supervisor: segundo informe el mismo día rechazado', pg_temp.try(format('select sup_finish(%L)', r)) like '%REPORT_ALREADY_SENT%', null);
  insert into t_res values ('supervisor: tras el informe sigue cobrando', pg_temp.try(format('select sup_register_payment(%L, %L, ''cash'', 5, ''partial'', %L, gen_random_uuid())', r, c, ord)) = '', null);
  insert into t_res values ('supervisor: tras el informe registra gasto', pg_temp.try(format('select sup_expense(%L, 1, ''x'', gen_random_uuid())', r)) = '', null);
  perform pg_temp.as_user(ownr);
  perform supervisor_set_permission(supm, 'collectors.lock', false);
  perform pg_temp.as_user(sup);
  insert into t_res values ('supervisor sin permiso: NO bloquea', pg_temp.try(format('select sup_set_lock(%L, true)', r)) <> '', null);
  update memberships set permissions = '{}'::jsonb where id = supm;

  -- ============ 5. Cobrador, ruta bloqueada y liquidación ============
  perform pg_temp.as_user(sup);
  perform sup_set_lock(r, true);
  perform pg_temp.as_user(col);
  insert into t_res values ('cobrador con ruta bloqueada: NO registra', pg_temp.try(format('select collector_expense(%L, 1, ''x'', gen_random_uuid())', r)) like '%ROUTE_LOCKED%', null);
  perform pg_temp.as_user(sup);
  perform sup_set_lock(r, false);
  update collection_routes set permissions = '{"collector.expenses":true,"collector.delete_expenses":true}'::jsonb where id = r;
  perform pg_temp.as_user(col);
  insert into t_res values ('cobrador: registrar gasto', pg_temp.try(format('select collector_expense(%L, 2, ''PRUEBA'', gen_random_uuid())', r)) = '', null);
  select id into ex from cash_movements where route_id = r and type = 'expense' and description = 'PRUEBA' order by created_at desc limit 1;
  e := pg_temp.try(format('select route_delete_expense(%L, %L)', r, ex));
  insert into t_res values ('cobrador: borrar gasto antes de liquidar', e = '' and not exists (select 1 from cash_movements where id = ex), e);
  insert into t_res values ('no se borran movimientos que no son gastos', pg_temp.try(format('delete from cash_movements where route_id = %L and type <> ''expense''', r)) <> '', null);
  -- borrar un cliente (antes de liquidar) borra sus créditos
  update collection_routes set permissions = '{"collector.expenses":true,"collector.delete_expenses":true,"collector.delete_customers":true}'::jsonb where id = r;
  select cu.id into c2 from customers cu where cu.route_id = r and cu.deleted_at is null and cu.id <> c
    and exists (select 1 from loans l where l.customer_id = cu.id and l.cancelled_at is null and not liquidated(r, l.created_at)) limit 1;
  if c2 is not null then
    perform pg_temp.as_user(col);
    e := pg_temp.try(format('select collector_delete_customer(%L)', c2));
    insert into t_res values ('borrar cliente borra sus créditos', e = '' and (select deleted_at is not null from customers where id = c2)
      and not exists (select 1 from loans where customer_id = c2 and cancelled_at is null), e);
  else
    insert into t_res values ('borrar cliente borra sus créditos (sin cliente con crédito abierto para probar)', null, 'agregue un crédito nuevo para probarlo');
  end if;
  perform pg_temp.as_user(col);
  perform collector_expense(r, 2, 'PRUEBA2', gen_random_uuid());
  select id into ex from cash_movements where route_id = r and type = 'expense' and description = 'PRUEBA2' order by created_at desc limit 1;
  perform pg_temp.as_user(ownr);
  insert into t_res values ('administrador: liquidar', pg_temp.try(format('select liquidate_route(%L, 0, ''[]''::jsonb, ''prueba'')', r)) = '', null);
  perform pg_temp.as_user(col);
  insert into t_res values ('después de liquidar NO se borra el gasto', pg_temp.try(format('select route_delete_expense(%L, %L)', r, ex)) like '%AFTER_CLOSE%', null);

  -- ============ 6. Rutas y clientes ============
  perform pg_temp.as_user(ownr);
  insert into t_res values ('clientes fijos: NO se pasan a otra ruta', pg_temp.try(format('select set_customer_route(%L, %L)', c, r2)) like '%ROUTE_LOCKED%', null);
  insert into t_res values ('ruta suelta NO se crea (viene con el cobrador)', pg_temp.try(format('select save_route(null, %L, ''Suelta'', null, true)', b)) like '%STREET_ROUTE_WITH_COLLECTOR%', null);
  e := pg_temp.try(format('select save_route(%L, %L, (select name from collection_routes where id=%L), %L, true)', r2, b, r2, col));
  insert into t_res values ('la ruta se entrega a otro cobrador', e = '' and (select collector_id from collection_routes where id = r2) = col, e);
  perform save_route(r2, b, (select name from collection_routes where id = r2), col2, true);
  -- borrar un cliente borra sus créditos
  -- ============ 7. Cupos ============
  insert into t_res values ('rutas activas dentro del cupo contratado', street_routes_used(o) <= sc, street_routes_used(o) || ' de ' || sc);
  n := sc - street_routes_used(o);
  perform pg_temp.as_user(ownr);
  for i in 1..greatest(n, 0) loop
    insert into collection_routes (branch_id, name, collector_id) values (b, 'Cupo ' || i, col);
  end loop;
  insert into t_res values ('ruta de más: rechazada por cupo', pg_temp.try(format('insert into collection_routes (branch_id, name, collector_id) values (%L, ''Sobra'', %L)', b, col)) like '%STREET_COLLECTORS_LIMIT%', null);
  insert into t_res values ('un cobrador puede tener varias rutas', (select count(*) from collection_routes where collector_id = col and deleted_at is null and is_active) >= 2 or n = 0, null);
  insert into t_res values ('supervisores: 1 por cada N cobradores contratados (mínimo 1)',
    street_supervisors_allowed(o) = (select greatest(1, ceil(sc::numeric / sp.collectors_per_supervisor))::int from street_plan sp where sp.id), null);
  insert into t_res values ('un solo gerente por sucursal', pg_temp.try(format('update memberships set role = ''manager'' where id = %L', colm)) like '%STREET_MANAGER%', null);

  -- ============ 8. Avisos al cobrador ============
  -- Lo que apuntan o borran el administrador y el gerente le llega al cobrador; lo del cobrador y el supervisor no.
  update organizations set role_permissions = coalesce(role_permissions, '{}'::jsonb) - 'manager' where id = o;
  update collection_routes set locked_by = null where id = r;
  n := (select count(*) from route_notices where route_id = r and kind = 'activity');
  perform pg_temp.as_user(ownr);
  perform pg_temp.try(format('select sup_register_payment(%L, %L, ''cash'', 5, ''partial'', %L, gen_random_uuid())', r, c, ord));
  insert into t_res values ('aviso al cobrador: cobro del administrador', (select count(*) from route_notices where route_id = r and kind = 'activity') = n + 1, null);
  insert into t_res values ('administrador no abre supervisión', not exists (select 1 from route_supervisions where supervisor_id = ownr and ended_at is null), null);
  perform pg_temp.as_user(mgr);
  perform pg_temp.try(format('select sup_expense(%L, 4, ''PRUEBA3'', gen_random_uuid())', r));
  insert into t_res values ('aviso al cobrador: gasto del gerente', (select count(*) from route_notices where route_id = r and kind = 'activity') = n + 2, null);
  n := (select count(*) from route_notices where route_id = r and kind = 'activity');
  perform pg_temp.as_user(col);
  perform pg_temp.try(format('select collector_expense(%L, 1, ''x'', gen_random_uuid())', r));
  perform pg_temp.as_user(sup);
  perform pg_temp.try(format('select sup_expense(%L, 1, ''x'', gen_random_uuid())', r));
  insert into t_res values ('sin aviso por lo del cobrador y el supervisor', (select count(*) from route_notices where route_id = r and kind = 'activity') = n, null);

  -- ============ 9. Domingos: no son días de pago ni de atraso ============
  insert into t_res values ('atraso sin domingos: vence sábado, lunes es 1 día', days_late(date '2026-12-12', date '2026-12-14') = 1, days_late(date '2026-12-12', date '2026-12-14')::text);
  insert into t_res values ('atraso sin domingos: el domingo no suma', days_late(date '2026-12-12', date '2026-12-13') = 0, null);
  insert into t_res values ('atraso sin domingos: una semana son 6 días', days_late(date '2026-12-07', date '2026-12-14') = 6, null);
  perform pg_temp.as_user(ownr);
  update collection_routes set locked_by = null, locked_at = null where id = r;
  e := pg_temp.try(format('select create_street_loan(%L, %L, 1, null, 8, 1, (branch_today(%L) + (6 - extract(isodow from branch_today(%L))::int + 7) %% 7)::date)', r, c, b, b));
  select l.order_id into tmp from loans l where l.customer_id = c order by l.created_at desc limit 1;
  insert into t_res values ('préstamo diario nuevo: ninguna cuota en domingo',
    e = '' and not exists (select 1 from installments where order_id = tmp and extract(isodow from due_date) = 7)
      and (select count(*) from installments where order_id = tmp) = 8, e);

  -- ============ 10. Abonos en la tarjeta de cuotas ============
  -- Un abono solo se completa con abono: la cuota completa son cuotas enteras y lo abonado pasa a la siguiente;
  -- la cuota que se completa con abono queda marcada en la tarjeta.
  perform pg_temp.as_user(ownr);
  update collection_routes set locked_by = null, locked_at = null where id = r;
  e := pg_temp.try(format('select create_street_loan(%L, %L, 400, null, 4, 1, branch_today(%L) + 1)', r, c, b));
  select l.order_id into tmp from loans l where l.customer_id = c order by l.created_at desc limit 1;
  select i.amount into amt from installments i where i.order_id = tmp order by i.number limit 1;
  ab := round(amt * 0.4, 2);
  -- el administrador cobra una cuota que no es entera: rechazada
  e := e || pg_temp.try(format('select sup_register_payment(%L, %L, ''cash'', %s, ''installment'', %L, gen_random_uuid())', r, c, amt + 1, tmp));
  insert into t_res values ('cuota completa: solo cuotas enteras', e like '%INSTALLMENT_WHOLE_ONLY%', e);
  -- el cobrador: abono, luego cuota completa encima del abono, luego abono que completa la cuota siguiente
  -- (con horas distintas, como pasa en la calle)
  perform pg_temp.as_user(col);
  perform pg_temp.try(format('select register_payment(%L, ''field_route'', ''cash'', %s, null, %L, null, gen_random_uuid(), now() - interval ''2 minutes'', %L, ''partial'')', c, ab, r, tmp));
  e := pg_temp.try(format('select register_payment(%L, ''field_route'', ''cash'', %s, null, %L, null, gen_random_uuid(), now() - interval ''1 minute'', %L, ''installment'')', c, amt, r, tmp));
  insert into t_res values ('cuota sobre un abono: el abono pasa a la siguiente',
    e = '' and (select installment_paid(id) from installments where order_id = tmp and number = 1) = amt
      and (select installment_paid(id) from installments where order_id = tmp and number = 2) = ab, e);
  e := pg_temp.try(format('select register_payment(%L, ''field_route'', ''cash'', %s, null, %L, null, gen_random_uuid(), now(), %L, ''partial'')', c, amt - ab, r, tmp));
  select k0 into d from jsonb_array_elements(customer_credit_cards(c)) k0 where k0->>'id' = tmp::text;
  insert into t_res values ('cuota completada con abono: marcada en la tarjeta',
    e = '' and (d->'i'->1->>5)::boolean and not (d->'i'->0->>5)::boolean and (d->'i'->1->>4) is not null, e);
  insert into t_res values ('tipo de cobro inválido: rechazado',
    pg_temp.try(format('select register_payment(%L, ''field_route'', ''cash'', 1, null, %L, null, gen_random_uuid(), now(), %L, ''x'')', c, r, tmp)) like '%Tipo de cobro%', null);
  insert into t_res values ('cobro sin tipo (caja y versiones anteriores) sigue igual',
    pg_temp.try(format('select register_payment(%L, ''field_route'', ''cash'', 7, null, %L, null, gen_random_uuid(), now(), %L)', c, r, tmp)) = '', null);

  -- ---------- resultado ----------
  select count(*) filter (where ok), count(*) filter (where not ok) into oks, nf from t_res;
  select coalesce(string_agg('✗ ' || name || coalesce(' (' || detail || ')', ''), E'\n'), '') into fails from t_res where not ok;
  select fails || coalesce(E'\nSin probar: ' || string_agg(name, '; '), '') into fails from t_res where ok is null;
  perform set_config('prueba.resultado', format(E'RESULTADO ok=%s fallas=%s\n%s', oks, nf, fails), true);
end $test$;
select current_setting('prueba.resultado') as resultado;
rollback;
