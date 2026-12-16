-- Proceso de cada hora: al llegar su fecha el piloto termina igual que al terminarlo a mano:
-- sin descuento, con el precio original y con las reglas normales de cobro y bloqueo.
-- Un piloto al 100 % nunca pasa a solo lectura antes de su fecha.
create or replace function public.process_subscriptions() RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  -- Piloto que llegó a su fecha: termina y deja de tener descuento
  update organizations set is_pilot = false, founder_discount_pct = 0, founder_until = null
   where is_pilot and (founder_until is null or founder_until <= current_date) and deleted_at is null;
  -- Vence la prueba gratis o el periodo pagado sin pago: pasa directo a solo lectura.
  -- grace_ends_at guarda desde cuándo está en solo lectura (desde ahí corre el plazo de borrado definitivo).
  update organizations set subscription_status = 'suspended', grace_ends_at = now()
   where subscription_status = 'active' and next_billing_date < current_date and deleted_at is null
     and not (is_pilot and founder_discount_pct = 100 and founder_until > current_date);
  update organizations set subscription_status = 'suspended'
   where subscription_status = 'past_due_grace' and grace_ends_at < now();
end $$;

-- Solo la base la ejecuta (proceso de cada hora)
revoke all on function public.process_subscriptions() from public, anon, authenticated;
