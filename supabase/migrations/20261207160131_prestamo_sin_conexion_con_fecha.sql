drop function if exists public.create_street_loan_v2(uuid, uuid, numeric, numeric, integer, integer, date, text, uuid);
CREATE FUNCTION public.create_street_loan_v2(p_route uuid, p_customer uuid, p_principal numeric, p_interest numeric, p_count integer, p_every_days integer, p_first_due date, p_notes text, p_offline_uuid uuid, p_loan_date date DEFAULT NULL::date) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare prev jsonb; res jsonb;
begin
  if auth.uid() is null then raise exception 'Sin sesión'; end if;
  if p_offline_uuid is null then raise exception 'Identificador requerido'; end if;
  perform pg_advisory_xact_lock(hashtext(p_offline_uuid::text));
  select result into prev from offline_ops where op_id = p_offline_uuid and user_id = auth.uid();
  if found then return prev; end if;
  res := create_street_loan(p_route, p_customer, p_principal, p_interest, p_count, p_every_days, p_first_due, p_notes, p_loan_date);
  insert into offline_ops (op_id, user_id, kind, result) values (p_offline_uuid, auth.uid(), 'loan', res);
  return res;
end $$;

revoke all on function public.create_street_loan_v2(uuid, uuid, numeric, numeric, integer, integer, date, text, uuid, date) from public, anon;
grant execute on function public.create_street_loan_v2(uuid, uuid, numeric, numeric, integer, integer, date, text, uuid, date) to authenticated;
grant execute on function public.create_street_loan_v2(uuid, uuid, numeric, numeric, integer, integer, date, text, uuid, date) to service_role;
