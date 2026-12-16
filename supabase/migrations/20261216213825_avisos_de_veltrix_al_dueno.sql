-- Avisos de Veltrix para el dueño de la cuenta (recordatorios de pago del superadmin):
-- quedan en su bandeja de la campana, con leído/no leído, y se marca cuándo salió el aviso push.
create table public.platform_notices (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  kind text not null check (kind in ('payment_reminder')),
  title text not null check (btrim(title) <> '' and length(title) <= 150),
  body text not null check (btrim(body) <> '' and length(body) <= 2000),
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  read_at timestamptz,
  pushed_at timestamptz
);
create index platform_notices_user_idx on public.platform_notices (user_id, org_id, created_at desc);

-- Solo se lee y escribe por funciones de la base; cada usuario ve los suyos
alter table public.platform_notices enable row level security;
create policy platform_notices_own on public.platform_notices for select to authenticated using (user_id = auth.uid());

-- Aviso en vivo a la campana de la organización
create trigger platform_notices_live after insert on public.platform_notices
  for each row execute function public.live_ping('notices');
