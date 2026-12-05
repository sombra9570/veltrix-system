-- Logo y nombre de la empresa: además del dueño, el gerente de la empresa (permiso org.branding, encendido por defecto;
-- el dueño lo puede apagar en Permisos → Gerente). Vale para todos los rubros y planes.
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.perm_catalog()'::regprocedure);
  n := replace(d, $x$'tables.fire', 'tables.customer']$x$, $x$'tables.fire', 'tables.customer', 'org.branding']$x$);
  assert n <> d, 'catálogo'; execute n;

  d := pg_get_functiondef('public.role_offered_keys_base(text)'::regprocedure);
  n := replace(d, $x$'perms.manage','routes.assign','reports.supervisors','loans.set_cap','collectors.lock']$x$, $x$'perms.manage','routes.assign','reports.supervisors','loans.set_cap','collectors.lock','org.branding']$x$);
  assert n <> d, 'ofrecidos gerente'; execute n;
end $mig$;

create or replace function public.can_brand(p_org uuid)
 returns boolean language sql stable security definer set search_path to 'public'
as $$
  select is_org_owner(p_org) or exists (
    select 1 from memberships m join organizations o on o.id = m.org_id
     where m.org_id = p_org and m.user_id = auth.uid() and m.role = 'manager' and m.is_active and m.deleted_at is null
       and coalesce((m.permissions->>'org.branding')::boolean, (o.role_permissions->'manager'->>'org.branding')::boolean, true));
$$;

create or replace function public.my_can_brand()
 returns boolean language sql stable security definer set search_path to 'public'
as $$ select coalesce(can_brand((select org_id from profiles where id = auth.uid())), false); $$;

do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.set_org_branding'::regproc);
  n := replace(d, $x$if not public.is_org_owner(p_org) then raise exception 'forbidden'; end if;$x$, $x$if not public.can_brand(p_org) then raise exception 'forbidden'; end if;$x$);
  assert n <> d, 'branding'; execute n;

  d := pg_get_functiondef('public.can_write_org_logo(text)'::regprocedure);
  n := replace(d, $x$public.is_org_owner(split_part(p_name, '/', 1)::uuid)$x$, $x$public.can_brand(split_part(p_name, '/', 1)::uuid)$x$);
  assert n <> d, 'storage'; execute n;
end $mig$;

revoke all on function public.can_brand(uuid) from public, anon;
grant execute on function public.can_brand(uuid) to authenticated;
revoke all on function public.my_can_brand() from public, anon;
grant execute on function public.my_can_brand() to authenticated;
