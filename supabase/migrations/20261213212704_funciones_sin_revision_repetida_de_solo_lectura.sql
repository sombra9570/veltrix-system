-- Una sola regla de solo lectura: la revisa el trigger cuenta_solo_lectura en cada tabla con datos de la empresa.
-- Estas 49 funciones repetían la misma revisión al inicio (if not org_writable(...) then raise exception ...). Se quita solo esa
-- línea; todo lo que escriben pasa por tablas con el trigger, así que con la cuenta vencida siguen sin poder anotar nada y el
-- mensaje es el mismo ('Cuenta suspendida: solo lectura'). Permisos sin cambios (create or replace los conserva).
-- Siguen revisando org_writable, porque no escriben datos de la empresa o la tabla queda fuera del trigger:
--   collector_day (avisa read_only), ai_begin (ai_usage), set_my_addons (organizations), y las páginas públicas
--   public_store, public_store_pickup, public_table_menu, public_table_order, public_ready_screen (no se muestran).

do $funciones$
declare
  f record; v_def text; v_nueva text; n int := 0;
  v_linea constant text := '\r?\n[ \t]*if not org_writable\([a-z_.]+\) then raise exception ''[^'']*''; end if;[ \t]*(?=\r?\n)';
begin
  for f in
    select p.oid, p.proname from pg_proc p
     where p.pronamespace = 'public'::regnamespace and p.prosrc ~ 'org_writable' and p.proname = any (array[
    'add_cash_movement', 'cancel_sale', 'chat_send', 'close_table_split', 'collector_credit_sale',
    'collector_delete_installment', 'collector_expense', 'collector_save_customer', 'courier_task_save',
    'create_branch', 'create_company', 'create_credit_sale', 'create_sale', 'create_street_loan', 'delivery_admin',
    'delivery_request_resolve', 'inv_adjust', 'inv_count', 'inv_out', 'inv_receive', 'inv_settings_set',
    'liquidate_route', 'merge_tables', 'open_table_order', 'owner_write_off_customer', 'register_payment',
    'release_table', 'reopen_table_order', 'route_delete_expense', 'route_fund_move', 'save_customer',
    'save_modifier_group', 'save_product', 'save_product_category', 'save_product_model', 'save_product_recipe',
    'save_register', 'save_reservation', 'save_route', 'save_supplier', 'save_table', 'store_order_resolve',
    'sup_expense', 'sup_register_payment', 'supplies_create', 'supplies_receive', 'supplies_waste',
    'update_product_model', 'wo_create'
     ])
  loop
    v_def := pg_get_functiondef(f.oid);
    if (select count(*) from regexp_matches(v_def, v_linea, 'g')) <> 1 then
      raise exception 'La función % no tiene exactamente una revisión de solo lectura', f.proname;
    end if;
    v_nueva := regexp_replace(v_def, v_linea, '');
    if v_nueva ~ 'org_writable' then raise exception 'La función % sigue revisando org_writable', f.proname; end if;
    execute v_nueva;
    n := n + 1;
  end loop;
  if n <> 49 then raise exception 'Se esperaban 49 funciones y hay %', n; end if;
end $funciones$;
