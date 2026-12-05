-- Funciones de disparadores del restaurante: nadie las llama directo, así que no quedan abiertas para visitantes.
revoke all on function public.set_item_ready_at() from public, anon, authenticated;
revoke all on function public.set_ticket_no() from public, anon, authenticated;
revoke all on function public.guard_delivery_role() from public, anon, authenticated;
