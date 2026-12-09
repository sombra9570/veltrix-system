-- Formato de inventario por empresa: leer y cambiar (solo el dueño/administrador). Al activar lotes o PEPS se abren lotes con el stock actual; al desactivarlos se quitan.
create or replace function public.inv_settings(p_branch uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $f$
declare b branches%rowtype; c companies%rowtype;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_stock(b.id) then raise exception 'Sin permiso'; end if;
  select * into c from companies where id = b.company_id;
  return jsonb_build_object('costing', c.inv_costing, 'lots', c.inv_lots, 'can_edit', is_org_owner(b.org_id));
end $f$;

create or replace function public.inv_settings_set(p_branch uuid, p_costing text, p_lots boolean)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare b branches%rowtype; c companies%rowtype; v_old boolean; v_new boolean;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not is_org_owner(b.org_id) then raise exception 'PERM_DENIED'; end if;
  if not org_writable(b.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if p_costing not in ('avg', 'fifo', 'last') or p_lots is null then raise exception 'Formato inválido'; end if;
  select * into c from companies where id = b.company_id for update;
  v_old := c.inv_costing = 'fifo' or c.inv_lots;
  v_new := p_costing = 'fifo' or p_lots;
  update companies set inv_costing = p_costing, inv_lots = p_lots, updated_at = now() where id = c.id;
  if v_new and not v_old then
    insert into stock_lots (org_id, company_id, branch_id, warehouse_id, product_id, qty_in, qty_left, unit_cost)
    select sl.org_id, c.id, sl.branch_id, sl.warehouse_id, sl.product_id, sl.qty, sl.qty, coalesce(p.cost, 0)
      from stock_levels sl
      join warehouses w on w.id = sl.warehouse_id and w.company_id = c.id
      join products p on p.id = sl.product_id
     where sl.qty > 0;
  elsif v_old and not v_new then
    delete from stock_lots where company_id = c.id;
  end if;
  return jsonb_build_object('costing', p_costing, 'lots', p_lots, 'can_edit', true);
end $f$;
