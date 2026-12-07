-- Supervisores permitidos = rutas contratadas ÷ rutas por supervisor (mínimo 1: la cuenta nace con un supervisor).
-- La unidad que se vende es la ruta, trabaje quien la trabaje (el administrador o un cobrador).
CREATE OR REPLACE FUNCTION public.street_supervisors_allowed(p_org uuid) RETURNS integer
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce((select greatest(1, ceil(o.street_collectors::numeric / sp.collectors_per_supervisor))::int
                     from organizations o, street_plan sp
                    where o.id = p_org and sp.id and o.street_collectors is not null), 0);
$$;
