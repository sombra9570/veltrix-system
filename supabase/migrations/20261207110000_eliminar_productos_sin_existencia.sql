-- Eliminar productos e insumos solo si no tienen existencia (stock 0 en todos los almacenes).
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.delete_product(uuid)'::regprocedure);
  n := replace(d, $a$  update products set deleted_at = now()$a$,
    $b$  if exists (select 1 from stock_levels s where s.product_id = p_product and s.qty > 0) then raise exception 'HAS_STOCK'; end if;
  update products set deleted_at = now()$b$);
  assert n <> d, 'delete_product'; execute n;
end $mig$;

-- Prenda con tallas y colores: se elimina entera (todas sus tallas y colores) si ninguna tiene existencia
create or replace function public.delete_product_model(p_company uuid, p_model text)
 returns int language plpgsql security definer set search_path to 'public'
as $function$
declare n int;
begin
  if not exists (select 1 from companies where id = p_company and deleted_at is null) or not can_manage_catalog(p_company) then raise exception 'Sin permiso'; end if;
  if not has_perm_company('products.delete', p_company) then raise exception 'PERM_DENIED'; end if;
  if exists (select 1 from products p join stock_levels s on s.product_id = p.id
              where p.company_id = p_company and p.deleted_at is null and lower(p.model) = lower(btrim(p_model)) and s.qty > 0) then
    raise exception 'HAS_STOCK';
  end if;
  update products set deleted_at = now(), is_active = false, in_store = false, updated_at = now()
   where company_id = p_company and deleted_at is null and lower(model) = lower(btrim(p_model));
  get diagnostics n = row_count;
  return n;
end $function$;
revoke all on function public.delete_product_model(uuid, text) from public, anon;
grant execute on function public.delete_product_model(uuid, text) to authenticated;
