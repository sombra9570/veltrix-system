-- Funciones internas: solo las usan otras funciones de la base (que corren como dueño), los triggers
-- o las reglas de acceso; la app nunca las llama. Se cierran a los usuarios con sesión para que
-- nadie las pueda llamar directo por /rest/v1/rpc. Las reglas de acceso (políticas) y las vistas
-- que usan funciones se dejaron como estaban: esas siguen abiertas porque se evalúan como el usuario.
do $$
declare f record;
begin
  for f in
    select p.oid::regprocedure as sig
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.prosecdef
       and (p.prorettype = 'trigger'::regtype or p.proname = any (array[
         '_route_actor','_store_order_staff_ok','_sup_open','_sup_route','adjust_stock',
         'admin_demo_seed','admin_demo_seed_comida','admin_demo_seed_comida_datos','admin_route_notice',
         'admin_set_ai_user_addon','ai_can_use','ai_user_limits','assert_route_open','audit_settlement',
         'branch_cats','can_brand','can_handle_customers','can_manage_catalog','can_post_channel',
         'can_read_customers','can_serve_tables','can_stock','can_view_stock','cashier_order_items',
         'clock_in','clock_out','collector_credit_sale','collector_delete_installment','collector_products',
         'company_allows_withdrawals','company_modules','create_sale','create_street_loan','cust_name',
         'device_limit_for','get_open_tables','has_perm_company','is_org_manager','liquidated',
         'liquidations_admin','my_limit','my_org_role_in','my_plan_usage','my_sales_today',
         'org_delegate_can','org_has_module','org_roles_in_use','org_uses_credit','plan_addon_price',
         'receive_purchase','role_allowed_in_company','role_in_org_rubros','route_day_cut',
         'set_work_order_status','shift_expected_cash','staff_can','store_category_sections','store_perm',
         'store_share','store_uses_categories','street_org','street_routes_used','street_supervisors_allowed',
         'street_workers_in_branch','sup_reports','sup_reports_team','supervisor_branch_default',
         'supervisor_report','table_check','transfer_stock']))
  loop
    execute format('revoke all on function %s from public, anon, authenticated', f.sig);
    execute format('grant execute on function %s to service_role', f.sig);
  end loop;
end $$;
