-- Anular el cobro proporcional de rutas extra también quita esas rutas de lo contratado,
-- siempre que ya no estén en uso.

create or replace function public.admin_void_payment(p_event uuid, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare e subscription_events%rowtype; o organizations%rowtype; v_new date; v_other boolean; v_grace timestamptz; v_prev text;
        v_routes int;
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
  -- Cobro de rutas extra: las rutas vuelven a las de antes, si la cuenta ya no las usa
  if e.kind = 'extra_routes' then
    v_routes := (e.prev_state->>'street_collectors')::int;
    if v_routes is not null and street_routes_used(e.org_id) > v_routes then raise exception 'VOID_ROUTES_IN_USE:%', v_routes; end if;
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
         street_collectors = case when e.kind = 'extra_routes' and v_routes is not null then v_routes else street_collectors end,
         is_pilot = case when coalesce((e.prev_state->>'is_pilot')::boolean, false) and not v_other then true else is_pilot end,
         subscription_status = case when v_new >= current_date then 'active'
                                    when v_prev = 'past_due_grace' and v_grace > now() then 'past_due_grace'
                                    else 'suspended' end::subscription_status,
         grace_ends_at = case when v_new >= current_date then null
                              when v_prev in ('suspended', 'past_due_grace') and v_grace is not null then v_grace
                              else now() end
   where id = e.org_id;
  return jsonb_build_object('next_billing_date', v_new, 'read_only', v_new < current_date and v_prev is distinct from 'past_due_grace');
end $function$;
revoke all on function public.admin_void_payment(uuid, text) from public, anon;
grant execute on function public.admin_void_payment(uuid, text) to authenticated;
