-- Tienda: mover una sección (categoría) hacia arriba o abajo saltando las que no se ven en la tienda.
-- Es el mismo orden de las categorías en Productos y en el Punto de venta. Permiso: publicar en la tienda.
create or replace function public.move_store_section(p_id uuid, p_dir int)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare c product_categories%rowtype; o product_categories%rowtype;
begin
  select * into c from product_categories where id = p_id and deleted_at is null;
  if not found or not store_perm('store.publish', c.company_id) then raise exception 'PERM_DENIED'; end if;
  -- Posiciones seguidas (0, 1, 2…) para poder intercambiar
  update product_categories x set position = r.rn from (
    select id, row_number() over (order by position, name) - 1 rn from product_categories where company_id = c.company_id and deleted_at is null) r
   where x.id = r.id;
  select * into c from product_categories where id = p_id;
  -- La sección visible más cercana en esa dirección
  select * into o from product_categories x
   where x.company_id = c.company_id and x.deleted_at is null and x.id <> c.id
     and exists (select 1 from products p where p.category_id = x.id and p.in_store and p.is_active and p.deleted_at is null)
     and case when p_dir < 0 then x.position < c.position else x.position > c.position end
   order by case when p_dir < 0 then -x.position else x.position end
   limit 1;
  if found then
    update product_categories set position = c.position where id = o.id;
    update product_categories set position = o.position where id = c.id;
  end if;
end $function$;
revoke all on function public.move_store_section(uuid, int) from public, anon;
grant execute on function public.move_store_section(uuid, int) to authenticated;
