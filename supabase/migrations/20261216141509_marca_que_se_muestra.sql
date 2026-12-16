-- Qué se muestra arriba del panel de la empresa: logo y nombre, solo logo o solo nombre.
-- Es solo visualización: el nombre registrado de la empresa no cambia.
alter table public.organizations
  add column brand_display text not null default 'logo_name'
  constraint organizations_brand_display_check check (brand_display in ('logo_name', 'logo', 'name'));
