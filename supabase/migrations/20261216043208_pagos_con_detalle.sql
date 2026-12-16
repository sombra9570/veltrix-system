-- Cada pago guarda cómo se pagó (qr, transfer, cash, card, other o el id de un método configurado en Cobros), en qué moneda y monto original, cuántos meses cubre, quién lo registró y una nota.
-- prev_state guarda cómo estaba la cuenta antes del pago (piloto, pagado hasta, estado y fin de gracia), para volver a ese estado si el pago se anula.
alter table public.subscription_events
  add column method text,
  add column currency character(3),
  add column amount_paid numeric(12,2),
  add column months integer,
  add column recorded_by uuid,
  add column note text,
  add column prev_state jsonb,
  add constraint subscription_events_method_check check (method is null or length(method) between 1 and 40),
  add constraint subscription_events_amount_paid_check check (amount_paid is null or amount_paid > 0),
  add constraint subscription_events_months_check check (months is null or months between 1 and 24);
