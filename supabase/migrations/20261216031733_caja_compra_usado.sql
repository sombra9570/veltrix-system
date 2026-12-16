-- Servicio técnico, fase 2, punto 4: el pago en efectivo de un equipo usado sale de la caja como "Compra de usado"
-- (no es un gasto: el equipo entra al inventario). _shift_expected_cash ya lo resta (todo lo que no es depósito ni fondo de cambio).
alter type public.cash_movement_type add value if not exists 'used_purchase';
