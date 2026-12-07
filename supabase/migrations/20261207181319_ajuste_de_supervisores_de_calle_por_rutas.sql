CREATE OR REPLACE FUNCTION public.street_reconcile_supervisors(p_org uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare extra int;
begin
  if not street_org(p_org) then return; end if;
  select greatest(count(*) - street_supervisors_allowed(p_org), 0) into extra from memberships
   where org_id = p_org and role = 'supervisor' and is_active and deleted_at is null;
  if extra > 0 then
    update memberships set is_active = false
     where id in (select id from memberships where org_id = p_org and role = 'supervisor' and is_active and deleted_at is null
                   order by created_at desc limit extra);
  end if;
end $$;
