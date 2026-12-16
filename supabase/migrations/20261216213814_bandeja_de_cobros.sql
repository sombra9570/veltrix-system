-- Cobros del superadmin como bandeja del día: las cuentas que piden una acción hoy, una sola vez cada una,
-- en orden de urgencia: promesa de pago vencida, atrasadas, por vencer (incluye piloto con descuento menor a 100 %),
-- prueba o piloto que termina en 7 días o menos, prueba vencida en los últimos 30 días.
-- Cada fila trae la cuenta (admin_account_row), su grupo y el último recordatorio enviado.
create or replace function public.admin_collections() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v jsonb;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  select coalesce(jsonb_agg(x.j || jsonb_build_object('bucket', x.bucket, 'last_reminder', x.rem)
                            order by x.ord, x.due nulls last, x.j->>'name'), '[]'::jsonb)
    into v
    from (
      select r.j, b.bucket, array_position(array['promise', 'overdue', 'due', 'ending', 'expired'], b.bucket) as ord,
             case when b.bucket = 'promise' then (r.j->'open_promise'->>'date')::date
                  when b.bucket = 'due' and r.j->'status'->>'state' = 'pilot' then (r.j->'status'->>'next_charge')::date
                  else (r.j->'status'->>'until')::date end as due,
             (select max(a.created_at) from audit_log a
               where a.org_id = o.id and a.table_name = 'organizations' and a.action = 'reminder_sent') as rem
        from organizations o
        cross join lateral (select admin_account_row(o.id) as j) r
        cross join lateral (select case
            when (r.j->'open_promise'->>'date')::date <= current_date then 'promise'
            when r.j->'status'->>'state' in ('overdue', 'grace') then 'overdue'
            when r.j->'status'->>'state' = 'due_soon'
              or (r.j->'status'->>'state' = 'pilot' and (r.j->'status'->>'next_charge')::date <= current_date + 7) then 'due'
            when r.j->'status'->>'state' in ('trial', 'pilot') and (r.j->'status'->>'days')::int <= 7 then 'ending'
            when r.j->'status'->>'state' = 'expired_trial' and (r.j->'status'->>'days')::int <= 30 then 'expired'
          end as bucket) b
       where o.deleted_at is null and not o.is_demo and b.bucket is not null
    ) x;
  return v;
end $$;

revoke all on function public.admin_collections() from public, anon;
grant execute on function public.admin_collections() to authenticated;
