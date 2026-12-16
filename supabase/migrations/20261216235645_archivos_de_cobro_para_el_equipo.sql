-- Comprobantes de pago: el equipo con permiso de cobros también puede verlos (solo leer)
create or replace function public.can_access_billing_file(p_name text, p_write boolean)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select case
    when split_part(p_name, '/', 1) = 'platform' then (not p_write and auth.uid() is not null) or is_platform_admin()
    when split_part(p_name, '/', 1) ~ '^[0-9a-f-]{36}$' then is_org_owner(split_part(p_name, '/', 1)::uuid) or (not p_write and staff_can('billing_view'))
    else false end;
$function$;
