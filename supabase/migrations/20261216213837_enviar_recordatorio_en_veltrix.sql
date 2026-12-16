-- Recordatorio de pago dentro de Veltrix: un aviso en la bandeja de la campana de cada dueño de la cuenta,
-- y queda en su historial (último recordatorio de la bandeja de Cobros y de la ficha).
-- Devuelve los avisos creados, para pedir el aviso push de cada uno.
create or replace function public.admin_send_reminder(p_org uuid, p_title text, p_body text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_ids uuid[];
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  if not exists (select 1 from organizations where id = p_org and deleted_at is null) then raise exception 'Organización inexistente'; end if;
  if coalesce(btrim(p_title), '') = '' or coalesce(btrim(p_body), '') = '' then raise exception 'REMINDER_TEXT_REQUIRED'; end if;
  with ins as (
    insert into platform_notices (org_id, user_id, kind, title, body, created_by)
    select distinct on (m.user_id) p_org, m.user_id, 'payment_reminder', left(btrim(p_title), 150), left(btrim(p_body), 2000), auth.uid()
      from memberships m join profiles pr on pr.id = m.user_id
     where m.org_id = p_org and m.role = 'owner' and m.is_active and m.deleted_at is null and pr.is_active
    returning id)
  select array_agg(id) into v_ids from ins;
  if v_ids is null then raise exception 'REMINDER_NO_OWNER'; end if;
  insert into audit_log (org_id, table_name, row_id, action, actor_id, new_data)
  values (p_org, 'organizations', p_org, 'reminder_sent', auth.uid(),
          jsonb_build_object('subject', left(btrim(p_title), 150), 'channel', 'app', 'owners', cardinality(v_ids)));
  return jsonb_build_object('sent', cardinality(v_ids), 'ids', to_jsonb(v_ids));
end $$;

revoke all on function public.admin_send_reminder(uuid, text, text) from public, anon;
grant execute on function public.admin_send_reminder(uuid, text, text) to authenticated;
