-- Despacho: quién puede despachar (almacenero, administrador o gerente de la sucursal y repartidor) se decide en un solo lugar.
-- Antes la pantalla pedía la lista de sucursales a manager_branches (solo almacenero y administrador), así que el repartidor
-- abría Despacho vacío aunque dispatch_queue y dispatch_mark ya lo admitían. Ahora las tres usan can_dispatch.

create or replace function public.can_dispatch(p_branch uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select can_stock(p_branch) or has_branch_role(p_branch, '{delivery}');
$function$;
revoke all on function public.can_dispatch(uuid) from public, anon, authenticated;

-- Sucursales donde la persona puede despachar (misma forma que manager_branches)
create or replace function public.dispatch_branches()
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', b.id, 'name', b.name, 'company_id', c.id, 'company', c.legal_name, 'currency', c.base_currency)
         order by c.legal_name, b.code), '[]'::jsonb)
    from branches b join companies c on c.id = b.company_id
   where b.deleted_at is null and b.is_active and c.deleted_at is null and can_dispatch(b.id);
$function$;
revoke all on function public.dispatch_branches() from public, anon;
grant execute on function public.dispatch_branches() to authenticated;

create or replace function public.dispatch_queue(p_branch uuid, p_done boolean default false)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare v_since timestamptz; v_sku boolean;
begin
  if not can_dispatch(p_branch) then raise exception 'PERM_DENIED'; end if;
  select dispatch_since into v_since from branches where id = p_branch; v_sku := has_perm('products.see_code', p_branch);
  return jsonb_build_object(
    'enabled', v_since is not null,
    'manager', is_branch_manager(p_branch),
    'orders', case when v_since is null then '[]'::jsonb else coalesce((
      select jsonb_agg(x order by (x->>'at') desc) from (
        select jsonb_build_object(
          'id', o.id, 'at', coalesce(o.confirmed_at, o.created_at), 'total', o.total_amount, 'currency', o.currency,
          'customer', case when c.is_walk_in then null else c.name end, 'phone', case when c.is_walk_in then null else c.phone end,
          'vendor', (select coalesce(p.full_name, '') from profiles p where p.id = o.vendor_id),
          'notes', o.notes,
          'items', (select coalesce(jsonb_agg(jsonb_build_object('description', i.description, 'qty', i.qty, 'sku', case when v_sku then pr.sku end) order by i.created_at), '[]'::jsonb)
                      from order_items i join products pr on pr.id = i.product_id
                     where i.order_id = o.id and pr.product_type in ('good', 'combo')),
          'delivered_at', d.delivered_at,
          'delivered_by', (select coalesce(p.full_name, '') from profiles p where p.id = d.delivered_by),
          'note', d.note) as x
          from orders o
          left join customers c on c.id = o.customer_id
          left join order_dispatches d on d.order_id = o.id
         where o.branch_id = p_branch and o.status = 'confirmed' and o.deleted_at is null
           and o.order_type in ('counter', 'takeaway')
           and o.approval_status in ('auto_approved', 'approved')
           and coalesce(o.confirmed_at, o.created_at) >= v_since
           and (d.order_id is not null) = p_done
           and exists (select 1 from order_items i join products pr on pr.id = i.product_id
                        where i.order_id = o.id and pr.product_type in ('good', 'combo'))
         order by coalesce(o.confirmed_at, o.created_at) desc
         limit case when p_done then 50 else 200 end) t), '[]'::jsonb) end);
end $function$;

create or replace function public.dispatch_mark(p_order uuid, p_note text default null::text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare o orders%rowtype; v_since timestamptz;
begin
  select * into o from orders where id = p_order;
  if not found or o.status <> 'confirmed' then raise exception 'DISPATCH_INVALID'; end if;
  if not can_dispatch(o.branch_id) then raise exception 'PERM_DENIED'; end if;
  select dispatch_since into v_since from branches where id = o.branch_id;
  if v_since is null then raise exception 'DISPATCH_OFF'; end if;
  insert into order_dispatches (order_id, org_id, branch_id, delivered_by, note)
  values (o.id, o.org_id, o.branch_id, auth.uid(), nullif(left(trim(coalesce(p_note, '')), 200), ''))
  on conflict (order_id) do nothing;
end $function$;
