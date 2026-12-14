-- El adelanto se cobra en un turno de caja propio: en el taller solo el cajero abre caja, así que el permiso es de caja.
-- Para cobrarlo, el cajero con ese permiso ve las órdenes abiertas (no solo las terminadas).
create or replace function public.workshop_offered_keys(p_role text) returns text[]
  language sql immutable set search_path to 'public' as $$
  select case
    when p_role in ('supervisor', 'manager') then workshop_perm_keys()
    when p_role = 'reception' then array_remove(workshop_perm_keys(), 'workshop.advance')
    when p_role = 'technician' then array['workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor', 'workshop.progress',
      'workshop.view_all', 'workshop.remove_line', 'workshop.parts_order']
    when p_role = 'cashier' then array['workshop.invoice', 'workshop.deliver', 'workshop.deliver_unpaid', 'workshop.advance']
    else '{}'::text[] end;
$$;

create or replace function public.workshop_perm_default(p_role text, p_key text) returns boolean
  language sql immutable set search_path to 'public' as $$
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
revoke all on function public.workshop_offered_keys(text) from public, anon, authenticated;
revoke all on function public.workshop_perm_default(text, text) from public, anon, authenticated;

create or replace function public.wo_visible(w work_orders) returns boolean
  language sql stable security definer set search_path to 'public' as $$
  select has_perm('workshop.view_all', w.branch_id)
      or w.technician_id = auth.uid()
      or (has_branch_role(w.branch_id, '{cashier}')
          and (w.status in ('done', 'delivered')
               or (w.status <> 'cancelled' and has_perm('workshop.advance', w.branch_id))));
$$;
