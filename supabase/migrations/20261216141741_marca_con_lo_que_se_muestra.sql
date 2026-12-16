-- La marca de la empresa incluye qué se muestra arriba del panel.
create or replace function public.org_branding(p_org uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when public.is_org_member(p_org) then
    (select jsonb_build_object('name', o.name, 'logo', o.logo_path, 'logo_dark', o.logo_dark_path, 'display', o.brand_display)
       from organizations o where o.id = p_org) end;
$function$;

revoke all on function public.org_branding(uuid) from public, anon;
grant execute on function public.org_branding(uuid) to authenticated;
