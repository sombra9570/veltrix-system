-- Meseros que cobran: permiso "tables.charge" (Cobrar las cuentas en su propia caja).
-- Lo enciende el administrador por mesero (apagado por defecto). Con el permiso, el mesero abre su turno en "Mi caja"
-- y cobra las cuentas de sus mesas (y las de otros meseros si además tiene "Atender mesas de otros meseros").
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.perm_catalog()'::regprocedure);
  n := replace(d, $x$'org.branding', 'tables.qr_alert']$x$, $x$'org.branding', 'tables.qr_alert', 'tables.charge']$x$);
  assert n <> d, 'catálogo'; execute n;

  d := pg_get_functiondef('public.role_offered_keys_base(text)'::regprocedure);
  n := replace(d, $x$when 'waiter' then array['products.see_code','sales.cancel_request','tables.remove_item','tables.void_sent','tables.discount','tables.transfer','tables.others','tables.close','tables.split','tables.reopen','tables.reservations','tables.release','tables.fire','tables.customer','tables.qr_alert']$x$,
                  $x$when 'waiter' then array['products.see_code','sales.cancel_request','tables.remove_item','tables.void_sent','tables.discount','tables.transfer','tables.others','tables.close','tables.split','tables.reopen','tables.reservations','tables.release','tables.fire','tables.customer','tables.qr_alert','tables.charge']$x$);
  assert n <> d, 'ofrecidos mesero'; execute n;
end $mig$;

create or replace function public.can_charge_tables(p_branch uuid)
 returns boolean language sql stable security definer set search_path to 'public'
as $$ select has_branch_role(p_branch, '{waiter}') and has_perm('tables.charge', p_branch); $$;

-- Cajas que puede abrir: también las de su sucursal si es mesero con el permiso
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.cashier_home()'::regprocedure);
  n := replace(d, $x$and (has_branch_role(r.branch_id, '{cashier}') or owner_of_branch(r.branch_id))$x$,
                  $x$and (has_branch_role(r.branch_id, '{cashier}') or owner_of_branch(r.branch_id) or can_charge_tables(r.branch_id))$x$);
  assert n <> d, 'cajas'; execute n;
end $mig$;

-- Mostrar "Mi caja" en el menú del mesero solo si tiene el permiso en alguna sucursal
create or replace function public.my_can_charge_tables()
 returns boolean language sql stable security definer set search_path to 'public'
as $$ select exists (select 1 from memberships m where m.user_id = auth.uid() and m.is_active and m.deleted_at is null
                       and m.branch_id is not null and can_charge_tables(m.branch_id)); $$;

-- Abrir turno: cajero, dueño o mesero con el permiso
drop policy if exists shifts_insert on public.register_shifts;
create policy shifts_insert on public.register_shifts for insert to authenticated
  with check ((cashier_id = (select auth.uid())) and (has_branch_role(branch_id, '{cashier}'::app_role[]) or owner_of_branch(branch_id) or can_charge_tables(branch_id))
              and status = 'open'::shift_status and expected_cash is null and declared_cash is null and difference is null and org_writable(org_id));

-- Cola de cobro: el mesero (sin rol de caja) ve solo cuentas de mesa: las suyas, o todas si atiende mesas de otros
create or replace function public.get_cashier_queue()
 returns table(order_id uuid, customer_id uuid, customer_name text, vendor_name text, total numeric, balance numeric, created_at timestamp with time zone)
 language sql stable security definer set search_path to 'public'
as $function$
  select o.id, c.id, coalesce((select dt.name from dining_tables dt where dt.id = o.table_id), c.name), pv.full_name, o.total_amount,
         o.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0),
         o.created_at
    from orders o
    join customers c on c.id = o.customer_id
    join profiles pv on pv.id = o.vendor_id
   where o.status = 'confirmed' and o.payment_condition = 'cash'
     and o.approval_status in ('auto_approved','approved')
     and o.branch_id in (select branch_id from register_shifts where cashier_id = auth.uid() and status = 'open')
     and o.total_amount - coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0) > 0
     and (has_branch_role(o.branch_id, '{cashier}') or owner_of_branch(o.branch_id) or is_branch_manager(o.branch_id)
          or (o.table_id is not null and can_charge_tables(o.branch_id)
              and (o.vendor_id = auth.uid() or has_perm('tables.others', o.branch_id))))
   order by o.created_at;
$function$;

revoke all on function public.can_charge_tables(uuid) from public, anon;
revoke all on function public.my_can_charge_tables() from public, anon;

-- El turno de caja lo valida también el disparador: el mesero con el permiso puede abrir el suyo
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.validate_shift_staff()'::regprocedure);
  n := replace(d, $x$    perform assert_staff(new.cashier_id, new.branch_id, 'cashier');$x$,
                  $x$    if not (new.cashier_id = auth.uid() and can_charge_tables(new.branch_id)) then
      perform assert_staff(new.cashier_id, new.branch_id, 'cashier');
    end if;$x$);
  assert n <> d, 'turno'; execute n;
end $mig$;
