-- Días que una cuenta vencida queda en solo lectura antes del borrado definitivo, según su plan.
-- Se guarda donde ya viven las reglas de cada plan (plans) y la de cobranza en calle (street_plan). Sin pantallas nuevas.
-- El borrado automático sigue apagado (purge_auto_settings.enabled): esto solo fija los plazos. Permisos sin cambios.

alter table public.plans add column purge_after_days integer not null default 30
  constraint plans_purge_after_days_check check (purge_after_days >= 30);
update public.plans set purge_after_days = 30 where code in ('basic', 'starter');
update public.plans set purge_after_days = 60 where code = 'pro';
update public.plans set purge_after_days = 90 where code in ('enterprise', 'enterprise_plus');

alter table public.street_plan add column purge_after_days integer not null default 30
  constraint street_plan_purge_after_days_check check (purge_after_days >= 30);

create or replace function public.auto_purge_candidates(p_all boolean DEFAULT false) RETURNS TABLE(org_id uuid, name text, suspended_since timestamp with time zone, delete_on timestamp with time zone)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare d int;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Solo el servidor'; end if;
  select days into d from purge_auto_settings;
  return query
    select x.id, x.name, x.s, x.s + make_interval(days => x.dias)
      from (
        select o.id, o.name, coalesce(o.grace_ends_at, o.updated_at) as s,
               -- Días en solo lectura antes del borrado: los de cobranza en calle o los del plan; sin plan, el general
               coalesce(case when module_enabled(o.id, 'field_collection') then (select sp.purge_after_days from street_plan sp where sp.id) end,
                        pl.purge_after_days, d) as dias
          from organizations o left join plans pl on pl.id = o.plan_id
         where o.subscription_status = 'suspended' and o.deleted_at is null and not o.is_pilot
           and not exists (select 1 from profiles p join platform_admins a on a.user_id = p.id where p.org_id = o.id)
      ) x
     where p_all or x.s + make_interval(days => x.dias) <= now()
     order by 3;
end $$;
