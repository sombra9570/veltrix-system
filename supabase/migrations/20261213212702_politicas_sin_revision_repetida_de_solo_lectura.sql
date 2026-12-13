-- Una sola regla de solo lectura: la revisa el trigger cuenta_solo_lectura en cada tabla con datos de la empresa.
-- Estas políticas repetían la misma revisión (org_writable) y se quita solo esa parte; el resto de cada condición no cambia.
-- Con la cuenta vencida, escribir en estas tablas sigue rechazado, ahora con el mensaje de cuenta suspendida.

alter policy branches_insert on public.branches with check (is_org_owner(org_id));
alter policy branches_update on public.branches with check (is_org_owner(org_id));
alter policy registers_insert on public.cash_registers with check (is_org_owner(org_id));
alter policy routes_insert on public.collection_routes with check (is_org_owner(org_id));
alter policy companies_insert on public.companies with check (is_org_owner(org_id));
alter policy companies_update on public.companies with check (is_org_owner(org_id));
alter policy customers_insert on public.customers
  with check ((has_branch_role(branch_id, '{supervisor,vendor,technician}'::app_role[]) or is_branch_manager(branch_id)));
alter policy expenses_insert on public.expenses
  with check (((created_by = (select auth.uid() as uid)) and branch_reader(branch_id) and module_enabled(org_id, 'finance'::text)));
alter policy memberships_insert on public.memberships with check (is_org_owner(org_id));
alter policy orders_insert on public.orders
  with check (((vendor_id = (select auth.uid() as uid)) and can_sell(branch_id) and (status = 'draft'::order_status)
               and (approval_status is null)));
alter policy products_insert on public.products
  with check ((is_org_owner(org_id) or has_company_role(company_id, '{supervisor,storekeeper}'::app_role[])));
alter policy purchases_insert on public.purchases
  with check (((is_branch_manager(branch_id) or has_branch_role(branch_id, '{storekeeper}'::app_role[]))
               and (status = 'draft'::purchase_status) and module_enabled(org_id, 'purchasing'::text)));
alter policy shifts_insert on public.register_shifts
  with check (((cashier_id = (select auth.uid() as uid))
               and (has_branch_role(branch_id, '{cashier}'::app_role[]) or owner_of_branch(branch_id) or can_charge_tables(branch_id))
               and (status = 'open'::shift_status) and (expected_cash is null) and (declared_cash is null)
               and (difference is null)));
alter policy assign_write_ins on public.route_assignments with check (is_branch_manager(branch_id));
alter policy assign_write_upd on public.route_assignments with check (is_branch_manager(branch_id));
