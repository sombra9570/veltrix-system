-- Cobranza en calle: el QR se cobra a la cuenta del cobrador, así que es dinero de la ruta igual que el efectivo.
-- La caja de la ruta (caja actual) y el cobrado del periodo suman todos los medios de pago.

create or replace function public.route_fund_balance(p_route uuid)
 returns numeric
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select round(
      coalesce((select sum(case when type in ('investment', 'surplus') then amount else -amount end)
                  from route_fund_moves where route_id = p_route), 0)
    + coalesce((select sum(amount) from payments where route_id = p_route), 0)
    - coalesce((select sum(case when type = 'loan_return' then -amount else amount end) from cash_movements where route_id = p_route), 0), 2);
$function$;

create or replace function public.route_period(p_route uuid)
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  with last as (select created_at, closing from route_liquidations where route_id = p_route order by created_at desc limit 1),
  since as (select coalesce((select created_at from last), '-infinity'::timestamptz) as t)
  select jsonb_build_object(
    'since', (select created_at from last),
    'opening', coalesce((select closing from last), 0),
    'investments', coalesce((select sum(amount) from route_fund_moves, since where route_id = p_route and type = 'investment' and created_at > since.t), 0),
    'withdrawals', coalesce((select sum(amount) from route_fund_moves, since where route_id = p_route
                              and type in ('withdrawal', 'delivery') and liquidation_id is null and created_at > since.t), 0),
    'collected', coalesce((select sum(amount) from payments where route_id = p_route and settlement_id is null), 0),
    'collected_cash', coalesce((select sum(amount) from payments where route_id = p_route and method = 'cash' and settlement_id is null), 0),
    'collected_digital', coalesce((select sum(amount) from payments where route_id = p_route and method <> 'cash' and settlement_id is null), 0),
    'lent', coalesce((select sum(case when type = 'loan_return' then -amount else amount end) from cash_movements
                       where route_id = p_route and type in ('loan_disbursement', 'loan_return') and settlement_id is null), 0),
    'collector_expenses', coalesce((select sum(amount) from cash_movements where route_id = p_route and type = 'expense' and settlement_id is null), 0),
    'payments_n', (select count(*) from payments where route_id = p_route and settlement_id is null),
    'expected', route_fund_balance(p_route));
$function$;

-- Solo se usan dentro de otras funciones de la base
revoke all on function public.route_fund_balance(uuid) from public, anon, authenticated;
revoke all on function public.route_period(uuid) from public, anon, authenticated;
