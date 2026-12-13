-- Cobranza en calle: la tarjeta muestra el capital del crédito (sin interés) además del total con interés.
-- Igual que antes: un crédito pagado sigue en Cuentas hasta la liquidación.

create or replace function public.customer_credit_cards(p_customer uuid)
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(jsonb_agg(x order by x->>'created'), '[]'::jsonb) from (
    select jsonb_build_object(
      'id', o.id, 'created', o.created_at, 'total', o.total_amount,
      -- Capital: lo prestado sin interés (en ventas a crédito, el precio)
      'principal', coalesce((select l.principal from loans l where l.order_id = o.id), o.subtotal),
      'every_days', (select i2.due_date - i1.due_date from installments i1 join installments i2
                       on i2.order_id = i1.order_id and i2.number = i1.number + 1
                      where i1.order_id = o.id order by i1.number limit 1),
      'i', (select jsonb_agg(jsonb_build_array(i.number, i.due_date, i.amount, coalesce(t.paid, 0), t.last_at) order by i.number)
              from installments i left join installment_totals t on t.installment_id = i.id where i.order_id = o.id)
    ) as x
      from orders o
     where o.customer_id = p_customer and o.status = 'confirmed' and o.deleted_at is null
       and o.approval_status in ('auto_approved', 'approved')
       and (exists (select 1 from installments i left join installment_totals t on t.installment_id = i.id
                     where i.order_id = o.id and i.amount - coalesce(t.paid, 0) > 0)
            or exists (select 1 from installments i join payment_allocations a on a.installment_id = i.id
                         join payments p on p.id = a.payment_id
                        where i.order_id = o.id and p.settlement_id is null))
  ) t;
$function$;

revoke all on function public.customer_credit_cards(uuid) from public, anon, authenticated;
