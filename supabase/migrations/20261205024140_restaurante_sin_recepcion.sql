-- Restaurante: sin cargo de Recepción (recibir clientes y reservas lo hacen el cajero o el encargado).
-- Comida rápida, hotel, taller y servicios no cambian.
delete from rubro_roles where category = 'restaurant' and role = 'reception';
