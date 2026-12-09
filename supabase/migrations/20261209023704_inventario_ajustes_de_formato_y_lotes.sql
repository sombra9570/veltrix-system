-- Inventario: formato elegible por empresa (método de costo y control por lote/vencimiento) y tabla de lotes.
alter table public.companies
  add column if not exists inv_costing text not null default 'avg' check (inv_costing in ('avg', 'fifo', 'last')),
  add column if not exists inv_lots boolean not null default false;

create table if not exists public.stock_lots (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null,
  company_id uuid not null,
  branch_id uuid not null,
  warehouse_id uuid not null,
  product_id uuid not null references public.products(id),
  qty_in numeric not null check (qty_in > 0),
  qty_left numeric not null check (qty_left >= 0),
  unit_cost numeric not null default 0 check (unit_cost >= 0),
  expires_on date,
  received_at timestamptz not null default now()
);
create index if not exists stock_lots_pick on public.stock_lots (warehouse_id, product_id, expires_on nulls last, received_at) where qty_left > 0;
create index if not exists stock_lots_company on public.stock_lots (company_id);

alter table public.stock_lots enable row level security;
create policy stock_lots_read on public.stock_lots for select using (org_reader(org_id) or is_branch_member(branch_id));
revoke insert, update, delete on public.stock_lots from authenticated, anon;
