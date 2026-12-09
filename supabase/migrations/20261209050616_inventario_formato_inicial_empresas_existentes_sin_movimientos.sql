-- Empresas de rubros con mercadería que vence, que aún no tienen movimientos de inventario ni eligieron formato
update companies c set inv_costing = 'fifo', inv_lots = true
 where c.deleted_at is null and c.inv_costing = 'avg' and not c.inv_lots
   and exists (select 1 from unnest(coalesce(c.business_categories, '{}')) x where inv_perishable(x))
   and not exists (select 1 from stock_movements s where s.company_id = c.id);
