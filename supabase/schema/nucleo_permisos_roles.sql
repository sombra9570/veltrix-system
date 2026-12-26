-- Núcleo: roles, permisos y personal
-- Generado desde la base de datos real por scripts/schema/dividir.py. No editar a mano:
-- los cambios se hacen con una migración nueva en supabase/migrations/.

-- ======================================================================
-- Tipos
-- ======================================================================

-- TYPE: app_role
CREATE TYPE public.app_role AS ENUM (
    'owner',
    'supervisor',
    'cashier',
    'vendor',
    'collector',
    'waiter',
    'kitchen',
    'technician',
    'storekeeper',
    'accountant',
    'director',
    'secretary',
    'reception',
    'delivery',
    'manager',
    'housekeeping',
    'instructor',
    'teacher',
    'professional'
);

-- ======================================================================
-- Tablas
-- ======================================================================

-- TABLE: custom_roles
CREATE TABLE public.custom_roles (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    name text NOT NULL,
    base_role public.app_role NOT NULL,
    also_roles public.app_role[] DEFAULT '{}'::public.app_role[] NOT NULL,
    permissions jsonb DEFAULT '{}'::jsonb NOT NULL,
    created_by uuid DEFAULT auth.uid(),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    deleted_at timestamp with time zone,
    CONSTRAINT custom_roles_also_roles_check CHECK ((NOT ('owner'::public.app_role = ANY (also_roles)))),
    CONSTRAINT custom_roles_base_role_check CHECK ((base_role <> 'owner'::public.app_role)),
    CONSTRAINT custom_roles_name_check CHECK (((char_length(btrim(name)) >= 2) AND (char_length(btrim(name)) <= 40)))
);

-- TABLE: rubro_roles
CREATE TABLE public.rubro_roles (
    category text NOT NULL,
    role text NOT NULL
);

-- ======================================================================
-- Restricciones e índices
-- ======================================================================

-- CONSTRAINT: custom_roles custom_roles_org_id_name_key
ALTER TABLE ONLY public.custom_roles
    ADD CONSTRAINT custom_roles_org_id_name_key UNIQUE (org_id, name);

-- CONSTRAINT: custom_roles custom_roles_pkey
ALTER TABLE ONLY public.custom_roles
    ADD CONSTRAINT custom_roles_pkey PRIMARY KEY (id);

-- CONSTRAINT: rubro_roles rubro_roles_pkey
ALTER TABLE ONLY public.rubro_roles
    ADD CONSTRAINT rubro_roles_pkey PRIMARY KEY (category, role);

-- FK CONSTRAINT: custom_roles custom_roles_org_id_fkey
ALTER TABLE ONLY public.custom_roles
    ADD CONSTRAINT custom_roles_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- ======================================================================
-- Funciones
-- ======================================================================

-- FUNCTION: assert_staff(uuid, uuid, public.app_role)
CREATE FUNCTION public.assert_staff(p_user uuid, p_branch uuid, p_role public.app_role) RETURNS void
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
begin
  if p_user is not null and not exists (
      select 1 from memberships where user_id = p_user and branch_id = p_branch
        and (role = p_role or (p_role = 'cashier' and role = 'reception') or (p_role = 'collector' and role = 'delivery'))
        and is_active and deleted_at is null)
     and not exists (
      select 1 from memberships m join branches b on b.id = p_branch and b.org_id = m.org_id
       where m.user_id = p_user and m.role = 'owner' and p_role = any(m.extra_roles) and m.is_active and m.deleted_at is null) then
    raise exception 'El usuario no tiene el rol % en esta sucursal', p_role;
  end if;
end $$;

-- FUNCTION: custom_role_delete(uuid)
CREATE FUNCTION public.custom_role_delete(p_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r custom_roles%rowtype;
begin
  select * into r from custom_roles where id = p_id and deleted_at is null;
  if not found or not is_org_owner(r.org_id) then raise exception 'Solo el administrador borra roles'; end if;
  if exists (select 1 from memberships where custom_role_id = p_id and deleted_at is null) then
    raise exception 'ROLE_IN_USE: hay trabajadores con este rol; cámbiales el rol primero';
  end if;
  update custom_roles set deleted_at = now() where id = p_id;
  insert into audit_log(org_id, table_name, row_id, action, actor_id, old_data)
    values (r.org_id, 'custom_roles', p_id, 'delete', auth.uid(), jsonb_build_object('name', r.name));
end $$;

-- FUNCTION: custom_role_guard()
CREATE FUNCTION public.custom_role_guard() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
begin
  if new.base_role in ('director','secretary') or coalesce(new.also_roles,'{}') && array['director','secretary']::app_role[] then
    raise exception 'ROLE_NOT_COMBINABLE';
  end if;
  return new;
end $$;

-- FUNCTION: custom_role_save(uuid, uuid, text, public.app_role, public.app_role[], jsonb)
CREATE FUNCTION public.custom_role_save(p_org uuid, p_id uuid, p_name text, p_base public.app_role, p_also public.app_role[], p_perms jsonb) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_id uuid; k text; clean jsonb := '{}'::jsonb; pl plans%rowtype; combo int; n int; big int;
begin
  if not is_org_owner(p_org) then raise exception 'Solo el administrador crea roles'; end if;
  if p_base = 'owner' or 'owner' = any(coalesce(p_also, '{}')) then raise exception 'Un rol propio no puede ser administrador'; end if;
  select p.* into pl from organizations o join plans p on p.id = o.plan_id where o.id = p_org;
  combo := 1 + cardinality(array(select distinct x from unnest(coalesce(p_also, '{}')) x where x <> p_base));
  if found and combo > pl.max_role_combo then
    -- Solo el plan más alto permite un rol polifuncional (todos los roles)
    select count(*) into big from custom_roles where org_id = p_org and deleted_at is null and id is distinct from p_id
       and 1 + cardinality(also_roles) > pl.max_role_combo;
    if pl.max_big_roles = 0 then raise exception 'PLAN_COMBO_LIMIT:%', pl.max_role_combo; end if;
    if big >= pl.max_big_roles then raise exception 'PLAN_BIG_LIMIT:%', pl.max_big_roles; end if;
  end if;
  if p_id is null then
    select count(*) into n from custom_roles where org_id = p_org and deleted_at is null;
    if found and n >= pl.max_custom_roles then raise exception 'PLAN_CUSTOM_LIMIT:%', pl.max_custom_roles; end if;
  end if;
  for k in select jsonb_object_keys(coalesce(p_perms, '{}'::jsonb)) loop
    if not (k = any(perm_catalog())) then raise exception 'Permiso inexistente: %', k; end if;
    clean := clean || jsonb_build_object(k, (p_perms->>k)::boolean);
  end loop;
  if p_id is null then
    insert into custom_roles(org_id, name, base_role, also_roles, permissions)
    values (p_org, btrim(p_name), p_base, coalesce(p_also, '{}'), clean) returning id into v_id;
  else
    update custom_roles set name = btrim(p_name), base_role = p_base, also_roles = coalesce(p_also, '{}'), permissions = clean, updated_at = now()
     where id = p_id and org_id = p_org and deleted_at is null returning id into v_id;
    if v_id is null then raise exception 'Rol no encontrado'; end if;
  end if;
  insert into audit_log(org_id, table_name, row_id, action, actor_id, new_data)
    values (p_org, 'custom_roles', v_id, case when p_id is null then 'create' else 'update' end, auth.uid(),
            jsonb_build_object('name', btrim(p_name), 'base_role', p_base, 'also_roles', p_also, 'permissions', clean));
  return v_id;
end $$;

-- FUNCTION: custom_roles_list(uuid)
CREATE FUNCTION public.custom_roles_list(p_org uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not (is_org_owner(p_org) or is_platform_admin()) then raise exception 'Solo el administrador ve los roles'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'base_role', c.base_role, 'also_roles', c.also_roles,
           'permissions', c.permissions, 'members', (select count(*) from memberships m where m.custom_role_id = c.id and m.deleted_at is null))
           order by c.name) from custom_roles c where c.org_id = p_org and c.deleted_at is null), '[]'::jsonb);
end $$;

-- FUNCTION: enforce_plan_roles()
CREATE FUNCTION public.enforce_plan_roles() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare lim int; tot int; used int; ex app_role[];
begin
  if new.role = 'owner' or new.deleted_at is not null then return new; end if;
  select p.max_roles, p.max_total_roles into lim, tot from organizations o join plans p on p.id = o.plan_id where o.id = new.org_id;
  select coalesce(array_agg(x), '{}') into ex from (select new.role x union select unnest(cr.also_roles) from custom_roles cr where cr.id = new.custom_role_id and cr.deleted_at is null) q;
  if not role_plan_ok(new.org_id, ex) then raise exception 'ROLE_NOT_IN_PLAN'; end if;
  if not role_module_ok(new.org_id, ex) then raise exception 'ROLE_NOT_IN_NICHE'; end if;
  used := org_roles_used(new.org_id, new.id, ex, '{}');
  if lim is not null and used > lim then raise exception 'PLAN_ROLES_LIMIT:%', lim; end if;
  if tot is not null and org_roles_used(new.org_id, new.id, ex, null) + 1 > tot then raise exception 'PLAN_TOTAL_ROLES_LIMIT:%', tot; end if;
  return new;
end $$;

-- FUNCTION: enforce_worker_slots()
CREATE FUNCTION public.enforce_worker_slots() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare l record; others int; mine int;
begin
  if new.role = 'owner' or new.deleted_at is not null or not new.is_active then return new; end if;
  select * into l from org_limits(new.org_id);
  if not found or l.max_users is null or street_org(new.org_id) then return new; end if;
  -- puestos que ocupan las demás personas + los de esta persona con el rol que recibe
  others := l.used_users - case when exists (select 1 from memberships m where m.org_id = new.org_id and m.user_id = new.user_id and m.is_active and m.deleted_at is null and m.id is distinct from new.id)
                                then user_slots(new.org_id, new.user_id) else 0 end;
  mine := user_slots(new.org_id, new.user_id, new.role, new.custom_role_id);
  -- al actualizar, la fila vieja ya cuenta en used_users: se descuenta con user_slots (que la incluye)
  if tg_op = 'UPDATE' and old.is_active and old.deleted_at is null and old.role <> 'owner' then
    others := l.used_users - user_slots(new.org_id, new.user_id);
  end if;
  if others + mine > l.max_users then
    raise exception 'PLAN_LIMIT_USERS: tu plan permite % puestos de trabajo (cada rol extra de una persona cuenta uno). Compra extras o mejora tu plan.', l.max_users using errcode = 'P0001';
  end if;
  return new;
end $$;

-- FUNCTION: has_perm(text, uuid)
CREATE FUNCTION public.has_perm(p_key text, p_branch uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case
    when is_platform_admin() then true
    when exists (select 1 from branches b where b.id = p_branch and is_org_owner(b.org_id)) then true
    when exists (select 1 from memberships m where m.user_id = auth.uid() and m.branch_id = p_branch and m.role in ('supervisor','manager') and m.is_active and m.deleted_at is null and m.permissions ? p_key)
      then (select bool_or((m.permissions->>p_key)::boolean) from memberships m where m.user_id = auth.uid() and m.branch_id = p_branch and m.role in ('supervisor','manager') and m.is_active and m.deleted_at is null and m.permissions ? p_key)
    when exists (select 1 from memberships m join organizations o on o.id = m.org_id
                  where m.user_id = auth.uid() and m.branch_id = p_branch and m.role in ('supervisor','manager') and m.is_active and m.deleted_at is null
                    and (o.role_permissions->(m.role::text)) ? p_key)
      then (select bool_or(coalesce((o.role_permissions->(m.role::text)->>p_key)::boolean, true)) from memberships m join organizations o on o.id = m.org_id
             where m.user_id = auth.uid() and m.branch_id = p_branch and m.role in ('supervisor','manager') and m.is_active and m.deleted_at is null)
    when p_key = any(array['loans.customers','payments.record_installment','payments.record_partial','loans.create','loans.interest','routes.invest','routes.liquidate','routes.approve_loans','collector.expenses','collector.pay_out','collector.delete_installments','collector.delete_credits','collector.delete_customers','collector.delete_expenses','loans.no_photo','loans.no_id_photo'])
         and exists (select 1 from memberships m join organizations o on o.id = m.org_id
                      where m.user_id = auth.uid() and m.branch_id = p_branch and m.role = 'manager' and m.is_active and m.deleted_at is null and o.street_collectors is not null)
      then manager_street_default(p_key)
    when (p_key not like 'routes.%' or p_key in ('routes.liquidate','routes.invest'))
         and exists (select 1 from memberships m where m.user_id = auth.uid() and m.branch_id = p_branch and m.role in ('supervisor','manager') and m.is_active and m.deleted_at is null)
      then supervisor_branch_default(p_branch, p_key)
    when is_branch_manager(p_branch) and p_key not like 'routes.%' then true
    else coalesce(
      (select bool_or((cr.permissions->>p_key)::boolean) from collection_routes cr
        where cr.branch_id = p_branch and cr.deleted_at is null and cr.is_active
          and (cr.collector_id = auth.uid() or cr.supervisor_id = auth.uid()) and cr.permissions ? p_key),
      (select bool_or((m.permissions->>p_key)::boolean) from memberships m
        where m.user_id = auth.uid() and m.branch_id = p_branch and m.is_active and m.deleted_at is null and m.permissions ? p_key),
      (select bool_or((cr.permissions->>p_key)::boolean) from memberships m
         join custom_roles cr on cr.id = m.custom_role_id and cr.deleted_at is null
        where m.user_id = auth.uid() and m.branch_id = p_branch and m.is_active and m.deleted_at is null and cr.permissions ? p_key),
      (select bool_or(coalesce((o.role_permissions->(m.role::text)->>p_key)::boolean, perm_default(m.role::text, p_key)))
         from memberships m join organizations o on o.id = m.org_id
        where m.user_id = auth.uid() and m.branch_id = p_branch and m.is_active and m.deleted_at is null),
      false)
  end;
$$;

-- FUNCTION: has_perm_company(text, uuid)
CREATE FUNCTION public.has_perm_company(p_key text, p_company uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (select 1 from branches b where b.company_id = p_company and b.deleted_at is null and has_perm(p_key, b.id));
$$;

-- FUNCTION: manager_access(uuid)
CREATE FUNCTION public.manager_access(p_org uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b uuid;
begin
  if not (is_org_manager(p_org) and street_org(p_org)) then return null; end if;
  select m.branch_id into b from memberships m where m.org_id = p_org and m.user_id = auth.uid() and m.role = 'manager' and m.is_active and m.deleted_at is null limit 1;
  return jsonb_build_object(
    'perms.manage', org_delegate_can(p_org, 'perms.manage'),
    'routes.assign', org_delegate_can(p_org, 'routes.assign'),
    'reports.supervisors', org_delegate_can(p_org, 'reports.supervisors'),
    'loans.set_cap', org_delegate_can(p_org, 'loans.set_cap'),
    'customers.edit', org_delegate_can(p_org, 'customers.edit'),
    'collector.delete_customers', has_perm('collector.delete_customers', b),
    'collector.delete_expenses', has_perm('collector.delete_expenses', b),
    'routes.liquidate', has_perm('routes.liquidate', b),
    'routes.invest', has_perm('routes.invest', b),
    'payments.record_installment', has_perm('payments.record_installment', b),
    'payments.record_partial', has_perm('payments.record_partial', b),
    'collector.delete_installments', has_perm('collector.delete_installments', b),
    'collector.delete_credits', has_perm('collector.delete_credits', b));
end $$;

-- FUNCTION: my_permissions(uuid)
CREATE FUNCTION public.my_permissions(p_branch uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_object_agg(k, has_perm(k, p_branch)), '{}'::jsonb) from unnest(perm_catalog()) k;
$$;

-- FUNCTION: org_add_team_role(uuid, text)
CREATE FUNCTION public.org_add_team_role(p_org uuid, p_role text) RETURNS text[]
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare cur text[]; lim int; ok boolean;
begin
  if not is_org_owner(p_org) then raise exception 'Solo el administrador activa roles'; end if;
  if p_role not in ('supervisor','manager','cashier','vendor','collector','waiter','kitchen','technician','storekeeper','accountant','reception','delivery','housekeeping','instructor','teacher','professional') then
    raise exception 'ROLE_NOT_IN_NICHE';
  end if;
  if p_role = 'delivery' and (module_enabled(p_org,'retail') or module_enabled(p_org,'restaurant') or module_enabled(p_org,'distribution'))
     and role_in_org_rubros(p_org, 'delivery')
     and not org_delivery_on(p_org) then
    raise exception 'ROLE_NEEDS_DELIVERY';
  end if;
  ok := role_in_org_rubros(p_org, p_role);
  if not ok then raise exception 'ROLE_NOT_IN_NICHE'; end if;
  if not role_plan_ok(p_org, array[p_role::app_role]) then raise exception 'ROLE_NOT_IN_PLAN'; end if;
  select coalesce(array(select jsonb_array_elements_text(o.onboarding->'roles')), '{}'), p.max_roles into cur, lim
    from organizations o join plans p on p.id = o.plan_id where o.id = p_org;
  if p_role = any(cur) then return cur; end if;
  if lim is not null and org_roles_used(p_org, null, array[p_role::app_role]) > lim then
    raise exception 'PLAN_ROLES_LIMIT:%:%', lim, array_to_string(org_roles_in_use(p_org), ',');
  end if;
  cur := cur || p_role;
  update organizations set onboarding = jsonb_set(coalesce(onboarding,'{}'::jsonb), '{roles}', to_jsonb(cur)), updated_at = now() where id = p_org;
  insert into audit_log(org_id, table_name, row_id, action, actor_id, new_data)
    values (p_org, 'organizations', p_org, 'add_team_role', auth.uid(), jsonb_build_object('role', p_role));
  return cur;
end $$;

-- FUNCTION: org_delegate_can(uuid, text)
CREATE FUNCTION public.org_delegate_can(p_org uuid, p_key text) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$ select is_org_owner(p_org) or exists (
     select 1 from memberships m join organizations o on o.id = m.org_id
      where m.org_id = p_org and m.user_id = auth.uid() and m.role = 'manager' and m.is_active and m.deleted_at is null
        and coalesce((m.permissions->>p_key)::boolean, (o.role_permissions->'manager'->>p_key)::boolean, o.street_collectors is not null and manager_street_default(p_key))); $$;

-- FUNCTION: org_roles_in_use(uuid)
CREATE FUNCTION public.org_roles_in_use(p_org uuid) RETURNS text[]
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(array_agg(r order by r), '{}') from (
    select m.role::text r from memberships m where m.org_id = p_org and m.deleted_at is null and m.is_active and m.role <> 'owner'
    union select unnest(cr.also_roles)::text from memberships m join custom_roles cr on cr.id = m.custom_role_id and cr.deleted_at is null
      where m.org_id = p_org and m.deleted_at is null and m.is_active
    union select unnest(coalesce((select m.extra_roles from memberships m where m.org_id = p_org and m.role = 'owner' and m.deleted_at is null limit 1), '{}'))::text
  ) u;
$$;

-- FUNCTION: org_roles_used(uuid, uuid, public.app_role[], public.app_role[])
CREATE FUNCTION public.org_roles_used(p_org uuid, p_exclude uuid, p_extra public.app_role[], p_owner_extra public.app_role[] DEFAULT NULL::public.app_role[]) RETURNS integer
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select count(*)::int from (
    select m.role::text r from memberships m where m.org_id = p_org and m.id is distinct from p_exclude and m.deleted_at is null and m.is_active and m.role <> 'owner'
    union select unnest(cr.also_roles)::text from memberships m join custom_roles cr on cr.id = m.custom_role_id and cr.deleted_at is null
      where m.org_id = p_org and m.id is distinct from p_exclude and m.deleted_at is null and m.is_active
    union select unnest(coalesce(p_owner_extra, (select m.extra_roles from memberships m where m.org_id = p_org and m.role = 'owner' and m.deleted_at is null limit 1), '{}'))::text
    union select unnest(coalesce(p_extra,'{}'))::text
  ) u;
$$;

-- FUNCTION: perm_catalog()
CREATE FUNCTION public.perm_catalog() RETURNS text[]
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select array['cash.see_expected', 'cash.expense', 'cash.withdraw', 'cash.deposit', 'cash.change_fund',
    'sales.credit', 'customers.create', 'customers.edit', 'customers.view_docs', 'customers.upload_docs', 'collector.expenses', 'collector.pay_out',
    'loans.create', 'loans.customers', 'loans.interest', 'loans.cancel', 'loans.reschedule',
    'routes.liquidate', 'routes.invest', 'routes.approve_loans',
    'payments.reverse', 'products.create', 'products.edit', 'products.price', 'products.delete', 'products.see_code',
    'inv.receive', 'inv.purchase', 'inv.adjust',
    'inv.out_waste', 'inv.out_damaged', 'inv.out_expired', 'inv.out_internal', 'inv.out_supplier_return', 'inv.out_other',
    'inv.transfer', 'reports.export', 'sales.cancel_request', 'inv.see_cost', 'inv.photo',
    'store.photo', 'store.publish', 'store.edit_info', 'store.orders', 'store.assign', 'store.portions',
    'tables.remove_item', 'ai.use',
    'payments.record_installment', 'payments.record_partial', 'collector.delete_installments', 'collector.delete_credits', 'collector.delete_customers', 'collector.delete_expenses', 'perms.manage', 'routes.assign', 'reports.supervisors', 'collectors.rate', 'customers.photo_gallery', 'loans.set_cap', 'customers.change_location', 'collectors.lock',
    'tables.void_sent', 'tables.discount', 'tables.transfer', 'tables.others', 'tables.close', 'kitchen.sold_out', 'tables.split', 'tables.reopen', 'tables.reservations', 'tables.release', 'supplies.view', 'supplies.create', 'supplies.receive', 'supplies.waste', 'supplies.delete', 'delivery.view', 'delivery.accept', 'delivery.assign', 'delivery.cash', 'tables.fire', 'tables.customer', 'org.branding', 'tables.qr_alert', 'tables.charge', 'kitchen.alert_new', 'tables.alert_new', 'tables.alert_preparing', 'tables.alert_ready', 'tables.alert_togo', 'kitchen.alert_late', 'kitchen.alert_void', 'tables.merge', 'tables.history',
    'tables.qr_accept', 'tables.qr_reject', 'tables.setup', 'collector.send_statement']
    || workshop_perm_keys() || distribution_perm_keys() || transport_perm_keys() || retail_perm_keys() || pharmacy_perm_keys() || hotel_perm_keys() || members_perm_keys()
    || salon_perm_keys();
$$;

-- FUNCTION: perm_default(text, text)
CREATE FUNCTION public.perm_default(p_role text, p_key text) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case
    when p_key = 'ai.use' then false
    when p_key = 'tables.setup' then false
    when p_key = any(distribution_perm_keys()) then true
    when p_key = any(transport_perm_keys()) then true
    when p_key = any(hotel_perm_keys()) then hotel_perm_default(p_role, p_key)
    when p_key = any(members_perm_keys()) then members_perm_default(p_role, p_key)
    when p_key = any(salon_perm_keys()) then salon_perm_default(p_role, p_key)
    when p_key = 'sales.quote' then true
    when p_key = 'sales.wholesale_price' then p_role in ('supervisor', 'manager')
    when p_key in ('sales.controlled', 'inv.controlled_book') then p_role in ('supervisor', 'manager')
    when p_key = 'inv.lot_block' then p_role in ('storekeeper', 'supervisor', 'manager')
    when p_role = 'manager' then perm_default_base('supervisor', p_key)
    when p_key like 'workshop.%' then workshop_perm_default(p_role, p_key)
    when p_key = 'tables.remove_item' then p_role = 'supervisor' or p_key = any(role_offered_keys(p_role))
    when p_role in ('cashier','storekeeper','accountant','director','secretary','waiter','kitchen','technician','delivery','reception','housekeeping','instructor','teacher','professional')
         and p_key = any(perm_catalog()) then p_key = any(role_default_keys(p_role))
    else perm_default_base(p_role, p_key) end;
$$;

-- FUNCTION: perm_default_base(text, text)
CREATE FUNCTION public.perm_default_base(p_role text, p_key text) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case when p_key in ('perms.manage', 'routes.assign', 'reports.supervisors', 'loans.set_cap', 'customers.change_location') then false
              when p_key = 'collectors.rate' then p_role = 'supervisor'
              when p_key = 'cash.see_expected' then p_role = 'supervisor'
              when p_role = 'vendor' and (p_key like 'cash.%' or p_key like 'collector.%' or p_key like 'loans.%' or p_key like 'inv.out_%'
                   or p_key in ('inv.see_cost', 'payments.reverse', 'sales.credit', 'reports.export')) then false
              when p_role = 'vendor' and p_key = 'store.orders' then true
              when p_role = 'cashier' and (p_key like 'loans.%' or p_key like 'collector.%' or p_key like 'inv.out_%'
                   or p_key in ('inv.see_cost', 'sales.credit', 'reports.export', 'customers.create', 'customers.edit')) then false
              when p_key in ('products.create', 'products.edit', 'products.price', 'products.delete', 'inv.receive', 'inv.adjust', 'inv.purchase', 'inv.transfer') then p_role in ('supervisor', 'storekeeper', 'director')
              when p_key = 'inv.photo' then p_role in ('supervisor', 'storekeeper')
              when p_key = 'store.orders' then p_role in ('supervisor', 'cashier', 'storekeeper')
              when p_key = 'store.assign' then p_role = 'supervisor'
              when p_key like 'store.%' then p_role in ('supervisor', 'storekeeper')
              when p_key in ('collector.delete_credits', 'collector.delete_customers', 'collector.delete_installments', 'loans.no_photo', 'loans.no_id_photo') then false
              when p_key = 'routes.liquidate' then p_role in ('supervisor', 'collector')
              when p_key in ('loans.interest', 'loans.cancel', 'loans.reschedule', 'routes.invest', 'routes.approve_loans', 'collector.portfolio')
                then p_role = 'supervisor'
              else true end;
$$;

-- FUNCTION: permissions_admin(uuid)
CREATE FUNCTION public.permissions_admin(p_org uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_roles text[] := array['manager','supervisor','cashier','vendor','collector','waiter','kitchen','technician','storekeeper','accountant','director','secretary','reception','delivery','housekeeping','instructor','teacher','professional'];
begin
  if not (is_org_owner(p_org) or is_platform_admin() or (street_org(p_org) and org_delegate_can(p_org, 'perms.manage'))) then raise exception 'Sin permiso'; end if;
  return jsonb_build_object(
    'keys', to_jsonb(perm_catalog()),
    'offered', (select jsonb_object_agg(r, to_jsonb(role_offered_keys(r))) from unnest(v_roles) r),
    'roles', (select jsonb_object_agg(r, (select jsonb_object_agg(k,
                coalesce((o.role_permissions->r->>k)::boolean, case when r = 'manager' and o.street_collectors is not null then manager_street_default(k) when r = 'supervisor' and o.street_collectors is not null and k = 'collector.delete_expenses' then false else perm_default(r, k) end)) from unnest(perm_catalog()) k))
              from unnest(v_roles) r, organizations o where o.id = p_org),
    'users', (select coalesce(jsonb_agg(jsonb_build_object(
                'membership_id', m.id, 'name', p.full_name, 'role', m.role, 'branch', b.name,
                'permissions', m.permissions) order by p.full_name, m.role), '[]'::jsonb)
                from memberships m
                join profiles p on p.id = m.user_id
                left join branches b on b.id = m.branch_id
               where m.org_id = p_org and m.is_active and m.deleted_at is null
                 and m.role <> 'owner')
  );
end $$;

-- FUNCTION: plan_role_rules(uuid)
CREATE FUNCTION public.plan_role_rules(p_org uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select jsonb_build_object('combo', p.max_role_combo, 'custom', p.max_custom_roles, 'big', p.max_big_roles)
    from organizations o join plans p on p.id = o.plan_id
   where o.id = p_org and (is_org_owner(o.id));
$$;

-- FUNCTION: role_allowed_in_company(uuid, text)
CREATE FUNCTION public.role_allowed_in_company(p_company uuid, p_role text) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case
    when p_role in ('manager','accountant','director','secretary') then true
    when p_role = 'delivery' then
      exists (select 1 from companies co, unnest(co.business_categories) as cat
              join rubro_roles rr on rr.category = cat and rr.role = 'delivery'
              where co.id = p_company)
      and org_delivery_on((select org_id from companies where id = p_company))
    else exists (select 1 from companies co, unnest(co.business_categories) as cat
                 join rubro_roles rr on rr.category = cat and rr.role = p_role
                 where co.id = p_company)
  end;
$$;

-- FUNCTION: role_default_keys(text)
CREATE FUNCTION public.role_default_keys(p_role text) RETURNS text[]
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case p_role
    when 'cashier' then array['products.see_code','cash.expense','cash.withdraw','cash.deposit','cash.change_fund','payments.reverse','sales.cancel_request','store.orders','tables.transfer','tables.others','tables.close','tables.split','tables.reservations','tables.release','delivery.view','delivery.accept','delivery.cash','tables.customer','tables.alert_togo','tables.merge','tables.qr_accept','tables.qr_reject']
    when 'storekeeper' then array['products.see_code','products.create','products.edit','products.price','products.delete','inv.receive','inv.purchase','inv.adjust','inv.out_waste','inv.out_damaged','inv.out_expired','inv.out_internal','inv.out_supplier_return','inv.out_other','inv.transfer','inv.see_cost','inv.photo','store.photo','store.publish','store.edit_info','store.orders','supplies.create']
    when 'accountant' then array['reports.export','inv.see_cost','products.see_code','customers.view_docs']
    when 'director' then array['reports.export','inv.see_cost','products.see_code','customers.view_docs']
    when 'secretary' then array['reports.export','products.see_code','customers.view_docs']
    when 'waiter' then array['products.see_code','sales.cancel_request','tables.transfer','tables.others','tables.close','tables.split','tables.release','tables.fire','tables.customer','tables.alert_ready','tables.merge','tables.qr_accept','tables.qr_reject']
    when 'kitchen' then array['products.see_code','kitchen.sold_out','supplies.view','kitchen.alert_new','kitchen.alert_late','kitchen.alert_void']
    when 'technician' then array['customers.create','customers.edit','customers.view_docs','customers.upload_docs','products.see_code']
    when 'delivery' then array['products.see_code']
    when 'reception' then array['customers.create','customers.edit','customers.view_docs','customers.upload_docs','products.see_code','sales.cancel_request','store.orders','delivery.view','delivery.accept','delivery.cash','tables.alert_togo','tables.qr_accept','tables.qr_reject']
    else '{}'::text[] end;
$$;

-- FUNCTION: role_in_org_rubros(uuid, text)
CREATE FUNCTION public.role_in_org_rubros(p_org uuid, p_role text) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select p_role in ('manager','accountant','director','secretary')
      or exists (
        select 1 from companies co, unnest(co.business_categories) as cat
        join rubro_roles rr on rr.category = cat and rr.role = p_role
        where co.org_id = p_org and co.deleted_at is null);
$$;

-- FUNCTION: role_module_ok(uuid, public.app_role[])
CREATE FUNCTION public.role_module_ok(p_org uuid, p_roles public.app_role[]) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select not exists (
    select 1 from unnest(coalesce(p_roles,'{}')) r
    where r::text in ('cashier','vendor','waiter','kitchen','technician','storekeeper','reception','delivery','collector','supervisor','housekeeping','instructor','teacher','professional')
      and not role_in_org_rubros(p_org, r::text));
$$;

-- FUNCTION: role_offered_keys(text)
CREATE FUNCTION public.role_offered_keys(p_role text) RETURNS text[]
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select role_offered_keys_base(p_role) || array['ai.use']::text[];
$$;

-- FUNCTION: role_offered_keys_base(text)
CREATE FUNCTION public.role_offered_keys_base(p_role text) RETURNS text[]
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select (case p_role
    when 'supervisor' then array['cash.see_expected','cash.expense','cash.withdraw','cash.deposit','cash.change_fund','payments.reverse','sales.credit','inv.see_cost','inv.adjust','products.price','products.delete','customers.edit','reports.export','store.publish','loans.create','loans.interest','loans.cancel','loans.reschedule','routes.invest','routes.liquidate','routes.approve_loans','loans.customers','payments.record_installment','payments.record_partial','collector.expenses','collector.pay_out','collector.delete_installments','collector.delete_credits','collector.delete_customers','collector.delete_expenses','collectors.rate','collectors.lock','tables.remove_item','tables.void_sent','tables.discount','tables.transfer','tables.others','tables.close','kitchen.sold_out','tables.split','tables.reopen','tables.reservations','tables.release','delivery.view','delivery.accept','delivery.assign','delivery.cash','tables.fire','tables.customer','tables.qr_alert','kitchen.alert_new','tables.alert_new','tables.alert_preparing','tables.alert_ready','tables.alert_togo','kitchen.alert_late','kitchen.alert_void','tables.merge','tables.history','tables.qr_accept','tables.qr_reject','tables.setup']
    when 'manager' then array['cash.see_expected','cash.expense','cash.withdraw','cash.deposit','cash.change_fund','payments.reverse','sales.credit','inv.see_cost','inv.adjust','products.price','products.delete','customers.edit','reports.export','store.publish','loans.create','loans.interest','loans.cancel','loans.reschedule','routes.invest','routes.liquidate','routes.approve_loans','loans.customers','payments.record_installment','payments.record_partial','collector.expenses','collector.pay_out','collector.delete_installments','collector.delete_credits','collector.delete_customers','collector.delete_expenses','perms.manage','routes.assign','reports.supervisors','loans.set_cap','collectors.lock','org.branding','tables.qr_alert','products.create','products.edit','products.delete','inv.receive','inv.purchase','inv.transfer','inv.photo','inv.out_waste','inv.out_damaged','inv.out_expired','inv.out_internal','inv.out_supplier_return','inv.out_other','store.photo','store.edit_info','store.orders','store.assign','delivery.view','delivery.accept','delivery.assign','delivery.cash','tables.remove_item','tables.void_sent','tables.discount','tables.transfer','tables.others','tables.close','kitchen.sold_out','tables.split','tables.reopen','tables.reservations','tables.release','tables.fire','tables.customer','kitchen.alert_new','tables.alert_new','tables.alert_preparing','tables.alert_ready','tables.alert_togo','kitchen.alert_late','kitchen.alert_void','tables.merge','tables.history','tables.qr_accept','tables.qr_reject','supplies.view','supplies.create','supplies.receive','supplies.waste','supplies.delete']
    when 'cashier' then array['products.see_code','cash.see_expected','cash.expense','cash.withdraw','cash.deposit','cash.change_fund','payments.reverse','sales.cancel_request','store.photo','store.publish','store.edit_info','store.orders','store.assign','store.portions','tables.remove_item','tables.void_sent','tables.discount','tables.transfer','tables.others','tables.close','tables.split','tables.reopen','tables.reservations','tables.release','delivery.view','delivery.accept','delivery.assign','delivery.cash','tables.fire','tables.customer','tables.qr_alert','tables.alert_new','tables.alert_ready','tables.alert_togo','kitchen.alert_late','tables.merge','tables.history','tables.qr_accept','tables.qr_reject','tables.setup']
    when 'vendor' then array['products.see_code','sales.credit','inv.see_cost','customers.create','customers.edit','customers.view_docs','customers.upload_docs','payments.reverse','sales.cancel_request','store.photo','store.publish','store.edit_info','store.orders','store.assign','tables.alert_togo']
    when 'collector' then array['collector.expenses','collector.pay_out','collector.portfolio','loans.create','loans.customers','loans.interest','loans.cancel','loans.reschedule','payments.reverse','routes.liquidate','routes.invest','customers.photo_gallery','customers.change_location','collector.send_statement']
    when 'storekeeper' then array['products.see_code','products.create','products.edit','products.price','products.delete','inv.receive','inv.purchase','inv.adjust','inv.out_waste','inv.out_damaged','inv.out_expired','inv.out_internal','inv.out_supplier_return','inv.out_other','inv.transfer','inv.see_cost','inv.photo','store.photo','store.publish','store.edit_info','store.orders','store.assign','supplies.create']
    when 'accountant' then array['reports.export','inv.see_cost','products.see_code','customers.view_docs']
    when 'director' then array['reports.export','inv.see_cost','products.see_code','customers.view_docs']
    when 'secretary' then array['reports.export','products.see_code','customers.view_docs']
    when 'waiter' then array['products.see_code','sales.cancel_request','tables.remove_item','tables.void_sent','tables.discount','tables.transfer','tables.others','tables.close','tables.split','tables.reopen','tables.reservations','tables.release','tables.fire','tables.customer','tables.qr_alert','tables.charge','tables.alert_new','tables.alert_preparing','tables.alert_ready','tables.merge','tables.history','tables.qr_accept','tables.qr_reject','tables.setup']
    when 'kitchen' then array['products.see_code','kitchen.sold_out','supplies.view','supplies.create','supplies.receive','supplies.waste','supplies.delete','kitchen.alert_new','kitchen.alert_late','kitchen.alert_void','inv.see_cost']
    when 'technician' then array['customers.create','customers.edit','customers.view_docs','customers.upload_docs','products.see_code']
    when 'delivery' then array['products.see_code']
    when 'professional' then array['customers.create','customers.edit','products.see_code']
    when 'reception' then array['customers.create','customers.edit','customers.view_docs','customers.upload_docs','products.see_code','sales.cancel_request','store.orders','cash.expense','cash.withdraw','cash.deposit','cash.change_fund','payments.reverse','delivery.view','delivery.accept','delivery.assign','delivery.cash','tables.alert_togo','tables.qr_accept','tables.qr_reject']
    else '{}'::text[] end) || workshop_offered_keys(p_role) || distribution_offered_keys(p_role) || transport_offered_keys(p_role) || retail_offered_keys(p_role) || pharmacy_offered_keys(p_role) || hotel_offered_keys(p_role) || members_offered_keys(p_role) || salon_offered_keys(p_role);
$$;

-- FUNCTION: role_plan_ok(uuid, public.app_role[])
CREATE FUNCTION public.role_plan_ok(p_org uuid, p_roles public.app_role[]) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select not (coalesce(p_roles,'{}') && array['director','secretary']::app_role[])
      or exists (select 1 from organizations o join plans p on p.id = o.plan_id where o.id = p_org and p.code in ('pro','enterprise','enterprise_plus'));
$$;

-- FUNCTION: set_member_role(uuid, text, uuid, uuid)
CREATE FUNCTION public.set_member_role(p_membership uuid, p_role text, p_custom uuid DEFAULT NULL::uuid, p_branch uuid DEFAULT NULL::uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m memberships%rowtype; c custom_roles%rowtype; v_role app_role;
begin
  select * into m from memberships where id = p_membership and deleted_at is null;
  if not found or m.role = 'owner' or not is_org_owner(m.org_id) then raise exception 'Solo el administrador asigna roles'; end if;
  if p_custom is not null then
    select * into c from custom_roles where id = p_custom and org_id = m.org_id and deleted_at is null;
    if not found then raise exception 'Rol no encontrado'; end if;
    v_role := c.base_role;
  else
    if p_role is null or p_role = 'owner' then raise exception 'Rol no permitido'; end if;
    v_role := p_role::app_role;
  end if;
  if p_branch is not null and not exists (select 1 from branches where id = p_branch and org_id = m.org_id and company_id = m.company_id and deleted_at is null) then
    raise exception 'Sucursal no encontrada';
  end if;
  if m.company_id is not null and not role_allowed_in_company(m.company_id, v_role::text) then
    if v_role = 'delivery' and company_modules(m.company_id) && array['retail','restaurant','distribution'] then raise exception 'ROLE_NEEDS_DELIVERY'; end if;
    raise exception 'ROLE_NOT_IN_NICHE';
  end if;
  if not role_plan_ok(m.org_id, array[v_role]) then raise exception 'ROLE_NOT_IN_PLAN'; end if;
  update memberships set role = v_role, custom_role_id = p_custom, branch_id = coalesce(p_branch, branch_id), updated_at = now() where id = p_membership;
  insert into audit_log(org_id, branch_id, table_name, row_id, action, actor_id, old_data, new_data)
    values (m.org_id, coalesce(p_branch, m.branch_id), 'memberships', p_membership, 'set_role', auth.uid(),
            jsonb_build_object('role', m.role, 'custom_role_id', m.custom_role_id, 'branch_id', m.branch_id),
            jsonb_build_object('role', v_role, 'custom_role_id', p_custom, 'branch_id', coalesce(p_branch, m.branch_id)));
end $$;

-- FUNCTION: set_owner_roles(uuid, public.app_role[])
CREATE FUNCTION public.set_owner_roles(p_org uuid, p_roles public.app_role[]) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare tot int; r app_role[];
begin
  if not is_org_owner(p_org) then raise exception 'PERM_DENIED'; end if;
  select coalesce(array_agg(distinct x), '{}') into r from unnest(coalesce(p_roles,'{}')) x where x <> 'owner';
  if not role_module_ok(p_org, r) then raise exception 'ROLE_NOT_IN_NICHE'; end if;
  select p.max_total_roles into tot from organizations o join plans p on p.id = o.plan_id where o.id = p_org;
  if tot is not null and org_roles_used(p_org, null, '{}', r) + 1 > tot then raise exception 'PLAN_TOTAL_ROLES_LIMIT:%', tot; end if;
  -- Cobranza en calle: no se deja el rol Cobrador mientras haya una ruta a nombre del administrador (se entrega antes a otro cobrador)
  if street_org(p_org) and not ('collector' = any(r))
     and exists (select 1 from collection_routes x where x.org_id = p_org and x.collector_id = auth.uid() and x.deleted_at is null and x.is_active) then
    raise exception 'OWNER_ROUTE_ACTIVE';
  end if;
  -- Cobranza en calle: no se deja el rol Supervisor mientras tenga rutas a su cargo (se pasan antes a otro supervisor)
  if street_org(p_org) and not ('supervisor' = any(r))
     and exists (select 1 from collection_routes x where x.org_id = p_org and x.supervisor_id = auth.uid() and x.deleted_at is null) then
    raise exception 'OWNER_SUPERVISION_ACTIVE';
  end if;
  update memberships set extra_roles = r where org_id = p_org and role = 'owner' and user_id = auth.uid();
  if street_org(p_org) and 'collector' = any(r)
     and not exists (select 1 from collection_routes x where x.org_id = p_org and x.collector_id = auth.uid() and x.deleted_at is null) then
    insert into collection_routes (branch_id, name, collector_id, is_active, created_by)
    values ((select id from branches where org_id = p_org and deleted_at is null order by created_at limit 1),
            'Ruta ' || ((select count(*) from collection_routes x where x.org_id = p_org and x.deleted_at is null) + 1), auth.uid(), true, auth.uid());
  end if;
end $$;

-- FUNCTION: set_role_limit(uuid, text, text, numeric)
CREATE FUNCTION public.set_role_limit(p_org uuid, p_role text, p_key text, p_value numeric) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not (is_org_owner(p_org) or is_platform_admin()) then raise exception 'Sin permiso'; end if;
  if p_key not in ('discount_pct') then raise exception 'Tope inválido'; end if;
  if p_value is null or p_value < 0 or p_value > 100 then raise exception 'Valor inválido'; end if;
  update organizations set role_limits = jsonb_set(coalesce(role_limits, '{}'::jsonb), array[p_role],
      coalesce(role_limits->p_role, '{}'::jsonb) || jsonb_build_object(p_key, p_value))
   where id = p_org;
end $$;

-- FUNCTION: set_role_permission(uuid, text, text, boolean)
CREATE FUNCTION public.set_role_permission(p_org uuid, p_role text, p_key text, p_value boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not (is_org_owner(p_org) or (org_delegate_can(p_org, 'perms.manage') and p_role in ('collector', 'supervisor'))) then raise exception 'Solo el administrador cambia los permisos'; end if;
  if not (p_key = any(perm_catalog())) then raise exception 'Permiso inexistente'; end if;
  if p_role = 'owner' or p_role not in (select unnest(enum_range(null::app_role))::text) then
    raise exception 'Rol inválido';
  end if;
  update organizations
     set role_permissions = jsonb_set(role_permissions, array[p_role],
           coalesce(role_permissions->p_role, '{}'::jsonb) || jsonb_build_object(p_key, coalesce(p_value, perm_default(p_role, p_key))))
   where id = p_org;
end $$;

-- FUNCTION: set_user_permission(uuid, text, boolean)
CREATE FUNCTION public.set_user_permission(p_membership uuid, p_key text, p_value boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare m memberships%rowtype;
begin
  select * into m from memberships where id = p_membership and deleted_at is null;
  if not found or not (is_org_owner(m.org_id) or (m.role in ('collector', 'supervisor') and org_delegate_can(m.org_id, 'perms.manage'))) then raise exception 'Solo el administrador cambia los permisos'; end if;
  if not (p_key = any(perm_catalog())) then raise exception 'Permiso inexistente'; end if;
  update memberships
     set permissions = case when p_value is null then permissions - p_key
                            else permissions || jsonb_build_object(p_key, p_value) end,
         updated_at = now()
   where id = p_membership;
end $$;

-- FUNCTION: staff_can(text)
CREATE FUNCTION public.staff_can(p text) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select is_platform_admin() or (platform_aal2() and exists (select 1 from platform_staff s where s.user_id = auth.uid() and s.is_active
    and case p when 'reply' then s.can_reply when 'assign' then s.can_assign when 'orgs' then s.can_see_orgs
               when 'street' then s.can_approve_street
               when 'kb_edit' then s.can_edit_knowledge when 'kb_verify' then s.can_verify_knowledge
               when 'billing_view' then s.can_billing_view
               when 'billing_pay' then s.can_billing_view and s.can_billing_pay
               when 'billing_proofs' then s.can_billing_view and s.can_billing_proofs
               when 'billing_void' then s.can_billing_view and s.can_billing_void
               when 'billing_remind' then s.can_billing_view and s.can_billing_remind
               when 'billing_notes' then s.can_billing_view and s.can_billing_notes
               when 'billing_churn' then s.can_billing_view and s.can_billing_churn
               when 'errors_view' then s.can_errors_view
               when 'errors_review' then s.can_errors_view and s.can_errors_review
               else false end));
$$;

-- FUNCTION: staff_list()
CREATE FUNCTION public.staff_list() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_admin() then raise exception 'PERM_DENIED'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('user_id', s.user_id, 'name', p.full_name, 'email', p.email, 'func', s.func,
      'can_reply', s.can_reply, 'can_assign', s.can_assign, 'can_see_orgs', s.can_see_orgs,
      'can_approve_street', s.can_approve_street, 'can_edit_knowledge', s.can_edit_knowledge,
      'can_verify_knowledge', s.can_verify_knowledge,
      'can_billing_view', s.can_billing_view, 'can_billing_pay', s.can_billing_pay, 'can_billing_proofs', s.can_billing_proofs,
      'can_billing_void', s.can_billing_void, 'can_billing_remind', s.can_billing_remind, 'can_billing_notes', s.can_billing_notes,
      'can_billing_churn', s.can_billing_churn,
      'can_errors_view', s.can_errors_view, 'can_errors_review', s.can_errors_review,
      'is_active', s.is_active,
      'mfa', exists (select 1 from auth.mfa_factors f where f.user_id = s.user_id and f.status = 'verified')) order by p.full_name)
    from platform_staff s left join profiles p on p.id = s.user_id), '[]'::jsonb);
end $$;

-- FUNCTION: staff_reset_mfa(uuid)
CREATE FUNCTION public.staff_reset_mfa(p_user uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_admin() then raise exception 'PERM_DENIED'; end if;
  if not exists (select 1 from platform_staff where user_id = p_user) then raise exception 'STAFF_NOT_FOUND'; end if;
  delete from auth.mfa_factors where user_id = p_user;
  insert into audit_log (table_name, row_id, action, actor_id, new_data)
  values ('platform_staff', p_user, 'mfa_reset', auth.uid(), jsonb_build_object('subject', 'Verificación en dos pasos restablecida'));
end $$;

-- FUNCTION: staff_update(uuid, text, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean)
CREATE FUNCTION public.staff_update(p_user uuid, p_func text, p_reply boolean, p_assign boolean, p_orgs boolean, p_active boolean, p_street boolean DEFAULT false, p_kb_edit boolean DEFAULT NULL::boolean, p_kb_verify boolean DEFAULT NULL::boolean, p_billing_view boolean DEFAULT NULL::boolean, p_billing_pay boolean DEFAULT NULL::boolean, p_billing_proofs boolean DEFAULT NULL::boolean, p_billing_void boolean DEFAULT NULL::boolean, p_billing_remind boolean DEFAULT NULL::boolean, p_billing_notes boolean DEFAULT NULL::boolean, p_errors_view boolean DEFAULT NULL::boolean, p_errors_review boolean DEFAULT NULL::boolean, p_billing_churn boolean DEFAULT NULL::boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_admin() then raise exception 'PERM_DENIED'; end if;
  update platform_staff set func = p_func, can_reply = p_reply, can_assign = p_assign, can_see_orgs = p_orgs,
         can_approve_street = coalesce(p_street, false), is_active = p_active,
         can_edit_knowledge = coalesce(p_kb_edit, can_edit_knowledge), can_verify_knowledge = coalesce(p_kb_verify, can_verify_knowledge),
         can_billing_view = coalesce(p_billing_view, can_billing_view), can_billing_pay = coalesce(p_billing_pay, can_billing_pay),
         can_billing_proofs = coalesce(p_billing_proofs, can_billing_proofs), can_billing_void = coalesce(p_billing_void, can_billing_void),
         can_billing_remind = coalesce(p_billing_remind, can_billing_remind), can_billing_notes = coalesce(p_billing_notes, can_billing_notes),
         can_billing_churn = coalesce(p_billing_churn, can_billing_churn),
         can_errors_view = coalesce(p_errors_view, can_errors_view), can_errors_review = coalesce(p_errors_review, can_errors_review)
   where user_id = p_user;
  update profiles set is_active = p_active where id = p_user;
end $$;

-- FUNCTION: user_slots(uuid, uuid, public.app_role, uuid)
CREATE FUNCTION public.user_slots(p_org uuid, p_user uuid, p_new_role public.app_role DEFAULT NULL::public.app_role, p_new_custom uuid DEFAULT NULL::uuid) RETURNS integer
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select case
    when exists (select 1 from organizations o join plans p on p.id = o.plan_id where o.id = p_org and p.code = 'basic') then 1
    else greatest(1, (select count(*)::int from (
      select m.role::text r from memberships m where m.org_id = p_org and m.user_id = p_user and m.is_active and m.deleted_at is null and m.role <> 'owner'
      union select unnest(cr.also_roles)::text from memberships m join custom_roles cr on cr.id = m.custom_role_id and cr.deleted_at is null
        where m.org_id = p_org and m.user_id = p_user and m.is_active and m.deleted_at is null
      union select p_new_role::text where p_new_role is not null and p_new_role <> 'owner'
      union select unnest(cr.also_roles)::text from custom_roles cr where cr.id = p_new_custom and cr.deleted_at is null
    ) u))
  end;
$$;

-- FUNCTION: validate_shift_staff()
CREATE FUNCTION public.validate_shift_staff() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not exists (select 1 from memberships m where m.user_id = new.cashier_id and m.role = 'owner' and m.is_active and m.deleted_at is null
                   and m.org_id = (select b.org_id from branches b where b.id = new.branch_id)) then
    if not (new.cashier_id = auth.uid() and can_charge_tables(new.branch_id)) then
      perform assert_staff(new.cashier_id, new.branch_id, 'cashier');
    end if;
  end if;
  if not exists (select 1 from cash_registers where id = new.register_id and is_active and deleted_at is null) then
    raise exception 'La caja está inactiva';
  end if;
  return new;
end $$;

-- ======================================================================
-- Triggers
-- ======================================================================

-- TRIGGER: custom_roles cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.custom_roles FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: custom_roles trg_custom_role_guard
CREATE TRIGGER trg_custom_role_guard BEFORE INSERT OR UPDATE ON public.custom_roles FOR EACH ROW EXECUTE FUNCTION public.custom_role_guard();

-- ======================================================================
-- Seguridad por fila (RLS)
-- ======================================================================

-- ROW SECURITY: custom_roles
ALTER TABLE public.custom_roles ENABLE ROW LEVEL SECURITY;

-- POLICY: custom_roles custom_roles_read
CREATE POLICY custom_roles_read ON public.custom_roles FOR SELECT TO authenticated USING (((deleted_at IS NULL) AND (public.is_org_owner(org_id) OR (EXISTS ( SELECT 1
   FROM public.memberships m
  WHERE ((m.user_id = ( SELECT auth.uid() AS uid)) AND (m.org_id = custom_roles.org_id) AND m.is_active AND (m.deleted_at IS NULL)))))));

-- ROW SECURITY: rubro_roles
ALTER TABLE public.rubro_roles ENABLE ROW LEVEL SECURITY;

-- POLICY: rubro_roles rubro_roles_lectura
CREATE POLICY rubro_roles_lectura ON public.rubro_roles FOR SELECT TO authenticated USING (true);

-- ======================================================================
-- Permisos (GRANT/REVOKE)
-- ======================================================================

-- ACL: FUNCTION assert_staff(p_user uuid, p_branch uuid, p_role public.app_role)
REVOKE ALL ON FUNCTION public.assert_staff(p_user uuid, p_branch uuid, p_role public.app_role) FROM PUBLIC;
GRANT ALL ON FUNCTION public.assert_staff(p_user uuid, p_branch uuid, p_role public.app_role) TO service_role;

-- ACL: FUNCTION custom_role_delete(p_id uuid)
REVOKE ALL ON FUNCTION public.custom_role_delete(p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.custom_role_delete(p_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.custom_role_delete(p_id uuid) TO service_role;

-- ACL: FUNCTION custom_role_guard()
REVOKE ALL ON FUNCTION public.custom_role_guard() FROM PUBLIC;
GRANT ALL ON FUNCTION public.custom_role_guard() TO authenticated;
GRANT ALL ON FUNCTION public.custom_role_guard() TO service_role;

-- ACL: FUNCTION custom_role_save(p_org uuid, p_id uuid, p_name text, p_base public.app_role, p_also public.app_role[], p_perms jsonb)
REVOKE ALL ON FUNCTION public.custom_role_save(p_org uuid, p_id uuid, p_name text, p_base public.app_role, p_also public.app_role[], p_perms jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.custom_role_save(p_org uuid, p_id uuid, p_name text, p_base public.app_role, p_also public.app_role[], p_perms jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.custom_role_save(p_org uuid, p_id uuid, p_name text, p_base public.app_role, p_also public.app_role[], p_perms jsonb) TO service_role;

-- ACL: FUNCTION custom_roles_list(p_org uuid)
REVOKE ALL ON FUNCTION public.custom_roles_list(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.custom_roles_list(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.custom_roles_list(p_org uuid) TO service_role;

-- ACL: FUNCTION enforce_plan_roles()
REVOKE ALL ON FUNCTION public.enforce_plan_roles() FROM PUBLIC;
GRANT ALL ON FUNCTION public.enforce_plan_roles() TO service_role;

-- ACL: FUNCTION enforce_worker_slots()
REVOKE ALL ON FUNCTION public.enforce_worker_slots() FROM PUBLIC;
GRANT ALL ON FUNCTION public.enforce_worker_slots() TO service_role;

-- ACL: FUNCTION has_perm(p_key text, p_branch uuid)
REVOKE ALL ON FUNCTION public.has_perm(p_key text, p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.has_perm(p_key text, p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.has_perm(p_key text, p_branch uuid) TO service_role;

-- ACL: FUNCTION has_perm_company(p_key text, p_company uuid)
REVOKE ALL ON FUNCTION public.has_perm_company(p_key text, p_company uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.has_perm_company(p_key text, p_company uuid) TO service_role;

-- ACL: FUNCTION manager_access(p_org uuid)
REVOKE ALL ON FUNCTION public.manager_access(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.manager_access(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.manager_access(p_org uuid) TO service_role;

-- ACL: FUNCTION my_permissions(p_branch uuid)
REVOKE ALL ON FUNCTION public.my_permissions(p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_permissions(p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.my_permissions(p_branch uuid) TO service_role;

-- ACL: FUNCTION org_add_team_role(p_org uuid, p_role text)
REVOKE ALL ON FUNCTION public.org_add_team_role(p_org uuid, p_role text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.org_add_team_role(p_org uuid, p_role text) TO authenticated;
GRANT ALL ON FUNCTION public.org_add_team_role(p_org uuid, p_role text) TO service_role;

-- ACL: FUNCTION org_delegate_can(p_org uuid, p_key text)
REVOKE ALL ON FUNCTION public.org_delegate_can(p_org uuid, p_key text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.org_delegate_can(p_org uuid, p_key text) TO service_role;

-- ACL: FUNCTION org_roles_in_use(p_org uuid)
REVOKE ALL ON FUNCTION public.org_roles_in_use(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.org_roles_in_use(p_org uuid) TO service_role;

-- ACL: FUNCTION org_roles_used(p_org uuid, p_exclude uuid, p_extra public.app_role[], p_owner_extra public.app_role[])
REVOKE ALL ON FUNCTION public.org_roles_used(p_org uuid, p_exclude uuid, p_extra public.app_role[], p_owner_extra public.app_role[]) FROM PUBLIC;
GRANT ALL ON FUNCTION public.org_roles_used(p_org uuid, p_exclude uuid, p_extra public.app_role[], p_owner_extra public.app_role[]) TO service_role;

-- ACL: FUNCTION perm_catalog()
REVOKE ALL ON FUNCTION public.perm_catalog() FROM PUBLIC;
GRANT ALL ON FUNCTION public.perm_catalog() TO authenticated;
GRANT ALL ON FUNCTION public.perm_catalog() TO service_role;

-- ACL: FUNCTION perm_default(p_role text, p_key text)
REVOKE ALL ON FUNCTION public.perm_default(p_role text, p_key text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.perm_default(p_role text, p_key text) TO authenticated;
GRANT ALL ON FUNCTION public.perm_default(p_role text, p_key text) TO service_role;

-- ACL: FUNCTION perm_default_base(p_role text, p_key text)
REVOKE ALL ON FUNCTION public.perm_default_base(p_role text, p_key text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.perm_default_base(p_role text, p_key text) TO authenticated;
GRANT ALL ON FUNCTION public.perm_default_base(p_role text, p_key text) TO service_role;

-- ACL: FUNCTION permissions_admin(p_org uuid)
REVOKE ALL ON FUNCTION public.permissions_admin(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.permissions_admin(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.permissions_admin(p_org uuid) TO service_role;

-- ACL: FUNCTION plan_role_rules(p_org uuid)
REVOKE ALL ON FUNCTION public.plan_role_rules(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.plan_role_rules(p_org uuid) TO authenticated;
GRANT ALL ON FUNCTION public.plan_role_rules(p_org uuid) TO service_role;

-- ACL: FUNCTION role_allowed_in_company(p_company uuid, p_role text)
REVOKE ALL ON FUNCTION public.role_allowed_in_company(p_company uuid, p_role text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.role_allowed_in_company(p_company uuid, p_role text) TO service_role;

-- ACL: FUNCTION role_default_keys(p_role text)
REVOKE ALL ON FUNCTION public.role_default_keys(p_role text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.role_default_keys(p_role text) TO authenticated;
GRANT ALL ON FUNCTION public.role_default_keys(p_role text) TO service_role;

-- ACL: FUNCTION role_in_org_rubros(p_org uuid, p_role text)
REVOKE ALL ON FUNCTION public.role_in_org_rubros(p_org uuid, p_role text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.role_in_org_rubros(p_org uuid, p_role text) TO service_role;

-- ACL: FUNCTION role_module_ok(p_org uuid, p_roles public.app_role[])
REVOKE ALL ON FUNCTION public.role_module_ok(p_org uuid, p_roles public.app_role[]) FROM PUBLIC;
GRANT ALL ON FUNCTION public.role_module_ok(p_org uuid, p_roles public.app_role[]) TO service_role;

-- ACL: FUNCTION role_offered_keys(p_role text)
GRANT ALL ON FUNCTION public.role_offered_keys(p_role text) TO authenticated;
GRANT ALL ON FUNCTION public.role_offered_keys(p_role text) TO service_role;

-- ACL: FUNCTION role_offered_keys_base(p_role text)
REVOKE ALL ON FUNCTION public.role_offered_keys_base(p_role text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.role_offered_keys_base(p_role text) TO authenticated;
GRANT ALL ON FUNCTION public.role_offered_keys_base(p_role text) TO service_role;

-- ACL: FUNCTION role_plan_ok(p_org uuid, p_roles public.app_role[])
REVOKE ALL ON FUNCTION public.role_plan_ok(p_org uuid, p_roles public.app_role[]) FROM PUBLIC;
GRANT ALL ON FUNCTION public.role_plan_ok(p_org uuid, p_roles public.app_role[]) TO service_role;

-- ACL: FUNCTION set_member_role(p_membership uuid, p_role text, p_custom uuid, p_branch uuid)
REVOKE ALL ON FUNCTION public.set_member_role(p_membership uuid, p_role text, p_custom uuid, p_branch uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_member_role(p_membership uuid, p_role text, p_custom uuid, p_branch uuid) TO authenticated;
GRANT ALL ON FUNCTION public.set_member_role(p_membership uuid, p_role text, p_custom uuid, p_branch uuid) TO service_role;

-- ACL: FUNCTION set_owner_roles(p_org uuid, p_roles public.app_role[])
REVOKE ALL ON FUNCTION public.set_owner_roles(p_org uuid, p_roles public.app_role[]) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_owner_roles(p_org uuid, p_roles public.app_role[]) TO authenticated;
GRANT ALL ON FUNCTION public.set_owner_roles(p_org uuid, p_roles public.app_role[]) TO service_role;

-- ACL: FUNCTION set_role_limit(p_org uuid, p_role text, p_key text, p_value numeric)
REVOKE ALL ON FUNCTION public.set_role_limit(p_org uuid, p_role text, p_key text, p_value numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_role_limit(p_org uuid, p_role text, p_key text, p_value numeric) TO authenticated;
GRANT ALL ON FUNCTION public.set_role_limit(p_org uuid, p_role text, p_key text, p_value numeric) TO service_role;

-- ACL: FUNCTION set_role_permission(p_org uuid, p_role text, p_key text, p_value boolean)
REVOKE ALL ON FUNCTION public.set_role_permission(p_org uuid, p_role text, p_key text, p_value boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_role_permission(p_org uuid, p_role text, p_key text, p_value boolean) TO authenticated;
GRANT ALL ON FUNCTION public.set_role_permission(p_org uuid, p_role text, p_key text, p_value boolean) TO service_role;

-- ACL: FUNCTION set_user_permission(p_membership uuid, p_key text, p_value boolean)
REVOKE ALL ON FUNCTION public.set_user_permission(p_membership uuid, p_key text, p_value boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_user_permission(p_membership uuid, p_key text, p_value boolean) TO authenticated;
GRANT ALL ON FUNCTION public.set_user_permission(p_membership uuid, p_key text, p_value boolean) TO service_role;

-- ACL: FUNCTION staff_can(p text)
REVOKE ALL ON FUNCTION public.staff_can(p text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.staff_can(p text) TO service_role;

-- ACL: FUNCTION staff_list()
REVOKE ALL ON FUNCTION public.staff_list() FROM PUBLIC;
GRANT ALL ON FUNCTION public.staff_list() TO authenticated;
GRANT ALL ON FUNCTION public.staff_list() TO service_role;

-- ACL: FUNCTION staff_reset_mfa(p_user uuid)
REVOKE ALL ON FUNCTION public.staff_reset_mfa(p_user uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.staff_reset_mfa(p_user uuid) TO authenticated;
GRANT ALL ON FUNCTION public.staff_reset_mfa(p_user uuid) TO service_role;

-- ACL: FUNCTION staff_update(p_user uuid, p_func text, p_reply boolean, p_assign boolean, p_orgs boolean, p_active boolean, p_street boolean, p_kb_edit boolean, p_kb_verify boolean, p_billing_view boolean, p_billing_pay boolean, p_billing_proofs boolean, p_billing_void boolean, p_billing_remind boolean, p_billing_notes boolean, p_errors_view boolean, p_errors_review boolean, p_billing_churn boolean)
REVOKE ALL ON FUNCTION public.staff_update(p_user uuid, p_func text, p_reply boolean, p_assign boolean, p_orgs boolean, p_active boolean, p_street boolean, p_kb_edit boolean, p_kb_verify boolean, p_billing_view boolean, p_billing_pay boolean, p_billing_proofs boolean, p_billing_void boolean, p_billing_remind boolean, p_billing_notes boolean, p_errors_view boolean, p_errors_review boolean, p_billing_churn boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.staff_update(p_user uuid, p_func text, p_reply boolean, p_assign boolean, p_orgs boolean, p_active boolean, p_street boolean, p_kb_edit boolean, p_kb_verify boolean, p_billing_view boolean, p_billing_pay boolean, p_billing_proofs boolean, p_billing_void boolean, p_billing_remind boolean, p_billing_notes boolean, p_errors_view boolean, p_errors_review boolean, p_billing_churn boolean) TO authenticated;
GRANT ALL ON FUNCTION public.staff_update(p_user uuid, p_func text, p_reply boolean, p_assign boolean, p_orgs boolean, p_active boolean, p_street boolean, p_kb_edit boolean, p_kb_verify boolean, p_billing_view boolean, p_billing_pay boolean, p_billing_proofs boolean, p_billing_void boolean, p_billing_remind boolean, p_billing_notes boolean, p_errors_view boolean, p_errors_review boolean, p_billing_churn boolean) TO service_role;

-- ACL: FUNCTION user_slots(p_org uuid, p_user uuid, p_new_role public.app_role, p_new_custom uuid)
REVOKE ALL ON FUNCTION public.user_slots(p_org uuid, p_user uuid, p_new_role public.app_role, p_new_custom uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.user_slots(p_org uuid, p_user uuid, p_new_role public.app_role, p_new_custom uuid) TO service_role;

-- ACL: FUNCTION validate_shift_staff()
REVOKE ALL ON FUNCTION public.validate_shift_staff() FROM PUBLIC;
GRANT ALL ON FUNCTION public.validate_shift_staff() TO service_role;

-- ACL: TABLE custom_roles
GRANT ALL ON TABLE public.custom_roles TO authenticated;
GRANT ALL ON TABLE public.custom_roles TO service_role;

-- ACL: TABLE rubro_roles
GRANT ALL ON TABLE public.rubro_roles TO authenticated;
GRANT ALL ON TABLE public.rubro_roles TO service_role;
