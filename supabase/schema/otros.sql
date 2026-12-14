-- Sin tema asignado (agregar en scripts/schema/temas.py)
-- Generado desde la base de datos real por scripts/schema/dividir.py. No editar a mano:
-- los cambios se hacen con una migración nueva en supabase/migrations/.

-- ======================================================================
-- Tablas
-- ======================================================================

-- TABLE: workshop_appointments
CREATE TABLE public.workshop_appointments (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    company_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    customer_id uuid,
    asset_id uuid,
    customer_name text NOT NULL,
    phone text,
    vehicle text,
    reason text,
    scheduled_at timestamp with time zone NOT NULL,
    status text DEFAULT 'scheduled'::text NOT NULL,
    work_order_id uuid,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT workshop_appointments_status_check CHECK ((status = ANY (ARRAY['scheduled'::text, 'arrived'::text, 'cancelled'::text, 'no_show'::text])))
);

-- TABLE: workshop_tech_rates
CREATE TABLE public.workshop_tech_rates (
    branch_id uuid NOT NULL,
    user_id uuid NOT NULL,
    commission_pct numeric(5,2) DEFAULT 0 NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT workshop_tech_rates_commission_pct_check CHECK (((commission_pct >= (0)::numeric) AND (commission_pct <= (100)::numeric)))
);

-- ======================================================================
-- Restricciones e índices
-- ======================================================================

-- CONSTRAINT: workshop_appointments workshop_appointments_pkey
ALTER TABLE ONLY public.workshop_appointments
    ADD CONSTRAINT workshop_appointments_pkey PRIMARY KEY (id);

-- CONSTRAINT: workshop_tech_rates workshop_tech_rates_pkey
ALTER TABLE ONLY public.workshop_tech_rates
    ADD CONSTRAINT workshop_tech_rates_pkey PRIMARY KEY (branch_id, user_id);

-- INDEX: workshop_appointments_day_idx
CREATE INDEX workshop_appointments_day_idx ON public.workshop_appointments USING btree (branch_id, scheduled_at);

-- FK CONSTRAINT: workshop_appointments workshop_appointments_asset_id_fkey
ALTER TABLE ONLY public.workshop_appointments
    ADD CONSTRAINT workshop_appointments_asset_id_fkey FOREIGN KEY (asset_id) REFERENCES public.assets(id);

-- FK CONSTRAINT: workshop_appointments workshop_appointments_created_by_fkey
ALTER TABLE ONLY public.workshop_appointments
    ADD CONSTRAINT workshop_appointments_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.profiles(id);

-- FK CONSTRAINT: workshop_appointments workshop_appointments_customer_id_fkey
ALTER TABLE ONLY public.workshop_appointments
    ADD CONSTRAINT workshop_appointments_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES public.customers(id);

-- FK CONSTRAINT: workshop_appointments workshop_appointments_work_order_id_fkey
ALTER TABLE ONLY public.workshop_appointments
    ADD CONSTRAINT workshop_appointments_work_order_id_fkey FOREIGN KEY (work_order_id) REFERENCES public.work_orders(id);

-- FK CONSTRAINT: workshop_tech_rates workshop_tech_rates_branch_id_fkey
ALTER TABLE ONLY public.workshop_tech_rates
    ADD CONSTRAINT workshop_tech_rates_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: workshop_tech_rates workshop_tech_rates_user_id_fkey
ALTER TABLE ONLY public.workshop_tech_rates
    ADD CONSTRAINT workshop_tech_rates_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id);

-- ======================================================================
-- Funciones
-- ======================================================================

-- FUNCTION: _wo_check_advance(uuid)
CREATE FUNCTION public._wo_check_advance(p_wo uuid) RETURNS void
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if wo_advance_total(p_wo) > coalesce((select sum(i.line_total) from order_items i join work_orders w on w.order_id = i.order_id where w.id = p_wo), 0) + 0.004 then
    raise exception 'WO_ADVANCE_EXCEEDS';
  end if;
end $$;

-- FUNCTION: _wo_for(uuid, text)
CREATE FUNCTION public._wo_for(p_wo uuid, p_perm text) RETURNS public.work_orders
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare w work_orders%rowtype;
begin
  select * into w from work_orders where id = p_wo;
  if not found then raise exception 'Orden inexistente'; end if;
  if not can_work_shop(w.branch_id) or not wo_visible(w) then raise exception 'Sin permiso'; end if;
  if p_perm is not null and not has_perm(p_perm, w.branch_id) then raise exception 'PERM_DENIED'; end if;
  return w;
end $$;

-- FUNCTION: companies_inv_format()
CREATE FUNCTION public.companies_inv_format() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
begin
  if tg_op = 'UPDATE' and new.business_categories is not distinct from old.business_categories then return new; end if;
  -- Solo si la empresa aún no eligió formato y no tiene movimientos de inventario
  if new.inv_costing = 'avg' and not new.inv_lots
     and exists (select 1 from unnest(coalesce(new.business_categories, '{}')) c where inv_perishable(c))
     and (tg_op = 'INSERT' or not exists (select 1 from stock_movements s where s.company_id = new.id)) then
    new.inv_costing := 'fifo';
    new.inv_lots := true;
  end if;
  return new;
end $$;

-- FUNCTION: days_late(date, date)
CREATE FUNCTION public.days_late(p_due date, p_today date) RETURNS integer
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  -- Días desde el vencimiento hasta hoy, sin contar los domingos (0 si todavía no vence)
  select count(*)::integer
    from generate_series(p_due + 1, p_today, interval '1 day') d
   where extract(isodow from d) <> 7;
$$;

-- FUNCTION: workshop_offered_keys(text)
CREATE FUNCTION public.workshop_offered_keys(p_role text) RETURNS text[]
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case
    when p_role in ('supervisor', 'manager') then workshop_perm_keys()
    when p_role = 'reception' then array_remove(workshop_perm_keys(), 'workshop.advance')
    when p_role = 'technician' then array['workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor', 'workshop.progress',
      'workshop.view_all', 'workshop.remove_line', 'workshop.parts_order']
    when p_role = 'cashier' then array['workshop.invoice', 'workshop.deliver', 'workshop.deliver_unpaid', 'workshop.advance']
    else '{}'::text[] end;
$$;

-- FUNCTION: workshop_perm_default(text, text)
CREATE FUNCTION public.workshop_perm_default(p_role text, p_key text) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case
    when p_role in ('supervisor', 'manager') then true
    when p_role = 'reception' then p_key in ('workshop.create', 'workshop.assign', 'workshop.diagnose', 'workshop.add_parts',
      'workshop.add_labor', 'workshop.quote', 'workshop.progress', 'workshop.view_all', 'workshop.remove_line',
      'workshop.invoice', 'workshop.deliver', 'workshop.parts_order', 'workshop.warranty',
      'workshop.appointments', 'workshop.reminders')
    when p_role = 'technician' then p_key in ('workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor', 'workshop.progress')
    when p_role = 'cashier' then p_key in ('workshop.invoice', 'workshop.deliver', 'workshop.advance')
    else false end;
$$;

-- FUNCTION: workshop_perm_keys()
CREATE FUNCTION public.workshop_perm_keys() RETURNS text[]
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select array['workshop.create', 'workshop.assign', 'workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor',
    'workshop.price', 'workshop.remove_line', 'workshop.quote', 'workshop.progress', 'workshop.view_all', 'workshop.invoice',
    'workshop.deliver', 'workshop.deliver_unpaid', 'workshop.cancel', 'workshop.advance', 'workshop.parts_order',
    'workshop.warranty', 'workshop.appointments', 'workshop.reminders', 'workshop.reports'];
$$;

-- FUNCTION: workshop_report(uuid, date, date)
CREATE FUNCTION public.workshop_report(p_branch uuid, p_from date, p_to date) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_tz text;
begin
  if not can_work_shop(p_branch) or not has_perm('workshop.reports', p_branch) then raise exception 'PERM_DENIED'; end if;
  select coalesce(timezone, 'UTC') into v_tz from branches where id = p_branch;
  return (with
    inv as (  -- órdenes facturadas en el periodo
      select w.id, w.technician_id, w.warranty_of, w.received_at, o.total_amount
        from work_orders w join orders o on o.id = w.order_id
       where w.branch_id = p_branch and o.status = 'confirmed'
         and (coalesce(o.confirmed_at, o.updated_at) at time zone v_tz)::date between p_from and p_to),
    lines as (select i.*, inv.technician_id as wo_tech from inv join work_orders w on w.id = inv.id join order_items i on i.order_id = w.order_id),
    done as (  -- tiempo de reparación de las órdenes terminadas en el periodo
      select e.work_order_id, max(e.at) as done_at from work_order_events e join work_orders w on w.id = e.work_order_id
       where w.branch_id = p_branch and e.to_status = 'done' and (e.at at time zone v_tz)::date between p_from and p_to
       group by e.work_order_id)
    select jsonb_build_object(
      'received', (select count(*) from work_orders w where w.branch_id = p_branch and (w.received_at at time zone v_tz)::date between p_from and p_to),
      'delivered', (select count(*) from work_orders w where w.branch_id = p_branch and w.status = 'delivered' and (w.delivered_at at time zone v_tz)::date between p_from and p_to),
      'invoiced', (select count(*) from inv),
      'revenue', (select coalesce(sum(total_amount), 0) from inv),
      'labor', (select coalesce(sum(line_total), 0) from lines where item_kind = 'labor'),
      'parts', (select coalesce(sum(line_total), 0) from lines where item_kind <> 'labor'),
      'warranty_returns', (select count(*) from work_orders w where w.branch_id = p_branch and w.warranty_of is not null and (w.received_at at time zone v_tz)::date between p_from and p_to),
      'avg_days', (select round(avg(extract(epoch from (d.done_at - w.received_at)) / 86400)::numeric, 1) from done d join work_orders w on w.id = d.work_order_id),
      'open', (select jsonb_object_agg(s, n) from (select w.status::text s, count(*) n from work_orders w where w.branch_id = p_branch and w.status not in ('delivered', 'cancelled') group by 1) x),
      'technicians', (select coalesce(jsonb_agg(t order by t->>'name'), '[]'::jsonb) from (
        select jsonb_build_object('id', p.id, 'name', p.full_name,
          'orders', (select count(*) from done d join work_orders w on w.id = d.work_order_id where w.technician_id = p.id),
          'hours', (select coalesce(sum(wo_repair_hours(d.work_order_id)), 0) from done d join work_orders w on w.id = d.work_order_id where w.technician_id = p.id),
          'labor', (select coalesce(sum(l.line_total), 0) from lines l where l.item_kind = 'labor' and coalesce(l.technician_id, l.wo_tech) = p.id),
          'returns', (select count(*) from work_orders r join work_orders orig on orig.id = r.warranty_of
                       where r.branch_id = p_branch and orig.technician_id = p.id and (r.received_at at time zone v_tz)::date between p_from and p_to),
          'pct', coalesce((select commission_pct from workshop_tech_rates where branch_id = p_branch and user_id = p.id), 0)) as t
          from memberships m join profiles p on p.id = m.user_id
         where m.branch_id = p_branch and m.role = 'technician' and m.deleted_at is null) z),
      'can_set_commission', is_branch_manager(p_branch)));
end $$;

-- ======================================================================
-- Seguridad por fila (RLS)
-- ======================================================================

-- ROW SECURITY: workshop_appointments
ALTER TABLE public.workshop_appointments ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: workshop_tech_rates
ALTER TABLE public.workshop_tech_rates ENABLE ROW LEVEL SECURITY;

-- ======================================================================
-- Permisos (GRANT/REVOKE)
-- ======================================================================

-- ACL: FUNCTION _wo_check_advance(p_wo uuid)
REVOKE ALL ON FUNCTION public._wo_check_advance(p_wo uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._wo_check_advance(p_wo uuid) TO service_role;

-- ACL: FUNCTION _wo_for(p_wo uuid, p_perm text)
REVOKE ALL ON FUNCTION public._wo_for(p_wo uuid, p_perm text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._wo_for(p_wo uuid, p_perm text) TO service_role;

-- ACL: FUNCTION companies_inv_format()
GRANT ALL ON FUNCTION public.companies_inv_format() TO authenticated;
GRANT ALL ON FUNCTION public.companies_inv_format() TO service_role;

-- ACL: FUNCTION days_late(p_due date, p_today date)
REVOKE ALL ON FUNCTION public.days_late(p_due date, p_today date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.days_late(p_due date, p_today date) TO authenticated;
GRANT ALL ON FUNCTION public.days_late(p_due date, p_today date) TO service_role;

-- ACL: FUNCTION workshop_offered_keys(p_role text)
REVOKE ALL ON FUNCTION public.workshop_offered_keys(p_role text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.workshop_offered_keys(p_role text) TO service_role;

-- ACL: FUNCTION workshop_perm_default(p_role text, p_key text)
REVOKE ALL ON FUNCTION public.workshop_perm_default(p_role text, p_key text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.workshop_perm_default(p_role text, p_key text) TO service_role;

-- ACL: FUNCTION workshop_perm_keys()
REVOKE ALL ON FUNCTION public.workshop_perm_keys() FROM PUBLIC;
GRANT ALL ON FUNCTION public.workshop_perm_keys() TO service_role;

-- ACL: FUNCTION workshop_report(p_branch uuid, p_from date, p_to date)
REVOKE ALL ON FUNCTION public.workshop_report(p_branch uuid, p_from date, p_to date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.workshop_report(p_branch uuid, p_from date, p_to date) TO authenticated;
GRANT ALL ON FUNCTION public.workshop_report(p_branch uuid, p_from date, p_to date) TO service_role;

-- ACL: TABLE workshop_appointments
GRANT ALL ON TABLE public.workshop_appointments TO authenticated;
GRANT ALL ON TABLE public.workshop_appointments TO service_role;

-- ACL: TABLE workshop_tech_rates
GRANT ALL ON TABLE public.workshop_tech_rates TO authenticated;
GRANT ALL ON TABLE public.workshop_tech_rates TO service_role;
