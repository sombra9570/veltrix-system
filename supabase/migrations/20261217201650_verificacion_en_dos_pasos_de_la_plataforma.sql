-- Verificación en dos pasos del superadmin y del equipo de la plataforma.
-- Los poderes de la plataforma (consola, cobros, soporte, errores, conocimiento) se usan solo con una sesión
-- que pasó el código de la aplicación de autenticación (nivel aal2 de Supabase). Sin eso, la cuenta entra
-- a la pantalla de verificación y nada más.

-- La sesión de quien llama pasó la verificación en dos pasos
create or replace function public.platform_aal2() returns boolean
  language sql stable set search_path to 'public' as $$
  select coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2';
$$;

create or replace function public.is_platform_admin() returns boolean
  language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from platform_admins where user_id = auth.uid()) and platform_aal2();
$$;

create or replace function public.is_platform_staff() returns boolean
  language sql stable security definer set search_path to 'public' as $$
  select is_platform_admin()
      or (exists (select 1 from platform_staff s where s.user_id = auth.uid() and s.is_active) and platform_aal2());
$$;

create or replace function public.staff_can(p text) returns boolean
  language sql stable security definer set search_path to 'public' as $$
  select is_platform_admin() or (platform_aal2() and exists (select 1 from platform_staff s where s.user_id = auth.uid() and s.is_active
    and case p when 'reply' then s.can_reply when 'assign' then s.can_assign when 'orgs' then s.can_see_orgs
               when 'street' then s.can_approve_street
               when 'kb_edit' then s.can_edit_knowledge when 'kb_verify' then s.can_verify_knowledge
               when 'billing_view' then s.can_billing_view
               when 'billing_pay' then s.can_billing_view and s.can_billing_pay
               when 'billing_proofs' then s.can_billing_view and s.can_billing_proofs
               when 'billing_void' then s.can_billing_view and s.can_billing_void
               when 'billing_remind' then s.can_billing_view and s.can_billing_remind
               when 'billing_notes' then s.can_billing_view and s.can_billing_notes
               when 'errors_view' then s.can_errors_view
               when 'errors_review' then s.can_errors_view and s.can_errors_review
               else false end));
$$;

-- Al ingresar: si la cuenta es de la plataforma, si ya tiene la aplicación de autenticación y si esta sesión ya pasó el código
create or replace function public.platform_access() returns jsonb
  language sql stable security definer set search_path to 'public' as $$
  select jsonb_build_object(
    'admin', exists (select 1 from platform_admins where user_id = auth.uid()),
    'staff', exists (select 1 from platform_staff s where s.user_id = auth.uid() and s.is_active),
    'factor', exists (select 1 from auth.mfa_factors f where f.user_id = auth.uid() and f.status = 'verified'),
    'aal2', platform_aal2());
$$;

-- El superadmin restablece la verificación de alguien del equipo que perdió su teléfono:
-- la próxima vez que ingrese vuelve a vincular su aplicación de autenticación
create or replace function public.staff_reset_mfa(p_user uuid) returns void
  language plpgsql security definer set search_path to 'public' as $$
begin
  if not is_platform_admin() then raise exception 'PERM_DENIED'; end if;
  if not exists (select 1 from platform_staff where user_id = p_user) then raise exception 'STAFF_NOT_FOUND'; end if;
  delete from auth.mfa_factors where user_id = p_user;
  insert into audit_log (table_name, row_id, action, actor_id, new_data)
  values ('platform_staff', p_user, 'mfa_reset', auth.uid(), jsonb_build_object('subject', 'Verificación en dos pasos restablecida'));
end $$;

-- Equipo y permisos: cada cuenta muestra si ya tiene la verificación en dos pasos
create or replace function public.staff_list() returns jsonb
  language plpgsql stable security definer set search_path to 'public' as $function$
begin
  if not is_platform_admin() then raise exception 'PERM_DENIED'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('user_id', s.user_id, 'name', p.full_name, 'email', p.email, 'func', s.func,
      'can_reply', s.can_reply, 'can_assign', s.can_assign, 'can_see_orgs', s.can_see_orgs,
      'can_approve_street', s.can_approve_street, 'can_edit_knowledge', s.can_edit_knowledge,
      'can_verify_knowledge', s.can_verify_knowledge,
      'can_billing_view', s.can_billing_view, 'can_billing_pay', s.can_billing_pay, 'can_billing_proofs', s.can_billing_proofs,
      'can_billing_void', s.can_billing_void, 'can_billing_remind', s.can_billing_remind, 'can_billing_notes', s.can_billing_notes,
      'can_errors_view', s.can_errors_view, 'can_errors_review', s.can_errors_review,
      'is_active', s.is_active,
      'mfa', exists (select 1 from auth.mfa_factors f where f.user_id = s.user_id and f.status = 'verified')) order by p.full_name)
    from platform_staff s left join profiles p on p.id = s.user_id), '[]'::jsonb);
end $function$;

revoke all on function public.platform_access() from public, anon;
revoke all on function public.staff_reset_mfa(uuid) from public, anon;
grant execute on function public.platform_access() to authenticated;
grant execute on function public.staff_reset_mfa(uuid) to authenticated;
