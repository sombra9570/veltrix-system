create or replace function public.pos_categories(p_branch uuid)
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $function$
begin
  if not can_sell(p_branch) then raise exception 'Sin permiso para vender en esta sucursal'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name) order by c.position, c.name)
          from product_categories c join branches b on b.company_id = c.company_id
         where b.id = p_branch and c.deleted_at is null), '[]'::jsonb);
end $function$;
revoke all on function public.pos_categories(uuid) from public, anon;
grant execute on function public.pos_categories(uuid) to authenticated;
