-- Hotel / Hospedaje también tiene Tienda virtual: sus clientes piden comida, licores u otros productos desde la habitación
-- (enlace o QR general, o un QR por habitación; el administrador decide).
create or replace function public.store_enabled(p_org uuid)
 returns boolean language sql stable security definer set search_path to 'public'
as $$
  select coalesce((
    select case when jsonb_typeof(o.onboarding->'categories') <> 'array' or jsonb_array_length(o.onboarding->'categories') = 0 then true
      else exists (select 1 from jsonb_array_elements_text(o.onboarding->'categories') c(id)
                    where c.id in ('grocery','hardware','pharmacy','clothing','tech','auto_parts','bakery','stationery','agro','wholesale','credit_sales','restaurant','fast_food','lodging')) end
      from organizations o where o.id = p_org), false);
$$;
