-- Servicios del restaurante que el administrador enciende o apaga (Permisos → Servicios).
-- Apagado: no aparece en ninguna pantalla y el servidor lo rechaza.
-- Vienen encendidos: menú QR en la mesa y número de pedido. Apagados: propinas, reservas, separar cuenta, opciones de los platos.

alter table organizations add column if not exists services jsonb not null default '{}'::jsonb;

create or replace function public.org_service(p_org uuid, p_key text)
 returns boolean language sql stable security definer set search_path to 'public'
as $$
  select coalesce((o.services->>p_key)::boolean, p_key in ('qr_menu', 'tickets'))
    from organizations o where o.id = p_org;
$$;

create or replace function public.my_org_services()
 returns jsonb language sql stable security definer set search_path to 'public'
as $$
  select jsonb_object_agg(k, coalesce(org_service(p.org_id, k), false))
    from profiles p, unnest(array['tips', 'reservations', 'split', 'qr_menu', 'mods', 'tickets']) k
   where p.id = auth.uid()
   group by p.org_id;
$$;

create or replace function public.set_org_service(p_org uuid, p_key text, p_on boolean)
 returns jsonb language plpgsql security definer set search_path to 'public'
as $$
begin
  if not is_org_owner(p_org) then raise exception 'PERM_DENIED'; end if;
  if p_key not in ('tips', 'reservations', 'split', 'qr_menu', 'mods', 'tickets') then raise exception 'PERM_DENIED'; end if;
  update organizations set services = services || jsonb_build_object(p_key, coalesce(p_on, false)), updated_at = now() where id = p_org;
  return (select jsonb_object_agg(k, org_service(p_org, k)) from unnest(array['tips', 'reservations', 'split', 'qr_menu', 'mods', 'tickets']) k);
end $$;

revoke all on function public.org_service(uuid, text) from public, anon, authenticated;
revoke all on function public.my_org_services() from public, anon;
revoke all on function public.set_org_service(uuid, text, boolean) from public, anon;
grant execute on function public.my_org_services() to authenticated;
grant execute on function public.set_org_service(uuid, text, boolean) to authenticated;

do $mig$
declare d text; n text;
begin
  -- Propinas
  d := pg_get_functiondef('public.close_table(uuid,numeric,numeric)'::regprocedure);
  n := replace(d, $x$  if coalesce(p_tip, 0) < 0 then raise exception 'Propina inválida'; end if;$x$,
                  $x$  if coalesce(p_tip, 0) < 0 then raise exception 'Propina inválida'; end if;
  if coalesce(p_tip, 0) > 0 and not org_service(o.org_id, 'tips') then raise exception 'SERVICE_OFF'; end if;$x$);
  assert n <> d, 'close_table';
  execute n;

  -- Separar cuenta (y su propina)
  d := pg_get_functiondef('public.close_table_split(uuid,uuid[],numeric,numeric)'::regprocedure);
  n := replace(d, $x$  perform table_check(o, 'tables.split');$x$,
                  $x$  perform table_check(o, 'tables.split');
  if not org_service(o.org_id, 'split') then raise exception 'SERVICE_OFF'; end if;$x$);
  n := replace(n, $x$  if coalesce(p_tip, 0) < 0 then raise exception 'Propina inválida'; end if;$x$,
                  $x$  if coalesce(p_tip, 0) < 0 then raise exception 'Propina inválida'; end if;
  if coalesce(p_tip, 0) > 0 and not org_service(o.org_id, 'tips') then raise exception 'SERVICE_OFF'; end if;$x$);
  assert n <> d and position('''split''' in n) > 0 and position('''tips''' in n) > 0, 'close_table_split';
  execute n;

  -- Reservas
  d := pg_get_functiondef('public.save_reservation(uuid,uuid,uuid,text,text,integer,timestamp with time zone,text)'::regprocedure);
  n := replace(d, $x$  if not found or not can_serve_tables(b.id) or not has_perm('tables.reservations', b.id) then raise exception 'PERM_DENIED'; end if;$x$,
                  $x$  if not found or not can_serve_tables(b.id) or not has_perm('tables.reservations', b.id) then raise exception 'PERM_DENIED'; end if;
  if not org_service(b.org_id, 'reservations') then raise exception 'SERVICE_OFF'; end if;$x$);
  assert n <> d, 'save_reservation';
  execute n;

  d := pg_get_functiondef('public.tables_board(uuid)'::regprocedure);
  n := replace(d, $x$where r.table_id = t.id and r.status = 'booked'$x$, $x$where r.table_id = t.id and r.status = 'booked' and org_service(t.org_id, 'reservations')$x$);
  assert n <> d, 'tables_board';
  execute n;

  -- Menú QR en la mesa
  d := pg_get_functiondef('public.public_table_menu(text)'::regprocedure);
  n := replace(d, $x$  if not found or not org_writable(t.org_id) then return null; end if;$x$,
                  $x$  if not found or not org_writable(t.org_id) then return null; end if;
  if not org_service(t.org_id, 'qr_menu') then return null; end if;$x$);
  assert n <> d, 'public_table_menu';
  execute n;

  d := pg_get_functiondef('public.public_table_order(text,jsonb,text,text,text)'::regprocedure);
  n := replace(d, $x$  if not found or not org_writable(t.org_id) then raise exception 'TABLE_INVALID'; end if;$x$,
                  $x$  if not found or not org_writable(t.org_id) then raise exception 'TABLE_INVALID'; end if;
  if not org_service(t.org_id, 'qr_menu') then raise exception 'TABLE_INVALID'; end if;$x$);
  assert n <> d, 'public_table_order';
  execute n;

  -- Opciones de los platos: apagado, no se muestran ni se exigen
  d := pg_get_functiondef('public.product_mods_json(uuid)'::regprocedure);
  n := replace(d, $x$   where pg.product_id = p_product$x$, $x$   where pg.product_id = p_product and org_service(pg.org_id, 'mods')$x$);
  assert n <> d, 'product_mods_json';
  execute n;

  d := pg_get_functiondef('public.item_options_check(uuid,jsonb)'::regprocedure);
  n := replace(d, $x$begin
  if p_options is not null$x$, $x$begin
  if not coalesce(org_service((select org_id from products where id = p_product), 'mods'), false) then
    return jsonb_build_object('delta', 0, 'label', null, 'ids', '[]'::jsonb);
  end if;
  if p_options is not null$x$);
  assert n <> d, 'item_options_check';
  execute n;

  -- Número de pedido y "Listos para entregar"
  d := pg_get_functiondef('public.set_ticket_no()'::regprocedure);
  n := replace(d, $x$and new.order_type::text in ('counter', 'takeaway', 'delivery') then$x$,
                  $x$and new.order_type::text in ('counter', 'takeaway', 'delivery') and org_service(new.org_id, 'tickets') then$x$);
  assert n <> d, 'set_ticket_no';
  execute n;

  d := pg_get_functiondef('public.ready_orders(uuid)'::regprocedure);
  n := replace(d, $x$  if not can_sell(p_branch) then return '[]'::jsonb; end if;$x$,
                  $x$  if not can_sell(p_branch) then return '[]'::jsonb; end if;
  if not org_service((select org_id from branches where id = p_branch), 'tickets') then return '[]'::jsonb; end if;$x$);
  assert n <> d, 'ready_orders';
  execute n;
end $mig$;
