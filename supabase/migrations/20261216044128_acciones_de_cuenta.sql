-- Acciones de un botón en la ficha de la cuenta. Cada una queda en el historial (audit_log).

-- Anular un pago mal registrado: solo el último válido. La cuenta vuelve a como estaba antes de ese pago.
create or replace function public.admin_void_payment(p_event uuid, p_reason text) returns jsonb
    language plpgsql security definer
    set search_path to 'public'
    as $$
declare e subscription_events%rowtype; o organizations%rowtype; v_new date; v_other boolean; v_grace timestamptz; v_prev text;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  if length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'VOID_REASON_REQUIRED'; end if;
  select * into e from subscription_events where id = p_event;
  if not found or e.status <> 'paid' or exists (select 1 from subscription_voids v where v.event_id = e.id) then
    raise exception 'VOID_NOT_ALLOWED';
  end if;
  if e.gateway not in ('manual', 'qr') then raise exception 'VOID_GATEWAY'; end if;
  select * into o from organizations where id = e.org_id and deleted_at is null for update;
  if not found then raise exception 'Organización inexistente'; end if;
  if e.period_end is distinct from o.next_billing_date
     or exists (select 1 from subscription_events x where x.org_id = e.org_id and x.status = 'paid' and x.created_at > e.created_at
                  and not exists (select 1 from subscription_voids v where v.event_id = x.id)) then
    raise exception 'VOID_ONLY_LAST';
  end if;
  insert into subscription_voids (event_id, org_id, reason) values (e.id, e.org_id, trim(p_reason));
  -- Vuelve a como estaba antes del pago (prev_state); los pagos viejos sin ese dato vuelven al inicio de su periodo
  v_new := coalesce((e.prev_state->>'next_billing_date')::date, e.period_start, current_date);
  v_grace := (e.prev_state->>'grace_ends_at')::timestamptz;
  v_prev := e.prev_state->>'status';
  v_other := exists (select 1 from subscription_events x where x.org_id = e.org_id and x.status = 'paid' and x.id <> e.id
                       and not exists (select 1 from subscription_voids v where v.event_id = x.id));
  update organizations
     set next_billing_date = v_new,
         is_pilot = case when coalesce((e.prev_state->>'is_pilot')::boolean, false) and not v_other then true else is_pilot end,
         subscription_status = case when v_new >= current_date then 'active'
                                    when v_prev = 'past_due_grace' and v_grace > now() then 'past_due_grace'
                                    else 'suspended' end::subscription_status,
         grace_ends_at = case when v_new >= current_date then null
                              when v_prev in ('suspended', 'past_due_grace') and v_grace is not null then v_grace
                              else now() end
   where id = e.org_id;
  return jsonb_build_object('next_billing_date', v_new, 'read_only', v_new < current_date and v_prev is distinct from 'past_due_grace');
end $$;

-- Extender la prueba de una cuenta que nunca pagó. Si estaba en solo lectura, vuelve a estar activa.
create or replace function public.admin_extend_trial(p_org uuid, p_days integer) returns date
    language plpgsql security definer
    set search_path to 'public'
    as $$
declare o organizations%rowtype; v_end date;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  if p_days is null or p_days not between 1 and 60 then raise exception 'TRIAL_DAYS_INVALID'; end if;
  select * into o from organizations where id = p_org and deleted_at is null for update;
  if not found then raise exception 'Organización inexistente'; end if;
  if o.is_demo then raise exception 'TRIAL_DEMO'; end if;
  if exists (select 1 from subscription_events e where e.org_id = p_org and e.status = 'paid'
              and not exists (select 1 from subscription_voids v where v.event_id = e.id)) then
    raise exception 'TRIAL_ALREADY_PAID';
  end if;
  v_end := greatest(coalesce(o.next_billing_date, o.trial_ends_at::date, current_date), current_date) + p_days;
  update organizations
     set trial_ends_at = v_end::timestamp at time zone 'UTC', next_billing_date = v_end,
         subscription_status = 'active', grace_ends_at = null
   where id = p_org;
  return v_end;
end $$;

-- Cambiar el plan de una cuenta. No deja bajar a un plan donde no entran sus usuarios, sucursales o empresas.
create or replace function public.admin_change_plan(p_org uuid, p_plan text) returns numeric
    language plpgsql security definer
    set search_path to 'public'
    as $$
declare p plans%rowtype; l record;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  select * into p from plans where code = p_plan and is_active;
  if not found then raise exception 'Plan inexistente'; end if;
  update organizations set plan_id = p.id, updated_at = now() where id = p_org and deleted_at is null;
  if not found then raise exception 'Organización inexistente'; end if;
  select * into l from org_limits(p_org);
  if l.max_users is not null and l.used_users > l.max_users then raise exception 'PLAN_TOO_SMALL:users:%:%', l.used_users, l.max_users; end if;
  if l.max_branches is not null and l.used_branches > l.max_branches then raise exception 'PLAN_TOO_SMALL:branches:%:%', l.used_branches, l.max_branches; end if;
  if l.max_companies is not null and l.used_companies > l.max_companies then raise exception 'PLAN_TOO_SMALL:companies:%:%', l.used_companies, l.max_companies; end if;
  return org_price_usd(p_org);
end $$;

-- Notas internas y promesas de pago
create or replace function public.admin_account_note_add(p_org uuid, p_body text, p_promise_date date default null, p_promise_amount numeric default null) returns uuid
    language plpgsql security definer
    set search_path to 'public'
    as $$
declare v_id uuid;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  if length(trim(coalesce(p_body, ''))) = 0 then raise exception 'NOTE_EMPTY'; end if;
  if p_promise_amount is not null and p_promise_amount <= 0 then raise exception 'PAYMENT_AMOUNT_INVALID'; end if;
  if not exists (select 1 from organizations where id = p_org and deleted_at is null) then raise exception 'Organización inexistente'; end if;
  insert into platform_account_notes (org_id, body, promise_date, promise_amount)
  values (p_org, trim(p_body), p_promise_date, round(p_promise_amount, 2)) returning id into v_id;
  return v_id;
end $$;

create or replace function public.admin_account_note_done(p_id uuid) returns void
    language plpgsql security definer
    set search_path to 'public'
    as $$
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  update platform_account_notes set done_at = now() where id = p_id and done_at is null;
  if not found then raise exception 'NOTE_NOT_FOUND'; end if;
end $$;

-- Deja constancia de un recordatorio enviado por correo desde la ficha
create or replace function public.admin_log_reminder(p_org uuid, p_subject text) returns void
    language plpgsql security definer
    set search_path to 'public'
    as $$
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  if not exists (select 1 from organizations where id = p_org and deleted_at is null) then raise exception 'Organización inexistente'; end if;
  insert into audit_log (org_id, table_name, row_id, action, actor_id, new_data)
  values (p_org, 'organizations', p_org, 'reminder_sent', auth.uid(), jsonb_build_object('subject', left(coalesce(p_subject, ''), 150)));
end $$;

revoke all on function public.admin_void_payment(uuid, text) from public, anon;
grant execute on function public.admin_void_payment(uuid, text) to authenticated;
revoke all on function public.admin_extend_trial(uuid, integer) from public, anon;
grant execute on function public.admin_extend_trial(uuid, integer) to authenticated;
revoke all on function public.admin_change_plan(uuid, text) from public, anon;
grant execute on function public.admin_change_plan(uuid, text) to authenticated;
revoke all on function public.admin_account_note_add(uuid, text, date, numeric) from public, anon;
grant execute on function public.admin_account_note_add(uuid, text, date, numeric) to authenticated;
revoke all on function public.admin_account_note_done(uuid) from public, anon;
grant execute on function public.admin_account_note_done(uuid) to authenticated;
revoke all on function public.admin_log_reminder(uuid, text) from public, anon;
grant execute on function public.admin_log_reminder(uuid, text) to authenticated;
