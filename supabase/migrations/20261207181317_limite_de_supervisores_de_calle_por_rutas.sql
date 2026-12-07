CREATE OR REPLACE FUNCTION public.enforce_street_limits() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare sc int; used int; mgr int; main_branch uuid; allowed int;
begin
  if new.deleted_at is not null or not new.is_active or new.role not in ('collector','supervisor','manager') then return new; end if;
  if tg_op = 'UPDATE' and old.is_active and old.deleted_at is null and old.role = new.role then return new; end if;
  select street_collectors into sc from organizations where id = new.org_id;
  if sc is null then return new; end if;
  select manager_after_collectors into mgr from street_plan where id;
  if new.role = 'manager' then
    select id into main_branch from branches where org_id = new.org_id and deleted_at is null order by created_at limit 1;
    if new.branch_id is not distinct from main_branch and sc <= mgr then raise exception 'STREET_MANAGER_LOCKED:%', mgr + 1; end if;
    if exists (select 1 from memberships where org_id = new.org_id and role = 'manager' and is_active and deleted_at is null
                  and branch_id is not distinct from new.branch_id and id <> new.id) then raise exception 'STREET_MANAGER_LIMIT'; end if;
    return new;
  end if;
  if new.role = 'collector' then
    used := street_routes_used(new.org_id);
    if not exists (select 1 from collection_routes r where r.org_id = new.org_id and r.collector_id = new.user_id and r.deleted_at is null and r.is_active)
       and used + 1 > sc then raise exception 'STREET_COLLECTORS_LIMIT:%', sc; end if;
    return new;
  end if;
  allowed := street_supervisors_allowed(new.org_id);
  select count(*) into used from memberships where org_id = new.org_id and role = 'supervisor' and is_active and deleted_at is null and id <> new.id;
  if used + 1 > allowed then raise exception 'STREET_SUPERVISORS_LIMIT:%', allowed; end if;
  return new;
end $$;
