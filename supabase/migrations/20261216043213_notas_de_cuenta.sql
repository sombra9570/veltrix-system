-- Notas internas del superadmin sobre una cuenta, con promesa de pago opcional (fecha y monto) y marca de cumplida.
create table public.platform_account_notes (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  body text not null check (length(trim(body)) between 1 and 2000),
  promise_date date,
  promise_amount numeric(12,2) check (promise_amount is null or promise_amount > 0),
  done_at timestamptz,
  created_by uuid not null default auth.uid(),
  created_at timestamptz not null default now()
);
create index platform_account_notes_org on public.platform_account_notes (org_id, created_at desc);
comment on table public.platform_account_notes is 'Notas internas de la plataforma por cuenta. Sin regla de solo lectura de la cuenta (como support_*).';

create trigger platform_account_notes_audit after insert or delete or update on public.platform_account_notes
  for each row execute function public.audit_row();

alter table public.platform_account_notes enable row level security;
create policy platform_account_notes_admin on public.platform_account_notes for select to authenticated
  using (public.is_platform_admin());
