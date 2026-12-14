-- Sin tema asignado (agregar en scripts/schema/temas.py)
-- Generado desde la base de datos real por scripts/schema/dividir.py. No editar a mano:
-- los cambios se hacen con una migración nueva en supabase/migrations/.

-- ======================================================================
-- Funciones
-- ======================================================================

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

-- FUNCTION: workshop_perm_default(text, text)
CREATE FUNCTION public.workshop_perm_default(p_role text, p_key text) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  select case
    when p_role in ('supervisor', 'manager') then true
    when p_role = 'reception' then p_key in ('workshop.create', 'workshop.assign', 'workshop.diagnose', 'workshop.add_parts',
      'workshop.add_labor', 'workshop.quote', 'workshop.progress', 'workshop.view_all', 'workshop.remove_line',
      'workshop.invoice', 'workshop.deliver')
    when p_role = 'technician' then p_key in ('workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor', 'workshop.progress')
    when p_role = 'cashier' then p_key in ('workshop.invoice', 'workshop.deliver')
    else false end;
$$;

-- ======================================================================
-- Permisos (GRANT/REVOKE)
-- ======================================================================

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

-- ACL: FUNCTION workshop_perm_default(p_role text, p_key text)
REVOKE ALL ON FUNCTION public.workshop_perm_default(p_role text, p_key text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.workshop_perm_default(p_role text, p_key text) TO service_role;
