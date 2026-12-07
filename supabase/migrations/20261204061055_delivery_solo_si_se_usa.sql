create or replace function public.org_delivery_on(p_org uuid)
 returns boolean language sql stable security definer set search_path to 'public'
as $$
  select exists (select 1 from branches b where b.org_id = p_org and b.deleted_at is null and b.delivery_enabled)
      or exists (select 1 from companies c where c.org_id = p_org and c.deleted_at is null and 'transport' = any(c.business_categories));
$$;
revoke all on function public.org_delivery_on(uuid) from public, anon;
grant execute on function public.org_delivery_on(uuid) to authenticated;

create or replace function public.guard_delivery_role()
 returns trigger language plpgsql security definer set search_path to 'public'
as $$
begin
  if new.role = 'delivery' and new.deleted_at is null and (tg_op = 'INSERT' or old.role is distinct from 'delivery')
     and not org_delivery_on(new.org_id) then
    raise exception 'DELIVERY_OFF';
  end if;
  return new;
end $$;
drop trigger if exists memberships_delivery_role on memberships;
create trigger memberships_delivery_role before insert or update of role on memberships
  for each row execute function guard_delivery_role();

do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.public_store(text)'::regprocedure);
  n := replace(d, $x$'country', (select country_code from companies where id = s.company_id),$x$,
                  $x$'country', (select country_code from companies where id = s.company_id),
    'delivery', coalesce((select delivery_enabled from branches where id = s.branch_id), false),$x$);
  assert n <> d, 'public_store';
  execute n;

  d := pg_get_functiondef('public.public_store_pickup(text,jsonb,text,text,text,text,text,numeric,numeric,text,text)'::regprocedure);
  n := replace(d, $x$  if not found or not org_writable(s.org_id) then raise exception 'STORE_INVALID'; end if;$x$,
                  $x$  if not found or not org_writable(s.org_id) then raise exception 'STORE_INVALID'; end if;
  if v_kind = 'delivery' and not coalesce((select delivery_enabled from branches where id = s.branch_id), false) then raise exception 'DELIVERY_OFF'; end if;$x$);
  assert n <> d, 'public_store_pickup';
  execute n;
end $mig$;
