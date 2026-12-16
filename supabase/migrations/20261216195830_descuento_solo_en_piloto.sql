-- El descuento del piloto vale solo mientras la cuenta es piloto y dentro de sus fechas.
create or replace function public.org_discount_factor(p_org uuid)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  -- Descuento del piloto (mientras dure) y por invitar, como factor sobre el precio de lista
  select case when o.is_pilot and o.founder_until is not null and current_date < o.founder_until
              then (100 - o.founder_discount_pct) / 100.0 else 1 end
         * (100 - o.referral_credit_pct) / 100.0
    from organizations o where o.id = p_org;
$function$;

revoke all on function public.org_discount_factor(uuid) from public, anon;
grant execute on function public.org_discount_factor(uuid) to authenticated;
