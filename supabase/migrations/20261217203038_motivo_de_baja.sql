-- Motivo de baja: por qué una cuenta dejó de pagar o no pasó de la prueba.
-- Uno por cada vencimiento (una cuenta que vuelve a pagar y luego se va de nuevo tiene otro motivo).
-- Lo registra el superadmin o quien del equipo tenga el permiso; el Resumen muestra los motivos y las bajas sin motivo.
create table public.platform_churn_reasons (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  due_date date not null,
  kind text not null check (kind in ('paid', 'trial')),
  reason text not null check (reason in ('price', 'low_use', 'missing_features', 'competitor', 'closed', 'technical', 'no_answer', 'other')),
  note text check (length(note) <= 1000),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (org_id, due_date)
);
alter table public.platform_churn_reasons enable row level security;
create trigger platform_churn_reasons_audit after insert or update or delete on public.platform_churn_reasons
  for each row execute function public.audit_row();

-- Permiso del equipo: registrar el motivo de baja (exige ver cobros)
alter table public.platform_staff add column can_billing_churn boolean not null default false;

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
               when 'billing_churn' then s.can_billing_view and s.can_billing_churn
               when 'errors_view' then s.can_errors_view
               when 'errors_review' then s.can_errors_view and s.can_errors_review
               else false end));
$$;

create or replace function public.billing_my_access() returns jsonb
  language sql stable security definer set search_path to 'public' as $$
  select jsonb_build_object('admin', is_platform_admin(), 'view', staff_can('billing_view'), 'pay', staff_can('billing_pay'),
    'proofs', staff_can('billing_proofs'), 'void', staff_can('billing_void'), 'remind', staff_can('billing_remind'),
    'notes', staff_can('billing_notes'), 'churn', staff_can('billing_churn'));
$$;

drop function public.staff_update(uuid, text, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean);
create function public.staff_update(p_user uuid, p_func text, p_reply boolean, p_assign boolean, p_orgs boolean, p_active boolean,
  p_street boolean default false, p_kb_edit boolean default null, p_kb_verify boolean default null,
  p_billing_view boolean default null, p_billing_pay boolean default null, p_billing_proofs boolean default null,
  p_billing_void boolean default null, p_billing_remind boolean default null, p_billing_notes boolean default null,
  p_errors_view boolean default null, p_errors_review boolean default null, p_billing_churn boolean default null)
  returns void language plpgsql security definer set search_path to 'public' as $function$
begin
  if not is_platform_admin() then raise exception 'PERM_DENIED'; end if;
  update platform_staff set func = p_func, can_reply = p_reply, can_assign = p_assign, can_see_orgs = p_orgs,
         can_approve_street = coalesce(p_street, false), is_active = p_active,
         can_edit_knowledge = coalesce(p_kb_edit, can_edit_knowledge), can_verify_knowledge = coalesce(p_kb_verify, can_verify_knowledge),
         can_billing_view = coalesce(p_billing_view, can_billing_view), can_billing_pay = coalesce(p_billing_pay, can_billing_pay),
         can_billing_proofs = coalesce(p_billing_proofs, can_billing_proofs), can_billing_void = coalesce(p_billing_void, can_billing_void),
         can_billing_remind = coalesce(p_billing_remind, can_billing_remind), can_billing_notes = coalesce(p_billing_notes, can_billing_notes),
         can_billing_churn = coalesce(p_billing_churn, can_billing_churn),
         can_errors_view = coalesce(p_errors_view, can_errors_view), can_errors_review = coalesce(p_errors_review, can_errors_review)
   where user_id = p_user;
  update profiles set is_active = p_active where id = p_user;
end $function$;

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
      'can_billing_churn', s.can_billing_churn,
      'can_errors_view', s.can_errors_view, 'can_errors_review', s.can_errors_review,
      'is_active', s.is_active,
      'mfa', exists (select 1 from auth.mfa_factors f where f.user_id = s.user_id and f.status = 'verified')) order by p.full_name)
    from platform_staff s left join profiles p on p.id = s.user_id), '[]'::jsonb);
end $function$;

-- Motivo de la baja actual de una cuenta (la de su último vencimiento). 'applies': la cuenta está dada de baja ahora
create or replace function public.churn_reason_get(p_org uuid) returns jsonb
  language plpgsql stable security definer set search_path to 'public' as $$
declare v_state text; v_due date; r platform_churn_reasons%rowtype;
begin
  if not staff_can('billing_view') then raise exception 'PERM_DENIED'; end if;
  v_state := org_account_state(p_org) ->> 'state';
  select next_billing_date into v_due from organizations where id = p_org;
  select * into r from platform_churn_reasons where org_id = p_org and due_date = v_due;
  return jsonb_build_object(
    'applies', v_state in ('overdue', 'expired_trial'),
    'kind', case when v_state = 'expired_trial' then 'trial' when v_state = 'overdue' then 'paid' end,
    'due_date', v_due,
    'reason', r.reason, 'note', r.note, 'at', r.updated_at,
    'by', (select pr.full_name from profiles pr where pr.id = r.created_by));
end $$;

-- Registra o corrige el motivo de la baja actual
create or replace function public.churn_reason_set(p_org uuid, p_reason text, p_note text default null) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare v_state text; v_due date;
begin
  if not staff_can('billing_churn') then raise exception 'PERM_DENIED'; end if;
  v_state := org_account_state(p_org) ->> 'state';
  if v_state is null or v_state not in ('overdue', 'expired_trial') then raise exception 'CHURN_NOT_APPLICABLE'; end if;
  select next_billing_date into v_due from organizations where id = p_org;
  if v_due is null then raise exception 'CHURN_NOT_APPLICABLE'; end if;
  insert into platform_churn_reasons (org_id, due_date, kind, reason, note)
  values (p_org, v_due, case when v_state = 'overdue' then 'paid' else 'trial' end, p_reason, nullif(trim(coalesce(p_note, '')), ''))
  on conflict (org_id, due_date) do update
    set reason = excluded.reason, note = excluded.note, created_by = auth.uid(), updated_at = now();
end $$;

-- Resumen: motivos de las bajas de los últimos días y las cuentas dadas de baja que aún no tienen motivo
create or replace function public.churn_reasons_summary(p_days integer default 90) returns jsonb
  language plpgsql stable security definer set search_path to 'public' as $$
declare v_pending jsonb;
begin
  if not staff_can('billing_view') then raise exception 'PERM_DENIED'; end if;
  select coalesce(jsonb_agg(jsonb_build_object('org_id', x.id, 'name', x.name, 'kind', x.kind, 'since', x.due) order by x.due), '[]'::jsonb)
    into v_pending
    from (select o.id, o.name, o.next_billing_date as due,
                 case when org_account_state(o.id) ->> 'state' = 'overdue' then 'paid' else 'trial' end as kind
            from organizations o
           where o.deleted_at is null and not o.is_demo and o.next_billing_date < current_date
             and org_account_state(o.id) ->> 'state' in ('overdue', 'expired_trial')
             and not exists (select 1 from platform_churn_reasons r where r.org_id = o.id and r.due_date = o.next_billing_date)) x;
  return jsonb_build_object(
    'days', p_days,
    'reasons', coalesce((select jsonb_agg(jsonb_build_object('reason', reason, 'paid', paid, 'trial', trial) order by paid + trial desc)
                           from (select reason, count(*) filter (where kind = 'paid') paid, count(*) filter (where kind = 'trial') trial
                                   from platform_churn_reasons where due_date >= current_date - p_days group by reason) g), '[]'::jsonb),
    'pending', v_pending);
end $$;

revoke all on function public.churn_reason_get(uuid) from public, anon;
revoke all on function public.churn_reason_set(uuid, text, text) from public, anon;
revoke all on function public.churn_reasons_summary(integer) from public, anon;
revoke all on function public.staff_update(uuid, text, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean) from public, anon;
grant execute on function public.churn_reason_get(uuid) to authenticated;
grant execute on function public.churn_reason_set(uuid, text, text) to authenticated;
grant execute on function public.churn_reasons_summary(integer) to authenticated;
grant execute on function public.staff_update(uuid, text, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean) to authenticated;
