-- Restaurante: los pedidos llegan a cocina aunque el producto esté en "Despacho directo" (valor por defecto).
-- Cocina los ve con la etiqueta "Despacho directo"; los marcados Cocina o Bar siguen igual.
-- Solo en empresas con el módulo restaurante; en las que también venden al por menor (hotel), solo pedidos de mesa.
create or replace function public.set_kitchen_status()
 returns trigger language plpgsql security definer set search_path to 'public'
as $function$
begin
  if new.kitchen_status is null and new.product_id is not null and (
       exists (select 1 from products where id = new.product_id and kitchen_station is not null)
       or exists (select 1 from orders o join companies c on c.id = o.company_id
                   where o.id = new.order_id and 'restaurant' = any(c.business_categories)
                     and (o.table_id is not null or not ('retail' = any(c.business_categories))))) then
    new.kitchen_status := 'pending';
  end if;
  return new;
end $function$;
