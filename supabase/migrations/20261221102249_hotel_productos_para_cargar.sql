-- Hotel: qué productos se pueden cargar a la cuenta de la habitación lo decide una sola regla de la base (_hotel_chargeable),
-- la misma que valida hotel_add_charge. La pantalla del hotel pide esa lista (hotel_charge_products) en vez de leer el
-- catálogo general y filtrarlo con datos de otros rubros.
create or replace function public._hotel_chargeable(pr products, p_company uuid)
returns boolean language sql stable set search_path to 'public' as $$
  select pr.company_id = p_company and pr.is_active and pr.is_sellable and pr.deleted_at is null
     and not coalesce(pr.rx_required, false) and not coalesce(pr.controlled, false) and pr.product_type in ('good', 'service');
$$;
revoke all on function public._hotel_chargeable(products, uuid) from public, anon, authenticated;

create or replace function public.hotel_charge_products(p_stay uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare s hotel_stays%rowtype;
begin
  s := _hotel_stay(p_stay, 'hotel.charge');
  return coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'price', p.unit_price) order by p.name)
                     from products p where _hotel_chargeable(p, s.company_id)), '[]'::jsonb);
end $$;
revoke all on function public.hotel_charge_products(uuid) from public, anon;
grant execute on function public.hotel_charge_products(uuid) to authenticated;

-- hotel_add_charge usa la misma regla (se edita la definición viva, sin tocar lo demás)
do $m$
declare d text; old text := 'select * into pr from products where id = p_product and company_id = s.company_id and is_active and is_sellable and deleted_at is null
       and not coalesce(rx_required, false) and not coalesce(controlled, false) and product_type in (''good'', ''service'');';
begin
  select pg_get_functiondef('public.hotel_add_charge(uuid, uuid, text, numeric, numeric)'::regprocedure) into d;
  if position('_hotel_chargeable' in d) = 0 then
    if position(old in d) = 0 then raise exception 'hotel_add_charge cambió: revisar'; end if;
    execute replace(d, old, 'select * into pr from products p where p.id = p_product and _hotel_chargeable(p, s.company_id);');
  end if;
end $m$;
