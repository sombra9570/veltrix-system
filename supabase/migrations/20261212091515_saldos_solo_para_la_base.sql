-- customer_open_balance e installment_paid: solo las usan otras funciones de la base (que corren como dueño)
-- y los triggers; la app nunca las llama. Se cierran a los usuarios con sesión para que nadie pueda pedir
-- el saldo de un cliente o de una cuota directo por /rest/v1/rpc.
revoke all on function public.customer_open_balance(uuid) from public, anon, authenticated;
revoke all on function public.installment_paid(uuid) from public, anon, authenticated;
grant execute on function public.customer_open_balance(uuid) to service_role;
grant execute on function public.installment_paid(uuid) to service_role;
