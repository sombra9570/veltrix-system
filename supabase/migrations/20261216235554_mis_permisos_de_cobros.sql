-- Lo que la persona puede hacer en cobros: el superadmin todo, el equipo según sus permisos
create or replace function public.billing_my_access()
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select jsonb_build_object('admin', is_platform_admin(), 'view', staff_can('billing_view'), 'pay', staff_can('billing_pay'),
    'proofs', staff_can('billing_proofs'), 'void', staff_can('billing_void'), 'remind', staff_can('billing_remind'),
    'notes', staff_can('billing_notes'));
$function$;
revoke all on function public.billing_my_access() from public, anon;
grant execute on function public.billing_my_access() to authenticated;
