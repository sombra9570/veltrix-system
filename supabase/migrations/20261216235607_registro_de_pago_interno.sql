-- El registro del pago queda en una función interna (billing_record_payment), sin permiso propio:
-- la llaman admin_record_payment (permiso de registrar pagos) y admin_decide_payment_proof (permiso de comprobantes).
do $$
declare d text; n text;
begin
  d := pg_get_functiondef('public.admin_record_payment(uuid,numeric,integer,text,text,text,numeric,text)'::regprocedure);
  n := replace(d, 'FUNCTION public.admin_record_payment(', 'FUNCTION public.billing_record_payment(');
  n := replace(n, E'  if not is_platform_admin() then raise exception ''Solo el superadmin''; end if;\n',
    E'  -- El permiso lo revisa quien la llama (admin_record_payment o admin_decide_payment_proof)\n');
  n := replace(n, E'  update organizations set is_pilot = is_pilot and founder_until is not null and founder_until > current_date\n   where id = p_org;\n',
    E'  perform set_config(''veltrix.billing'', ''on'', true);\n  update organizations set is_pilot = is_pilot and founder_until is not null and founder_until > current_date\n   where id = p_org;\n  perform set_config(''veltrix.billing'', ''off'', true);\n');
  assert n like '%FUNCTION public.billing_record_payment(%' and n not like '%Solo el superadmin%' and n like '%''veltrix.billing'', ''off''%', 'billing_record_payment sin cambios';
  execute n;
end $$;
revoke all on function public.billing_record_payment(uuid, numeric, integer, text, text, text, numeric, text) from public, anon, authenticated;

create or replace function public.admin_record_payment(p_org uuid, p_amount numeric, p_months integer default 1, p_ref text default null,
  p_method text default null, p_currency text default null, p_amount_paid numeric default null, p_note text default null)
 returns date
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  if not staff_can('billing_pay') then raise exception 'PERM_DENIED'; end if;
  return billing_record_payment(p_org, p_amount, p_months, p_ref, p_method, p_currency, p_amount_paid, p_note);
end $function$;
