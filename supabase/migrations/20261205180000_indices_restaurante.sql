-- Índices del restaurante: reservas por mesa y cupos de platos (ventas del plato desde una hora)
create index if not exists table_reservations_table_at on public.table_reservations (table_id, at);
create index if not exists table_reservations_org_idx on public.table_reservations (org_id);
create index if not exists table_reservations_created_by_idx on public.table_reservations (created_by);
create index if not exists order_items_product_created_idx on public.order_items (product_id, created_at);
