-- Zona de pruebas del superadmin: marca de "negocio de demostración" (de la plataforma, no de un cliente).
alter table public.organizations
  add column if not exists is_demo boolean not null default false,
  add column if not exists demo_niche text;
create unique index if not exists organizations_demo_niche_uq on public.organizations (demo_niche) where is_demo;
