-- Historial de abonos: solo pagos que no son cuotas completas (parciales o que completan una cuota con abono previo)
create or replace function public.credit_abonos(p_order uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_org uuid;
begin
  select org_id into v_org from orders where id = p_order;
  if v_org is null or not is_org_member(v_org) then return '[]'::jsonb; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('amount', x.amt, 'at', x.at, 'method', x.method) order by x.at)
    from (
      select p.id, sum(a.amount) amt, p.collected_at at, p.method::text method
        from payment_allocations a
        join installments i on i.id = a.installment_id
        join payments p on p.id = a.payment_id
       where i.order_id = p_order and a.amount > 0 and p.amount > 0
         and not exists (select 1 from payments r where r.reverses_payment_id = p.id)
       group by p.id, p.collected_at, p.method
      having bool_or(a.amount < i.amount - 0.004
                     or (select count(*) from payment_allocations a2
                          join payments p2 on p2.id = a2.payment_id
                         where a2.installment_id = i.id and a2.amount > 0 and p2.amount > 0
                           and not exists (select 1 from payments r2 where r2.reverses_payment_id = p2.id)) > 1)
    ) x
  ), '[]'::jsonb);
end $$;
revoke execute on function public.credit_abonos(uuid) from public, anon;
grant execute on function public.credit_abonos(uuid) to authenticated;
