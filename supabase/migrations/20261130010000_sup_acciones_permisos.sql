-- Supervisor: préstamos, gastos, inversión y borrados según los permisos del administrador.
-- Funciones nuevas (envuelven las existentes, que no se modifican). Todas exigen supervisión activa y dejan registro.
create or replace function public._sup_active(p_route uuid)
returns collection_routes language plpgsql security definer set search_path = public as $$
declare r collection_routes; v uuid;
begin
  r := _sup_route(p_route);
  if r.supervisor_id is distinct from auth.uid() then raise exception 'PERM_DENIED'; end if;
  select s.id into v from route_supervisions s where s.route_id = r.id and s.supervisor_id = auth.uid() and s.ended_at is null limit 1;
  if v is null then raise exception 'SUPERVISION_NOT_STARTED'; end if;
  return r;
end $$;

create or replace function public._sup_note(p_route uuid, p_text text)
returns void language plpgsql security definer set search_path = public as $$
declare r collection_routes; v uuid;
begin
  r := _sup_route(p_route);
  select s.id into v from route_supervisions s where s.route_id = r.id and s.supervisor_id = auth.uid() and s.ended_at is null limit 1;
  if v is not null then
    insert into route_supervision_log (supervision_id, org_id, route_id, supervisor_id, action, detail)
    values (v, r.org_id, r.id, auth.uid(), 'other', jsonb_build_object('text', p_text));
  end if;
end $$;

create or replace function public.sup_create_loan(p_route uuid, p_customer uuid, p_principal numeric, p_interest numeric, p_count integer,
  p_every_days integer, p_first_due date, p_notes text, p_offline_uuid uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare r collection_routes; res jsonb;
begin
  r := _sup_active(p_route);
  if not has_perm('loans.create', r.branch_id) then raise exception 'LOAN_NO_PERMISSION'; end if;
  res := create_street_loan_v2(p_route, p_customer, p_principal, p_interest, p_count, p_every_days, p_first_due, p_notes, p_offline_uuid);
  perform _sup_note(p_route, 'Registró un préstamo de ' || p_principal || ' a ' || coalesce((select name from customers where id = p_customer), ''));
  return res;
end $$;

create or replace function public.sup_expense(p_route uuid, p_amount numeric, p_description text, p_offline_uuid uuid default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare r collection_routes; v_id uuid; v_cur char(3);
begin
  r := _sup_active(p_route);
  if not has_perm('collector.expenses', r.branch_id) then raise exception 'LOAN_NO_PERMISSION'; end if;
  perform assert_route_open(r.id);
  if p_offline_uuid is not null then
    select id into v_id from cash_movements where offline_uuid = p_offline_uuid;
    if v_id is not null then return v_id; end if;
  end if;
  if not org_writable(r.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Monto inválido'; end if;
  if coalesce(trim(p_description), '') = '' then raise exception 'Indique el motivo'; end if;
  select base_currency into v_cur from companies where id = r.company_id;
  insert into cash_movements (branch_id, type, amount, currency, route_id, description, created_by, offline_uuid)
  values (r.branch_id, 'expense', round(p_amount, 2), v_cur, r.id, trim(p_description), auth.uid(), p_offline_uuid)
  returning id into v_id;
  perform _sup_note(p_route, 'Registró un gasto de ' || round(p_amount, 2) || ': ' || trim(p_description));
  return v_id;
end $$;

create or replace function public.sup_fund_invest(p_route uuid, p_amount numeric, p_note text default null)
returns numeric language plpgsql security definer set search_path = public as $$
declare r collection_routes; res numeric;
begin
  r := _sup_active(p_route);
  if not has_perm('routes.invest', r.branch_id) then raise exception 'ROUTE_NO_PERMISSION'; end if;
  res := route_fund_move(p_route, 'investment', p_amount, p_note);
  perform _sup_note(p_route, 'Registró una inversión de ' || p_amount);
  return res;
end $$;

create or replace function public.sup_delete_credit(p_route uuid, p_order uuid)
returns void language plpgsql security definer set search_path = public as $$
declare r collection_routes;
begin
  r := _sup_active(p_route);
  if not exists (select 1 from loans where order_id = p_order and route_id = r.id) then raise exception 'Préstamo inexistente'; end if;
  perform collector_delete_credit(p_order);
  perform _sup_note(p_route, 'Borró un crédito');
end $$;

create or replace function public.sup_delete_customer(p_route uuid, p_customer uuid)
returns void language plpgsql security definer set search_path = public as $$
declare r collection_routes; v_name text;
begin
  r := _sup_active(p_route);
  select name into v_name from customers where id = p_customer and route_id = r.id and deleted_at is null;
  if v_name is null then raise exception 'Sin permiso'; end if;
  perform collector_delete_customer(p_customer);
  perform _sup_note(p_route, 'Borró al cliente ' || v_name);
end $$;

revoke execute on function public._sup_active(uuid), public._sup_note(uuid, text) from public, anon, authenticated;
revoke execute on function public.sup_create_loan(uuid, uuid, numeric, numeric, integer, integer, date, text, uuid), public.sup_expense(uuid, numeric, text, uuid),
  public.sup_fund_invest(uuid, numeric, text), public.sup_delete_credit(uuid, uuid), public.sup_delete_customer(uuid, uuid) from public, anon;
grant execute on function public.sup_create_loan(uuid, uuid, numeric, numeric, integer, integer, date, text, uuid), public.sup_expense(uuid, numeric, text, uuid),
  public.sup_fund_invest(uuid, numeric, text), public.sup_delete_credit(uuid, uuid), public.sup_delete_customer(uuid, uuid) to authenticated;

-- Solo agrega claves de lectura a sup_route_detail (lo demás queda igual)
do $$ declare d text; begin
  d := pg_get_functiondef('public.sup_route_detail'::regproc);
  if position('can_loan' in d) = 0 then
    d := replace(d, '''can_invest'', has_perm(''routes.invest'', r.branch_id),',
      '''can_invest'', has_perm(''routes.invest'', r.branch_id), ''can_loan'', has_perm(''loans.create'', r.branch_id), ''can_interest'', has_perm(''loans.interest'', r.branch_id), ''can_expenses'', has_perm(''collector.expenses'', r.branch_id), ''can_delete_credits'', coalesce((r.permissions->>''collector.delete_credits'')::boolean, has_perm(''collector.delete_credits'', r.branch_id)), ''can_delete_customers'', coalesce((r.permissions->>''collector.delete_customers'')::boolean, has_perm(''collector.delete_customers'', r.branch_id)), ''policy'', loan_policy(r.org_id), ''max_loan'', coalesce((r.permissions->>''max_loan'')::numeric, 0),');
    assert position('can_loan' in d) > 0, 'sup_route_detail no cambió';
    execute d;
  end if;
end $$;
