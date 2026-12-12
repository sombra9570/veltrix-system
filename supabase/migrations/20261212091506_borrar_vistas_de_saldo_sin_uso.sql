-- Vistas de saldos que ya no usa nadie: ni la app, ni otra función, ni reglas de acceso, ni tareas programadas.
-- Son restos del esquema inicial; los saldos se leen hoy con las funciones de cada pantalla (customer_detail, route_customers, etc.).
drop view public.v_customer_balance;
drop view public.v_installment_balance;
drop view public.v_my_route_today;
drop view public.v_order_balance;
