-- Taller: los repuestos nuevos se piden solo mientras la orden está en trabajo (recibida → en trabajo).
-- Terminada: para pedir algo más se vuelve a reparación. Los pedidos ya hechos se siguen recibiendo.
-- La pantalla usa la misma lista (PARTS_STATUSES en _rubros/taller/tipos.ts).
CREATE OR REPLACE FUNCTION public.wo_part_request(p_wo uuid, p_product uuid, p_description text, p_qty numeric, p_supplier uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare w work_orders%rowtype; v_desc text; v_id uuid; v_company uuid;
begin
  w := _wo_for(p_wo, 'workshop.parts_order');
  if w.status in ('delivered', 'cancelled') then raise exception 'WO_CLOSED'; end if;
  if w.status not in ('received', 'diagnosing', 'waiting_approval', 'waiting_parts', 'in_progress') then raise exception 'WO_BAD_STEP'; end if;
  if p_qty is null or p_qty <= 0 or p_qty > 10000 then raise exception 'Cantidad inválida'; end if;
  select company_id into v_company from branches where id = w.branch_id;
  if p_product is not null then
    select name into v_desc from products where id = p_product and company_id = v_company and deleted_at is null;
    if v_desc is null then raise exception 'Producto no disponible'; end if;
  else
    v_desc := nullif(left(trim(coalesce(p_description, '')), 200), '');
    if v_desc is null then raise exception 'Describa el repuesto'; end if;
  end if;
  if p_supplier is not null and not exists (select 1 from suppliers where id = p_supplier and company_id = v_company and deleted_at is null) then
    raise exception 'Proveedor inexistente';
  end if;
  insert into work_order_part_requests (org_id, branch_id, work_order_id, product_id, description, qty, supplier_id, created_by)
  values (w.org_id, w.branch_id, w.id, p_product, v_desc, p_qty, p_supplier, auth.uid()) returning id into v_id;
  return v_id;
end $function$;
