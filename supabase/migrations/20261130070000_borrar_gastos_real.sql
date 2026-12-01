-- Eliminar un gasto de ruta lo BORRA de verdad (sin quedar "anulados" en el sistema).
-- Solo se permite borrar movimientos de tipo gasto, desde route_delete_expense y antes de la liquidación; todo lo demás sigue sin poder borrarse.
create or replace function public.cash_mov_guard()
returns trigger language plpgsql as $$
begin
  if coalesce(current_setting('veltrix.delete_expense', true), '') = '1' and old.type = 'expense' and old.route_id is not null then
    return old;
  end if;
  raise exception 'Este registro no se puede modificar ni borrar';
end $$;
drop trigger if exists cash_mov_no_delete on public.cash_movements;
create trigger cash_mov_no_delete before delete on public.cash_movements for each row execute function public.cash_mov_guard();

-- Se quita lo del plan anterior (anulados)
alter table public.cash_movements drop constraint if exists cash_movements_amount_check;
alter table public.cash_movements add constraint cash_movements_amount_check check (amount > 0);
alter table public.cash_movements drop column if exists voided_at, drop column if exists voided_by, drop column if exists voided_amount;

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
    select jsonb_agg(jsonb_build_object('id', m.id, 'amount', m.amount, 'description', m.description, 'at', m.created_at,
             'by', (select full_name from profiles where id = m.created_by), 'voided', false) order by m.created_at desc)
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
    null;
  elsif r.supervisor_id = auth.uid() or is_org_manager(r.org_id) then
    r := _sup_active(p_route);
    if not has_perm('collector.delete_expenses', r.branch_id) then raise exception 'LOAN_NO_PERMISSION'; end if;
  else raise exception 'PERM_DENIED'; end if;
  if not org_writable(r.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  select * into m from cash_movements where id = p_id and route_id = r.id and type = 'expense' for update;
  if not found then raise exception 'Gasto inexistente'; end if;
  if liquidated(m.route_id, m.created_at) then raise exception 'AFTER_CLOSE'; end if;
  perform set_config('veltrix.delete_expense', '1', true);
  delete from cash_movements where id = m.id;
  perform set_config('veltrix.delete_expense', '', true);
  select s.id into v from route_supervisions s where s.route_id = r.id and s.supervisor_id = auth.uid() and s.ended_at is null limit 1;
  if v is not null then
    insert into route_supervision_log (supervision_id, org_id, route_id, supervisor_id, action, detail)
    values (v, r.org_id, r.id, auth.uid(), 'other', jsonb_build_object('text', 'Eliminó un gasto de ' || m.amount || ': ' || coalesce(m.description, '')));
  end if;
end $$;
