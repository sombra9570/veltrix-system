-- 1) Métodos de pago que el superadmin enciende o apaga (platform_settings 'payment_methods'):
--    { "card": bool, "transfer": bool, "others": [ { "id", "name", "enabled", "holder", "bank", "account", "currency", "note", "qr_path" } ] }
--    Tarjeta = Paddle. Transferencia/QR = datos de 'transfer'. Otros = los que agregue el superadmin (con comprobante).
-- 2) Durante la prueba gratuita el dueño cambia de plan sin pagar (si lo que ya usa entra en el plan nuevo).

alter table public.payment_proofs add column if not exists method text not null default 'transfer';

create or replace function public.admin_set_payment_methods(p_value jsonb)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  if jsonb_typeof(coalesce(p_value, '{}')) <> 'object' or jsonb_typeof(coalesce(p_value->'others', '[]')) <> 'array'
     or jsonb_array_length(coalesce(p_value->'others', '[]')) > 12 then raise exception 'Datos inválidos'; end if;
  insert into platform_settings (key, value, updated_at) values ('payment_methods', p_value, now())
  on conflict (key) do update set value = excluded.value, updated_at = now();
end $function$;
revoke all on function public.admin_set_payment_methods(jsonb) from public, anon;
grant execute on function public.admin_set_payment_methods(jsonb) to authenticated;

-- Lo que ve el cliente en «Mi plan»: solo los métodos encendidos (por defecto: tarjeta y transferencia, como hasta ahora)
create or replace function public.billing_payment_methods()
 returns jsonb language sql stable security definer set search_path to 'public'
as $function$
  with m as (select coalesce((select value from platform_settings where key = 'payment_methods'), '{"card": true, "transfer": true, "others": []}'::jsonb) v),
       tr as (select coalesce((select value from platform_settings where key = 'transfer'), '{}'::jsonb) v)
  select jsonb_build_object(
    'card', coalesce((m.v->>'card')::boolean, true),
    'transfer', case when coalesce((m.v->>'transfer')::boolean, true) and (coalesce(tr.v->>'account', '') <> '' or coalesce(tr.v->>'qr_path', '') <> '') then tr.v end,
    'others', coalesce((select jsonb_agg(o) from jsonb_array_elements(coalesce(m.v->'others', '[]')) o where coalesce((o->>'enabled')::boolean, false)), '[]'::jsonb))
  from m, tr;
$function$;
grant execute on function public.billing_payment_methods() to authenticated;

-- Superadmin: la configuración completa
create or replace function public.admin_payment_methods()
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $function$
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  return coalesce((select value from platform_settings where key = 'payment_methods'), '{"card": true, "transfer": true, "others": []}'::jsonb);
end $function$;
grant execute on function public.admin_payment_methods() to authenticated;

-- El comprobante dice por qué método se pagó
drop function if exists public.submit_payment_proof(uuid, integer, numeric, text, text, text);
create or replace function public.submit_payment_proof(p_org uuid, p_months integer, p_amount numeric, p_currency text, p_reference text, p_path text, p_method text default 'transfer')
 returns uuid language plpgsql security definer set search_path to 'public'
as $function$
declare v_id uuid; v_m text := coalesce(nullif(trim(p_method), ''), 'transfer');
begin
  if not is_org_owner(p_org) then raise exception 'Sin permiso'; end if;
  if p_months is null or p_months not between 1 and 24 then raise exception 'PAYMENT_MONTHS_INVALID'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'PAYMENT_AMOUNT_INVALID'; end if;
  if p_path is null or split_part(p_path, '/', 1) <> p_org::text then raise exception 'Comprobante inválido'; end if;
  if v_m <> 'transfer' and not exists (select 1 from jsonb_array_elements(billing_payment_methods()->'others') o where o->>'id' = v_m) then
    raise exception 'PAYMENT_METHOD_OFF';
  end if;
  if (select count(*) from payment_proofs where org_id = p_org and status = 'pending') >= 3 then raise exception 'PROOF_TOO_MANY'; end if;
  insert into payment_proofs (org_id, months, amount, currency, reference, file_path, method)
  values (p_org, p_months, round(p_amount, 2), upper(coalesce(nullif(trim(p_currency), ''), 'USD')), nullif(trim(coalesce(p_reference, '')), ''), p_path, v_m)
  returning id into v_id;
  return v_id;
end $function$;
grant execute on function public.submit_payment_proof(uuid, integer, numeric, text, text, text, text) to authenticated;

-- Cambio de plan durante la prueba, sin pago
create or replace function public.set_trial_plan(p_org uuid, p_plan text)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare o organizations%rowtype; p plans%rowtype; l record;
begin
  if not is_org_owner(p_org) then raise exception 'Sin permiso'; end if;
  select * into o from organizations where id = p_org for update;
  if o.billing_subscription_id is not null or o.trial_ends_at is null or o.trial_ends_at < now() or o.subscription_status <> 'active' then
    raise exception 'TRIAL_ONLY';
  end if;
  select * into p from plans where code = p_plan and is_active;
  if not found then raise exception 'Plan inexistente'; end if;
  -- Cambio permitido sin pasarela: solo durante la prueba y solo el plan
  perform set_config('veltrix.billing', 'on', true);
  update organizations set plan_id = p.id, updated_at = now() where id = p_org;
  perform set_config('veltrix.billing', '', true);
  -- Lo que ya usa debe entrar en el plan nuevo (si no, no se cambia)
  select * into l from org_limits(p_org);
  if l.max_users is not null and l.used_users > l.max_users then raise exception 'PLAN_TOO_SMALL:users:%:%', l.used_users, l.max_users; end if;
  if l.max_branches is not null and l.used_branches > l.max_branches then raise exception 'PLAN_TOO_SMALL:branches:%:%', l.used_branches, l.max_branches; end if;
  if l.max_companies is not null and l.used_companies > l.max_companies then raise exception 'PLAN_TOO_SMALL:companies:%:%', l.used_companies, l.max_companies; end if;
  insert into audit_log (org_id, table_name, row_id, action, actor_id, new_data)
  values (p_org, 'organizations', p_org, 'trial_plan_change', auth.uid(), jsonb_build_object('plan', p.code));
end $function$;
revoke all on function public.set_trial_plan(uuid, text) from public, anon;
grant execute on function public.set_trial_plan(uuid, text) to authenticated;

-- Los comprobantes muestran el método (cliente y superadmin)
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.my_payment_proofs(uuid)'::regprocedure);
  n := replace(d, $x$'status', status, 'note', note)$x$, $x$'status', status, 'note', note, 'method', method)$x$);
  assert n <> d, 'mis comprobantes'; execute n;
  d := pg_get_functiondef('public.admin_payment_proofs(text)'::regprocedure);
  n := replace(d, $x$'status', pp.status, 'note', pp.note)$x$, $x$'status', pp.status, 'note', pp.note, 'method', pp.method)$x$);
  assert n <> d, 'comprobantes admin'; execute n;
end $mig$;
