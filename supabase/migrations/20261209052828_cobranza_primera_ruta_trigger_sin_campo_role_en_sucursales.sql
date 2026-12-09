-- Corrige street_first_route_trg: "role" solo existe en memberships; en branches el trigger fallaba
create or replace function public.street_first_route_trg()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  -- Cada tabla tiene su propia condición: "role" solo existe en memberships
  if tg_table_name = 'memberships' then
    if new.role <> 'owner' then return new; end if;
  end if;
  perform street_first_route(new.org_id);
  return new;
end $function$;
