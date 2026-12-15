-- Facturación opcional por empresa.
-- Cada empresa decide si factura: viene apagada y la enciende el dueño donde ya enciende los servicios.
-- Haya o no facturación, cada venta y cada cobro llevan su recibo con número propio (migración siguiente).
-- La venta guarda el lugar para su factura (número, código de autorización y fecha). La conexión con el
-- sistema de facturas del país se arma después; hasta entonces estos campos quedan vacíos.

alter table public.companies add column invoicing_enabled boolean not null default false;
comment on column public.companies.invoicing_enabled is 'La empresa emite facturas. Apagado: sus ventas solo llevan recibo.';

alter table public.orders add column invoice_no text, add column invoice_code text, add column invoiced_at timestamptz;
comment on column public.orders.invoice_no is 'Número de la factura de la venta, cuando la empresa factura.';
comment on column public.orders.invoice_code is 'Código de autorización de la factura que da el sistema de facturas del país.';
comment on column public.orders.invoiced_at is 'Cuándo se emitió la factura.';

-- Empresas de la organización con su interruptor de facturación (para el dueño)
create or replace function public.company_invoicing(p_org uuid)
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $function$
begin
  if not is_org_owner(p_org) then raise exception 'PERM_DENIED'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.legal_name, 'on', c.invoicing_enabled)
                                    order by c.created_at), '[]'::jsonb)
            from companies c where c.org_id = p_org and c.deleted_at is null);
end $function$;

revoke all on function public.company_invoicing(uuid) from public, anon;
grant execute on function public.company_invoicing(uuid) to authenticated, service_role;

-- Encender o apagar la facturación de una empresa: solo el dueño
create or replace function public.set_company_invoicing(p_company uuid, p_on boolean)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v_org uuid;
begin
  select org_id into v_org from companies where id = p_company and deleted_at is null;
  if v_org is null or not is_org_owner(v_org) then raise exception 'PERM_DENIED'; end if;
  update companies set invoicing_enabled = coalesce(p_on, false) where id = p_company;
  return company_invoicing(v_org);
end $function$;

revoke all on function public.set_company_invoicing(uuid, boolean) from public, anon;
grant execute on function public.set_company_invoicing(uuid, boolean) to authenticated, service_role;
