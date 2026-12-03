-- Cobranza en calle:
-- 1) Lo que el ADMINISTRADOR o el GERENTE apunta o borra en una ruta le llega al cobrador como aviso (Ajustes → Avisos).
-- 2) El administrador y el gerente no abren una "supervisión" al actuar (eso es solo del supervisor de la ruta).
-- 3) Borrar un crédito borra sus cuotas cobradas sin pedir además el permiso de borrar cuotas.

-- Aviso al cobrador de la ruta (solo si quien actúa es el administrador o el gerente, y no es el propio cobrador)
create or replace function public.route_activity_notice(p_route uuid, p_text text)
returns void language plpgsql security definer set search_path = public as $$
declare r collection_routes; who text;
begin
  if p_route is null or auth.uid() is null then return; end if;
  select * into r from collection_routes where id = p_route;
  if not found or not street_org(r.org_id) or r.collector_id is null or r.collector_id = auth.uid() then return; end if;
  if is_org_owner(r.org_id) then who := 'El administrador';
  elsif is_org_manager(r.org_id) then who := 'El gerente';
  else return; end if;
  insert into route_notices (org_id, route_id, kind, body, created_by)
  values (r.org_id, r.id, 'activity', who || ' ' || p_text, auth.uid());
end $$;
revoke execute on function public.route_activity_notice(uuid, text) from public, anon, authenticated;

create or replace function public.money_txt(p numeric)
returns text language sql immutable as $$ select trim(trailing '.' from trim(trailing '0' from round(p, 2)::text)) $$;

create or replace function public.cust_name(p uuid)
returns text language sql stable security definer set search_path = public as $$ select coalesce((select name from customers where id = p), 'un cliente') $$;

-- Cobros y cuotas borradas
create or replace function public.trg_notice_payment()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.route_id is null or coalesce(current_setting('veltrix.cascade_delete', true), '') = '1' then return new; end if;
  if new.reverses_payment_id is null then
    perform route_activity_notice(new.route_id, 'registró un cobro de ' || money_txt(new.amount) || ' a ' || cust_name(new.customer_id) || '.');
  else
    perform route_activity_notice(new.route_id, 'borró un cobro de ' || money_txt(abs(new.amount)) || ' de ' || cust_name(new.customer_id) || '.');
  end if;
  return new;
end $$;
drop trigger if exists notice_payment on public.payments;
create trigger notice_payment after insert on public.payments for each row execute function public.trg_notice_payment();

-- Créditos nuevos y créditos borrados
create or replace function public.trg_notice_loan()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    perform route_activity_notice(new.route_id, 'prestó ' || money_txt(new.principal) || ' a ' || cust_name(new.customer_id) || '.');
  elsif old.cancelled_at is null and new.cancelled_at is not null and coalesce(current_setting('veltrix.cascade_delete', true), '') <> '1' then
    perform route_activity_notice(new.route_id, 'borró el crédito de ' || money_txt(new.principal) || ' de ' || cust_name(new.customer_id) || '.');
  end if;
  return new;
end $$;
drop trigger if exists notice_loan on public.loans;
create trigger notice_loan after insert or update of cancelled_at on public.loans for each row execute function public.trg_notice_loan();

-- Gastos anotados y borrados
create or replace function public.trg_notice_expense()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' and new.type = 'expense' then
    perform route_activity_notice(new.route_id, 'anotó un gasto de ' || money_txt(new.amount) || coalesce(': ' || nullif(new.description, ''), '') || '.');
  elsif tg_op = 'DELETE' and old.type = 'expense' then
    perform route_activity_notice(old.route_id, 'borró el gasto de ' || money_txt(old.amount) || coalesce(': ' || nullif(old.description, ''), '') || '.');
  end if;
  return coalesce(new, old);
end $$;
drop trigger if exists notice_expense on public.cash_movements;
create trigger notice_expense after insert or delete on public.cash_movements for each row execute function public.trg_notice_expense();

-- Clientes: borrado, datos corregidos, tope de crédito
create or replace function public.trg_notice_customer()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.route_id is null then return new; end if;
  if old.deleted_at is null and new.deleted_at is not null then
    perform route_activity_notice(new.route_id, 'borró al cliente ' || new.name || '.');
  else
    if (old.name, old.phone, old.address, old.tax_id) is distinct from (new.name, new.phone, new.address, new.tax_id) then
      perform route_activity_notice(new.route_id, 'corrigió los datos de ' || new.name || '.');
    end if;
    if old.credit_cap is distinct from new.credit_cap then
      perform route_activity_notice(new.route_id, 'cambió el tope de crédito de ' || new.name || ' a ' || coalesce(money_txt(new.credit_cap), 'sin tope') || '.');
    end if;
  end if;
  return new;
end $$;
drop trigger if exists notice_customer on public.customers;
create trigger notice_customer after update of deleted_at, name, phone, address, tax_id, credit_cap on public.customers for each row execute function public.trg_notice_customer();

-- Liquidación e inversión
create or replace function public.trg_notice_liquidation()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform route_activity_notice(new.route_id, 'liquidó la ruta. Caja actual: ' || money_txt(new.closing) || '.');
  return new;
end $$;
drop trigger if exists notice_liquidation on public.route_liquidations;
create trigger notice_liquidation after insert on public.route_liquidations for each row execute function public.trg_notice_liquidation();

create or replace function public.trg_notice_fund_move()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.type = 'investment' then
    perform route_activity_notice(new.route_id, 'invirtió ' || money_txt(new.amount) || ' en la ruta.');
  end if;
  return new;
end $$;
drop trigger if exists notice_fund_move on public.route_fund_moves;
create trigger notice_fund_move after insert on public.route_fund_moves for each row execute function public.trg_notice_fund_move();

do $$ declare d text; begin
  -- Administrador y gerente no abren supervisión: solo el supervisor de la ruta
  d := pg_get_functiondef('public._sup_active'::regproc);
  d := replace(d, '  v := _sup_open(p_route);', '  if r.supervisor_id = auth.uid() then v := _sup_open(p_route); end if;');
  assert position('if r.supervisor_id = auth.uid() then v := _sup_open' in d) > 0, '_sup_active'; execute d;

  d := pg_get_functiondef('public.sup_register_payment'::regproc);
  d := replace(d, '  v_sup := _sup_open(p_route);', '  if r.supervisor_id = auth.uid() then v_sup := _sup_open(p_route); end if;');
  d := replace(d, E'  insert into route_supervision_log (supervision_id, org_id, route_id, supervisor_id, action, detail)\n  values (v_sup, r.org_id, r.id, auth.uid(), ''other'',\n          jsonb_build_object(''text'', case p_kind when ''partial'' then ''Registró un abono de '' else ''Registró un cobro de '' end || p_amount || '' a '' || c.name));',
                  E'  if v_sup is not null then\n  insert into route_supervision_log (supervision_id, org_id, route_id, supervisor_id, action, detail)\n  values (v_sup, r.org_id, r.id, auth.uid(), ''other'',\n          jsonb_build_object(''text'', case p_kind when ''partial'' then ''Registró un abono de '' else ''Registró un cobro de '' end || p_amount || '' a '' || c.name));\n  end if;');
  assert position('if v_sup is not null then' in d) > 0 and position('if r.supervisor_id = auth.uid() then v_sup' in d) > 0, 'sup_register_payment'; execute d;

  -- Borrar crédito: sus cuotas cobradas se borran dentro del mismo borrado (sin pedir el permiso de borrar cuotas ni avisar cuota por cuota)
  d := pg_get_functiondef('public.collector_delete_credit'::regproc);
  d := replace(d, 'declare l loans%rowtype; o orders%rowtype; r collection_routes%rowtype; v_n integer;', 'declare l loans%rowtype; o orders%rowtype; r collection_routes%rowtype; v_n integer; v_prev text;');
  d := replace(d, E'  loop\n    select min(i.number) into v_n from installments i where i.order_id = p_order and installment_paid(i.id) > 0;\n    exit when v_n is null;\n    perform collector_delete_installment(p_order, v_n);\n  end loop;\n',
                  E'  v_prev := coalesce(current_setting(''veltrix.cascade_delete'', true), '''');\n  perform set_config(''veltrix.cascade_delete'', ''1'', true);\n  loop\n    select min(i.number) into v_n from installments i where i.order_id = p_order and installment_paid(i.id) > 0;\n    exit when v_n is null;\n    perform collector_delete_installment(p_order, v_n);\n  end loop;\n  perform set_config(''veltrix.cascade_delete'', v_prev, true);\n');
  assert position('v_prev' in d) > 0, 'collector_delete_credit'; execute d;
end $$;

-- Panel de gestión del gerente: también cobrar, borrar cuotas y borrar créditos (según sus permisos)
do $$ declare d text; begin
  d := pg_get_functiondef('public.manager_access'::regproc);
  d := replace(d, '''routes.invest'', has_perm(''routes.invest'', b));',
    '''routes.invest'', has_perm(''routes.invest'', b),
    ''payments.record_installment'', has_perm(''payments.record_installment'', b),
    ''payments.record_partial'', has_perm(''payments.record_partial'', b),
    ''collector.delete_installments'', has_perm(''collector.delete_installments'', b),
    ''collector.delete_credits'', has_perm(''collector.delete_credits'', b));');
  execute d;
end $$;
