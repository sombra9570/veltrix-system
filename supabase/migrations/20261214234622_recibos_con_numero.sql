-- Recibo siempre, con número propio y seguido por empresa, haya o no facturación.
-- Ventas: serie propia (en pantalla V-000001), para toda venta confirmada de cualquier rubro
-- (mostrador, mesa, tienda, delivery, preventa, crédito, taller). Los préstamos no son ventas: no llevan número de venta.
-- Cobros: serie propia (en pantalla C-000001), para todo cobro en caja, en la calle o adelanto de taller.
-- Un reverso no lleva número: el recibo del cobro reversado aparece como anulado.
-- El número se toma al confirmar la venta o al guardar el cobro, con la fila del contador bloqueada:
-- sin huecos ni repetidos aunque cobren dos a la vez (si la operación falla, el número no se gasta).
-- Un cobro hecho sin señal toma su número cuando llega al servidor.
-- Las ventas y cobros que ya existen reciben su número una sola vez, en orden de fecha.

create table public.receipt_counters (
  company_id uuid not null references public.companies (id) on delete cascade,
  kind text not null check (kind in ('sale', 'payment')),
  last_no bigint not null default 0,
  primary key (company_id, kind)
);
comment on table public.receipt_counters is 'Último número de recibo usado por empresa: ventas y cobros llevan series separadas.';
alter table public.receipt_counters enable row level security;
revoke all on table public.receipt_counters from public, anon, authenticated;

alter table public.orders add column receipt_no bigint;
alter table public.payments add column receipt_no bigint;
comment on column public.orders.receipt_no is 'Número del recibo de la venta, seguido por empresa.';
comment on column public.payments.receipt_no is 'Número del recibo del cobro, seguido por empresa. Los reversos no llevan.';
create unique index orders_company_id_receipt_no_key on public.orders (company_id, receipt_no) where receipt_no is not null;
create unique index payments_company_id_receipt_no_key on public.payments (company_id, receipt_no) where receipt_no is not null;

-- Siguiente número de la serie de la empresa
create or replace function public.next_receipt_no(p_company uuid, p_kind text)
returns bigint
language sql
security definer
set search_path to 'public'
as $function$
  insert into receipt_counters as rc (company_id, kind, last_no) values (p_company, p_kind, 1)
  on conflict (company_id, kind) do update set last_no = rc.last_no + 1
  returning last_no;
$function$;

revoke all on function public.next_receipt_no(uuid, text) from public, anon, authenticated;

-- Venta: número al confirmarse
create or replace function public.set_order_receipt_no()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  if new.receipt_no is null and new.status = 'confirmed' and new.order_type <> 'loan'
     and (tg_op = 'INSERT' or old.status is distinct from 'confirmed') then
    new.receipt_no := next_receipt_no((select company_id from branches where id = new.branch_id), 'sale');
  end if;
  return new;
end $function$;

revoke all on function public.set_order_receipt_no() from public, anon, authenticated;

create trigger orders_receipt before insert or update of status on public.orders
  for each row execute function public.set_order_receipt_no();

-- Cobro: número al guardarse (los reversos no llevan)
create or replace function public.set_payment_receipt_no()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  if new.receipt_no is null and new.reverses_payment_id is null then
    new.receipt_no := next_receipt_no((select company_id from branches where id = new.branch_id), 'payment');
  end if;
  return new;
end $function$;

revoke all on function public.set_payment_receipt_no() from public, anon, authenticated;

create trigger payments_receipt before insert on public.payments
  for each row execute function public.set_payment_receipt_no();

-- Un cobro no se modifica; su número de recibo solo se pone una vez, cuando no lo tenía
create or replace function public.guard_payment_update()
returns trigger
language plpgsql
set search_path to 'public'
as $function$
declare v_free text[] := array['settlement_id', 'custody_status', 'needs_review', 'review_note']
                         || case when old.receipt_no is null then array['receipt_no'] else array[]::text[] end;
begin
  if (to_jsonb(new) - v_free) <> (to_jsonb(old) - v_free) then
    raise exception 'Un cobro no se puede modificar: solicite un reverso';
  end if;
  return new;
end $function$;

-- Número para las ventas y cobros que ya existen, en orden de fecha, por empresa
with n as (
  select o.id, row_number() over (partition by o.company_id order by o.confirmed_at, o.created_at, o.id) as rn
    from orders o
   where o.confirmed_at is not null and o.order_type <> 'loan')
update orders o set receipt_no = n.rn from n where n.id = o.id;

with n as (
  select p.id, row_number() over (partition by p.company_id order by p.collected_at, p.created_at, p.id) as rn
    from payments p
   where p.reverses_payment_id is null)
update payments p set receipt_no = n.rn from n where n.id = p.id;

insert into receipt_counters (company_id, kind, last_no)
select company_id, 'sale', max(receipt_no) from orders where receipt_no is not null group by company_id;
insert into receipt_counters (company_id, kind, last_no)
select company_id, 'payment', max(receipt_no) from payments where receipt_no is not null group by company_id;

-- Recibo de venta: suma su número y, si la venta tiene factura, sus datos
create or replace function public.receipt_data(p_order uuid)
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $function$
declare o orders%rowtype;
begin
  select * into o from orders where id = p_order and deleted_at is null;
  if not found or not (o.vendor_id = auth.uid() or branch_reader(o.branch_id) or has_branch_role(o.branch_id, '{cashier,waiter}')) then
    raise exception 'Sin permiso';
  end if;
  return jsonb_build_object(
    'id', o.id, 'receipt_no', o.receipt_no, 'at', coalesce(o.confirmed_at, o.created_at), 'status', o.status, 'condition', o.payment_condition,
    'currency', o.currency, 'total', o.total_amount, 'tip', o.tip_amount, 'notes', o.notes,
    'paid', _order_paid(o.id),
    'invoice', case when o.invoice_no is not null then jsonb_build_object('no', o.invoice_no, 'code', o.invoice_code, 'at', o.invoiced_at) end,
    'company', (select jsonb_build_object('name', c.legal_name, 'tax_id', c.tax_id) from companies c where c.id = o.company_id),
    'branch', (select jsonb_build_object('name', b.name, 'address', b.address, 'timezone', b.timezone) from branches b where b.id = o.branch_id),
    'customer', (select case when c.is_walk_in then null else c.name end from customers c where c.id = o.customer_id),
    'vendor', (select full_name from profiles where id = o.vendor_id),
    'items', (select coalesce(jsonb_agg(jsonb_build_object('description', i.description, 'qty', i.qty, 'price', i.unit_price, 'total', i.line_total) order by i.created_at), '[]'::jsonb) from order_items i where i.order_id = o.id),
    'installments', (select coalesce(jsonb_agg(jsonb_build_object('number', i.number, 'due', i.due_date, 'amount', i.amount) order by i.number), '[]'::jsonb) from installments i where i.order_id = o.id));
end $function$;

-- Recibo de cobro: lo ve quien cobró, el cobrador de la ruta, caja y quien lee la sucursal.
-- Acepta el código del cobro o el que le dio el teléfono sin señal; si todavía no llegó: RECEIPT_PENDING
create or replace function public.payment_receipt_data(p_payment uuid)
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $function$
declare p payments%rowtype; c customers%rowtype;
begin
  select * into p from payments where (id = p_payment or offline_uuid = p_payment) and reverses_payment_id is null limit 1;
  if not found then raise exception 'RECEIPT_PENDING'; end if;
  if not (p.collected_by = auth.uid() or branch_reader(p.branch_id) or has_branch_role(p.branch_id, '{cashier}')
          or exists (select 1 from collection_routes r where r.id = p.route_id and r.collector_id = auth.uid())) then
    raise exception 'Sin permiso';
  end if;
  select * into c from customers where id = p.customer_id;
  return jsonb_build_object(
    'id', p.id, 'receipt_no', p.receipt_no, 'at', p.collected_at, 'currency', p.currency, 'amount', p.amount,
    'method', p.method, 'kind', p.kind, 'origin', p.origin_type,
    'voided', exists (select 1 from payments r where r.reverses_payment_id = p.id),
    'company', (select jsonb_build_object('name', co.legal_name, 'tax_id', co.tax_id) from companies co where co.id = p.company_id),
    'branch', (select jsonb_build_object('name', b.name, 'address', b.address, 'timezone', b.timezone) from branches b where b.id = p.branch_id),
    'customer', case when c.is_walk_in then null else c.name end,
    'collector', (select full_name from profiles where id = p.collected_by),
    'applied', (select coalesce(jsonb_agg(jsonb_build_object('sale', o.receipt_no, 'number', i.number, 'amount', a.amount)
                                          order by i.due_date, o.created_at, i.number), '[]'::jsonb)
                  from payment_allocations a join installments i on i.id = a.installment_id join orders o on o.id = i.order_id
                 where a.payment_id = p.id),
    'balance', case when c.is_walk_in then null else customer_open_balance(c.id) end);
end $function$;

revoke all on function public.payment_receipt_data(uuid) from public, anon;
grant execute on function public.payment_receipt_data(uuid) to authenticated, service_role;
