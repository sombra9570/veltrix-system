create or replace function public.org_service(p_org uuid, p_key text)
 returns boolean language sql stable security definer set search_path to 'public'
as $$
  select coalesce((o.services->>p_key)::boolean,
                  case when p_key = 'delivery' then exists (select 1 from branches b where b.org_id = o.id and b.delivery_enabled)
                       else p_key in ('qr_menu', 'tickets') end)
    from organizations o where o.id = p_org;
$$;

do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.my_org_services()'::regprocedure);
  n := replace(d, $x$array['tips', 'reservations', 'split', 'qr_menu', 'mods', 'tickets']$x$, $x$array['tips', 'reservations', 'split', 'qr_menu', 'mods', 'tickets', 'delivery']$x$);
  assert n <> d, 'my_org_services';
  execute n;

  d := pg_get_functiondef('public.set_org_service(uuid,text,boolean)'::regprocedure);
  n := replace(d, $x$('tips', 'reservations', 'split', 'qr_menu', 'mods', 'tickets')$x$, $x$('tips', 'reservations', 'split', 'qr_menu', 'mods', 'tickets', 'delivery')$x$);
  assert n <> d, 'set_org_service claves';
  d := n;
  n := replace(d, $x$array['tips', 'reservations', 'split', 'qr_menu', 'mods', 'tickets']$x$, $x$array['tips', 'reservations', 'split', 'qr_menu', 'mods', 'tickets', 'delivery']$x$);
  assert n <> d, 'set_org_service respuesta';
  d := n;
  n := replace(d, $x$  return (select jsonb_object_agg$x$, $x$  if p_key = 'delivery' and not coalesce(p_on, false) then
    update branches set delivery_enabled = false where org_id = p_org and delivery_enabled;
  end if;
  return (select jsonb_object_agg$x$);
  assert n <> d, 'set_org_service delivery';
  execute n;

  d := pg_get_functiondef('public.perm_default(text,text)'::regprocedure);
  n := replace(d, $x$when p_key = 'ai.use' then p_role in ('supervisor', 'manager')$x$, $x$when p_key = 'ai.use' then false$x$);
  assert n <> d, 'perm_default ai';
  execute n;

  d := pg_get_functiondef('public.supervisor_branch_default(uuid,text)'::regprocedure);
  n := replace(d, $x$  cats := branch_cats(p_branch);$x$, $x$  if p_key = 'ai.use' then return false; end if;
  cats := branch_cats(p_branch);$x$);
  assert n <> d, 'supervisor ai';
  execute n;
end $mig$;
