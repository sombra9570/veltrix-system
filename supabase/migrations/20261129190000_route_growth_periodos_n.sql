-- Periodos de liquidación a liquidación con cantidad configurable y gastos del periodo
drop function if exists public.route_growth_periods(uuid);
create or replace function public.route_growth_periods(p_org uuid, p_n integer default 3)
returns jsonb language sql stable security definer set search_path = public as $$
  select case when is_org_owner(p_org) then coalesce((
    select jsonb_agg(jsonb_build_object('id', r.id, 'currency', (select base_currency from companies where id = r.company_id),
      'periods', (
        select coalesce(jsonb_agg(x order by x->>'at' nulls last), '[]'::jsonb) from (
          select jsonb_build_object('at', l.created_at, 'collected', l.collected_cash + l.collected_digital, 'lent', l.lent,
                                    'expenses', coalesce(l.collector_expenses, 0) + coalesce(l.op_expenses, 0)) x
            from (select * from route_liquidations where route_id = r.id order by created_at desc limit greatest(least(p_n, 24) - 1, 1)) l
          union all
          select jsonb_build_object('at', null, 'collected', (route_period(r.id)->>'collected_cash')::numeric + (route_period(r.id)->>'collected_digital')::numeric,
                                    'lent', (route_period(r.id)->>'lent')::numeric,
                                    'expenses', (route_period(r.id)->>'collector_expenses')::numeric)
        ) t)) order by r.name)
      from collection_routes r where r.org_id = p_org and r.is_active and r.deleted_at is null), '[]'::jsonb) else '[]'::jsonb end;
$$;
revoke execute on function public.route_growth_periods(uuid, integer) from public, anon;
grant execute on function public.route_growth_periods(uuid, integer) to authenticated;
