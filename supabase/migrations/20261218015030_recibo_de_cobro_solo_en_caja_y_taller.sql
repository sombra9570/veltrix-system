-- Cobranza en calle no lleva recibo de cobro numerado (C-): el cobrador manda, si quiere, el estado de cuenta del cliente.
-- - Caja y taller siguen numerando sus cobros igual.
-- - Los cobros de calle que ya tenían número lo pierden; las empresas afectadas solo cobran en calle, así que no quedan huecos.

create or replace function public.set_payment_receipt_no()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  -- Solo los cobros de caja y taller llevan número; los de ruta (cobranza en calle) no
  if new.receipt_no is null and new.reverses_payment_id is null
     and new.route_id is null and new.origin_type is distinct from 'field_route' then
    new.receipt_no := next_receipt_no((select company_id from branches where id = new.branch_id), 'payment');
  end if;
  return new;
end $function$;

-- Quitar el número a los cobros de calle ya guardados (el cobro no cambia en nada más)
alter table public.payments disable trigger payments_immutable;
update public.payments set receipt_no = null
 where receipt_no is not null and (route_id is not null or origin_type = 'field_route');
alter table public.payments enable trigger payments_immutable;

-- El contador de cobros de cada empresa queda en su último número de caja o taller
update public.receipt_counters rc
   set last_no = coalesce((select max(p.receipt_no) from public.payments p where p.company_id = rc.company_id), 0)
 where rc.kind = 'payment';
delete from public.receipt_counters where kind = 'payment' and last_no = 0;
