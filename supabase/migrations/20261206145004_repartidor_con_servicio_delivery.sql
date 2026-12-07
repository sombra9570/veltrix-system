create or replace function public.org_delivery_on(p_org uuid)
 returns boolean language sql stable security definer set search_path to 'public'
as $function$
  select coalesce(org_service(p_org, 'delivery'), false)
      or exists (select 1 from companies c where c.org_id = p_org and c.deleted_at is null and 'transport' = any(c.business_categories));
$function$;
