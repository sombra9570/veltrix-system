-- Venta y cobro en una sola operación: cuando quien vende cobra en su propia caja, la venta y su cobro
-- se guardan juntos o no se guarda nada. Reintentar con los mismos identificadores nunca duplica.
-- Sin datos de cobro (p_pay_method nulo) funciona como siempre: la venta queda por cobrar.
drop function if exists public.create_sale_idem(uuid, jsonb, text, numeric, uuid, timestamptz, text, uuid);

create or replace function public.create_sale_idem(p_branch uuid, p_items jsonb, p_notes text, p_discount numeric, p_uuid uuid,
  p_at timestamptz default null, p_type text default null, p_table uuid default null,
  p_pay_method payment_method default null, p_shift uuid default null, p_pay_uuid uuid default null)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v_order uuid; v_org uuid; ex offline_sales%rowtype; v_at timestamptz; v_customer uuid; v_balance numeric;
begin
  if p_uuid is null then raise exception 'Identificador de venta faltante'; end if;
  if p_pay_method is not null and p_pay_uuid is null then raise exception 'Identificador de cobro faltante'; end if;
  perform pg_advisory_xact_lock(hashtextextended(p_uuid::text, 0));
  v_at := case when p_at is null then null else greatest(least(p_at, now()), now() - interval '30 days') end;
  select * into ex from offline_sales where uuid = p_uuid;
  if found then
    if ex.vendor_id <> auth.uid() then raise exception 'Sin permiso'; end if;
    v_order := ex.order_id;
  else
    v_order := create_sale(p_branch, p_items, p_notes, coalesce(p_discount, 0), v_at);
    if p_type = 'takeaway' then
      update orders set order_type = 'takeaway' where id = v_order and order_type = 'counter';
    elsif p_table is not null then
      if not exists (select 1 from dining_tables where id = p_table and branch_id = p_branch and is_active) then raise exception 'Mesa inexistente'; end if;
      update orders set service_table_id = p_table where id = v_order;
    end if;
    select org_id into v_org from orders where id = v_order;
    insert into offline_sales (uuid, org_id, order_id, vendor_id, client_at)
    values (p_uuid, v_org, v_order, auth.uid(), v_at);
  end if;

  -- Cobro en la misma operación: el saldo exacto de esta venta, en la caja de quien vende
  if p_pay_method is not null and not exists (select 1 from payments where offline_uuid = p_pay_uuid) then
    select o.customer_id, coalesce(sum(i.amount - installment_paid(i.id)), 0) into v_customer, v_balance
      from orders o left join installments i on i.order_id = o.id
     where o.id = v_order group by o.customer_id;
    if v_balance > 0 then
      perform register_payment(v_customer, 'pos_counter', p_pay_method, v_balance, p_shift, null, null, p_pay_uuid,
                               coalesce(v_at, now()), v_order);
    end if;
  end if;
  return v_order;
end $function$;

revoke all on function public.create_sale_idem(uuid, jsonb, text, numeric, uuid, timestamptz, text, uuid, payment_method, uuid, uuid) from public, anon;
grant execute on function public.create_sale_idem(uuid, jsonb, text, numeric, uuid, timestamptz, text, uuid, payment_method, uuid, uuid) to authenticated, service_role;
