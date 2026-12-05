-- Restaurante con delivery: panel propio "Delivery" para el administrador y quien él autorice.
-- Permisos (uno por acción):
--   delivery.view    ver el panel de Delivery (pedidos en curso y entregados)
--   delivery.accept  aceptar o rechazar los pedidos de delivery que llegan
--   delivery.assign  asignar repartidor y marcar la salida / entrega
--   delivery.cash    recibir el efectivo que traen los repartidores
-- Cajero y recepción: ver, aceptar y recibir efectivo vienen encendidos (ya lo hacían); asignar, apagado.
-- Supervisor y gerente: todo encendido. El mesero ya no lo ve.

do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.perm_catalog()'::regprocedure);
  n := replace(d, $x$'supplies.waste']$x$, $x$'supplies.waste', 'delivery.view', 'delivery.accept', 'delivery.assign', 'delivery.cash']$x$);
  assert n <> d, 'catálogo';
  execute n;

  d := pg_get_functiondef('public.role_offered_keys_base(text)'::regprocedure);
  n := replace(d, $x$'tables.reopen','tables.reservations','tables.release']$x$, $x$'tables.reopen','tables.reservations','tables.release','delivery.view','delivery.accept','delivery.assign','delivery.cash']$x$);
  assert n <> d, 'ofrecidos cajero';
  d := n;
  n := replace(d, $x$when 'reception' then array['customers.create','customers.edit','customers.view_docs','customers.upload_docs','products.see_code','sales.cancel_request','store.orders','cash.expense','cash.withdraw','cash.deposit','cash.change_fund','payments.reverse','workshop.remove_line','workshop.invoice']$x$,
                  $x$when 'reception' then array['customers.create','customers.edit','customers.view_docs','customers.upload_docs','products.see_code','sales.cancel_request','store.orders','cash.expense','cash.withdraw','cash.deposit','cash.change_fund','payments.reverse','workshop.remove_line','workshop.invoice','delivery.view','delivery.accept','delivery.assign','delivery.cash']$x$);
  assert n <> d, 'ofrecidos recepción';
  execute n;

  d := pg_get_functiondef('public.role_default_keys(text)'::regprocedure);
  n := replace(d, $x$'tables.split','tables.reservations','tables.release']$x$, $x$'tables.split','tables.reservations','tables.release','delivery.view','delivery.accept','delivery.cash']$x$);
  assert n <> d, 'por defecto cajero';
  d := n;
  n := replace(d, $x$when 'reception' then array['customers.create','customers.edit','customers.view_docs','customers.upload_docs','products.see_code','sales.cancel_request','store.orders']$x$,
                  $x$when 'reception' then array['customers.create','customers.edit','customers.view_docs','customers.upload_docs','products.see_code','sales.cancel_request','store.orders','delivery.view','delivery.accept','delivery.cash']$x$);
  assert n <> d, 'por defecto recepción';
  execute n;
end $mig$;

-- Quién atiende delivery en una sucursal: administración, caja o recepción, y cada acción con su permiso
create or replace function public.can_delivery(p_branch uuid, p_key text)
 returns boolean language sql stable security definer set search_path to 'public'
as $$ select (is_branch_manager(p_branch) or has_branch_role(p_branch, '{cashier,reception}')) and has_perm(p_key, p_branch); $$;

do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.delivery_requests_list(uuid)'::regprocedure);
  n := replace(d, $x$if not can_serve_tables(p_branch) then$x$, $x$if not can_delivery(p_branch, 'delivery.accept') then$x$);
  assert n <> d, 'requests_list'; execute n;

  d := pg_get_functiondef('public.delivery_request_resolve(uuid,boolean,text)'::regprocedure);
  n := replace(d, $x$if not can_serve_tables(r.branch_id) then$x$, $x$if not can_delivery(r.branch_id, 'delivery.accept') then$x$);
  assert n <> d, 'request_resolve'; execute n;

  d := pg_get_functiondef('public.delivery_cash_list(uuid)'::regprocedure);
  n := replace(d, $x$if not can_serve_tables(p_branch) then$x$, $x$if not can_delivery(p_branch, 'delivery.cash') then$x$);
  assert n <> d, 'cash_list'; execute n;

  d := pg_get_functiondef('public.delivery_cash_receive(uuid,numeric)'::regprocedure);
  n := replace(d, $x$if not can_serve_tables(dc.branch_id) then$x$, $x$if not can_delivery(dc.branch_id, 'delivery.cash') then$x$);
  assert n <> d, 'cash_receive'; execute n;

  d := pg_get_functiondef('public.delivery_assign(uuid,uuid)'::regprocedure);
  n := replace(d, $x$if not can_serve_tables(o.branch_id) then$x$, $x$if not can_delivery(o.branch_id, 'delivery.assign') then$x$);
  assert n <> d, 'assign'; execute n;

  d := pg_get_functiondef('public.delivery_drivers(uuid)'::regprocedure);
  n := replace(d, $x$if not can_serve_tables(p_branch) then$x$, $x$if not can_delivery(p_branch, 'delivery.assign') then$x$);
  assert n <> d, 'drivers'; execute n;

  d := pg_get_functiondef('public.delivery_orders_list(uuid,boolean)'::regprocedure);
  n := replace(d, $x$v_mgr := can_serve_tables(p_branch);$x$, $x$v_mgr := can_delivery(p_branch, 'delivery.view');$x$);
  assert n <> d, 'orders_list'; execute n;

  d := pg_get_functiondef('public.delivery_set_status'::regproc);
  n := replace(d, $x$v_mgr := can_serve_tables(o.branch_id);$x$, $x$v_mgr := can_delivery(o.branch_id, 'delivery.assign');$x$);
  assert n <> d, 'set_status'; execute n;
end $mig$;

-- Sucursales con delivery encendido donde la persona puede ver el panel, con lo que puede hacer en cada una
create or replace function public.my_delivery_branches()
 returns jsonb language sql stable security definer set search_path to 'public'
as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'company', c.legal_name, 'currency', c.base_currency,
           'org_id', b.org_id, 'can', jsonb_build_object('accept', can_delivery(b.id, 'delivery.accept'),
           'assign', can_delivery(b.id, 'delivery.assign'), 'cash', can_delivery(b.id, 'delivery.cash'))) order by c.legal_name, b.code), '[]'::jsonb)
    from branches b join companies c on c.id = b.company_id
   where b.deleted_at is null and b.delivery_enabled and b.org_id = (select org_id from profiles where id = auth.uid())
     and can_delivery(b.id, 'delivery.view');
$$;

create or replace function public.my_delivery_access()
 returns boolean language sql stable security definer set search_path to 'public'
as $$ select jsonb_array_length(my_delivery_branches()) > 0; $$;

revoke all on function public.can_delivery(uuid, text) from public, anon, authenticated;
revoke all on function public.my_delivery_branches() from public, anon;
revoke all on function public.my_delivery_access() from public, anon;
grant execute on function public.my_delivery_branches() to authenticated;
grant execute on function public.my_delivery_access() to authenticated;
