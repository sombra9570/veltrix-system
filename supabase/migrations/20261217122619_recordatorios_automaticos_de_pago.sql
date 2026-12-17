-- Recordatorios automáticos de pago al dueño de la cuenta, en su campana y con aviso push:
-- hasta 3 días antes del vencimiento, el día del vencimiento y hasta 3 días después (cuenta atrasada).
-- Un solo aviso por etapa y por fecha de cobro. No van a cuentas demo ni a un piloto al 100 % que sigue sin cobro en esa fecha.
-- Cada envío queda en el historial de la cuenta como recordatorio (automático) y en Cobros como último recordatorio.
create table public.payment_reminder_runs (
  org_id uuid not null references public.organizations(id) on delete cascade,
  due_date date not null,
  stage text not null check (stage in ('before', 'due', 'late')),
  sent_at timestamptz not null default now(),
  notice_ids uuid[] not null default '{}',
  pushed int,
  primary key (org_id, due_date, stage)
);
alter table public.payment_reminder_runs enable row level security;

-- Monto de la mensualidad en la fecha de cobro, en la moneda de la cuenta:
-- el descuento del piloto solo cuenta si el piloto sigue vigente ese día.
create or replace function public.org_price_local_on(p_org uuid, p_day date) returns numeric
  language sql stable security definer set search_path to 'public' as $$
  select round(org_base_price(o.id)
               * case when o.is_pilot and o.founder_until is not null and p_day < o.founder_until
                      then (100 - o.founder_discount_pct) / 100.0 else 1 end
               * (100 - o.referral_credit_pct) / 100.0
               + org_addons_usd(o.id) * usd_rate(org_billing_currency(o.id)), 2)
    from organizations o where o.id = p_org;
$$;

-- Crea los avisos del día. La corre solo el cron veltrix-payment-reminders.
create or replace function public.billing_reminders_run() returns jsonb
  language plpgsql security definer set search_path to 'public' as $$
declare
  o record; v_days int; v_stage text; v_paid boolean; v_cur text; v_amt text; v_date text;
  v_title text; v_body text; v_ids uuid[]; v_all uuid[] := '{}'; v_orgs int := 0;
begin
  for o in select g.* from organizations g
            where g.deleted_at is null and not g.is_demo and g.next_billing_date is not null
              and g.next_billing_date between current_date - 3 and current_date + 3
  loop
    -- Piloto al 100 % que sigue sin cobro en la fecha de cobro
    if o.is_pilot and o.founder_discount_pct = 100 and o.founder_until > o.next_billing_date then continue; end if;
    v_days := o.next_billing_date - current_date;
    v_stage := case when v_days > 0 then 'before' when v_days = 0 then 'due' else 'late' end;
    if not exists (select 1 from memberships m join profiles pr on pr.id = m.user_id
                    where m.org_id = o.id and m.role = 'owner' and m.is_active and m.deleted_at is null and pr.is_active) then
      continue;
    end if;
    insert into payment_reminder_runs (org_id, due_date, stage) values (o.id, o.next_billing_date, v_stage)
      on conflict do nothing;
    if not found then continue; end if;

    v_paid := exists (select 1 from subscription_events e where e.org_id = o.id and e.status = 'paid'
                       and not exists (select 1 from subscription_voids v where v.event_id = e.id));
    v_cur := org_billing_currency(o.id);
    v_amt := case when v_cur = 'BOB' then 'Bs ' else 'USD ' end
             || to_char(org_price_local_on(o.id, o.next_billing_date), 'FM999999990.00');
    v_date := to_char(o.next_billing_date, 'DD/MM/YYYY');

    if v_paid then
      v_title := case v_stage when 'before' then format('Tu mensualidad de Veltrix vence en %s día(s)', v_days)
                              when 'due' then 'Tu mensualidad de Veltrix vence hoy'
                              else format('Tu mensualidad de Veltrix está atrasada %s día(s)', -v_days) end;
      v_body := case v_stage when 'late'
                  then format('Tu mensualidad de %s venció el %s y la cuenta quedó en solo lectura. Paga desde Mi plan para volver a trabajar.', v_amt, v_date)
                  else format('Tu mensualidad de %s vence el %s. Paga desde Mi plan para seguir trabajando sin cortes.', v_amt, v_date) end;
    else
      v_title := case v_stage when 'before' then format('Tu prueba de Veltrix termina en %s día(s)', v_days)
                              when 'due' then 'Tu prueba de Veltrix termina hoy'
                              else 'Tu prueba de Veltrix terminó' end;
      v_body := case v_stage when 'late'
                  then format('Tu prueba terminó el %s y la cuenta quedó en solo lectura. Elige tu plan y paga %s desde Mi plan para volver a trabajar.', v_date, v_amt)
                  else format('Tu prueba termina el %s. Elige tu plan y paga %s desde Mi plan para seguir trabajando sin cortes.', v_date, v_amt) end;
    end if;

    with ins as (
      insert into platform_notices (org_id, user_id, kind, title, body, created_by)
      select distinct on (m.user_id) o.id, m.user_id, 'payment_reminder', v_title, v_body, null
        from memberships m join profiles pr on pr.id = m.user_id
       where m.org_id = o.id and m.role = 'owner' and m.is_active and m.deleted_at is null and pr.is_active
      returning id)
    select array_agg(id) into v_ids from ins;
    update payment_reminder_runs set notice_ids = v_ids
     where org_id = o.id and due_date = o.next_billing_date and stage = v_stage;

    insert into audit_log (org_id, table_name, row_id, action, actor_id, new_data)
    values (o.id, 'organizations', o.id, 'reminder_sent', null,
            jsonb_build_object('subject', v_title, 'channel', 'app', 'owners', cardinality(v_ids), 'auto', true));
    v_all := v_all || v_ids;
    v_orgs := v_orgs + 1;
  end loop;
  return jsonb_build_object('orgs', v_orgs, 'ids', to_jsonb(v_all));
end $$;

-- Aviso push de cada recordatorio por la misma ruta de avisos de la app (la base valida cada aviso y no deja repetirlo).
-- Corre en su propio cron, después de que los avisos ya quedaron guardados (la app solo ve avisos guardados,
-- y solo de los últimos 10 minutos). Si el push falla, el recordatorio igual queda en la campana del dueño.
create or replace function public.billing_reminders_push() returns int
  language plpgsql security definer set search_path to 'public', 'extensions' as $$
declare r record; v_id uuid; v_sent int; v_total int := 0; v_res record;
begin
  perform extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS', '10000');
  for r in select * from payment_reminder_runs where pushed is null and sent_at > now() - interval '9 minutes' loop
    v_sent := 0;
    foreach v_id in array r.notice_ids loop
      begin
        select status, content into v_res from extensions.http(('POST', 'https://veltrixsystem.app/api/push',
          array[extensions.http_header('Accept', 'application/json')], 'application/json',
          jsonb_build_object('request', v_id, 'event', 'notice')::text)::extensions.http_request);
        if v_res.status = 200 then v_sent := v_sent + coalesce((v_res.content::jsonb->>'sent')::int, 0); end if;
      exception when others then null;
      end;
    end loop;
    update payment_reminder_runs set pushed = v_sent
     where org_id = r.org_id and due_date = r.due_date and stage = r.stage;
    v_total := v_total + v_sent;
  end loop;
  return v_total;
end $$;

-- Todos los días a las 9:00 de Bolivia (13:00 UTC); el push dos minutos después
select cron.schedule('veltrix-payment-reminders', '0 13 * * *', 'select public.billing_reminders_run()');
select cron.schedule('veltrix-payment-reminders-push', '2 13 * * *', 'select public.billing_reminders_push()');

revoke all on function public.org_price_local_on(uuid, date) from public, anon, authenticated;
revoke all on function public.billing_reminders_run() from public, anon, authenticated;
revoke all on function public.billing_reminders_push() from public, anon, authenticated;
