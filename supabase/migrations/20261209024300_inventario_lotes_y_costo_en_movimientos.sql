-- Inventario: cada movimiento de stock mantiene los lotes de la empresa (si usa PEPS o control por lote)
-- y fija el costo de las salidas según el método elegido (avg = sin cambios, fifo = costo de los lotes consumidos, last = último costo de compra).
create or replace function public.stock_lots_apply()
returns trigger language plpgsql security definer set search_path = public as $f$
declare c record; v_use boolean; v_left numeric; l record; v_take numeric; v_cost numeric := 0; v_took numeric := 0;
        v_exp date; v_next numeric; v_xfer jsonb; v_el jsonb; v_trail jsonb := '[]'::jsonb; v_q numeric;
begin
  select inv_costing, inv_lots into c from companies where id = new.company_id;
  if not found then return new; end if;
  if c.inv_costing = 'last' and new.qty > 0 and new.unit_cost > 0 and new.movement_type = 'purchase' then
    update products set cost = new.unit_cost where id = new.product_id;
  end if;
  v_use := c.inv_costing = 'fifo' or c.inv_lots;
  if not v_use then return new; end if;

  if new.qty > 0 then
    v_exp := nullif(current_setting('veltrix.lot_expiry', true), '')::date;
    v_left := new.qty;
    if new.movement_type = 'transfer_in' then
      v_xfer := nullif(current_setting('veltrix.xfer', true), '')::jsonb;
      if v_xfer is not null then
        for v_el in select * from jsonb_array_elements(v_xfer) loop
          exit when v_left <= 0;
          v_q := least((v_el->>'q')::numeric, v_left);
          insert into stock_lots (org_id, company_id, branch_id, warehouse_id, product_id, qty_in, qty_left, unit_cost, expires_on, received_at)
          values (new.org_id, new.company_id, new.branch_id, new.warehouse_id, new.product_id, v_q, v_q, (v_el->>'c')::numeric,
                  nullif(v_el->>'e', '')::date, coalesce(nullif(v_el->>'r', '')::timestamptz, now()));
          v_left := v_left - v_q;
        end loop;
        perform set_config('veltrix.xfer', '', true);
      end if;
    end if;
    if v_left > 0 then
      insert into stock_lots (org_id, company_id, branch_id, warehouse_id, product_id, qty_in, qty_left, unit_cost, expires_on)
      values (new.org_id, new.company_id, new.branch_id, new.warehouse_id, new.product_id, v_left, v_left, new.unit_cost, v_exp);
    end if;
  else
    v_left := -new.qty;
    for l in select id, qty_left, unit_cost, expires_on, received_at from stock_lots
              where warehouse_id = new.warehouse_id and product_id = new.product_id and qty_left > 0
              order by (case when c.inv_lots then expires_on end) nulls last, received_at, id for update loop
      exit when v_left <= 0;
      v_take := least(l.qty_left, v_left);
      update stock_lots set qty_left = qty_left - v_take where id = l.id;
      v_cost := v_cost + v_take * l.unit_cost; v_took := v_took + v_take; v_left := v_left - v_take;
      v_trail := v_trail || jsonb_build_object('q', v_take, 'c', l.unit_cost, 'e', l.expires_on, 'r', l.received_at);
    end loop;
    if new.movement_type = 'transfer_out' then
      perform set_config('veltrix.xfer', v_trail::text, true);
    end if;
    if c.inv_costing = 'fifo' and v_took > 0 then
      new.unit_cost := round((v_cost + v_left * new.unit_cost) / (v_took + v_left), 4);
    end if;
  end if;

  if c.inv_costing = 'fifo' then
    select unit_cost into v_next from stock_lots
     where company_id = new.company_id and product_id = new.product_id and qty_left > 0
     order by received_at, id limit 1;
    if found then update products set cost = v_next where id = new.product_id; end if;
  end if;
  return new;
end $f$;

drop trigger if exists stock_movements_zlots on public.stock_movements;
create trigger stock_movements_zlots before insert on public.stock_movements
  for each row execute function public.stock_lots_apply();
