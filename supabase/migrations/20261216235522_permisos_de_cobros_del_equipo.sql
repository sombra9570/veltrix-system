-- Equipo de la plataforma: permisos de cobros, uno por acción.
-- Ver la bandeja de cobros es la base: cada acción de cobro pide además ese permiso.
alter table public.platform_staff
  add column can_billing_view boolean not null default false,
  add column can_billing_pay boolean not null default false,
  add column can_billing_proofs boolean not null default false,
  add column can_billing_void boolean not null default false,
  add column can_billing_remind boolean not null default false,
  add column can_billing_notes boolean not null default false;

create or replace function public.staff_can(p text)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select is_platform_admin() or exists (select 1 from platform_staff s where s.user_id = auth.uid() and s.is_active
    and case p when 'reply' then s.can_reply when 'assign' then s.can_assign when 'orgs' then s.can_see_orgs
               when 'street' then s.can_approve_street
               when 'kb_edit' then s.can_edit_knowledge when 'kb_verify' then s.can_verify_knowledge
               when 'billing_view' then s.can_billing_view
               when 'billing_pay' then s.can_billing_view and s.can_billing_pay
               when 'billing_proofs' then s.can_billing_view and s.can_billing_proofs
               when 'billing_void' then s.can_billing_view and s.can_billing_void
               when 'billing_remind' then s.can_billing_view and s.can_billing_remind
               when 'billing_notes' then s.can_billing_view and s.can_billing_notes
               else false end);
$function$;
