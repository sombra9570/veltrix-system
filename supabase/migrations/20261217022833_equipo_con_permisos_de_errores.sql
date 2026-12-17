-- Lista y edición del equipo con los permisos de errores de la app
create or replace function public.staff_list()
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
begin
  if not is_platform_admin() then raise exception 'PERM_DENIED'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('user_id', s.user_id, 'name', p.full_name, 'email', p.email, 'func', s.func,
      'can_reply', s.can_reply, 'can_assign', s.can_assign, 'can_see_orgs', s.can_see_orgs,
      'can_approve_street', s.can_approve_street, 'can_edit_knowledge', s.can_edit_knowledge,
      'can_verify_knowledge', s.can_verify_knowledge,
      'can_billing_view', s.can_billing_view, 'can_billing_pay', s.can_billing_pay, 'can_billing_proofs', s.can_billing_proofs,
      'can_billing_void', s.can_billing_void, 'can_billing_remind', s.can_billing_remind, 'can_billing_notes', s.can_billing_notes,
      'can_errors_view', s.can_errors_view, 'can_errors_review', s.can_errors_review,
      'is_active', s.is_active) order by p.full_name)
    from platform_staff s left join profiles p on p.id = s.user_id), '[]'::jsonb);
end $function$;

drop function public.staff_update(uuid, text, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean);
create function public.staff_update(p_user uuid, p_func text, p_reply boolean, p_assign boolean, p_orgs boolean, p_active boolean,
  p_street boolean default false, p_kb_edit boolean default null, p_kb_verify boolean default null,
  p_billing_view boolean default null, p_billing_pay boolean default null, p_billing_proofs boolean default null,
  p_billing_void boolean default null, p_billing_remind boolean default null, p_billing_notes boolean default null,
  p_errors_view boolean default null, p_errors_review boolean default null)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  if not is_platform_admin() then raise exception 'PERM_DENIED'; end if;
  update platform_staff set func = p_func, can_reply = p_reply, can_assign = p_assign, can_see_orgs = p_orgs,
         can_approve_street = coalesce(p_street, false), is_active = p_active,
         can_edit_knowledge = coalesce(p_kb_edit, can_edit_knowledge), can_verify_knowledge = coalesce(p_kb_verify, can_verify_knowledge),
         can_billing_view = coalesce(p_billing_view, can_billing_view), can_billing_pay = coalesce(p_billing_pay, can_billing_pay),
         can_billing_proofs = coalesce(p_billing_proofs, can_billing_proofs), can_billing_void = coalesce(p_billing_void, can_billing_void),
         can_billing_remind = coalesce(p_billing_remind, can_billing_remind), can_billing_notes = coalesce(p_billing_notes, can_billing_notes),
         can_errors_view = coalesce(p_errors_view, can_errors_view), can_errors_review = coalesce(p_errors_review, can_errors_review)
   where user_id = p_user;
  update profiles set is_active = p_active where id = p_user;
end $function$;
revoke all on function public.staff_update(uuid, text, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean) from public, anon;
grant execute on function public.staff_update(uuid, text, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean) to authenticated;
