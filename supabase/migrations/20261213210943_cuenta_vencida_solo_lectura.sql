-- Cuenta vencida: toda la empresa queda en solo lectura.
-- Una sola regla en la base: ninguna fila de una organización suspendida (org_writable = false) se crea, cambia ni borra
-- desde la aplicación, entre por la función que entre. Antes cada función revisaba org_writable por su cuenta y varias no lo
-- hacían (collector_visit, collector_set_customer_location, collector_set_customer_files, collector_delete_credit,
-- collector_delete_customer, set_payment_geo, entre otras).
--
-- Quedan fuera (siguen permitidas con la cuenta vencida), porque no son datos del negocio o hacen falta para renovar:
--   organizations, subscription_events, payment_proofs (comprobante para pagar el plan), support_tickets, support_access_grants,
--   notifications, push_subscriptions, profiles, audit_log, ai_usage, platform_announcements, purge_log, purge_requests.
-- No se aplica a procesos de la base (cron, borrado definitivo: sin sesión de la aplicación), al rol de servicio ni al
-- administrador de la plataforma.

create or replace function public.org_solo_lectura()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org uuid := case tg_op when 'DELETE' then old.org_id else new.org_id end;
  v_rol text := coalesce(nullif(current_setting('request.jwt.claim.role', true), ''),
                         nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role');
begin
  if v_org is null or v_rol is null or v_rol = 'service_role' then
    return case tg_op when 'DELETE' then old else new end;
  end if;
  if not org_writable(v_org) and not is_platform_admin() then
    raise exception 'Cuenta suspendida: solo lectura';
  end if;
  return case tg_op when 'DELETE' then old else new end;
end;
$function$;

revoke all on function public.org_solo_lectura() from public, anon, authenticated;

-- El nombre empieza con zz para que se dispare al final: antes corren los triggers que completan org_id desde la sucursal
-- (fill_scope_from_branch), y sin ese orden una visita nueva llegaría sin org_id y pasaría.

do $tablas$
declare t text;
begin
  foreach t in array array[
    'ai_user_addon', 'approval_requests', 'assets', 'attendance', 'branches', 'cash_movements', 'cash_registers',
    'chat_channels', 'chat_messages', 'collection_routes', 'collector_ratings', 'commission_rules', 'companies',
    'courier_tasks', 'custom_roles', 'customer_sup_ratings', 'customers', 'delivery_assignments', 'delivery_cash',
    'delivery_requests', 'delivery_zones', 'dining_areas', 'dining_tables', 'exchange_rates', 'expense_categories',
    'expenses', 'financial_accounts', 'installments', 'inventory_evidence', 'loans', 'memberships', 'modifier_groups',
    'modifier_options', 'offline_sales', 'order_dispatches', 'order_item_events', 'order_item_modifiers',
    'order_items', 'orders', 'org_modules', 'payment_allocations', 'payment_attachments', 'payment_geo',
    'payment_reversals', 'payments', 'product_categories', 'product_modifier_groups', 'products', 'purchase_items',
    'purchases', 'recipes', 'register_shifts', 'reports', 'route_assignments', 'route_day_cuts', 'route_fund_moves',
    'route_liquidations', 'route_notices', 'route_settlements', 'route_supervision_log', 'route_supervisions',
    'stock_levels', 'stock_lots', 'stock_movements', 'store_headings', 'store_order_messages', 'stores',
    'street_requests', 'supplier_payments', 'suppliers', 'table_requests', 'table_reservations', 'visits',
    'warehouses', 'work_order_files', 'work_orders'
  ] loop
    execute format('create trigger zz_cuenta_solo_lectura before insert or update or delete on public.%I
                    for each row execute function public.org_solo_lectura()', t);
  end loop;
end $tablas$;
