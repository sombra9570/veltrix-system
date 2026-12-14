-- Ventas, cobros y bienes del cliente se atan al cliente dentro de su empresa, no a la sucursal donde se dio de alta.
-- Antes: (org, sucursal, cliente) obligaba a vender y cobrar solo en la sucursal de alta del cliente.
-- Ahora: (org, empresa, cliente) permite usar la misma ficha en cualquier sucursal de la empresa y sigue
-- impidiendo usar un cliente de otra empresa. Las visitas de cobranza siguen atadas a la sucursal (ruta).
alter table public.customers add constraint customers_org_id_company_id_id_key unique (org_id, company_id, id);

alter table public.orders add constraint orders_org_id_company_id_customer_id_fkey
  foreign key (org_id, company_id, customer_id) references public.customers (org_id, company_id, id);
alter table public.orders drop constraint orders_org_id_branch_id_customer_id_fkey;

alter table public.payments add constraint payments_org_id_company_id_customer_id_fkey
  foreign key (org_id, company_id, customer_id) references public.customers (org_id, company_id, id);
alter table public.payments drop constraint payments_org_id_branch_id_customer_id_fkey;

alter table public.assets add constraint assets_org_id_company_id_customer_id_fkey
  foreign key (org_id, company_id, customer_id) references public.customers (org_id, company_id, id);
alter table public.assets drop constraint assets_org_id_branch_id_customer_id_fkey;
