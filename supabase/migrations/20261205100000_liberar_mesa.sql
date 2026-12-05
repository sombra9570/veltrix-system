-- Restaurante: cancelar el pedido de una mesa y dejarla libre (el cliente se arrepintió o se fue sin consumir).
--   tables.release  cancelar el pedido abierto de la mesa y liberarla
-- Los platos que tenga se quitan con las mismas reglas de siempre:
--   sin preparar → tables.remove_item ; ya en cocina → tables.void_sent (queda registrado como anulación)
-- Si falta alguno de esos permisos, no se cancela nada.

do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.perm_catalog()'::regprocedure);
  n := replace(d, $x$'tables.reopen', 'tables.reservations']$x$, $x$'tables.reopen', 'tables.reservations', 'tables.release']$x$);
  assert n <> d, 'catálogo';
  execute n;

  d := pg_get_functiondef('public.role_offered_keys_base(text)'::regprocedure);
  n := replace(d, $x$'tables.reopen','tables.reservations']$x$, $x$'tables.reopen','tables.reservations','tables.release']$x$);
  assert n <> d, 'ofrecidos';
  execute n;

  d := pg_get_functiondef('public.role_default_keys(text)'::regprocedure);
  -- cajero
  n := replace(d, $x$'tables.close','tables.split','tables.reservations']$x$, $x$'tables.close','tables.split','tables.reservations','tables.release']$x$);
  assert n <> d, 'por defecto cajero';
  d := n;
  -- mesero
  n := replace(d, $x$'tables.others','tables.close','tables.split']$x$, $x$'tables.others','tables.close','tables.split','tables.release']$x$);
  assert n <> d, 'por defecto mesero';
  execute n;
end $mig$;

create or replace function public.release_table(p_order uuid)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare o orders%rowtype; i record;
begin
  select * into o from orders where id = p_order for update;
  if not found or o.status <> 'draft' or o.order_type <> 'dine_in' then raise exception 'La cuenta ya está cerrada'; end if;
  perform table_check(o, 'tables.release');
  if not org_writable(o.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  for i in select id from order_items where order_id = o.id and kitchen_status is distinct from 'cancelled' loop
    perform remove_table_item(i.id);
  end loop;
  update orders set status = 'cancelled' where id = o.id;
  insert into audit_log (org_id, branch_id, table_name, row_id, action, actor_id, new_data)
  values (o.org_id, o.branch_id, 'orders', o.id, 'table_release', auth.uid(), jsonb_build_object('table', o.table_id));
end $function$;

revoke all on function public.release_table(uuid) from public, anon;
grant execute on function public.release_table(uuid) to authenticated;
