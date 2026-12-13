-- ============================================================================================
-- PRUEBAS DE LA TIENDA: delivery opcional con precio por horario y permisos de sus roles
-- Corre todo dentro de una transacción (begin … rollback) que se revierte al final: no deja datos.
-- Resultado: una fila "RESULTADO ok=N fallas=M" con la lista de fallas.
-- Usa la empresa de prueba de tienda indicada abajo (debe tener su administrador y una sucursal).
-- ============================================================================================
begin;
do $test$
declare
  v_org_name text := 'Meraki';
  o uuid; ownr uuid; br uuid; tz text; nowt time; zid uuid; v jsonb; e text;
  fails text := ''; oks int := 0; nf int := 0;
begin
  select id into o from organizations where name = v_org_name limit 1;
  if o is null then raise exception 'RESULTADO: no existe la empresa de tienda "%"', v_org_name; end if;
  select user_id into ownr from memberships where org_id = o and role = 'owner' and deleted_at is null limit 1;
  select id, timezone into br, tz from branches where org_id = o and deleted_at is null order by created_at limit 1;
  perform set_config('request.jwt.claims', json_build_object('sub', ownr, 'role', 'authenticated')::text, true);
  nowt := (now() at time zone tz)::time;

  -- Precio por horario que cubre la hora actual; gratis desde un monto sigue mandando
  v := delivery_admin(br, null, jsonb_build_object('name', 'Prueba horario', 'fee', 10, 'hour_fee', 15, 'free_over', 100,
         'hour_from', to_char(nowt - interval '1 hour', 'HH24:MI'), 'hour_to', to_char(nowt + interval '1 hour', 'HH24:MI')), null, null);
  select id into zid from delivery_zones where branch_id = br and name = 'Prueba horario';
  if delivery_zone_fee(zid) = 15 then oks := oks + 1; else nf := nf + 1; fails := fails || ' en_horario'; end if;
  if delivery_zone_fee(zid, 150) = 0 then oks := oks + 1; else nf := nf + 1; fails := fails || ' gratis_desde'; end if;
  -- Fuera del horario rige el envío normal
  v := delivery_admin(br, null, jsonb_build_object('id', zid, 'name', 'Prueba horario', 'fee', 10, 'hour_fee', 15,
         'hour_from', to_char(nowt + interval '1 hour', 'HH24:MI'), 'hour_to', to_char(nowt + interval '2 hour', 'HH24:MI')), null, null);
  if delivery_zone_fee(zid) = 10 then oks := oks + 1; else nf := nf + 1; fails := fails || ' fuera_de_horario'; end if;
  -- Horario que cruza la medianoche
  v := delivery_admin(br, null, jsonb_build_object('id', zid, 'name', 'Prueba horario', 'fee', 10, 'hour_fee', 20,
         'hour_from', to_char(nowt - interval '1 minute', 'HH24:MI'), 'hour_to', to_char(nowt - interval '2 minute', 'HH24:MI')), null, null);
  if delivery_zone_fee(zid) = 20 then oks := oks + 1; else nf := nf + 1; fails := fails || ' cruza_medianoche'; end if;
  -- Precio por horario incompleto: se rechaza
  begin
    v := delivery_admin(br, null, jsonb_build_object('id', zid, 'name', 'Prueba horario', 'fee', 10, 'hour_fee', 5), null, null);
    nf := nf + 1; fails := fails || ' horario_incompleto_aceptado';
  exception when others then e := sqlerrm;
    if e like '%ZONE_HOURS_INVALID%' then oks := oks + 1; else nf := nf + 1; fails := fails || ' horario_incompleto:' || e; end if;
  end;

  -- Permisos de los roles de la tienda
  if not ('customers.view_docs' = any(role_offered_keys_base('cashier'))) and not perm_default('cashier', 'customers.upload_docs')
    then oks := oks + 1; else nf := nf + 1; fails := fails || ' cajero_documentos'; end if;
  if 'store.orders' = any(role_offered_keys_base('manager')) and 'inv.out_waste' = any(role_offered_keys_base('manager'))
    then oks := oks + 1; else nf := nf + 1; fails := fails || ' gerente_tienda'; end if;
  if not exists (select 1 from unnest(role_offered_keys_base('manager')) k where not k = any(perm_catalog()))
    then oks := oks + 1; else nf := nf + 1; fails := fails || ' gerente_fuera_de_catalogo'; end if;

  perform set_config('prueba.resultado', format('RESULTADO ok=%s fallas=%s%s', oks, nf, fails), true);
end $test$;
select current_setting('prueba.resultado') as resultado;
rollback;
