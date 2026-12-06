-- Punto de venta (restaurante): "Para mesa" o "Para llevar". Para llevar queda como pedido 'takeaway' y la cocina lo empaca.
drop function if exists public.create_sale_idem(uuid, jsonb, text, numeric, uuid, timestamptz);
create function public.create_sale_idem(p_branch uuid, p_items jsonb, p_notes text, p_discount numeric, p_uuid uuid,
  p_at timestamptz default null, p_type text default null)
 returns uuid language plpgsql security definer set search_path to 'public'
as $function$
declare v_order uuid; v_org uuid; ex offline_sales%rowtype;
begin
  if p_uuid is null then raise exception 'Identificador de venta faltante'; end if;
  -- Dos envíos simultáneos de la misma venta se atienden uno detrás del otro
  perform pg_advisory_xact_lock(hashtextextended(p_uuid::text, 0));
  select * into ex from offline_sales where uuid = p_uuid;
  if found then
    if ex.vendor_id <> auth.uid() then raise exception 'Sin permiso'; end if;
    return ex.order_id;   -- ya estaba registrada: se devuelve la misma, sin duplicar
  end if;
  v_order := create_sale(p_branch, p_items, p_notes, coalesce(p_discount, 0));
  if p_type = 'takeaway' then
    update orders set order_type = 'takeaway' where id = v_order and order_type = 'counter';
  end if;
  select org_id into v_org from orders where id = v_order;
  insert into offline_sales (uuid, org_id, order_id, vendor_id, client_at)
  values (p_uuid, v_org, v_order, auth.uid(),
          case when p_at is null then null else greatest(least(p_at, now()), now() - interval '30 days') end);
  return v_order;
end $function$;
revoke all on function public.create_sale_idem(uuid, jsonb, text, numeric, uuid, timestamptz, text) from public, anon;
grant execute on function public.create_sale_idem(uuid, jsonb, text, numeric, uuid, timestamptz, text) to authenticated, service_role;
