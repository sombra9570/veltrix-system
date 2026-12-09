-- Lotes con saldo de una sucursal, los que vencen primero arriba; el costo solo se ve con el permiso de ver costos.
create or replace function public.inv_lots_list(p_branch uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $f$
declare b branches%rowtype; v_cost boolean;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_stock(b.id) then raise exception 'Sin permiso'; end if;
  v_cost := has_perm('inv.see_cost', b.id);
  return coalesce((
    select jsonb_agg(x order by (x->>'expires_on') nulls last, x->>'received_at')
      from (
        select jsonb_build_object('id', l.id, 'product', p.name, 'unit', p.unit, 'qty', l.qty_left,
                 'cost', case when v_cost then l.unit_cost end, 'expires_on', l.expires_on, 'received_at', l.received_at) x
          from stock_lots l join products p on p.id = l.product_id
         where l.branch_id = b.id and l.qty_left > 0
         limit 500
      ) s
  ), '[]'::jsonb);
end $f$;
