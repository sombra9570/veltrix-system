create or replace function public.pos_tables(p_branch uuid)
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $function$
begin
  if not can_sell(p_branch) then raise exception 'Sin permiso para vender en esta sucursal'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name) order by length(t.name), t.name)
                     from dining_tables t where t.branch_id = p_branch and t.is_active), '[]'::jsonb);
end $function$;
