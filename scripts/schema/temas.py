"""Temas del esquema: a qué archivo de supabase/schema/ va cada tabla o función.

Cada tema es (clave, título, patrones). El primer tema cuyo patrón coincide con el nombre
del objeto se queda con él, así que los temas más específicos van primero.
Los patrones son expresiones regulares que se comparan con el nombre completo.

Núcleo: lo común a todos los rubros. Rubros: lo propio de cada uno.
"""
import re

TEMAS: list[tuple[str, str, list[str]]] = [
    # ---------------- Rubros (extensiones) ----------------
    ("rubro_restaurante", "Rubro restaurante: mesas, cocina, comanda, reservas, pantalla de pedidos", [
        r"dining_.*", r"table_.*", r"tables_board", r"(open|close|release|save|transfer)_table.*", r"merge_tables",
        r"add_table_items", r"remove_table_item", r"reopen_table_order", r"get_open_tables", r"serve_order",
        r"fire_course", r"get_kitchen_queue", r"kitchen_.*", r"set_kitchen.*", r"set_item_ready_at",
        r"log_order_item_event", r"order_item_events", r"order_item_history", r"ready_orders", r"ready_screen_info",
        r"public_ready_screen", r"public_table_.*", r"can_serve_tables", r"can_charge_tables", r"my_can_charge_tables",
        r"meal_window_now", r"set_meal_windows", r"reservations_list", r"save_reservation", r"set_reservation_status",
        r"my_service_alerts", r"push_claim_ready", r"push_claim_table", r"order_dispatches", r"dispatch_.*",
        r"guard_draft_children", r"recipes", r"product_recipe", r"save_product_recipe", r"portions.*",
        r"set_product_portions", r"order_items_portions", r"set_product_station", r"set_product_sold_out",
        r"modifier_.*", r"product_modifier_groups", r"order_item_modifiers", r"save_modifier_group",
        r"delete_modifier_group", r"product_mods_json", r"item_options_check", r"supplies_.*", r"my_supplies_.*", r"set_table_customer",
        r"can_supplies", r"pos_tables",
    ]),
    ("rubro_moda", "Rubro moda (ropa, calzado, accesorios): prendas con tallas y colores", [
        r"save_product_model", r"update_product_model", r"delete_product_model", r"set_model_photo",
    ]),
    ("rubro_taller", "Rubro taller: órdenes de trabajo", [
        r"work_order.*", r"wo_.*", r"can_work_shop", r"_wo_resolve", r"workshop_board", r"create_work_order", r"set_work_order_status",
    ]),
    ("rubro_cobranza", "Rubro cobranza en calle y préstamos: rutas, cobradores, supervisores", [
        r"settlement_status", r"visit_result", r"v_commissions", r"v_my_route_today", r"collection_routes", r"route_.*", r"routes_admin", r"collector_.*", r"sup_.*", r"_sup_.*", r"supervisor_.*",
        r"street_.*", r"loans?", r"loan_.*", r"loans_admin", r"create_street_loan.*", r"cancel_street_loan",
        r"decide_street_loan", r"reschedule_loan", r"liquidate_route", r"liquidated", r"liquidations_admin",
        r"close_route", r"assert_route_open", r"_route_actor", r"visits", r"auto_route_day_cuts", r"owner_routes",
        r"owner_supervisors", r"owner_collector_ratings", r"customer_sup_ratings", r"save_route", r"mark_street_org",
        r"enforce_street_limits", r"public_street_plan", r"admin_save_street_plan", r"admin_street_requests",
        r"validate_route_staff", r"trg_notice_.*", r"trg_street_reconcile", r"transfer_worker_post",
        r"commission_rules", r"get_pending_settlements", r"receive_settlement", r"audit_settlement",
        r"manager_street_default", r"set_customer_route", r"my_street_state", r"set_loan_policy",
    ]),
    ("delivery", "Delivery y mensajería", [
        r"delivery_.*", r"courier_.*", r"my_delivery_.*", r"public_delivery_status", r"push_claim_driver",
        r"can_delivery", r"guard_delivery_role", r"org_delivery_on",
    ]),
    ("tienda_virtual", "Tienda virtual y menú público", [
        r"stores?", r"_?store_.*", r"public_store.*", r"set_store_.*", r"save_store.*", r"move_store_.*",
        r"remove_store_heading", r"my_store_.*", r"can_write_store_file", r"public_order_.*",
        r"set_product_store", r"set_product_heading",
    ]),
    # ---------------- Núcleo (común a todos los rubros) ----------------
    ("nucleo_productos", "Núcleo: productos y categorías", [
        r"product_type", r"products", r"product_categor.*", r"save_product", r"save_product_category", r"delete_product",
        r"delete_product_category", r"set_product_.*", r"move_product_category", r"products_admin",
        r"can_manage_catalog", r"can_set_product_photo", r"category_modules", r"branch_cats",
    ]),
    ("nucleo_inventario", "Núcleo: inventario, compras y proveedores", [
        r"purchase_status", r"v_stock", r"v_purchase_balance", r"stock_.*", r"warehouses", r"inv_.*", r"_inv_.*", r"inventory_.*", r"purchases?", r"purchase_items",
        r"suppliers?", r"supplier_payments", r"pay_supplier", r"save_supplier", r"receive_purchase",
        r"adjust_stock", r"transfer_stock", r"post_stock", r"apply_stock_level", r"apply_order_stock",
        r"default_warehouse", r"ensure_default_warehouse", r"can_stock", r"can_view_stock", r"can_access_inventory_file",
    ]),
    ("nucleo_clientes_credito", "Núcleo: clientes, crédito y cuotas", [
        r"v_customer_balance", r"v_installment_balance", r"customers?", r"customer_.*", r"customers_list", r"save_customer", r"cust_name", r"walk_in_customer",
        r"installments?", r"installment_.*", r"generate_installments", r"create_credit_sale", r"credit_.*",
        r"decide_credit", r"decide_customer_credit", r"set_customer_.*", r"guard_customer_credit",
        r"can_handle_customers", r"can_read_customers", r"can_upload_customer_file", r"can_access_customer_file",
        r"owner_update_customer", r"owner_write_off_customer", r"my_org_uses_credit", r"org_uses_credit",
        r"set_org_credit",
    ]),
    ("nucleo_ventas_caja", "Núcleo: ventas, pagos, caja y turnos", [
        r"custody_status", r"reversal_status", r"v_order_balance", r"orders", r"order_items", r"order_.*", r"_order_paid", r"payments", r"payment_(?!proofs$).*", r"add_cash_movement", r"create_sale.*",
        r"cancel_sale", r"refund_sale", r"register_payment", r"sales_list", r"sale_detail", r"my_sales.*",
        r"receipt_data", r"cash_.*", r"register_shifts", r"cash_registers", r"open_shift", r"close_shift",
        r"shift_.*", r"_shift_expected_cash", r"save_register", r"cashier_.*", r"get_cashier_queue", r"pos_.*",
        r"can_sell", r"seller_branches", r"request_cancel_sale", r"request_reversal", r"decide_reversal",
        r"offline_.*", r"fill_org_from_payment", r"guard_payment_update", r"set_payment_geo", r"pay_qr_info",
        r"set_pay_qr", r"validate_allocation", r"track_allocation", r"set_ticket_no", r"can_edit_order",
        r"can_access_sale_file", r"check_order_module", r"walk_in.*", r"table_send_batches",
    ]),
    ("nucleo_finanzas_reportes", "Núcleo: gastos, cuentas, reportes, aprobaciones y asistencia", [
        r"approval_status", r"asset_kind", r"financial_account_type", r"v_profit_and_loss", r"expenses?", r"expense_.*", r"financial_accounts", r"fin_.*", r"fx_.*", r"fx_rates", r"exchange_rates",
        r"money_txt", r"reports?", r"report_.*", r"reports_.*", r"owner_overview", r"business_growth",
        r"branch_today", r"approvals_.*", r"approval_requests", r"decide_approval", r"assets", r"attendance",
        r"clock_in", r"clock_out", r"informes?", r"installment_totals",
    ]),
    ("nucleo_permisos_roles", "Núcleo: roles, permisos y personal", [
        r"app_role", r"perm_.*", r"role_.*", r"rubro_roles", r"custom_roles?", r"custom_role_.*", r"custom_roles_list", r"set_role_.*",
        r"set_user_permission", r"permissions_admin", r"my_permissions", r"staff_.*", r"set_member_role",
        r"set_owner_roles", r"plan_role_rules", r"enforce_plan_roles", r"enforce_worker_slots", r"user_slots",
        r"assert_staff", r"has_perm.*", r"org_roles_.*", r"org_add_team_role", r"org_delegate_can",
        r"validate_shift_staff", r"manager_access",
    ]),
    ("nucleo_organizacion", "Núcleo: organizaciones, empresas, sucursales, usuarios y dispositivos", [
        r"organizations", r"companies", r"branches", r"memberships", r"profiles", r"org_modules", r"niche_modules",
        r"org_.*", r"my_org_.*", r"create_organization", r"create_company", r"create_branch", r"bootstrap_company",
        r"save_onboarding", r"accept_terms", r"is_org_.*", r"is_company_.*", r"is_branch_.*", r"has_branch_role",
        r"has_company_role", r"owner_of_branch", r"manager_branches", r"reader_branches", r"branch_reader",
        r"user_devices", r"register_device", r"check_device", r"release_device", r"device_limit_for",
        r"owner_release_devices", r"owner_team_devices", r"force_logout_user", r"my_settings", r"set_my_settings",
        r"my_lang", r"set_my_lang", r"set_branch_lang", r"set_updated_at", r"audit_.*", r"forbid_change",
        r"guard_profile_.*", r"guard_org_update", r"fill_.*", r"my_modules", r"company_modules", r"module_enabled",
        r"check_module_allowed", r"order_type_module", r"company_allows_withdrawals", r"many_branches.*",
        r"set_org_.*", r"my_can_brand", r"can_brand", r"can_write_org_logo", r"set_org_branding",
        r"my_org_branch_count", r"my_limit", r"staff_can",
    ]),
    # ---------------- Plataforma Veltrix ----------------
    ("ia", "Veltrix IA", [
        r"ai_.*", r"request_veltrix_ai", r"set_ai_offer", r"knowledge_my_access", r"platform_ai_offer",
        r"admin_.*ai.*",
    ]),
    ("comunicacion", "Chat, avisos, notificaciones push y señales en vivo", [
        r"chat_.*", r"notifications", r"push_.*", r"live_ping.*", r"announcement_.*", r"my_announcements",
        r"can_post_channel", r"can_read_channel", r"can_access_chat_file", r"platform_announcements",
    ]),
    ("plataforma", "Plataforma Veltrix: planes, cobro de suscripciones, referidos, soporte, borrado de cuentas", [
        r"subscription_status", r"plans", r"admin_.*", r"platform_.*", r"addons?", r"addon_.*", r"plan_.*", r"billing_.*", r"my_billing",
        r"my_addons", r"set_my_addons", r"public_plans", r"public_addons", r"subscription_events",
        r"on_subscription_paid", r"process_subscriptions", r"payment_proofs", r"submit_payment_proof",
        r"my_payment_proofs", r"enforce_plan_limits", r"limits_admin", r"my_plan_usage", r"set_trial_plan",
        r"referral.*", r"apply_referral", r"ensure_referral_code", r"reward_referrer", r"my_referrals",
        r"clear_referred_by", r"support_.*", r"ev_.*", r"purge_.*", r"auto_purge_.*", r"holidays_.*",
        r"public_holidays", r"is_platform_.*", r"org_storage_mb", r"storage_has_room", r"public_submit_lead",
        r"has_support_grant", r"can_access_billing_file", r"set_role_limit",
    ]),
]

_COMPILADOS = [(clave, [re.compile(f"^(?:{p})$") for p in patrones]) for clave, _, patrones in TEMAS]


def tema_de(nombre: str) -> str:
    n = nombre.strip().strip('"')
    for clave, patrones in _COMPILADOS:
        if any(p.match(n) for p in patrones):
            return clave
    return "otros"
