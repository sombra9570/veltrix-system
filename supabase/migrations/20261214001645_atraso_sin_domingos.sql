-- Días de atraso: los domingos no cuentan. Una sola función para contarlos: la usan la calificación del cliente
-- y la baja de un cliente incobrable (180 días de atraso).
CREATE OR REPLACE FUNCTION public.days_late(p_due date, p_today date) RETURNS integer
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  -- Días desde el vencimiento hasta hoy, sin contar los domingos (0 si todavía no vence)
  select count(*)::integer
    from generate_series(p_due + 1, p_today, interval '1 day') d
   where extract(isodow from d) <> 7;
$$;

revoke all on function public.days_late(date, date) from public, anon;
grant execute on function public.days_late(date, date) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.customer_rating(p_customer uuid) RETURNS text
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  with i as (
    select i.due_date, i.amount, coalesce(t.paid, 0) as paid, t.last_at::date as last_pay, branch_today(o.branch_id) as today
      from installments i join orders o on o.id = i.order_id left join installment_totals t on t.installment_id = i.id
     where o.customer_id = p_customer and o.status = 'confirmed' and o.payment_condition = 'credit'
       and o.approval_status in ('auto_approved', 'approved')
  ), s as (
    select count(*) filter (where due_date < today) as due_n,
           count(*) filter (where due_date < today and paid >= amount and last_pay <= due_date) as on_time,
           coalesce(max(days_late(due_date, today)) filter (where due_date < today and paid < amount), 0) as late_days
      from i
  )
  select case when due_n = 0 then 'new'
              when late_days = 0 and on_time::numeric / due_n >= 0.8 then 'green'
              when late_days <= 3 and on_time::numeric / due_n >= 0.5 then 'yellow'
              when late_days <= 15 then 'orange'
              else 'red' end
    from s;
$$;

revoke all on function public.customer_rating(uuid) from public, anon, authenticated;
grant execute on function public.customer_rating(uuid) to service_role;

CREATE OR REPLACE FUNCTION public.owner_write_off_customer(p_customer uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c customers%rowtype; r collection_routes%rowtype; v_debt numeric; v_orders integer;
begin
  select * into c from customers where id = p_customer and deleted_at is null;
  if not found then raise exception 'Sin permiso'; end if;
  select * into r from collection_routes where id = c.route_id and deleted_at is null;
  if not found or not is_org_owner(r.org_id) then raise exception 'LOAN_NO_PERMISSION'; end if;
  if not exists (
    select 1 from installments i join orders o on o.id = i.order_id
     where o.customer_id = c.id and o.status = 'confirmed' and o.approval_status in ('auto_approved','approved')
       and days_late(i.due_date, branch_today(o.branch_id)) >= 180
       and i.amount - installment_paid(i.id) > 0
  ) then raise exception 'WRITEOFF_TOO_EARLY'; end if;

  v_debt := customer_open_balance(c.id);
  select count(*) into v_orders from orders o where o.customer_id = c.id and o.status = 'confirmed';

  perform set_config('veltrix.loan_cancel', 'on', true);
  update orders set status = 'cancelled' where customer_id = c.id and status = 'confirmed';
  perform set_config('veltrix.loan_cancel', '', true);
  update loans set cancelled_at = now() where customer_id = c.id and cancelled_at is null;
  update customers set deleted_at = now() where id = c.id;

  insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
  values (r.org_id, r.branch_id, 'customers', c.id, 'write_off_customer', auth.uid(),
          jsonb_build_object('customer', c.name, 'route', r.name, 'debt_written_off', v_debt, 'credits', v_orders));
end $$;

revoke all on function public.owner_write_off_customer(uuid) from public, anon;
grant execute on function public.owner_write_off_customer(uuid) to authenticated, service_role;
