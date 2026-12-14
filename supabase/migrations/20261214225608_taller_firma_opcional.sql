-- Taller: la firma del cliente en la recepción es opcional (decisión del usuario, 14 dic).
-- Se quita la regla WO_NO_SIGNATURE y el permiso workshop.skip_signature, que ya no hace nada.
-- La firma se sigue pudiendo tomar y sale en la orden impresa.

CREATE OR REPLACE FUNCTION public.workshop_perm_keys()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select array['workshop.create', 'workshop.assign', 'workshop.diagnose', 'workshop.add_parts', 'workshop.add_labor',
    'workshop.price', 'workshop.remove_line', 'workshop.quote', 'workshop.progress', 'workshop.view_all', 'workshop.invoice',
    'workshop.deliver', 'workshop.deliver_unpaid', 'workshop.cancel', 'workshop.advance', 'workshop.parts_order',
    'workshop.warranty', 'workshop.appointments', 'workshop.reminders', 'workshop.reports',
    'workshop.parts_receive', 'workshop.packages', 'workshop.invoice_credit', 'workshop.pay_commission'];
$function$;

CREATE OR REPLACE FUNCTION public.set_work_order_status(p_wo uuid, p_status work_order_status)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare w work_orders%rowtype; v_invoiced boolean;
begin
  select * into w from work_orders where id = p_wo for update;
  if not found then raise exception 'Orden inexistente'; end if;
  if w.status = p_status then return; end if;
  select status = 'confirmed' into v_invoiced from orders where id = w.order_id;
  if not (
       (w.status = 'received' and p_status in ('diagnosing', 'waiting_approval', 'waiting_parts', 'in_progress', 'cancelled'))
    or (w.status = 'diagnosing' and p_status in ('waiting_approval', 'waiting_parts', 'in_progress', 'cancelled'))
    or (w.status = 'waiting_approval' and p_status in ('diagnosing', 'waiting_parts', 'in_progress', 'cancelled'))
    or (w.status = 'waiting_parts' and p_status in ('in_progress', 'cancelled'))
    or (w.status = 'in_progress' and p_status in ('waiting_parts', 'done', 'cancelled'))
    or (w.status = 'done' and p_status = 'in_progress' and not v_invoiced)
    or (w.status = 'done' and p_status = 'delivered' and v_invoiced)
  ) then raise exception 'WO_BAD_STEP'; end if;
  -- Reparar exige la aprobación del cliente anotada
  if p_status in ('waiting_parts', 'in_progress') and w.approved_at is null then raise exception 'WO_NOT_APPROVED'; end if;
  if p_status = 'cancelled' and v_invoiced then raise exception 'La orden ya fue facturada'; end if;
  update work_orders set status = p_status,
         delivered_at = case when p_status = 'delivered' then now() else delivered_at end,
         cancelled_at = case when p_status = 'cancelled' then now() else cancelled_at end,
         quote_sent_at = case when p_status = 'waiting_approval' then now() else quote_sent_at end,
         updated_at = now()
   where id = w.id;
  insert into work_order_events (org_id, branch_id, work_order_id, from_status, to_status, actor)
  values (w.org_id, w.branch_id, w.id, w.status, p_status, auth.uid());
  -- Reloj: al salir de "En trabajo" se detiene; si el técnico asignado la pone en trabajo, empieza a correr el suyo
  if w.status = 'in_progress' then perform _wo_clock_stop(w.id, null); end if;
  if p_status = 'in_progress' and auth.uid() is not null and auth.uid() = w.technician_id then
    perform _wo_clock_stop(null, auth.uid());
    insert into work_order_time (org_id, branch_id, work_order_id, user_id) values (w.org_id, w.branch_id, w.id, auth.uid());
  end if;
end $function$;
