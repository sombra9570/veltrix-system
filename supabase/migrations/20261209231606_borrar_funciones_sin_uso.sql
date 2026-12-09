-- Funciones que ya no usa nadie: ni la app, ni otra función, ni reglas de acceso, ni tareas programadas.
-- Son restos de versiones anteriores (reemplazadas por las que la app usa hoy).
drop function public.admin_route_notice(uuid, text);
drop function public.admin_set_ai_user_addon(uuid, uuid, timestamp with time zone);
drop function public.audit_settlement(uuid, text);
drop function public.cashier_order_items(uuid);            -- reemplazada por cashier_order_items_v2
drop function public.clock_in(uuid, numeric, numeric);
drop function public.clock_out();
drop function public.collector_products(uuid);             -- reemplazada por collector_products_v2
drop function public.get_open_tables(uuid);
drop function public.liquidations_admin(uuid);
drop function public.my_plan_usage(uuid);
drop function public.my_sales_today(uuid);
drop function public.route_day_cut(uuid);
drop function public.shift_expected_cash(uuid);
drop function public.store_share(uuid);
drop function public.street_workers_in_branch(uuid, uuid);
drop function public.sup_reports();
drop function public.sup_reports_team();
drop function public.supervisor_report(uuid, text);
