-- Pedido desde el menú QR de una mesa: aviso al celular (push) del administrador y de quien tenga el permiso
--   tables.qr_alert  "Recibir aviso de pedidos de mesa (QR)"
-- Encendido por defecto para encargado y gerente; para cajero y mesero lo enciende el administrador.
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.perm_catalog()'::regprocedure);
  n := replace(d, $x$'org.branding']$x$, $x$'org.branding', 'tables.qr_alert']$x$);
  assert n <> d, 'catálogo'; execute n;

  d := pg_get_functiondef('public.role_offered_keys_base(text)'::regprocedure);
  n := replace(d, $x$'tables.fire','tables.customer']$x$, $x$'tables.fire','tables.customer','tables.qr_alert']$x$);
  assert n <> d, 'ofrecidos mesas'; d := n;
  n := replace(d, $x$'collectors.lock','org.branding']$x$, $x$'collectors.lock','org.branding','tables.qr_alert']$x$);
  assert n <> d, 'ofrecidos gerente'; execute n;

  -- El aviso de la base: si no es un pedido de tienda/delivery, se busca un pedido de mesa
  d := pg_get_functiondef('public.push_claim(uuid,text)'::regprocedure);
  n := replace(d, $x$  select * into r from delivery_requests where id = p_request;
  if not found then return null; end if;$x$, $x$  select * into r from delivery_requests where id = p_request;
  if not found then return push_claim_table(p_request, p_event); end if;$x$);
  assert n <> d, 'push_claim'; execute n;
end $mig$;

create or replace function public.push_claim_table(p_request uuid, p_event text)
 returns jsonb language plpgsql security definer set search_path to 'public'
as $function$
declare r table_requests%rowtype; v_n int; m record; v_ok boolean; v_subs jsonb := '[]'::jsonb; s record; v_table text; v_url text;
begin
  if p_event <> 'table' then return null; end if;
  select * into r from table_requests where id = p_request;
  if not found or r.status <> 'pending' or r.created_at < now() - interval '10 minutes' then return null; end if;
  insert into push_log (request_id, event, ref) values (r.id, 'table', 'new') on conflict do nothing;
  get diagnostics v_n = row_count;
  if v_n = 0 then return null; end if;
  select name into v_table from dining_tables where id = r.table_id;
  for m in select distinct on (mm.user_id) mm.user_id, mm.role::text as role, mm.branch_id from memberships mm
            where mm.org_id = r.org_id and mm.is_active and mm.deleted_at is null
              and (mm.branch_id = r.branch_id or mm.role in ('owner', 'manager') or mm.branch_id is null)
            order by mm.user_id, (mm.branch_id = r.branch_id) desc, mm.created_at
  loop
    perform set_config('request.jwt.claim.sub', m.user_id::text, true);
    v_ok := is_org_owner(r.org_id) or has_perm('tables.qr_alert', r.branch_id);
    if v_ok then
      v_url := case when is_org_owner(r.org_id) then '/dashboard/owner/mesas'
                    when m.role in ('supervisor', 'manager') then '/dashboard/supervisor/mesas'
                    when m.role = 'cashier' then '/dashboard/cashier'
                    when m.role = 'waiter' then '/dashboard/waiter'
                    else '/dashboard' end;
      for s in select endpoint, p256dh, auth, lang from push_subscriptions where user_id = m.user_id loop
        v_subs := v_subs || jsonb_build_object('endpoint', s.endpoint, 'p256dh', s.p256dh, 'auth', s.auth, 'lang', s.lang, 'role', m.role, 'url', v_url);
      end loop;
    end if;
  end loop;
  perform set_config('request.jwt.claim.sub', '', true);
  return jsonb_build_object('customer', concat_ws(' · ', v_table, nullif(trim(coalesce(r.customer_name, '')), '')), 'kind', 'table', 'subs', v_subs);
end $function$;

revoke all on function public.push_claim_table(uuid, text) from public, anon, authenticated;
