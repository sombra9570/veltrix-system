-- Anulación de un pago mal registrado: el pago no se borra, queda un registro aparte con el motivo y quién lo anuló.
create table public.subscription_voids (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null unique references public.subscription_events(id) on delete cascade,
  org_id uuid not null references public.organizations(id) on delete cascade,
  reason text not null check (length(trim(reason)) between 3 and 500),
  voided_by uuid not null default auth.uid(),
  voided_at timestamptz not null default now()
);
create index subscription_voids_org on public.subscription_voids (org_id);
comment on table public.subscription_voids is 'Pagos anulados. Tabla de la plataforma: sin regla de solo lectura de la cuenta (como subscription_events).';

create trigger subscription_voids_immutable before delete or update on public.subscription_voids
  for each row execute function public.forbid_change();
create trigger subscription_voids_audit after insert or delete or update on public.subscription_voids
  for each row execute function public.audit_row();

alter table public.subscription_voids enable row level security;
create policy subscription_voids_read on public.subscription_voids for select to authenticated
  using (public.is_org_owner(org_id) or public.is_platform_admin());
