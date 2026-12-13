-- Precio por horario en cada zona de delivery: el administrador fija un envío distinto para una franja de horas
-- (por ejemplo de noche). Fuera de esa franja rige el envío normal de la zona. Gratis desde un monto sigue igual.
alter table public.delivery_zones
  add column hour_fee numeric(12,2),
  add column hour_from time,
  add column hour_to time,
  add constraint delivery_zones_hour_check check (
    (hour_fee is null and hour_from is null and hour_to is null)
    or (hour_fee >= 0 and hour_from is not null and hour_to is not null and hour_from <> hour_to));

-- Envío de una zona en este momento, con la hora de su sucursal; con el subtotal aplica "gratis desde"
create or replace function public.delivery_zone_fee(p_zone uuid, p_subtotal numeric default null::numeric) returns numeric
    language sql stable security definer
    set search_path to 'public'
    as $$
  select case
    when p_subtotal is not null and z.free_over is not null and p_subtotal >= z.free_over then 0
    when z.hour_fee is not null and (
           case when z.hour_from < z.hour_to
                then (now() at time zone b.timezone)::time >= z.hour_from and (now() at time zone b.timezone)::time < z.hour_to
                else (now() at time zone b.timezone)::time >= z.hour_from or (now() at time zone b.timezone)::time < z.hour_to end)
      then z.hour_fee
    else z.fee end
    from delivery_zones z join branches b on b.id = z.branch_id
   where z.id = p_zone;
$$;

revoke all on function public.delivery_zone_fee(uuid, numeric) from public, anon, authenticated;
grant execute on function public.delivery_zone_fee(uuid, numeric) to service_role;

create or replace function public.delivery_admin(p_branch uuid, p_enabled boolean default null::boolean, p_zone jsonb default null::jsonb, p_cash_mode text default null::text, p_cash_limit numeric default null::numeric) returns jsonb
    language plpgsql security definer
    set search_path to 'public'
    as $$
declare b branches%rowtype; v_id uuid; v_hfee numeric; v_hfrom time; v_hto time;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not is_branch_manager(p_branch) then raise exception 'PERM_DENIED'; end if;
  if not org_writable(b.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if p_enabled is not null then update branches set delivery_enabled = p_enabled where id = p_branch; end if;
  if p_cash_mode is not null then
    if p_cash_mode not in ('none','fee','full') then raise exception 'MODE_INVALID'; end if;
    update branches set delivery_cash_mode = p_cash_mode where id = p_branch;
  end if;
  -- límite de efectivo que puede llevar un repartidor (0 = sin límite)
  if p_cash_limit is not null then
    update branches set delivery_cash_limit = nullif(greatest(p_cash_limit, 0), 0) where id = p_branch;
  end if;
  if p_zone is not null then
    if coalesce(trim(p_zone->>'name'), '') = '' then raise exception 'Indique el nombre de la zona'; end if;
    -- Precio por horario (opcional): el envío, desde y hasta qué hora rige
    v_hfee := nullif(p_zone->>'hour_fee', '')::numeric;
    v_hfrom := nullif(p_zone->>'hour_from', '')::time;
    v_hto := nullif(p_zone->>'hour_to', '')::time;
    if v_hfee is null then v_hfrom := null; v_hto := null;
    elsif v_hfee < 0 or v_hfrom is null or v_hto is null or v_hfrom = v_hto then raise exception 'ZONE_HOURS_INVALID';
    end if;
    v_id := nullif(p_zone->>'id', '')::uuid;
    if v_id is null then
      insert into delivery_zones (org_id, branch_id, name, fee, free_over, eta_min, is_active, hour_fee, hour_from, hour_to)
      values (b.org_id, b.id, left(trim(p_zone->>'name'), 60), greatest(coalesce((p_zone->>'fee')::numeric, 0), 0),
              nullif((p_zone->>'free_over')::numeric, 0), least(greatest(coalesce((p_zone->>'eta_min')::int, 40), 5), 240),
              coalesce((p_zone->>'active')::boolean, true), v_hfee, v_hfrom, v_hto);
    else
      update delivery_zones set name = left(trim(p_zone->>'name'), 60), fee = greatest(coalesce((p_zone->>'fee')::numeric, 0), 0),
             free_over = nullif((p_zone->>'free_over')::numeric, 0), eta_min = least(greatest(coalesce((p_zone->>'eta_min')::int, 40), 5), 240),
             is_active = coalesce((p_zone->>'active')::boolean, true), hour_fee = v_hfee, hour_from = v_hfrom, hour_to = v_hto
       where id = v_id and branch_id = b.id;
    end if;
  end if;
  return jsonb_build_object(
    'enabled', (select delivery_enabled from branches where id = p_branch),
    'cash_mode', (select delivery_cash_mode from branches where id = p_branch),
    'cash_limit', (select delivery_cash_limit from branches where id = p_branch),
    'zones', coalesce((select jsonb_agg(jsonb_build_object('id', z.id, 'name', z.name, 'fee', z.fee, 'free_over', z.free_over,
                       'eta_min', z.eta_min, 'active', z.is_active, 'hour_fee', z.hour_fee,
                       'hour_from', to_char(z.hour_from, 'HH24:MI'), 'hour_to', to_char(z.hour_to, 'HH24:MI')) order by z.name)
                       from delivery_zones z where z.branch_id = p_branch), '[]'::jsonb));
end $$;

revoke all on function public.delivery_admin(uuid, boolean, jsonb, text, numeric) from public, anon;
grant execute on function public.delivery_admin(uuid, boolean, jsonb, text, numeric) to authenticated;
