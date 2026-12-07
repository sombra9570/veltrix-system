-- Panadería/cocina: entrada de producto elaborado (producción del día)
alter type stock_movement_type add value if not exists 'production';
