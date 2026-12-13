-- La tienda pública muestra y cobra el envío de cada zona según la hora (precio por horario de la zona)
create or replace function public.public_store(p_slug text) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare s stores%rowtype; v_wh uuid; v_cur char(3);
begin
  select * into s from stores where slug = lower(trim(p_slug)) and is_published;
  if not found then return null; end if;
  if not org_writable(s.org_id) then return null; end if;
  v_wh := default_warehouse(s.branch_id);
  select base_currency into v_cur from companies where id = s.company_id;
  return jsonb_build_object(
    'slug', s.slug, 'name', s.name, 'description', s.description, 'whatsapp', s.whatsapp,
    'logo', s.logo_path, 'theme', s.theme, 'page_bg', s.page_bg, 'carta_mode', s.carta_mode, 'address', s.address, 'map_url', s.map_url, 'currency', v_cur,
    'country', (select country_code from companies where id = s.company_id),
    'delivery', coalesce((select delivery_enabled from branches where id = s.branch_id), false),
    'room_service', coalesce(org_service(s.org_id, 'room_service'), false),
    'zones', case when coalesce((select delivery_enabled from branches where id = s.branch_id), false) then
               (select coalesce(jsonb_agg(jsonb_build_object('id', z.id, 'name', z.name, 'fee', delivery_zone_fee(z.id), 'free_over', z.free_over, 'eta_min', z.eta_min) order by z.fee, z.name), '[]'::jsonb)
                  from delivery_zones z where z.branch_id = s.branch_id and z.is_active) else '[]'::jsonb end,
    'headings', case when store_uses_categories(s.company_id) then store_category_sections(s.company_id) else
                 (select coalesce(jsonb_agg(jsonb_build_object('id', h.id, 'level', h.level, 'text', h.text, 'bg', h.bg) order by h.position, h.created_at), '[]'::jsonb)
                   from store_headings h where h.company_id = s.company_id and h.deleted_at is null) end,
    'products', (select coalesce(jsonb_agg(jsonb_build_object(
                   'id', p.id, 'name', p.name, 'price', p.unit_price, 'type', p.product_type,
                   'description', p.store_description, 'photo', p.photo_path, 'unit', p.unit,
                   'model', p.model, 'size', p.size, 'color', p.color,
                   'left', portions_left(p.id, s.branch_id), 'heading', case when store_uses_categories(s.company_id) then p.category_id else p.store_heading_id end,
                   'available', coalesce(portions_left(p.id, s.branch_id), 1) > 0 and not p.sold_out and (not p.track_stock
                                or coalesce((select qty from stock_levels where warehouse_id = v_wh and product_id = p.id), 0) > 0))
                 order by coalesce(p.model, p.name), p.size, p.color), '[]'::jsonb)
                   from products p
                  where p.company_id = s.company_id and p.in_store and p.is_active and p.is_sellable and p.deleted_at is null
                    and p.photo_path is not null
                  limit 2000)
  );
end $$;

revoke all on function public.public_store(text) from public;
grant execute on function public.public_store(text) to anon, authenticated;

create or replace function public.public_store_pickup(p_slug text, p_items jsonb, p_name text, p_phone text, p_notes text, p_pay text, p_kind text DEFAULT 'pickup'::text, p_lat numeric DEFAULT NULL::numeric, p_lng numeric DEFAULT NULL::numeric, p_address text DEFAULT NULL::text, p_reference text DEFAULT NULL::text, p_zone uuid DEFAULT NULL::uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare z delivery_zones%rowtype; v_fee numeric := 0; s stores%rowtype; it jsonb; pr products%rowtype; v_qty numeric; v_clean jsonb := '[]'::jsonb; v_wh uuid; v_stock numeric;
        v_sub numeric := 0; v_phone text; v_id uuid; v_kind text := case when p_kind = 'delivery' then 'delivery' else 'pickup' end;
begin
  select * into s from stores where slug = lower(trim(p_slug)) and is_published;
  if not found or not org_writable(s.org_id) then raise exception 'STORE_INVALID'; end if;
  if v_kind = 'delivery' and not coalesce((select delivery_enabled from branches where id = s.branch_id), false) then raise exception 'DELIVERY_OFF'; end if;
  v_phone := regexp_replace(coalesce(p_phone, ''), '[^0-9+]', '', 'g');
  if length(v_phone) < 6 or length(v_phone) > 16 then raise exception 'PHONE_INVALID'; end if;
  if length(trim(coalesce(p_name, ''))) < 2 then raise exception 'DATA_INVALID'; end if;
  if v_kind = 'delivery' and length(trim(coalesce(p_address, ''))) < 5 and (p_lat is null or p_lng is null) then raise exception 'DATA_INVALID'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 or jsonb_array_length(p_items) > 40 then raise exception 'ITEMS_INVALID'; end if;
  if (select count(*) from delivery_requests where branch_id = s.branch_id and status = 'pending') >= 40
     or (select count(*) from delivery_requests where phone = v_phone and status = 'pending') >= 3
     or (select count(*) from delivery_requests where phone = v_phone and created_at > now() - interval '1 hour') >= 6 then
    raise exception 'TOO_MANY_REQUESTS';
  end if;
  v_wh := default_warehouse(s.branch_id);
  for it in select * from jsonb_array_elements(p_items) loop
    v_qty := (it->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 or v_qty > 30 or v_qty <> trunc(v_qty) then raise exception 'ITEMS_INVALID'; end if;
    select * into pr from products where id = (it->>'product_id')::uuid and company_id = s.company_id and in_store and is_active and is_sellable and deleted_at is null;
    if not found or pr.sold_out or coalesce(portions_left(pr.id, s.branch_id), v_qty::int) < v_qty then raise exception 'PRODUCT_UNAVAILABLE'; end if;
    if pr.track_stock then
      select coalesce(qty, 0) into v_stock from stock_levels where warehouse_id = v_wh and product_id = pr.id;
      if coalesce(v_stock, 0) < v_qty then raise exception 'PRODUCT_UNAVAILABLE'; end if;
    end if;
    v_sub := v_sub + pr.unit_price * v_qty;
    v_clean := v_clean || jsonb_build_array(jsonb_build_object('product_id', pr.id, 'qty', v_qty, 'notes', null));
  end loop;
  -- Zona de entrega: obligatoria si el negocio tiene zonas activas
  if v_kind = 'delivery' and exists (select 1 from delivery_zones where branch_id = s.branch_id and is_active) then
    select * into z from delivery_zones where id = p_zone and branch_id = s.branch_id and is_active;
    if not found then raise exception 'ZONE_REQUIRED'; end if;
    v_fee := coalesce(delivery_zone_fee(z.id, v_sub), 0);
  end if;
  select id into v_id from delivery_requests where branch_id = s.branch_id and phone = v_phone and status = 'pending' and kind = v_kind
     and items = v_clean and created_at > now() - interval '3 minutes' order by created_at desc limit 1;
  if v_id is not null then return v_id; end if;
  insert into delivery_requests (org_id, branch_id, kind, zone_id, zone_name, items, customer_name, phone, address, reference, lat, lng, notes, pay_pref, subtotal, fee, eta_min)
  values (s.org_id, s.branch_id, v_kind, z.id, case when v_kind = 'pickup' then 'Recojo en tienda' else coalesce(z.name, case when org_service(s.org_id, 'room_service') then 'Servicio a la habitación' else 'Delivery' end) end, v_clean,
          left(trim(p_name), 60), v_phone,
          case when v_kind = 'pickup' then 'Recojo en tienda' else coalesce(nullif(left(trim(coalesce(p_address, '')), 200), ''), 'Ubicación en el mapa') end,
          nullif(left(trim(coalesce(p_reference, '')), 150), ''),
          case when p_lat between -90 and 90 then round(p_lat, 6) end, case when p_lng between -180 and 180 then round(p_lng, 6) end,
          nullif(left(trim(coalesce(p_notes, '')), 300), ''), case when p_pay = 'qr' then 'qr' else 'cash' end, round(v_sub, 2), round(v_fee, 2), z.eta_min)
  returning id into v_id;
  return v_id;
end $$;

revoke all on function public.public_store_pickup(text, jsonb, text, text, text, text, text, numeric, numeric, text, text, uuid) from public;
grant execute on function public.public_store_pickup(text, jsonb, text, text, text, text, text, numeric, numeric, text, text, uuid) to anon, authenticated;
