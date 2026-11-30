-- Borrar gastos de ruta (permiso collector.delete_expenses): el gasto se ANULA, no se elimina (cash_movements no permite borrar).
-- Anulado = monto 0 con el monto original guardado en voided_amount; así ningún total existente cambia de fórmula.
alter table public.cash_movements
  add column if not exists voided_at timestamptz,
  add column if not exists voided_by uuid references public.profiles(id),
  add column if not exists voided_amount numeric;
alter table public.cash_movements drop constraint if exists cash_movements_amount_check;
alter table public.cash_movements add constraint cash_movements_amount_check
  check (amount > 0 or (voided_at is not null and amount = 0));

-- Gastos del período abierto de una ruta (antes de la liquidación), con la marca de si quien consulta puede anularlos
create or replace function public.route_expenses(p_route uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare r collection_routes; v_can boolean;
begin
  select * into r from collection_routes where id = p_route and deleted_at is null and is_active;
  if not found then raise exception 'PERM_DENIED'; end if;
  if r.collector_id = auth.uid() then
    v_can := coalesce((r.permissions->>'collector.delete_expenses')::boolean, has_perm('collector.delete_expenses', r.branch_id));
  elsif r.supervisor_id = auth.uid() or is_org_manager(r.org_id) or is_org_owner(r.org_id) then
    v_can := has_perm('collector.delete_expenses', r.branch_id);
  else raise exception 'PERM_DENIED'; end if;
  return jsonb_build_object('can_delete', coalesce(v_can, false), 'items', coalesce((
    select jsonb_agg(jsonb_build_object('id', m.id, 'amount', coalesce(m.voided_amount, m.amount), 'description', m.description, 'at', m.created_at,
             'by', (select full_name from profiles where id = m.created_by), 'voided', m.voided_at is not null) order by m.created_at desc)
      from (select * from cash_movements x where x.route_id = p_route and x.type = 'expense' and not liquidated(x.route_id, x.created_at)
             order by x.created_at desc limit 100) m), '[]'::jsonb));
end $$;

create or replace function public.route_delete_expense(p_route uuid, p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare r collection_routes; m cash_movements; v uuid;
begin
  select * into r from collection_routes where id = p_route and deleted_at is null and is_active;
  if not found then raise exception 'PERM_DENIED'; end if;
  if r.collector_id = auth.uid() then
    perform assert_route_open(r.id);
    if not coalesce((r.permissions->>'collector.delete_expenses')::boolean, has_perm('collector.delete_expenses', r.branch_id)) then raise exception 'LOAN_NO_PERMISSION'; end if;
  elsif is_org_owner(r.org_id) then
    null;  -- el administrador siempre puede
  elsif r.supervisor_id = auth.uid() or is_org_manager(r.org_id) then
    r := _sup_active(p_route);   -- supervisor o gerente: con supervisión iniciada
    if not has_perm('collector.delete_expenses', r.branch_id) then raise exception 'LOAN_NO_PERMISSION'; end if;
  else raise exception 'PERM_DENIED'; end if;
  if not org_writable(r.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  select * into m from cash_movements where id = p_id and route_id = r.id and type = 'expense' for update;
  if not found or m.voided_at is not null then raise exception 'Gasto inexistente'; end if;
  if liquidated(m.route_id, m.created_at) then raise exception 'AFTER_CLOSE'; end if;
  update cash_movements set voided_amount = amount, amount = 0, voided_at = now(), voided_by = auth.uid() where id = m.id;
  select s.id into v from route_supervisions s where s.route_id = r.id and s.supervisor_id = auth.uid() and s.ended_at is null limit 1;
  if v is not null then
    insert into route_supervision_log (supervision_id, org_id, route_id, supervisor_id, action, detail)
    values (v, r.org_id, r.id, auth.uid(), 'other', jsonb_build_object('text', 'Eliminó un gasto de ' || m.amount || ': ' || coalesce(m.description, '')));
  end if;
end $$;

revoke execute on function public.route_expenses(uuid), public.route_delete_expense(uuid, uuid) from public, anon;
grant execute on function public.route_expenses(uuid), public.route_delete_expense(uuid, uuid) to authenticated;
