-- Registrar pago guarda método, moneda y monto original, meses, quién lo registró, nota y cómo estaba la cuenta antes del pago.
-- La firma cambia (parámetros nuevos con valor por defecto): se quita la anterior para que no queden dos versiones.
drop function public.admin_record_payment(uuid, numeric, integer, text);

create function public.admin_record_payment(p_org uuid, p_amount numeric, p_months integer default 1, p_ref text default null,
                                            p_method text default null, p_currency text default null,
                                            p_amount_paid numeric default null, p_note text default null) returns date
    language plpgsql security definer
    set search_path to 'public'
    as $$
declare o organizations%rowtype; v_start date; v_end date;
        v_cur text := upper(coalesce(nullif(trim(p_currency), ''), 'USD'));
        v_method text := nullif(trim(coalesce(p_method, '')), '');
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'PAYMENT_AMOUNT_INVALID'; end if;
  if p_months is null or p_months < 1 or p_months > 24 then raise exception 'PAYMENT_MONTHS_INVALID'; end if;
  if v_cur !~ '^[A-Z]{3}$' then raise exception 'PAYMENT_CURRENCY_INVALID'; end if;
  if p_amount_paid is not null and p_amount_paid <= 0 then raise exception 'PAYMENT_AMOUNT_INVALID'; end if;
  if v_method is not null and length(v_method) > 40 then raise exception 'PAYMENT_METHOD_INVALID'; end if;
  select * into o from organizations where id = p_org and deleted_at is null for update;
  if not found then raise exception 'Organización inexistente'; end if;
  v_start := greatest(coalesce(o.next_billing_date, current_date), current_date);
  v_end := (v_start + make_interval(months => p_months))::date;
  insert into subscription_events (org_id, gateway, gateway_ref, amount_usd, status, period_start, period_end,
                                   method, currency, amount_paid, months, recorded_by, note, prev_state)
  values (p_org, 'manual', coalesce(nullif(trim(p_ref), ''), gen_random_uuid()::text), round(p_amount, 2), 'paid', v_start, v_end,
          v_method, v_cur, round(coalesce(p_amount_paid, case when v_cur = 'USD' then p_amount end), 2), p_months, auth.uid(),
          nullif(trim(coalesce(p_note, '')), ''),
          jsonb_build_object('is_pilot', o.is_pilot, 'next_billing_date', o.next_billing_date,
                             'status', o.subscription_status, 'grace_ends_at', o.grace_ends_at));
  update organizations set is_pilot = false where id = p_org;
  return v_end;
end $$;

revoke all on function public.admin_record_payment(uuid, numeric, integer, text, text, text, numeric, text) from public, anon;
grant execute on function public.admin_record_payment(uuid, numeric, integer, text, text, text, numeric, text) to authenticated;

-- Al aprobar un comprobante, el pago guarda el método, la moneda y el monto que mandó el cliente.
create or replace function public.admin_decide_payment_proof(p_id uuid, p_approve boolean, p_amount_usd numeric, p_note text) returns jsonb
    language plpgsql security definer
    set search_path to 'public'
    as $$
declare r payment_proofs%rowtype; v_until date;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  select * into r from payment_proofs where id = p_id for update;
  if not found or r.status <> 'pending' then raise exception 'Comprobante ya resuelto o inexistente'; end if;
  if p_approve then
    v_until := admin_record_payment(r.org_id, p_amount_usd, r.months, 'transfer:' || r.id::text,
                                    r.method, r.currency, r.amount, p_note);
  end if;
  update payment_proofs set status = case when p_approve then 'approved' else 'rejected' end,
         note = nullif(trim(coalesce(p_note, '')), ''), decided_by = auth.uid(), decided_at = now() where id = p_id;
  return jsonb_build_object('status', case when p_approve then 'approved' else 'rejected' end, 'until', v_until);
end $$;

revoke all on function public.admin_decide_payment_proof(uuid, boolean, numeric, text) from public, anon;
grant execute on function public.admin_decide_payment_proof(uuid, boolean, numeric, text) to authenticated;
