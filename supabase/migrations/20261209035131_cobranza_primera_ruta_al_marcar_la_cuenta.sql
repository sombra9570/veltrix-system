-- Al marcar una cuenta nueva como cobranza en calle también se intenta crear su primera ruta.
create or replace function public.mark_street_org()
returns trigger language plpgsql security definer set search_path = public as $function$
begin
  if new.business_categories is not null and cardinality(new.business_categories) > 0
     and not exists (select 1 from unnest(new.business_categories) c where c not in ('collections','microfinance')) then
    -- solo cuentas recién creadas: las existentes no se modifican
    update organizations set street_collectors = 1
     where id = new.org_id and street_collectors is null and created_at > now() - interval '1 day';
    -- la cuenta nueva nace con su primera ruta
    perform street_first_route(new.org_id);
  end if;
  return new;
end $function$;
