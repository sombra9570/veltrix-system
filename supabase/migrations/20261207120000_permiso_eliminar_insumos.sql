-- Permiso nuevo para Cocina: supplies.delete (eliminar un insumo sin existencia). Apagado por defecto;
-- el administrador lo tiene siempre.
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.perm_catalog()'::regprocedure);
  n := replace(d, $x$'supplies.receive', 'supplies.waste',$x$, $x$'supplies.receive', 'supplies.waste', 'supplies.delete',$x$);
  assert n <> d, 'catálogo'; execute n;

  d := pg_get_functiondef('public.role_offered_keys_base(text)'::regprocedure);
  n := replace(d, $x$'supplies.receive','supplies.waste','kitchen.alert_new'$x$, $x$'supplies.receive','supplies.waste','supplies.delete','kitchen.alert_new'$x$);
  assert n <> d, 'ofrecidos'; execute n;

  d := pg_get_functiondef('public.supplies_list(uuid)'::regprocedure);
  n := replace(d, $x$'waste', has_perm('supplies.waste', b.id),$x$, $x$'waste', has_perm('supplies.waste', b.id), 'delete', has_perm('supplies.delete', b.id),$x$);
  assert n <> d, 'lista'; execute n;
end $mig$;

-- Eliminar un insumo sin existencia (sucursal donde se trabaja; el stock se revisa en todos los almacenes)
create or replace function public.supplies_delete(p_branch uuid, p_product uuid)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare b branches%rowtype;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_supplies(b.id) or not has_perm('supplies.delete', b.id) then raise exception 'PERM_DENIED'; end if;
  if not exists (select 1 from products where id = p_product and company_id = b.company_id and deleted_at is null and product_type = 'ingredient') then
    raise exception 'PERM_DENIED';
  end if;
  if exists (select 1 from stock_levels s where s.product_id = p_product and s.qty > 0) then raise exception 'HAS_STOCK'; end if;
  update products set deleted_at = now(), is_active = false, in_store = false, updated_at = now() where id = p_product;
end $function$;
revoke all on function public.supplies_delete(uuid, uuid) from public, anon;
grant execute on function public.supplies_delete(uuid, uuid) to authenticated;
