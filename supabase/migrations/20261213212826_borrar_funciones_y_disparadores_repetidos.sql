-- Restos que ya no usa nadie (ni la app, ni otra función, ni reglas de acceso, ni tareas programadas, ni disparadores).
-- open_table: versión vieja de open_table_order (la que usa la app), sin control de permiso ni de cuenta en solo lectura.
drop function public.open_table(uuid, integer);
-- bootstrap_company(uuid): la app siempre llama a bootstrap_company(uuid, text[]), que con p_modules nulo hace lo mismo.
drop function public.bootstrap_company(uuid);
drop function public.order_every_days(uuid);
drop function public.ai_business_snapshot(uuid);

-- Límites del plan: enforce_plan_limits corría dos veces al crear empresa, sucursal o membresía.
-- Queda solo *_plan_limit (al crear y al reactivar), que ya cubre el alta.
drop trigger branches_plan on public.branches;
drop trigger companies_plan on public.companies;
drop trigger memberships_plan on public.memberships;
