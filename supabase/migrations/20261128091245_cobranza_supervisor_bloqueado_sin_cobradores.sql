-- Cobranza: si una sucursal se queda sin cobradores (empresa "solo yo"), sus supervisores sobrantes quedan bloqueados (inactivos, sin borrar nada)
create or replace function public.street_reconcile_supervisors(p_org uuid) returns void
language plpgsql security definer set search_path = public as $$
declare b record; per int; allowed int; extra int;
begin
  if not street_org(p_org) then return; end if;
  select collectors_per_supervisor into per from street_plan where id;
  for b in select id from branches where org_id = p_org and deleted_at is null loop
    allowed := ceil(street_workers_in_branch(p_org, b.id)::numeric / per)::int;
    select greatest(count(*) - allowed, 0) into extra from memberships
     where org_id = p_org and branch_id = b.id and role = 'supervisor' and is_active and deleted_at is null;
    if extra > 0 then
      update memberships set is_active = false
       where id in (select id from memberships where org_id = p_org and branch_id = b.id and role = 'supervisor' and is_active and deleted_at is null
                     order by created_at desc limit extra);
    end if;
  end loop;
end $$;

create or replace function public.trg_street_reconcile() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if old.role = 'collector' and (tg_op = 'DELETE' or new.role <> 'collector' or not new.is_active or new.deleted_at is not null) then
    perform street_reconcile_supervisors(old.org_id);
  end if;
  return coalesce(new, old);
end $$;

drop trigger if exists street_reconcile on public.memberships;
create trigger street_reconcile after update or delete on public.memberships
  for each row execute function public.trg_street_reconcile();

revoke all on function public.street_reconcile_supervisors(uuid) from public, anon, authenticated;
