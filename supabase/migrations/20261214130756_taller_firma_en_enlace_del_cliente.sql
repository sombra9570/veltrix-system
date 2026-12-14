-- La firma del cliente está en el bucket privado: el enlace público solo sabe si existe y el servidor la firma por pocos minutos.
create or replace function public.wo_public_signature(p_token uuid) returns text
  language sql stable security definer set search_path to 'public' as $$
  select f.path from work_orders w join work_order_files f on f.work_order_id = w.id and f.kind = 'signature'
   where w.public_token = p_token order by f.created_at desc limit 1;
$$;
revoke all on function public.wo_public_signature(uuid) from public, anon, authenticated;
grant execute on function public.wo_public_signature(uuid) to service_role;

create or replace function public.wo_public(p_token uuid) returns jsonb
  language plpgsql stable security definer set search_path to 'public' as $$
declare w work_orders%rowtype; o orders%rowtype; v_paid numeric;
begin
  select * into w from work_orders where public_token = p_token;
  if not found then return null; end if;
  select * into o from orders where id = w.order_id;
  v_paid := coalesce((select sum(installment_paid(i.id)) from installments i where i.order_id = o.id), 0);
  return jsonb_build_object(
    'no', upper(left(w.id::text, 8)), 'status', w.status, 'problem', w.problem_reported, 'diagnosis', w.diagnosis,
    'received_at', w.received_at, 'promised_at', w.promised_at, 'delivered_at', w.delivered_at,
    'odometer', w.odometer, 'odometer_out', w.odometer_out, 'warranty_days', w.warranty_days,
    'quote_sent_at', w.quote_sent_at, 'approved_at', w.approved_at, 'checklist', w.checklist, 'accessories', w.accessories,
    'warranty', w.warranty_of is not null,
    'next_service_date', w.next_service_date, 'next_service_km', w.next_service_km, 'next_service_note', w.next_service_note,
    'currency', o.currency, 'invoiced', o.status = 'confirmed',
    'total', case when o.status = 'confirmed' then o.total_amount else coalesce((select sum(line_total) from order_items where order_id = o.id), 0) end,
    'advance', wo_advance_total(w.id),
    'due', case when o.status = 'confirmed' then greatest(o.total_amount - v_paid, 0) end,
    'can_approve', w.status = 'waiting_approval' and o.status = 'draft' and exists (select 1 from order_items where order_id = o.id),
    'signed', exists (select 1 from work_order_files f where f.work_order_id = w.id and f.kind = 'signature'),
    'business', (select jsonb_build_object('name', coalesce(nullif(org.name, ''), co.legal_name), 'logo', org.logo_path, 'address', b.address)
                   from organizations org join companies co on co.org_id = org.id join branches b on b.company_id = co.id
                  where b.id = w.branch_id),
    'customer', (select c.name from customers c where c.id = o.customer_id),
    'asset', (select jsonb_build_object('kind', a.kind, 'brand', a.brand, 'model', a.model, 'identifier', a.identifier, 'year', a.year, 'color', a.color)
                from assets a where a.id = w.asset_id),
    'lines', (select coalesce(jsonb_agg(jsonb_build_object('kind', i.item_kind, 'description', i.description, 'qty', i.qty,
                'price', i.unit_price, 'total', i.line_total) order by i.created_at), '[]'::jsonb)
                from order_items i where i.order_id = o.id));
end $$;
