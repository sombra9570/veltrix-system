
-- 8. Lista de espera, paquetes, tarjetas de regalo y consentimiento (opcionales)
create or replace function public.sl_waitlist_add(p_branch uuid, p_customer uuid, p_name text, p_phone text, p_product uuid, p_staff uuid,
  p_date date, p_from time, p_to time, p_note text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_cust uuid; v_id uuid;
begin
  b := _sl_need(p_branch, 'salon.waitlist');
  if p_date is null or p_date < branch_today(b.id) or p_date > branch_today(b.id) + 90 then raise exception 'SL_WAITLIST_DATE'; end if;
  if p_from is null or p_to is null or p_to <= p_from then raise exception 'SL_WAITLIST_TIME'; end if;
  if p_product is not null and not exists (select 1 from sl_services where product_id = p_product and company_id = b.company_id and deleted_at is null) then
    raise exception 'SL_SERVICE_NOT_FOUND';
  end if;
  if p_staff is not null and not _sl_staff_ok(b.id, p_staff) then raise exception 'SL_STAFF'; end if;
  v_cust := _sl_customer(b, p_customer, p_name, p_phone);
  insert into sl_waitlist (branch_id, customer_id, product_id, staff_id, wanted_on, from_time, to_time, note)
  values (b.id, v_cust, p_product, p_staff, p_date, p_from, p_to, nullif(left(trim(coalesce(p_note, '')), 200), ''))
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.sl_waitlist_add(uuid, uuid, text, text, uuid, uuid, date, time, time, text) from public, anon;
grant execute on function public.sl_waitlist_add(uuid, uuid, text, text, uuid, uuid, date, time, time, text) to authenticated;

create or replace function public.sl_waitlist_remove(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare w sl_waitlist%rowtype;
begin
  select * into w from sl_waitlist where id = p_id and status = 'waiting' for update;
  if not found then raise exception 'SL_WAITLIST_NOT_FOUND'; end if;
  perform _sl_need(w.branch_id, 'salon.waitlist');
  update sl_waitlist set status = 'left', updated_at = now() where id = w.id;
end $function$;
revoke all on function public.sl_waitlist_remove(uuid) from public, anon;
grant execute on function public.sl_waitlist_remove(uuid) to authenticated;

create or replace function public.sl_package_save(p_id uuid, p_branch uuid, p_name text, p_product uuid, p_sessions integer, p_price numeric, p_valid_days integer)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid := p_id; v_name text := nullif(left(trim(coalesce(p_name, '')), 60), '');
begin
  b := _sl_need(p_branch, 'salon.packages_setup');
  if v_name is null then raise exception 'SL_PACKAGE_NAME'; end if;
  if not exists (select 1 from sl_services where product_id = p_product and company_id = b.company_id and deleted_at is null) then raise exception 'SL_SERVICE_NOT_FOUND'; end if;
  if p_sessions is null or p_sessions < 2 or p_sessions > 100 then raise exception 'SL_PACKAGE_SESSIONS'; end if;
  if p_price is null or p_price <= 0 then raise exception 'Precio inválido'; end if;
  if p_valid_days is null or p_valid_days < 7 or p_valid_days > 730 then raise exception 'SL_PACKAGE_DAYS'; end if;
  if exists (select 1 from sl_packages where branch_id = b.id and deleted_at is null and lower(trim(name)) = lower(v_name) and id is distinct from p_id) then
    raise exception 'SL_PACKAGE_EXISTS';
  end if;
  if v_id is null then
    insert into sl_packages (branch_id, name, product_id, sessions, price, valid_days) values (b.id, v_name, p_product, p_sessions, round(p_price, 2), p_valid_days)
    returning id into v_id;
  else
    update sl_packages set name = v_name, product_id = p_product, sessions = p_sessions, price = round(p_price, 2), valid_days = p_valid_days
     where id = v_id and branch_id = b.id and deleted_at is null;
    if not found then raise exception 'SL_PACKAGE_NOT_FOUND'; end if;
  end if;
  return v_id;
end $function$;
revoke all on function public.sl_package_save(uuid, uuid, text, uuid, integer, numeric, integer) from public, anon;
grant execute on function public.sl_package_save(uuid, uuid, text, uuid, integer, numeric, integer) to authenticated;

create or replace function public.sl_package_remove(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare p sl_packages%rowtype;
begin
  select * into p from sl_packages where id = p_id and deleted_at is null for update;
  if not found then raise exception 'SL_PACKAGE_NOT_FOUND'; end if;
  perform _sl_need(p.branch_id, 'salon.packages_setup');
  update sl_packages set deleted_at = now() where id = p.id;   -- los paquetes vendidos siguen valiendo
end $function$;
revoke all on function public.sl_package_remove(uuid) from public, anon;
grant execute on function public.sl_package_remove(uuid) to authenticated;

-- Vender un paquete: queda una cuenta al contado para la caja; las sesiones se usan al cobrar cada cita, ya pagado
create or replace function public.sl_package_sell(p_package uuid, p_customer uuid, p_name text, p_phone text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare p sl_packages%rowtype; b branches%rowtype; v_cust uuid; v_order uuid; v_id uuid;
begin
  select * into p from sl_packages where id = p_package and deleted_at is null;
  if not found then raise exception 'SL_PACKAGE_NOT_FOUND'; end if;
  b := _sl_need(p.branch_id, 'salon.packages');
  v_cust := _sl_customer(b, p_customer, p_name, p_phone);
  v_order := _sl_order(b, v_cust, 'Paquete · ' || p.name, p.price);
  insert into sl_client_packages (branch_id, customer_id, package_id, product_id, sessions_total, sessions_left, unit_value, expires_on, order_id)
  values (b.id, v_cust, p.id, p.product_id, p.sessions, p.sessions, round(p.price / p.sessions, 2), branch_today(b.id) + p.valid_days, v_order)
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.sl_package_sell(uuid, uuid, text, text) from public, anon;
grant execute on function public.sl_package_sell(uuid, uuid, text, text) to authenticated;

-- Vender una tarjeta de regalo: su código sirve en cualquier sucursal de la empresa, ya pagada, hasta su vencimiento
create or replace function public.sl_gift_card_sell(p_branch uuid, p_amount numeric, p_customer uuid, p_name text, p_phone text, p_to_name text,
  p_valid_days integer default 365)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_cust uuid; v_code text; v_order uuid; v_id uuid;
begin
  b := _sl_need(p_branch, 'salon.gift_cards');
  if p_amount is null or p_amount <= 0 or p_amount > 100000 then raise exception 'Monto inválido'; end if;
  if p_valid_days is null or p_valid_days < 30 or p_valid_days > 730 then raise exception 'SL_GIFT_DAYS'; end if;
  v_cust := _sl_customer(b, p_customer, p_name, p_phone);
  loop
    v_code := 'GC' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8));
    exit when not exists (select 1 from sl_gift_cards where code = v_code);
  end loop;
  v_order := _sl_order(b, v_cust, 'Tarjeta de regalo · ' || v_code, p_amount);
  insert into sl_gift_cards (branch_id, code, amount, balance, to_name, buyer_id, order_id, expires_on)
  values (b.id, v_code, round(p_amount, 2), round(p_amount, 2), nullif(left(trim(coalesce(p_to_name, '')), 80), ''), v_cust, v_order,
          branch_today(b.id) + p_valid_days)
  returning id into v_id;
  return jsonb_build_object('id', v_id, 'code', v_code, 'order_id', v_order);
end $function$;
revoke all on function public.sl_gift_card_sell(uuid, numeric, uuid, text, text, text, integer) from public, anon;
grant execute on function public.sl_gift_card_sell(uuid, numeric, uuid, text, text, text, integer) to authenticated;

create or replace function public.sl_gift_card_check(p_branch uuid, p_code text)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; g sl_gift_cards%rowtype;
begin
  b := _sl_branch(p_branch);
  if not (has_perm('salon.checkout', b.id) or has_perm('salon.gift_cards', b.id)) then raise exception 'PERM_DENIED'; end if;
  select * into g from sl_gift_cards where code = upper(trim(coalesce(p_code, ''))) and company_id = b.company_id;
  if not found then raise exception 'SL_GIFT_NOT_FOUND'; end if;
  return jsonb_build_object('code', g.code, 'balance', g.balance, 'amount', g.amount, 'expires_on', g.expires_on, 'to_name', g.to_name,
                            'paid', _sl_balance(g.order_id) <= 0.004, 'expired', g.expires_on < branch_today(b.id));
end $function$;
revoke all on function public.sl_gift_card_check(uuid, text) from public, anon;
grant execute on function public.sl_gift_card_check(uuid, text) to authenticated;

create or replace function public.sl_consent_sign(p_branch uuid, p_customer uuid, p_signer text, p_health jsonb, p_health_note text, p_signature text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_text text; v_signer text := nullif(trim(coalesce(p_signer, '')), ''); v_health jsonb; v_id uuid;
begin
  b := _sl_need(p_branch, 'salon.consent');
  if not exists (select 1 from customers where id = p_customer and company_id = b.company_id and deleted_at is null and not is_walk_in) then
    raise exception 'Cliente inexistente';
  end if;
  v_text := (_sl_cfg(b.id)).consent_text;
  if v_text is null then raise exception 'SL_CONSENT_TEXT'; end if;
  if v_signer is null or length(v_signer) < 3 then raise exception 'SL_SIGNER'; end if;
  if p_signature is null or p_signature !~ '^data:image/png;base64,[A-Za-z0-9+/=]+$' or length(p_signature) not between 100 and 300000 then
    raise exception 'SL_SIGNATURE';
  end if;
  select coalesce(jsonb_object_agg(k, coalesce((p_health->>k)::boolean, false)), '{}'::jsonb) into v_health
    from unnest(array['q1', 'q2', 'q3', 'q4', 'q5', 'q6']) k;
  insert into sl_consents (branch_id, customer_id, signer_name, consent_text, health, health_flag, health_note, signature)
  values (b.id, p_customer, left(v_signer, 120), v_text, v_health, exists (select 1 from jsonb_each_text(v_health) e where e.value = 'true'),
          nullif(left(trim(coalesce(p_health_note, '')), 500), ''), p_signature)
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.sl_consent_sign(uuid, uuid, text, jsonb, text, text) from public, anon;
grant execute on function public.sl_consent_sign(uuid, uuid, text, jsonb, text, text) to authenticated;

create or replace function public.sl_consent_get(p_branch uuid, p_customer uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _sl_need(p_branch, 'salon.consent');
  return (select jsonb_build_object('id', k.id, 'signer', k.signer_name, 'text', k.consent_text, 'health', k.health, 'health_flag', k.health_flag,
                                    'health_note', k.health_note, 'signature', k.signature, 'signed_at', k.signed_at,
                                    'customer', c.name, 'doc', c.tax_id, 'company', co.legal_name)
            from sl_consents k join customers c on c.id = k.customer_id join companies co on co.id = k.company_id
           where k.customer_id = p_customer and k.company_id = b.company_id order by k.signed_at desc limit 1);
end $function$;
revoke all on function public.sl_consent_get(uuid, uuid) from public, anon;
grant execute on function public.sl_consent_get(uuid, uuid) to authenticated;

-- 9. Ficha del cliente: preferencias y alergias, fórmulas de color y fotos de antes y después
create or replace function public.sl_note_save(p_branch uuid, p_customer uuid, p_preferences text, p_allergies text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _sl_need(p_branch, 'salon.client_notes');
  if not exists (select 1 from customers where id = p_customer and company_id = b.company_id and deleted_at is null and not is_walk_in) then
    raise exception 'Cliente inexistente';
  end if;
  insert into sl_client_notes (customer_id, branch_id, preferences, allergies, updated_by, updated_at)
  values (p_customer, b.id, nullif(left(trim(coalesce(p_preferences, '')), 500), ''), nullif(left(trim(coalesce(p_allergies, '')), 300), ''), auth.uid(), now())
  on conflict (customer_id) do update set preferences = excluded.preferences, allergies = excluded.allergies, branch_id = excluded.branch_id,
         updated_by = auth.uid(), updated_at = now();
end $function$;
revoke all on function public.sl_note_save(uuid, uuid, text, text) from public, anon;
grant execute on function public.sl_note_save(uuid, uuid, text, text) to authenticated;

create or replace function public.sl_formula_add(p_branch uuid, p_customer uuid, p_appointment uuid, p_formula text, p_note text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid;
begin
  b := _sl_need(p_branch, 'salon.formulas');
  if not exists (select 1 from customers where id = p_customer and company_id = b.company_id and deleted_at is null and not is_walk_in) then
    raise exception 'Cliente inexistente';
  end if;
  if coalesce(trim(p_formula), '') = '' then raise exception 'SL_FORMULA'; end if;
  if p_appointment is not null and not exists (select 1 from sl_appointments where id = p_appointment and customer_id = p_customer and branch_id = b.id) then
    raise exception 'SL_NOT_FOUND';
  end if;
  insert into sl_formulas (branch_id, customer_id, appointment_id, staff_id, formula, note)
  values (b.id, p_customer, p_appointment, auth.uid(), left(trim(p_formula), 500), nullif(left(trim(coalesce(p_note, '')), 300), ''))
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.sl_formula_add(uuid, uuid, uuid, text, text) from public, anon;
grant execute on function public.sl_formula_add(uuid, uuid, uuid, text, text) to authenticated;

create or replace function public.sl_formula_remove(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare f sl_formulas%rowtype;
begin
  select * into f from sl_formulas where id = p_id for update;
  if not found then raise exception 'SL_FORMULA_NOT_FOUND'; end if;
  perform _sl_need(f.branch_id, 'salon.formulas');
  if f.created_at < now() - interval '1 day' then raise exception 'SL_FORMULA_LOCKED'; end if;   -- el historial no se borra
  delete from sl_formulas where id = f.id;
end $function$;
revoke all on function public.sl_formula_remove(uuid) from public, anon;
grant execute on function public.sl_formula_remove(uuid) to authenticated;

-- La foto ya se subió a los archivos del cliente (ruta <org>/<cliente>/salon-…): aquí queda registrada
create or replace function public.sl_photo_add(p_branch uuid, p_customer uuid, p_appointment uuid, p_kind text, p_path text)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid;
begin
  b := _sl_need(p_branch, 'salon.photos');
  if not exists (select 1 from customers where id = p_customer and company_id = b.company_id and deleted_at is null and not is_walk_in) then
    raise exception 'Cliente inexistente';
  end if;
  if p_kind not in ('before', 'after') then raise exception 'err.invalidData'; end if;
  if p_path is null or split_part(p_path, '/', 1) <> b.org_id::text or split_part(p_path, '/', 2) <> p_customer::text
     or split_part(p_path, '/', 3) not like 'salon-%' or length(p_path) > 300 then
    raise exception 'SL_PHOTO_PATH';
  end if;
  if p_appointment is not null and not exists (select 1 from sl_appointments where id = p_appointment and customer_id = p_customer and branch_id = b.id) then
    raise exception 'SL_NOT_FOUND';
  end if;
  insert into sl_photos (branch_id, customer_id, appointment_id, kind, path) values (b.id, p_customer, p_appointment, p_kind, p_path)
  returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.sl_photo_add(uuid, uuid, uuid, text, text) from public, anon;
grant execute on function public.sl_photo_add(uuid, uuid, uuid, text, text) to authenticated;

-- Quita la foto de la ficha y devuelve su ruta para borrar el archivo
create or replace function public.sl_photo_remove(p_id uuid)
 returns text
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare p sl_photos%rowtype;
begin
  select * into p from sl_photos where id = p_id for update;
  if not found then raise exception 'SL_PHOTO_NOT_FOUND'; end if;
  perform _sl_need(p.branch_id, 'salon.photos');
  delete from sl_photos where id = p.id;
  return p.path;
end $function$;
revoke all on function public.sl_photo_remove(uuid) from public, anon;
grant execute on function public.sl_photo_remove(uuid) to authenticated;

-- 10. Comisiones: cuánto ganó cada profesional (servicios, productos y propinas) y lo que ya se le pagó
create or replace function public.sl_commissions_get(p_branch uuid, p_from date, p_to date)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_mine boolean;
begin
  b := _sl_need(p_branch, 'salon.commissions');
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'Rango de fechas inválido'; end if;
  v_mine := _sl_staff_only(b.id);
  return jsonb_build_object(
    'staff', coalesce((select jsonb_agg(jsonb_build_object('staff_id', x.staff_id, 'name', p.full_name, 'services', x.services, 'products', x.products,
                                     'tips', x.tips, 'total', x.services + x.products + x.tips,
                                     'paid', coalesce((select sum(po.amount) from sl_commission_payouts po where po.branch_id = b.id and po.user_id = x.staff_id
                                                        and po.period_from >= p_from and po.period_to <= p_to), 0)) order by p.full_name)
                         from (select staff_id, sum(amount) filter (where kind = 'service') services, coalesce(sum(amount) filter (where kind = 'product'), 0) products,
                                      coalesce(sum(amount) filter (where kind = 'tip'), 0) tips
                                 from sl_commissions where branch_id = b.id and earned_on between p_from and p_to and (not v_mine or staff_id = auth.uid())
                                group by staff_id) x
                         join profiles p on p.id = x.staff_id), '[]'::jsonb),
    'rows', coalesce((select jsonb_agg(jsonb_build_object('date', r.earned_on, 'staff', p.full_name, 'kind', r.kind, 'description', r.description,
                                    'client', (select c.name from sl_appointments a join customers c on c.id = a.customer_id where a.id = r.appointment_id),
                                    'base', r.base, 'pct', r.pct, 'amount', r.amount) order by r.earned_on desc, r.created_at desc)
                        from (select * from sl_commissions where branch_id = b.id and earned_on between p_from and p_to and (not v_mine or staff_id = auth.uid())
                               order by earned_on desc, created_at desc limit 500) r
                        join profiles p on p.id = r.staff_id), '[]'::jsonb),
    'can_pay', has_perm('salon.pay_commission', b.id));
end $function$;
revoke all on function public.sl_commissions_get(uuid, date, date) from public, anon;
grant execute on function public.sl_commissions_get(uuid, date, date) to authenticated;

-- Pagar comisiones: desde la caja es un gasto del turno abierto de quien paga
create or replace function public.sl_pay_commission(p_branch uuid, p_user uuid, p_from date, p_to date, p_amount numeric, p_from_cash boolean)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_id uuid; v_mov uuid; v_name text;
begin
  b := _sl_need(p_branch, 'salon.pay_commission');
  if not _sl_staff_ok(b.id, p_user) then raise exception 'SL_STAFF'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Monto inválido'; end if;
  if p_from is null or p_to is null or p_to < p_from then raise exception 'Rango de fechas inválido'; end if;
  select full_name into v_name from profiles where id = p_user;
  if coalesce(p_from_cash, false) then
    v_mov := add_cash_movement('expense', p_amount, format('Comisión de belleza · %s · %s a %s', v_name, p_from, p_to));
  end if;
  insert into sl_commission_payouts (branch_id, user_id, period_from, period_to, amount, cash_movement_id)
  values (b.id, p_user, p_from, p_to, round(p_amount, 2), v_mov) returning id into v_id;
  return v_id;
end $function$;
revoke all on function public.sl_pay_commission(uuid, uuid, date, date, numeric, boolean) from public, anon;
grant execute on function public.sl_pay_commission(uuid, uuid, date, date, numeric, boolean) to authenticated;

-- 11. Avisos con WhatsApp: citas de mañana, quienes no vinieron, aviso para volver, clientes que no vuelven y lista de espera
create or replace function public.sl_alerts(p_branch uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_today date; v_tz text; v_all boolean; c sl_settings%rowtype; v_wait boolean;
begin
  b := _sl_need(p_branch, 'salon.alerts');
  v_today := branch_today(b.id); v_tz := _sl_tz(b.id); v_all := _sl_all(b.id); c := _sl_cfg(b.id);
  v_wait := has_perm('salon.waitlist', b.id);
  return coalesce((select jsonb_agg(x order by x->>'sort', x->>'date', x->>'name') from (
    -- Citas de mañana para confirmar
    select jsonb_build_object('kind', 'tomorrow', 'sort', '1', 'customer_id', a.customer_id, 'appointment_id', a.id, 'name', cu.name, 'phone', cu.phone,
             'date', (a.starts_at at time zone v_tz)::date, 'time', to_char(a.starts_at at time zone v_tz, 'HH24:MI'),
             'detail', (select string_agg(p.name, ', ' order by i.sort) from sl_items i join products p on p.id = i.product_id where i.appointment_id = a.id)) x
      from sl_appointments a join customers cu on cu.id = a.customer_id
     where a.branch_id = b.id and a.status = 'booked' and (a.starts_at at time zone v_tz)::date = v_today + 1
       and (v_all or exists (select 1 from sl_items i where i.appointment_id = a.id and i.staff_id = auth.uid()))
       and not exists (select 1 from sl_contacts k where k.appointment_id = a.id and k.kind = 'tomorrow')
    union all
    -- No vinieron (y no volvieron a agendar)
    select jsonb_build_object('kind', 'no_show', 'sort', '2', 'customer_id', a.customer_id, 'appointment_id', a.id, 'name', cu.name, 'phone', cu.phone,
             'date', (a.starts_at at time zone v_tz)::date, 'time', to_char(a.starts_at at time zone v_tz, 'HH24:MI'),
             'detail', (select string_agg(p.name, ', ' order by i.sort) from sl_items i join products p on p.id = i.product_id where i.appointment_id = a.id))
      from sl_appointments a join customers cu on cu.id = a.customer_id
     where a.branch_id = b.id and a.status = 'no_show' and (a.starts_at at time zone v_tz)::date >= v_today - 14
       and (v_all or exists (select 1 from sl_items i where i.appointment_id = a.id and i.staff_id = auth.uid()))
       and not exists (select 1 from sl_appointments f where f.customer_id = a.customer_id and f.status = 'booked' and f.starts_at > now())
       and not exists (select 1 from sl_contacts k where k.appointment_id = a.id and k.kind = 'no_show')
    union all
    -- Ya le toca volver según el servicio que se hizo
    select jsonb_build_object('kind', 'rebook', 'sort', '3', 'customer_id', r.customer_id, 'name', cu.name, 'phone', cu.phone,
             'date', r.last_day, 'detail', r.service)
      from (select distinct on (a.customer_id) a.customer_id, (i.starts_at at time zone v_tz)::date last_day, p.name service, s.rebook_days, i.staff_id
              from sl_items i join sl_appointments a on a.id = i.appointment_id join sl_services s on s.product_id = i.product_id
              join products p on p.id = i.product_id
             where a.branch_id = b.id and a.status = 'done' and s.rebook_days is not null
             order by a.customer_id, i.starts_at desc) r
      join customers cu on cu.id = r.customer_id
     where r.last_day + r.rebook_days <= v_today and r.last_day + r.rebook_days > v_today - 60
       and (v_all or r.staff_id = auth.uid())
       and not exists (select 1 from sl_appointments f where f.customer_id = r.customer_id and f.status in ('booked', 'arrived') and f.starts_at > now() - interval '12 hours')
       and not exists (select 1 from sl_appointments f where f.customer_id = r.customer_id and f.status = 'done' and (f.starts_at at time zone v_tz)::date > r.last_day)
       and not exists (select 1 from sl_contacts k where k.customer_id = r.customer_id and k.kind = 'rebook' and k.created_at > now() - interval '14 days')
    union all
    -- Clientes que dejaron de venir
    select jsonb_build_object('kind', 'inactive', 'sort', '4', 'customer_id', v.customer_id, 'name', cu.name, 'phone', cu.phone, 'date', v.last_day)
      from (select a.customer_id, max((a.starts_at at time zone v_tz)::date) last_day,
                   (array_agg(i.staff_id order by a.starts_at desc))[1] staff_id
              from sl_appointments a join sl_items i on i.appointment_id = a.id
             where a.branch_id = b.id and a.status = 'done' group by a.customer_id) v
      join customers cu on cu.id = v.customer_id
     where v.last_day <= v_today - c.inactive_days and v.last_day > v_today - 365
       and (v_all or v.staff_id = auth.uid())
       and not exists (select 1 from sl_appointments f where f.customer_id = v.customer_id and f.status in ('booked', 'arrived') and f.starts_at > now() - interval '12 hours')
       and not exists (select 1 from sl_contacts k where k.customer_id = v.customer_id and k.kind in ('inactive', 'rebook') and k.created_at > now() - interval '30 days')
    union all
    -- Lista de espera: se liberó un horario que le sirve
    select jsonb_build_object('kind', 'waitlist', 'sort', '0', 'customer_id', w.customer_id, 'waitlist_id', w.id, 'name', cu.name, 'phone', cu.phone,
             'date', w.wanted_on, 'time', to_char(w.from_time, 'HH24:MI') || '–' || to_char(w.to_time, 'HH24:MI'),
             'detail', (select name from products where id = w.product_id))
      from sl_waitlist w join customers cu on cu.id = w.customer_id
     where v_wait and w.branch_id = b.id and w.status = 'waiting' and w.wanted_on >= v_today
       and (v_all or w.staff_id = auth.uid())
       and exists (select 1 from sl_appointments a join sl_items i on i.appointment_id = a.id
                    where a.branch_id = b.id and a.status = 'cancelled' and a.cancelled_at >= w.created_at
                      and (i.starts_at at time zone v_tz)::date = w.wanted_on
                      and (i.starts_at at time zone v_tz)::time < w.to_time and (i.ends_at at time zone v_tz)::time > w.from_time
                      and (w.staff_id is null or i.staff_id = w.staff_id))
       and not exists (select 1 from sl_contacts k where k.customer_id = w.customer_id and k.kind = 'waitlist' and k.created_at > w.created_at)
    limit 500) t), '[]'::jsonb);
end $function$;
revoke all on function public.sl_alerts(uuid) from public, anon;
grant execute on function public.sl_alerts(uuid) to authenticated;

create or replace function public.sl_alert_done(p_branch uuid, p_kind text, p_customer uuid, p_appointment uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _sl_need(p_branch, 'salon.alerts');
  if p_kind not in ('tomorrow', 'no_show', 'rebook', 'inactive', 'waitlist') then raise exception 'err.invalidData'; end if;
  if not exists (select 1 from customers where id = p_customer and company_id = b.company_id) then raise exception 'Cliente inexistente'; end if;
  if p_appointment is not null and not exists (select 1 from sl_appointments where id = p_appointment and branch_id = b.id and customer_id = p_customer) then
    raise exception 'SL_NOT_FOUND';
  end if;
  insert into sl_contacts (branch_id, customer_id, appointment_id, kind) values (b.id, p_customer, p_appointment, p_kind);
end $function$;
revoke all on function public.sl_alert_done(uuid, text, uuid, uuid) from public, anon;
grant execute on function public.sl_alert_done(uuid, text, uuid, uuid) to authenticated;

-- 12. Lecturas para las pantallas
create or replace function public.sl_branches()
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'company', c.legal_name, 'today', branch_today(b.id),
                                               'currency', c.base_currency, 'timezone', coalesce(b.timezone, 'UTC'), 'me', auth.uid(),
                                               'all', _sl_all(b.id), 'staff_only', _sl_staff_only(b.id),
                                               'perms', _sl_perms(b.id)) order by c.legal_name, b.code), '[]'::jsonb)
    from branches b join companies c on c.id = b.company_id
   where b.deleted_at is null and b.is_active and c.deleted_at is null
     and 'salon' = any(company_modules(b.company_id))
     and _sl_see(b.id);
$function$;
revoke all on function public.sl_branches() from public, anon;
grant execute on function public.sl_branches() to authenticated;

create or replace function public.sl_setup(p_branch uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; c sl_settings%rowtype; v_today date;
begin
  b := _sl_branch(p_branch);
  if not _sl_see(b.id) then raise exception 'PERM_DENIED'; end if;
  c := _sl_cfg(b.id); v_today := branch_today(b.id);
  return jsonb_build_object(
    'settings', jsonb_build_object('slot_minutes', c.slot_minutes, 'product_commission_pct', c.product_commission_pct, 'inactive_days', c.inactive_days,
                                   'cancel_hours', c.cancel_hours, 'deposit_pct', c.deposit_pct, 'consent_text', c.consent_text),
    'services', coalesce((select jsonb_agg(jsonb_build_object('id', s.product_id, 'name', p.name, 'price', p.unit_price, 'duration', s.duration_min,
                                  'processing_start', s.processing_start_min, 'processing', s.processing_min, 'commission_pct', s.commission_pct,
                                  'rebook_days', s.rebook_days, 'resource_kind', s.resource_kind, 'deposit', s.deposit, 'consent', s.consent_required,
                                  'staff', coalesce((select jsonb_agg(jsonb_build_object('user_id', ss.user_id, 'commission_pct', ss.commission_pct))
                                                       from sl_service_staff ss where ss.product_id = s.product_id and ss.branch_id = b.id), '[]'::jsonb),
                                  'consumption', case when has_perm('salon.consumption', b.id) then
                                      coalesce((select jsonb_agg(jsonb_build_object('product_id', r.ingredient_id, 'name', ip.name, 'qty', r.qty, 'unit', ip.unit))
                                                  from recipes r join products ip on ip.id = r.ingredient_id where r.product_id = s.product_id), '[]'::jsonb) end)
                                order by p.name)
                           from sl_services s join products p on p.id = s.product_id
                          where s.company_id = b.company_id and s.deleted_at is null), '[]'::jsonb),
    'resources', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'name', r.name, 'kind', r.kind) order by r.kind, r.name)
                            from sl_resources r where r.branch_id = b.id and r.deleted_at is null), '[]'::jsonb),
    'staff', coalesce((select jsonb_agg(jsonb_build_object('id', u.user_id, 'name', p.full_name, 'role', u.role,
                               'hours', coalesce((select jsonb_agg(jsonb_build_object('weekday', h.weekday, 'start', to_char(h.start_time, 'HH24:MI'),
                                                                                      'end', to_char(h.end_time, 'HH24:MI')) order by h.weekday, h.start_time)
                                                    from sl_hours h where h.branch_id = b.id and h.user_id = u.user_id), '[]'::jsonb),
                               'time_off', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'from', t.starts_at, 'to', t.ends_at, 'note', t.note) order by t.starts_at)
                                                       from sl_time_off t where t.branch_id = b.id and t.user_id = u.user_id and t.ends_at > now()), '[]'::jsonb))
                             order by p.full_name)
                        from (select distinct on (m.user_id) m.user_id, m.role::text as role from memberships m
                               where m.org_id = b.org_id and m.is_active and m.deleted_at is null and (m.branch_id = b.id or m.branch_id is null)
                                 and m.role::text in ('professional', 'supervisor', 'manager', 'owner')
                               order by m.user_id, (m.role::text = 'professional') desc) u
                        join profiles p on p.id = u.user_id), '[]'::jsonb),
    'packages', coalesce((select jsonb_agg(jsonb_build_object('id', k.id, 'name', k.name, 'product_id', k.product_id, 'service', p.name,
                                  'sessions', k.sessions, 'price', k.price, 'valid_days', k.valid_days) order by k.name)
                           from sl_packages k join products p on p.id = k.product_id where k.branch_id = b.id and k.deleted_at is null), '[]'::jsonb),
    'products', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'price', p.unit_price, 'unit', p.unit, 'type', p.product_type) order by p.name)
                           from products p where p.company_id = b.company_id and p.deleted_at is null and p.is_active and p.product_type in ('good', 'ingredient', 'combo')), '[]'::jsonb),
    'perms', _sl_perms(b.id));
end $function$;
revoke all on function public.sl_setup(uuid) from public, anon;
grant execute on function public.sl_setup(uuid) to authenticated;

-- Agenda de un día: citas con sus servicios, horarios y ausencias de cada profesional y la lista de espera
create or replace function public.sl_day(p_branch uuid, p_date date)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_tz text; v_all boolean; v_from timestamptz; v_to timestamptz;
begin
  b := _sl_branch(p_branch);
  if not _sl_see(b.id) then raise exception 'PERM_DENIED'; end if;
  if p_date is null then raise exception 'err.invalidData'; end if;
  v_tz := _sl_tz(b.id); v_all := _sl_all(b.id);
  v_from := p_date::timestamp at time zone v_tz; v_to := (p_date + 1)::timestamp at time zone v_tz;
  return jsonb_build_object(
    'date', p_date,
    'appointments', coalesce((select jsonb_agg(jsonb_build_object(
          'id', a.id, 'status', a.status, 'starts_at', a.starts_at, 'ends_at', a.ends_at, 'note', a.note,
          'customer_id', a.customer_id, 'customer', cu.name, 'phone', cu.phone, 'late_cancel', a.late_cancel,
          'allergies', (select n.allergies from sl_client_notes n where n.customer_id = a.customer_id),
          'deposit', _sl_deposit_total(a.id),
          'needs_consent', exists (select 1 from sl_items i join sl_services s on s.product_id = i.product_id where i.appointment_id = a.id and s.consent_required)
                           and not _sl_has_consent(a.customer_id),
          'order_id', a.order_id, 'balance', case when a.order_id is not null then _sl_balance(a.order_id) end,
          'items', (select jsonb_agg(jsonb_build_object('id', i.id, 'product_id', i.product_id, 'service', p.name, 'staff_id', i.staff_id,
                                     'staff', pr.full_name, 'resource', (select r.name from sl_resources r where r.id = i.resource_id),
                                     'starts_at', i.starts_at, 'ends_at', i.ends_at, 'proc_from', i.proc_from, 'proc_to', i.proc_to, 'price', i.price)
                                   order by i.sort, i.starts_at)
                      from sl_items i join products p on p.id = i.product_id join profiles pr on pr.id = i.staff_id where i.appointment_id = a.id))
        order by a.starts_at)
      from sl_appointments a join customers cu on cu.id = a.customer_id
     where a.branch_id = b.id and a.starts_at < v_to and a.ends_at > v_from
       and (v_all or exists (select 1 from sl_items i where i.appointment_id = a.id and i.staff_id = auth.uid()))), '[]'::jsonb),
    'hours', coalesce((select jsonb_agg(jsonb_build_object('user_id', h.user_id, 'start', to_char(h.start_time, 'HH24:MI'), 'end', to_char(h.end_time, 'HH24:MI'))
                                        order by h.user_id, h.start_time)
                         from sl_hours h where h.branch_id = b.id and h.weekday = extract(isodow from p_date)::smallint
                          and (v_all or h.user_id = auth.uid())), '[]'::jsonb),
    'time_off', coalesce((select jsonb_agg(jsonb_build_object('user_id', t.user_id, 'from', t.starts_at, 'to', t.ends_at, 'note', t.note))
                            from sl_time_off t where t.branch_id = b.id and t.starts_at < v_to and t.ends_at > v_from
                             and (v_all or t.user_id = auth.uid())), '[]'::jsonb),
    'waitlist', case when has_perm('salon.waitlist', b.id) then
        coalesce((select jsonb_agg(jsonb_build_object('id', w.id, 'customer_id', w.customer_id, 'customer', cu.name, 'phone', cu.phone,
                                     'service', (select name from products where id = w.product_id), 'product_id', w.product_id,
                                     'staff_id', w.staff_id, 'from', to_char(w.from_time, 'HH24:MI'), 'to', to_char(w.to_time, 'HH24:MI'), 'note', w.note)
                                   order by w.from_time, w.created_at)
                    from sl_waitlist w join customers cu on cu.id = w.customer_id
                   where w.branch_id = b.id and w.wanted_on = p_date and w.status = 'waiting' and (v_all or w.staff_id = auth.uid())), '[]'::jsonb) end);
end $function$;
revoke all on function public.sl_day(uuid, date) from public, anon;
grant execute on function public.sl_day(uuid, date) to authenticated;

-- Horarios libres de un día para un servicio: con un profesional, o con cualquiera que lo haga (el primero libre)
create or replace function public.sl_slots(p_branch uuid, p_product uuid, p_staff uuid, p_date date)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; s sl_services%rowtype; c sl_settings%rowtype; v_tz text; v_all boolean; t timestamptz; v_end timestamptz;
        u uuid; v_res uuid; v_pf timestamptz; v_pt timestamptz; v_out jsonb := '[]'::jsonb; v_staff uuid[];
begin
  b := _sl_need(p_branch, 'salon.book');
  select * into s from sl_services where product_id = p_product and company_id = b.company_id and deleted_at is null;
  if not found then raise exception 'SL_SERVICE_NOT_FOUND'; end if;
  c := _sl_cfg(b.id); v_tz := _sl_tz(b.id); v_all := _sl_all(b.id);
  if p_date is null or p_date < branch_today(b.id) or p_date > branch_today(b.id) + 366 then raise exception 'SL_START'; end if;
  v_staff := array(select m.user_id from (select distinct user_id from memberships where org_id = b.org_id and is_active and deleted_at is null
                                            and (branch_id = b.id or branch_id is null) and role::text in ('professional', 'supervisor', 'manager', 'owner')) m
                    where (p_staff is null or m.user_id = p_staff) and (v_all or m.user_id = auth.uid())
                      and (not exists (select 1 from sl_service_staff ss where ss.product_id = s.product_id and ss.branch_id = b.id)
                           or exists (select 1 from sl_service_staff ss where ss.product_id = s.product_id and ss.branch_id = b.id and ss.user_id = m.user_id))
                      and exists (select 1 from sl_hours h where h.branch_id = b.id and h.user_id = m.user_id));
  t := p_date::timestamp at time zone v_tz;
  v_end := (p_date + 1)::timestamp at time zone v_tz;
  while t < v_end loop
    if t >= now() then
      foreach u in array v_staff loop
        v_pf := case when s.processing_start_min is not null then t + make_interval(mins => s.processing_start_min) end;
        v_pt := case when s.processing_start_min is not null then v_pf + make_interval(mins => s.processing_min) end;
        v_res := case when s.resource_kind is not null then _sl_free_resource(b.id, s.resource_kind, t, t + make_interval(mins => s.duration_min), null) end;
        if (s.resource_kind is null or v_res is not null)
           and _sl_item_problem(b.id, u, v_res, t, t + make_interval(mins => s.duration_min), v_pf, v_pt, null) is null then
          v_out := v_out || jsonb_build_object('starts_at', t, 'time', to_char(t at time zone v_tz, 'HH24:MI'), 'staff_id', u);
          exit;
        end if;
      end loop;
    end if;
    t := t + make_interval(mins => c.slot_minutes);
  end loop;
  return v_out;
end $function$;
revoke all on function public.sl_slots(uuid, uuid, uuid, date) from public, anon;
grant execute on function public.sl_slots(uuid, uuid, uuid, date) to authenticated;

create or replace function public.sl_clients(p_branch uuid, p_q text)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_q text := nullif(trim(coalesce(p_q, '')), ''); v_tz text;
begin
  b := _sl_branch(p_branch);
  if not _sl_see(b.id) then raise exception 'PERM_DENIED'; end if;
  if v_q is null or length(v_q) < 2 then return '[]'::jsonb; end if;
  v_tz := _sl_tz(b.id);
  return coalesce((select jsonb_agg(x order by x->>'name') from (
    select jsonb_build_object('id', c.id, 'name', c.name, 'phone', c.phone,
             'last_visit', (select max((a.starts_at at time zone v_tz)::date) from sl_appointments a where a.customer_id = c.id and a.status = 'done'),
             'next', (select min(a.starts_at) from sl_appointments a where a.customer_id = c.id and a.status = 'booked' and a.starts_at > now())) x
      from customers c
     where c.company_id = b.company_id and c.deleted_at is null and not c.is_walk_in
       and (c.name ilike '%' || v_q || '%' or c.phone ilike '%' || v_q || '%' or phone_key(c.phone) = phone_key(v_q))
     limit 30) s), '[]'::jsonb);
end $function$;
revoke all on function public.sl_clients(uuid, text) from public, anon;
grant execute on function public.sl_clients(uuid, text) to authenticated;

-- Ficha del cliente: historial, preferencias, alergias, fórmulas, fotos, paquetes y consentimiento (cada parte con su permiso)
create or replace function public.sl_client(p_branch uuid, p_customer uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; cu customers%rowtype; v_all boolean;
begin
  b := _sl_branch(p_branch);
  if not _sl_see(b.id) then raise exception 'PERM_DENIED'; end if;
  select * into cu from customers where id = p_customer and company_id = b.company_id and deleted_at is null;
  if not found then raise exception 'Cliente inexistente'; end if;
  v_all := _sl_all(b.id);
  return jsonb_build_object(
    'customer', jsonb_build_object('id', cu.id, 'name', cu.name, 'phone', cu.phone, 'doc', cu.tax_id),
    'notes', case when has_perm('salon.client_notes', b.id) then
               (select jsonb_build_object('preferences', n.preferences, 'allergies', n.allergies, 'updated_at', n.updated_at) from sl_client_notes n where n.customer_id = cu.id) end,
    'history', coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'starts_at', a.starts_at, 'status', a.status, 'late_cancel', a.late_cancel,
                                 'services', (select string_agg(p.name || ' · ' || pr.full_name, ', ' order by i.sort)
                                                from sl_items i join products p on p.id = i.product_id join profiles pr on pr.id = i.staff_id where i.appointment_id = a.id),
                                 'total', (select o.total_amount from orders o where o.id = a.order_id)) order by a.starts_at desc)
                          from (select * from sl_appointments where customer_id = cu.id and company_id = b.company_id
                                  and (v_all or exists (select 1 from sl_items i where i.appointment_id = sl_appointments.id and i.staff_id = auth.uid()))
                                order by starts_at desc limit 50) a), '[]'::jsonb),
    'formulas', case when has_perm('salon.formulas', b.id) then
                  coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'formula', f.formula, 'note', f.note, 'staff', (select full_name from profiles where id = f.staff_id),
                                              'created_at', f.created_at, 'removable', f.created_at > now() - interval '1 day') order by f.created_at desc)
                              from sl_formulas f where f.customer_id = cu.id and f.company_id = b.company_id), '[]'::jsonb) end,
    'photos', case when has_perm('salon.photos', b.id) then
                coalesce((select jsonb_agg(jsonb_build_object('id', ph.id, 'kind', ph.kind, 'path', ph.path, 'appointment_id', ph.appointment_id,
                                            'created_at', ph.created_at) order by ph.created_at desc)
                            from sl_photos ph where ph.customer_id = cu.id and ph.company_id = b.company_id), '[]'::jsonb) end,
    'packages', coalesce((select jsonb_agg(jsonb_build_object('id', k.id, 'name', pk.name, 'product_id', k.product_id, 'service', p.name,
                                  'sessions_left', k.sessions_left, 'sessions_total', k.sessions_total, 'expires_on', k.expires_on,
                                  'order_id', k.order_id, 'balance', _sl_balance(k.order_id)) order by k.expires_on)
                           from sl_client_packages k join sl_packages pk on pk.id = k.package_id join products p on p.id = k.product_id
                          where k.customer_id = cu.id and k.company_id = b.company_id and k.sessions_left > 0 and k.expires_on >= branch_today(b.id)), '[]'::jsonb),
    'consent', (select jsonb_build_object('signed_at', k.signed_at, 'signer', k.signer_name,
                                          'health_flag', case when has_perm('salon.consent', b.id) then k.health_flag end)
                  from sl_consents k where k.customer_id = cu.id and k.company_id = b.company_id order by k.signed_at desc limit 1),
    'org_id', b.org_id,
    'perms', _sl_perms(b.id));
end $function$;
revoke all on function public.sl_client(uuid, uuid) from public, anon;
grant execute on function public.sl_client(uuid, uuid) to authenticated;

create or replace function public.sl_gift_cards_list(p_branch uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  b := _sl_need(p_branch, 'salon.gift_cards');
  return coalesce((select jsonb_agg(jsonb_build_object('id', g.id, 'code', g.code, 'amount', g.amount, 'balance', g.balance, 'to_name', g.to_name,
                                   'buyer', c.name, 'expires_on', g.expires_on, 'order_id', g.order_id, 'balance_due', _sl_balance(g.order_id), 'created_at', g.created_at)
                                 order by g.created_at desc)
                    from (select * from sl_gift_cards where company_id = b.company_id order by created_at desc limit 200) g
                    join customers c on c.id = g.buyer_id), '[]'::jsonb);
end $function$;
revoke all on function public.sl_gift_cards_list(uuid) from public, anon;
grant execute on function public.sl_gift_cards_list(uuid) to authenticated;

-- 13. Informe: citas, ventas, ausencias, clientes que vuelven, servicios más pedidos y ocupación de cada profesional
create or replace function public.sl_report(p_branch uuid, p_from date, p_to date)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare b branches%rowtype; v_tz text; v_f timestamptz; v_t timestamptz;
begin
  b := _sl_need(p_branch, 'salon.reports');
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'Rango de fechas inválido'; end if;
  v_tz := _sl_tz(b.id);
  v_f := p_from::timestamp at time zone v_tz; v_t := (p_to + 1)::timestamp at time zone v_tz;
  return jsonb_build_object(
    'appointments', (select jsonb_build_object('total', count(*), 'done', count(*) filter (where status = 'done'),
                                               'cancelled', count(*) filter (where status = 'cancelled'),
                                               'late_cancel', count(*) filter (where status = 'cancelled' and late_cancel),
                                               'no_show', count(*) filter (where status = 'no_show'))
                       from sl_appointments where branch_id = b.id and starts_at >= v_f and starts_at < v_t),
    'sales', (select jsonb_build_object('services', coalesce(sum(oi.line_total) filter (where oi.item_kind = 'service'), 0),
                                        'products', coalesce(sum(oi.line_total) filter (where oi.item_kind = 'product'), 0),
                                        'tips', coalesce((select sum(o2.tip_amount) from sl_appointments a2 join orders o2 on o2.id = a2.order_id
                                                           where a2.branch_id = b.id and a2.status = 'done' and a2.starts_at >= v_f and a2.starts_at < v_t), 0),
                                        'tickets', count(distinct a.id))
                from sl_appointments a join orders o on o.id = a.order_id join order_items oi on oi.order_id = o.id
               where a.branch_id = b.id and a.status = 'done' and a.starts_at >= v_f and a.starts_at < v_t),
    'clients', (select jsonb_build_object('total', count(distinct a.customer_id),
                                          'new', count(distinct a.customer_id) filter (where not exists (
                                              select 1 from sl_appointments p where p.customer_id = a.customer_id and p.status = 'done' and p.starts_at < v_f)))
                  from sl_appointments a where a.branch_id = b.id and a.status = 'done' and a.starts_at >= v_f and a.starts_at < v_t),
    -- Volvieron a agendar: de los atendidos en el período, cuántos tienen otra cita después
    'rebooked', (select count(distinct a.customer_id) from sl_appointments a
                  where a.branch_id = b.id and a.status = 'done' and a.starts_at >= v_f and a.starts_at < v_t
                    and exists (select 1 from sl_appointments n where n.customer_id = a.customer_id and n.starts_at > a.starts_at
                                  and n.status in ('booked', 'arrived', 'done'))),
    'services', coalesce((select jsonb_agg(jsonb_build_object('name', x.name, 'count', x.n, 'amount', x.amount) order by x.n desc, x.name)
                            from (select p.name, count(*) n, coalesce(sum(oi.line_total), 0) amount
                                    from sl_items i join sl_appointments a on a.id = i.appointment_id join products p on p.id = i.product_id
                                    left join order_items oi on oi.id = i.order_item_id
                                   where a.branch_id = b.id and a.status = 'done' and a.starts_at >= v_f and a.starts_at < v_t
                                   group by p.name order by count(*) desc limit 15) x), '[]'::jsonb),
    'staff', coalesce((select jsonb_agg(jsonb_build_object('name', pr.full_name, 'services', x.n, 'amount', x.amount, 'booked_min', x.booked,
                              'available_min', (select coalesce(sum(extract(epoch from (h.end_time - h.start_time)) / 60), 0)
                                                  from generate_series(p_from, p_to, interval '1 day') d
                                                  join sl_hours h on h.branch_id = b.id and h.user_id = x.staff_id and h.weekday = extract(isodow from d)::smallint))
                            order by pr.full_name)
                         from (select i.staff_id, count(*) filter (where a.status = 'done') n,
                                      coalesce(sum(oi.line_total) filter (where a.status = 'done'), 0) amount,
                                      coalesce(sum(extract(epoch from (i.ends_at - i.starts_at)) / 60 - coalesce(extract(epoch from (i.proc_to - i.proc_from)) / 60, 0))
                                               filter (where a.status in ('booked', 'arrived', 'done')), 0) booked
                                 from sl_items i join sl_appointments a on a.id = i.appointment_id left join order_items oi on oi.id = i.order_item_id
                                where a.branch_id = b.id and a.starts_at >= v_f and a.starts_at < v_t group by i.staff_id) x
                         join profiles pr on pr.id = x.staff_id), '[]'::jsonb),
    'deposits_kept', (select coalesce(sum(p.amount), 0) from sl_deposits d join payments p on p.id = d.payment_id
                       where d.branch_id = b.id and d.status = 'kept' and d.created_at >= v_f and d.created_at < v_t),
    'packages_sold', (select count(*) from sl_client_packages where branch_id = b.id and created_at >= v_f and created_at < v_t),
    'gift_cards', (select jsonb_build_object('sold', count(*) filter (where created_at >= v_f and created_at < v_t),
                                             'sold_amount', coalesce(sum(amount) filter (where created_at >= v_f and created_at < v_t), 0),
                                             'outstanding', coalesce(sum(balance) filter (where expires_on >= branch_today(b.id)), 0))
                     from sl_gift_cards where branch_id = b.id));
end $function$;
revoke all on function public.sl_report(uuid, date, date) from public, anon;
grant execute on function public.sl_report(uuid, date, date) to authenticated;
